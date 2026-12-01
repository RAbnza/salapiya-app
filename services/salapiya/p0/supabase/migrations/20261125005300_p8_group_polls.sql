BEGIN;
-- Simpler groups (0.8, rule R12). Two additions to a group's tools, neither of
-- them money:
--  * a plan's description (`groupPlan.notes`);
--  * Polls & Questions: a poll is a question with options people vote on; a
--    question takes replies and can be marked answered. Both keep a history of
--    their edits, written here so no edit can skip it.
-- No table, stream, policy or group document changes. Every write still goes
-- through p8_apply; this only adds kinds, fields and checks.

DO $$BEGIN
 IF EXISTS(SELECT 1 FROM salapiya_p8.kind WHERE kind IN ('groupPoll','groupQuestion'))
  OR EXISTS(SELECT 1 FROM salapiya_p8.field WHERE (kind,target,key)=('groupPlan','list','notes')) THEN
  RAISE EXCEPTION 'polls or groupPlan.notes already exist; refusing to add them again';
 END IF;
END $$;

-- A plan's description. Rows written before get the key with an empty value;
-- `change_no` moves so devices take the new copy and `version` stays, so
-- nobody's edit is refused for it.
INSERT INTO salapiya_p8.field VALUES ('groupPlan','list','notes','long');
UPDATE public.p8_list SET fields=fields||'{"notes":""}'::jsonb,change_no=change_no+1 WHERE kind='groupPlan' AND NOT fields ? 'notes';

-- Polls: the list is the question; items are its options, each person's
-- votes, and the change rows written below. `round` belongs to the server: it
-- moves when an edit changes what a vote means, and only votes in the current
-- round count. Closed is archived.
-- Questions: the list is the question; items are replies and change rows.
-- `answer` names the reply that answered it. Answered is archived.
INSERT INTO salapiya_p8.kind VALUES
 ('groupPoll','{group}',true,false,NULL,false),
 ('groupQuestion','{group}',true,false,NULL,false);
INSERT INTO salapiya_p8.field VALUES
 ('groupPoll','list','name','name'),('groupPoll','list','details','long'),('groupPoll','list','multi','flag'),
 ('groupPoll','list','shown','flag'),('groupPoll','list','closes','day'),('groupPoll','list','round','count'),
 ('groupPoll','item','type','enum:option|vote|change'),('groupPoll','item','name','label'),('groupPoll','item','option','ref'),
 ('groupPoll','item','round','position'),
 ('groupPoll','item','what','enum:|started|question|details|options|choices|shown|closes|closed|reopened'),
 ('groupPoll','item','before','long'),('groupPoll','item','after','long'),('groupPoll','item','position','position'),
 ('groupQuestion','list','name','name'),('groupQuestion','list','details','long'),('groupQuestion','list','answer','ref'),
 ('groupQuestion','item','type','enum:reply|change'),('groupQuestion','item','text','long'),('groupQuestion','item','about','ref'),
 ('groupQuestion','item','what','enum:|asked|question|details|answer|answered|reopened|reply|deleted'),
 ('groupQuestion','item','before','long'),('groupQuestion','item','after','long');

