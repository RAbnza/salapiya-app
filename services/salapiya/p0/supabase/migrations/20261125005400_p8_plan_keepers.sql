BEGIN;
-- A plan's keepers and shares not decided yet (0.8, Simpler groups, rule R13).
--  * `keepers`: who keeps the plan's money, as `person=weight` (Equal saves 1
--    for each; Exact amounts of the target; Percentages), split by
--    `keeperMode`. A contribution is still a payment between members, made to
--    the keepers; nothing here holds money.
--  * `shareMode` gains `later`: planned shares not decided yet.
-- No table, stream, policy or group document changes.

DO $$BEGIN
 IF EXISTS(SELECT 1 FROM salapiya_p8.field WHERE (kind,target,key) IN (('groupPlan','list','keepers'),('groupPlan','list','keeperMode'))) THEN
  RAISE EXCEPTION 'groupPlan.keepers or keeperMode already exist; refusing to add them again';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM salapiya_p8.field WHERE (kind,target,key,format)=('groupPlan','list','shareMode','enum:equal|exact|percent')) THEN
  RAISE EXCEPTION 'groupPlan.shareMode is not what this migration expects';
 END IF;
END $$;

INSERT INTO salapiya_p8.field VALUES
 ('groupPlan','list','keepers','shares'),
 ('groupPlan','list','keeperMode','enum:equal|exact|percent');

-- Every value saved before stays valid: `later` is only added.
UPDATE salapiya_p8.field SET format='enum:equal|exact|percent|later'
 WHERE (kind,target,key)=('groupPlan','list','shareMode');

-- Plans written before get the keys with no keeper; `change_no` moves so
-- devices take the new copy and `version` stays, so nobody's edit is refused
-- for it.
UPDATE public.p8_list SET fields=fields||'{"keepers":"","keeperMode":"equal"}'::jsonb,change_no=change_no+1
 WHERE kind='groupPlan' AND NOT (fields ? 'keepers' AND fields ? 'keeperMode');

COMMIT;
