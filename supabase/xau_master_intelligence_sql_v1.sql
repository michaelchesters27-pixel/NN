-- XAUUSD GOLD INTELLIGENCE ENGINE - MASTER SQL V1
-- Purpose: mine the existing XAU Smart Money Scanner Supabase data into intelligence tables.
-- Run in Supabase SQL Editor on the CURRENT XAUUSD scanner Supabase project.
-- This does NOT change scanner logic and does NOT call Twelve Data.
-- It reads from:
--   xau_smart_money_scans
--   xau_smart_money_zones
--   xau_smart_money_zone_performance
--   xau_smart_money_trading_zones
-- Then creates/refills intelligence tables.

create extension if not exists pgcrypto;

-- =========================================================
-- 1) MASTER EVENT TABLE
-- =========================================================
create table if not exists xau_intelligence_events (
  event_key text primary key,
  event_type text not null,                 -- CHOCH_CHANGE, BOS_CHANGE, MTF_FLIP
  event_direction text,                     -- bullish, bearish, neutral, unknown
  event_time timestamptz not null,
  london_time timestamp not null,
  trade_date date not null,
  weekday text not null,
  weekday_number int not null,
  hour_of_day int not null,
  session_name text not null,

  scan_id uuid,
  price numeric,
  previous_level numeric,
  current_level numeric,
  level_delta numeric,

  mtf_bias text,
  confidence int,
  institutional_confidence int,
  bull_score int,
  bear_score int,

  m5_choch_level numeric,
  m5_bos_level numeric,
  choch_direction text,
  bos_direction text,
  choch_to_bos_distance numeric,

  buy_side_liquidity numeric,
  sell_side_liquidity numeric,
  liquidity_sweep jsonb,
  sweep_direction text,
  sweep_level numeric,
  target_level numeric,
  target_reason text,
  invalidation_level numeric,
  market_state text,

  -- MTF extracted from raw->analyses
  m1_bias text,
  m5_bias text,
  m15_bias text,
  m30_bias text,
  h1_bias text,
  h4_bias text,
  mtf_bull_weight numeric,
  mtf_bear_weight numeric,
  mtf_neutral_weight numeric,
  mtf_alignment_score numeric,
  mtf_alignment_direction text,

  -- Outcome until next same event type
  next_event_time timestamptz,
  minutes_until_next_event numeric,
  highest_price_until_next numeric,
  lowest_price_until_next numeric,
  max_move_up numeric,
  max_move_down numeric,
  move_with_direction numeric,
  move_against_direction numeric,

  raw jsonb
);

create index if not exists xau_intel_events_time_idx on xau_intelligence_events(event_time desc);
create index if not exists xau_intel_events_type_time_idx on xau_intelligence_events(event_type, event_time desc);
create index if not exists xau_intel_events_session_idx on xau_intelligence_events(session_name, event_type);
create index if not exists xau_intel_events_weekday_idx on xau_intelligence_events(weekday_number, event_type);

-- =========================================================
-- 2) MTF SNAPSHOT TABLE - every scan/timeframe exploded from raw->analyses
-- =========================================================
create table if not exists xau_intelligence_mtf_snapshots (
  snapshot_key text primary key,
  scan_id uuid,
  scan_time timestamptz not null,
  london_time timestamp not null,
  trade_date date not null,
  weekday text not null,
  weekday_number int not null,
  hour_of_day int not null,
  session_name text not null,

  price numeric,
  overall_mtf_bias text,
  overall_confidence int,
  overall_institutional_confidence int,
  bull_score int,
  bear_score int,

  timeframe text not null,
  timeframe_weight int not null,
  timeframe_bias text,
  timeframe_score int,
  timeframe_confidence int,
  structure_state text,
  structure_event text,
  bos_level numeric,
  choch_level numeric,
  bos_direction text,
  choch_direction text,
  sweep_type text,
  sweep_direction text,
  reason text,
  raw_timeframe jsonb
);

create index if not exists xau_intel_mtf_scan_time_idx on xau_intelligence_mtf_snapshots(scan_time desc);
create index if not exists xau_intel_mtf_tf_time_idx on xau_intelligence_mtf_snapshots(timeframe, scan_time desc);
create index if not exists xau_intel_mtf_bias_idx on xau_intelligence_mtf_snapshots(timeframe, timeframe_bias);

