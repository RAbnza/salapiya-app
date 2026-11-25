BEGIN;
-- A keeper's own contribution to a plan (0.8, Simpler groups review 4, rule
-- R16). A keeper's money is already with them, so it isn't a payment: it's
-- a record on the plan that counts in what they've received and in their
-- planned share. It moves no balance.
--  * Kind `groupPlanOwn`, group scope, not admin-only: a list per plan
--    (`plan`), its items each keeper's own (`amount`, `date`, `notes`).
--  * Only an item's creator changes it; an admin may delete it, as for any
--    group item. The list names a live plan of the same group, and an
--    amount is above zero.
-- No table, stream or policy changes.

DO $$BEGIN
 IF EXISTS(SELECT 1 FROM salapiya_p8.kind WHERE kind='groupPlanOwn') THEN
  RAISE EXCEPTION 'groupPlanOwn already exists; refusing to add it again';
 END IF;
END $$;

INSERT INTO salapiya_p8.kind VALUES ('groupPlanOwn','{group}',true,false,NULL,false);
INSERT INTO salapiya_p8.field VALUES
 ('groupPlanOwn','list','plan','ref'),
 ('groupPlanOwn','item','amount','peso'),('groupPlanOwn','item','date','date'),('groupPlanOwn','item','notes','label');

ALTER FUNCTION salapiya_p8.apply(uuid,jsonb) RENAME TO apply_own_base;
CREATE FUNCTION salapiya_p8.apply(actor uuid,o jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $$
DECLARE f jsonb:=o->'fields';itm public.p8_item;
BEGIN
 IF o->>'kind'='groupPlanOwn' AND o->>'op'='put' THEN
  IF o->>'target'='list' THEN
   IF jsonb_typeof(f)<>'object' OR NOT EXISTS(SELECT 1 FROM public.p8_list WHERE id::text=f->>'plan' AND kind='groupPlan'
     AND group_id::text=o->>'group' AND NOT deleted) THEN PERFORM salapiya_p8.fail('invalid');END IF;
  ELSIF o->>'target'='item' THEN
   IF jsonb_typeof(f)<>'object' OR coalesce(f->>'amount','') !~ '^(0|[1-9][0-9]{0,11})(\.[0-9]{1,2})?$'
     OR (f->>'amount')::numeric<=0 THEN PERFORM salapiya_p8.fail('invalid');END IF;
   SELECT * INTO itm FROM public.p8_item WHERE id::text=o->>'record';
   IF itm.id IS NOT NULL AND NOT itm.deleted AND itm.created_by IS DISTINCT FROM actor THEN PERFORM salapiya_p8.fail('access');END IF;
  END IF;
 END IF;
 RETURN salapiya_p8.apply_own_base(actor,o);
END $$;

REVOKE ALL ON FUNCTION salapiya_p8.apply(uuid,jsonb),salapiya_p8.apply_own_base(uuid,jsonb) FROM PUBLIC,anon,authenticated;

COMMIT;
