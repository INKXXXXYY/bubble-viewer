// Merge the delta output (new.txt) into the transcripts, then the caller rebuilds/publishes.
// usage: node merge_new.js <workRoot> <notesDir> <todayLabel e.g. 2026年11月30日星期一>
const fs = require('fs');
const path = require('path');

const [workRoot, notesDir, todayArg] = process.argv.slice(2);
const _wd = ['\u65e5','\u4e00','\u4e8c','\u4e09','\u56db','\u4e94','\u516d'];
const _d = new Date();
const today = todayArg || (_d.getFullYear() + '\u5e74' + (_d.getMonth() + 1) + '\u6708' + _d.getDate() + '\u65e5\u661f\u671f' + _wd[_d.getDay()]);
const rooms = [
  { id: 'sy', file: 'bubble_雪允_1111-1112_原文.txt' },
  { id: 'hw', file: 'bubble_Haewon_1111-1112_原文.txt' },
  { id: 'bae', file: 'bubble_2026-11-12_Bae_原文.txt' }
];

for (const r of rooms) {
  const newPath = path.join(workRoot, r.id, 'new.txt');
  const trPath = path.join(notesDir, r.file);
  if (!fs.existsSync(newPath) || !fs.existsSync(trPath)) { console.log(r.id + ': skip'); continue; }
  const raw = fs.readFileSync(newPath, 'utf8').replace(/^\uFEFF/, '');
  const lines = raw.split(/\r?\n/)
    .map((l) => l.replace(/\s*\|\s*⟦译:.*⟧$/, ''))
    .filter((l) => l.trim() && !l.startsWith('[') && (l.startsWith('===') || /\S*[上下]午\d{1,2}:\d{2}/.test(l)));
  const cur = fs.readFileSync(trPath, 'utf8');
  const added = [];
  for (const l of lines) {
    if (l.startsWith('===')) { added.push(l); continue; }
    const body = l.split('|').slice(1).join('|').trim();
    if (!body) continue;
    if (cur.includes(body)) continue;
    if (added.some((x) => x.split('|').slice(1).join('|').trim() === body)) continue;
    added.push(l);
  }
  if (added.length) {
    fs.appendFileSync(trPath, '\r\n' + added.join('\r\n') + '\r\n', 'utf8');
  }
  console.log(r.id + ': +' + added.length);
}
