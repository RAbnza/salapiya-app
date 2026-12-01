BEGIN;
-- Lists (0.8, rule R1): non-money records that keep their current state, a
-- version and who changed them last, with no per-change history. Nothing here
-- posts money or changes a balance. Every write goes through p8_apply; clients
-- only read, through RLS and the p8 streams. Receipts only guard retries, so
-- they are kept 30 days.
CREATE SCHEMA salapiya_p8;
REVOKE ALL ON SCHEMA salapiya_p8 FROM PUBLIC,anon,authenticated;

-- What each kind may hold. The Dart mirror is lib/lists/list_kinds.dart and
-- contracts/salapiya/p8_lists.json keeps the two in step.
CREATE TABLE salapiya_p8.kind(kind text PRIMARY KEY,scopes text[] NOT NULL,items boolean NOT NULL,
 tick boolean NOT NULL,single text CHECK(single IN ('profile','date')),admin_only boolean NOT NULL);
CREATE TABLE salapiya_p8.field(kind text NOT NULL REFERENCES salapiya_p8.kind,target text NOT NULL CHECK(target IN ('list','item')),
 key text NOT NULL,format text NOT NULL,PRIMARY KEY(kind,target,key));
INSERT INTO salapiya_p8.kind VALUES
 ('grocery','{personal,group}',true,true,NULL,false),
 ('usual','{personal}',true,false,'profile',false),
 ('food','{personal}',true,false,'profile',false),
 ('dish','{personal}',true,false,NULL,false),
 ('mealPlan','{personal}',true,false,NULL,false),
 ('foodLog','{personal}',true,false,'date',false),
 ('groupList','{group}',true,false,NULL,false),
 ('groupTasks','{group}',true,true,NULL,false),
 ('groupNotes','{group}',true,false,NULL,false),
 ('groupPlan','{group}',true,false,NULL,true),
 ('billTemplate','{group}',false,false,NULL,false);
INSERT INTO salapiya_p8.field VALUES
 ('grocery','list','name','name'),('grocery','list','store','label'),('grocery','list','date','day'),
 ('grocery','list','notes','long'),('grocery','list','status','enum:open|done'),('grocery','list','source','ref'),
 ('grocery','item','name','name'),('grocery','item','amount','qty'),('grocery','item','unit','unit'),
 ('grocery','item','aisle','enum:|produce|meat|dairy|bakery|pantry|frozen|drinks|household|personalCare|other'),
 ('grocery','item','notes','long'),('grocery','item','price','peso'),('grocery','item','food','ref'),
 ('grocery','item','from','ref'),('grocery','item','position','position'),
 ('usual','list','name','name'),
 ('usual','item','name','name'),('usual','item','amount','qty'),('usual','item','unit','unit'),
 ('usual','item','aisle','enum:|produce|meat|dairy|bakery|pantry|frozen|drinks|household|personalCare|other'),
 ('usual','item','notes','long'),('usual','item','price','peso'),('usual','item','food','ref'),('usual','item','position','position'),
 ('food','list','name','name'),
 ('food','item','name','name'),('food','item','unit','unit'),('food','item','basis','enum:100g|100ml|piece'),
 ('food','item','calories','nutri'),('food','item','protein','nutri'),('food','item','carbs','nutri'),('food','item','fat','nutri'),
 ('food','item','price','peso'),('food','item','priceUnit','unit'),('food','item','store','label'),
 ('dish','list','name','name'),('dish','list','servings','count'),('dish','list','steps','long'),
 ('dish','list','notes','long'),('dish','list','tags','tags'),
 ('dish','item','food','ref'),('dish','item','name','name'),('dish','item','amount','qty'),
 ('dish','item','unit','unit'),('dish','item','position','position'),
 ('mealPlan','list','name','name'),('mealPlan','list','start','day'),('mealPlan','list','end','day'),
 ('mealPlan','list','cookDays','days'),('mealPlan','list','notes','long'),
 ('mealPlan','item','dish','ref'),('mealPlan','item','batches','count'),('mealPlan','item','meals','meals'),('mealPlan','item','position','position'),
 ('foodLog','list','date','date'),('foodLog','list','targetCalories','nutri'),('foodLog','list','targetProtein','nutri'),
 ('foodLog','list','targetCarbs','nutri'),('foodLog','list','targetFat','nutri'),
 ('foodLog','item','meal','enum:breakfast|lunch|dinner|snack'),('foodLog','item','type','enum:dish|food|quick'),
 ('foodLog','item','ref','ref'),('foodLog','item','servings','qty'),('foodLog','item','amount','qty'),
 ('foodLog','item','unit','unit'),('foodLog','item','name','label'),('foodLog','item','calories','nutri'),
 ('foodLog','item','protein','nutri'),('foodLog','item','carbs','nutri'),('foodLog','item','fat','nutri'),('foodLog','item','plan','ref'),
 ('groupList','list','name','name'),('groupList','list','notes','long'),
 ('groupList','item','name','name'),('groupList','item','amount','qty'),('groupList','item','unit','unit'),
 ('groupList','item','price','peso'),('groupList','item','link','url'),('groupList','item','handler','ref'),
 ('groupList','item','status','enum:toBuy|bought|notDoing'),('groupList','item','priority','enum:high|normal|low'),
 ('groupList','item','notes','long'),('groupList','item','bill','ref'),('groupList','item','position','position'),
 ('groupTasks','list','name','name'),
 ('groupTasks','item','title','name'),('groupTasks','item','assignee','ref'),('groupTasks','item','due','day'),
 ('groupTasks','item','notes','long'),('groupTasks','item','position','position'),
 ('groupNotes','list','name','name'),
 ('groupNotes','item','title','name'),('groupNotes','item','text','long'),('groupNotes','item','links','urls'),('groupNotes','item','pinned','flag'),
 ('groupPlan','list','name','name'),('groupPlan','list','target','peso'),
 ('groupPlan','list','shareMode','enum:equal|exact|percent'),('groupPlan','list','shares','shares'),
 ('groupPlan','item','name','name'),('groupPlan','item','amount','peso'),('groupPlan','item','position','position'),
 ('billTemplate','list','title','name'),('billTemplate','list','amount','peso'),('billTemplate','list','payer','ref'),
 ('billTemplate','list','split','enum:equal|exact|percent'),('billTemplate','list','repeat','enum:monthly|weekly'),
 ('billTemplate','list','day','dayOfPeriod'),('billTemplate','list','category','label'),
 ('billTemplate','list','notes','long'),('billTemplate','list','start','day');

