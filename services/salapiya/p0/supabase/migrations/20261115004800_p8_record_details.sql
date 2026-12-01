BEGIN;
-- Details changes (0.8, rule R5). One new money command, recordDetails, on
-- the existing command, receipt and journal path: it changes the labels of a
-- debt (name, lender, type, notes), a card (name, issuer, notes), an account
-- (name, institution, notes) or a category (name), and nothing else. The
-- record and everything that depends on it stay exactly as they are; screens
-- read the latest labels over them. Mirrors planRecordDetails and
-- recordLabels in the native planner (lib/finance/finance_rules.dart), and
-- both are tested against contracts/salapiya/p8_record_details.json.
-- A name stays taken by the record that was created with it, so the unique
-- indexes on account and category names are unchanged. No table, index,
-- stream or stored row is changed.

-- The details change in force for a record, if any. For a debt or a card, a
-- later version of the record itself beats an older details change.
CREATE FUNCTION salapiya_p2.p8_details(p uuid,record_kind text,record text) RETURNS salapiya_p2.revision LANGUAGE plpgsql STABLE SET search_path='' AS $$
DECLARE d salapiya_p2.revision;own_seq bigint;BEGIN
 SELECT r.* INTO d FROM salapiya_p2.current_revision r WHERE r.profile_id=p AND r.values_json->>'financeType'='recordDetails'
  AND r.values_json->>'recordKind'=record_kind AND r.values_json->>'record'=record;
 IF d.id IS NULL OR record_kind IN ('account','category') THEN RETURN d;END IF;
 SELECT c.sequence_no INTO own_seq FROM salapiya_p2.current_revision r JOIN public.p2_command c ON c.id=r.id
  WHERE r.profile_id=p AND r.action_id::text=record AND r.values_json->>'financeType' IN ('debtImport','borrowing','creditCard');
 IF own_seq IS NOT NULL AND own_seq>(SELECT c.sequence_no FROM public.p2_command c WHERE c.id=d.id) THEN RETURN NULL;END IF;
 RETURN d;
END $$;

-- Whether another card, account or category shows this name now, or was
-- created with it.
CREATE FUNCTION salapiya_p2.p8_name_taken(p uuid,record_kind text,wanted text,except_record text) RETURNS boolean LANGUAGE sql STABLE SET search_path='' AS $$
 SELECT EXISTS(SELECT 1 FROM (
   SELECT a.id::text AS rid,a.name FROM salapiya_p2.account a WHERE record_kind='account' AND a.profile_id=p
   UNION ALL SELECT c.id,c.name FROM salapiya_p2.category c WHERE record_kind='category' AND c.profile_id=p
   UNION ALL SELECT r.action_id::text,r.title FROM salapiya_p2.current_revision r WHERE record_kind='card' AND r.profile_id=p AND r.values_json->>'financeType'='creditCard'
  ) o WHERE (except_record IS NULL OR o.rid<>except_record)
  AND (lower(o.name)=lower(wanted) OR lower(btrim(coalesce((salapiya_p2.p8_details(p,record_kind,o.rid)).values_json->>'name','')))=lower(wanted))) $$;

ALTER FUNCTION salapiya_p2.plan(uuid,uuid,jsonb,bigint) RENAME TO plan_record_details_base;
CREATE FUNCTION salapiya_p2.plan(p uuid,cid uuid,cmd jsonb,seq bigint) RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $$
DECLARE v jsonb:=cmd->'values';op text:=cmd->>'kind';old salapiya_p2.revision;target salapiya_p2.revision;last salapiya_p2.revision;det salapiya_p2.revision;
 account salapiya_p2.account;category salapiya_p2.category;record_kind text;rid text;allowed text[];stored jsonb;k text;changed boolean:=false;wanted text;was text;longest int;
