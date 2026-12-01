BEGIN;
-- A group task's priority (0.8, Simpler groups review 3, rule R15): the same
-- three values as a list item's, `high|normal|low`, shown as High, Medium
-- and Low. Nothing else changes.

DO $$BEGIN
 IF EXISTS(SELECT 1 FROM salapiya_p8.field WHERE (kind,target,key)=('groupTasks','item','priority')) THEN
  RAISE EXCEPTION 'groupTasks.priority already exists; refusing to add it again';
 END IF;
END $$;

INSERT INTO salapiya_p8.field VALUES ('groupTasks','item','priority','enum:high|normal|low');

-- Tasks written before are Medium; `change_no` moves so devices take the new
-- copy and `version` stays, so nobody's edit is refused for it.
UPDATE public.p8_item SET fields=fields||'{"priority":"normal"}'::jsonb,change_no=change_no+1
 WHERE kind='groupTasks' AND NOT fields ? 'priority';

COMMIT;
