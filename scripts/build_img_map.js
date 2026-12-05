// Rebuild bubble_img.json from the per-room crop maps (time -> file), skipping empty keys.
// usage: node build_img_map.js
const fs = require('fs');
const path = require('path');

const NOTES = 'C:/Users/hqy0309/Desktop/资料/笔记';
const OUT = path.join(NOTES, 'bubble_img.json');
const IMGDIR = 'C:/Users/hqy0309/Desktop/项目/bubble_view/images';
const out = {};

for (const room of ['sy', 'hw', 'bae']) {
  const f = path.join(IMGDIR, room + '_imgs.json');
  if (!fs.existsSync(f)) continue;
  const m = JSON.parse(fs.readFileSync(f, 'utf8').replace(/^\uFEFF/, ''));
  for (const [time, file] of Object.entries(m)) {
    const t = (time || '').replace(/\s+/g, '');
    if (!t) continue;
    out[t + '|[图片/表情]'] = 'images/' + file;
  }
}

// explicit, hand-verified entries
out['[照片 0113]'] = 'images/sy_1114_0113.jpg';
out['[贴纸 0214]'] = 'images/sticker_sy_1115_0214.png';
out['2026年11月14日星期六|上午1:17|[图片/表情]'] = 'images/sy_117.mp4';
out['2026年11月14日星期六|上午1:51|[图片/表情]'] = 'images/sy_151.jpg';

fs.writeFileSync(OUT, JSON.stringify(out, null, 1), 'utf8');
console.log(JSON.stringify({ entries: Object.keys(out).length }));
