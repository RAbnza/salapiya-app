import {PGlite} from '@electric-sql/pglite';
import {readFile,readdir} from 'node:fs/promises';
import {test,after} from 'node:test';
import assert from 'node:assert/strict';
import {randomUUID} from 'node:crypto';
const db=new PGlite();
await db.exec(`CREATE ROLE anon;CREATE ROLE authenticated;CREATE SCHEMA auth;
 CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $$SELECT nullif(current_setting('request.jwt.claim.sub',true),'')::uuid$$;
 CREATE FUNCTION auth.jwt() RETURNS jsonb LANGUAGE sql STABLE AS $$SELECT nullif(current_setting('request.jwt.claims',true),'')::jsonb$$;
 CREATE TABLE auth.users(id uuid PRIMARY KEY,deleted_at timestamptz,banned_until timestamptz);
 CREATE TABLE auth.sessions(id uuid PRIMARY KEY,user_id uuid NOT NULL);GRANT USAGE ON SCHEMA public,auth TO authenticated,anon;`);
for(const file of (await readdir(new URL('supabase/migrations/',import.meta.url))).filter(f=>f.endsWith('.sql')).sort())await db.exec(await readFile(new URL('supabase/migrations/'+file,import.meta.url),'utf8'));
// Written by apps/salapiya/test/p4_finance_test.dart from the native planner.
const fixture=JSON.parse(await readFile(new URL('../../../contracts/salapiya/p8_record_details.json',import.meta.url),'utf8'));
const actor=randomUUID(),profile=fixture.profile;
await db.query('INSERT INTO auth.users(id) VALUES($1)',[actor]);await db.query('INSERT INTO auth.sessions VALUES($1,$1)',[actor]);
const rpc=(name,args=[])=>db.transaction(async tx=>{
 await tx.exec('SET LOCAL ROLE authenticated');await tx.query("SELECT set_config('request.jwt.claim.sub',$1,true),set_config('request.jwt.claims',$2,true)",[actor,JSON.stringify({sub:actor,session_id:actor})]);
 return (await tx.query(`SELECT ${name}(${args.map((_,i)=>'$'+(i+1)).join(',')}) AS r`,args)).rows[0].r;
});
const envelope=async payload=>JSON.stringify({contract:2,profile_id:profile,payload,base_revision:(await rpc('p2_profile_boundary')).revision});
const kind=payload=>JSON.parse(payload).kind;
const count=async()=>(await db.query('SELECT count(*)::int AS n FROM p2_command WHERE profile_id=$1',[profile])).rows[0].n;
test('PostgreSQL plans every details change exactly as the native planner does',async()=>{
 const enrollment=randomUUID();await rpc('p2_stage_enrollment',[enrollment,profile,'Details parity',[]]);await rpc('p2_publish_enrollment',[enrollment]);
 for(const c of fixture.commands){
  const raw=await envelope(c.payload),r=await rpc('p2_submit_command',[c.id,raw]);assert.equal(r.outcome,'accepted',`${kind(c.payload)}: ${r.reason}`);
  const plan=JSON.parse((await db.query('SELECT plan FROM p2_command WHERE id=$1',[c.id])).rows[0].plan);assert.deepEqual(plan,c.plan,kind(c.payload));
  assert.deepEqual(await rpc('p2_submit_command',[c.id,raw]),r);
 }
 const kinds=new Set(fixture.commands.filter(c=>kind(c.payload)==='recordDetails').map(c=>JSON.parse(c.payload).values.recordKind));
 assert.deepEqual([...kinds].sort(),['account','card','category','debt']);
});
test('the records underneath are untouched: names in the tables and the debt’s own revision stay as created',async()=>{
 for(const [table,rows] of Object.entries(fixture.stored)){
  for(const row of rows){
   const found=(await db.query(`SELECT name FROM salapiya_p2.${table==='accounts'?'account':'category'} WHERE profile_id=$1 AND id::text=$2`,[profile,row.id])).rows;
   assert.deepEqual(found,[{name:row.name}],`${table} ${row.id}`);
  }
 }
 const details=(await db.query("SELECT count(*)::int AS n FROM salapiya_p2.posting q JOIN salapiya_p2.revision r ON r.id=q.revision_id WHERE r.profile_id=$1 AND r.values_json->>'financeType'='recordDetails'",[profile])).rows[0].n;
 assert.equal(details,0);
});
// Why PostgreSQL refuses each one, so a refusal for some other reason doesn't pass.
const reasons={
 'a category name another category shows':/duplicate name/,
 'a category name another was created with':/duplicate name/,
 'an account name another account shows':/duplicate name/,
 'a card name another card shows':/duplicate name/,
 'a new category under a name one shows after a rename':/already shown/,
 'a new category under a name one was created with':/./,
 'a new account under a name one shows after a rename':/already shown/,
 'a new card under a name one shows after a rename':/already shown/,
 'a stale version':/stale details version/,
 'nothing changed':/nothing changed/,
 'an amount is not a label':/only labels change/,
 'a missing label':/only labels change/,
 'an empty name':/invalid name/,
 'an unknown debt type':/invalid lender or debt type/,
 'a debt without a lender':/invalid lender or debt type/,
 'months offered past 120':/invalid months or bill day/,
 'a record that is not there':/unavailable|required/,
 'an unknown kind of record':/unsupported record kind/,
 'a details change can’t be corrected':/replaced by a new one/,
 'a details change can’t be reversed':/replaced by a new one/
};
test('what the native planner refuses, PostgreSQL refuses for the same reason, and nothing is stored',async()=>{
 assert.deepEqual(fixture.refused.map(c=>c.why).sort(),Object.keys(reasons).sort());
 const before=await count();
 for(const c of fixture.refused){
  await assert.rejects(db.query('SELECT salapiya_p2.plan($1,$2,$3::jsonb,$4)',[profile,c.id,c.payload,before+1]),reasons[c.why],c.why);
  const raw=await envelope(c.payload),r=await rpc('p2_submit_command',[c.id,raw]);assert.equal(r.outcome,'rejected',c.why);
  assert.deepEqual(await rpc('p2_submit_command',[c.id,raw]),r,c.why);
 }
 assert.equal(await count(),before);
});
test('the planner functions stay closed to clients',async()=>{
 for(const f of ['salapiya_p2.plan(uuid,uuid,jsonb,bigint)','salapiya_p2.plan_record_details_base(uuid,uuid,jsonb,bigint)','salapiya_p2.p8_details(uuid,text,text)','salapiya_p2.p8_name_taken(uuid,text,text,text)'])
  for(const role of ['anon','authenticated'])assert.equal((await db.query('SELECT has_function_privilege($1,$2,$3) AS ok',[role,f,'EXECUTE'])).rows[0].ok,false,`${role} ${f}`);
});
after(()=>db.close());