-- =========================================================
-- 3) STRUCTURE SEQUENCES - how many CHOCH/BOS changes before reversal
-- =========================================================
create table if not exists xau_intelligence_structure_sequences (
  sequence_key text primary key,
  event_type text not null,
  sequence_direction text,
  sequence_number int not null,
  start_time timestamptz not null,
  end_time timestamptz not null,
  start_london_time timestamp not null,
  end_london_time timestamp not null,
  start_trade_date date not null,
  end_trade_date date not null,
  start_weekday text not null,
  start_session text not null,
  changes_before_reversal int not null,
  minutes_duration numeric,
  start_price numeric,
  end_price numeric,
  price_change numeric,
  avg_confidence numeric,
  avg_institutional_confidence numeric,
  avg_bull_score numeric,
  avg_bear_score numeric,
  avg_mtf_alignment_score numeric,
  reversal_event_time timestamptz,
  reversal_direction text
);

create index if not exists xau_intel_seq_type_idx on xau_intelligence_structure_sequences(event_type, sequence_direction);
create index if not exists xau_intel_seq_start_idx on xau_intelligence_structure_sequences(start_time desc);

-- =========================================================
-- 4) ZONE INTELLIGENCE - supply/demand rows from scanner zone tables
-- =========================================================
create table if not exists xau_intelligence_zones (
  zone_key text primary key,
  scan_id uuid,
  seen_time timestamptz not null,
  london_time timestamp not null,
  trade_date date not null,
  weekday text not null,
  weekday_number int not null,
  hour_of_day int not null,
  session_name text not null,
  zone_type text not null,                   -- demand / supply
  low numeric,
  high numeric,
  mid numeric,
  score int,
  reactions int,
  successful_reactions int,
  failed_breaks int,
  max_favourable_move numeric,
  timeframe text,
  status text,
  distance_from_price numeric,
  freshness_score int,
  displacement_score int,
  mtf_alignment_score int,
  historical_score int,
  sweep_link boolean,
  reason text,
  performance jsonb,
  zone_fingerprint text
);

create index if not exists xau_intel_zones_time_idx on xau_intelligence_zones(seen_time desc);
create index if not exists xau_intel_zones_type_idx on xau_intelligence_zones(zone_type, session_name);

-- =========================================================
-- 5) SUMMARY TABLES
-- =========================================================
create table if not exists xau_intelligence_daily (
  trade_date date primary key,
  total_events int,
  choch_events int,
  bos_events int,
  mtf_flips int,
  bullish_events int,
  bearish_events int,
  avg_confidence numeric,
  avg_institutional_confidence numeric,
  avg_bull_score numeric,
  avg_bear_score numeric,
  avg_mtf_alignment_score numeric,
  avg_choch_to_bos_distance numeric,
  strongest_bias text,
  last_refreshed_at timestamptz not null default now()
);

create table if not exists xau_intelligence_weekday (
  weekday_number int primary key,
  weekday text,
  total_events int,
  choch_events int,
  bos_events int,
  mtf_flips int,
  bullish_events int,
  bearish_events int,
  avg_confidence numeric,
  avg_institutional_confidence numeric,
  avg_bull_score numeric,
  avg_bear_score numeric,
  avg_mtf_alignment_score numeric,
  avg_choch_to_bos_distance numeric,
  sample_warning text,
  last_refreshed_at timestamptz not null default now()
);

create table if not exists xau_intelligence_hourly (
  hour_of_day int primary key,
  total_events int,
  choch_events int,
  bos_events int,
  mtf_flips int,
  bullish_events int,
  bearish_events int,
  avg_confidence numeric,
  avg_institutional_confidence numeric,
  avg_bull_score numeric,
  avg_bear_score numeric,
  avg_mtf_alignment_score numeric,
  avg_choch_to_bos_distance numeric,
  sample_warning text,
  last_refreshed_at timestamptz not null default now()
);

create table if not exists xau_intelligence_sessions (
  session_name text primary key,
  total_events int,
  choch_events int,
  bos_events int,
  mtf_flips int,
  bullish_events int,
  bearish_events int,
  avg_confidence numeric,
  avg_institutional_confidence numeric,
  avg_bull_score numeric,
  avg_bear_score numeric,
  avg_mtf_alignment_score numeric,
  avg_choch_to_bos_distance numeric,
  sample_warning text,
  last_refreshed_at timestamptz not null default now()
);

create table if not exists xau_intelligence_mtf_authority (
  timeframe text primary key,
  timeframe_weight int,
  samples int,
  bullish_samples int,
  bearish_samples int,
  neutral_samples int,
  avg_timeframe_confidence numeric,
  avg_overall_confidence numeric,
  structure_events int,
  sweep_events int,
  agrees_with_overall_count int,
  agrees_with_overall_pct numeric,
  sample_warning text,
  last_refreshed_at timestamptz not null default now()
);

create table if not exists xau_intelligence_refresh_log (
  id uuid primary key default gen_random_uuid(),
  refreshed_at timestamptz not null default now(),
  scan_count int,
  event_count int,
  mtf_snapshot_count int,
  zone_count int,
  sequence_count int,
  note text
);