-- Who is an active member of which group, kept current by the publish wrapper
-- below. Replicated only so the group streams can filter; no stream sends it.
CREATE TABLE public.p8_member(id text PRIMARY KEY,group_id uuid NOT NULL,member_id uuid NOT NULL,
 participant text NOT NULL,role text NOT NULL CHECK(role IN ('owner','admin','member')),archived boolean NOT NULL,
 UNIQUE(group_id,member_id));
CREATE INDEX p8_member_member ON public.p8_member(member_id);
CREATE TABLE public.p8_list(id uuid PRIMARY KEY,scope text NOT NULL CHECK(scope IN ('personal','group')),
 owner_id uuid,profile_id uuid REFERENCES public.p2_profile(id),group_id uuid,
 kind text NOT NULL REFERENCES salapiya_p8.kind,version integer NOT NULL CHECK(version>0),change_no bigint NOT NULL CHECK(change_no>0),
 fields jsonb NOT NULL,archived boolean NOT NULL,deleted boolean NOT NULL,
 created_by uuid,created_at timestamptz NOT NULL,updated_by uuid,updated_at timestamptz NOT NULL,
 CHECK((scope='personal' AND owner_id IS NOT NULL AND profile_id IS NOT NULL AND group_id IS NULL)
  OR (scope='group' AND group_id IS NOT NULL AND owner_id IS NULL AND profile_id IS NULL)));
CREATE INDEX p8_list_owner ON public.p8_list(owner_id);
CREATE INDEX p8_list_group ON public.p8_list(group_id);
CREATE TABLE public.p8_item(id uuid PRIMARY KEY,list_id uuid NOT NULL REFERENCES public.p8_list(id) ON DELETE CASCADE,
 scope text NOT NULL CHECK(scope IN ('personal','group')),owner_id uuid,profile_id uuid,group_id uuid,
 kind text NOT NULL REFERENCES salapiya_p8.kind,version integer NOT NULL CHECK(version>0),change_no bigint NOT NULL CHECK(change_no>0),
 fields jsonb NOT NULL,done boolean NOT NULL,done_by uuid,done_at timestamptz,archived boolean NOT NULL,deleted boolean NOT NULL,
 created_by uuid,created_at timestamptz NOT NULL,updated_by uuid,updated_at timestamptz NOT NULL,
 CHECK((scope='personal' AND owner_id IS NOT NULL AND profile_id IS NOT NULL AND group_id IS NULL)
  OR (scope='group' AND group_id IS NOT NULL AND owner_id IS NULL AND profile_id IS NULL)));
CREATE INDEX p8_item_list ON public.p8_item(list_id);
CREATE INDEX p8_item_owner ON public.p8_item(owner_id);
CREATE INDEX p8_item_group ON public.p8_item(group_id);
-- A shared picture's source, then one copy per group I'm active in.
CREATE TABLE salapiya_p8.avatar(owner_id uuid PRIMARY KEY,picture text NOT NULL,version integer NOT NULL CHECK(version>0),updated_at timestamptz NOT NULL);
CREATE TABLE public.p8_avatar(id text PRIMARY KEY,group_id uuid NOT NULL,owner_id uuid NOT NULL,picture text NOT NULL,
 version integer NOT NULL CHECK(version>0),updated_at timestamptz NOT NULL,UNIQUE(group_id,owner_id));
CREATE TABLE salapiya_p8.receipt(owner_id uuid NOT NULL,id uuid NOT NULL,payload text NOT NULL,result jsonb NOT NULL,
 recorded_at timestamptz NOT NULL DEFAULT clock_timestamp(),PRIMARY KEY(owner_id,id));
CREATE INDEX p8_receipt_age ON salapiya_p8.receipt(owner_id,recorded_at);

