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
// Written by apps/salapiya/test/p4_planning_test.dart from the native planner.
const fixture=JSON.parse(await readFile(new URL('../../../contracts/salapiya/p8_budget_series.json',import.meta.url),'utf8'));
const actor=randomUUID(),profile=fixture.profile;
await db.query('INSERT INTO auth.users(id) VALUES($1)',[actor]);await db.query('INSERT INTO auth.sessions VALUES($1,$1)',[actor]);
const rpc=(name,args=[])=>db.transaction(async tx=>{
 await tx.exec('SET LOCAL ROLE authenticated');await tx.query("SELECT set_config('request.jwt.claim.sub',$1,true),set_config('request.jwt.claims',$2,true)",[actor,JSON.stringify({sub:actor,session_id:actor})]);
 return (await tx.query(`SELECT ${name}(${args.map((_,i)=>'$'+(i+1)).join(',')}) AS r`,args)).rows[0].r;
});
const envelope=async payload=>JSON.stringify({contract:2,profile_id:profile,payload,base_revision:(await rpc('p2_profile_boundary')).revision});
const kind=payload=>JSON.parse(payload).kind;
test('PostgreSQL plans every repeating budget command exactly as the native planner does',async()=>{
 const enrollment=randomUUID();await rpc('p2_stage_enrollment',[enrollment,profile,'Repeating budget parity',[]]);await rpc('p2_publish_enrollment',[enrollment]);
 for(const c of fixture.commands){
  const raw=await envelope(c.payload),r=await rpc('p2_submit_command',[c.id,raw]);assert.equal(r.outcome,'accepted',`${kind(c.payload)}: ${r.reason}`);
  const plan=JSON.parse((await db.query('SELECT plan FROM p2_command WHERE id=$1',[c.id])).rows[0].plan);assert.deepEqual(plan,c.plan,kind(c.payload));
  assert.deepEqual(await rpc('p2_submit_command',[c.id,raw]),r);
 }
 assert.ok(fixture.commands.some(c=>kind(c.payload)==='budgetSeries')&&fixture.commands.some(c=>kind(c.payload)==='budgetPeriod'));
});
test('periods are worked out the same: last valid day, twice a month, weekly, every N days, versions in force and the last day',async()=>{
 assert.equal(fixture.periods.length,4);
 for(const p of fixture.periods){
  const rows=(await db.query('SELECT period_start AS start,period_end AS "end",terms::text AS terms FROM salapiya_p2.p8_budget_periods($1,$2,$3)',[profile,p.series,p.through])).rows;
  assert.deepEqual(rows,p.periods,p.series);
 }
});
// Why PostgreSQL refuses each one, so a refusal for some other reason doesn't pass.
const reasons={
 'a one-off budget inside a repeating span':/repeating budget already covers/,
 'a second repeating budget for the category':/overlapping/,
 'a repeating budget over a one-off one':/overlapping/,
 'an archived repeating budget still holds its span':/overlapping/,
 'twice a month needs the earlier day first':/repeat pattern/,
 'a pattern keeps only its own fields':/repeat pattern/,
 'every N days stops at 366':/repeat pattern/,
 'a new one starts on its first day':/starts on its first day/,
 'a new pattern can’t start in this period':/new pattern with the next/,
 'a change starts with this period or the next':/this period or the next/,
 'it can’t stop before the current period ends':/stops after the current period/,
 'the category is fixed':/keeps its category/,
 'a stale version':/current version/,
 'a repeating budget is archived, not reversed':/archived, not reversed/,
 'a period that isn’t one':/not a period/,
 'a period that already has its own limit':/already has its own limit/,
 'one period’s limit needs a reason':/invalid reason/,
 'a stopped budget can’t be changed':/stopped repeating/
};
test('what the native planner refuses, PostgreSQL refuses for the same reason, and nothing is stored',async()=>{
 assert.deepEqual(fixture.refused.map(c=>c.why).sort(),Object.keys(reasons).sort());
 const before=(await db.query('SELECT count(*)::int AS n FROM p2_command WHERE profile_id=$1',[profile])).rows[0].n;
 for(const c of fixture.refused){
  await assert.rejects(db.query('SELECT salapiya_p2.plan($1,$2,$3::jsonb,$4)',[profile,c.id,c.payload,before+1]),reasons[c.why],c.why);
  const raw=await envelope(c.payload),r=await rpc('p2_submit_command',[c.id,raw]);assert.equal(r.outcome,'rejected',c.why);
  assert.deepEqual(await rpc('p2_submit_command',[c.id,raw]),r,c.why);
 }
 assert.equal((await db.query('SELECT count(*)::int AS n FROM p2_command WHERE profile_id=$1',[profile])).rows[0].n,before);
});
test('the planner functions stay closed to clients',async()=>{
 for(const f of ['salapiya_p2.plan(uuid,uuid,jsonb,bigint)','salapiya_p2.plan_budget_series_base(uuid,uuid,jsonb,bigint)','salapiya_p2.p8_budget_periods(uuid,uuid,text)','salapiya_p2.p8_budget_next(jsonb,date)'])
  for(const role of ['anon','authenticated'])assert.equal((await db.query('SELECT has_function_privilege($1,$2,$3) AS ok',[role,f,'EXECUTE'])).rows[0].ok,false,`${role} ${f}`);
});
after(()=>db.close());
