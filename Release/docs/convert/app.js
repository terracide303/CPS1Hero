// SPDX-License-Identifier: GPL-3.0-or-later
// The page of the CPS1 converter. All work happens in this browser tab: files are read from your disk, nothing is sent anywhere.
(function () {
  'use strict';
  var core = window.CPS1Core;
  var table = core.prepare(window.CPS1_GAMES);
  var supported = table.games.filter(function (g) { return g.supported; }).length;

  var UI = {
    en: {
      title: 'CPS1 converter',
      lead: 'This turns your own MAME CPS1 zip files into .cps1 files for the CPS1 core on the Icepi Zero 45F. Drop the zips or a whole folder below, then copy the results to the SD card.',
      privacy: 'Everything happens in your browser, on your computer. Your files are not uploaded.',
      drop1: 'Drop your MAME zip files or a whole folder here',
      drop2: 'One zip per game, as MAME has them (for example ffight.zip). Clone sets (like sf2ce) need their parent zip (sf2) in the same drop.',
      pickFiles: 'Choose zip files...', pickFolder: 'Choose a folder...',
      names: 'File names:', nameTitle: 'Title [zipname].cps1  (Final Fight (World, set 1) [ffight].cps1)', nameSet: 'zipname.cps1  (ffight.cps1)',
      dlAll: 'Download all as zip', saveDir: 'Save into a folder (for example the SD card)...', again: 'Start over',
      colFile: 'Your file', colStatus: 'Result', colGame: 'Game', download: 'Download',
      reading: 'Reading {n} files...', working: 'Converting {i} of {n}: {name}',
      summary: '{ok} of {n} zips converted.', summaryNone: 'No game could be converted.', summaryBad: '{bad} could not be converted (see below).',
      ignoredNote: '{k} other files were ignored (not zip files).',
      dlNote: 'Put the .cps1 files on the SD card, for example in a folder /games. They contain the games, so keep them for yourself.',
      zipParts: 'The result is split into {k} zip files (each one stays under 3.5 GB).',
      saved: 'Saved {n} files.', saveFail: 'Could not save: {e}',
      foot: 'This converter knows {s} CPS1 games (names as in MAME 0.{v}). It contains no game data, only the rules for which file goes where. Source and licence: GPL-3.0.',
      linkReadme: 'Project page', linkHelp: 'Step-by-step help', linkGames: 'Supported games'
    },
    nl: {
      title: 'CPS1-converter',
      lead: 'Dit zet je eigen MAME CPS1-zipbestanden om naar .cps1-bestanden voor de CPS1-core op de Icepi Zero 45F. Sleep de zips of een hele map hieronder, en kopieer het resultaat daarna naar de SD-kaart.',
      privacy: 'Alles gebeurt in je browser, op je eigen computer. Je bestanden worden niet geüpload.',
      drop1: 'Sleep je MAME-zipbestanden of een hele map hierheen',
      drop2: 'Een zip per game, zoals MAME ze heeft (bijvoorbeeld ffight.zip). Clone-sets (zoals sf2ce) hebben hun parent-zip (sf2) nodig in dezelfde sleepactie.',
      pickFiles: 'Kies zipbestanden...', pickFolder: 'Kies een map...',
      names: 'Bestandsnamen:', nameTitle: 'Titel [zipnaam].cps1  (Final Fight (World, set 1) [ffight].cps1)', nameSet: 'zipnaam.cps1  (ffight.cps1)',
      dlAll: 'Alles downloaden als zip', saveDir: 'Opslaan in een map (bijvoorbeeld de SD-kaart)...', again: 'Opnieuw beginnen',
      colFile: 'Jouw bestand', colStatus: 'Resultaat', colGame: 'Game', download: 'Download',
      reading: '{n} bestanden lezen...', working: 'Omzetten {i} van {n}: {name}',
      summary: '{ok} van {n} zips omgezet.', summaryNone: 'Er kon geen enkele game worden omgezet.', summaryBad: '{bad} konden niet worden omgezet (zie hieronder).',
      ignoredNote: '{k} andere bestanden zijn genegeerd (geen zipbestanden).',
      dlNote: 'Zet de .cps1-bestanden op de SD-kaart, bijvoorbeeld in een map /games. Ze bevatten de games, dus houd ze voor jezelf.',
      zipParts: 'Het resultaat is verdeeld over {k} zipbestanden (elk blijft onder 3,5 GB).',
      saved: '{n} bestanden opgeslagen.', saveFail: 'Opslaan lukte niet: {e}',
      foot: 'Deze converter kent {s} CPS1-games (namen zoals in MAME 0.{v}). Er zit geen gamedata in, alleen de regels welk bestand waar komt. Broncode en licentie: GPL-3.0.',
      linkReadme: 'Projectpagina', linkHelp: 'Stap-voor-stap uitleg', linkGames: 'Ondersteunde games'
    }
  };
  var lang = (localStorageGet('cps1lang') || (navigator.language || 'en').slice(0, 2)) === 'nl' ? 'nl' : 'en';
  function localStorageGet(k) { try { return localStorage.getItem(k); } catch (e) { return null; } }
  function localStorageSet(k, v) { try { localStorage.setItem(k, v); } catch (e) { /* private window: fine */ } }
  function t(k, kw) { var s = UI[lang][k]; return s.replace(/\{(\w+)\}/g, function (_, n) { return kw && n in kw ? kw[n] : ''; }); }
  function $(id) { return document.getElementById(id); }
  function human(n) { return (n / 1048576).toFixed(1) + ' MB'; }

  var state = { files: [], results: [], busy: false, ignored: 0 };

  function applyLang() {
    document.documentElement.lang = lang;
    document.querySelectorAll('[data-i]').forEach(function (el) {
      var k = el.getAttribute('data-i');
      if (k === 'foot') el.textContent = t('foot', { s: supported, m: 'MAME', v: table.mame_version.replace(/^0+/, '') });
      else if (UI[lang][k] !== undefined) el.textContent = UI[lang][k];
    });
    $('lang-en').setAttribute('aria-pressed', lang === 'en'); $('lang-nl').setAttribute('aria-pressed', lang === 'nl');
    render();
  }

  // ------------------------------------------------------------ collecting files (files, folders, drag and drop)
  function readEntries(reader) {
    return new Promise(function (res, rej) { reader.readEntries(res, rej); });
  }
  async function walkEntry(entry, out) {
    if (entry.isFile) {
      await new Promise(function (res) { entry.file(function (f) { out.push(f); res(); }, function () { res(); }); });
    } else if (entry.isDirectory) {
      var r = entry.createReader(), batch;
      do { batch = await readEntries(r); for (var i = 0; i < batch.length; i++) await walkEntry(batch[i], out); } while (batch.length);
    }
  }
  async function filesFromDrop(dt) {
    var out = [];
    if (dt.items && dt.items.length && dt.items[0].webkitGetAsEntry) {
      var entries = [];
      for (var i = 0; i < dt.items.length; i++) { var e = dt.items[i].webkitGetAsEntry(); if (e) entries.push(e); }
      for (var j = 0; j < entries.length; j++) await walkEntry(entries[j], out);
    } else { out = Array.prototype.slice.call(dt.files); }
    return out;
  }
  function addFiles(list) {
    list.forEach(function (f) {
      if (f.name.indexOf('._') === 0 || f.name === '.DS_Store') return;   // macOS resource-fork files
      var key = f.name + '|' + f.size;
      if (state.files.some(function (x) { return x.key === key; })) return;
      state.files.push({ key: key, file: f });
    });
  }

  // ------------------------------------------------------------ converting
  function reader(file) { return function (s, e) { return file.slice(s, e).arrayBuffer().then(function (b) { return new Uint8Array(b); }); }; }
  function tick() { return new Promise(function (r) { setTimeout(r, 0); }); }

  async function run() {
    if (state.busy) return;
    state.busy = true; state.results = []; state.ignored = 0;
    $('results').hidden = true; $('summary').hidden = true; $('progress').hidden = false; $('options').hidden = false;
    var names = $('names').value;
    var zips = [], all = [];
    $('progress-text').textContent = t('reading', { n: state.files.length });
    for (var i = 0; i < state.files.length; i++) {
      var f = state.files[i].file, low = f.name.toLowerCase();
      if (low.endsWith('.zip')) {
        try { var z = await core.openZip(f.name, f.size, reader(f)); zips.push({ f: f, z: z }); all.push(z); }
        catch (e) { state.results.push({ name: f.name, code: e.code || 'not_zip', kw: { detail: e.detail || String(e) } }); }
      } else if (/\.(7z|rar|tar|gz|tgz|bz2|xz|lzh|zipx)$/.test(low)) {
        state.results.push({ name: f.name, code: 'not_zip_ext', kw: { ext: low.slice(low.lastIndexOf('.')) } });
      } else state.ignored++;
    }
    var total = state.results.length + zips.length;
    for (var n = 0; n < zips.length; n++) {
      var zi = zips[n];
      $('bar-fill').style.width = Math.round(100 * n / Math.max(1, zips.length)) + '%';
      $('progress-text').textContent = t('working', { i: n + 1, n: zips.length, name: zi.f.name });
      await tick();
      var r;
      try { r = await core.convertOne(zi.z, all, table, lang); }
      catch (e) { r = { code: e.code || 'error', kw: { detail: e.detail || String(e.message || e) } }; }
      var item = { name: zi.f.name, code: r.code, kw: r.kw || {}, game: r.game };
      if (r.data) {
        item.out = core.outName(r.game, zi.z.stem, names);
        item.size = r.size; item.crc = r.crc;
        item.blob = new Blob([r.data], { type: 'application/octet-stream' });   // keep it as a Blob: the browser may park it on disk
      }
      state.results.push(item);
    }
    $('bar-fill').style.width = '100%';
    state.busy = false;
    $('progress').hidden = true;
    render();
  }

  // ------------------------------------------------------------ showing the result
  function kind(code) { return (code === 'ok' || code === 'renamed') ? 'ok' : (code === 'qsound' || code === 'unknown_set' ? 'warn' : 'bad'); }
  function render() {
    var res = state.results;
    if (!res.length) return;
    var ok = res.filter(function (r) { return r.blob; });
    var bad = res.length - ok.length;
    var s = ok.length ? t('summary', { ok: ok.length, n: res.length }) : t('summaryNone');
    if (bad && ok.length) s += ' ' + t('summaryBad', { bad: bad });
    $('summary-text').textContent = s;
    var note = t('dlNote');
    if (state.ignored) note = t('ignoredNote', { k: state.ignored }) + ' ' + note;
    $('dl-note').textContent = note;
    $('dl-all').hidden = !ok.length; $('dl-all').disabled = !ok.length;
    $('save-dir').hidden = !(ok.length && window.showDirectoryPicker);
    $('summary').hidden = false; $('results').hidden = false;
    var tb = $('rows'); tb.textContent = '';
    res.slice().sort(function (a, b) { return (a.blob ? 0 : 1) - (b.blob ? 0 : 1) || (a.name < b.name ? -1 : 1); }).forEach(function (r) {
      var tr = document.createElement('tr');
      var td1 = document.createElement('td'); td1.className = 'file'; td1.textContent = r.name; tr.appendChild(td1);
      var td2 = document.createElement('td');
      var b = document.createElement('span'); b.className = 'badge ' + kind(r.code);
      b.textContent = r.code === 'ok' ? 'OK' : core.say(table, lang, r.code, 'label');
      td2.appendChild(b);
      var kw = Object.assign({ detail: '', ext: '' }, r.kw);
      if (r.code !== 'ok') { var p = document.createElement('p'); p.className = 'why'; p.textContent = core.say(table, lang, r.code, 'text', kw); td2.appendChild(p); }
      tr.appendChild(td2);
      var td3 = document.createElement('td'); td3.className = 'game';
      if (r.game && r.blob) td3.textContent = r.game.title + ' (' + human(r.size) + ')';
      tr.appendChild(td3);
      var td4 = document.createElement('td'); td4.className = 'dl';
      if (r.blob) {
        var btn = document.createElement('button'); btn.type = 'button'; btn.textContent = t('download');
        btn.addEventListener('click', function () { download(r.blob, r.out); });
        td4.appendChild(btn);
      }
      tr.appendChild(td4);
      tb.appendChild(tr);
    });
  }
  function download(blob, name) {
    var url = URL.createObjectURL(blob), a = document.createElement('a');
    a.href = url; a.download = name; document.body.appendChild(a); a.click(); a.remove();
    setTimeout(function () { URL.revokeObjectURL(url); }, 60000);
  }
  function downloadAll() {
    var files = state.results.filter(function (r) { return r.blob; }).map(function (r) { return { name: r.out, blob: r.blob, size: r.size, crc: r.crc }; });
    var zips = core.makeZips(files);
    zips.forEach(function (z, i) { setTimeout(function () { download(z, zips.length === 1 ? 'cps1-games.zip' : 'cps1-games-part' + (i + 1) + '.zip'); }, i * 800); });
    if (zips.length > 1) $('dl-note').textContent = t('zipParts', { k: zips.length }) + ' ' + $('dl-note').textContent;
  }
  async function saveToFolder() {
    try {
      var dir = await window.showDirectoryPicker({ mode: 'readwrite' }), n = 0;
      for (var i = 0; i < state.results.length; i++) {
        var r = state.results[i]; if (!r.blob) continue;
        var fh = await dir.getFileHandle(r.out, { create: true }), w = await fh.createWritable();
        await w.write(r.blob); await w.close(); n++;
      }
      $('summary-text').textContent = t('saved', { n: n });
    } catch (e) { if (e && e.name !== 'AbortError') $('summary-text').textContent = t('saveFail', { e: String(e.message || e) }); }
  }

  // ------------------------------------------------------------ wiring
  async function onFiles(list) { addFiles(list); if (state.files.length) await run(); }
  var drop = $('drop');
  ['dragenter', 'dragover'].forEach(function (ev) { drop.addEventListener(ev, function (e) { e.preventDefault(); drop.classList.add('over'); }); });
  ['dragleave', 'drop'].forEach(function (ev) { drop.addEventListener(ev, function (e) { e.preventDefault(); drop.classList.remove('over'); }); });
  drop.addEventListener('drop', async function (e) { var l = await filesFromDrop(e.dataTransfer); onFiles(l); });
  window.addEventListener('dragover', function (e) { e.preventDefault(); });
  window.addEventListener('drop', function (e) { e.preventDefault(); });
  $('pick-files').addEventListener('click', function () { $('in-files').click(); });
  $('pick-folder').addEventListener('click', function () { $('in-folder').click(); });
  $('in-files').addEventListener('change', function (e) { onFiles(Array.prototype.slice.call(e.target.files)); e.target.value = ''; });
  $('in-folder').addEventListener('change', function (e) { onFiles(Array.prototype.slice.call(e.target.files)); e.target.value = ''; });
  $('dl-all').addEventListener('click', downloadAll);
  $('save-dir').addEventListener('click', saveToFolder);
  $('names').addEventListener('change', function () { if (state.files.length) run(); });
  $('reset').addEventListener('click', function () { state.files = []; state.results = []; $('results').hidden = true; $('summary').hidden = true; $('options').hidden = true; });
  $('lang-en').addEventListener('click', function () { lang = 'en'; localStorageSet('cps1lang', lang); applyLang(); });
  $('lang-nl').addEventListener('click', function () { lang = 'nl'; localStorageSet('cps1lang', lang); applyLang(); });
  drop.addEventListener('keydown', function (e) { if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); $('in-files').click(); } });
  applyLang();
  window.CPS1_APP = { run: run, state: state };   // handle for the browser self-test
})();