ALTER TABLE salapiya_p8.kind ENABLE ROW LEVEL SECURITY;ALTER TABLE salapiya_p8.kind FORCE ROW LEVEL SECURITY;
ALTER TABLE salapiya_p8.field ENABLE ROW LEVEL SECURITY;ALTER TABLE salapiya_p8.field FORCE ROW LEVEL SECURITY;
ALTER TABLE salapiya_p8.avatar ENABLE ROW LEVEL SECURITY;ALTER TABLE salapiya_p8.avatar FORCE ROW LEVEL SECURITY;
ALTER TABLE salapiya_p8.receipt ENABLE ROW LEVEL SECURITY;ALTER TABLE salapiya_p8.receipt FORCE ROW LEVEL SECURITY;
REVOKE ALL ON ALL TABLES IN SCHEMA salapiya_p8 FROM PUBLIC,anon,authenticated;
DO $$ DECLARE t text; BEGIN
 FOREACH t IN ARRAY ARRAY['p8_member','p8_list','p8_item','p8_avatar'] LOOP
  EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY',t);
  EXECUTE format('ALTER TABLE public.%I FORCE ROW LEVEL SECURITY',t);
  EXECUTE format('REVOKE ALL ON public.%I FROM PUBLIC,anon,authenticated',t);
  EXECUTE format('GRANT SELECT ON public.%I TO authenticated',t);
  EXECUTE format('CREATE POLICY p7_live_session ON public.%I AS RESTRICTIVE FOR SELECT TO authenticated USING ((SELECT public.p7_session_active()))',t);
 END LOOP;
END $$;
CREATE POLICY p8_own_membership ON public.p8_member FOR SELECT TO authenticated USING(member_id=(SELECT auth.uid()));
CREATE POLICY p8_list_reader ON public.p8_list FOR SELECT TO authenticated USING(owner_id=(SELECT auth.uid())
 OR group_id IN (SELECT m.group_id FROM public.p8_member m WHERE m.member_id=(SELECT auth.uid())));
CREATE POLICY p8_item_reader ON public.p8_item FOR SELECT TO authenticated USING(owner_id=(SELECT auth.uid())
 OR group_id IN (SELECT m.group_id FROM public.p8_member m WHERE m.member_id=(SELECT auth.uid())));
CREATE POLICY p8_avatar_reader ON public.p8_avatar FOR SELECT TO authenticated
 USING(group_id IN (SELECT m.group_id FROM public.p8_member m WHERE m.member_id=(SELECT auth.uid())));

CREATE FUNCTION salapiya_p8.fail(reason text) RETURNS void LANGUAGE plpgsql SET search_path='' AS $$
BEGIN RAISE EXCEPTION '%',reason USING ERRCODE='22023';END $$;
CREATE FUNCTION salapiya_p8.day(v text) RETURNS boolean LANGUAGE plpgsql IMMUTABLE SET search_path='' AS $$
DECLARE d date;BEGIN
 IF v IS NULL OR v !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' OR v<'1900-01-01' OR v>'2200-12-31' THEN RETURN false;END IF;
 d:=v::date;RETURN to_char(d,'YYYY-MM-DD')=v;
EXCEPTION WHEN datetime_field_overflow OR invalid_datetime_format THEN RETURN false;END $$;
CREATE FUNCTION salapiya_p8.url(v text) RETURNS boolean LANGUAGE sql IMMUTABLE SET search_path='' AS $$
 SELECT v ~ '^https?://[^/@[:space:]]+' AND v !~ '^https?://[^/]*@' AND v !~ '[[:space:]]' $$;

-- One value against its format. Every value is a string; lengths count
-- characters. "line" values refuse control characters and outer spaces.
CREATE FUNCTION salapiya_p8.value_ok(fmt text,x text) RETURNS boolean LANGUAGE plpgsql IMMUTABLE SET search_path='' AS $$
DECLARE part text;n integer:=0;line boolean:=fmt IN ('name','label','unit');
BEGIN
 IF length(x)>(CASE WHEN fmt='long' THEN 5000 ELSE 2000 END) THEN RETURN false;END IF;
 IF line AND (x<>btrim(x) OR x ~ '[\x01-\x1f\x7f]') THEN RETURN false;END IF;
 CASE
  WHEN fmt='name' THEN RETURN length(x) BETWEEN 1 AND 200;
  WHEN fmt='label' THEN RETURN length(x)<=200;
  WHEN fmt='unit' THEN RETURN length(x)<=20;
  WHEN fmt IN ('text','long') THEN RETURN true;
  WHEN fmt='qty' THEN RETURN x='' OR x ~ '^(0|[1-9][0-9]{0,8})(\.[0-9]{1,3})?$';
  WHEN fmt='peso' THEN RETURN x='' OR x ~ '^(0|[1-9][0-9]{0,11})(\.[0-9]{1,2})?$';
  WHEN fmt='nutri' THEN RETURN x='' OR x ~ '^(0|[1-9][0-9]{0,5})(\.[0-9])?$';
  WHEN fmt='count' THEN RETURN x ~ '^[1-9][0-9]{0,3}$';
  WHEN fmt='position' THEN RETURN x='' OR x ~ '^(0|[1-9][0-9]{0,8})$';
  WHEN fmt='date' THEN RETURN salapiya_p8.day(x);
  WHEN fmt='day' THEN RETURN x='' OR salapiya_p8.day(x);
  WHEN fmt='ref' THEN RETURN x='' OR x ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$';
  WHEN fmt='url' THEN RETURN x='' OR salapiya_p8.url(x);
  WHEN fmt='flag' THEN RETURN x IN ('true','false');
  WHEN fmt='dayOfPeriod' THEN RETURN x='' OR x ~ '^([1-9]|[12][0-9]|3[01])$';
  WHEN fmt IN ('urls','tags','days','meals','shares') THEN
   IF x='' THEN RETURN true;END IF;
   FOREACH part IN ARRAY string_to_array(x,CASE WHEN fmt='urls' THEN E'\n' ELSE ',' END) LOOP
    n:=n+1;
    IF fmt='urls' AND NOT salapiya_p8.url(part) THEN RETURN false;END IF;
    IF fmt='tags' AND (length(part) NOT BETWEEN 1 AND 40 OR part<>btrim(part) OR part ~ '[\x01-\x1f\x7f]') THEN RETURN false;END IF;
    IF fmt='days' AND NOT salapiya_p8.day(part) THEN RETURN false;END IF;
    IF fmt='meals' AND (part !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}:(breakfast|lunch|dinner|snack)$' OR NOT salapiya_p8.day(left(part,10))) THEN RETURN false;END IF;
    IF fmt='shares' AND part !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}=(0|[1-9][0-9]{0,11})(\.[0-9]{1,2})?$' THEN RETURN false;END IF;
   END LOOP;
   RETURN n<=(CASE fmt WHEN 'urls' THEN 10 WHEN 'tags' THEN 20 WHEN 'days' THEN 62 WHEN 'meals' THEN 124 ELSE 100 END);
  WHEN fmt LIKE 'enum:%' THEN RETURN x=ANY(string_to_array(substr(fmt,6),'|'));
  ELSE RETURN false;
 END CASE;
