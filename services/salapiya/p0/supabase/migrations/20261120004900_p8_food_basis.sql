BEGIN;
-- Groceries' price memory (0.8). The Foods catalog (kind `food`) remembers
-- the last price, unit and store I gave an item, before Meals adds any
-- nutrition to it. Its basis (per 100 g, per 100 ml or per piece) only means
-- something with nutrition, so it may now be empty, like the nutrition
-- fields themselves. The new format is a superset of the old one: every
-- stored row and every backup stays valid. No table, function, stream or
-- stored row is changed. The Dart mirror is lib/lists/list_kinds.dart and
-- contracts/salapiya/p8_lists.json keeps the two in step.
DO $$BEGIN
 IF (SELECT format FROM salapiya_p8.field WHERE kind='food' AND target='item' AND key='basis')
    IS DISTINCT FROM 'enum:100g|100ml|piece' THEN
  RAISE EXCEPTION 'Unexpected format for food.basis; refusing to change it';
 END IF;
END $$;
UPDATE salapiya_p8.field SET format='enum:|100g|100ml|piece' WHERE kind='food' AND target='item' AND key='basis';
COMMIT;
