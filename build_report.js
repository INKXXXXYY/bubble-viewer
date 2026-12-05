// Build the HTML mail body from the published data.json (it already carries the
// model-filled translations, so the mail matches what the web page shows).
// usage: node build_report.js <dataJsonPath> <outHtml>
const fs = require('fs');

const dataPath = process.argv[2];
const out = process.argv[3];
const days = Number(process.argv[4] || 0);
const data = JSON.parse(fs.readFileSync(dataPath, 'utf8').replace(/^\uFEFF/, ''));

const esc = (s) => String(s == null ? '' : s).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
const parts = [];
parts.push('<html><body style="font-family:-apple-system,Segoe UI,sans-serif;font-size:14px;line-height:1.6;color:#222;max-width:820px">');
parts.push('<h2 style="margin:0 0 4px">bubble 同步报告</h2>');
parts.push('<p style="color:#888;margin:0 0 16px">' + new Date().toLocaleString('zh-CN', { hour12: false }) + '</p>');

const cutoff = days > 0 ? (() => { const d = new Date(); d.setHours(0,0,0,0); d.setDate(d.getDate() - (days - 1)); return d; })() : null;
function dayOf(text) {
  const m = String(text).match(/(\d{4})年(\d{1,2})月(\d{1,2})日/);
  if (!m) return null;
  return new Date(Number(m[1]), Number(m[2]) - 1, Number(m[3]));
}
for (const room of data.rooms) {
  parts.push('<h3 style="margin:24px 0 8px;border-bottom:1px solid #eee;padding-bottom:5px">' + esc(room.name) + ' · ' + room.messages.length + ' 条</h3>');
  let day = '';
  let skipDay = false;
  for (const m of room.messages) {
    if (m.divider) { day = String(m.orig || '').replace(/===/g, '').trim(); const dd = dayOf(day); skipDay = !!(cutoff && dd && dd < cutoff); if (skipDay) continue; parts.push('<div style="color:#999;font-size:12px;margin:12px 0 4px">' + esc(day) + '</div>'); continue; }
    if (skipDay) continue;
    const orig = String(m.orig || '');
    let zh = m.zh || '';
    let body = orig;
    let quote = '';
    if (orig.startsWith('[引用]')) {
      const rest = orig.slice(4).trim();
      const seg = rest.split(' → ');
      quote = seg[0] || '';
      body = seg.length > 1 ? seg.slice(1).join(' → ') : '';
    }
    parts.push('<div style="margin:6px 0">');
    if (m.time) parts.push('<span style="color:#aaa;font-size:12px">' + esc(m.time) + '</span> ');
    if (quote) parts.push('<div style="border-left:3px solid #dde3ec;background:#f7f8fa;padding:4px 8px;color:#7a8494;font-size:13px;margin:2px 0 4px">' + esc(quote) + '</div>');
    if (body) parts.push('<div>' + esc(body) + '</div>');
    parts.push(zh ? '<div style="color:#2b6cb0">' + esc(zh) + '</div>' : '<div style="color:#c53030;font-size:12px">（未翻译）</div>');
    parts.push('</div>');
  }
}
parts.push('</body></html>');
fs.writeFileSync(out, parts.join('\n'), 'utf8');
console.log(out + ' ' + fs.statSync(out).size + ' bytes');
