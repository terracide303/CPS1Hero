# SPDX-License-Identifier: GPL-3.0-or-later
"""Tests with synthetic data only (random bytes, no game data). Run:  python3 -m unittest discover -s tests -v"""
import base64, importlib.util, json, os, shutil, subprocess, sys, tempfile, unittest, zlib

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, HERE)
import fixtures

CLI = os.path.join(ROOT, 'cps1convert.py')
NODE = shutil.which('node')

def rb(path):
    with open(path, 'rb') as f:
        return f.read()

def rt(path):
    with open(path, encoding='utf-8') as f:
        return f.read()

def jl(path):
    with open(path, encoding='utf-8') as f:
        return json.load(f)

def run(cmd):
    return subprocess.run(cmd, capture_output=True, text=True, encoding='utf-8')

def load_module(path, name):
    spec = importlib.util.spec_from_file_location(name, path)
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m

class Synthetic(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.mkdtemp(prefix='cps1test')
        fixtures.make(cls.tmp)
        cls.games = os.path.join(cls.tmp, 'games.json')
        cls.expected = jl(os.path.join(cls.tmp, 'expected.json'))

    @classmethod
    def tearDownClass(cls):
        shutil.rmtree(cls.tmp, ignore_errors=True)

    def scen(self, name):
        return os.path.join(self.tmp, 'scenarios', name)

    # ---- the python command line tool
    def run_py(self, name, extra=()):
        self.n = getattr(self, 'n', 0) + 1
        out = os.path.join(self.tmp, 'out_py_%s_%d_%s' % (name, self.n, self.id().split('.')[-1]))
        rep = out + '.json'
        r = run([sys.executable, '-I', CLI, self.scen(name), '-o', out, '--games', self.games, '--lang', 'en', '--report', rep] + list(extra))
        return r, out, jl(rep)

    def test_python_statuses_and_bytes(self):
        for name, want in self.expected.items():
            with self.subTest(scenario=name):
                r, out, rep = self.run_py(name)
                got = {x['zip']: x['status'] for x in rep}
                self.assertEqual(got, want, r.stdout + r.stderr)
                for x in rep:
                    if x['out']:
                        exp = rb(os.path.join(self.tmp, 'expected', x['set'] + '.cps1'))
                        self.assertEqual(rb(os.path.join(out, x['out'])), exp, x['zip'])

    def test_output_names(self):
        r, out, rep = self.run_py('good')
        names = sorted(x['out'] for x in rep if x['out'])
        self.assertEqual(names, ['Test Game (Clone 900202) [testclone].cps1', 'Test and Game- The -Fake- (World 900101) [oldname].cps1',
                                 'Test and Game- The -Fake- (World 900101) [testgame].cps1'])
        r, out, rep = self.run_py('good', ['--names', 'set'])
        self.assertEqual(sorted(os.listdir(out)), ['oldname.cps1', 'testclone.cps1', 'testgame.cps1'])

    def test_trailer_is_last_64_bytes(self):
        r, out, rep = self.run_py('good', ['--names', 'set'])
        d = rb(os.path.join(out, 'testgame.cps1'))
        t = d[-64:]
        self.assertEqual(t[:9], b'CPS1META\x01')
        self.assertEqual(t[10:13], bytes([0xff, 0xf4, 0x9f]))     # DIP defaults from the .mra
        self.assertEqual(t[13], 2)                                  # players
        self.assertEqual(t[14], 3)                                  # buttons
        self.assertTrue(t[16] & 0x80 and t[17] & 0x80 and t[18] & 0x80 and t[23] & 0x80)   # free play, flip, difficulty, test found
        self.assertEqual(t[24:64].rstrip(b'\0'), b'Test & Game: The "Fake" (World 900101)'[:39])

    def test_messages_explain(self):
        r, out, rep = self.run_py('noparent')
        self.assertIn('testgame.zip', r.stdout)                     # names the parent zip to add
        r, out, rep = self.run_py('wrongversion')
        self.assertIn('MAME 0282', r.stdout)
        r, out, rep = self.run_py('damaged')
        self.assertIn('badcrc.zip', r.stdout)
        self.assertIn('CRC', r.stdout)
        r, out, rep = self.run_py('qsound')
        self.assertIn('QSound', r.stdout)
        r, out, rep = self.run_py('archives')
        self.assertIn('Unpack', r.stdout.replace('unpack', 'Unpack'))

    def test_dutch(self):
        r = run([sys.executable, '-I', CLI, self.scen('qsound'), '-o', os.path.join(self.tmp, 'o_nl'), '--games', self.games, '--lang', 'nl'])
        self.assertIn('Niet ondersteund', r.stdout)

    def test_refuses_git_tree(self):
        g = tempfile.mkdtemp(prefix='cps1git')
        try:
            os.mkdir(os.path.join(g, '.git'))
            r = run([sys.executable, '-I', CLI, self.scen('good'), '-o', os.path.join(g, 'x'), '--games', self.games])
            self.assertEqual(r.returncode, 2)
            self.assertIn('git', r.stderr)
        finally:
            shutil.rmtree(g)

    def test_dry_run_writes_nothing(self):
        out = os.path.join(self.tmp, 'dry')
        r = run([sys.executable, '-I', CLI, self.scen('good'), '-o', out, '--games', self.games, '--dry-run'])
        self.assertFalse(os.path.exists(out), r.stdout)

    # ---- the browser converter core, run in node
    @unittest.skipUnless(NODE, 'node not installed')
    def test_node_matches_expected(self):
        for name, want in self.expected.items():
            with self.subTest(scenario=name):
                out = os.path.join(self.tmp, 'out_js_' + name)
                rep = os.path.join(self.tmp, 'rep_js_%s.json' % name)
                r = run([NODE, os.path.join(HERE, 'node_convert.js'), self.scen(name), out, '--games', self.games, '--report', rep])
                self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
                got = {x['zip']: x['status'] for x in jl(rep)}
                self.assertEqual(got, want)
                for x in jl(rep):
                    if x.get('out'):
                        exp = rb(os.path.join(self.tmp, 'expected', x['set'] + '.cps1'))
                        self.assertEqual(rb(os.path.join(out, x['out'])), exp)

    @unittest.skipUnless(NODE, 'node not installed')
    def test_node_zip_writer(self):
        script = r"""
const core = require(process.argv[1]);
const a = Buffer.from('hello world'), b = Buffer.alloc(5000, 7);
const files = [a, b].map((d, i) => ({ name: 'f' + i + '.cps1', data: new Uint8Array(d), size: d.length, crc: core.crc32(new Uint8Array(d)) }));
const z = core.makeZips(files);
z[0].arrayBuffer().then(ab => process.stdout.write(Buffer.from(ab).toString('base64')));
"""
        r = run([NODE, '-e', script, os.path.join(ROOT, 'docs', 'convert', 'cps1core.js')])
        self.assertEqual(r.returncode, 0, r.stderr)
        import io, zipfile
        z = zipfile.ZipFile(io.BytesIO(base64.b64decode(r.stdout)))
        self.assertIsNone(z.testzip())
        self.assertEqual(z.read('f0.cps1'), b'hello world')
        self.assertEqual(z.read('f1.cps1'), bytes([7]) * 5000)


class RealTable(unittest.TestCase):
    """Checks on the real game table (made from the jtbin .mra files): structure only, no game data involved."""
    @classmethod
    def setUpClass(cls):
        cls.table = jl(os.path.join(ROOT, 'data', 'games.json'))

    def test_counts(self):
        g = self.table['games']
        self.assertEqual(len(g), 178)
        self.assertEqual(sum(1 for x in g if x['supported']), 159)

    def test_every_supported_game_is_complete(self):
        for g in self.table['games']:
            self.assertTrue(g['files'], g['set'])
            for n, c in g['files']:
                self.assertRegex(c, r'^[0-9a-f]{8}$')
            if g['supported']:
                self.assertEqual(len(bytes.fromhex(g['trailer'])), 64, g['set'])
                self.assertEqual(bytes.fromhex(g['trailer'])[:9], b'CPS1META\x01')
                self.assertEqual(len(bytes.fromhex(g['steps'][0]['x'])), 64, g['set'])   # step 0 is the 64-byte header
                self.assertTrue(g['fname'] and not any(ch in g['fname'] for ch in '<>:"/\\|?*&'), g['fname'])

    def test_no_rom_data_in_table(self):
        # the biggest literal in the table is the 64-byte header or a short padding value, never real data
        for g in self.table['games']:
            for st in g.get('steps', []):
                for p in ([st] if 'i' not in st else st['p']):
                    if 'x' in p:
                        self.assertLessEqual(len(p['x']) // 2, 64)

    def test_embedded_copy_equals_games_json(self):
        cli = load_module(CLI, 'cps1convert')
        embedded = zlib.decompress(base64.b64decode(cli._GAMES_Z85)).decode('utf-8')
        self.assertEqual(embedded, rt(os.path.join(ROOT, 'data', 'games.json')))

    def test_games_js_equals_games_json(self):
        js = rt(os.path.join(ROOT, 'docs', 'convert', 'games.js'))
        j = rt(os.path.join(ROOT, 'data', 'games.json')).rstrip('\n')
        self.assertTrue(js.endswith('window.CPS1_GAMES = ' + j + ';\n'))

    def test_games_md_up_to_date(self):
        r = run([sys.executable, '-I', os.path.join(ROOT, 'scripts', 'gen_gamesmd.py'), '--check'])
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)

    def test_safe_title(self):
        g = load_module(os.path.join(ROOT, 'scripts', 'gen_games.py'), 'gen_games')
        self.assertEqual(g.safe_title('Quiz &amp; Dragons: Capcom Quiz Game (USA 920701)'), 'Quiz and Dragons- Capcom Quiz Game (USA 920701)')
        self.assertEqual(g.safe_title('What?  A  "test"/x.'), 'What- A -test--x')

    def test_cli_list(self):
        r = run([sys.executable, '-I', CLI, '--list'])
        self.assertEqual(r.returncode, 0)
        self.assertIn('Final Fight', r.stdout)
        self.assertIn('159 supported, 19 not supported', r.stdout)

if __name__ == '__main__':
    unittest.main()
