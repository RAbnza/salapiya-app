import {PGlite} from '@electric-sql/pglite';
import {readFile,readdir} from 'node:fs/promises';
import {test,after} from 'node:test';
import assert from 'node:assert/strict';
import {randomUUID,randomBytes,createHash} from 'node:crypto';
const db=new PGlite();
const parity=JSON.parse(await readFile(new URL('../../../contracts/salapiya/p3_shared.json',import.meta.url),'utf8'));
await db.exec(`CREATE ROLE anon;CREATE ROLE authenticated;CREATE SCHEMA auth;
 CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $$SELECT nullif(current_setting('request.jwt.claim.sub',true),'')::uuid$$;
 CREATE FUNCTION auth.jwt() RETURNS jsonb LANGUAGE sql STABLE AS $$SELECT nullif(current_setting('request.jwt.claims',true),'')::jsonb$$;
 CREATE TABLE auth.users(id uuid PRIMARY KEY,email text,email_confirmed_at timestamptz,deleted_at timestamptz,banned_until timestamptz);
 CREATE TABLE auth.sessions(id uuid PRIMARY KEY,user_id uuid NOT NULL);
 GRANT USAGE ON SCHEMA public,auth TO authenticated,anon;`);
for(const file of (await readdir(new URL('supabase/migrations/',import.meta.url))).filter(f=>f.endsWith('.sql')).sort())
 await db.exec(await readFile(new URL('supabase/migrations/'+file,import.meta.url),'utf8'));
