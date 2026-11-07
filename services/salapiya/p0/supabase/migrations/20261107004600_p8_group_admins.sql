BEGIN;
-- Group admins (0.8, rule R3). The owner stays the main admin; `admins` lists
-- the other admins by participant id. A group written before this has no
-- `admins` and reads as having none: rewriting stored documents would need a
-- version bump and an activity entry each, so nothing is rewritten here.

-- An admin is someone in `admins` who is still active and registered. The main
-- admin isn't in the list; their checks read `owner` as before.
CREATE FUNCTION salapiya_p3.is_admin(doc jsonb,pid text) RETURNS boolean LANGUAGE sql IMMUTABLE SET search_path='' AS $$
 SELECT coalesce(pid IS NOT NULL AND pid IS DISTINCT FROM doc->>'owner'
  AND jsonb_typeof(doc->'admins')='array' AND doc->'admins' ? pid
  AND doc->'people'->pid->>'kind'='registered' AND (doc->'people'->pid->>'active')::boolean,false) $$;

-- A confirmed payment whose latest confirmation was made for its recipient,
-- and which the recipient hasn't confirmed themselves since.
CREATE FUNCTION salapiya_p3.open_on_behalf(s jsonb) RETURNS boolean LANGUAGE sql IMMUTABLE SET search_path='' AS $$
 SELECT coalesce(s->>'state'='confirmed' AND (SELECT e.value ? 'onBehalf' FROM jsonb_array_elements(s->'events') WITH ORDINALITY e(value,n)
  WHERE e.value->>'state'='confirmed' ORDER BY e.n DESC LIMIT 1),false) $$;

-- Admins take over what the owner alone did for people and invitations, and
-- for payments from or to someone who isn't registered. Leaving, being removed
-- or becoming the main admin takes a person off `admins`, so someone who comes
-- back starts as a member. Every other line of the base stays as it is; each
-- needle has to appear exactly as often as expected or the migration stops.
DO $patch$
DECLARE d text:=pg_get_functiondef('salapiya_p3.apply_v1(uuid,uuid,jsonb)'::regprocedure);n text;
BEGIN
 n:=$n$IF NOT owner OR (SELECT count(*) FROM jsonb_each(people))>=100 THEN PERFORM salapiya_p3.fail('Owner required; participant limit 100'); END IF;$n$;
 IF (length(d)-length(replace(d,n,'')))/length(n)<>1 THEN RAISE EXCEPTION 'Unexpected manual participant definition';END IF;
 d:=replace(d,n,$r$IF NOT(owner OR salapiya_p3.is_admin(doc,me)) OR (SELECT count(*) FROM jsonb_each(people))>=100 THEN PERFORM salapiya_p3.fail('Admin required; participant limit 100'); END IF;$r$);
 n:=$n$IF NOT owner THEN PERFORM salapiya_p3.fail('Owner required'); END IF;$n$;
 IF (length(d)-length(replace(d,n,'')))/length(n)<>2 THEN RAISE EXCEPTION 'Unexpected invitation definition';END IF;
 d:=replace(d,n,$r$IF NOT(owner OR salapiya_p3.is_admin(doc,me)) THEN PERFORM salapiya_p3.fail('Admin required'); END IF;$r$);
 n:=$n$NOT(owner AND people->pid->>'kind'<>'registered')$n$;
 IF (length(d)-length(replace(d,n,'')))/length(n)<>2 THEN RAISE EXCEPTION 'Unexpected unregistered payment definition';END IF;
 d:=replace(d,n,$r$NOT((owner OR salapiya_p3.is_admin(doc,me)) AND people->pid->>'kind'<>'registered')$r$);
 n:=$n$'left',stamp,'actor',actor::text,'reason',v->>'reason')));$n$;
 IF (length(d)-length(replace(d,n,'')))/length(n)<>1 THEN RAISE EXCEPTION 'Unexpected exit definition';END IF;
 d:=replace(d,n,n||$r$
   IF jsonb_typeof(doc->'admins')='array' THEN doc:=jsonb_set(doc,'{admins}',(doc->'admins')-pid);END IF;$r$);
 n:=$n$doc:=jsonb_set(doc,'{owner}',to_jsonb(pid));$n$;
 IF (length(d)-length(replace(d,n,'')))/length(n)<>1 THEN RAISE EXCEPTION 'Unexpected ownership transfer definition';END IF;
 d:=replace(d,n,n||$r$
   IF jsonb_typeof(doc->'admins')='array' THEN doc:=jsonb_set(doc,'{admins}',(doc->'admins')-pid);END IF;$r$);
 EXECUTE d;
