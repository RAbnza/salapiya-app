BEGIN;
-- Repeating budgets (0.8, rule R2). Two new money commands on the existing
-- command, receipt and journal path: budgetSeries (one record whose periods
-- are worked out, never stored) and budgetPeriod (one period's own limit).
-- Mirrors planBudgetSeries, budgetPeriods and the budgetPeriod case in the
-- native planner (lib/finance/planning_rules.dart), and both are tested
-- against contracts/salapiya/p8_budget_series.json. A one-off budget is now
-- also refused inside a repeating budget's span. No table, index, stream or
-- stored row is changed.

-- The first day of the period after the one that starts on d.
CREATE FUNCTION salapiya_p2.p8_budget_next(v jsonb,d date) RETURNS date LANGUAGE plpgsql IMMUTABLE SET search_path='' AS $$
DECLARE step int;days int[];m int;first date;last_day int;n int;c date;BEGIN
 IF v->>'repeat'='weekly' THEN step:=((v->>'weekday')::int-extract(isodow FROM d)::int+7)%7;RETURN d+CASE WHEN step=0 THEN 7 ELSE step END;END IF;
 IF v->>'repeat'='everyDays' THEN RETURN d+(v->>'days')::int;END IF;
 days:=CASE WHEN v->>'repeat'='monthly' THEN ARRAY[(v->>'day')::int] ELSE ARRAY[(v->>'dayA')::int,(v->>'dayB')::int] END;
 FOR m IN 0..1 LOOP
  first:=(make_date(extract(year FROM d)::int,extract(month FROM d)::int,1)+make_interval(months=>m))::date;
  last_day:=extract(day FROM (first+interval '1 month'-interval '1 day'))::int;
  FOREACH n IN ARRAY days LOOP c:=first+(least(n,last_day)-1);IF c>d THEN RETURN c;END IF;END LOOP;
 END LOOP;
 RAISE EXCEPTION 'budget repeat pattern cannot be worked out' USING ERRCODE='22023';
END $$;

-- The periods of a repeating budget that start on or before `through`. A
-- version applies from its `from` day; a later version with the same or an
-- earlier `from` replaces what came after it.
CREATE FUNCTION salapiya_p2.p8_budget_periods(p uuid,series uuid,through text) RETURNS TABLE(period_start text,period_end text,terms uuid)
LANGUAGE plpgsql STABLE SET search_path='' AS $$
DECLARE seg record;end_day text;stop date;cur date;nxt date;work int:=0;BEGIN
 SELECT r.values_json->>'end' INTO end_day FROM salapiya_p2.revision r WHERE r.profile_id=p AND r.action_id=series AND r.values_json->>'financeType'='budgetSeries' ORDER BY r.revision_no DESC LIMIT 1;
 IF NOT FOUND THEN RETURN;END IF;
 stop:=CASE WHEN coalesce(end_day,'')='' THEN NULL ELSE end_day::date+1 END;
 FOR seg IN SELECT r.id,r.values_json AS v,(r.values_json->>'from')::date AS f,lead((r.values_json->>'from')::date) OVER (ORDER BY r.values_json->>'from') AS cut
  FROM salapiya_p2.revision r WHERE r.profile_id=p AND r.action_id=series AND r.values_json->>'financeType'='budgetSeries'
  AND NOT EXISTS(SELECT 1 FROM salapiya_p2.revision n WHERE n.profile_id=p AND n.action_id=series AND n.values_json->>'financeType'='budgetSeries' AND n.revision_no>r.revision_no AND n.values_json->>'from'<=r.values_json->>'from')
  ORDER BY f LOOP
  cur:=seg.f;
  WHILE seg.cut IS NULL OR cur<seg.cut LOOP
   IF cur>through::date OR (stop IS NOT NULL AND cur>=stop) THEN RETURN;END IF;
   nxt:=salapiya_p2.p8_budget_next(seg.v,cur);
   IF seg.cut IS NOT NULL AND nxt>seg.cut THEN nxt:=seg.cut;END IF;
   IF stop IS NOT NULL AND nxt>stop THEN nxt:=stop;END IF;
   period_start:=to_char(cur,'YYYY-MM-DD');period_end:=to_char(nxt,'YYYY-MM-DD');terms:=seg.id;RETURN NEXT;
   work:=work+1;IF work>100000 THEN RAISE EXCEPTION 'budget period bound exceeded' USING ERRCODE='22023';END IF;
   cur:=nxt;
  END LOOP;
 END LOOP;
END $$;

ALTER FUNCTION salapiya_p2.plan(uuid,uuid,jsonb,bigint) RENAME TO plan_budget_series_base;
CREATE FUNCTION salapiya_p2.plan(p uuid,cid uuid,cmd jsonb,seq bigint) RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $$
DECLARE v jsonb:=cmd->'values';op text:=cmd->>'kind';old salapiya_p2.revision;series salapiya_p2.revision;was text;merged jsonb;
 d text;start_day text;end_day text;stop text;first text;total numeric:=0;k text;same_terms boolean:=true;same_pattern boolean:=true;begun boolean;valid boolean;now_start text;now_end text;
 terms text[]:=ARRAY['amount','basis','repeat','day','dayA','dayB','weekday','days'];
BEGIN
 IF op IN ('financeCorrection','financeReversal') THEN SELECT * INTO old FROM salapiya_p2.current_revision r WHERE r.profile_id=p AND r.id::text=v->>'replace';END IF;
 was:=coalesce(old.values_json->>'financeType','');
 IF op='budget' OR was='budget' THEN
  -- A one-off budget can't sit inside a repeating one's span; the rest is the base rule.
  merged:=CASE WHEN old.id IS NULL THEN v ELSE old.values_json||v END;
  IF EXISTS(SELECT 1 FROM salapiya_p2.current_revision r WHERE r.profile_id=p AND r.values_json->>'financeType'='budgetSeries' AND r.values_json->>'category'=btrim(coalesce(merged->>'category',''))
   AND r.values_json->>'start'<btrim(coalesce(merged->>'endExclusive','')) AND (coalesce(r.values_json->>'end','')='' OR btrim(coalesce(merged->>'start',''))<=r.values_json->>'end'))
  THEN RAISE EXCEPTION 'a repeating budget already covers these dates for this category' USING ERRCODE='22023';END IF;
  RETURN salapiya_p2.plan_budget_series_base(p,cid,cmd,seq);
 END IF;
 IF op NOT IN ('budgetSeries','budgetPeriod') AND was NOT IN ('budgetSeries','budgetPeriod') THEN RETURN salapiya_p2.plan_budget_series_base(p,cid,cmd,seq);END IF;
 PERFORM salapiya_p2.p4_command(p,cmd);
 IF old.id IS NOT NULL THEN
  IF old.revision_no::text IS DISTINCT FROM v->>'replaceVersion' OR old.values_json ? 'sharedGroup' THEN RAISE EXCEPTION 'open the current version of this budget' USING ERRCODE='22023';END IF;
  PERFORM salapiya_p2.required(v,'reason',20000);
  IF op='financeReversal' THEN
   IF was<>'budgetPeriod' THEN RAISE EXCEPTION 'a repeating budget is archived, not reversed' USING ERRCODE='22023';END IF;
   RETURN salapiya_p2.p4_finish(p,cid,old.values_json||v,was,old,old.kind,'[]',old.amount_minor,old.source_id,true);
  END IF;
  op:=was;v:=old.values_json||v;
 END IF;
 v:=v||jsonb_build_object('financeType',op,'financeContract','1');d:=salapiya_p2.day(v->>'date');
 IF op='budgetSeries' THEN
  IF NOT EXISTS(SELECT 1 FROM salapiya_p2.category c WHERE c.profile_id=p AND c.id=btrim(coalesce(v->>'category','')) AND c.kind='expense') THEN RAISE EXCEPTION 'budget category unavailable' USING ERRCODE='22023';END IF;
  total:=salapiya_p2.php(v,'amount',true,false,true);start_day:=salapiya_p2.p4_day(v->>'start');PERFORM salapiya_p2.p4_day(v->>'from');
  IF coalesce(v->>'end','')<>'' THEN end_day:=salapiya_p2.p4_day(v->>'end');IF end_day<start_day THEN RAISE EXCEPTION 'last day before first day' USING ERRCODE='22023';END IF;END IF;
  IF coalesce(v->>'basis','') NOT IN ('net','gross') OR coalesce(v->>'status','') NOT IN ('active','archived') THEN RAISE EXCEPTION 'invalid budget basis or status' USING ERRCODE='22023';END IF;
  valid:=CASE coalesce(v->>'repeat','')
   WHEN 'monthly' THEN coalesce(v->>'day','')~'^([1-9]|[12][0-9]|3[01])$' AND coalesce(v->>'dayA','')='' AND coalesce(v->>'dayB','')='' AND coalesce(v->>'weekday','')='' AND coalesce(v->>'days','')=''
   WHEN 'twiceMonthly' THEN CASE WHEN coalesce(v->>'dayA','')~'^([1-9]|[12][0-9]|3[01])$' AND coalesce(v->>'dayB','')~'^([1-9]|[12][0-9]|3[01])$' AND coalesce(v->>'day','')='' AND coalesce(v->>'weekday','')='' AND coalesce(v->>'days','')=''
    THEN (v->>'dayA')::int<(v->>'dayB')::int ELSE false END
   WHEN 'weekly' THEN coalesce(v->>'weekday','')~'^[1-7]$' AND coalesce(v->>'day','')='' AND coalesce(v->>'dayA','')='' AND coalesce(v->>'dayB','')='' AND coalesce(v->>'days','')=''
   WHEN 'everyDays' THEN CASE WHEN coalesce(v->>'days','')~'^[1-9][0-9]{0,2}$' AND coalesce(v->>'day','')='' AND coalesce(v->>'dayA','')='' AND coalesce(v->>'dayB','')='' AND coalesce(v->>'weekday','')=''
    THEN (v->>'days')::int<=366 ELSE false END
   ELSE false END;
  IF NOT valid THEN RAISE EXCEPTION 'invalid budget repeat pattern' USING ERRCODE='22023';END IF;
  IF old.id IS NULL THEN
   IF v->>'from'<>start_day THEN RAISE EXCEPTION 'a new repeating budget starts on its first day' USING ERRCODE='22023';END IF;
  ELSE
   IF old.values_json->>'category' IS DISTINCT FROM v->>'category' OR old.values_json->>'start' IS DISTINCT FROM start_day THEN RAISE EXCEPTION 'a repeating budget keeps its category and first day' USING ERRCODE='22023';END IF;
   FOREACH k IN ARRAY terms LOOP
    IF coalesce(old.values_json->>k,'')<>coalesce(v->>k,'') THEN same_terms:=false;IF k NOT IN ('amount','basis') THEN same_pattern:=false;END IF;END IF;
   END LOOP;
   begun:=d>=start_day;
   IF begun THEN SELECT q.period_start,q.period_end INTO now_start,now_end FROM salapiya_p2.p8_budget_periods(p,old.action_id,d) q WHERE d<q.period_end ORDER BY q.period_start LIMIT 1;END IF;
   IF same_terms THEN v:=v||jsonb_build_object('from',old.values_json->>'from');
   ELSIF NOT begun THEN IF v->>'from'<>start_day THEN RAISE EXCEPTION 'changes apply from the first day until the budget starts' USING ERRCODE='22023';END IF;
   ELSIF now_start IS NULL THEN RAISE EXCEPTION 'this budget has stopped repeating' USING ERRCODE='22023';
   ELSIF v->>'from'<>now_end AND (v->>'from'<>now_start OR NOT same_pattern) THEN RAISE EXCEPTION 'a change starts with this period or the next; a new pattern with the next' USING ERRCODE='22023';
   END IF;
   IF begun AND now_start IS NULL AND coalesce(v->>'end','')<>coalesce(old.values_json->>'end','') THEN RAISE EXCEPTION 'this budget has stopped repeating' USING ERRCODE='22023';END IF;
   IF end_day IS NOT NULL AND now_start IS NOT NULL AND end_day<to_char(now_end::date-1,'YYYY-MM-DD') THEN RAISE EXCEPTION 'a repeating budget stops after the current period' USING ERRCODE='22023';END IF;
  END IF;
  stop:=CASE WHEN end_day IS NULL THEN NULL ELSE to_char(end_day::date+1,'YYYY-MM-DD') END;
  IF EXISTS(SELECT 1 FROM salapiya_p2.current_revision r WHERE r.profile_id=p AND (old.id IS NULL OR r.id<>old.id) AND r.values_json->>'category'=v->>'category'
   AND (stop IS NULL OR r.values_json->>'start'<stop)
   AND ((r.values_json->>'financeType'='budget' AND start_day<r.values_json->>'endExclusive')
    OR (r.values_json->>'financeType'='budgetSeries' AND (coalesce(r.values_json->>'end','')='' OR start_day<=r.values_json->>'end'))))
  THEN RAISE EXCEPTION 'overlapping owned category budget including archived' USING ERRCODE='22023';END IF;
 ELSE
  series:=salapiya_p2.p4_source(p,btrim(coalesce(v->>'series','')),ARRAY['budgetSeries']);v:=v||jsonb_build_object('series',series.action_id::text);
  total:=salapiya_p2.php(v,'amount',true,false,true);first:=salapiya_p2.p4_day(v->>'periodStart');PERFORM salapiya_p2.required(v,'reason');
  IF old.id IS NOT NULL AND (old.values_json->>'series' IS DISTINCT FROM series.action_id::text OR old.values_json->>'periodStart' IS DISTINCT FROM first) THEN RAISE EXCEPTION 'this change belongs to one period' USING ERRCODE='22023';END IF;
  IF NOT EXISTS(SELECT 1 FROM salapiya_p2.p8_budget_periods(p,series.action_id,first) q WHERE q.period_start=first) THEN RAISE EXCEPTION 'not a period of this budget' USING ERRCODE='22023';END IF;
  IF EXISTS(SELECT 1 FROM salapiya_p2.current_revision r WHERE r.profile_id=p AND (old.id IS NULL OR r.id<>old.id) AND r.values_json->>'financeType'='budgetPeriod' AND r.values_json->>'series'=series.action_id::text AND r.values_json->>'periodStart'=first)
  THEN RAISE EXCEPTION 'this period already has its own limit' USING ERRCODE='22023';END IF;
 END IF;
 RETURN salapiya_p2.p4_finish(p,cid,v,op,old,'adjustment','[]',total,NULL);
END $$;
REVOKE ALL ON FUNCTION salapiya_p2.plan(uuid,uuid,jsonb,bigint),salapiya_p2.plan_budget_series_base(uuid,uuid,jsonb,bigint),salapiya_p2.p8_budget_next(jsonb,date),salapiya_p2.p8_budget_periods(uuid,uuid,text) FROM PUBLIC,anon,authenticated;
COMMIT;
