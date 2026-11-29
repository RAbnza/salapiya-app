BEGIN;
-- A code for one person (0.8, 16.6 review, rule R18 extended; my picks).
--  * An admin makes an invite code for someone who isn't registered (from
--    their page). It works once, for 7 days, like any code.
--  * Whoever joins with it takes that place at once: the place keeps its
--    name, bills, balance and history, and becomes theirs.
--  * For 7 days an admin can undo it: the place goes back to not
--    registered, and the account loses the group. Or an admin says it's
--    them, and the undo goes. Admins see the name the joiner typed and their
--    Google email (`p3_review_place_claims`); the email is kept only in
--    `salapiya_p3.place_claim`, which isn't replicated.
--  * The group document gains `claims` (no email); History reads `claim`,
--    `claimok` and `unclaim` entries.
-- Earlier builds send nothing that changes here; they read the new entries
-- as "The group changed".

DO $$BEGIN
 IF EXISTS(SELECT 1 FROM information_schema.columns WHERE table_schema='salapiya_p3' AND table_name='join_code' AND column_name='participant') THEN
  RAISE EXCEPTION 'salapiya_p3.join_code.participant already exists; refusing to run again';
 END IF;
END $$;

ALTER TABLE salapiya_p3.join_code ADD COLUMN participant text;
CREATE TABLE salapiya_p3.place_claim(id uuid PRIMARY KEY,group_id uuid NOT NULL REFERENCES salapiya_p3.groups,
 participant text NOT NULL,code_id uuid NOT NULL REFERENCES salapiya_p3.join_code,actor uuid NOT NULL,
 name text NOT NULL,email text,at timestamptz NOT NULL,until timestamptz NOT NULL,
 checked_at timestamptz,undone_at timestamptz,CHECK(until>at),CHECK(checked_at IS NULL OR undone_at IS NULL));
CREATE INDEX place_claim_group ON salapiya_p3.place_claim(group_id,at);
REVOKE ALL ON salapiya_p3.place_claim FROM PUBLIC,anon,authenticated;

-- A code for one person also needs that person still not registered and
-- still in the group, and works only once.
CREATE OR REPLACE FUNCTION salapiya_p3.code_open(c salapiya_p3.join_code,doc jsonb) RETURNS boolean LANGUAGE sql STABLE SET search_path='' AS $$
 SELECT coalesce(c.id IS NOT NULL AND doc IS NOT NULL AND c.off IS NULL AND c.expires>clock_timestamp()
  AND NOT coalesce((doc->>'archived')::boolean,false)
  AND ((doc->>'owner'=c.maker AND coalesce((doc->'people'->c.maker->>'active')::boolean,false))
   OR salapiya_p3.is_admin(doc,c.maker))
  AND (c.participant IS NULL OR (c.uses=0 AND doc->'people'->c.participant->>'kind'='manual'
   AND doc->'people'->c.participant->>'user' IS NULL
   AND coalesce((doc->'people'->c.participant->>'active')::boolean,false))),false) $$;

