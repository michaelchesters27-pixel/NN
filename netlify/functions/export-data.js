const { json, sb, requireAdmin } = require('./_shared');
const allowed = new Set([
  'xau_intelligence_events','xau_intelligence_daily','xau_intelligence_hourly','xau_intelligence_weekday','xau_intelligence_sessions','xau_intelligence_mtf_authority','xau_intelligence_structure_sequences','xau_intelligence_zones','xau_intelligence_mtf_snapshots','xau_intelligence_refresh_log'
]);
exports.handler = async function(event) {
  try {
    requireAdmin(event);
    const q = event.queryStringParameters || {};
    const table = q.table || 'xau_intelligence_events';
    if (!allowed.has(table)) throw new Error('Table not allowed for export.');
    const limit = Math.min(Number(q.limit || 10000), 50000);
    const order = q.order || (table.includes('events') ? 'event_time.desc' : table.includes('zones') ? 'seen_time.desc' : table.includes('daily') ? 'trade_date.desc' : 'last_refreshed_at.desc');
    const rows = await sb(`${table}?select=*&order=${encodeURIComponent(order)}&limit=${limit}`);
    return json(200, { ok:true, table, count: rows.length, rows });
  } catch (err) {
    return json(500, { ok:false, error: err.message });
  }
};
