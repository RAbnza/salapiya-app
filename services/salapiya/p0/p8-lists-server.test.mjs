import {PGlite} from '@electric-sql/pglite';
import {readFile,readdir} from 'node:fs/promises';
import {test,after} from 'node:test';
import assert from 'node:assert/strict';
import {randomUUID,randomBytes,createHash} from 'node:crypto';

const db=new PGlite();
await db.exec(`CREATE ROLE anon;CREATE ROLE authenticated;CREATE SCHEMA auth;
 CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $$SELECT nullif(current_setting('request.jwt.claim.sub',true),'')::uuid$$;
 CREATE FUNCTION auth.jwt() RETURNS jsonb LANGUAGE sql STABLE AS $$SELECT nullif(current_setting('request.jwt.claims',true),'')::jsonb$$;
 CREATE TABLE auth.users(id uuid PRIMARY KEY,email text,email_confirmed_at timestamptz,deleted_at timestamptz,banned_until timestamptz);
 CREATE TABLE auth.sessions(id uuid PRIMARY KEY,user_id uuid NOT NULL);
 GRANT USAGE ON SCHEMA public,auth TO authenticated,anon;`);
// The hosted publication holds exactly the nine earlier tables when this
// migration runs; build the same one so the scope guard and ADD TABLE run.
const files=(await readdir(new URL('supabase/migrations/',import.meta.url))).filter(f=>f.endsWith('.sql')).sort();
for(const file of files){
 if(file==='20261107004500_p8_lists.sql')
  await db.exec('CREATE PUBLICATION powersync FOR TABLE public.p0_profile,public.p0_accepted,public.p2_profile,public.p2_command,public.p3_group,public.p3_resource,public.p3_private_review,public.p5_command,public.p7_sync_session');
 await db.exec(await readFile(new URL('supabase/migrations/'+file,import.meta.url),'utf8'));
}
const fixture=JSON.parse(await readFile(new URL('../../../contracts/salapiya/p8_lists.json',import.meta.url),'utf8'));

const users={},profiles={};
for(const name of ['a','b','c','d']){
 const id=randomUUID(),profile=randomUUID();users[name]=id;profiles[name]=profile;
 await db.query('INSERT INTO auth.users VALUES($1,$2,now(),NULL,NULL)',[id,id+'@example.test']);
 await db.query('INSERT INTO auth.sessions VALUES($1,$1)',[id]);
 await db.query('INSERT INTO p2_profile VALUES($1,$2,$3,0)',[profile,id,'P8 synthetic']);
}
const {a,b,c,d}=users;
const asUser=(user,fn,extra={})=>db.transaction(async tx=>{
 await tx.exec('SET LOCAL ROLE authenticated');
 await tx.query("SELECT set_config('request.jwt.claim.sub',$1,true),set_config('request.jwt.claims',$2,true)",[user,JSON.stringify({sub:user,session_id:user,...extra})]);
 return fn(tx);
});
const rpc=(user,name,args=[],extra={})=>asUser(user,tx=>tx.query(`SELECT public.${name}(${args.map((_,i)=>'$'+(i+1)).join(',')}) AS r`,args),extra).then(r=>r.rows[0].r);
const canonical=v=>JSON.stringify((function sort(x){return Array.isArray(x)?x.map(sort):x&&typeof x==='object'?Object.fromEntries(Object.keys(x).sort().map(k=>[k,sort(x[k])])):x;})(v));
const valid=(kind,target)=>structuredClone(fixture.valid[kind][target]);
function payload(p){
 return canonical({contract:8,op:'put',target:'list',scope:'personal',profile:'',group:'',list:'',record:'',kind:'',
  expectedVersion:0,fields:null,archived:null,done:null,recordedAt:new Date().toISOString(),...p});
}
const apply=(user,p,id=randomUUID())=>rpc(user,'p8_apply',[id,payload(p)]);
const ok=async(user,p,id)=>{const r=await apply(user,p,id);assert.equal(r.outcome,'accepted',r.reason);return r;};
const no=async(user,p,reason)=>{const r=await apply(user,p);assert.equal(r.outcome,'rejected');if(reason)assert.equal(r.reason,reason);return r;};
const mine=(user,extra)=>({scope:'personal',profile:profiles[Object.keys(users).find(k=>users[k]===user)],...extra});
const read=(user,table)=>asUser(user,tx=>tx.query(`SELECT * FROM public.${table}`)).then(r=>r.rows);

// One group: a owns it and b joins, through the existing p3 commands.
const g=randomUUID(),pa=randomUUID(),pb=randomUUID(),pd=randomUUID();let groupVersion=0;
async function groupOp(user,op,values){
 const r=await rpc(user,'p3_submit_command',[randomUUID(),JSON.stringify({contract:3,group:g,version:groupVersion,op,values})]);
 assert.equal(r.outcome,'accepted',r.reason);groupVersion=r.version;return r;
}
async function join(user,participant,display){
 const token=randomBytes(32).toString('hex');
 await groupOp(a,'invite',{email:user+'@example.test',hash:createHash('sha256').update(token).digest('hex')});
 await groupOp(user,'accept',{token,consent:true,display,participant});
}
await groupOp(a,'create',{name:'P8 household',participant:pa,display:'Person A'});
await join(b,pb,'Person B');
const ours=extra=>({scope:'group',group:g,...extra});

function fromCase(kind,target,set){
 const base=structuredClone(fixture.valid[kind]?.[target]??{});
 for(const [key,value] of Object.entries(set)){
  if(value===null)delete base[key];
  else if(typeof value==='object'&&'repeat' in value)base[key]=value.repeat.repeat(value.times);
  else if(typeof value==='object'&&'number' in value)base[key]=value.number;
  else base[key]=value;
 }
 return base;
}