END $$;

-- The exact key set for a kind and target, each value in its format, and the
-- two rules that span fields.
CREATE FUNCTION salapiya_p8.check_fields(k text,t text,v jsonb) RETURNS void LANGUAGE plpgsql STABLE SET search_path='' AS $$
DECLARE wanted text[];s record;BEGIN
 SELECT coalesce(array_agg(f.key),'{}') INTO wanted FROM salapiya_p8.field f WHERE f.kind=k AND f.target=t;
 IF cardinality(wanted)=0 OR v IS NULL OR jsonb_typeof(v)<>'object' OR v-wanted<>'{}'::jsonb OR NOT(v ?& wanted) THEN PERFORM salapiya_p8.fail('invalid');END IF;
 FOR s IN SELECT f.key,f.format FROM salapiya_p8.field f WHERE f.kind=k AND f.target=t LOOP
  IF jsonb_typeof(v->s.key)<>'string' OR NOT salapiya_p8.value_ok(s.format,v->>s.key) THEN PERFORM salapiya_p8.fail('invalid');END IF;
 END LOOP;
 IF k='mealPlan' AND t='list' AND v->>'start'<>'' AND v->>'end'<>'' AND v->>'start'>v->>'end' THEN PERFORM salapiya_p8.fail('invalid');END IF;
 IF k='billTemplate' AND v->>'repeat'='weekly' AND v->>'day'<>'' AND (v->>'day')::integer>7 THEN PERFORM salapiya_p8.fail('invalid');END IF;
END $$;

-- Roles come from the group document. Groups have only an owner until Group
-- admins replaces this one function.
CREATE FUNCTION salapiya_p8.role_of(doc jsonb,pid text) RETURNS text LANGUAGE sql IMMUTABLE SET search_path='' AS $$
 SELECT CASE WHEN doc->>'owner'=pid THEN 'owner' ELSE 'member' END $$;

-- Active registered people of a group, their roles and the archived flag,
-- and their shared pictures. Anyone else loses the group's rows at once.
CREATE FUNCTION salapiya_p8.sync_members(g uuid) RETURNS void LANGUAGE plpgsql SET search_path='' AS $$
DECLARE doc jsonb;BEGIN
 SELECT document INTO doc FROM salapiya_p3.groups WHERE id=g;
 DELETE FROM public.p8_member m WHERE m.group_id=g AND (doc IS NULL OR NOT EXISTS(SELECT 1 FROM jsonb_each(doc->'people') p
  WHERE p.value->>'kind'='registered' AND (p.value->>'active')::boolean AND p.value->>'user'=m.member_id::text));
 IF doc IS NOT NULL THEN
  INSERT INTO public.p8_member(id,group_id,member_id,participant,role,archived)
  SELECT g::text||':'||(p.value->>'user'),g,(p.value->>'user')::uuid,p.key,salapiya_p8.role_of(doc,p.key),coalesce((doc->>'archived')::boolean,false)
  FROM jsonb_each(doc->'people') p WHERE p.value->>'kind'='registered' AND (p.value->>'active')::boolean AND p.value->>'user' IS NOT NULL
  ON CONFLICT(group_id,member_id) DO UPDATE SET participant=excluded.participant,role=excluded.role,archived=excluded.archived
  WHERE (p8_member.participant,p8_member.role,p8_member.archived) IS DISTINCT FROM (excluded.participant,excluded.role,excluded.archived);
 END IF;
 DELETE FROM public.p8_avatar a WHERE a.group_id=g AND NOT EXISTS(SELECT 1 FROM public.p8_member m WHERE m.group_id=g AND m.member_id=a.owner_id);
 INSERT INTO public.p8_avatar SELECT g::text||':'||s.owner_id::text,g,s.owner_id,s.picture,s.version,s.updated_at
 FROM salapiya_p8.avatar s JOIN public.p8_member m ON m.member_id=s.owner_id AND m.group_id=g
 ON CONFLICT(group_id,owner_id) DO NOTHING;
