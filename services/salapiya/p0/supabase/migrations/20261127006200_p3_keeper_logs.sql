BEGIN;
-- A keeper or an admin logs a contribution a registered member gave (0.8,
-- milestone 16.5, my review). Until now a payment could only be logged by
-- its sender, or by an admin for someone who isn't registered.
--  * A `report` tagged to a plan may name a registered member as its sender
--    when it's logged by its recipient (the keeper who got it), the main
--    admin or an admin.
--  * Logged by its recipient, it's confirmed at once: the one who got the
--    money says so. Its first event says `loggedBy: recipient`.
--  * Logged by an admin who isn't the recipient, it waits for the recipient
--    to confirm it, as any payment does.
--  * The sender may dispute a payment its recipient logged for them, even
--    once it's confirmed; a disputed payment leaves balances, as today.
-- Needle-checked patches to `apply_v1`, as the earlier group migrations did.
-- No table, stream or stored document changes.

DO $$BEGIN
 IF EXISTS(SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
   WHERE n.nspname='salapiya_p3' AND p.proname='logs_for') THEN
  RAISE EXCEPTION 'salapiya_p3.logs_for already exists; refusing to run again';
 END IF;
END $$;

-- Whether [me] may log this report for a registered sender: a contribution
-- to a plan, logged by its recipient or an admin.
CREATE FUNCTION salapiya_p3.logs_for(doc jsonb,me text,v jsonb) RETURNS boolean
LANGUAGE sql IMMUTABLE SET search_path='' AS $$
 SELECT coalesce(v->>'plan','')<>''
  AND doc->'people'->(v->>'sender')->>'kind'='registered'
  AND v->>'sender'<>me
  AND (me=v->>'recipient' OR doc->>'owner'=me OR salapiya_p3.is_admin(doc,me)) $$;

-- Logged by its recipient for a registered sender: confirmed at once.
CREATE FUNCTION salapiya_p3.logged_by_recipient(doc jsonb,me text,v jsonb) RETURNS boolean
LANGUAGE sql IMMUTABLE SET search_path='' AS $$
 SELECT salapiya_p3.logs_for(doc,me,v) AND me=v->>'recipient' $$;

DO $$DECLARE d text:=pg_get_functiondef('salapiya_p3.apply_v1(uuid,uuid,jsonb)'::regprocedure);n text;
BEGIN
 -- Who may log a report.
 n:=$n$pid=target OR (me<>pid AND NOT((owner OR salapiya_p3.is_admin(doc,me)) AND people->pid->>'kind'<>'registered'))$n$;
 IF (length(d)-length(replace(d,n,'')))/length(n)<>1 THEN RAISE EXCEPTION 'Unexpected report sender definition';END IF;
 d:=replace(d,n,$r$pid=target OR (me<>pid AND NOT(salapiya_p3.logs_for(doc,me,v) OR (owner OR salapiya_p3.is_admin(doc,me)) AND people->pid->>'kind'<>'registered'))$r$);
 -- A report its recipient logs is confirmed at once.
 n:=$n$'state','pending','manual',false,'events',jsonb_build_array(jsonb_build_object('state','pending','actor',actor::text,'at',stamp)))$n$;
 IF (length(d)-length(replace(d,n,'')))/length(n)<>1 THEN RAISE EXCEPTION 'Unexpected report state definition';END IF;
 d:=replace(d,n,$r$'state',CASE WHEN salapiya_p3.logged_by_recipient(doc,me,v) THEN 'confirmed' ELSE 'pending' END,'manual',false,'events',CASE WHEN salapiya_p3.logged_by_recipient(doc,me,v)
    THEN jsonb_build_array(jsonb_build_object('state','pending','actor',actor::text,'at',stamp,'loggedBy','recipient'),jsonb_build_object('state','confirmed','actor',actor::text,'at',stamp))
    ELSE jsonb_build_array(jsonb_build_object('state','pending','actor',actor::text,'at',stamp)) END)$r$);
 -- Its sender may dispute a payment its recipient logged for them.
 n:=$n$IF me<>pid AND NOT((owner OR salapiya_p3.is_admin(doc,me)) AND people->pid->>'kind'<>'registered') THEN PERFORM salapiya_p3.fail('Recipient authority required'); END IF;$n$;
 IF (length(d)-length(replace(d,n,'')))/length(n)<>1 THEN RAISE EXCEPTION 'Unexpected resolve authority definition';END IF;
 d:=replace(d,n,$r$IF key='disputed' AND me=s->>'sender' AND s->>'state' IN ('pending','confirmed') AND s->'events'->0->>'loggedBy'='recipient' THEN
       NULL;
     ELSE
     IF me<>pid AND NOT((owner OR salapiya_p3.is_admin(doc,me)) AND people->pid->>'kind'<>'registered') THEN PERFORM salapiya_p3.fail('Recipient authority required'); END IF;$r$);
 n:=$n$IF (key='reversed' AND s->>'state'<>'confirmed') OR (key<>'reversed' AND s->>'state'<>'pending') THEN PERFORM salapiya_p3.fail('Invalid settlement transition'); END IF;$n$;
 IF (length(d)-length(replace(d,n,'')))/length(n)<>1 THEN RAISE EXCEPTION 'Unexpected resolve transition definition';END IF;
 d:=replace(d,n,n||$r$
     END IF;$r$);
 EXECUTE d;
END $$;

REVOKE ALL ON FUNCTION salapiya_p3.logs_for(jsonb,text,jsonb),salapiya_p3.logged_by_recipient(jsonb,text,jsonb),
 salapiya_p3.apply_v1(uuid,uuid,jsonb) FROM PUBLIC,anon,authenticated;

COMMIT;
