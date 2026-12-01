BEGIN;
-- Meals (0.8). The food log was one list per day, and a profile holds at most
-- 500 lists, archived ones included: daily logging alone would fill that in
-- about sixteen months. So the app keeps one food log per month (its `date`
-- is the month's first day, still one list per date) and each entry carries
-- its own day. This adds that one field to foodLog items. No client has
-- written a foodLog item yet (Meals is the first screen to), so the change
-- refuses to run if one exists rather than leave rows without a day. No
-- table, function, stream or stored row is changed. The Dart mirror is
-- lib/lists/list_kinds.dart and contracts/salapiya/p8_lists.json keeps the
-- two in step.
DO $$BEGIN
 IF EXISTS(SELECT 1 FROM salapiya_p8.field WHERE kind='foodLog' AND target='item' AND key='day') THEN
  RAISE EXCEPTION 'foodLog.day already exists; refusing to add it again';
 END IF;
 IF EXISTS(SELECT 1 FROM public.p8_item WHERE kind='foodLog') THEN
  RAISE EXCEPTION 'Food log entries exist without a day; refusing to add a required field';
 END IF;
END $$;
INSERT INTO salapiya_p8.field VALUES ('foodLog','item','day','date');
COMMIT;
