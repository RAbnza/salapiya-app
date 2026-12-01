BEGIN;
-- Invite codes and links (0.8, milestone 16.6, rule R18).
--  * The main admin or an admin makes a code: 7 letters and numbers with no
--    look-alikes, made on their device, which sends only its SHA-256 hash.
--    It lasts 7 days by server time unless an admin turns it off first. A
--    group has at most 5 open codes.
--  * Anyone signed in who has the code joins at once, as a member, after
--    seeing the group's name and agreeing to what joining shares. A code
--    never claims a person who isn't registered: that stays the email
--    invitation's job, and email invitations stay as they are.
--  * A code works only while the one who made it is still the main admin or
--    an admin, and the group is open.
--  * Looking a code up and joining with it are their own functions, outside
--    p3_submit_command, so a wrong guess is counted even though the answer
--    is a refusal: 10 failed tries an hour per account, then nothing is
--    looked up. Unknown, expired, turned off and dead codes get one answer.
--  * The group document gains `codes` (who made each, when, when it ends,
--    when it was turned off, who joined with it); never a hash. History reads
--    `code`, `codeoff` and `join` entries.
-- 0.7 and earlier 0.8 builds send nothing that changes here.

DO $$BEGIN
 IF to_regclass('salapiya_p3.join_code') IS NOT NULL THEN
  RAISE EXCEPTION 'salapiya_p3.join_code already exists; refusing to run again';
 END IF;
END $$;

CREATE TABLE salapiya_p3.join_code(id uuid PRIMARY KEY,group_id uuid NOT NULL REFERENCES salapiya_p3.groups,
 maker text NOT NULL,code_hash text NOT NULL UNIQUE CHECK(code_hash ~ '^[0-9a-f]{64}$'),
 made timestamptz NOT NULL,expires timestamptz NOT NULL,off timestamptz,off_by text,
 uses integer NOT NULL DEFAULT 0 CHECK(uses>=0),CHECK(expires>made),CHECK((off IS NULL)=(off_by IS NULL)));
CREATE INDEX join_code_group ON salapiya_p3.join_code(group_id,expires);
-- Tries against codes, per account, kept a day.
CREATE TABLE salapiya_p3.join_try(actor uuid NOT NULL,at timestamptz NOT NULL DEFAULT clock_timestamp(),worked boolean NOT NULL);
CREATE INDEX join_try_actor ON salapiya_p3.join_try(actor,at);
REVOKE ALL ON salapiya_p3.join_code,salapiya_p3.join_try FROM PUBLIC,anon,authenticated;

-- A typed code as it's stored: upper case, spaces and dashes taken out; null
-- unless it's 7 characters of the code alphabet.
CREATE FUNCTION salapiya_p3.join_code_of(raw text) RETURNS text LANGUAGE sql IMMUTABLE SET search_path='' AS $$
 SELECT CASE WHEN x.c ~ '^[23456789ABCDEFGHJKMNPQRSTUVWXYZ]{7}$' THEN x.c END
 FROM (SELECT upper(regexp_replace(coalesce(raw,''),'[[:space:]-]','','g')) AS c) x $$;

-- Whether a code still lets someone in: not turned off, not ended, the group
-- open, and its maker still the main admin or an admin.
CREATE FUNCTION salapiya_p3.code_open(c salapiya_p3.join_code,doc jsonb) RETURNS boolean LANGUAGE sql STABLE SET search_path='' AS $$
 SELECT coalesce(c.id IS NOT NULL AND doc IS NOT NULL AND c.off IS NULL AND c.expires>clock_timestamp()
  AND NOT coalesce((doc->>'archived')::boolean,false)
  AND ((doc->>'owner'=c.maker AND coalesce((doc->'people'->c.maker->>'active')::boolean,false))
   OR salapiya_p3.is_admin(doc,c.maker)),false) $$;

-- Fewer than 10 failed tries in the last hour.
CREATE FUNCTION salapiya_p3.tries_left(who uuid) RETURNS boolean LANGUAGE sql STABLE SET search_path='' AS $$
 SELECT count(*)<10 FROM salapiya_p3.join_try t WHERE t.actor=who AND NOT t.worked AND t.at>clock_timestamp()-interval '1 hour' $$;

