// SPDX-License-Identifier: GPL-3.0-or-later
// cps1core.js - the converter itself: MAME CPS1 zips -> .cps1 files. Runs in the browser and in Node (tests).
// Same rules as cps1convert.py (the command-line tool); both read the same game table (data/games.json, no ROM data).
// Nothing here talks to the network: the zip files are read from the computer's own disk, the result is made in memory.
(function (root) {
  'use strict';
  var fflate = (typeof module !== 'undefined' && module.exports) ? require('./vendor/fflate-0.8.2.min.js') : root.fflate;
  var MAX_CONTAINER = 0x1F00000;

  // ---------------------------------------------------------------- helpers
  function ZipProblem(code, detail) { this.code = code; this.detail = detail || ''; }
  var CRC_TABLE = (function () {
    var t = new Uint32Array(256);
    for (var n = 0; n < 256; n++) { var c = n; for (var k = 0; k < 8; k++) c = (c & 1) ? (0xEDB88320 ^ (c >>> 1)) : (c >>> 1); t[n] = c >>> 0; }
    return t;
  })();
  function crc32(buf, crc) {
    var c = ~(crc || 0) >>> 0;
    for (var i = 0; i < buf.length; i++) c = CRC_TABLE[(c ^ buf[i]) & 0xFF] ^ (c >>> 8);
    return (~c) >>> 0;
  }
  function hex8(n) { return ('00000000' + (n >>> 0).toString(16)).slice(-8); }
  function fromHex(s) {
    var out = new Uint8Array(s.length >> 1);
    for (var i = 0; i < out.length; i++) out[i] = parseInt(s.substr(i * 2, 2), 16);
    return out;
  }
  function concat(chunks) {
    var n = 0, i; for (i = 0; i < chunks.length; i++) n += chunks[i].length;
    var out = new Uint8Array(n), p = 0;
    for (i = 0; i < chunks.length; i++) { out.set(chunks[i], p); p += chunks[i].length; }
    return out;
  }
  function repeatBytes(d, r) {
    if (r === 1) return d;
    var out = new Uint8Array(d.length * r);
    if (d.length === 1) { out.fill(d[0]); return out; }
    for (var i = 0; i < r; i++) out.set(d, i * d.length);
    return out;
  }
  function stemOf(name) { var b = name.split(/[\\/]/).pop(); var i = b.lastIndexOf('.'); return i > 0 ? b.slice(0, i) : b; }

  // ---------------------------------------------------------------- zip reading (central directory first, members on demand)
  // read(start, end) -> Promise<Uint8Array> reads a byte range of the file; nothing is loaded that is not needed.
  async function openZip(name, size, read) {
    if (size < 22) throw new ZipProblem('not_zip', 'file too small');
    var tailLen = Math.min(size, 65557);
    var tail = await read(size - tailLen, size);
    var dv = new DataView(tail.buffer, tail.byteOffset, tail.byteLength);
    var e = -1;
    for (var i = tail.length - 22; i >= 0; i--) { if (dv.getUint32(i, true) === 0x06054b50) { e = i; break; } }
    if (e < 0) throw new ZipProblem('not_zip', 'no zip directory found (is it a zip file?)');
    var count = dv.getUint16(e + 10, true), cdSize = dv.getUint32(e + 12, true), cdOff = dv.getUint32(e + 16, true);
    if (count === 0xFFFF || cdSize === 0xFFFFFFFF || cdOff === 0xFFFFFFFF) throw new ZipProblem('not_zip', 'zip64 is not supported');
    if (cdOff + cdSize > size) throw new ZipProblem('not_zip', 'the zip directory points outside the file (incomplete download?)');
    var cd = await read(cdOff, cdOff + cdSize);
    var cv = new DataView(cd.buffer, cd.byteOffset, cd.byteLength);
    var entries = [], p = 0, dec = new TextDecoder('utf-8');
    for (var k = 0; k < count; k++) {
      if (p + 46 > cd.length || cv.getUint32(p, true) !== 0x02014b50) throw new ZipProblem('not_zip', 'damaged zip directory');
      var flags = cv.getUint16(p + 8, true), method = cv.getUint16(p + 10, true);
      var crc = cv.getUint32(p + 16, true), csize = cv.getUint32(p + 20, true), usize = cv.getUint32(p + 24, true);
      var nl = cv.getUint16(p + 28, true), xl = cv.getUint16(p + 30, true), cl = cv.getUint16(p + 32, true), lho = cv.getUint32(p + 42, true);
      var fname = dec.decode(cd.subarray(p + 46, p + 46 + nl));
      p += 46 + nl + xl + cl;
      if (fname.endsWith('/')) continue;
      entries.push({ name: fname.split('/').pop(), full: fname, crc: crc, csize: csize, usize: usize, method: method, flags: flags, lho: lho });
    }
    var z = { name: name, stem: stemOf(name), size: size, entries: entries, byName: {}, byCrc: {} };
    entries.forEach(function (en) {
      if (!(en.name in z.byName)) z.byName[en.name] = en;
      if (!(en.crc in z.byCrc)) z.byCrc[en.crc] = en;
    });
    z.read = async function (en) {
      if (en.flags & 1) throw new ZipProblem('bad_compression', en.full + ': encrypted');
      var lh = await read(en.lho, Math.min(size, en.lho + 30));
      var lv = new DataView(lh.buffer, lh.byteOffset, lh.byteLength);
      if (lh.length < 30 || lv.getUint32(0, true) !== 0x04034b50) throw new ZipProblem('not_zip', en.full + ': damaged local header');
      var start = en.lho + 30 + lv.getUint16(26, true) + lv.getUint16(28, true);
      if (start + en.csize > size) throw new ZipProblem('not_zip', en.full + ': data runs past the end of the file (incomplete download?)');
      var raw = await read(start, start + en.csize);
      var out;
      if (en.method === 0) out = raw;
      else if (en.method === 8) {
        try { out = fflate.inflateSync(raw, { out: new Uint8Array(en.usize) }); }
        catch (err) { throw new ZipProblem('crc_error', en.full + ' (cannot be unpacked)'); }
      } else throw new ZipProblem('bad_compression', en.full + ': method ' + en.method);
      if (out.length !== en.usize || crc32(out) !== en.crc) throw new ZipProblem('crc_error', en.full);
      return out;
    };
    return z;
  }

  // ---------------------------------------------------------------- the game table
  function prepare(table) {
    table.games.forEach(function (g) {
      g._crcs = {}; g._ncrc = 0;
      g.files.forEach(function (f) { var c = parseInt(f[1], 16) >>> 0; if (!(c in g._crcs)) { g._crcs[c] = 1; g._ncrc++; } });
    });
    return table;
  }
  function say(table, lang, code, field, kw) {
    var m = table.messages[code][field || 'text'];
    var s = m[lang] || m.en;
    kw = kw || {};
    return s.replace(/\{(\w+)\}/g, function (_, k) { return k in kw ? String(kw[k]) : ''; });
  }

  // ---------------------------------------------------------------- pool: files of one game, found by CRC32
  function Pool(primary, others, allowMismatch) {
    this.zips = [primary].concat(others.filter(function (z) { return z !== primary; }));
    this.allowMismatch = !!allowMismatch;
    this.missing = []; this.mismatch = [];
  }
  Pool.prototype.get = async function (name, crc) {
    var i, z;
    if (crc !== null) {
      for (i = 0; i < this.zips.length; i++) { z = this.zips[i]; if (crc in z.byCrc) return z.read(z.byCrc[crc]); }
      for (i = 0; i < this.zips.length; i++) {
        z = this.zips[i];
        if (name in z.byName) {
          this.mismatch.push([name, crc, z.byName[name].crc, z.stem]);
          if (this.allowMismatch) return z.read(z.byName[name]);
          break;
        }
      }
      this.missing.push([name, crc]);
      return new Uint8Array(0);
    }
    for (i = 0; i < this.zips.length; i++) { z = this.zips[i]; if (name in z.byName) return z.read(z.byName[name]); }
    this.missing.push([name, null]);
    return new Uint8Array(0);
  };

  // ---------------------------------------------------------------- layout steps (what an .mra file does on a MiSTer)
  async function partBytes(pool, p) {
    if ('x' in p) return repeatBytes(fromHex(p.x), p.r || 1);
    var crc = ('c' in p) ? (parseInt(p.c, 16) >>> 0) : null;
    var d = await pool.get(p.n, crc);
    var off = p.o || 0, ln = p.l || (d.length - off);
    return repeatBytes(d.slice(off, off + ln), p.r || 1);
  }
  async function interleave(pool, step) {
    var width = step.i >> 3, parts = [], k;
    for (k = 0; k < step.p.length; k++) {
      var p = step.p[k];
      var digits = p.m.split('').map(Number).reverse();
      if (digits.length !== width) throw new Error('map ' + p.m + ' does not match output ' + width * 8);
      parts.push({ data: await partBytes(pool, p), digits: digits, n: digits.filter(function (d) { return d; }).length });
    }
    if (parts.some(function (q) { return q.data.length === 0; })) return new Uint8Array(0);
    var words = Math.floor(parts[0].data.length / parts[0].n);
    var out = new Uint8Array(words * width);
    parts.forEach(function (q) {
      if (q.data.length !== words * q.n) throw new Error('files of one interleave have different sizes');
      q.digits.forEach(function (d, pos) {
        if (!d) return;
        for (var j = 0, s = d - 1, o = pos; j < words; j++, s += q.n, o += width) out[o] = q.data[s];
      });
    });
    return out;
  }
  async function buildStream(game, pool) {
    var chunks = [], total = 0, bounds = { 0: 1 };
    for (var k = 0; k < game.steps.length; k++) {
      var st = game.steps[k];
      var b = ('i' in st) ? await interleave(pool, st) : await partBytes(pool, st);
      chunks.push(b); total += b.length; bounds[total - 64] = 1;
    }
    var out = concat(chunks);
    if (out.length > 64 && !pool.missing.length) {
      var names = ['Z80', 'OKI', 'graphics'];
      for (var i = 0; i < 3; i++) {
        var off = (out[i * 2] | (out[i * 2 + 1] << 8)) * 1024;
        if (!(off in bounds)) throw new Error('the header says the ' + names[i] + ' region starts at 0x' + off.toString(16) + ', but no step ends there: a ROM file has the wrong size');
      }
    }
    return out;
  }

  // ---------------------------------------------------------------- which game is this zip?
  function rank(zi, games, allCrcs) {
    var own = zi.byCrc, rows = [];
    games.forEach(function (g) {
      var usedOwn = 0, have = 0, missing = [], c;
      for (c in g._crcs) {
        var inOwn = (c in own);
        if (inOwn) usedOwn++;
        if (c in allCrcs) have++; else missing.push(+c);
      }
      if (usedOwn === 0 && g.set !== zi.stem) return;
      var nown = Object.keys(own).length;
      rows.push({ g: g, cov: have / g._ncrc, full: have === g._ncrc, nameEq: g.set === zi.stem, usedOwn: usedOwn,
                  ownFrac: nown ? usedOwn / nown : 0, missing: missing.sort(function (a, b) { return a - b; }) });
    });
    // same sort key as cps1convert.py; Array.prototype.sort is stable like Python's
    rows.sort(function (a, b) {
      return (a.full === b.full ? 0 : (a.full ? -1 : 1)) ||
             (Math.round(b.cov * 1000) - Math.round(a.cov * 1000)) ||
             (a.nameEq === b.nameEq ? 0 : (a.nameEq ? -1 : 1)) ||
             (b.ownFrac - a.ownFrac) || (b.usedOwn - a.usedOwn) || (a.g._ncrc - b.g._ncrc);
    });
    return rows;
  }

  // returns { code, kw, game, data (Uint8Array, only for ok/renamed), size, crc }
  async function convertOne(zi, zips, table, lang, allowMismatch) {
    var pool = new Pool(zi, zips, allowMismatch), allCrcs = {};
    pool.zips.forEach(function (z) { for (var c in z.byCrc) allCrcs[c] = 1; });
    var rows = rank(zi, table.games, allCrcs);
    if (!rows.length) return { code: 'unknown_set', kw: {} };
    var r = rows[0], g = r.g;
    var base = { game: g.title + ' [' + g.set + ']', set: zi.stem, mra: g.set, mame: table.mame_version };
    if (!g.supported) return { code: 'qsound', kw: base, game: g };
    if (!r.full && !allowMismatch) {
      var absent = {}; r.missing.forEach(function (c) { absent[c] = 1; });
      var files = g.files.filter(function (f) { return (parseInt(f[1], 16) >>> 0) in absent; });
      var near = [];
      files.forEach(function (f) {
        for (var i = 0; i < pool.zips.length; i++) {
          var z = pool.zips[i];
          if (f[0] in z.byName) { near.push(f[0] + ' (' + hex8(z.byName[f[0]].crc) + ' instead of ' + f[1] + ')'); break; }
        }
      });
      if (near.length) return { code: 'wrong_version', kw: Object.assign({ files: near.join(', ') }, base), game: g };
      var have = {}; pool.zips.forEach(function (z) { have[z.stem] = 1; });
      var parents = g.zips.filter(function (p) { return !(stemOf(p) in have); });
      var ptxt = '';
      if (parents.length && !(g.zips.length === 1 && g.zips[0] === zi.stem + '.zip')) ptxt = say(table, lang, 'missing_parent', 'text', { zips: parents.join(', ') });
      var seen = {}, names = files.map(function (f) { return f[0]; }).filter(function (n) { return seen[n] ? false : (seen[n] = 1); });
      return { code: 'missing_files', kw: Object.assign({ n: r.missing.length, total: g._ncrc, files: names.join(', '), parents: ptxt }, base), game: g };
    }
    var data;
    try { data = await buildStream(g, pool); }
    catch (e) {
      if (e instanceof ZipProblem) return { code: e.code, kw: Object.assign({ detail: e.detail }, base), game: g };
      return { code: 'error', kw: Object.assign({ detail: String(e.message || e) }, base), game: g };
    }
    if (pool.missing.length) {
      return { code: 'missing_files', kw: Object.assign({ n: pool.missing.length, total: g._ncrc, files: pool.missing.map(function (m) { return m[0]; }).join(', '), parents: '' }, base), game: g };
    }
    var out = concat([data, fromHex(g.trailer)]);
    if (out.length > MAX_CONTAINER) return { code: 'too_big', kw: Object.assign({ size: out.length }, base), game: g };
    return { code: g.set === zi.stem ? 'ok' : 'renamed', kw: base, game: g, data: out, size: out.length, crc: crc32(out) };
  }

  function safeName(s) { return s.replace(/[<>:"\/\\|?*\x00-\x1f]/g, '-'); }
  function outName(game, stem, names) { return safeName(names === 'set' ? stem : game.fname + ' [' + stem + ']') + '.cps1'; }

  // ---------------------------------------------------------------- "all as zip": a plain stored zip, written in the browser
  function makeZips(files, limit) {
    // files: [{name, blob|data, size, crc}] -> array of Blobs, each below `limit` bytes (no zip64 needed)
    limit = limit || 3.5e9;
    var groups = [], cur = [], curSize = 0;
    files.forEach(function (f) {
      var add = f.size + 200 + f.name.length * 2;
      if (cur.length && curSize + add > limit) { groups.push(cur); cur = []; curSize = 0; }
      cur.push(f); curSize += add;
    });
    if (cur.length) groups.push(cur);
    var d = new Date();
    var dosTime = (d.getHours() << 11) | (d.getMinutes() << 5) | (d.getSeconds() >> 1);
    var dosDate = ((d.getFullYear() - 1980) << 9) | ((d.getMonth() + 1) << 5) | d.getDate();
    var enc = new TextEncoder();
    return groups.map(function (grp) {
      var parts = [], central = [], off = 0;
      grp.forEach(function (f) {
        var nm = enc.encode(f.name);
        var lh = new Uint8Array(30 + nm.length), v = new DataView(lh.buffer);
        v.setUint32(0, 0x04034b50, true); v.setUint16(4, 20, true); v.setUint16(6, 0x0800, true); v.setUint16(8, 0, true);
        v.setUint16(10, dosTime, true); v.setUint16(12, dosDate, true); v.setUint32(14, f.crc >>> 0, true);
        v.setUint32(18, f.size, true); v.setUint32(22, f.size, true); v.setUint16(26, nm.length, true); v.setUint16(28, 0, true);
        lh.set(nm, 30);
        var ch = new Uint8Array(46 + nm.length), c = new DataView(ch.buffer);
        c.setUint32(0, 0x02014b50, true); c.setUint16(4, 20, true); c.setUint16(6, 20, true); c.setUint16(8, 0x0800, true); c.setUint16(10, 0, true);
        c.setUint16(12, dosTime, true); c.setUint16(14, dosDate, true); c.setUint32(16, f.crc >>> 0, true);
        c.setUint32(20, f.size, true); c.setUint32(24, f.size, true); c.setUint16(28, nm.length, true); c.setUint32(42, off, true);
        ch.set(nm, 46);
        central.push(ch);
        parts.push(lh, f.blob || f.data);
        off += lh.length + f.size;
      });
      var cdSize = central.reduce(function (a, b) { return a + b.length; }, 0);
      var end = new Uint8Array(22), e = new DataView(end.buffer);
      e.setUint32(0, 0x06054b50, true); e.setUint16(8, grp.length, true); e.setUint16(10, grp.length, true);
      e.setUint32(12, cdSize, true); e.setUint32(16, off, true);
      return new Blob(parts.concat(central, [end]), { type: 'application/zip' });
    });
  }

  var api = { ZipProblem: ZipProblem, openZip: openZip, prepare: prepare, say: say, convertOne: convertOne, outName: outName,
              crc32: crc32, hex8: hex8, makeZips: makeZips, stemOf: stemOf };
  if (typeof module !== 'undefined' && module.exports) module.exports = api; else root.CPS1Core = api;
})(typeof self !== 'undefined' ? self : this);
