BEGIN;
-- Group attachments (0.8, Simpler groups review 2, rule R14): pictures and
-- PDFs on notes, polls, poll options, questions and replies.
--  * The bytes live in a private Storage bucket, `group-files`, under
--    `<group>/<uuid>.png|pdf`; only the group's members read them.
--  * Lists rows carry references in a new `files` format: up to 10 lines of
--    `<uuid>.<png|pdf>|<bytes>|<name>`.
-- Pictures are re-encoded on the device, so only pixels are uploaded; PDFs
-- are checked and never opened inside the app. Nothing is scanned: R14 says
-- so where a PDF shows.

DO $$BEGIN
 IF EXISTS(SELECT 1 FROM salapiya_p8.field WHERE key='files') THEN
  RAISE EXCEPTION 'files fields already exist; refusing to add them again';
 END IF;
END $$;

-- The format. The earlier check keeps every other case.
ALTER FUNCTION salapiya_p8.value_ok(text,text) RENAME TO value_ok_files_base;
CREATE FUNCTION salapiya_p8.value_ok(fmt text,x text) RETURNS boolean LANGUAGE plpgsql IMMUTABLE SET search_path='' AS $$
DECLARE part text;n integer:=0;bytes bigint;
BEGIN
 IF fmt<>'files' THEN RETURN salapiya_p8.value_ok_files_base(fmt,x);END IF;
 IF x='' THEN RETURN true;END IF;
 IF length(x)>2000 THEN RETURN false;END IF;
 FOREACH part IN ARRAY string_to_array(x,E'\n') LOOP
  n:=n+1;
  IF part !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\.(png|pdf)\|[1-9][0-9]{0,6}\|[^|\x01-\x1f\x7f]{1,120}$' THEN RETURN false;END IF;
  bytes:=split_part(part,'|',2)::bigint;
  IF bytes>5242880 THEN RETURN false;END IF;
 END LOOP;
 RETURN n<=10;
END $$;

INSERT INTO salapiya_p8.field VALUES
 ('groupNotes','item','files','files'),
 ('groupPoll','list','files','files'),('groupPoll','item','files','files'),
 ('groupQuestion','list','files','files'),('groupQuestion','item','files','files');

-- Rows written before get the key with nothing in it; `change_no` moves so
-- devices take the new copy and `version` stays, so nobody's edit is refused.
UPDATE public.p8_list SET fields=fields||'{"files":""}'::jsonb,change_no=change_no+1
 WHERE kind IN ('groupPoll','groupQuestion') AND NOT fields ? 'files';
UPDATE public.p8_item SET fields=fields||'{"files":""}'::jsonb,change_no=change_no+1
 WHERE kind IN ('groupNotes','groupPoll','groupQuestion') AND NOT fields ? 'files';

-- The change rows the server writes carry the new key too.
CREATE OR REPLACE FUNCTION salapiya_p8.change_row(l public.p8_list,actor uuid,what text,about text,before text,after text) RETURNS void
LANGUAGE plpgsql SET search_path='' AS $$
DECLARE stamp timestamptz:=clock_timestamp();
BEGIN
 INSERT INTO public.p8_item VALUES(gen_random_uuid(),l.id,'group',NULL,NULL,l.group_id,l.kind,1,1,
  CASE l.kind WHEN 'groupPoll' THEN jsonb_build_object('type','change','name','','option',coalesce(about,''),'round','',
    'what',what,'before',left(coalesce(before,''),5000),'after',left(coalesce(after,''),5000),'position','','files','')
   ELSE jsonb_build_object('type','change','text','','about',coalesce(about,''),
    'what',what,'before',left(coalesce(before,''),5000),'after',left(coalesce(after,''),5000),'files','') END,
  false,NULL,NULL,false,false,actor,stamp,actor,stamp);
END $$;

-- The bucket and who may use it. Only where Storage exists (the hosted
-- project); a plain database, like the tests', has no `storage` schema.
DO $b$
DECLARE who text;
BEGIN
 IF to_regclass('storage.objects') IS NULL OR to_regclass('storage.buckets') IS NULL THEN RETURN;END IF;
 INSERT INTO storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
  VALUES ('group-files','group-files',false,5242880,ARRAY['image/png','application/pdf'])
  ON CONFLICT (id) DO NOTHING;
 -- Newer projects name the uploader `owner_id` (text); older ones `owner`.
 who:=CASE WHEN EXISTS(SELECT 1 FROM information_schema.columns WHERE table_schema='storage' AND table_name='objects' AND column_name='owner_id')
   THEN 'owner_id=(SELECT auth.uid())::text' ELSE 'owner=(SELECT auth.uid())' END;
 EXECUTE $p$CREATE POLICY salapiya_group_files_read ON storage.objects FOR SELECT TO authenticated
  USING (bucket_id='group-files' AND EXISTS(SELECT 1 FROM public.p8_member m
   WHERE m.member_id=(SELECT auth.uid()) AND m.group_id::text=split_part(name,'/',1)))$p$;
 EXECUTE $p$CREATE POLICY salapiya_group_files_add ON storage.objects FOR INSERT TO authenticated
  WITH CHECK (bucket_id='group-files'
   AND name ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\.(png|pdf)$'
   AND EXISTS(SELECT 1 FROM public.p8_member m
   WHERE m.member_id=(SELECT auth.uid()) AND m.group_id::text=split_part(name,'/',1)))$p$;
 EXECUTE format($p$CREATE POLICY salapiya_group_files_remove ON storage.objects FOR DELETE TO authenticated
  USING (bucket_id='group-files' AND %s)$p$, who);
END $b$;

-- Erasure: a deleted account's group files stay with the group, like its
-- other group rows, with its id taken off them.
ALTER FUNCTION salapiya_lifecycle.purge_deleted_account(uuid) RENAME TO purge_deleted_account_files_base;
CREATE FUNCTION salapiya_lifecycle.purge_deleted_account(v_actor uuid) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
BEGIN
 PERFORM salapiya_lifecycle.purge_deleted_account_files_base(v_actor);
 IF to_regclass('storage.objects') IS NOT NULL THEN
  IF EXISTS(SELECT 1 FROM information_schema.columns WHERE table_schema='storage' AND table_name='objects' AND column_name='owner_id') THEN
   EXECUTE 'UPDATE storage.objects SET owner_id=NULL WHERE bucket_id=''group-files'' AND owner_id=$1' USING v_actor::text;
  END IF;
  IF EXISTS(SELECT 1 FROM information_schema.columns WHERE table_schema='storage' AND table_name='objects' AND column_name='owner') THEN
   EXECUTE 'UPDATE storage.objects SET owner=NULL WHERE bucket_id=''group-files'' AND owner=$1' USING v_actor;
  END IF;
 END IF;
END $$;

REVOKE ALL ON FUNCTION salapiya_p8.value_ok(text,text),salapiya_p8.value_ok_files_base(text,text),salapiya_p8.change_row(public.p8_list,uuid,text,text,text,text) FROM PUBLIC,anon,authenticated;
REVOKE ALL ON FUNCTION salapiya_lifecycle.purge_deleted_account(uuid),salapiya_lifecycle.purge_deleted_account_files_base(uuid) FROM PUBLIC,anon,authenticated;

COMMIT;
