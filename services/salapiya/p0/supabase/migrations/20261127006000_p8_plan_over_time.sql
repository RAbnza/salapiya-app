BEGIN;
-- Plans paid over time (0.8, milestone 16.5, rule R17). A plan can name the
-- accounts its purchases go on (a member's card, buy-now-pay-later or
-- installment account, and a loan), each item can be paid over months, and
-- each person's pledge has a month table. All of it is planning on the plan:
-- nothing here posts money, changes a balance or creates a bill.
--  * Formats `term` (empty or 1-120 months) and `schedule` (up to 120
--    `YYYY-MM=amount`, months increasing, amounts above zero).
--  * `groupPlan` lists gain `start` (Month 0), `budget` (Everyone's items) and
--    `budgets` (person=amount).
--  * `groupList` items gain `store`, `phase`, `person` (For), `account`,
--    `date`, `first`, `months`, `monthly`, `options` and `final`. Only an admin
--    changes `account`, `first`, `months` and `monthly`.
--  * Kind `groupPlanAccount`: a list per account (admins only); its items are
--    the months ticked Paid, one per month, written by an admin, a keeper of
--    the plan or the account's holder.
--  * Kind `groupPlanPledge`: a list per plan; an item per person with their
--    month table, written by that person or an admin.
-- No table, stream or policy changes.

DO $$BEGIN
 IF EXISTS(SELECT 1 FROM salapiya_p8.kind WHERE kind IN ('groupPlanAccount','groupPlanPledge')) THEN
  RAISE EXCEPTION 'groupPlanAccount or groupPlanPledge already exists; refusing to add them again';
 END IF;
 IF EXISTS(SELECT 1 FROM salapiya_p8.field WHERE (kind,target,key) IN (('groupPlan','list','start'),('groupList','item','account'))) THEN
  RAISE EXCEPTION 'plans paid over time fields already exist; refusing to add them again';
 END IF;
END $$;

-- The formats. The earlier check keeps every other case.
ALTER FUNCTION salapiya_p8.value_ok(text,text) RENAME TO value_ok_schedule_base;
CREATE FUNCTION salapiya_p8.value_ok(fmt text,x text) RETURNS boolean LANGUAGE plpgsql IMMUTABLE SET search_path='' AS $$
DECLARE part text;n integer:=0;prev text:='';
BEGIN
 IF fmt='term' THEN RETURN x='' OR x ~ '^([1-9]|[1-9][0-9]|1[01][0-9]|120)$';END IF;
 IF fmt<>'schedule' THEN RETURN salapiya_p8.value_ok_schedule_base(fmt,x);END IF;
 IF x='' THEN RETURN true;END IF;
 IF length(x)>2000 THEN RETURN false;END IF;
 FOREACH part IN ARRAY string_to_array(x,',') LOOP
  n:=n+1;
  IF part !~ '^[0-9]{4}-(0[1-9]|1[0-2])=(0|[1-9][0-9]{0,11})(\.[0-9]{1,2})?$' THEN RETURN false;END IF;
  IF left(part,4)<'1900' OR left(part,4)>'2200' OR left(part,7)<=prev THEN RETURN false;END IF;
  IF split_part(part,'=',2)::numeric<=0 THEN RETURN false;END IF;
  prev:=left(part,7);
 END LOOP;
 RETURN n<=120;
END $$;

INSERT INTO salapiya_p8.kind VALUES
 ('groupPlanAccount','{group}',true,true,NULL,false),
 ('groupPlanPledge','{group}',true,false,NULL,false);
INSERT INTO salapiya_p8.field VALUES
 ('groupPlan','list','start','day'),('groupPlan','list','budget','peso'),('groupPlan','list','budgets','shares'),
 ('groupList','item','store','label'),('groupList','item','phase','label'),('groupList','item','person','ref'),
 ('groupList','item','account','ref'),('groupList','item','date','day'),('groupList','item','first','day'),
 ('groupList','item','months','term'),('groupList','item','monthly','peso'),('groupList','item','options','ref'),
 ('groupList','item','final','flag'),
 ('groupPlanAccount','list','plan','ref'),('groupPlanAccount','list','type','enum:cash|card|later|installment|loan'),
 ('groupPlanAccount','list','name','label'),('groupPlanAccount','list','holder','ref'),
 ('groupPlanAccount','list','months','term'),('groupPlanAccount','list','budget','peso'),
 ('groupPlanAccount','list','amount','peso'),('groupPlanAccount','list','received','day'),
 ('groupPlanAccount','list','first','day'),('groupPlanAccount','list','monthly','peso'),
 ('groupPlanAccount','list','split','enum:equal|shares'),('groupPlanAccount','list','keeper','ref'),
 ('groupPlanAccount','item','month','date'),('groupPlanAccount','item','bill','ref'),
 ('groupPlanPledge','list','plan','ref'),
 ('groupPlanPledge','item','person','ref'),('groupPlanPledge','item','schedule','schedule');

-- Rows written before get the keys with nothing in them; `change_no` moves so
-- devices take the new copy and `version` stays, so nobody's edit is refused
-- for it.
UPDATE public.p8_list SET fields=fields||'{"start":"","budget":"","budgets":""}'::jsonb,change_no=change_no+1
 WHERE kind='groupPlan' AND NOT deleted AND NOT fields ? 'start';
UPDATE public.p8_item SET fields=fields||'{"store":"","phase":"","person":"","account":"","date":"","first":"","months":"","monthly":"","options":"","final":"false"}'::jsonb,
 change_no=change_no+1
 WHERE kind='groupList' AND NOT deleted AND NOT fields ? 'account';

ALTER FUNCTION salapiya_p8.apply(uuid,jsonb) RENAME TO apply_over_time_base;
CREATE FUNCTION salapiya_p8.apply(actor uuid,o jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $$
DECLARE f jsonb:=o->'fields';k text:=o->>'kind';op text:=o->>'op';t text:=o->>'target';
 member public.p8_member;admin boolean:=false;lst public.p8_list;itm public.p8_item;plan public.p8_list;
 keepers text[];was jsonb;
BEGIN
 IF o->>'scope'='group' AND k IN ('groupPlanAccount','groupPlanPledge','groupList') THEN
  -- The earlier apply refuses outsiders; a missing row here only means no
  -- extra rights.
  SELECT * INTO member FROM public.p8_member WHERE group_id::text=o->>'group' AND member_id=actor;
  admin:=coalesce(member.role IN ('owner','admin'),false);
  SELECT * INTO lst FROM public.p8_list WHERE id::text=o->>'list';
  IF k IN ('groupPlanAccount','groupPlanPledge') AND t='list' THEN
   -- An account or a pledge list names a live plan of the same group.
   IF op='put' AND (jsonb_typeof(f)<>'object' OR NOT EXISTS(SELECT 1 FROM public.p8_list WHERE id::text=f->>'plan'
     AND kind='groupPlan' AND group_id::text=o->>'group' AND NOT deleted)) THEN PERFORM salapiya_p8.fail('invalid');END IF;
   IF k='groupPlanAccount' AND NOT admin THEN PERFORM salapiya_p8.fail('access');END IF;
  ELSIF k='groupPlanAccount' AND lst.id IS NOT NULL THEN
   -- A month ticked Paid: an admin, a keeper of the plan or the holder.
   SELECT * INTO plan FROM public.p8_list WHERE id::text=lst.fields->>'plan';
   keepers:=ARRAY(SELECT split_part(x,'=',1) FROM unnest(string_to_array(coalesce(plan.fields->>'keepers',''),',')) x);
   IF NOT admin AND member.participant IS DISTINCT FROM lst.fields->>'holder'
     AND NOT coalesce(member.participant=ANY(keepers),false) THEN PERFORM salapiya_p8.fail('access');END IF;
   IF op='put' AND jsonb_typeof(f)='object' AND EXISTS(SELECT 1 FROM public.p8_item WHERE list_id=lst.id AND NOT deleted
     AND id::text<>o->>'record' AND fields->>'month'=f->>'month') THEN PERFORM salapiya_p8.fail('invalid');END IF;
  ELSIF k='groupPlanPledge' AND lst.id IS NOT NULL THEN
   -- A pledge is its person's own; an admin sets anyone's. One per person.
   SELECT * INTO itm FROM public.p8_item WHERE id::text=o->>'record';
   IF NOT admin AND op IN ('put','delete') AND (
     (op='put' AND f->>'person' IS DISTINCT FROM member.participant)
     OR (itm.id IS NOT NULL AND NOT itm.deleted AND itm.fields->>'person' IS DISTINCT FROM member.participant))
    THEN PERFORM salapiya_p8.fail('access');END IF;
   IF op='put' AND jsonb_typeof(f)='object' AND EXISTS(SELECT 1 FROM public.p8_item WHERE list_id=lst.id AND NOT deleted
     AND id::text<>o->>'record' AND fields->>'person'=f->>'person') THEN PERFORM salapiya_p8.fail('invalid');END IF;
  ELSIF k='groupList' AND t='item' AND op='put' AND NOT admin AND jsonb_typeof(f)='object' THEN
   -- How an item is paid is an admin's: a member leaves it as it was.
   SELECT * INTO itm FROM public.p8_item WHERE id::text=o->>'record';
   was:=CASE WHEN itm.id IS NULL OR itm.deleted THEN '{}'::jsonb ELSE itm.fields END;
   IF EXISTS(SELECT 1 FROM unnest(ARRAY['account','first','months','monthly']) key
     WHERE coalesce(f->>key,'')<>coalesce(was->>key,'')) THEN PERFORM salapiya_p8.fail('access');END IF;
  END IF;
 END IF;
 RETURN salapiya_p8.apply_over_time_base(actor,o);
END $$;

REVOKE ALL ON FUNCTION salapiya_p8.apply(uuid,jsonb),salapiya_p8.apply_over_time_base(uuid,jsonb),
 salapiya_p8.value_ok(text,text),salapiya_p8.value_ok_schedule_base(text,text) FROM PUBLIC,anon,authenticated;

COMMIT;
