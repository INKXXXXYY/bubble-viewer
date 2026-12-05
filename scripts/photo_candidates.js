// Print candidate photo rows (no text, tall) as "y1 y2" pairs, one per line.
// usage: node photo_candidates.js <xml>
const fs = require('fs');
const xml = fs.readFileSync(process.argv[2], 'utf8');
const re = /<node\b[^>]*>/g;
let m;
const rows = [];
let cur = null;
while ((m = re.exec(xml))) {
  const tag = m[0];
  const rid = (tag.match(/id\/([a-z_]+)"/) || [])[1] || '';
  const t = (tag.match(/text="([^"]*)"/) || [])[1] || '';
  const b = (tag.match(/bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"/) || []).slice(1).map(Number);
  if (rid === 'profile') { if (cur) rows.push(cur); cur = { y: b[1], y2: b[3], texts: [] }; }
  else if (cur && ['msg', 'mention_description'].includes(rid)) cur.texts.push(t);
}
if (cur) rows.push(cur);
for (let i = 0; i < rows.length; i++) {
  const r = rows[i];
  const next = rows[i + 1] ? rows[i + 1].y : 2100;
  const h = next - r.y;
  if (r.texts.join('').trim() === '' && h > 260) console.log(r.y + ' ' + (r.y + h));
}