test('every kind: the shared fixture gets the same answer from SQL as from Dart',async()=>{
 for(const [kind,targets] of Object.entries(fixture.valid))for(const target of Object.keys(targets))
  await db.query('SELECT salapiya_p8.check_fields($1,$2,$3)',[kind,target,fixture.valid[kind][target]]);
 for(const row of fixture.cases){
  const fields=fromCase(row.kind,row.target,row.set);
  let accepted=true;
  try{await db.query('SELECT salapiya_p8.check_fields($1,$2,$3)',[row.kind,row.target,fields]);}catch{accepted=false;}
  assert.equal(accepted,row.ok,`${row.kind}/${row.target} ${JSON.stringify(row.set)}`);
 }
});

test('forced RLS, SELECT-only grants and the publication',async()=>{
 const forced=(await db.query("SELECT relname,relforcerowsecurity f FROM pg_class WHERE relname IN ('p8_list','p8_item','p8_member','p8_avatar') AND relnamespace='public'::regnamespace")).rows;
 assert.equal(forced.length,4);assert.ok(forced.every(r=>r.f));
 for(const sql of ["INSERT INTO p8_member VALUES('x',gen_random_uuid(),gen_random_uuid(),'p','member',false)",'UPDATE p8_list SET archived=true','DELETE FROM p8_item','SELECT * FROM salapiya_p8.receipt','SELECT * FROM salapiya_p8.avatar'])
  await assert.rejects(asUser(a,tx=>tx.query(sql)),/permission denied/,sql);
 await assert.rejects(asUser(a,tx=>tx.query('SELECT salapiya_p8.sync_members($1)',[g])),/permission denied/);
 const published=(await db.query("SELECT tablename FROM pg_publication_tables WHERE pubname='powersync' ORDER BY tablename")).rows.map(r=>r.tablename);
 assert.deepEqual(published,['p0_accepted','p0_profile','p2_command','p2_profile','p3_group','p3_private_review','p3_resource','p5_command','p7_sync_session','p8_avatar','p8_item','p8_list','p8_member']);
});

test('membership follows the group document: owner and member, nobody else',async()=>{
 const rows=(await db.query('SELECT member_id,participant,role FROM p8_member WHERE group_id=$1 ORDER BY role',[g])).rows;
 assert.deepEqual(rows.map(r=>[r.member_id,r.participant,r.role]),[[b,pb,'member'],[a,pa,'owner']]);
 assert.deepEqual((await read(b,'p8_member')).map(r=>r.member_id),[b]);
 assert.equal((await read(c,'p8_member')).length,0);
});

test('personal rows: only the owner of the profile reads or writes them',async()=>{
 const list=randomUUID(),item=randomUUID();
 await ok(a,mine(a,{list,record:list,kind:'grocery',fields:valid('grocery','list')}));
 await ok(a,mine(a,{target:'item',list,record:item,kind:'grocery',fields:valid('grocery','item')}));
 assert.equal((await read(a,'p8_list')).filter(r=>r.id===list).length,1);
 assert.equal((await read(a,'p8_item')).filter(r=>r.id===item).length,1);
 assert.equal((await read(c,'p8_list')).length,0);assert.equal((await read(c,'p8_item')).length,0);
 await no(c,{...mine(a,{}),target:'item',list,record:randomUUID(),kind:'grocery',fields:valid('grocery','item')},'access');
 await no(c,mine(c,{target:'item',list,record:randomUUID(),kind:'grocery',fields:valid('grocery','item')}),'access');
 await no(a,mine(a,{list:randomUUID(),record:randomUUID(),kind:'grocery',fields:valid('grocery','list')}),'invalid');
 await no(a,{...mine(a,{}),group:g,list:randomUUID(),kind:'grocery',fields:valid('grocery','list')},'invalid');
 const fresh=randomUUID();
 await no(a,mine(a,{list:fresh,record:fresh,kind:'groupList',fields:valid('groupList','list')}),'invalid');
});

test('group rows: active members read and write them, outsiders get nothing',async()=>{
 const list=randomUUID(),item=randomUUID();
 await ok(b,ours({list,record:list,kind:'groupList',fields:valid('groupList','list')}));
 await ok(b,ours({target:'item',list,record:item,kind:'groupList',fields:valid('groupList','item')}));
 for(const user of [a,b])assert.equal((await read(user,'p8_item')).filter(r=>r.id===item).length,1);
 assert.equal((await read(c,'p8_list')).length,0);
 await no(c,ours({target:'item',list,record:randomUUID(),kind:'groupList',fields:valid('groupList','item')}),'access');
 const dish=randomUUID();
 await no(a,ours({list:dish,record:dish,kind:'dish',fields:valid('dish','list')}),'invalid');
 const row=(await db.query('SELECT * FROM p8_item WHERE id=$1',[item])).rows[0];
 assert.equal(row.owner_id,null);assert.equal(row.profile_id,null);assert.equal(row.group_id,g);assert.equal(row.created_by,b);
});

