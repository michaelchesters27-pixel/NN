const { json, rpc, sb, requireAdmin } = require('./_shared');
exports.handler = async function(event) {
  try {
    requireAdmin(event);
    await rpc('refresh_xau_intelligence', {});
    const log = await sb('xau_intelligence_refresh_log?select=*&order=refreshed_at.desc&limit=1');
    return json(200, { ok:true, refreshed:true, latest: log?.[0] || null });
  } catch (err) {
    return json(500, { ok:false, error: err.message });
  }
};
