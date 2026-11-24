BEGIN;
-- Groups as a shared space (0.8, rule R9). A group can turn on tools (lists,
-- tasks, a plan, notes), bills and payments can say which plan they belong to,
-- and a bill can say which repeating bill and period it was added for. Nothing
-- here is money: the tags only decide what a plan's figures count. No table,
-- stream, policy or stored group document changes; every new key is optional,
-- and a group without `tools` reads as one that only splits bills.

-- Two fields the Lists milestone didn't define: the plan a "things to get" list
-- counts toward, and who's in a repeating bill with their parts. Every write
-- names a kind's whole key set, so rows written before get the key with an
-- empty value. `change_no` moves so devices take the new copy; `version` stays,
-- so nobody's edit is refused for it.
DO $$BEGIN
 IF EXISTS(SELECT 1 FROM salapiya_p8.field WHERE (kind,target,key) IN (('groupList','list','plan'),('billTemplate','list','shares'))) THEN
  RAISE EXCEPTION 'groupList.plan or billTemplate.shares already exists; refusing to add it again';
 END IF;
END $$;
INSERT INTO salapiya_p8.field VALUES ('groupList','list','plan','ref'),('billTemplate','list','shares','shares');
UPDATE public.p8_list SET fields=fields||'{"plan":""}'::jsonb,change_no=change_no+1 WHERE kind='groupList' AND NOT fields ? 'plan';
UPDATE public.p8_list SET fields=fields||'{"shares":""}'::jsonb,change_no=change_no+1 WHERE kind='billTemplate' AND NOT fields ? 'shares';

-- The tools a group can turn on, always in this order.
CREATE FUNCTION salapiya_p3.tools(x jsonb) RETURNS jsonb LANGUAGE plpgsql IMMUTABLE SET search_path='' AS $$
BEGIN
 IF jsonb_typeof(x) IS DISTINCT FROM 'array' OR jsonb_array_length(x)>4
   OR EXISTS(SELECT 1 FROM jsonb_array_elements(x) e WHERE jsonb_typeof(e)<>'string' OR e#>>'{}' NOT IN ('lists','tasks','plan','notes'))
   OR (SELECT count(DISTINCT e) FROM jsonb_array_elements_text(x) e)<>jsonb_array_length(x)
 THEN PERFORM salapiya_p3.fail('Unsupported tools'); END IF;
 RETURN (SELECT coalesce(jsonb_agg(t ORDER BY array_position(ARRAY['lists','tasks','plan','notes'],t)),'[]') FROM jsonb_array_elements_text(x) t);
END $$;

-- A tool holds something while it has open lists, open tasks, an unfinished
-- plan or notes. It can't be turned off then, so nothing anyone wrote is hidden.
CREATE FUNCTION salapiya_p3.tool_in_use(g uuid,tool text) RETURNS boolean LANGUAGE sql STABLE SET search_path='' AS $$
 SELECT CASE tool
  WHEN 'lists' THEN EXISTS(SELECT 1 FROM public.p8_list WHERE group_id=g AND kind IN ('groupList','grocery') AND NOT deleted AND NOT archived)
  WHEN 'tasks' THEN EXISTS(SELECT 1 FROM public.p8_item WHERE group_id=g AND kind='groupTasks' AND NOT deleted AND NOT done)
  WHEN 'plan' THEN EXISTS(SELECT 1 FROM public.p8_list WHERE group_id=g AND kind='groupPlan' AND NOT deleted AND NOT archived)
  WHEN 'notes' THEN EXISTS(SELECT 1 FROM public.p8_item WHERE group_id=g AND kind='groupNotes' AND NOT deleted)
  ELSE false END $$;

-- The base gains the optional keys. Each needle has to appear exactly once or
-- the migration stops; every other line of the base stays as it is.
DO $patch$
DECLARE d text:=pg_get_functiondef('salapiya_p3.apply_v1(uuid,uuid,jsonb)'::regprocedure);n text;r text;
BEGIN
 FOR n,r IN VALUES
  ($n$WHEN 'create' THEN ARRAY['name','participant','display']$n$,$r$WHEN 'create' THEN ARRAY['name','participant','display','tools']$r$),
  ($n$WHEN 'bill' THEN ARRAY['name','date','total','paid','shares','method']$n$,$r$WHEN 'bill' THEN ARRAY['name','date','total','paid','shares','method','plan','template']$r$),
  ($n$WHEN 'correct' THEN ARRAY['bill','revision','name','date','total','paid','shares','method','reason']$n$,$r$WHEN 'correct' THEN ARRAY['bill','revision','name','date','total','paid','shares','method','reason','plan','template']$r$),
  ($n$WHEN 'report' THEN ARRAY['sender','recipient','date','amount','mode','allocations','acknowledge']$n$,$r$WHEN 'report' THEN ARRAY['sender','recipient','date','amount','mode','allocations','acknowledge','plan']$r$),
  ($n$'bills','{}'::jsonb,'settlements','{}'::jsonb,'activity','[]'::jsonb);$n$,$r$'bills','{}'::jsonb,'settlements','{}'::jsonb,'activity','[]'::jsonb)||jsonb_strip_nulls(jsonb_build_object('tools',v->'tools'));$r$),
  ($n$'method',v->>'method','reason',v->>'reason','actor',actor::text,'at',stamp);$n$,$r$'method',v->>'method','reason',v->>'reason','actor',actor::text,'at',stamp)||jsonb_strip_nulls(jsonb_build_object('plan',v->'plan','template',v->'template'));$r$),
  ($n$'events',jsonb_build_array(jsonb_build_object('state','pending','actor',actor::text,'at',stamp)));$n$,$r$'events',jsonb_build_array(jsonb_build_object('state','pending','actor',actor::text,'at',stamp)))||jsonb_strip_nulls(jsonb_build_object('plan',v->'plan'));$r$)
 LOOP
  IF (length(d)-length(replace(d,n,'')))/length(n)<>1 THEN RAISE EXCEPTION 'Unexpected group definition: %',n;END IF;
  d:=replace(d,n,r);
 END LOOP;
 EXECUTE d;