END $patch$;

-- The new operations, and resolve on someone's behalf. Each repeats the base
-- apply's frame (shape and key checks, the group lock, membership, archive and
-- version checks; then the version, activity entry, publish and the 10 MiB
-- bound). Confirming for someone repeats the base's source and balance checks
-- word for word.
CREATE FUNCTION salapiya_p3.apply_admin(actor uuid,cid uuid,cmd jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $$
DECLARE g uuid:=(cmd->>'group')::uuid;op text:=cmd->>'op';v jsonb:=cmd->'values';doc jsonb;people jsonb;
 me text;owner boolean;admin boolean;active boolean;pid text;target text;s jsonb;x jsonb;bill text;how text;
 edges jsonb;seq bigint;stamp text:=clock_timestamp()::text;entry jsonb:='{}';state text;newname text;
BEGIN
 IF jsonb_typeof(cmd) IS DISTINCT FROM 'object' OR cmd-ARRAY['contract','group','op','version','values']<>'{}' OR
   NOT(cmd ?& ARRAY['contract','group','op','version','values']) OR cmd->'contract' IS DISTINCT FROM '3' OR
   jsonb_typeof(v) IS DISTINCT FROM 'object' OR octet_length(cmd::text)>131072 OR g IS NULL
 THEN PERFORM salapiya_p3.fail('Invalid group command'); END IF;
 how:=CASE WHEN op<>'resolve' THEN op WHEN v ? 'onBehalf' THEN 'behalf' ELSE 'followup' END;
 IF v - (CASE how WHEN 'role' THEN ARRAY['participant','admin'] WHEN 'rename' THEN ARRAY['participant','name']
   WHEN 'behalf' THEN ARRAY['settlement','state','reason','acknowledge','onBehalf']
   WHEN 'followup' THEN ARRAY['settlement','state','reason','acknowledge'] ELSE ARRAY[]::text[] END) <> '{}'
 THEN PERFORM salapiya_p3.fail('Unsupported group fields'); END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended(g::text,3));
 SELECT document,version INTO doc,seq FROM salapiya_p3.groups WHERE id=g FOR UPDATE;
 IF doc IS NULL THEN PERFORM salapiya_p3.fail('Group unavailable'); END IF;
 SELECT p.key INTO me FROM jsonb_each(doc->'people') p WHERE p.value->>'user'=actor::text;
 IF me IS NULL THEN PERFORM salapiya_p3.fail('Group unavailable'); END IF;
 people:=doc->'people';owner:=coalesce(doc->>'owner'=me,false);admin:=owner OR salapiya_p3.is_admin(doc,me);
 active:=coalesce((people->me->>'active')::boolean,false);
 IF NOT active AND how<>'followup' THEN PERFORM salapiya_p3.fail('Current membership required'); END IF;
 IF (doc->>'archived')::boolean AND how IN ('role','rename') THEN PERFORM salapiya_p3.fail('Group is archived'); END IF;
 -- As in 20261025001000: a former member's answer doesn't need the current version.
 IF active AND (cmd->>'version')::bigint IS DISTINCT FROM seq THEN PERFORM salapiya_p3.fail('Group changed; refresh and review'); END IF;
 CASE how
 WHEN 'role' THEN
   IF NOT owner THEN PERFORM salapiya_p3.fail('Main admin required'); END IF;
   pid:=v->>'participant';
   IF jsonb_typeof(v->'admin') IS DISTINCT FROM 'boolean' OR pid IS NULL OR NOT people ? pid OR pid=me OR
     people->pid->>'kind'<>'registered' OR NOT coalesce((people->pid->>'active')::boolean,false)
   THEN PERFORM salapiya_p3.fail('Choose an active registered member'); END IF;
   IF (v->>'admin')::boolean=salapiya_p3.is_admin(doc,pid) THEN PERFORM salapiya_p3.fail('Role unchanged'); END IF;
   x:=(CASE WHEN jsonb_typeof(doc->'admins')='array' THEN doc->'admins' ELSE '[]'::jsonb END)-pid;
   IF (v->>'admin')::boolean THEN x:=x||jsonb_build_array(pid); END IF;
   doc:=jsonb_set(doc,'{admins}',x);
   doc:=jsonb_set(doc,ARRAY['people',pid,'intervals'],people->pid->'intervals'||jsonb_build_array(jsonb_build_object('adminAt',stamp,'admin',v->'admin','actor',actor::text)));
   entry:=jsonb_build_object('participant',pid,'admin',v->'admin');
 WHEN 'rename' THEN
   IF NOT admin THEN PERFORM salapiya_p3.fail('Admin required'); END IF;
   newname:=salapiya_p3.text(v,'name');pid:=v->>'participant';
   IF pid IS NULL THEN
     IF newname=doc->>'name' THEN PERFORM salapiya_p3.fail('Name unchanged'); END IF;
     entry:=jsonb_build_object('participant',NULL,'from',doc->>'name','to',newname);
     doc:=jsonb_set(doc,'{name}',to_jsonb(newname));
   ELSE
     IF NOT people ? pid OR people->pid->>'kind'<>'manual' OR people->pid->>'user' IS NOT NULL OR
       NOT coalesce((people->pid->>'active')::boolean,false)
     THEN PERFORM salapiya_p3.fail('Rename someone who isn''t registered'); END IF;
     IF newname=people->pid->>'name' THEN PERFORM salapiya_p3.fail('Name unchanged'); END IF;
     entry:=jsonb_build_object('participant',pid,'from',people->pid->>'name','to',newname);
     doc:=jsonb_set(doc,ARRAY['people',pid,'name'],to_jsonb(newname));
   END IF;
 WHEN 'behalf' THEN
   target:=v->>'settlement';s:=doc->'settlements'->target;
   IF s IS NULL OR v->>'state' IS DISTINCT FROM 'confirmed' OR v->'onBehalf' IS DISTINCT FROM 'true' THEN PERFORM salapiya_p3.fail('Settlement unavailable'); END IF;
   IF s->>'state'<>'pending' THEN PERFORM salapiya_p3.fail('Invalid settlement transition'); END IF;
   pid:=s->>'recipient';
   IF pid=me THEN PERFORM salapiya_p3.fail('Recipient confirms directly'); END IF;
   IF people->pid->>'kind'<>'registered' THEN PERFORM salapiya_p3.fail('Unregistered recipient uses manual confirmation'); END IF;
   IF admin THEN state:='admin';
   ELSIF s->>'sender'=me AND (s->'events'->0->>'at')::timestamptz<=clock_timestamp()-interval '3 days' THEN state:='sender';
   ELSE PERFORM salapiya_p3.fail('Admin, or the sender after three days pending, required'); END IF;
   PERFORM salapiya_p3.text(v,'reason');
   IF v->'acknowledge' IS DISTINCT FROM 'true' THEN PERFORM salapiya_p3.fail('Acknowledge the recipient has not confirmed'); END IF;
   -- The base resolve's confirmation checks, unchanged.
   edges:=salapiya_p3.edges(doc);
   FOR bill,x IN SELECT * FROM jsonb_each(s->'allocations') LOOP
     IF x->>'revision' IS DISTINCT FROM doc->'bills'->bill->'revisions'->-1->>'id' OR (x->>'amount')::numeric>salapiya_p3.due(edges,s->>'sender',s->>'recipient',bill) THEN PERFORM salapiya_p3.fail('Payment source changed; cancel and review'); END IF;
   END LOOP;
   IF (s->>'amount')::numeric>salapiya_p3.due(edges,s->>'sender',s->>'recipient') AND s->'acknowledge' IS DISTINCT FROM 'true' THEN PERFORM salapiya_p3.fail('Relationship changed; review advance'); END IF;
   s:=s||jsonb_build_object('state','confirmed','events',s->'events'||jsonb_build_array(jsonb_build_object('id',cid::text,'state','confirmed','actor',actor::text,'reason',v->>'reason','at',stamp,'manual',s->'manual','onBehalf',pid,'by',me,'as',state)));
   doc:=jsonb_set(doc,ARRAY['settlements',target],s);
 WHEN 'followup' THEN
   target:=v->>'settlement';s:=doc->'settlements'->target;state:=v->>'state';
   IF s IS NULL OR s->>'recipient'<>me OR NOT salapiya_p3.open_on_behalf(s) OR state NOT IN ('confirmed','disputed') THEN PERFORM salapiya_p3.fail('Invalid settlement transition'); END IF;
   IF NOT active AND EXISTS(SELECT 1 FROM jsonb_object_keys(s->'allocations') a WHERE NOT(people->me->'entitled' ? a)) THEN PERFORM salapiya_p3.fail('Outside retained entitlement'); END IF;
   IF state='disputed' THEN PERFORM salapiya_p3.text(v,'reason'); END IF;
   s:=s||jsonb_build_object('state',state,'events',s->'events'||jsonb_build_array(jsonb_build_object('id',cid::text,'state',state,'actor',actor::text,'reason',v->>'reason','at',stamp,'manual',s->'manual')));
   doc:=jsonb_set(doc,ARRAY['settlements',target],s);
 ELSE PERFORM salapiya_p3.fail('Unsupported group operation');
 END CASE;
 seq:=seq+1;doc:=jsonb_set(doc,'{version}',to_jsonb(seq));
 doc:=jsonb_set(doc,'{activity}',doc->'activity'||jsonb_build_array(jsonb_build_object('id',cid::text,'op',op,'actor',actor::text,'at',stamp,'reason',v->>'reason')||entry));
 IF octet_length(doc::text)>10485760 THEN PERFORM salapiya_p3.fail('Group history exceeds the reviewed 10 MiB bound; export and review capacity');END IF;
 UPDATE salapiya_p3.groups SET version=seq,document=doc WHERE id=g;
 PERFORM salapiya_p3.publish(g);
 RETURN jsonb_build_object('id',cid::text,'owner_id',actor::text,'group_id',g::text,'outcome','accepted','version',seq);
