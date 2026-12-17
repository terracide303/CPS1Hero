// SPDX-License-Identifier: GPL-3.0-or-later
// Drives the real converter page in headless Chrome (no extra packages: Chrome DevTools protocol over Node's built-in WebSocket).
//   node tests/browser_smoke.js <folder-with-zips> [--ref <folder-with-reference-.cps1>] [--chrome <path>] [--zipcheck] [--games games.json (use a synthetic table)] [--screenshot file.png]
// It serves docs/convert/ on localhost, "chooses" the zip files in the page, waits for the conversion and then prints the result table.
// With --ref every produced file is compared (CRC32 and size) with <zipname>.cps1 in that folder. Nothing leaves the computer.
'use strict';
const http = require('http'), fs = require('fs'), path = require('path'), os = require('os'), cp = require('child_process');
const core = require('../docs/convert/cps1core.js');
const args = process.argv.slice(2);
const opt = (k) => { const i = args.indexOf(k); return i >= 0 ? args[i + 1] : null; };
const zipdir = args[0], refdir = opt('--ref');
const CHROME = opt('--chrome') || process.env.CHROME || ['/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', '/usr/bin/google-chrome', '/usr/bin/chromium', '/usr/bin/chromium-browser'].find(p => fs.existsSync(p));
if (!CHROME) { console.error('no Chrome found (use --chrome)'); process.exit(2); }

const SITE = path.join(__dirname, '..', 'docs', 'convert');
const MIME = { '.html': 'text/html', '.js': 'text/javascript', '.css': 'text/css', '.json': 'application/json' };
const gamesOverride = opt('--games');
const server = http.createServer((req, res) => {
  if (gamesOverride && req.url.split('?')[0] === '/games.js') { res.writeHead(200, { 'content-type': 'text/javascript' }); res.end('window.CPS1_GAMES = ' + fs.readFileSync(gamesOverride, 'utf8').trim() + ';'); return; }
  const p = path.join(SITE, decodeURIComponent(req.url.split('?')[0]).replace(/^\/$/, '/index.html'));
  if (!p.startsWith(SITE) || !fs.existsSync(p)) { res.writeHead(404); res.end(); return; }
  res.writeHead(200, { 'content-type': MIME[path.extname(p)] || 'application/octet-stream' }); res.end(fs.readFileSync(p));
});
const sleep = ms => new Promise(r => setTimeout(r, ms));