END $patch$;

-- Turning tools on and off: the main admin and admins, in an open group. It
-- repeats the base apply's frame (shape and key checks, the group lock,
-- membership, archive and version checks; then the version, activity entry,
-- publish and the 10 MiB bound).
CREATE FUNCTION salapiya_p3.apply_tools(actor uuid,cid uuid,cmd jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $$
DECLARE g uuid:=(cmd->>'group')::uuid;v jsonb:=cmd->'values';doc jsonb;me text;seq bigint;stamp text:=clock_timestamp()::text;
 before jsonb;after jsonb;t text;
BEGIN
 IF jsonb_typeof(cmd) IS DISTINCT FROM 'object' OR cmd-ARRAY['contract','group','op','version','values']<>'{}' OR
   NOT(cmd ?& ARRAY['contract','group','op','version','values']) OR cmd->'contract' IS DISTINCT FROM '3' OR
   jsonb_typeof(v) IS DISTINCT FROM 'object' OR octet_length(cmd::text)>131072 OR g IS NULL
 THEN PERFORM salapiya_p3.fail('Invalid group command'); END IF;
 IF v-ARRAY['tools']<>'{}' OR NOT v ? 'tools' THEN PERFORM salapiya_p3.fail('Unsupported group fields'); END IF;
 after:=salapiya_p3.tools(v->'tools');
 PERFORM pg_advisory_xact_lock(hashtextextended(g::text,3));
 SELECT document,version INTO doc,seq FROM salapiya_p3.groups WHERE id=g FOR UPDATE;
 IF doc IS NULL THEN PERFORM salapiya_p3.fail('Group unavailable'); END IF;
 SELECT p.key INTO me FROM jsonb_each(doc->'people') p WHERE p.value->>'user'=actor::text;
 IF me IS NULL THEN PERFORM salapiya_p3.fail('Group unavailable'); END IF;
 IF NOT coalesce((doc->'people'->me->>'active')::boolean,false) THEN PERFORM salapiya_p3.fail('Current membership required'); END IF;
 IF (doc->>'archived')::boolean THEN PERFORM salapiya_p3.fail('Group is archived'); END IF;
 IF (cmd->>'version')::bigint IS DISTINCT FROM seq THEN PERFORM salapiya_p3.fail('Group changed; refresh and review'); END IF;
 IF NOT(doc->>'owner'=me OR salapiya_p3.is_admin(doc,me)) THEN PERFORM salapiya_p3.fail('Admin required'); END IF;
 before:=CASE WHEN jsonb_typeof(doc->'tools')='array' THEN doc->'tools' ELSE '[]'::jsonb END;
 IF before=after THEN PERFORM salapiya_p3.fail('Tools unchanged'); END IF;
 FOR t IN SELECT jsonb_array_elements_text(before) EXCEPT SELECT jsonb_array_elements_text(after) LOOP
   IF salapiya_p3.tool_in_use(g,t) THEN PERFORM salapiya_p3.fail('Tool in use'); END IF;
 END LOOP;
 doc:=jsonb_set(doc,'{tools}',after);
 seq:=seq+1;doc:=jsonb_set(doc,'{version}',to_jsonb(seq));
 doc:=jsonb_set(doc,'{activity}',doc->'activity'||jsonb_build_array(jsonb_build_object('id',cid::text,'op','tools','actor',actor::text,'at',stamp,'reason',NULL,'tools',after,'from',before)));
 IF octet_length(doc::text)>10485760 THEN PERFORM salapiya_p3.fail('Group history exceeds the reviewed 10 MiB bound; export and review capacity');END IF;
 UPDATE salapiya_p3.groups SET version=seq,document=doc WHERE id=g;
 PERFORM salapiya_p3.publish(g);
 RETURN jsonb_build_object('id',cid::text,'owner_id',actor::text,'group_id',g::text,'outcome','accepted','version',seq);
END $$;

-- `tools` goes to apply_tools. A plan or template tag is checked against the
-- group's lists before the earlier apply sees it: a plan must be one of this
-- group's plans (an open one for a new bill or payment), and a period of a
-- repeating bill takes one bill only. A correction that leaves a tag out keeps
-- the bill's current one (so an older app's correction doesn't untag it); an
-- empty string takes it off. Everything else reaches the earlier apply as is.
ALTER FUNCTION salapiya_p3.apply(uuid,uuid,jsonb) RENAME TO apply_tools_base;
CREATE FUNCTION salapiya_p3.apply(actor uuid,cid uuid,cmd jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $$
DECLARE g uuid;op text:=cmd->>'op';v jsonb:=cmd->'values';doc jsonb;me text;current jsonb;tag text;key text;l record;
BEGIN
 IF op='tools' THEN RETURN salapiya_p3.apply_tools(actor,cid,cmd); END IF;
 IF op NOT IN ('create','bill','correct','report') OR jsonb_typeof(v) IS DISTINCT FROM 'object' THEN
   RETURN salapiya_p3.apply_tools_base(actor,cid,cmd);
 END IF;
 IF op='create' THEN
   IF v ? 'tools' THEN cmd:=jsonb_set(cmd,'{values,tools}',salapiya_p3.tools(v->'tools')); END IF;
   RETURN salapiya_p3.apply_tools_base(actor,cid,cmd);
 END IF;
 g:=(cmd->>'group')::uuid;
 PERFORM pg_advisory_xact_lock(hashtextextended(g::text,3));
 SELECT document INTO doc FROM salapiya_p3.groups WHERE id=g;
 SELECT p.key INTO me FROM jsonb_each(doc->'people') p WHERE p.value->>'user'=actor::text;
 -- Not someone this group knows: the earlier apply answers as it always did.
 IF doc IS NULL OR me IS NULL THEN RETURN salapiya_p3.apply_tools_base(actor,cid,cmd); END IF;
 IF op='correct' THEN current:=doc->'bills'->(v->>'bill')->'revisions'->-1; END IF;
 FOREACH key IN ARRAY CASE WHEN op='report' THEN ARRAY['plan'] ELSE ARRAY['plan','template'] END LOOP
   IF NOT v ? key THEN
     IF current ? key THEN v:=v||jsonb_build_object(key,current->key); END IF;
     CONTINUE;
   END IF;
   IF jsonb_typeof(v->key) IS DISTINCT FROM 'string' THEN PERFORM salapiya_p3.fail('Unsupported group fields'); END IF;
   tag:=v->>key;
   IF tag='' THEN v:=v-key;CONTINUE; END IF;
   IF key='plan' THEN
     IF tag !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' THEN PERFORM salapiya_p3.fail('Plan unavailable'); END IF;
     SELECT archived,deleted INTO l FROM public.p8_list WHERE id=tag::uuid AND group_id=g AND kind='groupPlan';
     IF l IS NULL OR l.deleted OR (l.archived AND current->>'plan' IS DISTINCT FROM tag) THEN PERFORM salapiya_p3.fail('Plan unavailable'); END IF;
   ELSE
     IF tag !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}:[0-9]{4}-[0-9]{2}-[0-9]{2}$' THEN PERFORM salapiya_p3.fail('Repeating bill unavailable'); END IF;
     PERFORM salapiya_p2.day(right(tag,10));
     SELECT archived,deleted INTO l FROM public.p8_list WHERE id=left(tag,36)::uuid AND group_id=g AND kind='billTemplate';
     IF l IS NULL OR l.deleted THEN PERFORM salapiya_p3.fail('Repeating bill unavailable'); END IF;
     IF EXISTS(SELECT 1 FROM jsonb_each(doc->'bills') b WHERE b.value->'revisions'->-1->>'template'=tag AND (op='bill' OR b.key<>v->>'bill'))
     THEN PERFORM salapiya_p3.fail('Already added for this period'); END IF;
   END IF;
 END LOOP;
 RETURN salapiya_p3.apply_tools_base(actor,cid,jsonb_set(cmd,'{values}',v));
END $$;

REVOKE ALL ON FUNCTION salapiya_p3.tools(jsonb),salapiya_p3.tool_in_use(uuid,text),salapiya_p3.apply_tools(uuid,uuid,jsonb),
 salapiya_p3.apply_tools_base(uuid,uuid,jsonb),salapiya_p3.apply(uuid,uuid,jsonb),salapiya_p3.apply_v1(uuid,uuid,jsonb)
 FROM PUBLIC,anon,authenticated;
NOTIFY pgrst,'reload schema';
COMMIT;