const a=randomUUID(),b=randomUUID(),outsider=randomUUID(),foreign=randomUUID(),g=randomUUID();
const pa=randomUUID(),pb=randomUUID(),pm=randomUUID();
for(const id of [a,b,outsider,foreign]){
 await db.query('INSERT INTO auth.users VALUES($1,$2,now(),NULL,NULL)',[id,id+'@example.test']);
 await db.query('INSERT INTO auth.sessions VALUES($1,$1)',[id]);
 await db.query('INSERT INTO p2_profile VALUES($1,$2,$3,0)',[randomUUID(),id,'P3 synthetic']);
}
const asUser=(user,fn)=>db.transaction(async tx=>{
 await tx.exec('SET LOCAL ROLE authenticated');
 await tx.query("SELECT set_config('request.jwt.claim.sub',$1,true),set_config('request.jwt.claims',$2,true)",[user,JSON.stringify({sub:user,session_id:user})]);return fn(tx);
});
let version=0;
async function submit(user,op,values={},id=randomUUID(),v=version){
 const payload=JSON.stringify({contract:3,group:g,op,version:v,values});
 const result=(await asUser(user,tx=>tx.query('SELECT p3_submit_command($1,$2) AS r',[id,payload]))).rows[0].r;
 if(result.outcome==='accepted')version=Math.max(version,result.version);
 return result;
}
const ok=async(...args)=>{const r=await submit(...args);assert.equal(r.outcome,'accepted',r.reason);return r;};
const no=async(...args)=>{const r=await submit(...args);assert.equal(r.outcome,'rejected');return r;};
const doc=async()=> (await db.query('SELECT document FROM salapiya_p3.groups WHERE id=$1',[g])).rows[0].document;
const hash=t=>createHash('sha256').update(t).digest('hex');
let bill,second,payment,revision;
test('canonical stored Dart/PostgreSQL attribution and exact advance/refund fixtures',async()=>{
 const ids=parity.people;
 const axis=values=>Object.fromEntries(ids.map((id,i)=>[id,values[i]]));
 const document={people:axis(ids.map(()=>({}))),bills:{[g]:{revisions:[{id:g,paid:axis(parity.dinner.paid),shares:axis(parity.dinner.shares)}],refunds:[]}},settlements:{}};
 const positions=async()=>{
   const edges=(await db.query('SELECT salapiya_p3.edges($1) AS e',[document])).rows[0].e;
   const totals=Object.fromEntries(ids.map(id=>[id,0n]));for(const e of edges){totals[e.sender]-=BigInt(e.amount);totals[e.recipient]+=BigInt(e.amount);}return ids.map(id=>String(totals[id]));
 };
 assert.deepEqual(await positions(),parity.dinner.positions);
 document.settlements[g]={sender:ids[1],recipient:ids[0],amount:parity.advance.amount,advance:parity.advance.advance,state:'confirmed',allocations:{[g]:{amount:parity.advance.allocated}}};
 assert.deepEqual(await positions(),parity.advance.confirmedPositions);
 document.settlements={};document.bills[g].refunds=[{received:axis(parity.refund.received),credits:axis(parity.refund.credits)}];
 assert.deepEqual(await positions(),parity.refund.positions);
});
test('S01 registered group, secure intended-recipient invitation, consent, single use, manual claim and same-account identity',async()=>{
 await ok(a,'create',{name:'P3 synthetic group',participant:pa,display:'Person A'});
 await ok(a,'manual',{participant:pm,name:'Manual person'});
 const token=randomBytes(32).toString('hex');
 await ok(a,'invite',{email:b+'@example.test',hash:hash(token)});
 await no(outsider,'accept',{token,consent:true,display:'Wrong',participant:randomUUID()});
 await no(b,'accept',{token,consent:false,display:'Person B',participant:pb});
 const id=randomUUID(),before=version;
 const r=await ok(b,'accept',{token,consent:true,display:'Person B',participant:pb},id,before);
 assert.deepEqual(await submit(b,'accept',{token,consent:true,display:'Person B',participant:pb},id,before),r);
 await no(b,'accept',{token,consent:true,display:'Person B',participant:pb});
 assert.equal(Object.values((await doc()).people).filter(p=>p.user===b).length,1);
 const receipts=JSON.stringify((await db.query('SELECT * FROM salapiya_p3.receipt')).rows);
 assert.ok(!receipts.includes(token));
});
test('S02/S03 exact totals, multi-payer, selected zero shares, canonical PHP100 rounding, immutable creator corrections',async()=>{
 const ids=[pa,pb,pm].sort(),shares=Object.fromEntries(ids.map((id,i)=>[id,i===0?'3334':'3333']));
 const v={name:'PHP100 split',date:'2026-10-25',total:'10000',paid:{[pa]:'10000'},shares,method:'equal'};
 bill=randomUUID();revision=bill;await ok(a,'bill',v,bill);
 await no(a,'bill',{...v,paid:{[pa]:'9999'}});
 await no(a,'bill',{...v,shares:{[pa]:'10000',[pb]:'1'}});
 await no(a,'bill',{...v,total:10000});
 await no(a,'bill',{...v,account:'private'});
 await no(b,'correct',{...v,bill,revision,reason:'Owner cannot edit creator'});
 second=randomUUID();await ok(b,'bill',{...v,name:'Reciprocal',total:'5000',paid:{[pb]:'3000',[pm]:'2000'},shares:{[pa]:'5000',[pm]:'0'},method:'exact'},second);
 const unchanged=(await db.query("SELECT version,payload FROM p3_resource WHERE owner_id=$1 AND group_id=$2 AND kind='bill' AND source_id=$3",[a,g,second])).rows[0];
 const next=randomUUID();await ok(a,'correct',{...v,bill,revision,reason:'Attribution correction'},next);revision=next;
 assert.equal((await doc()).bills[bill].revisions.length,2);
 assert.deepEqual((await db.query("SELECT version,payload FROM p3_resource WHERE owner_id=$1 AND group_id=$2 AND kind='bill' AND source_id=$3",[a,g,second])).rows[0],unchanged);
 const metadata=JSON.parse((await db.query('SELECT sync_document FROM p3_group WHERE owner_id=$1 AND group_id=$2',[a,g])).rows[0].sync_document);
 const resources=(await db.query('SELECT kind,source_id,version,payload FROM p3_resource WHERE owner_id=$1 AND group_id=$2 ORDER BY kind,source_id',[a,g])).rows;
 assert.equal(metadata.resourceCount,resources.length);
 assert.equal(metadata.resourceDigest,hash(resources.map(r=>`${r.kind}:${r.source_id}:${r.version}:${hash(r.payload)}`).join('\n')));
 const edges=(await db.query('SELECT salapiya_p3.edges($1) AS e',[await doc()])).rows[0].e;
 assert.ok(edges.length>=3);
});
test('S05–S07 selected partial, pending vs confirmed, recipient-only decisions, disputes, cancellation and manual limitation',async()=>{
 const source=randomUUID();await ok(a,'bill',{name:'Dinner',date:'2026-10-25',total:'120000',paid:{[pa]:'120000'},shares:{[pa]:'40000',[pb]:'40000',[pm]:'40000'},method:'exact'},source);
 bill=source;revision=source;
 payment=randomUUID();await ok(b,'report',{sender:pb,recipient:pa,date:'2026-10-25',amount:'15000',mode:'selected',allocations:{[bill]:{revision,amount:'15000'}},acknowledge:false},payment);
 assert.equal((await doc()).settlements[payment].state,'pending');
 await no(b,'resolve',{settlement:payment,state:'confirmed'});
 await ok(a,'resolve',{settlement:payment,state:'confirmed'});
 await no(a,'resolve',{settlement:payment,state:'confirmed'});
 await ok(a,'resolve',{settlement:payment,state:'reversed',reason:'Receipt reversed; cash retained'});
 const p=randomUUID();await ok(b,'report',{sender:pb,recipient:pa,date:'2026-10-25',amount:'15000',mode:'custom',acknowledge:false},p);
 await ok(a,'resolve',{settlement:p,state:'disputed',reason:'No receipt'});
 await ok(b,'resolve',{settlement:p,state:'cancelled',reason:'Correct report'});
 const full=randomUUID(),due=(await db.query('SELECT salapiya_p3.due(salapiya_p3.edges($1),$2,$3)::text AS n',[await doc(),pb,pa])).rows[0].n;
 await no(b,'report',{sender:pb,recipient:pa,date:'2026-10-25',amount:'1',mode:'full',acknowledge:false});
 await ok(b,'report',{sender:pb,recipient:pa,date:'2026-10-25',amount:due,mode:'full',acknowledge:false},full);
 assert.equal((await doc()).settlements[full].advance,'0');
 await ok(b,'resolve',{settlement:full,state:'cancelled',reason:'Full allocation proof'});
 const manual=randomUUID();await ok(a,'report',{sender:pa,recipient:pm,date:'2026-10-25',amount:'100',mode:'custom',acknowledge:true},manual);
 await no(a,'resolve',{settlement:manual,state:'confirmed'});
 await ok(a,'resolve',{settlement:manual,state:'confirmed',acknowledge:true});
 assert.equal((await doc()).settlements[manual].manual,true);
 const token=randomBytes(32).toString('hex');
 await ok(a,'invite',{email:outsider+'@example.test',participant:pm,hash:hash(token)});
 await ok(outsider,'accept',{token,consent:true,display:'Claimed manual person',participant:randomUUID()});
 assert.equal((await doc()).people[pm].user,outsider);
 assert.equal((await doc()).settlements[manual].manual,true,'A claim cannot upgrade old manual evidence');
});
test('S04 exact independent refund axes after settlement; caps and stale revisions',async()=>{
 await ok(a,'refund',{bill,revision,date:'2026-10-25',total:'30000',received:{[pa]:'30000'},credits:{[pb]:'20000',[pm]:'10000'},reason:'Partial merchant refund'});
 await no(a,'refund',{bill,revision,date:'2026-10-25',total:'999999',received:{[pa]:'999999'},credits:{[pb]:'999999'},reason:'Excess'});
 await no(a,'correct',{bill,revision,name:'Invalid cap',date:'2026-10-25',total:'1',paid:{[pa]:'1'},shares:{[pa]:'1'},method:'exact',reason:'Invalid'});
});
test('S10 exit freezes entitlement; stale offline write rejected; later corrections retained, unrelated future history excluded',async()=>{
 await ok(a,'remove',{participant:pb,reason:'Exit'});
 await no(b,'bill',{name:'Offline stale',date:'2026-10-25',total:'1',paid:{[pb]:'1'},shares:{[pb]:'1'},method:'exact'});
 const future=randomUUID();await ok(a,'bill',{name:'Unrelated future',date:'2026-10-25',total:'1',paid:{[pa]:'1'},shares:{[pa]:'1'},method:'exact'},future);
 const snapshot=(await asUser(b,tx=>tx.query('SELECT document FROM p3_group'))).rows.map(r=>JSON.parse(r.document))[0];
 assert.equal(snapshot.complete,false);assert.ok(snapshot.bills[bill]);assert.ok(!snapshot.bills[future]);assert.equal(snapshot.activity.length,0);
 assert.equal((await asUser(foreign,tx=>tx.query('SELECT * FROM p3_group'))).rows.length,0);
 await assert.rejects(asUser(b,tx=>tx.query('SELECT * FROM salapiya_p3.groups')),/permission denied/);
 await assert.rejects(asUser(b,tx=>tx.query('UPDATE p3_group SET document=$1',['{}'])),/permission denied/);
 assert.equal((await asUser(a,tx=>tx.query('SELECT * FROM p2_command WHERE owner_id=$1',[b]))).rows.length,0);
});
test('S08/S09 private PHP1200 adoption retains one cash movement, expense400/receivable800; confirmed payment does not move cash',async()=>{
 const profile=(await db.query('SELECT id FROM p2_profile WHERE owner_id=$1',[a])).rows[0].id;
 await db.query('SELECT salapiya_p2.initialize_categories($1)',[profile]);
 const local=(kind,values)=>JSON.stringify({contract:1,authority:'local',owner:profile,expectedVersion:0,kind,values:Object.fromEntries(Object.entries(values).sort(([a],[b])=>a<b?-1:a>b?1:0))});
 const post=async(id,kind,values)=>{
   const base=(await db.query('SELECT revision FROM p2_profile WHERE id=$1',[profile])).rows[0].revision;
   const payload=JSON.stringify({contract:2,profile_id:profile,base_revision:base,payload:local(kind,values)});
   const receipt=(await asUser(a,tx=>tx.query('SELECT p2_submit_command($1,$2) AS r',[id,payload]))).rows[0].r;
   assert.equal(receipt.outcome,'accepted',receipt.reason);return receipt;
 };
 const account=randomUUID();await post(account,'account',{name:'P3 isolated wallet',kind:'Cash',cutoff:'2026-10-24',amount:'2000.00'});
 const purchase=randomUUID();await post(purchase,'expense',{name:'Actual dinner',date:'2026-10-25',account,category:'category-food',amount:'1200.00'});
 const id=randomUUID();
 const values={name:'Shared dinner',date:'2026-10-25',sharedMode:'bill',sharedGroup:g,sharedKey:bill,sharedRevision:revision,fundingAmount:'1200.00',shareAmount:'400.00',account,category:'category-food',funding:'cash',source:purchase,sourceVersion:'1',reason:'Adopt exact purchase'};
 await post(id,'shared',values);
 const plan=JSON.parse((await db.query('SELECT plan FROM p2_command WHERE id=$1',[id])).rows[0].plan);
 assert.deepEqual(plan.revision.postings.map(p=>[p.ledger,p.amount]),[['cash','-120000'],['expense','40000'],['shared_receivable','80000']]);
 assert.equal((await db.query("SELECT salapiya_p2.balance($1,$2,'9999-12-31')::text AS n",[profile,account])).rows[0].n,'80000');
 assert.equal(plan.revision.actionId,purchase);assert.equal(plan.revision.previous,purchase);
 const stamp=(await db.query('SELECT salapiya_p3.source_stamp($1) AS s',[(await doc()).bills[bill]])).rows[0].s;
 const before=(await db.query('SELECT revision FROM p2_profile WHERE id=$1',[profile])).rows[0].revision;
 const review=randomUUID();
 const args=[review,profile,g,bill,id,stamp,'Retain actual accepted evidence'];
 const reviewed=(await asUser(a,tx=>tx.query('SELECT p3_retain_private_evidence($1,$2,$3,$4,$5,$6,$7) AS r',args))).rows[0].r;
 assert.equal(reviewed.outcome,'accepted');
 assert.equal((await db.query('SELECT revision FROM p2_profile WHERE id=$1',[profile])).rows[0].revision,before);
 await assert.rejects(asUser(b,tx=>tx.query('SELECT p3_retain_private_evidence($1,$2,$3,$4,$5,$6,$7) AS r',[randomUUID(),...args.slice(1)])));
 const refund=(await doc()).bills[bill].refunds[0];
 const privateRefund=randomUUID();
 await post(privateRefund,'shared',{name:'Actual merchant refund',date:'2026-10-25',sharedAccounting:'2',sharedMode:'refund',sharedGroup:g,sharedKey:refund.id,sharedRevision:refund.id,billSource:bill,billRevision:revision,coverage:'adopted',fundingAmount:'300.00',shareAmount:'0.00',account,category:'category-food',funding:'cash'});
 const refundPlan=JSON.parse((await db.query('SELECT plan FROM p2_command WHERE id=$1',[privateRefund])).rows[0].plan);
 assert.deepEqual(refundPlan.revision.postings.map(p=>[p.ledger,p.amount]),[['cash','30000'],['shared_receivable','-30000']]);
 assert.equal((await db.query("SELECT salapiya_p2.balance($1,$2,'9999-12-31')::text AS n",[profile,account])).rows[0].n,'110000');
 const person=randomUUID(),source=randomUUID(),reported=randomUUID();
 await ok(a,'manual',{participant:person,name:'Clearing fixture'});
 await ok(a,'bill',{name:'Clearing dinner',date:'2026-10-25',total:'100000',paid:{[pa]:'100000'},shares:{[pa]:'50000',[person]:'50000'},method:'exact'},source);
 await post(randomUUID(),'shared',{name:'Private clearing bill',date:'2026-10-25',sharedMode:'bill',sharedGroup:g,sharedKey:source,sharedRevision:source,fundingAmount:'1000.00',shareAmount:'500.00',account,category:'category-food',funding:'cash'});
 await ok(a,'report',{sender:person,recipient:pa,date:'2026-10-25',amount:'10000',mode:'selected',allocations:{[source]:{revision:source,amount:'10000'}},acknowledge:false},reported);
 const paymentId=randomUUID(),paymentValues={name:'Actual receipt',date:'2026-10-25',sharedAccounting:'2',sharedMode:'payment',sharedGroup:g,sharedKey:reported,sharedRevision:reported,fundingAmount:'100.00',shareAmount:'0.00',account,category:'category-food',funding:'cash',direction:'in'};
 await post(paymentId,'shared',paymentValues);
 const cashBefore=(await db.query("SELECT salapiya_p2.balance($1,$2,'9999-12-31')::text AS n",[profile,account])).rows[0].n;
 await ok(a,'resolve',{settlement:reported,state:'confirmed'});
 const cleared=randomUUID();await post(cleared,'shared',{...paymentValues,sharedMode:'clear',paymentSource:paymentId});
 await ok(a,'resolve',{settlement:reported,state:'reversed',reason:'Recipient corrected group receipt evidence'});
 await post(randomUUID(),'shared',{...paymentValues,sharedMode:'unclear',paymentSource:cleared,reason:'Restore private clearing, keep actual cash'});
 assert.equal((await db.query("SELECT salapiya_p2.balance($1,$2,'9999-12-31')::text AS n",[profile,account])).rows[0].n,cashBefore);
 const replacement=randomUUID();await ok(a,'report',{sender:person,recipient:pa,date:'2026-10-25',amount:'10000',mode:'selected',allocations:{[source]:{revision:source,amount:'10000'}},acknowledge:false},replacement);
 const reassigned=randomUUID();await post(reassigned,'shared',{...paymentValues,sharedKey:replacement,sharedRevision:replacement,source:paymentId,sourceVersion:'1',reason:'Reuse identical actual money from the closed report'});
 const replacementPlan=JSON.parse((await db.query('SELECT plan FROM p2_command WHERE id=$1',[reassigned])).rows[0].plan);
 assert.equal(replacementPlan.revision.actionId,paymentId);assert.equal(replacementPlan.revision.previous,paymentId);
 assert.equal((await db.query("SELECT salapiya_p2.balance($1,$2,'9999-12-31')::text AS n",[profile,account])).rows[0].n,cashBefore);
 const untouched=(await asUser(b,tx=>tx.query('SELECT * FROM p2_command'))).rows.length;
 assert.equal(untouched,0);
 await assert.rejects(asUser(b,tx=>tx.query('SELECT * FROM salapiya_p2.posting')),/permission denied/);
});
test('old-archive original receipt review is actor-scoped and never recreates missing commands',async()=>{
 const original=(await asUser(a,tx=>tx.query('SELECT p3_review_command($1) AS r',[bill]))).rows[0].r;
 assert.equal(original.outcome,'accepted');assert.equal(original.id,bill);assert.equal(original.owner_id,a);
 assert.equal((await asUser(b,tx=>tx.query('SELECT p3_review_command($1) AS r',[bill]))).rows[0].r.outcome,'missing');
 assert.equal((await asUser(a,tx=>tx.query('SELECT p3_review_command($1) AS r',[randomUUID()]))).rows[0].r.outcome,'missing');
});
test('ownership transfer, archive and departure require current roles without peer takeover',async()=>{
 await no(a,'leave',{participant:pa,reason:'Owner cannot abandon administration'});
 await ok(a,'transfer',{participant:pm,reason:'Explicit active registered successor'});
 await no(a,'archive',{archived:true,reason:'Former owner is no longer administrator'});
 await ok(outsider,'archive',{archived:true,reason:'Explicit group freeze'});
 await no(a,'bill',{name:'Archived write',date:'2026-10-25',total:'1',paid:{[pa]:'1'},shares:{[pa]:'1'},method:'exact'});
 await ok(outsider,'transfer',{participant:pa,reason:'Return administration explicitly'});
 await ok(a,'archive',{archived:false,reason:'Resume group'});
 await ok(outsider,'leave',{participant:pm,reason:'Retain permitted history'});
 assert.equal((await doc()).people[pm].active,false);
});
test('provider owner loss archives administration, retains immutable shared facts and removes deleted audience',async()=>{
 const before=await doc();await db.query('UPDATE auth.users SET deleted_at=now() WHERE id=$1',[a]);
 const after=await doc();assert.equal(after.archived,true);assert.equal(after.people[pa].kind,'deleted');assert.equal(after.people[pa].user,null);
 assert.deepEqual(after.bills,before.bills);assert.equal((await db.query('SELECT * FROM p3_group WHERE owner_id=$1',[a])).rows.length,0);
 await assert.rejects(submit(a,'archive',{archived:false,reason:'Stale deleted owner'}),/current session/);
});