test('roles: plans are for admins; lists for their creator or an admin; items for any member, deleted by their creator or an admin',async()=>{
 const plan=randomUUID();
 await no(b,ours({list:plan,record:plan,kind:'groupPlan',fields:valid('groupPlan','list')}),'access');
 await ok(a,ours({list:plan,record:plan,kind:'groupPlan',fields:valid('groupPlan','list')}));
 await no(b,ours({target:'item',list:plan,record:randomUUID(),kind:'groupPlan',fields:valid('groupPlan','item')}),'access');
 const list=randomUUID(),item=randomUUID(),theirs=randomUUID();
 await ok(a,ours({list,record:list,kind:'groupTasks',fields:valid('groupTasks','list')}));
 await ok(a,ours({target:'item',list,record:item,kind:'groupTasks',fields:valid('groupTasks','item')}));
 await no(b,ours({list,record:list,kind:'groupTasks',expectedVersion:1,fields:{name:'Renamed by B'}}),'access');
 await ok(b,ours({target:'item',list,record:item,kind:'groupTasks',expectedVersion:1,fields:{...valid('groupTasks','item'),title:'Edited by B'}}));
 await no(b,ours({op:'delete',target:'item',list,record:item,kind:'groupTasks',expectedVersion:2}),'access');
 await ok(b,ours({target:'item',list,record:theirs,kind:'groupTasks',fields:valid('groupTasks','item')}));
 await ok(a,ours({op:'delete',target:'item',list,record:theirs,kind:'groupTasks',expectedVersion:1}));
 await ok(a,ours({op:'tick',target:'item',list,record:item,kind:'groupTasks',expectedVersion:0,done:true}));
 // An archived group reads but doesn't write.
 await groupOp(a,'archive',{archived:true,reason:'Pause'});
 assert.equal((await db.query('SELECT bool_and(archived) x FROM p8_member WHERE group_id=$1',[g])).rows[0].x,true);
 await no(b,ours({target:'item',list,record:randomUUID(),kind:'groupTasks',fields:valid('groupTasks','item')}),'access');
 assert.ok((await read(b,'p8_item')).some(r=>r.id===item));
 await groupOp(a,'archive',{archived:false,reason:'Resume'});
});

test('admins: once the main admin makes b an admin they edit a plan and delete others\' items, and lose that with the role',async()=>{
 const role=async()=>(await db.query('SELECT role FROM p8_member WHERE group_id=$1 AND member_id=$2',[g,b])).rows[0].role;
 await groupOp(a,'role',{participant:pb,admin:true});
 assert.equal(await role(),'admin');
 const plan=randomUUID();
 await ok(b,ours({list:plan,record:plan,kind:'groupPlan',fields:valid('groupPlan','list')}));
 await ok(b,ours({target:'item',list:plan,record:randomUUID(),kind:'groupPlan',fields:valid('groupPlan','item')}));
 const list=randomUUID(),item=randomUUID(),later=randomUUID();
 await ok(a,ours({list,record:list,kind:'groupTasks',fields:valid('groupTasks','list')}));
 await ok(a,ours({target:'item',list,record:item,kind:'groupTasks',fields:valid('groupTasks','item')}));
 await ok(b,ours({list,record:list,kind:'groupTasks',expectedVersion:1,fields:{name:'Renamed by an admin'}}));
 await ok(b,ours({op:'delete',target:'item',list,record:item,kind:'groupTasks',expectedVersion:1}));
 await groupOp(a,'role',{participant:pb,admin:false});
 assert.equal(await role(),'member');
 await no(b,ours({list:plan,record:plan,kind:'groupPlan',expectedVersion:1,fields:valid('groupPlan','list')}),'access');
 await ok(a,ours({target:'item',list,record:later,kind:'groupTasks',fields:valid('groupTasks','item')}));
 await no(b,ours({op:'delete',target:'item',list,record:later,kind:'groupTasks',expectedVersion:1}),'access');
});

test('a keeper\'s own contribution: anyone records their own on a live plan; only they change it; an admin may delete it',async()=>{
 const plan=randomUUID(),own=randomUUID(),item=randomUUID();
 await ok(a,ours({list:plan,record:plan,kind:'groupPlan',fields:valid('groupPlan','list')}));
 // A list must name a live plan of this group.
 const stray=randomUUID();await no(b,ours({list:stray,record:stray,kind:'groupPlanOwn',fields:{plan:randomUUID()}}),'invalid');
 await ok(b,ours({list:own,record:own,kind:'groupPlanOwn',fields:{plan}}));
 await no(b,ours({target:'item',list:own,record:randomUUID(),kind:'groupPlanOwn',fields:{amount:'0',date:'2026-11-20',notes:''}}),'invalid');
 await ok(b,ours({target:'item',list:own,record:item,kind:'groupPlanOwn',fields:{amount:'3333.33',date:'2026-11-20',notes:''}}));
 // Someone else, an admin too, doesn't change it; an admin may delete it.
 await no(a,ours({target:'item',list:own,record:item,kind:'groupPlanOwn',expectedVersion:1,fields:{amount:'1',date:'2026-11-20',notes:''}}),'access');
 await ok(b,ours({target:'item',list:own,record:item,kind:'groupPlanOwn',expectedVersion:1,fields:{amount:'3000',date:'2026-11-20',notes:'Cash'}}));
 await ok(a,ours({op:'delete',target:'item',list:own,record:item,kind:'groupPlanOwn',expectedVersion:2}));
});

test('a group picture: only the main admin and admins set it, and every member reads it',async()=>{
 const look=randomUUID(),pic=randomUUID();
 await no(b,ours({list:look,record:look,kind:'groupLook',fields:{picture:'icon:leaf:3',files:''}}),'access');
 await ok(a,ours({list:look,record:look,kind:'groupLook',fields:{picture:'icon:leaf:3',files:''}}));
 assert.deepEqual((await read(b,'p8_list')).find(r=>r.id===look).fields,{picture:'icon:leaf:3',files:''});
 await ok(a,ours({list:look,record:look,kind:'groupLook',expectedVersion:1,fields:{picture:'',files:`${pic}.png|20480|Group.png`}}));
 await no(a,ours({list:look,record:look,kind:'groupLook',expectedVersion:2,fields:{picture:'',files:'not a file'}}),'invalid');
 await no(a,ours({target:'item',list:look,record:randomUUID(),kind:'groupLook',fields:{}}),'invalid');
});

