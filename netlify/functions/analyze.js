const { json, sb, safe, round, avg, pct, groupBy, sampleWarning } = require('./_shared');
function count(rows, fn) { return (rows || []).filter(fn).length; }
function dirCounts(rows) {
  return {
    bullish: count(rows, r => String(r.event_direction||'').toLowerCase().includes('bull')),
    bearish: count(rows, r => String(r.event_direction||'').toLowerCase().includes('bear')),
    neutral: count(rows, r => String(r.event_direction||'').toLowerCase().includes('neutral')),
  };
}
function eventSummary(rows) {
  const total = rows.length;
  const dc = dirCounts(rows);
  return {
    total,
    choch: count(rows, r => r.event_type === 'CHOCH_CHANGE'),
    bos: count(rows, r => r.event_type === 'BOS_CHANGE'),
    mtfFlips: count(rows, r => r.event_type === 'MTF_FLIP'),
    bullish: dc.bullish,
    bearish: dc.bearish,
    neutral: dc.neutral,
    avgConfidence: round(avg(rows.map(r => r.institutional_confidence ?? r.confidence)), 1),
    avgBullScore: round(avg(rows.map(r => r.bull_score)), 1),
    avgBearScore: round(avg(rows.map(r => r.bear_score)), 1),
    avgMtfAlignment: round(avg(rows.map(r => r.mtf_alignment_score)), 1),
    avgChochBosDistance: round(avg(rows.map(r => Math.abs(Number(r.choch_to_bos_distance))).filter(Number.isFinite)), 2),
    avgMoveWithDirection: round(avg(rows.map(r => r.move_with_direction)), 2),
    avgMoveAgainstDirection: round(avg(rows.map(r => r.move_against_direction)), 2),
    direction: dc.bullish > dc.bearish ? 'bullish' : dc.bearish > dc.bullish ? 'bearish' : 'neutral',
    sampleWarning: sampleWarning(total)
  };
}
function grouped(rows, keyFn) {
  return [...groupBy(rows, keyFn).entries()].map(([key, list]) => ({ key, ...eventSummary(list) })).sort((a,b)=>b.total-a.total);
}
function buildInsights({events, daily, weekday, hourly, sessions, mtf, sequences, zones}) {
  const insights = [];
  const latestDaily = daily?.[0];
  const topMtf = [...(mtf||[])].sort((a,b)=> (Number(b.agrees_with_overall_pct||0) + Number(b.timeframe_weight||0)) - (Number(a.agrees_with_overall_pct||0) + Number(a.timeframe_weight||0)))[0];
  const topSession = [...(sessions||[])].sort((a,b)=>Number(b.total_events||0)-Number(a.total_events||0))[0];
  const strongestWeekday = [...(weekday||[])].sort((a,b)=>Number(b.avg_institutional_confidence||0)-Number(a.avg_institutional_confidence||0))[0];
  const bosSeq = (sequences||[]).filter(s => s.event_type === 'BOS_CHANGE');
  const chochSeq = (sequences||[]).filter(s => s.event_type === 'CHOCH_CHANGE');
  const avgBosRun = round(avg(bosSeq.map(s => s.changes_before_reversal)),1);
  const avgChochRun = round(avg(chochSeq.map(s => s.changes_before_reversal)),1);
  if (latestDaily) insights.push({ title:'Today / latest daily read', text:`Latest stored day is ${latestDaily.trade_date}. Dominant bias reads ${latestDaily.strongest_bias || 'unknown'} with ${latestDaily.total_events || 0} structure events and average confidence ${round(latestDaily.avg_institutional_confidence ?? latestDaily.avg_confidence,1) ?? '—'}.` });
  if (topMtf) insights.push({ title:'Which timeframe to listen to', text:`${topMtf.timeframe} currently ranks strongest in the stored MTF authority table. Weight ${topMtf.timeframe_weight}, samples ${topMtf.samples}, agreement with overall bias ${round(topMtf.agrees_with_overall_pct,1) ?? '—'}%.` });
  if (topSession) insights.push({ title:'Session personality', text:`${topSession.session_name} has the highest stored activity with ${topSession.total_events} events. Average confidence is ${round(topSession.avg_institutional_confidence ?? topSession.avg_confidence,1) ?? '—'}.` });
  if (strongestWeekday) insights.push({ title:'Weekday watch', text:`${strongestWeekday.weekday} currently shows the strongest average institutional confidence at ${round(strongestWeekday.avg_institutional_confidence,1) ?? '—'} across ${strongestWeekday.total_events} events.` });
  if (avgBosRun != null) insights.push({ title:'BOS before reversal', text:`Average BOS sequence length before the next reversal/flip is ${avgBosRun} changes in the current mined history. Treat this as sequence intelligence, not a direct entry signal.` });
  if (avgChochRun != null) insights.push({ title:'CHOCH before reversal', text:`Average CHOCH sequence length before flip is ${avgChochRun} changes. This helps identify when repeated CHOCHs may be exhausting.` });
  const highConf = events.filter(e => Number(e.institutional_confidence ?? e.confidence) >= 85);
  if (highConf.length) insights.push({ title:'Institutional confidence', text:`There are ${highConf.length} events with 85+ confidence. Use the Confidence page to see whether those events cluster around London/New York, MTF agreement, BOS or CHOCH.` });
  const zoneCount = zones.length;
  if (zoneCount) insights.push({ title:'Supply / demand memory', text:`${zoneCount} zone intelligence rows are stored. This lets the dashboard separate demand/supply behaviour by session, weekday and distance from price.` });
  return insights.slice(0,8);
}
function latestDirectionBrief(events, mtf, zones) {
  const recent = events.slice(0,80);
  const s = eventSummary(recent);
  const topMtf = [...(mtf||[])].sort((a,b)=>Number(b.timeframe_weight||0)-Number(a.timeframe_weight||0))[0];
  const last = events[0] || {};
  const buyLiquidity = Number(last.buy_side_liquidity), sellLiquidity = Number(last.sell_side_liquidity), price = Number(last.price);
  let liquidityTarget = 'Unknown';
  if (Number.isFinite(price) && Number.isFinite(buyLiquidity) && Number.isFinite(sellLiquidity)) {
    liquidityTarget = Math.abs(buyLiquidity - price) < Math.abs(price - sellLiquidity) ? 'Buy-side liquidity is closer' : 'Sell-side liquidity is closer';
  }
  return {
    direction: s.direction,
    recentEvents: s.total,
    avgConfidence: s.avgConfidence,
    avgBullScore: s.avgBullScore,
    avgBearScore: s.avgBearScore,
    strongestTimeframe: topMtf?.timeframe || 'Unknown',
    liquidityTarget,
    note: s.total < 30 ? 'Small recent sample — wait for more confirmation.' : 'Recent sample is large enough for a useful read.'
  };
}
exports.handler = async function(event) {
  try {
    const q = event.queryStringParameters || {};
    const limit = Math.min(Number(q.limit || 2500), 8000);
    const events = await safe(`xau_intelligence_events?select=*&order=event_time.desc&limit=${limit}`);
    const daily = await safe('xau_intelligence_daily?select=*&order=trade_date.desc&limit=90');
    const weekday = await safe('xau_intelligence_weekday?select=*&order=weekday_number.asc');
    const hourly = await safe('xau_intelligence_hourly?select=*&order=hour_of_day.asc');
    const sessions = await safe('xau_intelligence_sessions?select=*&order=total_events.desc');
    const mtf = await safe('xau_intelligence_mtf_authority?select=*&order=timeframe_weight.desc');
    const sequences = await safe('xau_intelligence_structure_sequences?select=*&order=start_time.desc&limit=1000');
    const zones = await safe('xau_intelligence_zones?select=*&order=seen_time.desc&limit=1000');
    const refresh = await safe('xau_intelligence_refresh_log?select=*&order=refreshed_at.desc&limit=3');
    const mtfSnaps = await safe('xau_intelligence_mtf_snapshots?select=*&order=scan_time.desc&limit=500');
    const filteredEvents = q.type && q.type !== 'all' ? events.filter(e => e.event_type === q.type) : events;
    return json(200, {
      ok:true,
      generated_at:new Date().toISOString(),
      refresh: refresh[0] || null,
      overview: eventSummary(filteredEvents),
      directionBrief: latestDirectionBrief(events, mtf, zones),
      insights: buildInsights({events, daily, weekday, hourly, sessions, mtf, sequences, zones}),
      daily,
      weekday,
      hourly,
      sessions,
      mtf,
      sequences,
      zones,
      events: filteredEvents.slice(0,250),
      mtf_snapshots: mtfSnaps.slice(0,250),
      by_event_type: grouped(filteredEvents, r => r.event_type),
      by_direction: grouped(filteredEvents, r => r.event_direction || 'unknown'),
      by_session: grouped(filteredEvents, r => r.session_name || 'Unknown'),
      by_weekday: grouped(filteredEvents, r => r.weekday || 'Unknown'),
      by_hour: grouped(filteredEvents, r => String(r.hour_of_day).padStart(2,'0') + ':00'),
      by_confidence: grouped(filteredEvents, r => {
        const n = Number(r.institutional_confidence ?? r.confidence);
        if (!Number.isFinite(n)) return 'Unknown';
        if (n >= 90) return '90+';
        if (n >= 85) return '85-89';
        if (n >= 80) return '80-84';
        if (n >= 70) return '70-79';
        if (n >= 60) return '60-69';
        return '<60';
      })
    });
  } catch (err) {
    return json(500, { ok:false, error: err.message });
  }
};