// Group admins (0.8): a household of its own, so the group above stays as it is.
const k=randomUUID(),m=randomUUID(),n=randomUUID(),r=randomUUID();
for(const id of [k,m,n,r]){
 await db.query('INSERT INTO auth.users VALUES($1,$2,now(),NULL,NULL)',[id,id+'@example.test']);
 await db.query('INSERT INTO auth.sessions VALUES($1,$1)',[id]);
 await db.query('INSERT INTO p2_profile VALUES($1,$2,$3,0)',[randomUUID(),id,'P3 admins']);
}
const h=randomUUID(),pk=randomUUID(),pmm=randomUUID(),pn=randomUUID(),pr=randomUUID(),pl=randomUUID();
let hv=0;
async function at(user,op,values={},id=randomUUID(),v=hv){
 const payload=JSON.stringify({contract:3,group:h,op,version:v,values});
 const result=(await asUser(user,tx=>tx.query('SELECT p3_submit_command($1,$2) AS r',[id,payload]))).rows[0].r;
 if(result.outcome==='accepted')hv=Math.max(hv,result.version);
 return result;
}
const yes=async(...args)=>{const x=await at(...args);assert.equal(x.outcome,'accepted',x.reason);return x;};
const nope=async(reason,...args)=>{const x=await at(...args);assert.equal(x.outcome,'rejected');if(reason)assert.equal(x.reason,reason);return x;};
const house=async()=>(await db.query('SELECT document FROM salapiya_p3.groups WHERE id=$1',[h])).rows[0].document;
const owes=async(from,to,bill=null)=>(await db.query('SELECT salapiya_p3.due(salapiya_p3.edges(document),$2,$3,$4)::text AS d FROM salapiya_p3.groups WHERE id=$1',[h,from,to,bill])).rows[0].d;
const memberRole=async user=>(await db.query('SELECT role FROM p8_member WHERE group_id=$1 AND member_id=$2',[h,user])).rows[0]?.role;
async function welcome(by,user,participant,display){
 const token=randomBytes(32).toString('hex');
 await yes(by,'invite',{email:user+'@example.test',hash:hash(token)});
 await yes(user,'accept',{token,consent:true,display,participant});
}
// Moves a payment's report back in time, the way three real days would. The
// triggers guard stored events, so they're off for this one update only.
async function reportedAgo(payment,interval){
 await db.exec('ALTER TABLE salapiya_p3.groups DISABLE TRIGGER p3_group_source_constraints;ALTER TABLE salapiya_p3.groups DISABLE TRIGGER p3_group_event');
 await db.query(`UPDATE salapiya_p3.groups SET document=jsonb_set(document,ARRAY['settlements',$2,'events','0','at'],to_jsonb((clock_timestamp()-$3::interval)::text)) WHERE id=$1`,[h,payment,interval]);
 await db.exec('ALTER TABLE salapiya_p3.groups ENABLE TRIGGER p3_group_source_constraints;ALTER TABLE salapiya_p3.groups ENABLE TRIGGER p3_group_event');
}
const split=(paid,shares)=>({name:'Shared',date:'2026-11-07',total:String(Object.values(paid).reduce((x,y)=>x+Number(y),0)),paid,shares,method:'exact'});
let behalf,ownPayment,lateSender,lolo;