test('plans paid over time: accounts are admins\', a month is ticked Paid by an admin, a keeper or the holder, a pledge is its person\'s own, and how an item is paid is an admin\'s',async()=>{
 const pc=randomUUID();
 await join(c,pc,'Person C');
 const plan=randomUUID();
 await ok(a,ours({list:plan,record:plan,kind:'groupPlan',fields:{...valid('groupPlan','list'),keepers:`${pc}=1`}}));
 // An account: admins only, naming a live plan of this group.
 const acct=randomUUID(),loose=randomUUID();
 const account={...valid('groupPlanAccount','list'),plan,holder:pb,keeper:pc};
 await no(b,ours({list:acct,record:acct,kind:'groupPlanAccount',fields:account}),'access');
 await no(a,ours({list:loose,record:loose,kind:'groupPlanAccount',fields:{...account,plan:randomUUID()}}),'invalid');
 await ok(a,ours({list:acct,record:acct,kind:'groupPlanAccount',fields:account}));
 // Paid ticks: the holder (b), a keeper (c) and an admin (a); one item a month.
 const m1=randomUUID(),m2=randomUUID(),m3=randomUUID();
 await ok(b,ours({target:'item',list:acct,record:m1,kind:'groupPlanAccount',fields:{month:'2026-12-01',bill:''}}));
 await ok(b,ours({op:'tick',target:'item',list:acct,record:m1,kind:'groupPlanAccount',expectedVersion:0,done:true}));
 await no(c,ours({target:'item',list:acct,record:m2,kind:'groupPlanAccount',fields:{month:'2026-12-01',bill:''}}),'invalid');
 await ok(c,ours({target:'item',list:acct,record:m2,kind:'groupPlanAccount',fields:{month:'2027-01-01',bill:''}}));
 await ok(a,ours({op:'tick',target:'item',list:acct,record:m2,kind:'groupPlanAccount',expectedVersion:0,done:true}));
 assert.deepEqual((await db.query('SELECT done FROM p8_item WHERE id IN ($1,$2)',[m1,m2])).rows.map(r=>r.done),[true,true]);
 // Someone who is neither: c stops keeping the money.
 await ok(a,ours({list:plan,record:plan,kind:'groupPlan',expectedVersion:1,fields:valid('groupPlan','list')}));
 await no(c,ours({target:'item',list:acct,record:m3,kind:'groupPlanAccount',fields:{month:'2027-02-01',bill:''}}),'access');
 await no(c,ours({op:'tick',target:'item',list:acct,record:m2,kind:'groupPlanAccount',expectedVersion:0,done:false}),'access');
 // A pledge: anyone's own, an admin anyone's; one per person.
 const pledges=randomUUID(),pb1=randomUUID(),pc1=randomUUID();
 await ok(b,ours({list:pledges,record:pledges,kind:'groupPlanPledge',fields:{plan}}));
 const sched='2026-11=40000,2027-01=4000';
 await ok(b,ours({target:'item',list:pledges,record:pb1,kind:'groupPlanPledge',fields:{person:pb,schedule:sched}}));
 await no(b,ours({target:'item',list:pledges,record:pc1,kind:'groupPlanPledge',fields:{person:pc,schedule:sched}}),'access');
 await no(c,ours({target:'item',list:pledges,record:pb1,kind:'groupPlanPledge',expectedVersion:1,fields:{person:pc,schedule:sched}}),'access');
 await ok(a,ours({target:'item',list:pledges,record:pc1,kind:'groupPlanPledge',fields:{person:pc,schedule:sched}}));
 await no(a,ours({target:'item',list:pledges,record:randomUUID(),kind:'groupPlanPledge',fields:{person:pb,schedule:''}}),'invalid');
 await ok(c,ours({target:'item',list:pledges,record:pc1,kind:'groupPlanPledge',expectedVersion:1,fields:{person:pc,schedule:'2026-11=90000'}}));
 await no(c,ours({op:'delete',target:'item',list:pledges,record:pb1,kind:'groupPlanPledge',expectedVersion:1}),'access');
 await no(b,ours({target:'item',list:pledges,record:pb1,kind:'groupPlanPledge',expectedVersion:1,fields:{person:pb,schedule:'2026-12=1,2026-11=1'}}),'invalid');
 // How an item is paid: a member adds and edits items, but only an admin
 // sets or changes the account, first month, months and monthly amount.
 const things=randomUUID(),thing=randomUUID();
 await ok(b,ours({list:things,record:things,kind:'groupList',fields:{...valid('groupList','list'),plan}}));
 const item=valid('groupList','item');
 const paid={...item,account:acct,first:'2027-02-01',months:'3',monthly:'2999.67'};
 await no(b,ours({target:'item',list:things,record:thing,kind:'groupList',fields:paid}),'access');
 await ok(b,ours({target:'item',list:things,record:thing,kind:'groupList',fields:item}));
 await ok(a,ours({target:'item',list:things,record:thing,kind:'groupList',expectedVersion:1,fields:paid}));
 await ok(b,ours({target:'item',list:things,record:thing,kind:'groupList',expectedVersion:2,fields:{...paid,store:'Shopee',final:'true'}}));
 await no(b,ours({target:'item',list:things,record:thing,kind:'groupList',expectedVersion:3,fields:{...paid,monthly:'3000'}}),'access');
 // c leaves, so the later tests see the group as they did before.
 await groupOp(a,'remove',{participant:pc,reason:'Test done'});
});