-- Making and turning off codes, and an admin's answer to a taken place.
-- The same frame as before.
CREATE OR REPLACE FUNCTION salapiya_p3.apply_codes(actor uuid,cid uuid,cmd jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $$
DECLARE g uuid:=(cmd->>'group')::uuid;op text:=cmd->>'op';v jsonb:=cmd->'values';doc jsonb;me text;seq bigint;
 stamp text:=clock_timestamp()::text;c salapiya_p3.join_code;entry jsonb;ends timestamptz;codes jsonb;claims jsonb;
 pid text;x jsonb;k salapiya_p3.place_claim;
BEGIN
 IF jsonb_typeof(cmd) IS DISTINCT FROM 'object' OR cmd-ARRAY['contract','group','op','version','values']<>'{}' OR
   NOT(cmd ?& ARRAY['contract','group','op','version','values']) OR cmd->'contract' IS DISTINCT FROM '3' OR
   jsonb_typeof(v) IS DISTINCT FROM 'object' OR octet_length(cmd::text)>131072 OR g IS NULL
 THEN PERFORM salapiya_p3.fail('Invalid group command'); END IF;
 IF v-(CASE op WHEN 'code' THEN ARRAY['hash','participant'] WHEN 'codeoff' THEN ARRAY['code'] ELSE ARRAY['claim'] END)<>'{}' OR
   NOT v ? (CASE op WHEN 'code' THEN 'hash' WHEN 'codeoff' THEN 'code' ELSE 'claim' END)
 THEN PERFORM salapiya_p3.fail('Unsupported group fields'); END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended(g::text,3));
 SELECT document,version INTO doc,seq FROM salapiya_p3.groups WHERE id=g FOR UPDATE;
 IF doc IS NULL THEN PERFORM salapiya_p3.fail('Group unavailable'); END IF;
 SELECT p.key INTO me FROM jsonb_each(doc->'people') p WHERE p.value->>'user'=actor::text;
 IF me IS NULL THEN PERFORM salapiya_p3.fail('Group unavailable'); END IF;
 IF NOT coalesce((doc->'people'->me->>'active')::boolean,false) THEN PERFORM salapiya_p3.fail('Current membership required'); END IF;
 IF (doc->>'archived')::boolean THEN PERFORM salapiya_p3.fail('Group is archived'); END IF;
 IF (cmd->>'version')::bigint IS DISTINCT FROM seq THEN PERFORM salapiya_p3.fail('Group changed; refresh and review'); END IF;
 IF NOT(doc->>'owner'=me OR salapiya_p3.is_admin(doc,me)) THEN PERFORM salapiya_p3.fail('Admin required'); END IF;
 codes:=CASE WHEN jsonb_typeof(doc->'codes')='object' THEN doc->'codes' ELSE '{}'::jsonb END;
 claims:=CASE WHEN jsonb_typeof(doc->'claims')='object' THEN doc->'claims' ELSE '{}'::jsonb END;
 IF op='code' THEN
   IF jsonb_typeof(v->'hash') IS DISTINCT FROM 'string' OR v->>'hash' !~ '^[0-9a-f]{64}$' THEN PERFORM salapiya_p3.fail('Invalid invite code'); END IF;
   pid:=v->>'participant';
   IF v ? 'participant' AND (jsonb_typeof(v->'participant') IS DISTINCT FROM 'string' OR NOT doc->'people' ? pid
     OR doc->'people'->pid->>'kind'<>'manual' OR doc->'people'->pid->>'user' IS NOT NULL
     OR NOT coalesce((doc->'people'->pid->>'active')::boolean,false))
   THEN PERFORM salapiya_p3.fail('Nominate an unclaimed manual participant'); END IF;
   IF (SELECT count(*) FROM salapiya_p3.join_code j WHERE j.group_id=g AND j.off IS NULL AND j.expires>clock_timestamp()
     AND (j.participant IS NULL OR j.uses=0))>=5
   THEN PERFORM salapiya_p3.fail('Five codes are open; turn one off first'); END IF;
   ends:=clock_timestamp()+interval '7 days';
   INSERT INTO salapiya_p3.join_code(id,group_id,maker,code_hash,made,expires,participant) VALUES(cid,g,me,v->>'hash',clock_timestamp(),ends,pid);
   codes:=codes||jsonb_build_object(cid::text,jsonb_build_object('by',me,'made',stamp,'expires',ends::text,'off',NULL,'offBy',NULL,'joined','[]'::jsonb)
     ||CASE WHEN pid IS NULL THEN '{}'::jsonb ELSE jsonb_build_object('for',pid) END);
   entry:=jsonb_build_object('code',cid::text,'expires',ends::text)||CASE WHEN pid IS NULL THEN '{}'::jsonb ELSE jsonb_build_object('participant',pid) END;
 ELSIF op='codeoff' THEN
   SELECT * INTO c FROM salapiya_p3.join_code j WHERE j.id=(v->>'code')::uuid AND j.group_id=g FOR UPDATE;
   IF c.id IS NULL OR c.off IS NOT NULL THEN PERFORM salapiya_p3.fail('Invite code unavailable'); END IF;
   UPDATE salapiya_p3.join_code SET off=clock_timestamp(),off_by=me WHERE id=c.id;
   IF codes ? c.id::text THEN
     codes:=jsonb_set(codes,ARRAY[c.id::text],(codes->c.id::text)||jsonb_build_object('off',stamp,'offBy',me));
   END IF;
   entry:=jsonb_build_object('code',c.id::text);
 ELSE
   SELECT * INTO k FROM salapiya_p3.place_claim q WHERE q.id=(v->>'claim')::uuid AND q.group_id=g FOR UPDATE;
   IF k.id IS NULL OR k.checked_at IS NOT NULL OR k.undone_at IS NOT NULL THEN PERFORM salapiya_p3.fail('Taken place unavailable'); END IF;
   pid:=k.participant;
   IF op='claimok' THEN
     UPDATE salapiya_p3.place_claim SET checked_at=clock_timestamp() WHERE id=k.id;
     IF claims ? k.id::text THEN claims:=jsonb_set(claims,ARRAY[k.id::text],(claims->k.id::text)||jsonb_build_object('checked',stamp,'checkedBy',me)); END IF;
   ELSE
     -- Undo: only within 7 days, while the account is still in that place
     -- and isn't the main admin.
     x:=doc->'people'->pid;
     IF k.until<=clock_timestamp() OR x->>'user' IS DISTINCT FROM k.actor::text OR NOT coalesce((x->>'active')::boolean,false) OR doc->>'owner'=pid
     THEN PERFORM salapiya_p3.fail('This can no longer be undone'); END IF;
     x:=x||jsonb_build_object('user',NULL,'kind','manual','intervals',x->'intervals'||jsonb_build_array(jsonb_build_object('unclaimed',stamp,'actor',actor::text,'claim',k.id::text)));
     doc:=jsonb_set(doc,ARRAY['people',pid],x);
     IF jsonb_typeof(doc->'admins')='array' THEN doc:=jsonb_set(doc,'{admins}',(doc->'admins')-pid); END IF;
     UPDATE salapiya_p3.place_claim SET undone_at=clock_timestamp() WHERE id=k.id;
     IF claims ? k.id::text THEN claims:=jsonb_set(claims,ARRAY[k.id::text],(claims->k.id::text)||jsonb_build_object('undone',stamp,'undoneBy',me)); END IF;
     -- The account no longer sees this group.
     DELETE FROM public.p3_group WHERE owner_id=k.actor AND group_id=g;
   END IF;
   entry:=jsonb_build_object('claim',k.id::text,'participant',pid);
 END IF;
 doc:=jsonb_set(doc,'{codes}',codes);
 IF claims<>'{}'::jsonb THEN doc:=jsonb_set(doc,'{claims}',claims); END IF;
 seq:=seq+1;doc:=jsonb_set(doc,'{version}',to_jsonb(seq));
 doc:=jsonb_set(doc,'{activity}',doc->'activity'||jsonb_build_array(jsonb_build_object('id',cid::text,'op',op,'actor',actor::text,'at',stamp,'reason',NULL)||entry));
 IF octet_length(doc::text)>10485760 THEN PERFORM salapiya_p3.fail('Group history exceeds the reviewed 10 MiB bound; export and review capacity');END IF;
 UPDATE salapiya_p3.groups SET version=seq,document=doc WHERE id=g;
 PERFORM salapiya_p3.publish(g);
 RETURN jsonb_build_object('id',cid::text,'owner_id',actor::text,'group_id',g::text,'outcome','accepted','version',seq);