test('admins: only the main admin makes or removes one; admins invite, add and rename people; the rest stays the main admin\'s',async()=>{
 await yes(k,'create',{name:'Household',participant:pk,display:'Kuya'});
 await welcome(k,m,pmm,'Ate');await welcome(k,n,pn,'Bunso');await welcome(k,r,pr,'Brother 1');
 await yes(k,'manual',{participant:pl,name:'Lolo'});
 assert.equal((await house()).admins,undefined,'A group from before has no admins');
 assert.equal(await memberRole(m),'member');
 await nope('Main admin required',n,'role',{participant:pmm,admin:true});
 await nope('Choose an active registered member',k,'role',{participant:pl,admin:true});
 await nope('Choose an active registered member',k,'role',{participant:pk,admin:true});
 await nope('Role unchanged',k,'role',{participant:pmm,admin:false});
 await yes(k,'role',{participant:pmm,admin:true});
 let d=await house();
 assert.deepEqual(d.admins,[pmm]);assert.equal(d.people[pmm].intervals.at(-1).admin,true);assert.ok(d.people[pmm].intervals.at(-1).adminAt);
 assert.deepEqual({op:d.activity.at(-1).op,participant:d.activity.at(-1).participant,admin:d.activity.at(-1).admin},{op:'role',participant:pmm,admin:true});
 assert.equal(await memberRole(m),'admin');
 await nope('Role unchanged',k,'role',{participant:pmm,admin:true});
 await nope('Main admin required',m,'role',{participant:pn,admin:true});
 // What changes hands: invitations and people who aren't registered.
 const token=randomBytes(32).toString('hex'),invitation=randomUUID();
 await yes(m,'invite',{email:'later@example.test',hash:hash(token)},invitation);
 await yes(m,'revoke',{invitation});
 await nope('Admin required',n,'invite',{email:'nope@example.test',hash:hash(randomBytes(32).toString('hex'))});
 await nope('Admin required; participant limit 100',n,'manual',{participant:randomUUID(),name:'Not mine to add'});
 const tita=randomUUID();await yes(m,'manual',{participant:tita,name:'Tita'});
 await yes(m,'rename',{name:'Our household'});
 d=await house();assert.equal(d.name,'Our household');
 assert.deepEqual([d.activity.at(-1).from,d.activity.at(-1).to],['Household','Our household']);
 await yes(m,'rename',{participant:pl,name:'Lolo Ben'});
 d=await house();assert.equal(d.people[pl].name,'Lolo Ben');assert.equal(d.activity.at(-1).participant,pl);
 await nope('Name unchanged',m,'rename',{participant:pl,name:'Lolo Ben'});
 await nope('Rename someone who isn\'t registered',m,'rename',{participant:pr,name:'Not theirs to rename'});
 await nope('Admin required',n,'rename',{name:'A member can\'t'});
 await nope('Unsupported group fields',m,'rename',{name:'Extra',reason:'no'});
 // What stays the main admin's.
 await nope('Transfer ownership before exit; current authority required',m,'remove',{participant:pn,reason:'Not an admin\'s call'});
 await nope('Owner required',m,'archive',{archived:true,reason:'Not an admin\'s call'});
 await nope('Transfer to an active registered member',m,'transfer',{participant:pmm,reason:'No'});
 await yes(k,'archive',{archived:true,reason:'Pause'});
 await nope('Group is archived',m,'rename',{name:'While archived'});
 await nope('Group is archived',k,'role',{participant:pn,admin:true});
 await yes(k,'archive',{archived:false,reason:'Resume'});
 assert.equal((await house()).people[tita].kind,'manual');
});

test('confirming for the recipient: an admin at once, their own payment included; a member only after three days, by server time',async()=>{
 await yes(r,'bill',split({[pr]:'900'},{[pmm]:'300',[pn]:'300',[pr]:'300'}));
 behalf=randomUUID();await yes(n,'report',{sender:pn,recipient:pr,date:'2026-11-07',amount:'300',mode:'full'},behalf);
 const values={settlement:behalf,state:'confirmed',reason:'He told me he got it',acknowledge:true,onBehalf:true};
 await nope('Required text: reason',m,'resolve',{...values,reason:' '});
 await nope('Acknowledge the recipient has not confirmed',m,'resolve',{...values,acknowledge:false});
 await nope('Unsupported group fields',m,'resolve',{...values,extra:true});
 await nope('Recipient confirms directly',r,'resolve',values);
 assert.equal(await owes(pn,pr),'300');
 await yes(m,'resolve',values);
 let s=(await house()).settlements[behalf];
 assert.equal(s.state,'confirmed');
 assert.deepEqual({onBehalf:s.events.at(-1).onBehalf,by:s.events.at(-1).by,as:s.events.at(-1).as,reason:s.events.at(-1).reason,actor:s.events.at(-1).actor},{onBehalf:pr,by:pmm,as:'admin',reason:'He told me he got it',actor:m});
 assert.equal(await owes(pn,pr),'0','It counts in balances');
 await nope('Invalid settlement transition',m,'resolve',values);
 // An admin's own payment.
 ownPayment=randomUUID();await yes(m,'report',{sender:pmm,recipient:pr,date:'2026-11-07',amount:'300',mode:'full'},ownPayment);
 await nope('Admin, or the sender after three days pending, required',n,'resolve',{...values,settlement:ownPayment});
 await yes(m,'resolve',{...values,settlement:ownPayment,reason:'I sent it by GCash'});
 s=(await house()).settlements[ownPayment];
 assert.deepEqual([s.state,s.events.at(-1).by,s.events.at(-1).as],['confirmed',pmm,'admin']);
 // A member who sent it: only after three days, by the server's clock.
 await yes(r,'bill',split({[pr]:'600'},{[pn]:'300',[pr]:'300'}));
 lateSender=randomUUID();await yes(n,'report',{sender:pn,recipient:pr,date:'2026-11-07',amount:'300',mode:'full'},lateSender);
 const late={...values,settlement:lateSender,reason:'I paid him in cash'};
 await nope('Admin, or the sender after three days pending, required',n,'resolve',late);
 await reportedAgo(lateSender,'2 days 23 hours');
 await nope('Admin, or the sender after three days pending, required',n,'resolve',late);
 await reportedAgo(lateSender,'3 days 1 minute');
 await yes(n,'resolve',late);
 s=(await house()).settlements[lateSender];
 assert.deepEqual([s.state,s.events.at(-1).by,s.events.at(-1).as,s.events.at(-1).onBehalf],['confirmed',pn,'sender',pr]);
 // Someone who isn't registered keeps §36's path, now for admins too.
 await yes(k,'bill',split({[pl]:'400'},{[pl]:'200',[pn]:'200'}));
 lolo=randomUUID();await yes(n,'report',{sender:pn,recipient:pl,date:'2026-11-07',amount:'200',mode:'full'},lolo);
 await nope('Unregistered recipient uses manual confirmation',m,'resolve',{...values,settlement:lolo});
 await nope('Recipient authority required',n,'resolve',{settlement:lolo,state:'confirmed',acknowledge:true});
 await nope('Manual receipt is unverified; explicit acknowledgement required',m,'resolve',{settlement:lolo,state:'confirmed',acknowledge:false});
 await yes(m,'resolve',{settlement:lolo,state:'confirmed',acknowledge:true});
 s=(await house()).settlements[lolo];assert.deepEqual([s.state,s.manual,s.events.at(-1).actor],['confirmed',true,m]);
 await yes(m,'bill',split({[pmm]:'200'},{[pl]:'200'}));
 await nope('Sender authority required',n,'report',{sender:pl,recipient:pmm,date:'2026-11-07',amount:'200',mode:'full'});
 await yes(m,'report',{sender:pl,recipient:pmm,date:'2026-11-07',amount:'200',mode:'full'});
});