test('plans paid over time: rows written before the migration get the new keys with nothing in them',async()=>{
 const fresh=new PGlite();
 await fresh.exec(`CREATE ROLE anon;CREATE ROLE authenticated;CREATE SCHEMA auth;
  CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $$SELECT NULL::uuid$$;
  CREATE FUNCTION auth.jwt() RETURNS jsonb LANGUAGE sql STABLE AS $$SELECT NULL::jsonb$$;
  CREATE TABLE auth.users(id uuid PRIMARY KEY,email text,email_confirmed_at timestamptz,deleted_at timestamptz,banned_until timestamptz);
  CREATE TABLE auth.sessions(id uuid PRIMARY KEY,user_id uuid NOT NULL);`);
 const at=files.indexOf('20261127006000_p8_plan_over_time.sql');
 assert.ok(at>0);
 for(const file of files.slice(0,at)){
  if(file==='20261107004500_p8_lists.sql')
   await fresh.exec('CREATE PUBLICATION powersync FOR TABLE public.p0_profile,public.p0_accepted,public.p2_profile,public.p2_command,public.p3_group,public.p3_resource,public.p3_private_review,public.p5_command,public.p7_sync_session');
  await fresh.exec(await readFile(new URL('supabase/migrations/'+file,import.meta.url),'utf8'));
 }
 const group=randomUUID(),plan=randomUUID(),list=randomUUID(),item=randomUUID(),now=new Date().toISOString();
 const planFields={name:'Renovation',target:'',shareMode:'later',shares:'',notes:'',keepers:'',keeperMode:'equal'};
 const itemFields={name:'Sofa',amount:'',unit:'',price:'14999',link:'',handler:'',status:'toBuy',priority:'normal',notes:'',bill:'',position:''};
 await fresh.query(`INSERT INTO p8_list VALUES($1,'group',NULL,NULL,$2,'groupPlan',3,7,$3,false,false,NULL,$4,NULL,$4)`,[plan,group,planFields,now]);
 await fresh.query(`INSERT INTO p8_list VALUES($1,'group',NULL,NULL,$2,'groupList',1,1,$3,false,false,NULL,$4,NULL,$4)`,[list,group,{name:'Furniture',notes:'',plan},now]);
 await fresh.query(`INSERT INTO p8_item VALUES($1,$2,'group',NULL,NULL,$3,'groupList',2,5,$4,false,NULL,NULL,false,false,NULL,$5,NULL,$5)`,[item,list,group,itemFields,now]);
 await fresh.exec(await readFile(new URL('supabase/migrations/20261127006000_p8_plan_over_time.sql',import.meta.url),'utf8'));
 const p=(await fresh.query('SELECT fields,version,change_no FROM p8_list WHERE id=$1',[plan])).rows[0];
 assert.deepEqual([p.fields.start,p.fields.budget,p.fields.budgets,p.version,p.change_no],['','','',3,8]);
 const i=(await fresh.query('SELECT fields,version,change_no FROM p8_item WHERE id=$1',[item])).rows[0];
 assert.deepEqual(i.fields,{...itemFields,store:'',phase:'',person:'',account:'',date:'',first:'',months:'',monthly:'',options:'',final:'false'});
 assert.deepEqual([i.version,i.change_no],[2,6]);
 await fresh.query("SELECT salapiya_p8.check_fields('groupList','item',$1)",[i.fields]);
 await fresh.query("SELECT salapiya_p8.check_fields('groupPlan','list',$1)",[p.fields]);
 // Lines as budgets (16.5 review) add one more key the same way.
 await fresh.exec(await readFile(new URL('supabase/migrations/20261127006100_p8_plan_lines.sql',import.meta.url),'utf8'));
 const lined=(await fresh.query('SELECT fields,version,change_no FROM p8_item WHERE id=$1',[item])).rows[0];
 assert.deepEqual([lined.fields.line,lined.version,lined.change_no],['',2,7]);
 await assert.rejects(fresh.exec(await readFile(new URL('supabase/migrations/20261127006100_p8_plan_lines.sql',import.meta.url),'utf8')),/already exists/);
 await fresh.exec('ROLLBACK');
 // It refuses to run twice.
 await assert.rejects(fresh.exec(await readFile(new URL('supabase/migrations/20261127006000_p8_plan_over_time.sql',import.meta.url),'utf8')),/already exists/);
 await fresh.close();
});

