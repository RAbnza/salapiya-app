BEGIN;
-- A group's picture (0.8, Profile picture review 1). The same choices as a
-- profile picture: the group's initial, a built-in picture, or a photo.
--  * Kind `groupLook`, group scope, no items, admin-only: the main admin and
--    admins set it; every member reads it through `p8_group_lists`.
--  * `picture`: a built-in id (`icon:<name>:<n>`) or empty. `files`: empty,
--    or one `<uuid>.png|<bytes>|<name>` line for a photo in the private
--    `group-files` bucket (R14), which only the group's members read.
--  * The app reads the newest one; with none, or both fields empty, the
--    group's initial shows.
-- No table, function, stream or policy changes.

DO $$BEGIN
 IF EXISTS(SELECT 1 FROM salapiya_p8.kind WHERE kind='groupLook') THEN
  RAISE EXCEPTION 'groupLook already exists; refusing to add it again';
 END IF;
END $$;

INSERT INTO salapiya_p8.kind VALUES ('groupLook','{group}',false,false,NULL,true);
INSERT INTO salapiya_p8.field VALUES
 ('groupLook','list','picture','label'),('groupLook','list','files','files');

COMMIT;
