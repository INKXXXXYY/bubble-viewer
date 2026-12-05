// drop exact duplicates that the incremental reader appends again (same day + time + text)
function DEDUPE(list) {
  const seen = new Set();
  const out = [];
  let day = '';
  for (const m of list) {
    if (m.divider) { day = String(m.orig || '').trim(); out.push(m); continue; }
    const key = day + '|' + (m.time || '') + '|' + String(m.orig || '').trim();
    if (seen.has(key)) continue;
    seen.add(key);
    out.push(m);
  }
  return out;
}// Build data.json for the bubble-like web reader from the transcript files.
// usage: node build_data.js
const fs = require('fs');
const path = require('path');

const NOTES = 'C:/Users/hqy0309/Desktop/资料/笔记';
const OUT = 'C:/Users/hqy0309/Desktop/项目/bubble_view/data.json';
const ZH = path.join(NOTES, 'bubble_zh.json');
const IMG = path.join(NOTES, 'bubble_img.json');
const HEARTS = path.join(NOTES, 'bubble_hearts.json');
const heartsRaw = fs.existsSync(HEARTS) ? JSON.parse(fs.readFileSync(HEARTS, 'utf8').replace(/^\uFEFF/, '')) : {};

const rooms = [
  { id: 'sy', name: '설유니 •0•', artist: '설유니', file: 'bubble_雪允_1111-1112_原文.txt', avatar: 'images/ava_sy.png', heart: heartsRaw.sy || 512, bg: 'images/sy_1113_0955.png' },
  { id: 'hw', name: '오해원', artist: '오해원', file: 'bubble_Haewon_1111-1112_原文.txt', avatar: 'images/ava_hw.png', bg: 'images/hw_647.jpg', heart: heartsRaw.hw || 479 },
  { id: 'bae', name: '우리 솔이 💛', artist: '우리 솔이', file: 'bubble_2026-11-12_Bae_原文.txt', avatar: 'images/ava_bae.png', bg: 'images/bae_4_1024.png', heart: heartsRaw.bae || 479 },
];

const zhRaw = fs.existsSync(ZH) ? JSON.parse(fs.readFileSync(ZH, 'utf8').replace(/^\uFEFF/, '')) : {};
const zhMap = Object.fromEntries(Object.entries(zhRaw).map(([k, v]) => [k.trim(), v]));
const imgRaw = fs.existsSync(IMG) ? JSON.parse(fs.readFileSync(IMG, 'utf8').replace(/^\uFEFF/, '')) : {};
const imgMap = Object.fromEntries(Object.entries(imgRaw).map(([k, v]) => [k.trim(), v]));
const imgList = ['images/sticker_sy_1115_0214.png'];
let imgSeq = 0;
const nextImg = () => imgList[imgSeq++] || '';

const re = /^((?:上午|下午)\d{1,2}:\d{2})\s*\|\s*(.*?)(?:\s*\|\s*⟦译:(.*?)⟧)?$/;

const out = { updated: new Date().toISOString().slice(0, 16).replace('T', ' '), rooms: [] };
for (const r of rooms) {
  const p = path.join(NOTES, r.file);
  if (!fs.existsSync(p)) continue;
  const lines = fs.readFileSync(p, 'utf8').split(/\r?\n/).filter((l) => l.trim());
  const msgs = [];
  let lastTime = '';
  let curDay = '';
  for (const line of lines) {
    if (line.startsWith('===')) { curDay = line.replace(/^===\s*|\s*===$/g, '').trim(); msgs.push({ divider: true, orig: line.replace(/^===\s*|\s*===$/g, '') }); continue; }
    const m = line.match(re);
    if (m) {
      lastTime = m[1];
      const orig = m[2].trim();
      const official = m[3] || '';
      msgs.push({ time: lastTime, orig, zh: zhMap[orig] || (orig.indexOf(' → ') > 0 ? (zhMap[orig.split(' → ').pop().trim()] || '') : '') || official || '', img: imgMap[curDay + '|' + lastTime + '|' + orig] || imgMap[lastTime + '|' + orig] || imgMap[orig] || '' });
    } else {
      const orig = line.trim();
      if (orig) msgs.push({ time: lastTime, orig, zh: zhMap[orig] || (orig.indexOf(' → ') > 0 ? (zhMap[orig.split(' → ').pop().trim()] || '') : '') || '', img: imgMap[curDay + '|' + lastTime + '|' + orig] || imgMap[lastTime + '|' + orig] || imgMap[orig] || '' });
    }
  }
  out.rooms.push({ id: r.id, name: r.name, artist: r.artist, avatar: r.avatar, heart: r.heart, bg: r.bg || '', messages: DEDUPE(msgs) });
}
fs.writeFileSync(OUT, JSON.stringify(out, null, 1), 'utf8');
console.log(JSON.stringify({ rooms: out.rooms.length, counts: out.rooms.map((r) => r.name + ':' + r.messages.length) }));