test('polls and questions: a vote is its voter\'s own, one choice means one vote, an edit that changes what a vote means starts a new round, and the server keeps the history',async()=>{
 const poll=randomUUID(),o1=randomUUID(),o2=randomUUID(),va=randomUUID(),vb=randomUUID();
 const pollFields=valid('groupPoll','list');
 const at=async id=>(await db.query('SELECT fields,version,archived FROM p8_list WHERE id=$1',[id])).rows[0];
 const changes=async id=>(await db.query("SELECT fields,created_by FROM p8_item WHERE list_id=$1 AND fields->>'type'='change' ORDER BY created_at",[id])).rows;
 const option=(id,name,v=0)=>ours({target:'item',list:poll,record:id,kind:'groupPoll',expectedVersion:v,fields:{...valid('groupPoll','item'),name}});
 const vote=(id,choice,round='1',v=0)=>ours({target:'item',list:poll,record:id,kind:'groupPoll',expectedVersion:v,fields:{...valid('groupPoll','item'),type:'vote',name:'',option:choice,round}});
 await ok(b,ours({list:poll,record:poll,kind:'groupPoll',fields:pollFields}));
 await ok(b,option(o1,'House'));await ok(b,option(o2,'Restaurant'));
 await ok(a,vote(va,o1));
 await no(a,vote(randomUUID(),o2),'invalid');
 await no(a,vote(randomUUID(),o1,'2'),'invalid');
 await no(a,vote(randomUUID(),randomUUID()),'invalid');
 await no(b,vote(va,o2,'1',1),'access');
 await ok(b,vote(vb,o2));
 await no(a,ours({op:'delete',target:'item',list:poll,record:vb,kind:'groupPoll',expectedVersion:1}),'access');
 await ok(a,vote(va,o2,'1',1));
 await no(a,ours({target:'item',list:poll,record:randomUUID(),kind:'groupPoll',fields:{...valid('groupPoll','item'),type:'change',what:'options'}}),'access');
 // Renaming an option once people voted is history, and they vote again.
 await ok(b,option(o1,"Tita Rosa's house",1));
 let l=await at(poll);
 assert.equal(l.fields.round,'2');
 let rows=await changes(poll);
 assert.deepEqual(rows.map(r=>r.fields.what),['started','options']);
 assert.deepEqual([rows[1].fields.before,rows[1].fields.after,rows[1].fields.option,rows[1].created_by],['House',"Tita Rosa's house",o1,b]);
 await ok(a,vote(va,o1,'2',2));
 // More than one choice: a new round, and a vote each per option.
 await ok(b,ours({list:poll,record:poll,kind:'groupPoll',expectedVersion:l.version,fields:{...pollFields,round:'9',multi:'true'}}));
 l=await at(poll);assert.equal(l.fields.round,'3','The round is the server\'s');
 await ok(a,vote(randomUUID(),o1,'3'));await ok(a,vote(randomUUID(),o2,'3'));
 await no(a,vote(randomUUID(),o2,'3'),'invalid');
 // Wording keeps the votes.
 await ok(b,ours({list:poll,record:poll,kind:'groupPoll',expectedVersion:l.version,fields:{...pollFields,round:'3',multi:'true',name:'Where is the party?'}}));
 l=await at(poll);assert.equal(l.fields.round,'3');
 await ok(a,ours({op:'archive',list:poll,record:poll,kind:'groupPoll',expectedVersion:l.version,archived:true}));
 await no(b,vote(randomUUID(),o1,'3'),'changed');
 assert.deepEqual((await changes(poll)).map(r=>r.fields.what),['started','options','choices','question','closed']);
 // Only the starter or an admin changes the options.
 const other=randomUUID();
 await ok(a,ours({list:other,record:other,kind:'groupPoll',fields:pollFields}));
 await no(b,ours({target:'item',list:other,record:randomUUID(),kind:'groupPoll',fields:valid('groupPoll','item')}),'access');
 // Questions: anyone replies, only the author edits a reply, the answer is one of its replies.
 const q=randomUUID(),r1=randomUUID();
 await ok(a,ours({list:q,record:q,kind:'groupQuestion',fields:valid('groupQuestion','list')}));
 await ok(b,ours({target:'item',list:q,record:r1,kind:'groupQuestion',fields:valid('groupQuestion','item')}));
 await no(a,ours({target:'item',list:q,record:r1,kind:'groupQuestion',expectedVersion:1,fields:{...valid('groupQuestion','item'),text:'Edited by A'}}),'access');
 await ok(b,ours({target:'item',list:q,record:r1,kind:'groupQuestion',expectedVersion:1,fields:{...valid('groupQuestion','item'),text:'It is in the garage.'}}));
 await no(a,ours({list:q,record:q,kind:'groupQuestion',expectedVersion:1,fields:{...valid('groupQuestion','list'),answer:randomUUID()}}),'invalid');
 await ok(a,ours({list:q,record:q,kind:'groupQuestion',expectedVersion:1,fields:{...valid('groupQuestion','list'),answer:r1}}));
 await ok(a,ours({op:'archive',list:q,record:q,kind:'groupQuestion',expectedVersion:2,archived:true}));
 rows=await changes(q);
 assert.deepEqual(rows.map(r=>r.fields.what),['asked','reply','answer','answered']);
 assert.deepEqual([rows[1].fields.before,rows[1].fields.after,rows[1].fields.about],["It's at Tita Rosa's.",'It is in the garage.',r1]);
 await no(b,ours({target:'item',list:q,record:randomUUID(),kind:'groupQuestion',fields:valid('groupQuestion','item')}),'changed');
});

test('versions refuse a stale edit; the tick always applies, last arrival wins, and moves no version',async()=>{
 const list=randomUUID(),item=randomUUID();
 await ok(a,ours({list,record:list,kind:'grocery',fields:valid('grocery','list')}));
 await ok(a,ours({target:'item',list,record:item,kind:'grocery',fields:valid('grocery','item')}));
 const edit=name=>ours({target:'item',list,record:item,kind:'grocery',expectedVersion:1,fields:{...valid('grocery','item'),name}});
 assert.equal((await ok(a,edit('Brown eggs'))).version,2);
 await no(b,edit('White eggs'),'changed');
 await no(b,ours({target:'item',list,record:item,kind:'grocery',fields:valid('grocery','item')}),'changed');
 const tick=(user,done)=>ok(user,ours({op:'tick',target:'item',list,record:item,kind:'grocery',expectedVersion:0,done}));
 const first=await tick(a,true),second=await tick(b,false);
 assert.equal(first.version,2);assert.equal(second.version,2);assert.ok(second.change_no>first.change_no);
 let row=(await db.query('SELECT * FROM p8_item WHERE id=$1',[item])).rows[0];
 assert.equal(row.done,false);assert.equal(row.done_by,b);assert.equal(row.version,2);
 await ok(b,ours({target:'item',list,record:item,kind:'grocery',expectedVersion:2,fields:{...valid('grocery','item'),name:'After ticks'}}));
 const groupItem=(await db.query("SELECT list_id,id FROM p8_item WHERE kind='groupList' AND NOT deleted LIMIT 1")).rows[0];
 await no(a,ours({op:'tick',target:'item',list:groupItem.list_id,record:groupItem.id,kind:'groupList',expectedVersion:0,done:true}),'invalid');
 // Items keep a tombstone; deleting it again or editing the old version says it's gone.
 await ok(a,ours({op:'delete',target:'item',list,record:item,kind:'grocery',expectedVersion:3}));
 row=(await db.query('SELECT * FROM p8_item WHERE id=$1',[item])).rows[0];
 assert.equal(row.deleted,true);assert.deepEqual(row.fields,{});assert.equal(row.done,false);
 await no(b,ours({target:'item',list,record:item,kind:'grocery',expectedVersion:3,fields:valid('grocery','item')}),'deleted');
 await no(b,ours({op:'tick',target:'item',list,record:item,kind:'grocery',expectedVersion:0,done:true}),'deleted');
 await ok(b,ours({target:'item',list,record:item,kind:'grocery',expectedVersion:4,fields:valid('grocery','item')}));
 // A list is archived before it's deleted, and its items go with it.
 await no(a,ours({op:'delete',list,record:list,kind:'grocery',expectedVersion:1}),'invalid');
 await ok(a,ours({op:'archive',list,record:list,kind:'grocery',expectedVersion:1,archived:true}));
 await no(b,ours({target:'item',list,record:randomUUID(),kind:'grocery',fields:valid('grocery','item')}),'changed');
 await ok(a,ours({op:'delete',list,record:list,kind:'grocery',expectedVersion:2}));
 assert.equal((await db.query('SELECT count(*)::int n FROM p8_item WHERE list_id=$1',[list])).rows[0].n,0);
 await no(b,ours({target:'item',list,record:randomUUID(),kind:'grocery',fields:valid('grocery','item')}),'deleted');
});