END $$;

-- Only role, rename, resolve with onBehalf (which the base refuses as an
-- unsupported field) and the recipient's answer to a confirmation made for
-- them (which the base refuses as an invalid transition) go to apply_admin.
-- Everything else reaches the earlier apply untouched.
ALTER FUNCTION salapiya_p3.apply(uuid,uuid,jsonb) RENAME TO apply_admins_base;
CREATE FUNCTION salapiya_p3.apply(actor uuid,cid uuid,cmd jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $$
DECLARE g uuid;v jsonb:=cmd->'values';doc jsonb;me text;s jsonb;BEGIN
 IF cmd->>'op' IN ('role','rename') OR (cmd->>'op'='resolve' AND jsonb_typeof(v)='object' AND v ? 'onBehalf') THEN
   RETURN salapiya_p3.apply_admin(actor,cid,cmd);
 END IF;
 IF cmd->>'op'='resolve' AND jsonb_typeof(v)='object' AND v->>'state' IN ('confirmed','disputed') THEN
   g:=(cmd->>'group')::uuid;
   PERFORM pg_advisory_xact_lock(hashtextextended(g::text,3));
   SELECT document INTO doc FROM salapiya_p3.groups WHERE id=g;
   SELECT p.key INTO me FROM jsonb_each(doc->'people') p WHERE p.value->>'user'=actor::text;
   s:=doc->'settlements'->(v->>'settlement');
   IF me IS NOT NULL AND s IS NOT NULL AND s->>'recipient'=me AND doc->'people'->me->>'kind'='registered' AND salapiya_p3.open_on_behalf(s) THEN
     RETURN salapiya_p3.apply_admin(actor,cid,cmd);
   END IF;
 END IF;
 RETURN salapiya_p3.apply_admins_base(actor,cid,cmd);
END $$;

-- p8_member carries admins from now on; p8_apply already treats 'admin' as one.
CREATE OR REPLACE FUNCTION salapiya_p8.role_of(doc jsonb,pid text) RETURNS text LANGUAGE sql IMMUTABLE SET search_path='' AS $$
 SELECT CASE WHEN doc->>'owner'=pid THEN 'owner' WHEN salapiya_p3.is_admin(doc,pid) THEN 'admin' ELSE 'member' END $$;
DO $$ DECLARE g record;BEGIN
 FOR g IN SELECT id FROM salapiya_p3.groups ORDER BY id LOOP PERFORM salapiya_p8.sync_members(g.id);END LOOP;
END $$;

REVOKE ALL ON FUNCTION salapiya_p3.is_admin(jsonb,text),salapiya_p3.open_on_behalf(jsonb),salapiya_p3.apply_admin(uuid,uuid,jsonb),
 salapiya_p3.apply_admins_base(uuid,uuid,jsonb),salapiya_p3.apply(uuid,uuid,jsonb),salapiya_p3.apply_v1(uuid,uuid,jsonb),
 salapiya_p8.role_of(jsonb,text) FROM PUBLIC,anon,authenticated;
NOTIFY pgrst,'reload schema';
COMMIT;
