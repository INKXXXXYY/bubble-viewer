// Pair leftover captured files with still-empty placeholder rows for a room (chronological order).
// usage: node pair_leftovers.js <roomId> <transcriptFile> <imagesDir>
const fs = require('fs');
const path = require('path');

const NOTES = 'C:/Users/hqy0309/Desktop/资料/笔记';
const IMG = path.join(NOTES, 'bubble_img.json');
const [room, trFile, imgDir] = process.argv.slice(2);
const dict = JSON.parse(fs.readFileSync(IMG, 'utf8').replace(/^\uFEFF/, ''));
const lines = fs.readFileSync(trFile, 'utf8').split(/\r?\n/);

const rows = [];
let day = '';
for (const line of lines) {
  const d = line.match(/^===\s*(.*?)\s*===$/);
  if (d) { day = d[1]; continue; }
  const m = line.match(/^(\S*[上下]午\d{1,2}:\d{2})\s*\|\s*(.+)$/);
  if (m && m[2].indexOf('[图片') === 0) {
    const key = day + '|' + m[1] + '|' + m[2];
    if (!dict[key]) rows.push({ key, day, time: m[1] });
  }
}

const used = new Set(Object.values(dict).map((p) => path.basename(p)));
const files = fs.readdirSync(imgDir)
  .filter((f) => f.startsWith(room + '_') && /\.(jpg|jpeg|png|mp4)$/i.test(f) && !used.has(f))
  .sort();

let i = 0;
for (const r of rows) {
  if (i >= files.length) break;
  dict[r.key] = 'images/' + files[i++];
}
fs.writeFileSync(IMG, JSON.stringify(dict, null, 1), 'utf8');
console.log(JSON.stringify({ room, emptyRows: rows.length, unusedFiles: files.length, paired: i }));