test('caps and sizes: 500 lists, 10,000 items, one usual and food list, one food log a day, 64 KB a request',async()=>{
 const p=profiles.d;
 await db.query(`INSERT INTO p8_list SELECT gen_random_uuid(),'personal',$1,$2,NULL,'grocery',1,1,$3,false,false,$1,now(),$1,now() FROM generate_series(1,499)`,[d,p,valid('grocery','list')]);
 const last=randomUUID();
 await ok(d,mine(d,{list:last,record:last,kind:'grocery',fields:valid('grocery','list')}));
 const over=randomUUID();
 await no(d,mine(d,{list:over,record:over,kind:'grocery',fields:valid('grocery','list')}),'full');
 await ok(d,mine(d,{list:last,record:last,kind:'grocery',expectedVersion:1,fields:{...valid('grocery','list'),name:'Edits still fit'}}));
 await db.query(`INSERT INTO p8_item SELECT gen_random_uuid(),$3,'personal',$1,$2,NULL,'grocery',1,1,$4,false,NULL,NULL,false,false,$1,now(),$1,now() FROM generate_series(1,10000)`,[d,p,last,valid('grocery','item')]);
 await no(d,mine(d,{target:'item',list:last,record:randomUUID(),kind:'grocery',fields:valid('grocery','item')}),'full');
 await db.query('DELETE FROM p8_list WHERE owner_id=$1',[d]);
 for(const kind of ['usual','food']){
  const one=randomUUID(),two=randomUUID();
  await ok(d,mine(d,{list:one,record:one,kind,fields:valid(kind,'list')}));
  await no(d,mine(d,{list:two,record:two,kind,fields:valid(kind,'list')}),'full');
 }
 const day=randomUUID(),again=randomUUID(),next=randomUUID();
 await ok(d,mine(d,{list:day,record:day,kind:'foodLog',fields:valid('foodLog','list')}));
 await no(d,mine(d,{list:again,record:again,kind:'foodLog',fields:valid('foodLog','list')}),'full');
 await ok(d,mine(d,{list:next,record:next,kind:'foodLog',fields:{...valid('foodLog','list'),date:'2026-11-09'}}));
 const big=randomUUID();
 await no(d,mine(d,{list:big,record:big,kind:'grocery',fields:{...valid('grocery','list'),notes:'n'.repeat(5001)}}),'invalid');
 await assert.rejects(rpc(d,'p8_apply',[randomUUID(),'x'.repeat(65537)]),/size/);
});

test('an operation id replays its first answer and never applies twice',async()=>{
 const list=randomUUID(),id=randomUUID();
 const body=payload(mine(a,{list,record:list,kind:'dish',fields:valid('dish','list')}));
 const first=await rpc(a,'p8_apply',[id,body]);
 assert.deepEqual(await rpc(a,'p8_apply',[id,body]),first);
 assert.equal((await db.query('SELECT version FROM p8_list WHERE id=$1',[list])).rows[0].version,1);
 await assert.rejects(rpc(a,'p8_apply',[id,body.replace('Chicken adobo','Pork adobo')]),/payload mismatch/);
 const refusedId=randomUUID(),refused=payload(mine(a,{list,record:list,kind:'dish',fields:valid('dish','list')}));
 const r=await rpc(a,'p8_apply',[refusedId,refused]);assert.equal(r.reason,'changed');
 assert.deepEqual(await rpc(a,'p8_apply',[refusedId,refused]),r);
 assert.equal((await rpc(a,'p8_apply',[randomUUID(),'{"contract":8}'])).reason,'invalid');
 assert.equal((await rpc(a,'p8_apply',[randomUUID(),'not json'])).reason,'invalid');
});