-- Making a code and turning one off. Repeats the base apply's frame (shape
-- and key checks, the group lock, membership, archive and version checks;
-- then the version, activity entry, publish and the 10 MiB bound).
CREATE FUNCTION salapiya_p3.apply_codes(actor uuid,cid uuid,cmd jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $$
DECLARE g uuid:=(cmd->>'group')::uuid;op text:=cmd->>'op';v jsonb:=cmd->'values';doc jsonb;me text;seq bigint;
 stamp text:=clock_timestamp()::text;c salapiya_p3.join_code;entry jsonb;ends timestamptz;codes jsonb;
BEGIN
 IF jsonb_typeof(cmd) IS DISTINCT FROM 'object' OR cmd-ARRAY['contract','group','op','version','values']<>'{}' OR
   NOT(cmd ?& ARRAY['contract','group','op','version','values']) OR cmd->'contract' IS DISTINCT FROM '3' OR
   jsonb_typeof(v) IS DISTINCT FROM 'object' OR octet_length(cmd::text)>131072 OR g IS NULL
 THEN PERFORM salapiya_p3.fail('Invalid group command'); END IF;
 IF v-(CASE op WHEN 'code' THEN ARRAY['hash'] ELSE ARRAY['code'] END)<>'{}' OR
   NOT v ? (CASE op WHEN 'code' THEN 'hash' ELSE 'code' END)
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
 IF op='code' THEN
   IF jsonb_typeof(v->'hash') IS DISTINCT FROM 'string' OR v->>'hash' !~ '^[0-9a-f]{64}$' THEN PERFORM salapiya_p3.fail('Invalid invite code'); END IF;
   IF (SELECT count(*) FROM salapiya_p3.join_code j WHERE j.group_id=g AND j.off IS NULL AND j.expires>clock_timestamp())>=5
   THEN PERFORM salapiya_p3.fail('Five codes are open; turn one off first'); END IF;
   ends:=clock_timestamp()+interval '7 days';
   INSERT INTO salapiya_p3.join_code(id,group_id,maker,code_hash,made,expires) VALUES(cid,g,me,v->>'hash',clock_timestamp(),ends);
   codes:=codes||jsonb_build_object(cid::text,jsonb_build_object('by',me,'made',stamp,'expires',ends::text,'off',NULL,'offBy',NULL,'joined','[]'::jsonb));
   entry:=jsonb_build_object('code',cid::text,'expires',ends::text);
 ELSE
   SELECT * INTO c FROM salapiya_p3.join_code j WHERE j.id=(v->>'code')::uuid AND j.group_id=g FOR UPDATE;
   IF c.id IS NULL OR c.off IS NOT NULL THEN PERFORM salapiya_p3.fail('Invite code unavailable'); END IF;
   UPDATE salapiya_p3.join_code SET off=clock_timestamp(),off_by=me WHERE id=c.id;
   IF codes ? c.id::text THEN
     codes:=jsonb_set(codes,ARRAY[c.id::text],(codes->c.id::text)||jsonb_build_object('off',stamp,'offBy',me));
   END IF;
   entry:=jsonb_build_object('code',c.id::text);
 END IF;
 doc:=jsonb_set(doc,'{codes}',codes);
 seq:=seq+1;doc:=jsonb_set(doc,'{version}',to_jsonb(seq));
 doc:=jsonb_set(doc,'{activity}',doc->'activity'||jsonb_build_array(jsonb_build_object('id',cid::text,'op',op,'actor',actor::text,'at',stamp,'reason',NULL)||entry));
 IF octet_length(doc::text)>10485760 THEN PERFORM salapiya_p3.fail('Group history exceeds the reviewed 10 MiB bound; export and review capacity');END IF;
 UPDATE salapiya_p3.groups SET version=seq,document=doc WHERE id=g;
 PERFORM salapiya_p3.publish(g);
 RETURN jsonb_build_object('id',cid::text,'owner_id',actor::text,'group_id',g::text,'outcome','accepted','version',seq);
END $$;

-- Joining with a code that p3_join_with_code has already found. Rechecks it
-- under the group lock. Someone who left comes back in their old place, as
-- with an invitation; someone new gets the place they asked for.
CREATE FUNCTION salapiya_p3.apply_join(actor uuid,cid uuid,code_id uuid,v jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $$
DECLARE c salapiya_p3.join_code;g uuid;doc jsonb;people jsonb;me text;pid text;x jsonb;seq bigint;stamp text:=clock_timestamp()::text;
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
 pid:=coalesce(me,(v->>'participant')::uuid::text);
 IF pid IS NULL OR (me IS NULL AND people ? pid) THEN PERFORM salapiya_p3.fail('Identity claim requires review'); END IF;
 IF NOT people ? pid AND (SELECT count(*) FROM jsonb_each(people))>=100 THEN PERFORM salapiya_p3.fail('Participant limit 100'); END IF;
 x:=coalesce(people->pid,jsonb_build_object('name',salapiya_p3.text(v,'display'),'intervals','[]'::jsonb,'entitled','[]'::jsonb));
 x:=x||jsonb_build_object('user',actor::text,'kind','registered','active',true,'intervals',
  x->'intervals'||jsonb_build_array(jsonb_build_object('joined',stamp,'role','member','historyPolicy',1,'code',c.id::text)));
 doc:=jsonb_set(doc,ARRAY['people',pid],x);
 IF jsonb_typeof(doc->'codes'->c.id::text)='object' THEN
   doc:=jsonb_set(doc,ARRAY['codes',c.id::text,'joined'],coalesce(doc->'codes'->c.id::text->'joined','[]'::jsonb)||jsonb_build_array(pid));
 END IF;
 seq:=seq+1;doc:=jsonb_set(doc,'{version}',to_jsonb(seq));
 doc:=jsonb_set(doc,'{activity}',doc->'activity'||jsonb_build_array(jsonb_build_object('id',cid::text,'op','join','actor',actor::text,'at',stamp,'reason',NULL,'participant',pid,'code',c.id::text)));
 IF octet_length(doc::text)>10485760 THEN PERFORM salapiya_p3.fail('Group history exceeds the reviewed 10 MiB bound; export and review capacity');END IF;
 UPDATE salapiya_p3.groups SET version=seq,document=doc WHERE id=g;
 UPDATE salapiya_p3.join_code SET uses=uses+1 WHERE id=c.id;
 PERFORM salapiya_p3.publish(g);
 RETURN jsonb_build_object('id',cid::text,'owner_id',actor::text,'group_id',g::text,'outcome','accepted','version',seq);
END $$;

-- `code` and `codeoff` go to apply_codes; everything else reaches the
-- earlier apply untouched. `join` isn't a p3_submit_command operation: the
-- earlier apply refuses it as before.
ALTER FUNCTION salapiya_p3.apply(uuid,uuid,jsonb) RENAME TO apply_codes_base;
CREATE FUNCTION salapiya_p3.apply(actor uuid,cid uuid,cmd jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $$
BEGIN
 IF cmd->>'op' IN ('code','codeoff') THEN RETURN salapiya_p3.apply_codes(actor,cid,cmd); END IF;
 RETURN salapiya_p3.apply_codes_base(actor,cid,cmd);
END $$;

-- What the joiner sees before joining: the group's name, how many are in it,
-- who made the code and when it ends. Nothing of its records.
CREATE FUNCTION public.p3_review_join_code(code text) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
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
  'disclosure','Joining shares the group''s bills, payments and history with you. Your own accounts and money stay private.');
END $$;

-- Joins with a code. A lost answer asks again with the same id and gets the
-- receipt, which keeps the code's hash, never the code.
CREATE FUNCTION public.p3_join_with_code(command_id uuid,code text,display_name text,participant_id uuid,consent boolean)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE who uuid:=salapiya_p0.require_current_session();normal text:=salapiya_p3.join_code_of(code);digest text;
 fingerprint jsonb;prior salapiya_p3.receipt;c salapiya_p3.join_code;doc jsonb;result jsonb;message text;
BEGIN
 IF command_id IS NULL OR octet_length(coalesce(display_name,''))>8000 THEN PERFORM salapiya_p3.fail('Invalid command size'); END IF;
 digest:=CASE WHEN normal IS NULL THEN NULL ELSE encode(sha256(convert_to(normal,'UTF8')),'hex') END;
 fingerprint:=jsonb_build_object('contract',3,'op','join','values',jsonb_build_object('code',digest,'display',display_name,'participant',participant_id,'consent',consent));
 -- The same actor lock as p3_submit_command: receipts share one id space.
 PERFORM pg_advisory_xact_lock(hashtextextended(who::text,30));
 SELECT * INTO prior FROM salapiya_p3.receipt r WHERE r.actor=who AND r.id=command_id;
 IF FOUND THEN
   IF prior.payload<>fingerprint THEN PERFORM salapiya_p3.fail('Command payload mismatch'); END IF;
   RETURN prior.result;
 END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended(who::text,31));
 DELETE FROM salapiya_p3.join_try t WHERE t.actor=who AND t.at<clock_timestamp()-interval '1 day';
 IF NOT salapiya_p3.tries_left(who) THEN
   RETURN jsonb_build_object('id',command_id::text,'owner_id',who::text,'outcome','rejected','reason','Too many tries');
 END IF;
 IF digest IS NOT NULL THEN SELECT * INTO c FROM salapiya_p3.join_code j WHERE j.code_hash=digest; END IF;
 IF c.id IS NOT NULL THEN SELECT g.document INTO doc FROM salapiya_p3.groups g WHERE g.id=c.group_id; END IF;
 IF NOT salapiya_p3.code_open(c,doc) THEN
   INSERT INTO salapiya_p3.join_try(actor,worked) VALUES(who,false);
   RETURN jsonb_build_object('id',command_id::text,'owner_id',who::text,'outcome','rejected','reason','Invite code unavailable');
 END IF;
 BEGIN
   result:=salapiya_p3.apply_join(who,command_id,c.id,jsonb_build_object('display',display_name,'participant',participant_id,'consent',consent));
 EXCEPTION WHEN invalid_parameter_value OR invalid_text_representation OR numeric_value_out_of_range OR check_violation OR unique_violation OR not_null_violation THEN
   GET STACKED DIAGNOSTICS message=MESSAGE_TEXT;
   result:=jsonb_build_object('id',command_id::text,'owner_id',who::text,'group_id',c.group_id::text,'outcome','rejected',
    'reason',CASE WHEN SQLSTATE='22023' THEN message ELSE 'Invalid group command; review current sources' END);
 END;
 INSERT INTO salapiya_p3.join_try(actor,worked) VALUES(who,true);
 INSERT INTO salapiya_p3.receipt VALUES(who,command_id,fingerprint,result);
 RETURN result;
END $$;

-- Erasure: a deleted account's tries go. Codes name their maker by place in
-- the group, never by account, so they stay with the group.
ALTER FUNCTION salapiya_lifecycle.purge_deleted_account(uuid) RENAME TO purge_deleted_account_codes_base;
CREATE FUNCTION salapiya_lifecycle.purge_deleted_account(v_actor uuid) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
BEGIN
 PERFORM salapiya_lifecycle.purge_deleted_account_codes_base(v_actor);
 DELETE FROM salapiya_p3.join_try WHERE actor=v_actor;
END $$;

REVOKE ALL ON FUNCTION salapiya_p3.join_code_of(text),salapiya_p3.code_open(salapiya_p3.join_code,jsonb),salapiya_p3.tries_left(uuid),
 salapiya_p3.apply_codes(uuid,uuid,jsonb),salapiya_p3.apply_join(uuid,uuid,uuid,jsonb),
 salapiya_p3.apply_codes_base(uuid,uuid,jsonb),salapiya_p3.apply(uuid,uuid,jsonb),
 salapiya_lifecycle.purge_deleted_account(uuid),salapiya_lifecycle.purge_deleted_account_codes_base(uuid) FROM PUBLIC,anon,authenticated;
REVOKE ALL ON FUNCTION public.p3_review_join_code(text),public.p3_join_with_code(uuid,text,text,uuid,boolean) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.p3_review_join_code(text),public.p3_join_with_code(uuid,text,text,uuid,boolean) TO authenticated;
NOTIFY pgrst,'reload schema';
COMMIT;