(async () => {
  await new Promise(r => server.listen(0, '127.0.0.1', r));
  const site = 'http://127.0.0.1:' + server.address().port + '/';
  const prof = fs.mkdtempSync(path.join(process.env.TMPDIR || os.tmpdir(), 'cps1chrome'));
  const dport = 9300 + Math.floor(Math.random() * 500);
  const ch = cp.spawn(CHROME, ['--headless=new', '--remote-debugging-port=' + dport, '--user-data-dir=' + prof, '--no-first-run', '--disable-gpu', '--window-size=1100,900', 'about:blank'], { stdio: 'ignore' });
  let fail = 0;
  const done = async (code) => { try { ch.kill(); } catch (e) {} server.close(); await sleep(1500); for (let i = 0; i < 5; i++) { try { fs.rmSync(prof, { recursive: true, force: true }); break; } catch (e) { await sleep(800); } } process.exit(code); };
  try {
    let list = null;
    for (let i = 0; i < 60 && !list; i++) { try { list = await (await fetch('http://127.0.0.1:' + dport + '/json')).json(); } catch (e) { await sleep(250); } }
    const page = list.find(t => t.type === 'page');
    const ws = new WebSocket(page.webSocketDebuggerUrl);
    await new Promise(r => ws.addEventListener('open', r));
    let id = 0; const pend = new Map(), errors = [];
    ws.addEventListener('message', ev => {
      const m = JSON.parse(ev.data);
      if (m.id && pend.has(m.id)) { const { res, rej } = pend.get(m.id); pend.delete(m.id); m.error ? rej(new Error(JSON.stringify(m.error))) : res(m.result); }
      else if (m.method === 'Runtime.exceptionThrown') errors.push(JSON.stringify(m.params.exceptionDetails.exception || m.params.exceptionDetails.text));
      else if (m.method === 'Runtime.consoleAPICalled' && m.params.type === 'error') errors.push(m.params.args.map(a => a.value).join(' '));
    });
    const send = (method, params) => new Promise((res, rej) => { const i = ++id; pend.set(i, { res, rej }); ws.send(JSON.stringify({ id: i, method, params: params || {} })); });
    const evalJs = async (expr) => { const r = await send('Runtime.evaluate', { expression: expr, awaitPromise: true, returnByValue: true }); if (r.exceptionDetails) throw new Error(JSON.stringify(r.exceptionDetails)); return r.result.value; };
    await send('Runtime.enable'); await send('Page.enable'); await send('DOM.enable');
    await send('Page.navigate', { url: site });
    for (let i = 0; i < 40; i++) { if (await evalJs('!!window.CPS1_APP')) break; await sleep(250); }

    const files = fs.readdirSync(zipdir).filter(f => /\.(zip|7z|rar|txt)$/i.test(f)).map(f => path.join(zipdir, f));
    const doc = await send('DOM.getDocument', { depth: 1 });
    const inp = await send('DOM.querySelector', { nodeId: doc.root.nodeId, selector: '#in-files' });
    const t0 = Date.now();
    await send('DOM.setFileInputFiles', { nodeId: inp.nodeId, files });
    for (let i = 0; i < 1200; i++) { if (await evalJs("!document.getElementById('summary').hidden && !CPS1_APP.state.busy")) break; await sleep(250); }
    const summary = await evalJs("document.getElementById('summary-text').textContent");
    const rows = await evalJs("CPS1_APP.state.results.map(r => ({name:r.name, code:r.code, out:r.out||null, size:r.size||0, crc:r.crc===undefined?null:r.crc}))");
    console.log('page summary: ' + summary + '  (' + ((Date.now() - t0) / 1000).toFixed(1) + ' s)');
    const ok = rows.filter(r => r.out);
    console.log(rows.length + ' rows, ' + ok.length + ' converted');
    if (refdir) {
      let same = 0, diff = [];
      for (const r of ok) {
        const rp = path.join(refdir, r.name.replace(/\.zip$/i, '') + '.cps1');
        if (!fs.existsSync(rp)) continue;
        const b = new Uint8Array(fs.readFileSync(rp));
        (b.length === r.size && core.crc32(b) === r.crc) ? same++ : diff.push(r.name);
      }
      console.log('compared with the reference containers: ' + same + ' identical, ' + diff.length + ' different' + (diff.length ? ': ' + diff.join(' ') : ''));
      if (diff.length) fail = 1;
    }
    // the visible table has one row per file, and a download button per converted file
    const dom = await evalJs("({rows: document.querySelectorAll('#rows tr').length, buttons: document.querySelectorAll('#rows td.dl button').length, dlAll: !document.getElementById('dl-all').hidden})");
    console.log('table rows: ' + dom.rows + ', download buttons: ' + dom.buttons + ', "download all" shown: ' + dom.dlAll);
    if (dom.rows !== rows.length || dom.buttons !== ok.length) { console.log('FAIL: table does not match results'); fail = 1; }
    if (args.includes('--zipcheck')) {   // "all as zip" must be a valid zip with every file inside
      const info = await evalJs(`(async()=>{const f=CPS1_APP.state.results.filter(r=>r.blob).map(r=>({name:r.out,blob:r.blob,size:r.size,crc:r.crc}));const z=CPS1Core.makeZips(f);
        const b=z[0],total=f.reduce((a,x)=>a+x.size,0);const eo=new DataView(await b.slice(b.size-22).arrayBuffer());
        const out={parts:z.length,files:f.length,entries:eo.getUint16(10,true),sig:eo.getUint32(0,true),size:b.size,total:total};
        if(b.size<50e6){const u=new Uint8Array(await b.arrayBuffer());let s='';for(let i=0;i<u.length;i+=32768)s+=String.fromCharCode.apply(null,u.subarray(i,i+32768));out.b64=btoa(s)}return out})()`);
      console.log('all-as-zip: ' + info.parts + ' zip, ' + info.entries + ' entries (expected ' + info.files + '), ' + (info.size / 1e6).toFixed(1) + ' MB for ' + (info.total / 1e6).toFixed(1) + ' MB of files');
      if (info.entries !== info.files || info.sig !== 0x06054b50) fail = 1;
      if (info.b64) {
        const zf = path.join(prof, 'all.zip'); fs.writeFileSync(zf, Buffer.from(info.b64, 'base64'));
        const t = cp.spawnSync('python3', ['-I', '-c', 'import sys,zipfile;z=zipfile.ZipFile(sys.argv[1]);print("python zipfile: ",len(z.namelist()),"files, testzip:",z.testzip())', zf], { encoding: 'utf8' });
        console.log(t.stdout.trim() + t.stderr.trim());
        if (!/testzip: None/.test(t.stdout)) fail = 1;
      }
    }
    await evalJs("document.getElementById('lang-nl').click()");
    const nl = await evalJs("document.getElementById('summary-text').textContent");
    console.log('Dutch summary: ' + nl);
    const shot = await send('Page.captureScreenshot', { format: 'png' });
    if (opt('--screenshot')) fs.writeFileSync(opt('--screenshot'), Buffer.from(shot.data, 'base64'));
    if (errors.length) { console.log('JS ERRORS: ' + errors.join(' | ')); fail = 1; }
    ws.close();
  } catch (e) { console.error('FAIL', e); fail = 1; }
  done(fail);
})();
