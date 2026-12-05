// List chat rows from a uiautomator dump: index, y, height, whether it has text.
// usage: node find_photo_rows.js <xml>
const fs = require('fs');
const xml = fs.readFileSync(process.argv[2], 'utf8');
const re = /<node\b[^>]*>/g;
let m;
const rows = [];
let cur = null;
while ((m = re.exec(xml))) {
  const tag = m[0];
  const t = (tag.match(/text="([^"]*)"/) || [])[1] || '';
  const rid = (tag.match(/id\/([a-z_]+)"/) || [])[1] || '';
  const b = (tag.match(/bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"/) || []).slice(1).map(Number);
  if (rid === 'profile') {
    if (cur) rows.push(cur);
    cur = { y: b[1], h: b[3] - b[1], x: b[0], texts: [] };
  } else if (cur && ['msg', 'mention_description'].includes(rid)) {
    cur.texts.push(t);
  }
}
if (cur) rows.push(cur);
rows.forEach((r, i) => console.log(i + ' y=' + r.y + ' h=' + r.h + ' text=' + JSON.stringify(r.texts.join(' ').slice(0, 40))));