test('the recipient confirms it themselves, or says it isn\'t right and it goes back to disputed',async()=>{
 await nope('Recipient authority required',n,'resolve',{settlement:behalf,state:'disputed',reason:'The sender can\'t answer for him'});
 await yes(r,'resolve',{settlement:behalf,state:'confirmed'});
 let s=(await house()).settlements[behalf];
 assert.equal(s.state,'confirmed');assert.equal(s.events.at(-1).actor,r);assert.equal(s.events.at(-1).onBehalf,undefined);
 assert.equal(await owes(pn,pr),'0');
 // Once he's confirmed it himself it's an ordinary confirmed payment again.
 await nope('Invalid settlement transition',r,'resolve',{settlement:behalf,state:'disputed',reason:'Too late for this path'});
 await nope('Invalid settlement transition',r,'resolve',{settlement:behalf,state:'confirmed'});
 assert.equal(await owes(pmm,pr),'0');
 await nope('Required text: reason',r,'resolve',{settlement:ownPayment,state:'disputed',reason:''});
 await yes(r,'resolve',{settlement:ownPayment,state:'disputed',reason:'I never got this'});
 s=(await house()).settlements[ownPayment];
 assert.equal(s.state,'disputed');assert.equal(s.amount,'300');
 assert.equal(await owes(pmm,pr),'300','A dispute takes it out of balances');
 await nope('Invalid settlement transition',m,'resolve',{settlement:ownPayment,state:'confirmed',reason:'Again',acknowledge:true,onBehalf:true});
 await yes(m,'resolve',{settlement:ownPayment,state:'cancelled',reason:'Logging it again'});
 assert.equal((await house()).settlements[ownPayment].state,'cancelled');
});

test('confirming for someone runs the same source and balance checks as the recipient\'s own confirmation',async()=>{
 const bill=randomUUID();await yes(r,'bill',split({[pr]:'1000'},{[pn]:'500',[pr]:'500'}),bill);
 const revision=(await house()).bills[bill].revisions.at(-1).id;
 const changed=randomUUID();
 await yes(n,'report',{sender:pn,recipient:pr,date:'2026-11-07',mode:'selected',amount:'500',allocations:{[bill]:{amount:'500',revision}}},changed);
 await yes(r,'correct',{bill,revision,reason:'Fixed the date',...split({[pr]:'1000'},{[pn]:'500',[pr]:'500'}),date:'2026-11-06'});
 const direct=await nope(null,r,'resolve',{settlement:changed,state:'confirmed'});
 const forThem=await nope(null,m,'resolve',{settlement:changed,state:'confirmed',reason:'He said yes',acknowledge:true,onBehalf:true});
 assert.equal(direct.reason,'Payment source changed; cancel and review');assert.equal(forThem.reason,direct.reason);
 await yes(n,'resolve',{settlement:changed,state:'cancelled',reason:'Bill changed'});
 // Owed on the bill, but less overall once Bunso pays for Brother 1's share elsewhere.
 const current=(await house()).bills[bill].revisions.at(-1).id;
 const payment=randomUUID();
 await yes(n,'report',{sender:pn,recipient:pr,date:'2026-11-07',mode:'selected',amount:'500',allocations:{[bill]:{amount:'500',revision:current}}},payment);
 await yes(n,'bill',split({[pn]:'300'},{[pr]:'300'}));
 const direct2=await nope(null,r,'resolve',{settlement:payment,state:'confirmed'});
 const forThem2=await nope(null,m,'resolve',{settlement:payment,state:'confirmed',reason:'He said yes',acknowledge:true,onBehalf:true});
 assert.equal(direct2.reason,'Relationship changed; review advance');assert.equal(forThem2.reason,direct2.reason);
});

test('a removed or departed admin loses their rights and comes back as a member; handing over takes the new main admin off the list',async()=>{
 await yes(k,'role',{participant:pn,admin:true});
 assert.equal(await memberRole(n),'admin');
 await yes(n,'leave',{participant:pn,reason:'Moving out'});
 let d=await house();assert.ok(!d.admins.includes(pn));assert.equal(await memberRole(n),undefined);
 await nope('Current membership required',n,'invite',{email:'x@example.test',hash:hash(randomBytes(32).toString('hex'))});
 await welcome(m,n,pn,'Bunso');
 assert.equal(await memberRole(n),'member');
 await nope('Admin required',n,'invite',{email:'y@example.test',hash:hash(randomBytes(32).toString('hex'))});
 await yes(k,'role',{participant:pmm,admin:false});
 assert.equal(await memberRole(m),'member');
 await nope('Admin required',m,'invite',{email:'z@example.test',hash:hash(randomBytes(32).toString('hex'))});
 await nope('Admin required',m,'rename',{name:'No longer'});
 await yes(k,'role',{participant:pmm,admin:true});
 await yes(k,'remove',{participant:pmm,reason:'Moved abroad'});
 d=await house();assert.ok(!d.admins.includes(pmm));
 await nope('Current membership required',m,'rename',{name:'Gone'});
 // Handing over: the new main admin leaves the list; the old one becomes a member.
 await yes(k,'role',{participant:pr,admin:true});
 await yes(k,'transfer',{participant:pr,reason:'Brother 1 runs it now'});
 d=await house();assert.equal(d.owner,pr);assert.ok(!d.admins.includes(pr));
 assert.equal(await memberRole(r),'owner');assert.equal(await memberRole(k),'member');
 await nope('Admin required',k,'rename',{name:'Not mine now'});
 await yes(r,'role',{participant:pk,admin:true});
 assert.equal(await memberRole(k),'admin');
});

// Groups as a shared space (0.8): tools, and the plan and repeating-bill tags.
const t=randomUUID(),pt=randomUUID(),pu=randomUUID(),pv=randomUUID(),tu=randomUUID(),tv=randomUUID();
for(const id of [tu,tv]){
 await db.query('INSERT INTO auth.users VALUES($1,$2,now(),NULL,NULL)',[id,id+'@example.test']);
 await db.query('INSERT INTO auth.sessions VALUES($1,$1)',[id]);
 await db.query('INSERT INTO p2_profile VALUES($1,$2,$3,0)',[randomUUID(),id,'P3 tools']);
}
let tvn=0;
async function on(user,op,values={},id=randomUUID(),v=tvn,group=t){
 const payload=JSON.stringify({contract:3,group,op,version:v,values});
 const result=(await asUser(user,tx=>tx.query('SELECT p3_submit_command($1,$2) AS r',[id,payload]))).rows[0].r;
 if(result.outcome==='accepted'&&group===t)tvn=Math.max(tvn,result.version);
 return result;
}
const sure=async(...args)=>{const x=await on(...args);assert.equal(x.outcome,'accepted',x.reason);return x;};
const refused=async(reason,...args)=>{const x=await on(...args);assert.equal(x.outcome,'rejected');assert.equal(x.reason,reason);return x;};
const space=async()=>(await db.query('SELECT document FROM salapiya_p3.groups WHERE id=$1',[t])).rows[0].document;
const sorted=v=>JSON.stringify((function s(x){return Array.isArray(x)?x.map(s):x&&typeof x==='object'?Object.fromEntries(Object.keys(x).sort().map(k=>[k,s(x[k])])):x;})(v));
async function list(user,p,group=t){
 const payload=sorted({contract:8,op:'put',target:'list',scope:'group',profile:'',group,list:'',record:'',kind:'',expectedVersion:0,fields:null,archived:null,done:null,recordedAt:new Date().toISOString(),...p});
 const x=(await asUser(user,tx=>tx.query('SELECT public.p8_apply($1,$2) AS r',[randomUUID(),payload]))).rows[0].r;
 assert.equal(x.outcome,'accepted',x.reason);return x;
}
const planFields={name:'Renovation',target:'500000',shareMode:'equal',shares:'',notes:'',keepers:'',keeperMode:'equal',start:'',budget:'',budgets:''};
const rentFields={title:'Rent',amount:'18000',payer:pt,split:'equal',repeat:'monthly',day:'5',category:'',notes:'',start:'2026-11-01',shares:''};
const cost=(paid,shares)=>({name:'Tiles',date:'2026-11-20',total:String(Object.values(paid).reduce((x,y)=>x+Number(y),0)),paid,shares,method:'exact'});
let plan,rent;

