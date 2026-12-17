// SPDX-License-Identifier: GPL-3.0-or-later
// Runs the browser converter core (docs/convert/cps1core.js) in Node on a folder of zips. Used by the tests and by tests/verify_local.sh
// to prove that the browser code makes the same bytes as cps1convert.py.
//   node tests/node_convert.js <folder-with-zips> <out-folder> [--names set|title] [--games games.json] [--report report.json]
'use strict';
const fs = require('fs'), path = require('path');
const core = require('../docs/convert/cps1core.js');

function walk(dir, out) {
  for (const e of fs.readdirSync(dir, { withFileTypes: true }).sort((a, b) => (a.name < b.name ? -1 : a.name > b.name ? 1 : 0))) {
    const p = path.join(dir, e.name);
    if (e.isDirectory()) walk(p, out);
    else if (/\.(zip|7z|rar|tar|gz|tgz|bz2|xz|lzh|zipx)$/i.test(e.name) && !e.name.startsWith('._')) out.push(p);
  }
  return out;
}
function fileReader(p) {
  const fd = fs.openSync(p, 'r');
  return (s, e) => { const b = Buffer.alloc(e - s); fs.readSync(fd, b, 0, e - s, s); return Promise.resolve(new Uint8Array(b.buffer, b.byteOffset, b.length)); };
}
(async () => {
  const a = process.argv.slice(2);
  const opt = (k, d) => { const i = a.indexOf(k); return i >= 0 ? a[i + 1] : d; };
  const input = a[0], out = a[1], names = opt('--names', 'title'), lang = opt('--lang', 'en');
  const table = core.prepare(JSON.parse(fs.readFileSync(opt('--games', path.join(__dirname, '..', 'data', 'games.json')), 'utf8')));
  fs.mkdirSync(out, { recursive: true });
  const zips = [], report = [];
  for (const p of walk(input, [])) {
    if (!/\.zip$/i.test(p)) { report.push({ zip: path.basename(p), status: 'not_zip_ext', detail: path.extname(p) }); continue; }
    try { zips.push({ p, z: await core.openZip(path.basename(p), fs.statSync(p).size, fileReader(p)) }); }
    catch (e) { report.push({ zip: path.basename(p), status: e.code || 'error', detail: e.detail || String(e) }); }
  }
  const all = zips.map(x => x.z);
  for (const { p, z } of zips) {
    let r;
    try { r = await core.convertOne(z, all, table, lang); }
    catch (e) { r = { code: e.code || 'error', kw: { detail: e.detail || String(e) } }; }
    const rep = { zip: path.basename(p), status: r.code, set: r.game && r.game.set, title: r.game && r.game.title, out: null, size: 0, crc32: null };
    if (r.data) {
      rep.out = core.outName(r.game, z.stem, names); rep.size = r.size; rep.crc32 = core.hex8(r.crc);
      fs.writeFileSync(path.join(out, rep.out), r.data);
    }
    report.push(rep);
  }
  const rp = opt('--report');
  if (rp) fs.writeFileSync(rp, JSON.stringify(report, null, 1));
  const ok = report.filter(r => r.out).length;
  console.log(`${ok} converted, ${report.length - ok} not converted`);
})().catch(e => { console.error(e); process.exit(1); });
