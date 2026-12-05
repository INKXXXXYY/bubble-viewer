const http = require('http');
const fs = require('fs');
const path = require('path');
const https = require('https');

const PORT = 8788;
const CACHE = '/var/www/bubble/auto_zh.json';
const KEY = process.env.DS_KEY || '';
const SYSTEM = [
  '你是韩中翻译，专门翻译 K-pop 粉丝聊天软件 bubble 里偶像发的消息。',
  '要求：口语化、贴近粉丝阅读习惯；保留语气词和颜文字；不添加解释；只输出译文。',
  '输入是一个 JSON 数组，元素是 {"id": 数字, "text": 韩文}。',
  '输出必须是 JSON 对象 {"id": "中文译文"}，不要任何其他文字。'
].join('');

function readCache() {
  try { return JSON.parse(fs.readFileSync(CACHE, 'utf8')); } catch (e) { return {}; }
}
function writeCache(obj) {
  try { fs.writeFileSync(CACHE, JSON.stringify(obj), 'utf8'); } catch (e) {}
}

function callModel(items) {
  return new Promise((resolve, reject) => {
    const payload = JSON.stringify({
      model: 'deepseek-chat',
      messages: [
        { role: 'system', content: SYSTEM },
        { role: 'user', content: JSON.stringify(items) }
      ],
      temperature: 0.3,
      response_format: { type: 'json_object' }
    });
    const req = https.request({
      hostname: 'api.deepseek.com',
      path: '/chat/completions',
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer ' + KEY,
        'Content-Length': Buffer.byteLength(payload)
      },
      timeout: 60000
    }, (res) => {
      let buf = '';
      res.on('data', (c) => (buf += c));
      res.on('end', () => {
        if (res.statusCode !== 200) return reject(new Error('model ' + res.statusCode + ' ' + buf.slice(0, 200)));
        try {
          const j = JSON.parse(buf);
          resolve(JSON.parse(j.choices[0].message.content));
        } catch (e) { reject(e); }
      });
    });
    req.on('error', reject);
    req.on('timeout', () => req.destroy(new Error('timeout')));
    req.write(payload);
    req.end();
  });
}

const server = http.createServer((req, res) => {
  res.setHeader('Access-Control-Allow-Origin', '*');
  res.setHeader('Access-Control-Allow-Headers', 'Content-Type');
  if (req.method === 'OPTIONS') { res.writeHead(204); return res.end(); }

  if (req.method === 'GET' && req.url.startsWith('/api/zh')) {
    res.writeHead(200, { 'Content-Type': 'application/json' });
    return res.end(JSON.stringify(readCache()));
  }

  if (req.method === 'POST' && req.url.startsWith('/api/translate')) {
    let body = '';
    req.on('data', (c) => (body += c));
    req.on('end', async () => {
      let items;
      try { items = JSON.parse(body).items || []; } catch (e) { items = []; }
      items = items.filter((x) => x && x.text && x.id !== undefined).slice(0, 40);
      if (!items.length) { res.writeHead(400); return res.end('{"error":"no items"}'); }
      const cache = readCache();
      const todo = items.filter((x) => !cache[x.text]);
      let added = {};
      if (todo.length) {
        try {
          added = await callModel(todo.map((x) => ({ id: String(x.id), text: x.text })));
          for (const x of todo) {
            if (added[x.id]) { cache[x.text] = added[x.id]; }
          }
          writeCache(cache);
        } catch (e) {
          res.writeHead(502, { 'Content-Type': 'application/json' });
          return res.end(JSON.stringify({ error: String(e.message || e) }));
        }
      }
      const out = {};
      for (const x of items) { out[x.id] = cache[x.text] || ''; }
      res.writeHead(200, { 'Content-Type': 'application/json' });
      res.end(JSON.stringify(out));
    });
    return;
  }

  res.writeHead(404); res.end('not found');
});

server.listen(PORT, '127.0.0.1', () => console.log('zh api on ' + PORT));
