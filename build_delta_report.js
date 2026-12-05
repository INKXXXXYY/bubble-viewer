// Build a "what's new since last mail" report, with a few messages of context.
// usage: node build_delta_report.js <dataJson> <stateJson> <outHtml> [context=6]
// Prints: NEW=<n> per room and TOTAL=<n>. Updates stateJson so the next run starts here.
const fs = require('fs');

const [dataPath, statePath, outHtml, ctxArg] = process.argv.slice(2);
const CONTEXT = Number(ctxArg || 6);
const data = JSON.parse(fs.readFileSync(dataPath, 'utf8').replace(/^\uFEFF/, ''));
let state = {};
try { state = JSON.parse(fs.readFileSync(statePath, 'utf8').replace(/^\uFEFF/, '')); } catch (e) { state = {}; }

const esc = (s) => String(s == null ? '' : s).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
const keyOf = (m) => String(m.time || '') + '|' + String(m.orig || '');

const parts = [];
parts.push('<html><body style="font-family:-apple-system,Segoe UI,sans-serif;font-size:14px;line-height:1.6;color:#222;max-width:820px">');
parts.push('<h2 style="margin:0 0 4px">bubble 新消息</h2>');
parts.push('<p style="color:#888;margin:0 0 16px">' + new Date().toLocaleString('zh-CN', { hour12: false }) + '</p>');

let totalNew = 0;
for (const room of data.rooms) {
  const msgs = room.messages;
  // find where the last mailed message sits
  const lastKey = state[room.id];
  let lastIdx = -1;
  if (lastKey) {
    for (let i = msgs.length - 1; i >= 0; i--) { if (keyOf(msgs[i]) === lastKey) { lastIdx = i; break; } }
  }
  // collect indices that are new (after lastIdx). If the anchor vanished, fall back to the tail.
  const startIdx = lastIdx >= 0 ? lastIdx + 1 : Math.max(0, msgs.length - 12);
  const fresh = [];
  for (let i = startIdx; i < msgs.length; i++) { if (!msgs[i].divider) fresh.push(i); }
  if (!fresh.length) { console.log(room.name + ': 0 new'); continue; }
  totalNew += fresh.length;

  // a little context before the first new message
  const ctxFrom = Math.max(0, startIdx - CONTEXT);
  parts.push('<h3 style="margin:24px 0 8px;border-bottom:1px solid #eee;padding-bottom:5px">' + esc(room.name) + ' · 新 ' + fresh.length + ' 条</h3>');

  let day = '';
  for (let i = ctxFrom; i < msgs.length; i++) {
    const m = msgs[i];
    if (m.divider) { day = String(m.orig || '').replace(/===/g, '').trim(); continue; }
    const isNew = i >= startIdx;
    const orig = String(m.orig || '');
    let zh = m.zh || '';
    let quote = '', body = orig;
    if (orig.startsWith('[引用]')) {
      const seg = orig.slice(4).trim().split(' → ');
      quote = seg[0] || '';
      body = seg.length > 1 ? seg.slice(1).join(' → ') : '';
    }
    const dim = isNew ? '' : 'opacity:.45';
    parts.push('<div style="margin:6px 0;' + dim + '">');
    if (day && isNew) { parts.push('<div style="color:#bbb;font-size:11px">' + esc(day) + '</div>'); day = ''; }
    if (m.time) parts.push('<span style="color:#aaa;font-size:12px">' + esc(m.time) + '</span> ');
    if (quote) parts.push('<div style="border-left:3px solid #dde3ec;background:#f7f8fa;padding:4px 8px;color:#7a8494;font-size:13px;margin:2px 0 4px">' + esc(quote) + '</div>');
    if (body) parts.push('<div>' + esc(body) + '</div>');
    parts.push(zh ? '<div style="color:#2b6cb0">' + esc(zh) + '</div>' : '<div style="color:#c53030;font-size:12px">（未翻译）</div>');
    parts.push('</div>');
  }
  // remember the newest real message of this room
  const newest = msgs[msgs.length - 1];
  if (newest && !newest.divider) { state[room.id] = keyOf(newest); }
  console.log(room.name + ': ' + fresh.length + ' new');
}

parts.push('</body></html>');
fs.writeFileSync(outHtml, parts.join('\n'), 'utf8');
if (process.argv.includes('commit')) { fs.writeFileSync(statePath, JSON.stringify(state, null, 1), 'utf8'); }
console.log('TOTAL=' + totalNew);