test('tools: chosen when the group is made, switched by admins only, and never off while they hold something',async()=>{
 await refused('Unsupported tools',tu,'create',{name:'Bad',participant:pt,display:'Ate',tools:['wallet']},randomUUID(),0,randomUUID());
 await refused('Unsupported tools',tu,'create',{name:'Bad',participant:pt,display:'Ate',tools:['lists','lists']},randomUUID(),0,randomUUID());
 await sure(tu,'create',{name:'Renovation',participant:pt,display:'Ate',tools:['plan','lists']});
 assert.deepEqual((await space()).tools,['lists','plan'],'Kept in one order');
 const plain=randomUUID();await sure(tu,'create',{name:'Just bills',participant:randomUUID(),display:'Ate'},randomUUID(),0,plain);
 assert.equal((await db.query('SELECT document FROM salapiya_p3.groups WHERE id=$1',[plain])).rows[0].document.tools,undefined,'No tools key: it only splits bills');
 const token=randomBytes(32).toString('hex');
 await sure(tu,'invite',{email:tv+'@example.test',hash:hash(token)});
 await sure(tv,'accept',{token,consent:true,display:'Bunso',participant:pu});
 await sure(tu,'manual',{participant:pv,name:'Lola'});
 await refused('Admin required',tv,'tools',{tools:['lists']});
 await refused('Tools unchanged',tu,'tools',{tools:['plan','lists']});
 await refused('Unsupported group fields',tu,'tools',{tools:['lists'],reason:'no'});
 await refused('Group changed; refresh and review',tu,'tools',{tools:['lists','tasks','plan','notes']},randomUUID(),tvn-1);
 await sure(tu,'tools',{tools:['notes','tasks','plan','lists']});
 let d=await space();
 assert.deepEqual(d.tools,['lists','tasks','plan','notes']);
 assert.deepEqual([d.activity.at(-1).op,d.activity.at(-1).tools,d.activity.at(-1).from],['tools',['lists','tasks','plan','notes'],['lists','plan']]);
 // An admin can switch too.
 await sure(tu,'role',{participant:pu,admin:true});
 await sure(tv,'tools',{tools:['lists','tasks','plan']});
 await sure(tv,'tools',{tools:['lists','tasks','plan','notes']});
 // A tool with an open task, an open list or an unfinished plan stays on.
 const tasks=randomUUID(),task=randomUUID();
 await list(tv,{list:tasks,record:tasks,kind:'groupTasks',fields:{name:'Tasks'}});
 await list(tv,{target:'item',list:tasks,record:task,kind:'groupTasks',fields:{title:'Measure the kitchen',assignee:pv,due:'',notes:'',position:'',priority:'normal'}});
 await refused('Tool in use',tu,'tools',{tools:['lists','plan','notes']});
 await list(tv,{op:'tick',target:'item',list:tasks,record:task,kind:'groupTasks',done:true});
 await sure(tu,'tools',{tools:['lists','plan','notes']});
 await sure(tu,'tools',{tools:['lists','tasks','plan','notes']});
 plan=randomUUID();await list(tu,{list:plan,record:plan,kind:'groupPlan',fields:planFields});
 await refused('Tool in use',tu,'tools',{tools:['lists','tasks','notes']});
 // Polls & Questions (Simpler groups): the fifth tool, kept last, and on while a poll or question is open.
 await refused('Unsupported tools',tu,'tools',{tools:['lists','tasks','plan','notes','polls','polls']});
 await sure(tu,'tools',{tools:['polls','lists','tasks','plan','notes']});
 assert.deepEqual((await space()).tools,['lists','tasks','plan','notes','polls']);
 const ask=randomUUID();
 await list(tv,{list:ask,record:ask,kind:'groupQuestion',fields:{name:'Who has the ladder?',details:'',answer:'',files:''}});
 await refused('Tool in use',tu,'tools',{tools:['lists','tasks','plan','notes']});
 await list(tv,{op:'archive',list:ask,record:ask,kind:'groupQuestion',expectedVersion:1,archived:true});
 await sure(tu,'tools',{tools:['lists','tasks','plan','notes']});
 await sure(tu,'archive',{archived:true,reason:'Pause'});
 await refused('Group is archived',tu,'tools',{tools:['lists']});
 await sure(tu,'archive',{archived:false,reason:'Resume'});
});

test('a plan tag on bills and payments: only this group\'s open plan, kept on a correction unless taken off',async()=>{
 const bill=randomUUID();
 await sure(tv,'bill',{...cost({[pu]:'1200'},{[pt]:'600',[pu]:'600'}),plan},bill);
 let d=await space();assert.equal(d.bills[bill].revisions.at(-1).plan,plan);
 const untagged=randomUUID();await sure(tv,'bill',cost({[pu]:'400'},{[pt]:'200',[pu]:'200'}),untagged);
 assert.equal((await space()).bills[untagged].revisions.at(-1).plan,undefined);
 await refused('Plan unavailable',tv,'bill',{...cost({[pu]:'100'},{[pu]:'100'}),plan:randomUUID()});
 await refused('Plan unavailable',tv,'bill',{...cost({[pu]:'100'},{[pu]:'100'}),plan:'Renovation'});
 await refused('Unsupported group fields',tv,'bill',{...cost({[pu]:'100'},{[pu]:'100'}),plan:7});
 // Another group's plan isn't this group's.
 const elsewhere=randomUUID();await list(r,{list:elsewhere,record:elsewhere,kind:'groupPlan',fields:planFields},h);
 await refused('Plan unavailable',tv,'bill',{...cost({[pu]:'100'},{[pu]:'100'}),plan:elsewhere});
 // A payment tagged as a contribution.
 const payment=randomUUID();
 await sure(tu,'report',{sender:pt,recipient:pu,date:'2026-11-21',amount:'20000',mode:'custom',acknowledge:true,plan},payment);
 assert.equal((await space()).settlements[payment].plan,plan);
 await sure(tv,'resolve',{settlement:payment,state:'confirmed'});
 assert.equal((await space()).settlements[payment].plan,plan,'Confirming keeps it');
 // A correction that leaves the tag out keeps it; an empty one takes it off.
 let revision=(await space()).bills[bill].revisions.at(-1).id;
 await sure(tv,'correct',{bill,revision,reason:'Right date',...cost({[pu]:'1200'},{[pt]:'600',[pu]:'600'}),date:'2026-11-19'});
 d=await space();assert.equal(d.bills[bill].revisions.at(-1).plan,plan);
 revision=d.bills[bill].revisions.at(-1).id;
 await sure(tv,'correct',{bill,revision,reason:'Not part of it',...cost({[pu]:'1200'},{[pt]:'600',[pu]:'600'}),plan:''});
 d=await space();assert.equal(d.bills[bill].revisions.at(-1).plan,undefined);assert.equal(d.bills[bill].revisions.at(-2).plan,plan,'Earlier versions keep theirs');
 revision=d.bills[bill].revisions.at(-1).id;
 await sure(tv,'correct',{bill,revision,reason:'It was after all',...cost({[pu]:'1200'},{[pt]:'600',[pu]:'600'}),plan});
 // A finished (archived) plan takes nothing new, but its bills keep it.
 const v=(await db.query('SELECT version FROM p8_list WHERE id=$1',[plan])).rows[0].version;
 await list(tu,{op:'archive',list:plan,record:plan,kind:'groupPlan',expectedVersion:v,archived:true});
 await refused('Plan unavailable',tv,'bill',{...cost({[pu]:'100'},{[pu]:'100'}),plan});
 await refused('Plan unavailable',tu,'report',{sender:pt,recipient:pu,date:'2026-11-21',amount:'100',mode:'custom',acknowledge:true,plan});
 revision=(await space()).bills[bill].revisions.at(-1).id;
 await sure(tv,'correct',{bill,revision,reason:'Amount',...cost({[pu]:'1300'},{[pt]:'650',[pu]:'650'})});
 assert.equal((await space()).bills[bill].revisions.at(-1).plan,plan);
});

test('a keeper logs a contribution a registered member gave: confirmed at once, and only its sender may dispute it',async()=>{
 await sure(tu,'role',{participant:pu,admin:false});
 const plan2=randomUUID();await list(tu,{list:plan2,record:plan2,kind:'groupPlan',fields:planFields});
 const pay=(sender,recipient,extra={})=>({sender,recipient,date:'2026-11-27',amount:'537777',mode:'custom',acknowledge:true,plan:plan2,...extra});
 // Bunso (a member) got it from Ate and logs it: confirmed, and says who logged it.
 const got=randomUUID();
 await sure(tv,'report',pay(pt,pu),got);
 let s=(await space()).settlements[got];
 assert.equal(s.state,'confirmed');
 assert.deepEqual([s.sender,s.recipient,s.plan],[pt,pu,plan2]);
 assert.equal(s.events[0].loggedBy,'recipient');assert.equal(s.events[0].actor,tv);assert.equal(s.events.at(-1).state,'confirmed');
 // Not the recipient and not an admin: refused. Not a contribution: refused.
 await refused('Sender authority required',tv,'report',pay(pt,pv));
 const untagged=pay(pt,pu);delete untagged.plan;
 await refused('Sender authority required',tv,'report',untagged);
 // The main admin logs one for Bunso to Lola: it waits for Lola's answer.
 const forLola=randomUUID();
 await sure(tu,'report',pay(pu,pv),forLola);
 s=(await space()).settlements[forLola];
 assert.equal(s.state,'pending');assert.equal(s.events[0].loggedBy,undefined);
 // Ate, its sender, disputes the one Bunso logged; it leaves balances.
 await refused('Required text: reason',tu,'resolve',{settlement:got,state:'disputed'});
 await sure(tu,'resolve',{settlement:got,state:'disputed',reason:'I gave it in December'});
 assert.equal((await space()).settlements[got].state,'disputed');
 // A payment its sender logged can't be disputed by its sender.
 const own=randomUUID();
 await sure(tu,'report',pay(pt,pu),own);
 await refused('Recipient authority required',tu,'resolve',{settlement:own,state:'disputed',reason:'Mine'});
});

