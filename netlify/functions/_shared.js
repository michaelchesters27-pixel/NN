function json(statusCode, body) {
  return {
    statusCode,
    headers: { 'Content-Type': 'application/json', 'Cache-Control': 'no-store' },
    body: JSON.stringify(body),
  };
}
function env() {
  const url = (process.env.SUPABASE_URL || process.env.VITE_SUPABASE_URL || '').replace(/\/$/, '');
  const key = process.env.SUPABASE_SERVICE_ROLE_KEY || process.env.SUPABASE_SERVICE_KEY || process.env.SUPABASE_ANON_KEY || '';
  if (!url) throw new Error('Missing SUPABASE_URL');
  if (!key) throw new Error('Missing SUPABASE_SERVICE_ROLE_KEY');
  return { url, key };
}
async function sb(path, { method = 'GET', body, headers = {} } = {}) {
  const { url, key } = env();
  const res = await fetch(`${url}/rest/v1/${path}`, {
    method,
    headers: { apikey: key, Authorization: `Bearer ${key}`, 'Content-Type': 'application/json', ...headers },
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  const text = await res.text();
  let data = null;
  if (text) { try { data = JSON.parse(text); } catch { data = text; } }
  if (!res.ok) throw new Error(data?.message || data?.error || text || `Supabase ${res.status}`);
  return data;
}
async function rpc(name, args = {}) {
  return sb(`rpc/${name}`, { method: 'POST', body: args });
}
async function safe(path, fallback = []) {
  try { return await sb(path); } catch (e) { return fallback; }
}
function requireAdmin(event) {
  const expected = process.env.INTELLIGENCE_ADMIN_PASSWORD || process.env.ADMIN_ACCESS_PASSWORD || '';
  if (!expected) return true;
  const supplied = event.headers['x-intel-password'] || event.headers['x-admin-password'] || '';
  if (supplied !== expected) throw new Error('Admin password required.');
  return true;
}
const num = v => { const n = Number(v); return Number.isFinite(n) ? n : null; };
const round = (v, p = 2) => { const n = Number(v); if (!Number.isFinite(n)) return null; const x = 10 ** p; return Math.round(n * x) / x; };
const avg = arr => { const xs = arr.map(num).filter(v => v !== null); return xs.length ? xs.reduce((a,b)=>a+b,0)/xs.length : null; };
const pct = (part,total) => total ? round((part/total)*100,1) : 0;
function londonDateParts(iso) {
  const d = new Date(iso);
  const fmt = new Intl.DateTimeFormat('en-GB', { timeZone: 'Europe/London', weekday: 'long', year:'numeric', month:'2-digit', day:'2-digit', hour:'2-digit', minute:'2-digit', hour12:false });
  const parts = Object.fromEntries(fmt.formatToParts(d).map(p => [p.type, p.value]));
  return { weekday: parts.weekday, date: `${parts.year}-${parts.month}-${parts.day}`, hour: Number(parts.hour), minute: Number(parts.minute) };
}
function groupBy(rows, fn) {
  const m = new Map();
  for (const r of rows || []) {
    const k = fn(r) || 'Unknown';
    if (!m.has(k)) m.set(k, []);
    m.get(k).push(r);
  }
  return m;
}
function directionClass(s) {
  const x = String(s || '').toLowerCase();
  if (x.includes('bull')) return 'bullish';
  if (x.includes('bear')) return 'bearish';
  if (x.includes('neutral')) return 'neutral';
  return 'unknown';
}
function sampleWarning(n) {
  if (n < 10) return 'Very small sample — treat as weak';
  if (n < 30) return 'Small sample — watch but do not trust fully';
  return 'Usable sample';
}
module.exports = { json, sb, rpc, safe, requireAdmin, num, round, avg, pct, londonDateParts, groupBy, directionClass, sampleWarning };