END $$;

-- Joining: a code for one person takes that place; any other code adds a
-- member as before.
CREATE OR REPLACE FUNCTION salapiya_p3.apply_join(actor uuid,cid uuid,code_id uuid,v jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $$
DECLARE c salapiya_p3.join_code;g uuid;doc jsonb;people jsonb;me text;pid text;x jsonb;seq bigint;stamp text:=clock_timestamp()::text;
 email text;typed text;until timestamptz;entry jsonb;
BEGIN
 SELECT j.group_id INTO g FROM salapiya_p3.join_code j WHERE j.id=code_id;
 IF g IS NULL THEN PERFORM salapiya_p3.fail('Invite code unavailable'); END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended(g::text,3));
 SELECT document,version INTO doc,seq FROM salapiya_p3.groups WHERE id=g FOR UPDATE;
 SELECT * INTO c FROM salapiya_p3.join_code j WHERE j.id=code_id FOR UPDATE;
 IF NOT salapiya_p3.code_open(c,doc) THEN PERFORM salapiya_p3.fail('Invite code unavailable'); END IF;
 IF v->'consent' IS DISTINCT FROM 'true' THEN PERFORM salapiya_p3.fail('Agree to what joining shares first'); END IF;
 people:=doc->'people';
 SELECT p.key INTO me FROM jsonb_each(people) p WHERE p.value->>'user'=actor::text;
 IF me IS NOT NULL AND coalesce((people->me->>'active')::boolean,false) THEN PERFORM salapiya_p3.fail('Already an active member'); END IF;
 IF c.participant IS NOT NULL THEN
   -- An account that has its own place here, even one it left, can't take
   -- another's.
   IF me IS NOT NULL THEN PERFORM salapiya_p3.fail('Identity claim requires review'); END IF;
   pid:=c.participant;typed:=salapiya_p3.text(v,'display');until:=clock_timestamp()+interval '7 days';
   SELECT lower(u.email) INTO email FROM auth.users u WHERE u.id=actor;
   x:=people->pid||jsonb_build_object('user',actor::text,'kind','registered','active',true,'intervals',
    people->pid->'intervals'||jsonb_build_array(jsonb_build_object('joined',stamp,'role','member','historyPolicy',1,'code',c.id::text,'claim',cid::text)));
   doc:=jsonb_set(doc,ARRAY['people',pid],x);
   INSERT INTO salapiya_p3.place_claim(id,group_id,participant,code_id,actor,name,email,at,until) VALUES(cid,g,pid,c.id,actor,typed,email,clock_timestamp(),until);
   doc:=jsonb_set(doc,'{claims}',CASE WHEN jsonb_typeof(doc->'claims')='object' THEN doc->'claims' ELSE '{}'::jsonb END
     ||jsonb_build_object(cid::text,jsonb_build_object('participant',pid,'name',typed,'code',c.id::text,'at',stamp,'until',until::text,'checked',NULL,'undone',NULL)));
   entry:=jsonb_build_object('id',cid::text,'op','claim','actor',actor::text,'at',stamp,'reason',NULL,'participant',pid,'code',c.id::text,'claim',cid::text);
 ELSE
   pid:=coalesce(me,(v->>'participant')::uuid::text);
   IF pid IS NULL OR (me IS NULL AND people ? pid) THEN PERFORM salapiya_p3.fail('Identity claim requires review'); END IF;
   IF NOT people ? pid AND (SELECT count(*) FROM jsonb_each(people))>=100 THEN PERFORM salapiya_p3.fail('Participant limit 100'); END IF;
   x:=coalesce(people->pid,jsonb_build_object('name',salapiya_p3.text(v,'display'),'intervals','[]'::jsonb,'entitled','[]'::jsonb));
   x:=x||jsonb_build_object('user',actor::text,'kind','registered','active',true,'intervals',
    x->'intervals'||jsonb_build_array(jsonb_build_object('joined',stamp,'role','member','historyPolicy',1,'code',c.id::text)));
   doc:=jsonb_set(doc,ARRAY['people',pid],x);
   entry:=jsonb_build_object('id',cid::text,'op','join','actor',actor::text,'at',stamp,'reason',NULL,'participant',pid,'code',c.id::text);
 END IF;
 IF jsonb_typeof(doc->'codes'->c.id::text)='object' THEN
   doc:=jsonb_set(doc,ARRAY['codes',c.id::text,'joined'],coalesce(doc->'codes'->c.id::text->'joined','[]'::jsonb)||jsonb_build_array(pid));
 END IF;
 seq:=seq+1;doc:=jsonb_set(doc,'{version}',to_jsonb(seq));
 doc:=jsonb_set(doc,'{activity}',doc->'activity'||jsonb_build_array(entry));
 IF octet_length(doc::text)>10485760 THEN PERFORM salapiya_p3.fail('Group history exceeds the reviewed 10 MiB bound; export and review capacity');END IF;
 UPDATE salapiya_p3.groups SET version=seq,document=doc WHERE id=g;
 UPDATE salapiya_p3.join_code SET uses=uses+1 WHERE id=c.id;
 PERFORM salapiya_p3.publish(g);
 RETURN jsonb_build_object('id',cid::text,'owner_id',actor::text,'group_id',g::text,'outcome','accepted','version',seq,
  'place',CASE WHEN c.participant IS NULL THEN NULL ELSE people->c.participant->>'name' END);
