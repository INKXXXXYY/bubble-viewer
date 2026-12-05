// Parse bubble UI dumps into a chronological transcript.
// usage: node parse_bubble2.js <xmlDir> <out.txt>
// Files ui_NN.xml are dump rounds from newest (ui_01) to oldest; inside a file rows are ordered by y.
const fs = require('fs');
const path = require('path');

const dir = process.argv[2];
const outFile = process.argv[3];
const files = fs.readdirSync(dir).filter((f) => /^ui_\d+\.xml$/.test(f)).sort();

function decode(s) {
  return s
    .replace(/&#(\d+);/g, (_, d) => String.fromCodePoint(Number(d)))
    .replace(/&amp;/g, '&').replace(/&lt;/g, '<').replace(/&gt;/g, '>').replace(/&quot;/g, '"');
}

function parseFile(file) {
  const xml = fs.readFileSync(path.join(dir, file), 'utf8');
  const nodes = [];
  const re = /<node\b[^>]*>/g;
  let m;
  while ((m = re.exec(xml)) !== null) {
    const tag = m[0];
    const text = (tag.match(/\btext="([^"]*)"/) || [])[1] || '';
    const rid = (tag.match(/resource-id="com\.dearu\.bubble\.jyp:id\/([a-z_]+)"/) || [])[1] || '';
    const b = (tag.match(/bounds="\[(-?\d+),(-?\d+)\]\[(-?\d+),(-?\d+)\]"/) || []).slice(1).map(Number);
    if (!text && rid !== 'profile') continue;
    if (!rid) continue;
    nodes.push({ text: decode(text), rid, x: b[0], y: b[1], idx: m.index });
  }
  // group by row: use time nodes as anchors (each row has a tv_chatting_room_date)
  const rows = [];
  let cur = { time: '', parts: [] };
  for (const n of nodes) {
    if (n.rid === 'tv_cell_timeline') {
      if (cur.parts.length) rows.push(cur);
      cur = { divider: n.text, time: '', parts: [] };
      rows.push(cur);
      cur = { time: '', parts: [] };
    } else if (n.rid === 'tv_chatting_room_date') {
      if (cur.parts.length) rows.push(cur);
      cur = { time: n.text, parts: [] };
    } else if (['msg', 'mention_description', 'translate_msg'].includes(n.rid)) {
      cur.parts.push(n);
    } else if (n.rid === 'profile') {
      cur.parts.push({ rid: 'profile', text: '', x: n.x, y: n.y });
    }
  }
  if (cur.parts.length) rows.push(cur);
  return rows.map((r) => {
    if (r.divider) return { key: 'D|' + r.divider, divider: r.divider, time: '', body: '=== ' + r.divider + ' ===' };
    const quoted = r.parts.filter((p) => p.rid === 'mention_description').map((p) => p.text);
    const msgs = r.parts.filter((p) => p.rid === 'msg').map((p) => p.text);
    const tr = r.parts.filter((p) => p.rid === 'translate_msg').map((p) => p.text);
    const hasShot = r.parts.some((p) => p.rid === 'profile');
    let body = (quoted.length ? '[引用] ' + quoted.join(' ') + ' → ' : '') + msgs.join(' ');
    if (!body.trim() && hasShot) body = '[图片/表情]';
    return { key: r.time + '|' + body, time: r.time, body, tr: tr.join(' ') };
  }).filter((r) => r.body.trim());
}

// oldest round first
const ordered = files.slice().sort((a, b) => {
  const na = Number(a.match(/(\d+)/)[1]);
  const nb = Number(b.match(/(\d+)/)[1]);
  return nb - na;
});

const out = [];
const recent = new Map();
for (const f of ordered) {
  for (const r of parseFile(f)) {
    const lastFew = Array.from(recent.keys()).slice(-40);
    if (lastFew.includes(r.key)) continue;
    recent.set(r.key, true);
    out.push(r);
  }
}
fs.writeFileSync(outFile, out.map((r) => (r.divider ? r.body : [r.time, r.body, r.tr ? `⟦译:${r.tr}⟧` : ''].filter(Boolean).join(' | '))).join('\n'), 'utf8');
console.log(JSON.stringify({ files: files.length, unique: out.length }));
