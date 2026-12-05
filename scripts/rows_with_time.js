// Print "time|y1|y2" for chat rows that have no text (photo / video cover / sticker).
// usage: node rows_with_time.js <xml>
const fs = require('fs');
const xml = fs.readFileSync(process.argv[2], 'utf8');
const re = /<node\b[^>]*>/g;
let m;
const rows = [];
let cur = null;
let lastTime = '';
while ((m = re.exec(xml))) {
  const tag = m[0];
  const rid = (tag.match(/id\/([a-z_]+)"/) || [])[1] || '';
  const t = (tag.match(/text="([^"]*)"/) || [])[1] || '';
  const b = (tag.match(/bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"/) || []).slice(1).map(Number);
  if (rid === 'tv_chatting_room_date' && t) { lastTime = t; }
  if (rid === 'profile') { if (cur) rows.push(cur); cur = { y: b[1], time: lastTime, texts: [] }; }
  else if (cur && ['msg', 'mention_description'].includes(rid)) cur.texts.push(t);
}
if (cur) rows.push(cur);
for (let i = 0; i < rows.length; i++) {
  const r = rows[i];
  const next = rows[i + 1] ? rows[i + 1].y : 2100;
  if (r.texts.join('').trim() === '' ) console.log(r.time + '|' + r.y + '|' + next);
}