END $$;
ALTER FUNCTION salapiya_p3.publish(uuid) RENAME TO publish_lists_base;
CREATE FUNCTION salapiya_p3.publish(g uuid) RETURNS void LANGUAGE plpgsql SET search_path='' AS $$
BEGIN PERFORM salapiya_p3.publish_lists_base(g);PERFORM salapiya_p8.sync_members(g);END $$;
DO $$ DECLARE g record;BEGIN
 FOR g IN SELECT id FROM salapiya_p3.groups ORDER BY id LOOP PERFORM salapiya_p8.sync_members(g.id);END LOOP;
END $$;

-- A shared picture: a built-in id, or a 96 x 96 PNG of at most 32 KB. Turning
-- sharing off deletes every copy.
CREATE FUNCTION salapiya_p8.apply_avatar(actor uuid,o jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $$
DECLARE old salapiya_p8.avatar;pic text;png bytea;expected integer:=(o->>'expectedVersion')::integer;BEGIN
 IF o->>'scope'<>'personal' OR o->>'group'<>'' OR o->>'list'<>'' OR o->>'record'<>'' OR o->>'kind'<>''
  OR o->>'op' NOT IN ('put','delete') OR o->'archived'<>'null'::jsonb OR o->'done'<>'null'::jsonb THEN PERFORM salapiya_p8.fail('invalid');END IF;
 IF NOT EXISTS(SELECT 1 FROM public.p2_profile WHERE id=(o->>'profile')::uuid AND owner_id=actor) THEN PERFORM salapiya_p8.fail('access');END IF;
 SELECT * INTO old FROM salapiya_p8.avatar WHERE owner_id=actor FOR UPDATE;
 IF coalesce(old.version,0)<>expected THEN PERFORM salapiya_p8.fail('changed');END IF;
 IF o->>'op'='delete' THEN
  IF old.owner_id IS NULL OR o->'fields'<>'null'::jsonb THEN PERFORM salapiya_p8.fail('invalid');END IF;
  DELETE FROM public.p8_avatar WHERE owner_id=actor;DELETE FROM salapiya_p8.avatar WHERE owner_id=actor;
  RETURN jsonb_build_object('version',0,'change_no',0);
 END IF;
 IF jsonb_typeof(o->'fields')<>'object' OR (o->'fields')-'picture'<>'{}'::jsonb OR jsonb_typeof(o->'fields'->'picture')<>'string' THEN PERFORM salapiya_p8.fail('invalid');END IF;
 pic:=o->'fields'->>'picture';
 IF pic ~ '^png:' THEN
  IF pic !~ '^png:[A-Za-z0-9+/]+={0,2}$' OR length(pic)>43700 THEN PERFORM salapiya_p8.fail('invalid');END IF;
  png:=decode(substr(pic,5),'base64');
  IF length(png)>32768 OR length(png)<24 OR substr(png,1,8)<>'\x89504e470d0a1a0a'::bytea OR substr(png,13,4)<>'\x49484452'::bytea
   OR substr(png,17,4)<>'\x00000060'::bytea OR substr(png,21,4)<>'\x00000060'::bytea THEN PERFORM salapiya_p8.fail('invalid');END IF;
 ELSIF pic !~ '^icon:[a-z]{1,20}:[0-9]$' THEN PERFORM salapiya_p8.fail('invalid');
 END IF;
 INSERT INTO salapiya_p8.avatar VALUES(actor,pic,expected+1,clock_timestamp())
 ON CONFLICT(owner_id) DO UPDATE SET picture=excluded.picture,version=excluded.version,updated_at=excluded.updated_at;
 DELETE FROM public.p8_avatar WHERE owner_id=actor;
 INSERT INTO public.p8_avatar SELECT m.group_id::text||':'||actor::text,m.group_id,actor,pic,expected+1,clock_timestamp()
 FROM public.p8_member m WHERE m.member_id=actor;
 RETURN jsonb_build_object('version',expected+1,'change_no',expected+1);
END $$;

-- One list operation. Raises 22023 with a reason code; p8_apply turns that
-- into a stored refusal.
CREATE FUNCTION salapiya_p8.apply(actor uuid,o jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $$
DECLARE v_op text;v_target text;v_scope text;v_kind text;v_profile uuid;v_group uuid;v_list uuid;v_record uuid;
 expected integer;f jsonb;stamp timestamptz:=clock_timestamp();member public.p8_member;kd salapiya_p8.kind;
 lst public.p8_list;itm public.p8_item;admin boolean:=false;live bigint;
BEGIN
 v_op:=o->>'op';v_target:=o->>'target';v_scope:=o->>'scope';v_kind:=o->>'kind';expected:=(o->>'expectedVersion')::integer;f:=o->'fields';
 IF v_target='avatar' THEN RETURN salapiya_p8.apply_avatar(actor,o);END IF;
 IF v_op NOT IN ('put','archive','delete','tick') OR v_target NOT IN ('list','item') OR v_scope NOT IN ('personal','group') THEN PERFORM salapiya_p8.fail('invalid');END IF;
 IF (v_op='put')<>(jsonb_typeof(f)='object') OR (v_op<>'put' AND f<>'null'::jsonb)
  OR (v_op='archive')<>(jsonb_typeof(o->'archived')='boolean') OR (v_op<>'archive' AND o->'archived'<>'null'::jsonb)
  OR (v_op='tick')<>(jsonb_typeof(o->'done')='boolean') OR (v_op<>'tick' AND o->'done'<>'null'::jsonb) THEN PERFORM salapiya_p8.fail('invalid');END IF;
 IF v_scope='personal' THEN
  IF o->>'group'<>'' THEN PERFORM salapiya_p8.fail('invalid');END IF;
  v_profile:=(o->>'profile')::uuid;
  IF NOT EXISTS(SELECT 1 FROM public.p2_profile WHERE id=v_profile AND owner_id=actor) THEN PERFORM salapiya_p8.fail('access');END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended(v_profile::text,80));
 ELSE
  IF o->>'profile'<>'' THEN PERFORM salapiya_p8.fail('invalid');END IF;
  v_group:=(o->>'group')::uuid;
  SELECT * INTO member FROM public.p8_member WHERE group_id=v_group AND member_id=actor;
  IF member.id IS NULL OR member.archived THEN PERFORM salapiya_p8.fail('access');END IF;
  admin:=member.role IN ('owner','admin');
  PERFORM pg_advisory_xact_lock(hashtextextended(v_group::text,80));
 END IF;
 SELECT * INTO kd FROM salapiya_p8.kind WHERE kind=v_kind;
 IF kd.kind IS NULL OR NOT v_scope=ANY(kd.scopes) THEN PERFORM salapiya_p8.fail('invalid');END IF;
 IF kd.admin_only AND NOT admin THEN PERFORM salapiya_p8.fail('access');END IF;
 -- Tombstones only tell other devices about a delete. After 30 days PowerSync's
 -- own removal does that, so they go with the receipts.
 DELETE FROM public.p8_item WHERE deleted AND updated_at<stamp-interval '30 days' AND (profile_id=v_profile OR group_id=v_group);
 DELETE FROM public.p8_list WHERE deleted AND updated_at<stamp-interval '30 days' AND (profile_id=v_profile OR group_id=v_group);
 v_list:=(o->>'list')::uuid;
 SELECT * INTO lst FROM public.p8_list WHERE id=v_list FOR UPDATE;
 IF lst.id IS NOT NULL AND (lst.scope<>v_scope OR lst.kind<>v_kind OR lst.profile_id IS DISTINCT FROM v_profile OR lst.group_id IS DISTINCT FROM v_group) THEN PERFORM salapiya_p8.fail('access');END IF;

 IF v_target='list' THEN
  IF o->>'record'<>o->>'list' OR v_op='tick' THEN PERFORM salapiya_p8.fail('invalid');END IF;
  IF lst.id IS NULL THEN
   IF v_op<>'put' OR expected<>0 THEN PERFORM salapiya_p8.fail(CASE WHEN expected=0 THEN 'invalid' ELSE 'deleted' END);END IF;
  ELSE
   IF expected=0 THEN PERFORM salapiya_p8.fail('changed');END IF;
   IF lst.version<>expected THEN PERFORM salapiya_p8.fail(CASE WHEN lst.deleted THEN 'deleted' ELSE 'changed' END);END IF;
   IF lst.deleted AND v_op<>'put' THEN PERFORM salapiya_p8.fail('deleted');END IF;
   IF v_scope='group' AND NOT admin AND lst.created_by IS DISTINCT FROM actor THEN PERFORM salapiya_p8.fail('access');END IF;
  END IF;
  IF v_op='put' THEN
   PERFORM salapiya_p8.check_fields(v_kind,'list',f);
   IF lst.id IS NULL OR lst.deleted THEN
    SELECT count(*) INTO live FROM public.p8_list WHERE NOT deleted AND (profile_id=v_profile OR group_id=v_group);
    IF live>=500 THEN PERFORM salapiya_p8.fail('full');END IF;
   END IF;
   IF kd.single='profile' AND EXISTS(SELECT 1 FROM public.p8_list WHERE profile_id=v_profile AND kind=v_kind AND NOT deleted AND id<>v_list) THEN PERFORM salapiya_p8.fail('full');END IF;
   IF kd.single='date' AND EXISTS(SELECT 1 FROM public.p8_list WHERE profile_id=v_profile AND kind=v_kind AND NOT deleted AND id<>v_list AND fields->>'date'=f->>'date') THEN PERFORM salapiya_p8.fail('full');END IF;
   IF lst.id IS NULL THEN
    INSERT INTO public.p8_list VALUES(v_list,v_scope,CASE WHEN v_scope='personal' THEN actor END,v_profile,v_group,v_kind,1,1,f,false,false,actor,stamp,actor,stamp)
    RETURNING * INTO lst;
   ELSE
    UPDATE public.p8_list SET fields=f,version=version+1,change_no=change_no+1,deleted=false,archived=archived AND NOT deleted,updated_by=actor,updated_at=stamp
    WHERE id=v_list RETURNING * INTO lst;
   END IF;
  ELSIF v_op='archive' THEN
   UPDATE public.p8_list SET archived=(o->>'archived')::boolean,version=version+1,change_no=change_no+1,updated_by=actor,updated_at=stamp
   WHERE id=v_list RETURNING * INTO lst;
  ELSE
   -- A list is archived before it's deleted. Its items go with it.
   IF NOT lst.archived THEN PERFORM salapiya_p8.fail('invalid');END IF;
   DELETE FROM public.p8_item WHERE list_id=v_list;
   UPDATE public.p8_list SET fields='{}',deleted=true,version=version+1,change_no=change_no+1,updated_by=actor,updated_at=stamp
   WHERE id=v_list RETURNING * INTO lst;
  END IF;
  RETURN jsonb_build_object('version',lst.version,'change_no',lst.change_no);
 END IF;

 v_record:=(o->>'record')::uuid;
 IF NOT kd.items THEN PERFORM salapiya_p8.fail('invalid');END IF;
 IF lst.id IS NULL OR lst.deleted THEN PERFORM salapiya_p8.fail('deleted');END IF;
 IF lst.archived THEN PERFORM salapiya_p8.fail('changed');END IF;
 SELECT * INTO itm FROM public.p8_item WHERE id=v_record FOR UPDATE;
 IF itm.id IS NOT NULL AND itm.list_id<>v_list THEN PERFORM salapiya_p8.fail('access');END IF;
 IF v_op='tick' THEN
  -- Ticking always applies: the last one to arrive wins, and it never moves
  -- the version, so it can't refuse anyone's edit.
  IF NOT kd.tick THEN PERFORM salapiya_p8.fail('invalid');END IF;
  IF itm.id IS NULL OR itm.deleted THEN PERFORM salapiya_p8.fail('deleted');END IF;
  UPDATE public.p8_item SET done=(o->>'done')::boolean,done_by=actor,done_at=stamp,change_no=change_no+1
  WHERE id=v_record RETURNING * INTO itm;
  RETURN jsonb_build_object('version',itm.version,'change_no',itm.change_no);
 END IF;
 IF itm.id IS NULL THEN
  IF v_op<>'put' OR expected<>0 THEN PERFORM salapiya_p8.fail(CASE WHEN expected=0 THEN 'invalid' ELSE 'deleted' END);END IF;
 ELSE
  IF expected=0 THEN PERFORM salapiya_p8.fail('changed');END IF;
  IF itm.version<>expected THEN PERFORM salapiya_p8.fail(CASE WHEN itm.deleted THEN 'deleted' ELSE 'changed' END);END IF;
  IF itm.deleted AND v_op<>'put' THEN PERFORM salapiya_p8.fail('deleted');END IF;
  IF v_op='delete' AND v_scope='group' AND NOT admin AND itm.created_by IS DISTINCT FROM actor THEN PERFORM salapiya_p8.fail('access');END IF;
 END IF;
 IF v_op='put' THEN
  PERFORM salapiya_p8.check_fields(v_kind,'item',f);
  IF itm.id IS NULL OR itm.deleted THEN
   SELECT count(*) INTO live FROM public.p8_item WHERE NOT deleted AND (profile_id=v_profile OR group_id=v_group);
   IF live>=10000 THEN PERFORM salapiya_p8.fail('full');END IF;
  END IF;
  IF itm.id IS NULL THEN
   INSERT INTO public.p8_item VALUES(v_record,v_list,v_scope,CASE WHEN v_scope='personal' THEN actor END,v_profile,v_group,v_kind,1,1,f,
    false,NULL,NULL,false,false,actor,stamp,actor,stamp) RETURNING * INTO itm;
  ELSE
   UPDATE public.p8_item SET fields=f,version=version+1,change_no=change_no+1,done=done AND NOT deleted,archived=archived AND NOT deleted,
    deleted=false,updated_by=actor,updated_at=stamp WHERE id=v_record RETURNING * INTO itm;
  END IF;
 ELSIF v_op='archive' THEN
  UPDATE public.p8_item SET archived=(o->>'archived')::boolean,version=version+1,change_no=change_no+1,updated_by=actor,updated_at=stamp
  WHERE id=v_record RETURNING * INTO itm;
 ELSE
  UPDATE public.p8_item SET fields='{}',deleted=true,done=false,done_by=NULL,done_at=NULL,version=version+1,change_no=change_no+1,
   updated_by=actor,updated_at=stamp WHERE id=v_record RETURNING * INTO itm;
 END IF;
 RETURN jsonb_build_object('version',itm.version,'change_no',itm.change_no);
END $$;

CREATE FUNCTION public.p8_apply(operation_id uuid,operation_payload text) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE actor uuid:=salapiya_p0.require_current_session();prior salapiya_p8.receipt;o jsonb;applied jsonb;result jsonb;message text;
 keys text[]:=ARRAY['contract','op','target','scope','profile','group','list','record','kind','expectedVersion','fields','archived','done','recordedAt'];
BEGIN
 IF operation_id IS NULL OR operation_payload IS NULL OR octet_length(operation_payload)>65536 THEN RAISE EXCEPTION 'invalid list operation size or identity' USING ERRCODE='22023';END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended(actor::text,8));
 SELECT * INTO prior FROM salapiya_p8.receipt WHERE owner_id=actor AND id=operation_id;
 IF FOUND THEN
  IF prior.payload<>operation_payload THEN RAISE EXCEPTION 'list operation payload mismatch' USING ERRCODE='22023';END IF;
  RETURN prior.result;
 END IF;
 -- Receipts only guard retries, so they are kept 30 days. Pruning runs here,
 -- inside the caller's own request: no scheduler and no extra cost.
 DELETE FROM salapiya_p8.receipt WHERE owner_id=actor AND recorded_at<clock_timestamp()-interval '30 days';
 BEGIN
  o:=operation_payload::jsonb;
  IF jsonb_typeof(o)<>'object' OR o-keys<>'{}'::jsonb OR NOT(o ?& keys) OR o->'contract'<>'8'::jsonb
   OR jsonb_typeof(o->'expectedVersion')<>'number' OR o->>'expectedVersion' !~ '^(0|[1-9][0-9]{0,6})$'
   OR EXISTS(SELECT 1 FROM jsonb_each(o) x WHERE x.key IN ('op','target','scope','profile','group','list','record','kind','recordedAt') AND jsonb_typeof(x.value)<>'string')
   OR EXISTS(SELECT 1 FROM jsonb_each(o) x WHERE x.key IN ('profile','group','list','record') AND x.value#>>'{}'<>'' AND x.value#>>'{}' !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$')
   OR o->>'recordedAt' !~ 'Z$' THEN PERFORM salapiya_p8.fail('invalid');END IF;
  PERFORM (o->>'recordedAt')::timestamptz;
  applied:=salapiya_p8.apply(actor,o);
  result:=jsonb_build_object('id',operation_id,'owner_id',actor,'outcome','accepted','reason',NULL)||applied;
 EXCEPTION WHEN invalid_parameter_value OR invalid_text_representation OR invalid_datetime_format OR datetime_field_overflow
  OR numeric_value_out_of_range OR unique_violation OR foreign_key_violation OR check_violation OR not_null_violation THEN
  GET STACKED DIAGNOSTICS message=MESSAGE_TEXT;
  result:=jsonb_build_object('id',operation_id,'owner_id',actor,'outcome','rejected',
   'reason',CASE WHEN message IN ('changed','deleted','full','access') THEN message ELSE 'invalid' END,'version',NULL,'change_no',NULL);
 END;
 INSERT INTO salapiya_p8.receipt(owner_id,id,payload,result) VALUES(actor,operation_id,operation_payload,result);
 RETURN result;
END $$;

-- Erasure: my personal lists, receipts and pictures go; group rows keep their
-- content for the group, with my id taken off them, like other group evidence.
ALTER FUNCTION salapiya_lifecycle.purge_deleted_account(uuid) RENAME TO purge_deleted_account_lists_base;
CREATE FUNCTION salapiya_lifecycle.purge_deleted_account(v_actor uuid) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
BEGIN
 IF NOT EXISTS(SELECT 1 FROM salapiya_lifecycle.deleted_account WHERE owner_id=v_actor) THEN RAISE EXCEPTION 'permanent deletion register required' USING ERRCODE='42501';END IF;
 DELETE FROM public.p8_item WHERE owner_id=v_actor;
 DELETE FROM public.p8_list WHERE owner_id=v_actor;
 DELETE FROM salapiya_p8.receipt WHERE owner_id=v_actor;
 DELETE FROM public.p8_avatar WHERE owner_id=v_actor;
 DELETE FROM salapiya_p8.avatar WHERE owner_id=v_actor;
 UPDATE public.p8_list SET created_by=NULL WHERE created_by=v_actor;
 UPDATE public.p8_list SET updated_by=NULL WHERE updated_by=v_actor;
 UPDATE public.p8_item SET created_by=NULL WHERE created_by=v_actor;
 UPDATE public.p8_item SET updated_by=NULL WHERE updated_by=v_actor;
 UPDATE public.p8_item SET done_by=NULL WHERE done_by=v_actor;
 DELETE FROM public.p8_member WHERE member_id=v_actor;
 PERFORM salapiya_lifecycle.purge_deleted_account_lists_base(v_actor);
END $$;

REVOKE ALL ON ALL FUNCTIONS IN SCHEMA salapiya_p8 FROM PUBLIC,anon,authenticated;
REVOKE ALL ON FUNCTION salapiya_p3.publish(uuid),salapiya_p3.publish_lists_base(uuid) FROM PUBLIC,anon,authenticated;
REVOKE ALL ON FUNCTION salapiya_lifecycle.purge_deleted_account(uuid),salapiya_lifecycle.purge_deleted_account_lists_base(uuid) FROM PUBLIC,anon,authenticated;
REVOKE ALL ON FUNCTION public.p8_apply(uuid,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.p8_apply(uuid,text) TO authenticated;
DO $$ BEGIN
 IF EXISTS(SELECT 1 FROM pg_roles WHERE rolname='salapiya_p0_replication') THEN
  GRANT SELECT ON public.p8_list,public.p8_item,public.p8_member,public.p8_avatar TO salapiya_p0_replication;
 END IF;
 IF EXISTS(SELECT 1 FROM pg_publication WHERE pubname='powersync') THEN
  IF EXISTS(SELECT 1 FROM pg_publication WHERE pubname='powersync' AND puballtables) OR EXISTS(SELECT 1 FROM pg_publication_tables WHERE pubname='powersync'
   AND (schemaname<>'public' OR tablename NOT IN ('p0_profile','p0_accepted','p2_profile','p2_command','p3_group','p3_resource','p3_private_review','p5_command','p7_sync_session'))) THEN
   RAISE EXCEPTION 'unexpected publication scope; preserve and review';
  END IF;
  ALTER PUBLICATION powersync ADD TABLE public.p8_list,public.p8_item,public.p8_member,public.p8_avatar;
 END IF;
END $$;
NOTIFY pgrst,'reload schema';
COMMIT;