test('a repeating bill\'s period takes one bill, and nothing adds itself',async()=>{
 rent=randomUUID();await list(tv,{list:rent,record:rent,kind:'billTemplate',fields:rentFields});
 assert.equal(Object.values((await space()).bills).filter(b=>b.revisions.at(-1).template).length,0,'Saving a repeating bill adds no bill');
 const november=`${rent}:2026-11-05`,first=randomUUID();
 await sure(tu,'bill',{...cost({[pt]:'18000'},{[pt]:'9000',[pu]:'9000'}),template:november},first);
 assert.equal((await space()).bills[first].revisions.at(-1).template,november);
 await refused('Already added for this period',tv,'bill',{...cost({[pu]:'18000'},{[pt]:'9000',[pu]:'9000'}),template:november});
 await refused('Repeating bill unavailable',tv,'bill',{...cost({[pu]:'18000'},{[pt]:'9000',[pu]:'9000'}),template:`${randomUUID()}:2026-11-05`});
 await refused('Repeating bill unavailable',tv,'bill',{...cost({[pu]:'18000'},{[pt]:'9000',[pu]:'9000'}),template:'rent:november'});
 await sure(tv,'bill',{...cost({[pu]:'18000'},{[pt]:'9000',[pu]:'9000'}),template:`${rent}:2026-12-05`});
 // Correcting the period's bill keeps its tag, and doesn't count as a second.
 const revision=(await space()).bills[first].revisions.at(-1).id;
 await sure(tu,'correct',{bill:first,revision,reason:'Water too',...cost({[pt]:'18500'},{[pt]:'9250',[pu]:'9250'})});
 assert.equal((await space()).bills[first].revisions.at(-1).template,november);
});

test('invite codes (R18): admins make and turn them off, anyone signed in joins at once, and guesses are limited',async()=>{
 const g2=randomUUID();let v2=0;
 const users=[];
 for(let i=0;i<4;i++){
   const id=randomUUID();users.push(id);
   await db.query('INSERT INTO auth.users VALUES($1,$2,now(),NULL,NULL)',[id,id+'@example.test']);
   await db.query('INSERT INTO auth.sessions VALUES($1,$1)',[id]);
   await db.query('INSERT INTO p2_profile VALUES($1,$2,$3,0)',[randomUUID(),id,'Codes synthetic']);
 }
 const [main,joiner,guesser,late]=users;
 const send=async(user,op,values={},id=randomUUID())=>{
   const payload=JSON.stringify({contract:3,group:g2,op,version:v2,values});
   const r=(await asUser(user,tx=>tx.query('SELECT p3_submit_command($1,$2) AS r',[id,payload]))).rows[0].r;
   if(r.outcome==='accepted')v2=Math.max(v2,r.version);
   return r;
 };
 const yes2=async(...x)=>{const r=await send(...x);assert.equal(r.outcome,'accepted',r.reason);return r;};
 const no2=async(reason,...x)=>{const r=await send(...x);assert.equal(r.outcome,'rejected');assert.equal(r.reason,reason);return r;};
 const look=async(user,code)=>(await asUser(user,tx=>tx.query('SELECT p3_review_join_code($1) AS r',[code]))).rows[0].r;
 const join=async(user,code,{id=randomUUID(),participant=randomUUID(),consent=true,display='Joiner'}={})=>
   (await asUser(user,tx=>tx.query('SELECT p3_join_with_code($1,$2,$3,$4,$5) AS r',[id,code,display,participant,consent]))).rows[0].r;
 const space=async()=>(await db.query('SELECT document FROM salapiya_p3.groups WHERE id=$1',[g2])).rows[0].document;
 const pmain=randomUUID();
 await yes2(main,'create',{name:'Codes group',participant:pmain,display:'Main'});
 // The device sends only the hash; the document never holds it.
 const code='K7M2QXP',made=randomUUID();
 await no2('Invalid invite code',main,'code',{hash:'abc'});
 await no2('Unsupported group fields',main,'code',{hash:hash(code),code});
 await yes2(main,'code',{hash:hash(code)},made);
 let d=await space();
 assert.equal(d.codes[made].by,pmain);assert.deepEqual(d.codes[made].joined,[]);assert.equal(d.codes[made].off,null);
 assert.equal(JSON.stringify(d).includes(hash(code)),false,'No hash in the document');
 assert.equal(d.activity.at(-1).op,'code');assert.equal(d.activity.at(-1).code,made);
 // Typed loosely, it's found; the joiner sees the name and counts, no records.
 const seen=await look(joiner,' k7m-2qxp ');
 assert.equal(seen.outcome,'found');assert.equal(seen.name,'Codes group');assert.equal(seen.people,1);
 assert.equal(seen.by,'Main');assert.equal(seen.member,false);assert.equal(seen.document,undefined);
 // Consent first, then they're in at once, as a member.
 const pj=randomUUID(),jid=randomUUID();
 let r=await join(joiner,code,{participant:pj,consent:false});
 assert.equal(r.reason,'Agree to what joining shares first');
 r=await join(joiner,'K7M 2QXP',{id:jid,participant:pj});
 assert.equal(r.outcome,'accepted',r.reason);assert.equal(r.group_id,g2);
 // The same id again answers from the receipt, which keeps no code.
 assert.deepEqual(await join(joiner,'k7m2qxp',{id:jid,participant:pj}),r);
 const receipt=(await db.query('SELECT payload FROM salapiya_p3.receipt WHERE actor=$1 AND id=$2',[joiner,jid])).rows[0].payload;
 assert.equal(JSON.stringify(receipt).includes(code),false);assert.equal(receipt.values.code,hash(code));
 d=await space();v2=d.version;
 assert.equal(d.people[pj].user,joiner);assert.equal(d.people[pj].kind,'registered');
 assert.equal(d.people[pj].intervals.at(-1).role,'member');assert.equal(d.people[pj].intervals.at(-1).code,made);
 assert.deepEqual(d.codes[made].joined,[pj]);
 assert.deepEqual([d.activity.at(-1).op,d.activity.at(-1).participant,d.activity.at(-1).code],['join',pj,made]);
 assert.equal((await db.query('SELECT uses FROM salapiya_p3.join_code WHERE id=$1',[made])).rows[0].uses,1);
 assert.equal((await db.query('SELECT count(*)::int AS n FROM p3_group WHERE owner_id=$1 AND group_id=$2',[joiner,g2])).rows[0].n,1,'Their snapshot is there');
 assert.equal((await join(joiner,code)).reason,'Already an active member');
 assert.equal((await look(joiner,code)).member,true);
 // `join` isn't a group command.
 await no2('Unsupported group fields',late,'join',{code});
 // A member can't make or turn off codes.
 await no2('Admin required',joiner,'code',{hash:hash('ABCDEFG')});
 await no2('Admin required',joiner,'codeoff',{code:made});
 // A code never claims someone who isn't registered.
 const pm2=randomUUID();
 await yes2(main,'manual',{participant:pm2,name:'Not registered'});
 assert.equal((await join(late,code,{participant:pm2})).reason,'Identity claim requires review');
 // Turned off: the same answer as a code that never was.
 await yes2(main,'codeoff',{code:made});
 d=await space();assert.equal(d.codes[made].offBy,pmain);assert.ok(d.codes[made].off);assert.equal(d.activity.at(-1).op,'codeoff');
 assert.equal((await look(late,code)).reason,'Invite code unavailable');
 assert.equal((await join(late,code)).reason,'Invite code unavailable');
 assert.equal((await look(late,'AAAA222')).reason,'Invite code unavailable');
 await no2('Invite code unavailable',main,'codeoff',{code:made});
 // Ended after 7 days: refused.
 const old='ZZZZ222',oldId=randomUUID();
 await yes2(main,'code',{hash:hash(old)},oldId);
 const span=(await db.query("SELECT extract(epoch FROM expires-made)::int AS s FROM salapiya_p3.join_code WHERE id=$1",[oldId])).rows[0].s;
 assert.equal(span,7*24*3600);
 await db.query("UPDATE salapiya_p3.join_code SET made=now()-interval '8 days',expires=now()-interval '1 second' WHERE id=$1",[oldId]);
 assert.equal((await join(late,old)).reason,'Invite code unavailable');
 // An admin makes one; once they're no longer an admin, it stops working.
 await yes2(main,'role',{participant:pj,admin:true});
 const adminCode='HJKM345',adminId=randomUUID();
 await yes2(joiner,'code',{hash:hash(adminCode)},adminId);
 assert.equal((await look(late,adminCode)).outcome,'found');
 await yes2(main,'role',{participant:pj,admin:false});
 assert.equal((await look(late,adminCode)).reason,'Invite code unavailable');
 // Five open codes at most.
 for(const c of ['NPQR234','STUV234','WXYZ234','ABCD234'])await yes2(main,'code',{hash:hash(c)});
 await no2('Five codes are open; turn one off first',main,'code',{hash:hash('EFGH234')});
 // Guessing: 10 failed tries an hour, then not even the right code is looked up.
 for(let i=0;i<10;i++)assert.equal((await look(guesser,`GUESS${String(i).padStart(2,'2').replace(/[01]/g,'3')}`)).reason,'Invite code unavailable');
 assert.equal((await look(guesser,'NPQR234')).reason,'Too many tries');
 assert.equal((await join(guesser,'NPQR234')).reason,'Too many tries');
 // An hour later they can try again.
 await db.query("UPDATE salapiya_p3.join_try SET at=at-interval '61 minutes' WHERE actor=$1",[guesser]);
 assert.equal((await look(guesser,'NPQR234')).outcome,'found');
 // An archived group's codes stop working.
 await yes2(main,'archive',{archived:true,reason:'Done'});
 assert.equal((await look(guesser,'NPQR234')).reason,'Invite code unavailable');
});