test('receipts and tombstones older than 30 days are pruned by the next request',async()=>{
 const oldId=randomUUID(),recentId=randomUUID(),list=randomUUID(),item=randomUUID();
 const body=payload(mine(a,{list,record:list,kind:'grocery',fields:valid('grocery','list')}));
 await rpc(a,'p8_apply',[oldId,body]);
 await ok(a,mine(a,{target:'item',list,record:item,kind:'grocery',fields:valid('grocery','item')}),recentId);
 await ok(a,mine(a,{op:'delete',target:'item',list,record:item,kind:'grocery',expectedVersion:1}));
 await db.query("UPDATE salapiya_p8.receipt SET recorded_at=now()-interval '31 days' WHERE id=$1",[oldId]);
 await db.query("UPDATE p8_item SET updated_at=now()-interval '31 days' WHERE id=$1",[item]);
 const otherOld=randomUUID();
 await rpc(b,'p8_apply',[otherOld,payload(mine(b,{list:randomUUID(),kind:'grocery'}))]);
 await db.query("UPDATE salapiya_p8.receipt SET recorded_at=now()-interval '31 days' WHERE id=$1",[otherOld]);
 await ok(a,mine(a,{list,record:list,kind:'grocery',expectedVersion:1,fields:{...valid('grocery','list'),name:'Pruning run'}}));
 const ids=(await db.query('SELECT id FROM salapiya_p8.receipt')).rows.map(r=>r.id);
 assert.ok(!ids.includes(oldId));assert.ok(ids.includes(recentId));
 assert.ok(ids.includes(otherOld),"another account's receipts wait for its own next request");
 assert.equal((await db.query('SELECT count(*)::int n FROM p8_item WHERE id=$1',[item])).rows[0].n,0);
 // A pruned receipt's retry meets the version check instead.
 assert.equal((await rpc(a,'p8_apply',[oldId,body])).reason,'changed');
});

test('shared pictures: members of my active groups receive them; turning sharing off deletes every copy',async()=>{
 const icon={...mine(b,{}),target:'avatar',op:'put',fields:{picture:'icon:leaf:3'}};
 await ok(b,icon);
 assert.deepEqual((await read(a,'p8_avatar')).map(r=>[r.owner_id,r.picture]),[[b,'icon:leaf:3']]);
 assert.equal((await read(c,'p8_avatar')).length,0);
 await no(b,icon,'changed');
 const png=size=>{const x=Buffer.alloc(40);Buffer.from('89504e470d0a1a0a0000000d49484452','hex').copy(x);x.writeUInt32BE(size,16);x.writeUInt32BE(size,20);return 'png:'+x.toString('base64');};
 await ok(b,{...icon,expectedVersion:1,fields:{picture:png(96)}});
 await no(b,{...icon,expectedVersion:2,fields:{picture:png(97)}},'invalid');
 await no(b,{...icon,expectedVersion:2,fields:{picture:'png:'+Buffer.alloc(32769).toString('base64')}},'invalid');
 await no(b,{...icon,expectedVersion:2,fields:{picture:'https://example.com/me.png'}},'invalid');
 await ok(b,{...icon,op:'delete',expectedVersion:2,fields:null});
 assert.equal((await db.query('SELECT count(*)::int n FROM p8_avatar WHERE owner_id=$1',[b])).rows[0].n,0);
 await ok(b,{...icon,expectedVersion:0});
});

test('a removed member loses the group\'s rows and writes at once; their own rows stay theirs',async()=>{
 assert.ok((await read(b,'p8_list')).some(r=>r.group_id===g));
 await groupOp(a,'remove',{participant:pb,reason:'Moved out'});
 assert.equal((await db.query('SELECT count(*)::int n FROM p8_member WHERE member_id=$1',[b])).rows[0].n,0);
 assert.equal((await read(b,'p8_list')).filter(r=>r.group_id===g).length,0);
 assert.equal((await read(b,'p8_item')).filter(r=>r.group_id===g).length,0);
 assert.equal((await read(a,'p8_avatar')).length,0);
 const list=(await db.query("SELECT id FROM p8_list WHERE group_id=$1 AND kind='groupList' LIMIT 1",[g])).rows[0].id;
 await no(b,ours({target:'item',list,record:randomUUID(),kind:'groupList',fields:valid('groupList','item')}),'access');
 assert.ok((await read(a,'p8_item')).some(r=>r.group_id===g));
 assert.ok((await db.query('SELECT count(*)::int n FROM p8_item WHERE group_id=$1 AND created_by=$2',[g,b])).rows[0].n>0);
});

test('erasure deletes my personal lists, receipts and pictures and takes my id off group rows',async()=>{
 await join(d,pd,'Person D');
 const list=randomUUID(),groupList=randomUUID(),item=randomUUID();
 await ok(d,mine(d,{list,record:list,kind:'dish',fields:valid('dish','list')}));
 await ok(d,mine(d,{target:'item',list,record:randomUUID(),kind:'dish',fields:valid('dish','item')}));
 await ok(d,ours({list:groupList,record:groupList,kind:'groupNotes',fields:valid('groupNotes','list')}));
 await ok(d,ours({target:'item',list:groupList,record:item,kind:'groupNotes',fields:valid('groupNotes','item')}));
 await ok(d,{...mine(d,{}),target:'avatar',op:'put',fields:{picture:'icon:sun:1'}});
 const recent={amr:[{method:'oauth',timestamp:Math.floor(Date.now()/1000)}]};
 assert.equal((await rpc(d,'p7_delete_account',['DELETE CONNECTED ACCOUNT'],recent)).application_deleted,true);
 for(const [table,column] of [['p8_list','owner_id'],['p8_item','owner_id'],['salapiya_p8.receipt','owner_id'],['p8_avatar','owner_id'],['salapiya_p8.avatar','owner_id'],['p8_member','member_id']])
  assert.equal((await db.query(`SELECT count(*)::int n FROM ${table} WHERE ${column}=$1`,[d])).rows[0].n,0,table);
 for(const column of ['created_by','updated_by','done_by'])
  assert.equal((await db.query(`SELECT count(*)::int n FROM p8_item WHERE ${column}=$1`,[d])).rows[0].n,0,column);
 const kept=(await db.query('SELECT * FROM p8_item WHERE id=$1',[item])).rows[0];
 assert.equal(kept.created_by,null);assert.equal(kept.fields.title,'Contractor');
 assert.equal((await db.query('SELECT created_by FROM p8_list WHERE id=$1',[groupList])).rows[0].created_by,null);
 assert.equal((await db.query('SELECT count(*)::int n FROM p2_profile WHERE owner_id=$1',[d])).rows[0].n,0);
});

after(()=>db.close());