BEGIN
 -- A new name can't be one another record shows after a rename. The name it
 -- was created with is still checked by the rules underneath.
 IF op IN ('account','category') THEN
  IF salapiya_p2.p8_name_taken(p,op,btrim(coalesce(v->>'name','')),NULL) THEN RAISE EXCEPTION 'name already shown by another record' USING ERRCODE='22023';END IF;
  RETURN salapiya_p2.plan_record_details_base(p,cid,cmd,seq);
 END IF;
 IF op='financeCorrection' THEN SELECT * INTO old FROM salapiya_p2.current_revision r WHERE r.profile_id=p AND r.id::text=v->>'replace';END IF;
 IF op='creditCard' OR old.values_json->>'financeType'='creditCard' THEN
  IF salapiya_p2.p8_name_taken(p,'card',btrim(coalesce(v->>'name',old.values_json->>'name','')),old.action_id::text) THEN RAISE EXCEPTION 'name already shown by another record' USING ERRCODE='22023';END IF;
  RETURN salapiya_p2.plan_record_details_base(p,cid,cmd,seq);
 END IF;
 IF op IN ('financeCorrection','financeReversal') AND EXISTS(SELECT 1 FROM salapiya_p2.revision r WHERE r.profile_id=p AND r.id::text=v->>'replace' AND r.values_json->>'financeType'='recordDetails')
 THEN RAISE EXCEPTION 'a details change is replaced by a new one' USING ERRCODE='22023';END IF;
 IF op<>'recordDetails' THEN RETURN salapiya_p2.plan_record_details_base(p,cid,cmd,seq);END IF;

 PERFORM salapiya_p2.p4_command(p,cmd);
 record_kind:=coalesce(v->>'recordKind','');
 allowed:=CASE record_kind WHEN 'debt' THEN ARRAY['name','lender','debtType','notes'] WHEN 'card' THEN ARRAY['name','issuer','notes']
  WHEN 'account' THEN ARRAY['name','institution','notes'] WHEN 'category' THEN ARRAY['name'] END;
 IF allowed IS NULL THEN RAISE EXCEPTION 'unsupported record kind for a details change' USING ERRCODE='22023';END IF;
 IF NOT(v ?& allowed) OR EXISTS(SELECT 1 FROM jsonb_object_keys(v) x WHERE x<>ALL(allowed||ARRAY['date','record','recordKind','version','reason']))
 THEN RAISE EXCEPTION 'only labels change in a details change' USING ERRCODE='22023';END IF;
 PERFORM salapiya_p2.day(v->>'date');
 IF record_kind IN ('debt','card') THEN
  target:=salapiya_p2.p4_source(p,v->>'record',CASE record_kind WHEN 'debt' THEN ARRAY['debtImport','borrowing'] ELSE ARRAY['creditCard'] END);
  rid:=target.action_id::text;stored:=target.values_json||jsonb_build_object('name',target.title);
 ELSIF record_kind='account' THEN
  SELECT * INTO account FROM salapiya_p2.account a WHERE a.profile_id=p AND a.id::text=v->>'record';
  IF account.id IS NULL THEN RAISE EXCEPTION 'owned account required' USING ERRCODE='22023';END IF;
  rid:=account.id::text;stored:=jsonb_build_object('name',account.name,'institution',account.institution,'notes',account.notes);
 ELSE
  SELECT * INTO category FROM salapiya_p2.category c WHERE c.profile_id=p AND c.id=v->>'record';
  IF category.id IS NULL THEN RAISE EXCEPTION 'owned category required' USING ERRCODE='22023';END IF;
  rid:=category.id;stored:=jsonb_build_object('name',category.name);
 END IF;
 SELECT r.* INTO last FROM salapiya_p2.current_revision r WHERE r.profile_id=p AND r.values_json->>'financeType'='recordDetails'
  AND r.values_json->>'recordKind'=record_kind AND r.values_json->>'record'=rid;
 IF coalesce(last.revision_no,0)::text IS DISTINCT FROM v->>'version' THEN RAISE EXCEPTION 'stale details version' USING ERRCODE='22023';END IF;
 det:=salapiya_p2.p8_details(p,record_kind,rid);
 FOREACH k IN ARRAY allowed LOOP
  was:=CASE WHEN det.id IS NULL THEN stored->>k ELSE det.values_json->>k END;
  IF btrim(coalesce(v->>k,''))<>btrim(coalesce(was,'')) THEN changed:=true;END IF;
 END LOOP;
 IF NOT changed THEN RAISE EXCEPTION 'nothing changed' USING ERRCODE='22023';END IF;
 wanted:=btrim(v->>'name');
 longest:=CASE WHEN record_kind IN ('account','category') THEN 200 ELSE 2000 END;
 IF length(wanted) NOT BETWEEN 1 AND longest THEN RAISE EXCEPTION 'invalid name' USING ERRCODE='22023';END IF;
 IF length(btrim(coalesce(v->>'reason','')))>2000 THEN RAISE EXCEPTION 'invalid reason' USING ERRCODE='22023';END IF;
 IF record_kind='debt' AND (length(btrim(v->>'lender')) NOT BETWEEN 1 AND 200 OR v->>'debtType' NOT IN ('personal_loan','installment_loan','bnpl','flexible_manual'))
 THEN RAISE EXCEPTION 'invalid lender or debt type' USING ERRCODE='22023';END IF;
 IF record_kind='card' AND length(btrim(v->>'issuer')) NOT BETWEEN 1 AND 200 THEN RAISE EXCEPTION 'invalid issuer' USING ERRCODE='22023';END IF;
 IF record_kind<>'debt' AND salapiya_p2.p8_name_taken(p,record_kind,wanted,rid) THEN RAISE EXCEPTION 'duplicate name' USING ERRCODE='22023';END IF;
 v:=v||jsonb_build_object('record',rid,'financeType','recordDetails','financeContract','1');
 RETURN salapiya_p2.p4_finish(p,cid,v,op,last,'adjustment','[]',0,NULL);
END $$;
REVOKE ALL ON FUNCTION salapiya_p2.plan(uuid,uuid,jsonb,bigint),salapiya_p2.plan_record_details_base(uuid,uuid,jsonb,bigint),salapiya_p2.p8_details(uuid,text,text),salapiya_p2.p8_name_taken(uuid,text,text,text) FROM PUBLIC,anon,authenticated;
COMMIT;