test('a code for one person (R18, my review): takes that place at once, once; admins see the email and can undo it for 7 days',async()=>{
 const g3=randomUUID();let v3=0;
 const users=[];
 for(let i=0;i<4;i++){
   const id=randomUUID();users.push(id);
   await db.query('INSERT INTO auth.users VALUES($1,$2,now(),NULL,NULL)',[id,id+'@example.test']);
   await db.query('INSERT INTO auth.sessions VALUES($1,$1)',[id]);
   await db.query('INSERT INTO p2_profile VALUES($1,$2,$3,0)',[randomUUID(),id,'Place synthetic']);
 }
 const [main,lola,stranger,member]=users;
 const send=async(user,op,values={},id=randomUUID())=>{
   const payload=JSON.stringify({contract:3,group:g3,op,version:v3,values});
   const r=(await asUser(user,tx=>tx.query('SELECT p3_submit_command($1,$2) AS r',[id,payload]))).rows[0].r;
   if(r.outcome==='accepted')v3=Math.max(v3,r.version);
   return r;
 };
 const yes3=async(...x)=>{const r=await send(...x);assert.equal(r.outcome,'accepted',r.reason);return r;};
 const no3=async(reason,...x)=>{const r=await send(...x);assert.equal(r.outcome,'rejected');assert.equal(r.reason,reason);return r;};
 const look=async(user,code)=>(await asUser(user,tx=>tx.query('SELECT p3_review_join_code($1) AS r',[code]))).rows[0].r;
 const join=async(user,code,{id=randomUUID(),participant=randomUUID(),display='Joiner'}={})=>
   (await asUser(user,tx=>tx.query('SELECT p3_join_with_code($1,$2,$3,$4,true) AS r',[id,code,display,participant]))).rows[0].r;
 const claimsOf=async user=>(await asUser(user,tx=>tx.query('SELECT p3_review_place_claims($1) AS r',[g3]))).rows[0].r;
 const space=async()=>(await db.query('SELECT document FROM salapiya_p3.groups WHERE id=$1',[g3])).rows[0].document;
 const sync=async()=>{v3=(await space()).version;};
 const pmain=randomUUID(),pl=randomUUID(),pm=randomUUID();
 await yes3(main,'create',{name:'Place group',participant:pmain,display:'Main'});
 await yes3(main,'manual',{participant:pl,name:'Lola'});
 // A member joins the ordinary way, for later.
 const open='MMMM234';await yes3(main,'code',{hash:hash(open)});
 assert.equal((await join(member,open,{participant:pm,display:'Member'})).outcome,'accepted');await sync();
 // Only someone who isn't registered can have a code made for them.
 await no3('Nominate an unclaimed manual participant',main,'code',{hash:hash('PPPP234'),participant:pm});
 await no3('Nominate an unclaimed manual participant',main,'code',{hash:hash('PPPP234'),participant:randomUUID()});
 await no3('Admin required',member,'code',{hash:hash('PPPP234'),participant:pl});
 const code='KKMM234',made=randomUUID();
 await yes3(main,'code',{hash:hash(code),participant:pl},made);
 assert.equal((await space()).codes[made].for,pl);
 // The lookup says whose place it is and what taking it means.
 const seen=await look(lola,code);
 assert.equal(seen.place,'Lola');assert.match(seen.disclosure,/Google email/);
 // In at once: the place keeps its name and becomes theirs.
 const cid=randomUUID();
 const r=await join(lola,code,{id:cid,display:'Lola Santos'});
 assert.equal(r.outcome,'accepted',r.reason);assert.equal(r.place,'Lola');
 let d=await space();await sync();
 assert.deepEqual([d.people[pl].user,d.people[pl].kind,d.people[pl].name,d.people[pl].active],[lola,'registered','Lola',true]);
 assert.equal(d.people[pl].intervals.at(-1).claim,cid);
 assert.equal(d.claims[cid].participant,pl);assert.equal(d.claims[cid].name,'Lola Santos');
 assert.equal(JSON.stringify(d).includes(lola+'@example.test'),false,'No email in the document');
 assert.equal(d.activity.at(-1).op,'claim');
 assert.equal((await db.query('SELECT count(*)::int AS n FROM p3_group WHERE owner_id=$1 AND group_id=$2',[lola,g3])).rows[0].n,1);
 // It works once.
 assert.equal((await look(stranger,code)).reason,'Invite code unavailable');
 // Admins see the email; members don't.
 const pending=await claimsOf(main);
 assert.deepEqual(pending.map(c=>[c.claim,c.email,c.name]),[[cid,lola+'@example.test','Lola Santos']]);
 await assert.rejects(claimsOf(member),/Admin required/);
 await no3('Admin required',member,'unclaim',{claim:cid});
 // Undo: the place goes back to not registered, and the account loses the group.
 await yes3(main,'unclaim',{claim:cid});
 d=await space();
 assert.deepEqual([d.people[pl].user,d.people[pl].kind,d.people[pl].name,d.people[pl].active],[null,'manual','Lola',true]);
 assert.ok(d.claims[cid].undone);assert.equal(d.activity.at(-1).op,'unclaim');
 assert.equal((await db.query('SELECT count(*)::int AS n FROM p3_group WHERE owner_id=$1 AND group_id=$2',[lola,g3])).rows[0].n,0);
 assert.equal((await db.query('SELECT count(*)::int AS n FROM p8_member WHERE member_id=$1 AND group_id=$2',[lola,g3])).rows[0].n,0);
 assert.deepEqual(await claimsOf(main),[]);
 await no3('Taken place unavailable',main,'unclaim',{claim:cid});
 // A new code for Lola; this time it's her, and an admin says so.
 const again='KKMM345',cid2=randomUUID();
 await yes3(main,'code',{hash:hash(again),participant:pl});
 // The account that was undone has no place of its own, so it can try again.
 assert.equal((await join(lola,again,{id:cid2,display:'Lola'})).outcome,'accepted');await sync();
 await yes3(main,'claimok',{claim:cid2});
 assert.ok((await space()).claims[cid2].checked);
 await no3('Taken place unavailable',main,'unclaim',{claim:cid2});
 // After 7 days an unanswered one can't be undone.
 await yes3(main,'manual',{participant:randomUUID(),name:'Bunso'});
 const bunso=Object.entries((await space()).people).find(([,p])=>p.name==='Bunso')[0];
 const late='BUNS234',cid3=randomUUID();
 await yes3(main,'code',{hash:hash(late),participant:bunso});
 assert.equal((await join(stranger,late,{id:cid3})).outcome,'accepted');await sync();
 await db.query("UPDATE salapiya_p3.place_claim SET at=now()-interval '8 days',until=now()-interval '1 day' WHERE id=$1",[cid3]);
 await no3('This can no longer be undone',main,'unclaim',{claim:cid3});
 // Someone already in the group can't take another place.
 const pz=randomUUID();await yes3(main,'manual',{participant:pz,name:'Tito'});
 const tito='TTTT234';await yes3(main,'code',{hash:hash(tito),participant:pz});
 assert.equal((await join(member,tito)).reason,'Already an active member');
});
after(()=>db.close());
