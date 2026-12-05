const fs = require('fs');
const http = require('http');

const FILE = '/var/www/bubble/data.json';

function post(items) {
  return new Promise((resolve) => {
    const body = JSON.stringify({ items });
    const req = http.request({
      hostname: '127.0.0.1', port: 8788, path: '/api/translate', method: 'POST',
      headers: { 'Content-Type': 'application/json', 'Content-Length': Buffer.byteLength(body) },
      timeout: 90000
    }, (res) => {
      let buf = '';
      res.on('data', (c) => (buf += c));
      res.on('end', () => { try { resolve(JSON.parse(buf)); } catch (e) { resolve({}); } });
    });
    req.on('error', () => resolve({}));
    req.on('timeout', () => { req.destroy(); resolve({}); });
    req.write(body);
    req.end();
  });
}

(async () => {
  const data = JSON.parse(fs.readFileSync(FILE, 'utf8'));
  let total = 0;
  for (const room of data.rooms) {
    const todo = [];
    room.messages.forEach((m, i) => {
      if (m.orig && !m.zh && String(m.orig).indexOf('[图片') !== 0 && String(m.orig).indexOf('===') !== 0) todo.push({ id: String(i), text: m.orig });
    });
    let done = 0;
    for (let i = 0; i < todo.length; i += 40) {
      const batch = todo.slice(i, i + 40);
      const map = await post(batch);
      for (const [id, zh] of Object.entries(map)) {
        if (zh) { room.messages[Number(id)].zh = zh; done++; total++; }
      }
    }
    console.log(room.name + ': ' + done + '/' + todo.length);
  }
  fs.writeFileSync(FILE, JSON.stringify(data), 'utf8');
  console.log('prefilled ' + total);
})();
