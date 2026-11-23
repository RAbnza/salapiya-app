BEGIN;
-- Meals (0.8), after my first review. A food's numbers were per 100 g, per
-- 100 ml or per piece. Now they can be per any amount I type: "30 g", "250
-- ml", "1 cup", "2 slices". `food.basis` becomes a label (trimmed text, no
-- control characters, up to 200 characters), which takes every value the
-- old format allowed, so every stored row and backup stays valid. The app
-- reads "100g", "100ml" and "piece" as before and anything else as an
-- amount and a unit. No table, function, stream or stored row is changed.
-- The Dart mirror is lib/lists/list_kinds.dart and
-- contracts/salapiya/p8_lists.json keeps the two in step.
DO $$BEGIN
 IF (SELECT format FROM salapiya_p8.field WHERE kind='food' AND target='item' AND key='basis')
    IS DISTINCT FROM 'enum:|100g|100ml|piece' THEN
  RAISE EXCEPTION 'Unexpected format for food.basis; refusing to change it';
 END IF;
END $$;
UPDATE salapiya_p8.field SET format='label' WHERE kind='food' AND target='item' AND key='basis';
COMMIT;
