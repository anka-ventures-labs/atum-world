"""Sheets of godot/stage.gd drawn in a page, as a browser draws them: python page.py SHEETS.json OUT_DIR

A browser is not the simple renderer of a desktop. It is WebGL 2, and a page mends five faults of that renderer on the way to the
graphics card (tools/play/web/renderer.js). So what a browser shows of somebody can only be seen in one. This packs the stage, the
shaders as a build for a browser turns them, and the parts of the people named, starts Godot's own player for the web in a Chromium
that nobody sees, and takes the pictures that stage.gd hands the page.

Environment: ATUM_HUMANS; GODOT, a Godot 4 binary, to pack with; STAGE_WEB, a project with addons/anka_world whose shaders
display/simple_files.gd has turned; WEB_TEMPLATE, Godot's web_nothreads_release.zip of that same version (in its export templates);
and `node` with playwright and a Chromium. Without a graphics card Chromium draws with SwiftShader: slowly, and the same picture.

Prints what the page said of itself: which graphics card, and how many shaders renderer.js mended (`light`) or did not know (`strange`).
"""
import json
import os
import shutil
import subprocess
import sys
import zipfile

HERE = os.path.dirname(os.path.abspath(__file__))
PRESET = '''[preset.0]
name="Web"
platform="Web"
runnable=true
export_filter="all_resources"
include_filter="*.json"
exclude_filter=""
[preset.0.options]
variant/thread_support=false
vram_texture_compression/for_desktop=true
vram_texture_compression/for_mobile=false
'''
PAGE = '''<!doctype html><meta charset="utf-8"><title>stage</title><canvas id="canvas" width="64" height="64"></canvas>
<script src="renderer.js"></script><script src="godot.js"></script>
<script>
const engine = new Engine({ executable: 'godot', mainPack: 'game.pck', canvasResizePolicy: 0, args: %s,
  onPrint: (...a) => console.log('GODOT', ...a), onPrintError: (...a) => console.error('GODOT', ...a) })
engine.startGame().catch((e) => console.error('GODOT did not start', String(e)))
</script>
'''
SEEN = r'''const { chromium } = require('playwright'); const http = require('http'); const fs = require('fs'); const path = require('path')
const [dir, out, seconds] = process.argv.slice(2)
const kinds = { '.html': 'text/html', '.js': 'text/javascript', '.wasm': 'application/wasm' }
const server = http.createServer((ask, give) => {
  const name = decodeURIComponent(ask.url.split('?')[0]); const file = path.join(dir, name === '/' ? 'index.html' : name)
  fs.readFile(file, (error, data) => { give.writeHead(error ? 404 : 200, { 'Content-Type': kinds[path.extname(file)] || 'application/octet-stream' }); give.end(error ? '' : data) })
})
server.listen(0, '127.0.0.1', async () => {
  const browser = await chromium.launch({ args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] })
  const page = await browser.newPage({ acceptDownloads: true })
  let finish; const end = new Promise((ok) => { finish = ok }); const said = []; const saves = []
  page.on('console', (m) => { said.push(m.text()); if (m.text().includes('STAGE DONE')) finish('done') })
  page.on('pageerror', (e) => said.push('PAGE ERROR ' + e.message))
  // A page that is gone will not say that it is done: a Chromium without a graphics card has died after the last picture, and was waited for half an hour.
  page.on('crash', () => finish('crashed')); page.on('close', () => finish('closed')); browser.on('disconnected', () => finish('gone'))
  page.on('download', (d) => saves.push(d.saveAs(path.join(out, d.suggestedFilename()))))
  await page.goto(`http://127.0.0.1:${server.address().port}/`)
  const how = await Promise.race([end, new Promise((ok) => setTimeout(() => ok('late'), seconds * 1000))])
  await new Promise((ok) => setTimeout(ok, 500)); await Promise.all(saves)
  const mended = await page.evaluate(() => window.atumRenderer).catch(() => null)
  const card = await page.evaluate(() => { const gl = document.createElement('canvas').getContext('webgl2'); const e = gl && gl.getExtension('WEBGL_debug_renderer_info'); return gl ? (e ? gl.getParameter(e.UNMASKED_RENDERER_WEBGL) : 'WebGL 2') : 'no WebGL 2' }).catch(() => 'unknown')
  console.log(JSON.stringify({ how, mended, card, said: said.slice(-40) }))
  await browser.close().catch(() => {}); server.close()
})
'''


def needed(library, sheets):
    """The files of a library that the people on these sheets are made of: their parts, the pictures on them, the clips of both sets."""
    parts, pictures = [], []
    for sheet in sheets.values():
        for look in [sheet['who']] if 'who' in sheet else [one['who'] for one in sheet.get('people', [])]:
            name = look['body']; words = [name, 'lashes', 'strands', look.get('hair', ''), *(look[k] for k in ('under', 'top', 'over', 'legs', 'feet', 'bag') if k in look), *look.get('wear', [])]
            parts += [f for f in os.listdir(os.path.join(library, 'game')) if f.startswith('clips.') or f.split('.')[-2] == name and (f.startswith('body.') or f.split('.')[1] in words)]
            pictures += [f for f in os.listdir(os.path.join(library, 'textures')) if f.endswith('.webp') and any(f.startswith(w+'_') for w in words if w)]
    return sorted(set(parts)), sorted(set(pictures))


