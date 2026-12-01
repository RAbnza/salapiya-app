BEGIN;
-- A plan account's bill day (0.8, milestone 16.7, my review on 30 November):
-- the day of the month its installments are due ("SPayLater, the 5th"), so
-- a month reads Due soon or Late by that date, not by the month's end.
--  * `groupPlanAccount` lists gain `billDay` (format `dayOfPeriod`: empty, or
--    1 to 31). Rows written before get it with nothing in it; `change_no`
--    moves and `version` stays, so nobody's edit is refused for it.
-- No table, function, stream or policy changes.

DO $$BEGIN
 IF EXISTS(SELECT 1 FROM salapiya_p8.field WHERE (kind,target,key)=('groupPlanAccount','list','billDay')) THEN
  RAISE EXCEPTION 'groupPlanAccount.billDay already exists; refusing to add it again';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM salapiya_p8.field WHERE (kind,target,key)=('groupPlanAccount','list','terms')) THEN
  RAISE EXCEPTION 'credit terms must come first';
 END IF;
END $$;

INSERT INTO salapiya_p8.field VALUES ('groupPlanAccount','list','billDay','dayOfPeriod');

UPDATE public.p8_list SET fields=fields||'{"billDay":""}'::jsonb,change_no=change_no+1
 WHERE kind='groupPlanAccount' AND NOT deleted AND NOT fields ? 'billDay';

COMMIT;
