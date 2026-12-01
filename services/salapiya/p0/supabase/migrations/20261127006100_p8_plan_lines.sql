BEGIN;
-- A plan's lines as budgets (0.8, milestone 16.5, my review). An item on a
-- plan's list can name the Planned spending line it counts toward (Food,
-- Venue), so each line shows what's spent against it.
--  * `groupList` items gain `line` (`ref`: a `groupPlan` item, or empty).
--  * Anyone who may edit the item sets it, as its store and phase.
-- Rows written before get the key with nothing in it. No table, function,
-- stream or policy changes.

DO $$BEGIN
 IF EXISTS(SELECT 1 FROM salapiya_p8.field WHERE (kind,target,key)=('groupList','item','line')) THEN
  RAISE EXCEPTION 'groupList.line already exists; refusing to add it again';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM salapiya_p8.field WHERE (kind,target,key)=('groupList','item','account')) THEN
  RAISE EXCEPTION 'plans paid over time must come first';
 END IF;
END $$;

INSERT INTO salapiya_p8.field VALUES ('groupList','item','line','ref');

-- `change_no` moves so devices take the new copy; `version` stays, so
-- nobody's edit is refused for it.
UPDATE public.p8_item SET fields=fields||'{"line":""}'::jsonb,change_no=change_no+1
 WHERE kind='groupList' AND NOT deleted AND NOT fields ? 'line';

COMMIT;