END $$;

CREATE OR REPLACE FUNCTION salapiya_p3.apply(actor uuid,cid uuid,cmd jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $$
BEGIN
 IF cmd->>'op' IN ('code','codeoff','claimok','unclaim') THEN RETURN salapiya_p3.apply_codes(actor,cid,cmd); END IF;
 RETURN salapiya_p3.apply_codes_base(actor,cid,cmd);
END $$;

-- The lookup also says whose place a code is for.
CREATE OR REPLACE FUNCTION public.p3_review_join_code(code text) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE who uuid:=salapiya_p0.require_current_session();normal text:=salapiya_p3.join_code_of(code);c salapiya_p3.join_code;doc jsonb;
BEGIN
 PERFORM pg_advisory_xact_lock(hashtextextended(who::text,31));
 DELETE FROM salapiya_p3.join_try t WHERE t.actor=who AND t.at<clock_timestamp()-interval '1 day';
 IF NOT salapiya_p3.tries_left(who) THEN RETURN jsonb_build_object('outcome','rejected','reason','Too many tries'); END IF;
 IF normal IS NOT NULL THEN
   SELECT * INTO c FROM salapiya_p3.join_code j WHERE j.code_hash=encode(sha256(convert_to(normal,'UTF8')),'hex');
 END IF;
 IF c.id IS NOT NULL THEN SELECT g.document INTO doc FROM salapiya_p3.groups g WHERE g.id=c.group_id; END IF;
 IF NOT salapiya_p3.code_open(c,doc) THEN
   INSERT INTO salapiya_p3.join_try(actor,worked) VALUES(who,false);
   RETURN jsonb_build_object('outcome','rejected','reason','Invite code unavailable');
 END IF;
 RETURN jsonb_build_object('outcome','found','name',doc->>'name',
  'people',(SELECT count(*) FROM jsonb_each(doc->'people') p WHERE coalesce((p.value->>'active')::boolean,false)),
  'by',doc->'people'->c.maker->>'name','expires',c.expires,
  'member',EXISTS(SELECT 1 FROM jsonb_each(doc->'people') p WHERE p.value->>'user'=who::text AND coalesce((p.value->>'active')::boolean,false)),
  'place',CASE WHEN c.participant IS NULL THEN NULL ELSE doc->'people'->c.participant->>'name' END,
  'disclosure',CASE WHEN c.participant IS NULL
   THEN 'Joining shares the group''s bills, payments and history with you. Your own accounts and money stay private.'
   ELSE 'You''ll take this place: its bills, balance and history become yours. Admins see your Google email to check it''s you, and can undo it for 7 days. Your own accounts and money stay private.' END);
END $$;

-- Admins' view of places taken in the last 7 days that nobody answered, with
-- the joiner's Google email.
CREATE FUNCTION public.p3_review_place_claims(group_id uuid) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE who uuid:=salapiya_p0.require_current_session();doc jsonb;me text;
BEGIN
 SELECT g.document INTO doc FROM salapiya_p3.groups g WHERE g.id=p3_review_place_claims.group_id;
 SELECT p.key INTO me FROM jsonb_each(doc->'people') p WHERE p.value->>'user'=who::text AND coalesce((p.value->>'active')::boolean,false);
 IF doc IS NULL OR me IS NULL OR NOT(doc->>'owner'=me OR salapiya_p3.is_admin(doc,me)) THEN PERFORM salapiya_p3.fail('Admin required'); END IF;
 RETURN coalesce((SELECT jsonb_agg(jsonb_build_object('claim',q.id::text,'participant',q.participant,'name',q.name,'email',q.email,'at',q.at,'until',q.until) ORDER BY q.at)
  FROM salapiya_p3.place_claim q WHERE q.group_id=p3_review_place_claims.group_id AND q.checked_at IS NULL AND q.undone_at IS NULL AND q.until>clock_timestamp()),'[]'::jsonb);
END $$;

-- Erasure: a deleted account's claims and their emails go.
ALTER FUNCTION salapiya_lifecycle.purge_deleted_account(uuid) RENAME TO purge_deleted_account_places_base;
CREATE FUNCTION salapiya_lifecycle.purge_deleted_account(v_actor uuid) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
BEGIN
 PERFORM salapiya_lifecycle.purge_deleted_account_places_base(v_actor);
 DELETE FROM salapiya_p3.place_claim WHERE actor=v_actor;
END $$;

REVOKE ALL ON FUNCTION salapiya_p3.code_open(salapiya_p3.join_code,jsonb),salapiya_p3.apply_codes(uuid,uuid,jsonb),
 salapiya_p3.apply_join(uuid,uuid,uuid,jsonb),salapiya_p3.apply(uuid,uuid,jsonb),
 salapiya_lifecycle.purge_deleted_account(uuid),salapiya_lifecycle.purge_deleted_account_places_base(uuid) FROM PUBLIC,anon,authenticated;
REVOKE ALL ON FUNCTION public.p3_review_join_code(text),public.p3_review_place_claims(uuid) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.p3_review_join_code(text),public.p3_review_place_claims(uuid) TO authenticated;
NOTIFY pgrst,'reload schema';
COMMIT;
