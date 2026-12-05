// Map captured image files (time -> file) onto transcript placeholder rows, using the day section
// the placeholder lives in. Writes day-scoped keys into bubble_img.json.
// usage: node wire_imgs.js <roomId> <imgsMapJson> <transcriptFile>
const fs = require('fs');
const path = require('path');

const NOTES = 'C:/Users/hqy0309/Desktop/资料/笔记';
const IMG = path.join(NOTES, 'bubble_img.json');
const [room, mapFile, trFile] = process.argv.slice(2);

const imgs = JSON.parse(fs.readFileSync(mapFile, 'utf8').replace(/^\uFEFF/, ''));
const dict = JSON.parse(fs.readFileSync(IMG, 'utf8').replace(/^\uFEFF/, ''));
const lines = fs.readFileSync(trFile, 'utf8').split(/\r?\n/);

const norm = (s) => s.replace(/\s+/g, '');
// collect placeholder rows as day|time
const rows = [];
let day = '';
for (const line of lines) {
  const d = line.match(/^===\s*(.*?)\s*===$/);
  if (d) { day = d[1]; continue; }
  const m = line.match(/^(\S*[上下]午\d{1,2}:\d{2})\s*\|\s*(.+)$/);
  if (m && m[2].indexOf('[图片') === 0) rows.push({ day, time: m[1], raw: m[2] });
}

let wired = 0;
for (const [time, file] of Object.entries(imgs)) {
  const hit = rows.filter((r) => norm(r.time) === norm(time));
  if (!hit.length) continue;
  for (const r of hit) {
    dict[r.day + '|' + r.time + '|' + r.raw] = 'images/' + file;
    wired++;
  }
}
fs.writeFileSync(IMG, JSON.stringify(dict, null, 1), 'utf8');
console.log(JSON.stringify({ room, placeholders: rows.length, wired }));