def draw(sheets, into, seconds=1800):
    """Draws `sheets`, as stage.gd reads them, in a page. Gives what the page said of itself; the pictures are in `into`."""
    root = os.path.join(os.environ.get('ATUM_HUMANS') or os.path.expanduser('~/.local/share/atum-world/humans'), ''); godot = os.environ['GODOT'].split(); stage = os.environ['STAGE_WEB']          # GODOT only packs here, without a picture
    work = root+'work/page/'; game, site, kept = work+'game/', work+'site/', work+'game/library/'
    shutil.rmtree(work, ignore_errors=True); shutil.copytree(stage, game, symlinks=False, ignore=shutil.ignore_patterns('.godot')); os.makedirs(kept+'game'); os.makedirs(kept+'textures'); os.makedirs(site); os.makedirs(into, exist_ok=True)
    parts, pictures = needed(root+'library', sheets)
    for f in parts: shutil.copy(root+'library/game/'+f, kept+'game/'+f)
    shutil.copy(root+'library/looks.json', kept+'looks.json'); shutil.copy(root+'library/textures/tones.json', kept+'textures/tones.json')
    # A game brings its pictures packed (pack.gd). They are packed anew for this page, from the pictures as they are today: a packed one
    # that is older than its picture is a warning on a desktop, where the picture lies beside it, and somebody's whole skin in a page.
    loose = pictures
    for f in loose: shutil.copy(root+'library/textures/'+f, kept+'textures/'+f)
    quiet = dict(stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, errors='replace')
    if loose:
        q = subprocess.run([*godot, '--headless', '--path', game, '--script', os.path.join(HERE, 'godot', 'pack.gd'), '--', kept.rstrip('/'), 'game', *('texture.'+f[:-5] for f in loose)], **quiet)
        if q.returncode or not all(os.path.exists(kept+'game/texture.'+f[:-5]+'.res') for f in loose): raise SystemExit('the pictures could not be packed: '+q.stdout[-800:])
        for f in loose: os.remove(kept+'textures/'+f)
    shutil.copy(os.path.join(HERE, 'godot', 'stage.gd'), game+'stage.gd'); json.dump(sheets, open(game+'sheets.json', 'w')); open(game+'export_presets.cfg', 'w').write(PRESET)
    # Godot's player for the web takes no --script: the stage becomes the page's own main loop, beside a scene that holds nothing.
    open(game+'page_stage'+'.gd', 'w').write('class_name PageStage\nextends "res://stage.gd"\n'); open(game+'page.tscn', 'w').write('[gd_scene format=3]\n\n[node name="Page" type="Node"]\n')
    settings = open(game+'project.godot').read(); assert settings.count('[application]\n') == 1, 'the stage has no [application] to start from'
    open(game+'project.godot', 'w').write(settings.replace('[application]\n', '[application]\nrun/main_loop_type="PageStage"\nrun/main_scene="res://page.tscn"\n'))
    q = subprocess.run([*godot, '--headless', '--path', game, '--export-pack', 'Web', os.path.abspath(site+'game.pck')], **quiet)
    if not os.path.exists(site+'game.pck'): raise SystemExit('nothing was packed for the page: '+q.stdout[-1200:])
    with zipfile.ZipFile(os.environ['WEB_TEMPLATE']) as z:
        for f in ('godot.js', 'godot.wasm', 'godot.audio.worklet.js', 'godot.audio.position.worklet.js'): open(site+f, 'wb').write(z.read(f))
    shutil.copy(os.path.join(HERE, '..', 'play', 'web', 'renderer.js'), site+'renderer.js')
    open(site+'index.html', 'w').write(PAGE % json.dumps(['--', 'res://library', 'game', 'res://sheets.json', 'user://']))
    open(work+'seen.cjs', 'w').write(SEEN)
    where = subprocess.run(['npm', 'root', '-g'], stdout=subprocess.PIPE, text=True).stdout.strip()
    q = subprocess.run(['node', work+'seen.cjs', site, into, str(seconds)], env={**os.environ, 'NODE_PATH': os.pathsep.join(p for p in (os.environ.get('NODE_PATH'), where) if p)}, **quiet)
    line = [l for l in q.stdout.split('\n') if l.startswith('{')]
    if not line: raise SystemExit('the page did not answer: '+q.stdout[-1500:])
    told = json.loads(line[-1]); missing = [n for n in sheets if not os.path.exists(os.path.join(into, n+'.png'))]
    if missing: raise SystemExit('the page ended ('+told['how']+') and did not draw '+', '.join(missing)+': '+'\n'.join(told['said'][-25:]))
    return told          # with every picture there, a page that died or was slow to say so is no failure: `how` says which


if __name__ == '__main__':
    if len(sys.argv) < 3: raise SystemExit(__doc__)
    told = draw(json.load(open(sys.argv[1])), sys.argv[2])
    print('drawn by', told['card']); print('mended on the way:', told['mended'])
