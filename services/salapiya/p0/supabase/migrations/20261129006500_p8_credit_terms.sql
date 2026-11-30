BEGIN;
-- Credit & Installments (0.8, milestone 16.7, rule R20).
--  * Format `terms`: empty, or up to 12 lengths of 1-120 months, comma
--    separated ("1,3,6,12,24"): the months an account offers.
--  * `groupPlanAccount` lists gain `terms`. Rows written before get it with
--    nothing in it; `change_no` moves and `version` stays.
--  * A card's details change may also name `terms` and `billDay` (the day of
--    the month its bills are due). Both are optional: a change that leaves
--    them out keeps them as they were, so earlier 0.8 builds still work.
-- A pay-later account (`creditCard` with `cardKind` `later`), a purchase's
-- months (`months`, `monthly`, `first` on `cardPurchase`), its interest and
-- fees (`cardInterest` with `chargeFor`) and Pay <month> (`cardPayment` with
-- `month`) are values the card planner already passes through unchanged, so
-- nothing else changes. No table, stream or policy changes.

DO $$BEGIN
 IF EXISTS(SELECT 1 FROM salapiya_p8.field WHERE (kind,target,key)=('groupPlanAccount','list','terms')) THEN
  RAISE EXCEPTION 'groupPlanAccount.terms already exists; refusing to add it again';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM salapiya_p8.kind WHERE kind='groupPlanAccount') THEN
  RAISE EXCEPTION 'plans paid over time must come first';
 END IF;
END $$;

ALTER FUNCTION salapiya_p8.value_ok(text,text) RENAME TO value_ok_terms_base;
CREATE FUNCTION salapiya_p8.value_ok(fmt text,x text) RETURNS boolean LANGUAGE plpgsql IMMUTABLE SET search_path='' AS $$
BEGIN
 IF fmt='terms' THEN
  RETURN x='' OR x ~ '^([1-9][0-9]?|1[01][0-9]|120)(,([1-9][0-9]?|1[01][0-9]|120)){0,11}$';
 END IF;
 RETURN salapiya_p8.value_ok_terms_base(fmt,x);
END $$;
REVOKE ALL ON FUNCTION salapiya_p8.value_ok(text,text),salapiya_p8.value_ok_terms_base(text,text) FROM PUBLIC,anon,authenticated;

INSERT INTO salapiya_p8.field VALUES ('groupPlanAccount','list','terms','terms');

UPDATE public.p8_list SET fields=fields||'{"terms":""}'::jsonb,change_no=change_no+1
 WHERE kind='groupPlanAccount' AND NOT deleted AND NOT fields ? 'terms';

-- The details change. Its body is the current `salapiya_p2.plan` (from
-- 20261115004800_p8_record_details.sql); three of its lines change, found by
-- their exact text so a different body stops here instead.
DO $$DECLARE definition text;
 n1 text:='x<>ALL(allowed||ARRAY[''date'',''record'',''recordKind'',''version'',''reason''])';
 r1 text:='x<>ALL(allowed||ARRAY[''date'',''record'',''recordKind'',''version'',''reason'']||CASE WHEN record_kind=''card'' THEN ARRAY[''terms'',''billDay''] ELSE ARRAY[]::text[] END)';
 n2 text:='FOREACH k IN ARRAY allowed LOOP';
 r2 text:='FOREACH k IN ARRAY allowed||CASE WHEN record_kind=''card'' THEN ARRAY[''terms'',''billDay''] ELSE ARRAY[]::text[] END LOOP
  CONTINUE WHEN k IN (''terms'',''billDay'') AND NOT(v ? k);';
 n3 text:='IF record_kind=''card'' AND length(btrim(v->>''issuer'')) NOT BETWEEN 1 AND 200 THEN RAISE EXCEPTION ''invalid issuer'' USING ERRCODE=''22023'';END IF;';
 r3 text:='IF record_kind=''card'' AND length(btrim(v->>''issuer'')) NOT BETWEEN 1 AND 200 THEN RAISE EXCEPTION ''invalid issuer'' USING ERRCODE=''22023'';END IF;
 IF record_kind=''card'' AND (coalesce(v->>''terms'','''') !~ ''^$|^([1-9][0-9]?|1[01][0-9]|120)(,([1-9][0-9]?|1[01][0-9]|120)){0,11}$''
  OR coalesce(v->>''billDay'','''') !~ ''^$|^([1-9]|[12][0-9]|3[01])$'') THEN RAISE EXCEPTION ''invalid months or bill day'' USING ERRCODE=''22023'';END IF;';
BEGIN
 definition:=pg_get_functiondef('salapiya_p2.plan(uuid,uuid,jsonb,bigint)'::regprocedure);
 IF position(n1 IN definition)=0 OR position(n2 IN definition)=0 OR position(n3 IN definition)=0 THEN
  RAISE EXCEPTION 'Unexpected details change planner';
 END IF;
 EXECUTE replace(replace(replace(definition,n1,r1),n2,r2),n3,r3);
END $$;
REVOKE ALL ON FUNCTION salapiya_p2.plan(uuid,uuid,jsonb,bigint) FROM PUBLIC,anon,authenticated;

COMMIT;