-- =========================================================
-- 6) HELPER FUNCTION: LONDON SESSION CLASSIFIER
-- =========================================================
create or replace function xau_london_session(ts timestamptz)
returns text
language sql
immutable
as $$
  select case
    when (ts at time zone 'Europe/London')::time >= time '00:00' and (ts at time zone 'Europe/London')::time < time '08:00' then 'Asia'
    when (ts at time zone 'Europe/London')::time >= time '08:00' and (ts at time zone 'Europe/London')::time < time '11:00' then 'London'
    when (ts at time zone 'Europe/London')::time >= time '11:00' and (ts at time zone 'Europe/London')::time < time '13:30' then 'Midday'
    when (ts at time zone 'Europe/London')::time >= time '13:30' and (ts at time zone 'Europe/London')::time < time '16:00' then 'New York'
    when (ts at time zone 'Europe/London')::time >= time '16:00' and (ts at time zone 'Europe/London')::time < time '22:00' then 'Late US'
    else 'Rollover / Overnight'
  end;
$$;

-- =========================================================
-- 7) MASTER REFRESH FUNCTION
-- Run: select refresh_xau_intelligence();
-- =========================================================
create or replace function refresh_xau_intelligence()
returns void
language plpgsql
as $$
declare
  v_scan_count int := 0;
  v_event_count int := 0;
  v_mtf_count int := 0;
  v_zone_count int := 0;
  v_sequence_count int := 0;