-- The tools a group can turn on, always in this order. Polls & Questions
-- comes last so every group's stored order stays as it was.
CREATE OR REPLACE FUNCTION salapiya_p3.tools(x jsonb) RETURNS jsonb LANGUAGE plpgsql IMMUTABLE SET search_path='' AS $$
BEGIN
 IF jsonb_typeof(x) IS DISTINCT FROM 'array' OR jsonb_array_length(x)>5
   OR EXISTS(SELECT 1 FROM jsonb_array_elements(x) e WHERE jsonb_typeof(e)<>'string' OR e#>>'{}' NOT IN ('lists','tasks','plan','notes','polls'))
   OR (SELECT count(DISTINCT e) FROM jsonb_array_elements_text(x) e)<>jsonb_array_length(x)
 THEN PERFORM salapiya_p3.fail('Unsupported tools'); END IF;
 RETURN (SELECT coalesce(jsonb_agg(t ORDER BY array_position(ARRAY['lists','tasks','plan','notes','polls'],t)),'[]') FROM jsonb_array_elements_text(x) t);
END $$;

-- Polls & Questions holds something while a poll or a question is still open.
CREATE OR REPLACE FUNCTION salapiya_p3.tool_in_use(g uuid,tool text) RETURNS boolean LANGUAGE sql STABLE SET search_path='' AS $$
 SELECT CASE tool
  WHEN 'lists' THEN EXISTS(SELECT 1 FROM public.p8_list WHERE group_id=g AND kind IN ('groupList','grocery') AND NOT deleted AND NOT archived)
  WHEN 'tasks' THEN EXISTS(SELECT 1 FROM public.p8_item WHERE group_id=g AND kind='groupTasks' AND NOT deleted AND NOT done)
  WHEN 'plan' THEN EXISTS(SELECT 1 FROM public.p8_list WHERE group_id=g AND kind='groupPlan' AND NOT deleted AND NOT archived)
  WHEN 'notes' THEN EXISTS(SELECT 1 FROM public.p8_item WHERE group_id=g AND kind='groupNotes' AND NOT deleted)
  WHEN 'polls' THEN EXISTS(SELECT 1 FROM public.p8_list WHERE group_id=g AND kind IN ('groupPoll','groupQuestion') AND NOT deleted AND NOT archived)
  ELSE false END $$;

-- One row of a poll's or question's history: who changed what, and the value
-- before and after. Only this function writes them.
CREATE FUNCTION salapiya_p8.change_row(l public.p8_list,actor uuid,what text,about text,before text,after text) RETURNS void
LANGUAGE plpgsql SET search_path='' AS $$
DECLARE stamp timestamptz:=clock_timestamp();
BEGIN
 INSERT INTO public.p8_item VALUES(gen_random_uuid(),l.id,'group',NULL,NULL,l.group_id,l.kind,1,1,
  CASE l.kind WHEN 'groupPoll' THEN jsonb_build_object('type','change','name','','option',coalesce(about,''),'round','',
    'what',what,'before',left(coalesce(before,''),5000),'after',left(coalesce(after,''),5000),'position','')
   ELSE jsonb_build_object('type','change','text','','about',coalesce(about,''),
    'what',what,'before',left(coalesce(before,''),5000),'after',left(coalesce(after,''),5000)) END,
  false,NULL,NULL,false,false,actor,stamp,actor,stamp);
END $$;

-- Live votes in a poll's current round.
CREATE FUNCTION salapiya_p8.votes_now(l public.p8_list) RETURNS boolean LANGUAGE sql STABLE SET search_path='' AS $$
 SELECT EXISTS(SELECT 1 FROM public.p8_item WHERE list_id=l.id AND NOT deleted AND fields->>'type'='vote' AND fields->>'round'=l.fields->>'round') $$;

-- Polls and questions get their own checks before the earlier apply sees the
-- operation, and their history after it. Every other kind reaches the earlier
-- apply as it is.
--  * Change rows are never written, edited or deleted by anyone.
--  * A vote is written, changed and deleted only by the person who cast it;
--    it names a live option of its poll in the poll's current round; one vote
--    per option each, and one in all on a one-choice poll.
--  * A poll's options are changed by its starter or an admin.
--  * A reply is edited only by its author (deleted by its author or an admin,
--    as any item).
--  * The round moves when the options, one or more choices, or "show who
--    voted" change once someone has voted, so earlier votes stop counting.
ALTER FUNCTION salapiya_p8.apply(uuid,jsonb) RENAME TO apply_polls_base;
CREATE FUNCTION salapiya_p8.apply(actor uuid,o jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $$
DECLARE v_kind text:=o->>'kind';v_op text:=o->>'op';v_target text:=o->>'target';v_group uuid;v_list uuid;v_record uuid;
 f jsonb:=o->'fields';member public.p8_member;admin boolean;lst public.p8_list;now_lst public.p8_list;itm public.p8_item;
 t text;result jsonb;voted boolean;n integer;k text;w text;
BEGIN
 IF v_kind NOT IN ('groupPoll','groupQuestion') OR o->>'scope' IS DISTINCT FROM 'group' OR v_target NOT IN ('list','item')
  OR v_op NOT IN ('put','archive','delete') OR o->>'group' !~ '^[0-9a-f]{8}-' OR o->>'list' !~ '^[0-9a-f]{8}-' THEN
  RETURN salapiya_p8.apply_polls_base(actor,o);
 END IF;
 v_group:=(o->>'group')::uuid;v_list:=(o->>'list')::uuid;
 SELECT * INTO member FROM public.p8_member WHERE group_id=v_group AND member_id=actor;
 -- Not an active member: the earlier apply refuses it as it always did.
 IF member.id IS NULL OR member.archived THEN RETURN salapiya_p8.apply_polls_base(actor,o);END IF;
 admin:=member.role IN ('owner','admin');
 PERFORM pg_advisory_xact_lock(hashtextextended(v_group::text,80));
 SELECT * INTO lst FROM public.p8_list WHERE id=v_list AND group_id=v_group AND kind=v_kind;

 IF v_target='list' THEN
  IF v_kind='groupPoll' AND v_op='put' AND jsonb_typeof(f)='object' THEN
   n:=CASE WHEN lst.id IS NULL OR lst.deleted THEN 1 ELSE coalesce(nullif(lst.fields->>'round','')::integer,1) END;
   IF lst.id IS NOT NULL AND NOT lst.deleted AND salapiya_p8.votes_now(lst)
    AND ((lst.fields->>'multi') IS DISTINCT FROM (f->>'multi') OR (lst.fields->>'shown') IS DISTINCT FROM (f->>'shown')) THEN n:=n+1;END IF;
   IF f ? 'round' THEN f:=jsonb_set(f,'{round}',to_jsonb(n::text));o:=jsonb_set(o,'{fields}',f);END IF;
  END IF;
  IF v_kind='groupQuestion' AND v_op='put' AND jsonb_typeof(f)='object' AND coalesce(f->>'answer','')<>''
   AND f->>'answer' ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
   AND (lst.fields->>'answer') IS DISTINCT FROM (f->>'answer')
   AND NOT EXISTS(SELECT 1 FROM public.p8_item WHERE id=(f->>'answer')::uuid AND list_id=v_list AND NOT deleted AND fields->>'type'='reply')
  THEN PERFORM salapiya_p8.fail('invalid');END IF;
  result:=salapiya_p8.apply_polls_base(actor,o);
  SELECT * INTO now_lst FROM public.p8_list WHERE id=v_list;
  IF v_op='put' AND (lst.id IS NULL OR lst.deleted) THEN
   PERFORM salapiya_p8.change_row(now_lst,actor,CASE v_kind WHEN 'groupPoll' THEN 'started' ELSE 'asked' END,'','','');
  ELSIF v_op='put' THEN
   FOR k,w IN SELECT * FROM (VALUES ('name','question'),('details','details'),('multi','choices'),('shown','shown'),('closes','closes'),('answer','answer')) x(k,w) LOOP
    IF now_lst.fields ? k AND (lst.fields->>k) IS DISTINCT FROM (now_lst.fields->>k) THEN
     PERFORM salapiya_p8.change_row(now_lst,actor,w,CASE WHEN k='answer' THEN now_lst.fields->>k ELSE '' END,lst.fields->>k,now_lst.fields->>k);
    END IF;
   END LOOP;
  ELSIF v_op='archive' AND lst.archived IS DISTINCT FROM now_lst.archived THEN
   PERFORM salapiya_p8.change_row(now_lst,actor,CASE WHEN NOT now_lst.archived THEN 'reopened' WHEN v_kind='groupPoll' THEN 'closed' ELSE 'answered' END,'','','');
  END IF;
  RETURN result;
 END IF;

 v_record:=(o->>'record')::uuid;
 SELECT * INTO itm FROM public.p8_item WHERE id=v_record AND list_id=v_list;
 t:=CASE WHEN v_op='put' AND jsonb_typeof(f)='object' THEN f->>'type' ELSE itm.fields->>'type' END;
 IF t='change' OR itm.fields->>'type'='change' THEN PERFORM salapiya_p8.fail('access');END IF;
 IF itm.id IS NOT NULL AND NOT itm.deleted AND v_op='put' AND (itm.fields->>'type') IS DISTINCT FROM t THEN PERFORM salapiya_p8.fail('invalid');END IF;
 IF v_kind='groupPoll' AND lst.id IS NOT NULL THEN
  IF t='option' THEN
   IF NOT admin AND lst.created_by IS DISTINCT FROM actor THEN PERFORM salapiya_p8.fail('access');END IF;
   IF v_op='put' AND jsonb_typeof(f)='object' AND (f->>'name'='' OR f->>'option'<>'' OR f->>'what'<>'' OR f->>'before'<>'' OR f->>'after'<>'')
   THEN PERFORM salapiya_p8.fail('invalid');END IF;
  ELSIF t='vote' THEN
   IF itm.id IS NOT NULL AND itm.created_by IS DISTINCT FROM actor THEN PERFORM salapiya_p8.fail('access');END IF;
   IF v_op='archive' THEN PERFORM salapiya_p8.fail('invalid');END IF;
   IF v_op='put' AND jsonb_typeof(f)='object' THEN
    IF f->>'name'<>'' OR f->>'what'<>'' OR f->>'before'<>'' OR f->>'after'<>''
     OR f->>'option' !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
     OR (f->>'round') IS DISTINCT FROM (lst.fields->>'round')
     OR NOT EXISTS(SELECT 1 FROM public.p8_item WHERE id=(f->>'option')::uuid AND list_id=v_list AND NOT deleted AND fields->>'type'='option')
     OR EXISTS(SELECT 1 FROM public.p8_item WHERE list_id=v_list AND id<>v_record AND NOT deleted AND created_by=actor
       AND fields->>'type'='vote' AND fields->>'round'=lst.fields->>'round'
       AND (fields->>'option'=f->>'option' OR lst.fields->>'multi'='false'))
    THEN PERFORM salapiya_p8.fail('invalid');END IF;
   END IF;
  END IF;
 ELSIF v_kind='groupQuestion' AND t='reply' THEN
  IF v_op='put' AND itm.id IS NOT NULL AND NOT itm.deleted AND itm.created_by IS DISTINCT FROM actor THEN PERFORM salapiya_p8.fail('access');END IF;
  IF v_op='archive' THEN PERFORM salapiya_p8.fail('invalid');END IF;
  IF v_op='put' AND jsonb_typeof(f)='object' AND (btrim(f->>'text')='' OR f->>'about'<>'' OR f->>'what'<>'' OR f->>'before'<>'' OR f->>'after'<>'')
  THEN PERFORM salapiya_p8.fail('invalid');END IF;
 END IF;
 voted:=v_kind='groupPoll' AND lst.id IS NOT NULL AND EXISTS(SELECT 1 FROM public.p8_item WHERE list_id=v_list AND NOT deleted AND fields->>'type'='vote');
 result:=salapiya_p8.apply_polls_base(actor,o);
 SELECT * INTO now_lst FROM public.p8_list WHERE id=v_list;
 -- An option changed once people voted: it's history, and if anyone voted in
 -- this round the round moves so they vote again.
 IF t='option' AND voted AND (v_op='delete' OR itm.id IS NULL OR itm.deleted OR (itm.fields->>'name') IS DISTINCT FROM (f->>'name')) THEN
  PERFORM salapiya_p8.change_row(now_lst,actor,'options',v_record::text,
   CASE WHEN itm.id IS NULL OR itm.deleted THEN '' ELSE itm.fields->>'name' END,CASE WHEN v_op='delete' THEN '' ELSE f->>'name' END);
  IF salapiya_p8.votes_now(now_lst) THEN
   UPDATE public.p8_list SET fields=jsonb_set(fields,'{round}',to_jsonb(((fields->>'round')::integer+1)::text)),change_no=change_no+1 WHERE id=v_list;
  END IF;
 ELSIF t='reply' AND itm.id IS NOT NULL AND NOT itm.deleted THEN
  IF v_op='delete' THEN
   PERFORM salapiya_p8.change_row(now_lst,actor,'deleted',v_record::text,itm.fields->>'text','');
  ELSIF v_op='put' AND (itm.fields->>'text') IS DISTINCT FROM (f->>'text') THEN
   PERFORM salapiya_p8.change_row(now_lst,actor,'reply',v_record::text,itm.fields->>'text',f->>'text');
  END IF;
 END IF;
 RETURN result;
END $$;

REVOKE ALL ON FUNCTION salapiya_p3.tools(jsonb),salapiya_p3.tool_in_use(uuid,text),salapiya_p8.change_row(public.p8_list,uuid,text,text,text,text),
 salapiya_p8.votes_now(public.p8_list),salapiya_p8.apply(uuid,jsonb),salapiya_p8.apply_polls_base(uuid,jsonb)
 FROM PUBLIC,anon,authenticated;
NOTIFY pgrst,'reload schema';
COMMIT;