begin
  truncate table
    xau_intelligence_events,
    xau_intelligence_mtf_snapshots,
    xau_intelligence_structure_sequences,
    xau_intelligence_zones,
    xau_intelligence_daily,
    xau_intelligence_weekday,
    xau_intelligence_hourly,
    xau_intelligence_sessions,
    xau_intelligence_mtf_authority;

  select count(*) into v_scan_count from xau_smart_money_scans;

  -- -----------------------------
  -- MTF SNAPSHOTS
  -- -----------------------------
  insert into xau_intelligence_mtf_snapshots (
    snapshot_key, scan_id, scan_time, london_time, trade_date, weekday, weekday_number,
    hour_of_day, session_name, price, overall_mtf_bias, overall_confidence,
    overall_institutional_confidence, bull_score, bear_score, timeframe, timeframe_weight,
    timeframe_bias, timeframe_score, timeframe_confidence, structure_state, structure_event,
    bos_level, choch_level, bos_direction, choch_direction, sweep_type, sweep_direction,
    reason, raw_timeframe
  )
  select
    md5(s.id::text || '-' || coalesce(a.tf->>'timeframe','unknown')),
    s.id,
    s.created_at,
    s.created_at at time zone 'Europe/London',
    (s.created_at at time zone 'Europe/London')::date,
    trim(to_char(s.created_at at time zone 'Europe/London', 'Day')),
    extract(isodow from s.created_at at time zone 'Europe/London')::int,
    extract(hour from s.created_at at time zone 'Europe/London')::int,
    xau_london_session(s.created_at),
    s.price,
    s.mtf_bias,
    s.confidence,
    s.institutional_confidence,
    s.bull_score,
    s.bear_score,
    coalesce(a.tf->>'timeframe','unknown'),
    case coalesce(a.tf->>'timeframe','unknown')
      when 'H4' then 30
      when 'H1' then 25
      when 'M30' then 15
      when 'M15' then 15
      when 'M5' then 10
      when 'M1' then 5
      else 1
    end,
    lower(a.tf->>'bias'),
    nullif(a.tf->>'score','')::int,
    nullif(a.tf->>'confidence','')::int,
    a.tf->'structure'->>'structure',
    a.tf->'structure'->>'event',
    nullif(a.tf->'structure'->>'bos_level','')::numeric,
    nullif(a.tf->'structure'->>'choch_level','')::numeric,
    a.tf->'structure'->>'bos_direction',
    a.tf->'structure'->>'choch_direction',
    a.tf->'sweep'->>'type',
    a.tf->'sweep'->>'direction',
    a.tf->>'reason',
    a.tf
  from xau_smart_money_scans s
  cross join lateral jsonb_array_elements(coalesce(s.raw->'analyses','[]'::jsonb)) as a(tf)
  where s.raw ? 'analyses';

  get diagnostics v_mtf_count = row_count;

  -- -----------------------------
  -- EVENTS: CHOCH changes, BOS changes, MTF flips
  -- -----------------------------
  with base as (
    select
      s.*,
      s.created_at at time zone 'Europe/London' as london_time,
      (s.created_at at time zone 'Europe/London')::date as trade_date,
      trim(to_char(s.created_at at time zone 'Europe/London', 'Day')) as weekday,
      extract(isodow from s.created_at at time zone 'Europe/London')::int as weekday_number,
      extract(hour from s.created_at at time zone 'Europe/London')::int as hour_of_day,
      xau_london_session(s.created_at) as session_name,
      lag(s.m5_choch_level) over (order by s.created_at) as previous_choch_level,
      lag(s.m5_bos_level) over (order by s.created_at) as previous_bos_level,
      lag(s.mtf_bias) over (order by s.created_at) as previous_mtf_bias,
      s.raw->'m5_structure_info'->>'choch_direction' as raw_choch_direction,
      s.raw->'m5_structure_info'->>'bos_direction' as raw_bos_direction,
      (select lower(tf->>'bias') from jsonb_array_elements(coalesce(s.raw->'analyses','[]'::jsonb)) tf where tf->>'timeframe' = 'M1' limit 1) as m1_bias,
      (select lower(tf->>'bias') from jsonb_array_elements(coalesce(s.raw->'analyses','[]'::jsonb)) tf where tf->>'timeframe' = 'M5' limit 1) as m5_bias,
      (select lower(tf->>'bias') from jsonb_array_elements(coalesce(s.raw->'analyses','[]'::jsonb)) tf where tf->>'timeframe' = 'M15' limit 1) as m15_bias,
      (select lower(tf->>'bias') from jsonb_array_elements(coalesce(s.raw->'analyses','[]'::jsonb)) tf where tf->>'timeframe' = 'M30' limit 1) as m30_bias,
      (select lower(tf->>'bias') from jsonb_array_elements(coalesce(s.raw->'analyses','[]'::jsonb)) tf where tf->>'timeframe' = 'H1' limit 1) as h1_bias,
      (select lower(tf->>'bias') from jsonb_array_elements(coalesce(s.raw->'analyses','[]'::jsonb)) tf where tf->>'timeframe' = 'H4' limit 1) as h4_bias
    from xau_smart_money_scans s
  ), mtf_weighted as (
    select
      b.*,
      (
        (case when h4_bias='bullish' then 30 else 0 end) +
        (case when h1_bias='bullish' then 25 else 0 end) +
        (case when m30_bias='bullish' then 15 else 0 end) +
        (case when m15_bias='bullish' then 15 else 0 end) +
        (case when m5_bias='bullish' then 10 else 0 end) +
        (case when m1_bias='bullish' then 5 else 0 end)
      )::numeric as mtf_bull_weight,
      (
        (case when h4_bias='bearish' then 30 else 0 end) +
        (case when h1_bias='bearish' then 25 else 0 end) +
        (case when m30_bias='bearish' then 15 else 0 end) +
        (case when m15_bias='bearish' then 15 else 0 end) +
        (case when m5_bias='bearish' then 10 else 0 end) +
        (case when m1_bias='bearish' then 5 else 0 end)
      )::numeric as mtf_bear_weight,
      (
        (case when coalesce(h4_bias,'neutral')='neutral' then 30 else 0 end) +
        (case when coalesce(h1_bias,'neutral')='neutral' then 25 else 0 end) +
        (case when coalesce(m30_bias,'neutral')='neutral' then 15 else 0 end) +
        (case when coalesce(m15_bias,'neutral')='neutral' then 15 else 0 end) +
        (case when coalesce(m5_bias,'neutral')='neutral' then 10 else 0 end) +
        (case when coalesce(m1_bias,'neutral')='neutral' then 5 else 0 end)
      )::numeric as mtf_neutral_weight
    from base b
  ), base2 as (
    select
      *,
      greatest(mtf_bull_weight, mtf_bear_weight, mtf_neutral_weight) as mtf_alignment_score,
      case
        when mtf_bull_weight = greatest(mtf_bull_weight, mtf_bear_weight, mtf_neutral_weight) then 'bullish'
        when mtf_bear_weight = greatest(mtf_bull_weight, mtf_bear_weight, mtf_neutral_weight) then 'bearish'
        else 'neutral'
      end as mtf_alignment_direction
    from mtf_weighted
  ), event_rows as (
    select
      md5('CHOCH_CHANGE-' || id::text || '-' || created_at::text) as event_key,
      'CHOCH_CHANGE'::text as event_type,
      coalesce(raw_choch_direction,
        case when m5_choch_level > previous_choch_level then 'bullish'
             when m5_choch_level < previous_choch_level then 'bearish'
             else 'unknown' end) as event_direction,
      created_at as event_time,
      london_time, trade_date, weekday, weekday_number, hour_of_day, session_name,
      id as scan_id, price,
      previous_choch_level as previous_level,
      m5_choch_level as current_level,
      m5_choch_level - previous_choch_level as level_delta,
      mtf_bias, confidence, institutional_confidence, bull_score, bear_score,
      m5_choch_level, m5_bos_level,
      raw_choch_direction as choch_direction,
      raw_bos_direction as bos_direction,
      abs(m5_bos_level - m5_choch_level) as choch_to_bos_distance,
      buy_side_liquidity, sell_side_liquidity, liquidity_sweep, sweep_direction, sweep_level,
      target_level, target_reason, invalidation_level, market_state,
      m1_bias, m5_bias, m15_bias, m30_bias, h1_bias, h4_bias,
      mtf_bull_weight, mtf_bear_weight, mtf_neutral_weight, mtf_alignment_score, mtf_alignment_direction,
      raw
    from base2
    where m5_choch_level is not null
      and m5_choch_level is distinct from previous_choch_level

    union all

    select
      md5('BOS_CHANGE-' || id::text || '-' || created_at::text) as event_key,
      'BOS_CHANGE'::text as event_type,
      coalesce(raw_bos_direction,
        case when m5_bos_level > previous_bos_level then 'bullish'
             when m5_bos_level < previous_bos_level then 'bearish'
             else 'unknown' end) as event_direction,
      created_at as event_time,
      london_time, trade_date, weekday, weekday_number, hour_of_day, session_name,
      id as scan_id, price,
      previous_bos_level as previous_level,
      m5_bos_level as current_level,
      m5_bos_level - previous_bos_level as level_delta,
      mtf_bias, confidence, institutional_confidence, bull_score, bear_score,
      m5_choch_level, m5_bos_level,
      raw_choch_direction as choch_direction,
      raw_bos_direction as bos_direction,
      abs(m5_bos_level - m5_choch_level) as choch_to_bos_distance,
      buy_side_liquidity, sell_side_liquidity, liquidity_sweep, sweep_direction, sweep_level,
      target_level, target_reason, invalidation_level, market_state,
      m1_bias, m5_bias, m15_bias, m30_bias, h1_bias, h4_bias,
      mtf_bull_weight, mtf_bear_weight, mtf_neutral_weight, mtf_alignment_score, mtf_alignment_direction,
      raw
    from base2
    where m5_bos_level is not null
      and m5_bos_level is distinct from previous_bos_level

    union all

    select
      md5('MTF_FLIP-' || id::text || '-' || created_at::text) as event_key,
      'MTF_FLIP'::text as event_type,
      coalesce(mtf_bias,'neutral') as event_direction,
      created_at as event_time,
      london_time, trade_date, weekday, weekday_number, hour_of_day, session_name,
      id as scan_id, price,
      null::numeric as previous_level,
      null::numeric as current_level,
      null::numeric as level_delta,
      mtf_bias, confidence, institutional_confidence, bull_score, bear_score,
      m5_choch_level, m5_bos_level,
      raw_choch_direction as choch_direction,
      raw_bos_direction as bos_direction,
      abs(m5_bos_level - m5_choch_level) as choch_to_bos_distance,
      buy_side_liquidity, sell_side_liquidity, liquidity_sweep, sweep_direction, sweep_level,
      target_level, target_reason, invalidation_level, market_state,
      m1_bias, m5_bias, m15_bias, m30_bias, h1_bias, h4_bias,
      mtf_bull_weight, mtf_bear_weight, mtf_neutral_weight, mtf_alignment_score, mtf_alignment_direction,
      raw
    from base2
    where mtf_bias is not null
      and mtf_bias is distinct from previous_mtf_bias
  ), with_next as (
    select
      e.*,
      lead(event_time) over (partition by event_type order by event_time) as next_event_time
    from event_rows e
  ), outcomes as (
    select
      e.*,
      max(s.price) as highest_price_until_next,
      min(s.price) as lowest_price_until_next
    from with_next e
    left join xau_smart_money_scans s
      on s.created_at >= e.event_time
      and (e.next_event_time is null or s.created_at < e.next_event_time)
    group by
      e.event_key, e.event_type, e.event_direction, e.event_time,
      e.london_time, e.trade_date, e.weekday, e.weekday_number, e.hour_of_day, e.session_name,
      e.scan_id, e.price, e.previous_level, e.current_level, e.level_delta,
      e.mtf_bias, e.confidence, e.institutional_confidence, e.bull_score, e.bear_score,
      e.m5_choch_level, e.m5_bos_level, e.choch_direction, e.bos_direction, e.choch_to_bos_distance,
      e.buy_side_liquidity, e.sell_side_liquidity, e.liquidity_sweep, e.sweep_direction, e.sweep_level,
      e.target_level, e.target_reason, e.invalidation_level, e.market_state,
      e.m1_bias, e.m5_bias, e.m15_bias, e.m30_bias, e.h1_bias, e.h4_bias,
      e.mtf_bull_weight, e.mtf_bear_weight, e.mtf_neutral_weight, e.mtf_alignment_score, e.mtf_alignment_direction,
      e.raw, e.next_event_time
  )
  insert into xau_intelligence_events (
    event_key, event_type, event_direction, event_time, london_time, trade_date, weekday, weekday_number,
    hour_of_day, session_name, scan_id, price, previous_level, current_level, level_delta,
    mtf_bias, confidence, institutional_confidence, bull_score, bear_score,
    m5_choch_level, m5_bos_level, choch_direction, bos_direction, choch_to_bos_distance,
    buy_side_liquidity, sell_side_liquidity, liquidity_sweep, sweep_direction, sweep_level,
    target_level, target_reason, invalidation_level, market_state,
    m1_bias, m5_bias, m15_bias, m30_bias, h1_bias, h4_bias,
    mtf_bull_weight, mtf_bear_weight, mtf_neutral_weight, mtf_alignment_score, mtf_alignment_direction,
    next_event_time, minutes_until_next_event, highest_price_until_next, lowest_price_until_next,
    max_move_up, max_move_down, move_with_direction, move_against_direction, raw
  )
  select
    event_key, event_type, event_direction, event_time, london_time, trade_date, weekday, weekday_number,
    hour_of_day, session_name, scan_id, price, previous_level, current_level, level_delta,
    mtf_bias, confidence, institutional_confidence, bull_score, bear_score,
    m5_choch_level, m5_bos_level, choch_direction, bos_direction, choch_to_bos_distance,
    buy_side_liquidity, sell_side_liquidity, liquidity_sweep, sweep_direction, sweep_level,
    target_level, target_reason, invalidation_level, market_state,
    m1_bias, m5_bias, m15_bias, m30_bias, h1_bias, h4_bias,
    mtf_bull_weight, mtf_bear_weight, mtf_neutral_weight, mtf_alignment_score, mtf_alignment_direction,
    next_event_time,
    case when next_event_time is not null then extract(epoch from (next_event_time - event_time))/60 else null end,
    highest_price_until_next,
    lowest_price_until_next,
    highest_price_until_next - price,
    price - lowest_price_until_next,
    case
      when event_direction = 'bullish' then highest_price_until_next - price
      when event_direction = 'bearish' then price - lowest_price_until_next
      else null
    end,
    case
      when event_direction = 'bullish' then price - lowest_price_until_next
      when event_direction = 'bearish' then highest_price_until_next - price
      else null
    end,
    raw
  from outcomes;

  get diagnostics v_event_count = row_count;

  -- -----------------------------
  -- STRUCTURE SEQUENCES
  -- -----------------------------
  with ordered as (
    select
      e.*,
      case when lag(event_direction) over (partition by event_type order by event_time) is distinct from event_direction then 1 else 0 end as new_seq_flag
    from xau_intelligence_events e
    where event_type in ('CHOCH_CHANGE','BOS_CHANGE')
  ), numbered as (
    select
      *,
      sum(new_seq_flag) over (partition by event_type order by event_time rows unbounded preceding) as seq_no
    from ordered
  ), grouped as (
    select
      event_type,
      event_direction,
      seq_no,
      min(event_time) as start_time,
      max(event_time) as end_time,
      min(london_time) as start_london_time,
      max(london_time) as end_london_time,
      min(trade_date) as start_trade_date,
      max(trade_date) as end_trade_date,
      (array_agg(weekday order by event_time))[1] as start_weekday,
      (array_agg(session_name order by event_time))[1] as start_session,
      count(*)::int as changes_before_reversal,
      (array_agg(price order by event_time))[1] as start_price,
      (array_agg(price order by event_time desc))[1] as end_price,
      avg(confidence) as avg_confidence,
      avg(institutional_confidence) as avg_institutional_confidence,
      avg(bull_score) as avg_bull_score,
      avg(bear_score) as avg_bear_score,
      avg(mtf_alignment_score) as avg_mtf_alignment_score
    from numbered
    group by event_type, event_direction, seq_no
  ), final as (
    select
      g.*,
      lead(start_time) over (partition by event_type order by start_time) as reversal_event_time,
      lead(event_direction) over (partition by event_type order by start_time) as reversal_direction
    from grouped g
  )
  insert into xau_intelligence_structure_sequences (
    sequence_key, event_type, sequence_direction, sequence_number, start_time, end_time,
    start_london_time, end_london_time, start_trade_date, end_trade_date, start_weekday,
    start_session, changes_before_reversal, minutes_duration, start_price, end_price,
    price_change, avg_confidence, avg_institutional_confidence, avg_bull_score, avg_bear_score,
    avg_mtf_alignment_score, reversal_event_time, reversal_direction
  )
  select
    md5(event_type || '-' || seq_no::text || '-' || start_time::text),
    event_type,
    event_direction,
    seq_no,
    start_time,
    end_time,
    start_london_time,
    end_london_time,
    start_trade_date,
    end_trade_date,
    start_weekday,
    start_session,
    changes_before_reversal,
    extract(epoch from (end_time - start_time))/60,
    start_price,
    end_price,
    end_price - start_price,
    round(avg_confidence,2),
    round(avg_institutional_confidence,2),
    round(avg_bull_score,2),
    round(avg_bear_score,2),
    round(avg_mtf_alignment_score,2),
    reversal_event_time,
    reversal_direction
  from final;

  get diagnostics v_sequence_count = row_count;

  -- -----------------------------
  -- ZONE INTELLIGENCE
  -- -----------------------------
  insert into xau_intelligence_zones (
    zone_key, scan_id, seen_time, london_time, trade_date, weekday, weekday_number,
    hour_of_day, session_name, zone_type, low, high, mid, score, reactions,
    successful_reactions, failed_breaks, max_favourable_move, timeframe, status,
    distance_from_price, freshness_score, displacement_score, mtf_alignment_score,
    historical_score, sweep_link, reason, performance, zone_fingerprint
  )
  select
    md5(z.id::text || '-' || z.created_at::text),
    z.scan_id,
    z.created_at,
    z.created_at at time zone 'Europe/London',
    (z.created_at at time zone 'Europe/London')::date,
    trim(to_char(z.created_at at time zone 'Europe/London', 'Day')),
    extract(isodow from z.created_at at time zone 'Europe/London')::int,
    extract(hour from z.created_at at time zone 'Europe/London')::int,
    xau_london_session(z.created_at),
    z.type,
    z.low,
    z.high,
    (z.low + z.high) / 2,
    z.score,
    z.reactions,
    z.successful_reactions,
    z.failed_breaks,
    z.max_favourable_move,
    z.timeframe,
    z.status,
    z.distance_from_price,
    z.freshness_score,
    z.displacement_score,
    z.mtf_alignment_score,
    z.historical_score,
    z.sweep_link,
    z.reason,
    z.performance,
    z.zone_fingerprint
  from xau_smart_money_zones z;

  get diagnostics v_zone_count = row_count;

  -- -----------------------------
  -- SUMMARIES
  -- -----------------------------
  insert into xau_intelligence_daily (
    trade_date, total_events, choch_events, bos_events, mtf_flips, bullish_events, bearish_events,
    avg_confidence, avg_institutional_confidence, avg_bull_score, avg_bear_score,
    avg_mtf_alignment_score, avg_choch_to_bos_distance, strongest_bias
  )
  select
    trade_date,
    count(*)::int,
    count(*) filter (where event_type='CHOCH_CHANGE')::int,
    count(*) filter (where event_type='BOS_CHANGE')::int,
    count(*) filter (where event_type='MTF_FLIP')::int,
    count(*) filter (where event_direction='bullish')::int,
    count(*) filter (where event_direction='bearish')::int,
    round(avg(confidence),2),
    round(avg(institutional_confidence),2),
    round(avg(bull_score),2),
    round(avg(bear_score),2),
    round(avg(mtf_alignment_score),2),
    round(avg(choch_to_bos_distance),2),
    case
      when count(*) filter (where event_direction='bullish') > count(*) filter (where event_direction='bearish') then 'bullish'
      when count(*) filter (where event_direction='bearish') > count(*) filter (where event_direction='bullish') then 'bearish'
      else 'neutral/mixed'
    end
  from xau_intelligence_events
  group by trade_date;

  insert into xau_intelligence_weekday (
    weekday_number, weekday, total_events, choch_events, bos_events, mtf_flips, bullish_events, bearish_events,
    avg_confidence, avg_institutional_confidence, avg_bull_score, avg_bear_score,
    avg_mtf_alignment_score, avg_choch_to_bos_distance, sample_warning
  )
  select
    weekday_number,
    min(weekday),
    count(*)::int,
    count(*) filter (where event_type='CHOCH_CHANGE')::int,
    count(*) filter (where event_type='BOS_CHANGE')::int,
    count(*) filter (where event_type='MTF_FLIP')::int,
    count(*) filter (where event_direction='bullish')::int,
    count(*) filter (where event_direction='bearish')::int,
    round(avg(confidence),2),
    round(avg(institutional_confidence),2),
    round(avg(bull_score),2),
    round(avg(bear_score),2),
    round(avg(mtf_alignment_score),2),
    round(avg(choch_to_bos_distance),2),
    case when count(*) < 30 then 'LOW SAMPLE - do not trust strongly yet' else 'OK sample' end
  from xau_intelligence_events
  group by weekday_number;

  insert into xau_intelligence_hourly (
    hour_of_day, total_events, choch_events, bos_events, mtf_flips, bullish_events, bearish_events,
    avg_confidence, avg_institutional_confidence, avg_bull_score, avg_bear_score,
    avg_mtf_alignment_score, avg_choch_to_bos_distance, sample_warning
  )
  select
    hour_of_day,
    count(*)::int,
    count(*) filter (where event_type='CHOCH_CHANGE')::int,
    count(*) filter (where event_type='BOS_CHANGE')::int,
    count(*) filter (where event_type='MTF_FLIP')::int,
    count(*) filter (where event_direction='bullish')::int,
    count(*) filter (where event_direction='bearish')::int,
    round(avg(confidence),2),
    round(avg(institutional_confidence),2),
    round(avg(bull_score),2),
    round(avg(bear_score),2),
    round(avg(mtf_alignment_score),2),
    round(avg(choch_to_bos_distance),2),
    case when count(*) < 20 then 'LOW SAMPLE - do not trust strongly yet' else 'OK sample' end
  from xau_intelligence_events
  group by hour_of_day;

  insert into xau_intelligence_sessions (
    session_name, total_events, choch_events, bos_events, mtf_flips, bullish_events, bearish_events,
    avg_confidence, avg_institutional_confidence, avg_bull_score, avg_bear_score,
    avg_mtf_alignment_score, avg_choch_to_bos_distance, sample_warning
  )
  select
    session_name,
    count(*)::int,
    count(*) filter (where event_type='CHOCH_CHANGE')::int,
    count(*) filter (where event_type='BOS_CHANGE')::int,
    count(*) filter (where event_type='MTF_FLIP')::int,
    count(*) filter (where event_direction='bullish')::int,
    count(*) filter (where event_direction='bearish')::int,
    round(avg(confidence),2),
    round(avg(institutional_confidence),2),
    round(avg(bull_score),2),
    round(avg(bear_score),2),
    round(avg(mtf_alignment_score),2),
    round(avg(choch_to_bos_distance),2),
    case when count(*) < 30 then 'LOW SAMPLE - do not trust strongly yet' else 'OK sample' end
  from xau_intelligence_events
  group by session_name;

  insert into xau_intelligence_mtf_authority (
    timeframe, timeframe_weight, samples, bullish_samples, bearish_samples, neutral_samples,
    avg_timeframe_confidence, avg_overall_confidence, structure_events, sweep_events,
    agrees_with_overall_count, agrees_with_overall_pct, sample_warning
  )
  select
    timeframe,
    max(timeframe_weight),
    count(*)::int,
    count(*) filter (where timeframe_bias='bullish')::int,
    count(*) filter (where timeframe_bias='bearish')::int,
    count(*) filter (where coalesce(timeframe_bias,'neutral')='neutral')::int,
    round(avg(timeframe_confidence),2),
    round(avg(overall_institutional_confidence),2),
    count(*) filter (where structure_event is not null and structure_event <> 'none')::int,
    count(*) filter (where sweep_type is not null and sweep_type <> 'none')::int,
    count(*) filter (where timeframe_bias = overall_mtf_bias)::int,
    round((count(*) filter (where timeframe_bias = overall_mtf_bias)::numeric / nullif(count(*),0)) * 100, 2),
    case when count(*) < 100 then 'LOW SAMPLE - keep collecting' else 'OK sample' end
  from xau_intelligence_mtf_snapshots
  group by timeframe;

  insert into xau_intelligence_refresh_log (
    scan_count, event_count, mtf_snapshot_count, zone_count, sequence_count, note
  ) values (
    v_scan_count, v_event_count, v_mtf_count, v_zone_count, v_sequence_count,
    'XAU intelligence refresh completed. V1 mines CHOCH, BOS, MTF, sessions, weekdays, hours and structure sequences from scanner Supabase history.'
  );
end;
$$;

-- =========================================================
-- 8) RUN THE FIRST REFRESH NOW
-- =========================================================
select refresh_xau_intelligence();

-- =========================================================
-- 9) QUICK CHECKS - run after refresh
-- =========================================================
select * from xau_intelligence_refresh_log order by refreshed_at desc limit 1;
select event_type, count(*) from xau_intelligence_events group by event_type order by event_type;
select * from xau_intelligence_sessions order by total_events desc;
select * from xau_intelligence_weekday order by weekday_number;
select * from xau_intelligence_mtf_authority order by timeframe_weight desc;
select * from xau_intelligence_structure_sequences order by start_time desc limit 20;
