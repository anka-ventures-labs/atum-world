// tools/play/web: the server and its packed copies over real HTTP, and the two scripts of the page on a graphics card made of words, with and without KHR_parallel_shader_compile.
import assert from 'node:assert/strict'
import { execFileSync } from 'node:child_process'
import { existsSync, mkdirSync, mkdtempSync, readdirSync, readFileSync, renameSync, rmSync, statSync, symlinkSync, writeFileSync } from 'node:fs'
import { createServer, request } from 'node:http'
import { tmpdir } from 'node:os'
import { dirname, join, relative } from 'node:path'
import { fileURLToPath } from 'node:url'
import vm from 'node:vm'
import { brotliDecompressSync } from 'node:zlib'
import { publish } from '../tools/play/web/publish.mjs'
import { handler, part, takes } from '../tools/play/web/serve.mjs'
import { OLD_HEAP_STEP, patchHeap } from '../tools/play/web/heap.mjs'
import { chooseChunk, connectAudio, hasBom, trackFailures } from '../tools/play/web/pack.mjs'

const web = join(dirname(fileURLToPath(import.meta.url)), '../tools/play/web')
{
  // Run the exported shell with a clock we can advance even after a failed download.
  const html = readFileSync(join(web, 'shell.html'), 'utf8')
  const shell = html.match(/<script>([\s\S]*?)<\/script>/)[1]
    .replace('$GODOT_CONFIG', '{}').replace('$GODOT_THREADS_ENABLED', 'false')
  const launch = async (fault = '') => {
    const bar = {}, say = {}, wait = { remove() { this.gone = true } }
    const timers = new Set()
    const tick = () => timers.forEach((fn) => fn())
    let starts = 0
    class Engine {
      static getMissingFeatures() { return fault === 'webgl' ? ['WebGL 2'] : [] }
      preloadFile() { return Promise.reject(new Error('boot.pck unavailable')) }
      async startGame({ onProgress }) {
        onProgress(2, 5)
        tick()
        assert.match(say.textContent, /40 %/)
        if (fault === 'pack') throw new Error('Missing game data')
        if (fault === 'boot') return new Promise(() => {}) // main pack still travelling
        return this.start()
      }
      start() { starts++ }
    }
    const page = {
      document: { getElementById: (id) => ({ wait, bar, say })[id] },
      console: { error() {} }, Engine, atumAhead: { all: 0, done: 0 },
      atumSteady: { once: async () => null },
      atumPieces: fault === 'boot' ? { 'boot.pck': [['boot.pck.00', 10]] } : {},
      setInterval: (fn) => { timers.add(fn); return fn }, clearInterval: (fn) => timers.delete(fn),
      requestAnimationFrame: (fn) => fn(), setTimeout: (fn) => fn(),
    }
    page.window = page
    delete page[fault]
    vm.runInNewContext(shell, page)
    await new Promise(setImmediate)
    tick()
    return { say, bar, wait, starts, active: timers.size }
  }
  for (const [fault, reason] of [
    ['pack', /Missing game data/], ['webgl', /WebGL 2/], ['Engine', /engine/i],
    ['atumSteady', /reload/i], ['atumAhead', /reload/i], ['boot', /boot.pck/],
  ]) {
    const { say, bar, wait, starts, active } = await launch(fault)
    assert.match(say.textContent, reason, fault)
    assert.equal(active, 0, fault)
    assert.equal(bar.hidden, true, fault)
    assert.ok(!wait.gone && !starts, fault)
  }
  const good = await launch()
  assert.ok(good.wait.gone && !good.bar.hidden)
  assert.equal(good.starts, 1)
  assert.equal(good.active, 0)
}

const work = mkdtempSync(join(tmpdir(), 'page-'))
try {
  mkdirSync(join(work, 'page/parts/far away'), { recursive: true })
  const words = 'road '.repeat(20000)
  writeFileSync(join(work, 'page/index.html'), '<p>here</p>')
  writeFileSync(join(work, 'page/parts/far away/r1.bin'), words)
  writeFileSync(join(work, 'secret'), 'no')
  symlinkSync(join(work, 'secret'), join(work, 'page/way-out'))
  assert.match(execFileSync('node', [join(web, 'pack.mjs'), join(work, 'page')], { encoding: 'utf8' }), /before the game begins/)
  {
    // A mixer that comes late, again and again with a moment between, 40 ms here and half a second there, under a 200 Hz tone: no step, no hole, silence only after a third of a second, and the tone itself untouched.
    const rate = 48000, made = {}, box = vm.createContext({ sampleRate: rate, registerProcessor: (name, Player) => { made[name] = Player }, Float32Array, Math })
    vm.runInContext(readFileSync(join(web, 'bridge.js'), 'utf8') + `registerProcessor('p', class { process(_, [[a, b]], { late, at }) { if (!late) for (let i = 0; i < a.length; i++) a[i] = b[i] = 0.5 * Math.sin((at + i) / 48000 * 200 * 2 * Math.PI); return true } })`, box)
    const player = new made.p(), heard = [], late = (k) => (k >= 60 && k < 80 && ![63, 66, 67, 71].includes(k)) || (k >= 100 && k < 115) || (k >= 200 && k < 390)
    let at = 0
    for (let k = 0; k < 500; k++) {
      const out = [[new Float32Array(128), new Float32Array(128)]]
      assert.equal(player.process([], out, { late: late(k), at }), true)
      if (!late(k)) at += 128
      heard.push(...out[0][0])
    }
    const step = Math.max(...heard.map((v, i) => i ? Math.abs(v - heard[i - 1]) : 0)), loud = (a, b) => Math.hypot(...heard.slice(a * 128, b * 128)) / Math.sqrt((b - a) * 128)
    assert.ok(step < 0.03, `a step of ${step}`)
    assert.ok(loud(100, 115) > 0.25 && loud(345, 389) === 0 && loud(392, 500) > 0.34, `${loud(100, 115)} ${loud(345, 389)}`)
    assert.ok(Math.abs(heard[50 * 128 + 7] - 0.5 * Math.sin((50 * 128 + 7) / rate * 200 * 2 * Math.PI)) < 1e-6)
  }
  const server = createServer(handler(join(work, 'page'))).listen(0, '127.0.0.1')
  await new Promise((then) => server.once('listening', then))
  const ask = (path, headers = {}, method = 'GET') => new Promise((then, fail) => {
    request({ port: server.address().port, host: '127.0.0.1', path, headers, method }, (r) => { const all = []; r.on('data', (d) => all.push(d)).on('end', () => then({ code: r.statusCode, heads: r.headers, body: Buffer.concat(all) })) }).on('error', fail).end()
  })
  const plain = await ask('/parts/far%20away/r1.bin'), packed = await ask('/parts/far%20away/r1.bin', { 'accept-encoding': 'gzip, br' })
  assert.equal(plain.body.toString(), words)
  assert.equal(packed.heads['content-encoding'], 'br')
  assert.ok(packed.body.length < 1000 && brotliDecompressSync(packed.body).toString() === words)
  assert.equal((await ask('/parts/far%20away/r1.bin', { 'accept-encoding': 'br', 'if-none-match': packed.heads.etag })).code, 304)
  // A film is asked for in parts.
  assert.deepEqual([part(undefined, 10), part('bytes=2-4', 10), part('bytes=7-', 10), part('bytes=-3', 10), part('bytes=8-99', 10), part('bytes=10-', 10), part('bytes=4-2', 10), part('bytes=0-1,4-5', 10), part('bytes=-', 10)],
    [null, [2, 4], [7, 9], [7, 9], [8, 9], false, null, null, null])
  writeFileSync(join(work, 'page', 'film.mp4'), 'the whole film')
  const whole = await ask('/film.mp4'), piece = await ask('/film.mp4', { range: 'bytes=4-8' }), past = await ask('/film.mp4', { range: 'bytes=99-' })
  assert.deepEqual([whole.code, whole.heads['accept-ranges'], whole.heads['content-type'], String(whole.body)], [200, 'bytes', 'video/mp4', 'the whole film'])
  assert.deepEqual([piece.code, piece.heads['content-range'], piece.heads['content-length'], String(piece.body)], [206, 'bytes 4-8/14', '5', 'whole'])
  assert.deepEqual([past.code, past.heads['content-range']], [416, 'bytes */14'])
  assert.equal(String((await ask('/film.mp4', { range: 'bytes=4-8', 'if-range': '"old"' })).body), 'the whole film')
  assert.equal((await ask('/')).body.toString(), '<p>here</p>')
  assert.equal((await ask('/', {}, 'POST')).code, 405)
  for (const path of ['/way-out', '/../secret', '/%2e%2e/secret', '/parts', '/nothing', '/%zz']) assert.equal((await ask(path)).code, 404, path)
  // Three versions, one after another: the page that somebody has open keeps its own parts, unchanged folders/parcels keep their exact address across versions, and only what is new is laid anew.
  const from = join(work, 'made'), place = join(work, 'place')
  const make = (road, script, steady = 'kept stretch', parcel = 'pck-v1') => {
    mkdirSync(join(from, 'parts/data/far away'), { recursive: true })
    mkdirSync(join(from, 'parts/data/steady'), { recursive: true })
    mkdirSync(join(from, 'parts/assets'), { recursive: true })
    writeFileSync(join(from, 'index.html'), '<html><head><title>x</title></head></html>')
    writeFileSync(join(from, 'index.js'), script)
    writeFileSync(join(from, 'parts/data/r1.bin'), road)
    writeFileSync(join(from, 'parts/data/same.bin'), 'the same')
    writeFileSync(join(from, 'parts/data/far away/s.bin'), 'with space')
    writeFileSync(join(from, 'parts/data/steady/ground.bin'), steady)
    writeFileSync(join(from, 'parts/assets/cafe.pck'), parcel)
    return publish(from, place)
  }
  const one = make('old road', 'a'), out = createServer(handler((mkdirSync(place, { recursive: true }), place))).listen(0, '127.0.0.1')
  await new Promise((then) => out.once('listening', then))
  const get = async (path) => { const r = await fetch(`http://127.0.0.1:${out.address().port}/${path}`); return { code: r.status, words: await r.text(), kept: r.headers.get('cache-control') } }
  const ask2 = (path) => new Promise((then) => request({ port: out.address().port, host: '127.0.0.1', path }, (r) => then({ code: r.statusCode, heads: r.headers })).end())
  writeFileSync(join(place, 'mine.txt'), 'stays')
  const two = make('old road', 'b')
  assert.deepEqual([one.fresh, two.fresh, one.now.parts, one.now.page === two.now.page, make('old road', 'b').fresh], [[true, true], [true, false], two.now.parts, false, [false, false]])
  const indexWords = (await get('')).words
  assert.ok(indexWords.includes(`<base href="${two.now.page}/">\n<script>window.atumParts = `))
  assert.deepEqual([(await get('')).kept, (await get(`${one.now.page}/index.js`)).kept, (await get(`${two.now.parts['data/steady/']}/ground.bin`)).kept], ['no-cache', 'public, max-age=31536000, immutable', 'public, max-age=31536000, immutable'])
  // Check later.gd URL resolution against window.atumParts (object map & legacy string).
  const atumPartsJson = indexWords.match(/window\.atumParts = (\{.*\})<\/script>/)[1]
  const resolveLater = (partsVal, encodedName) => vm.runInNewContext(
    `((n)=>{const p=window.atumParts;if(p&&typeof p==='object'){const d=n.slice(0,n.lastIndexOf('/')+1),h=p[n]??p[d];if(h)return new URL(h.endsWith('/')?h+n.slice(d.length):h,document.baseURI).href;}return new URL((typeof p==='string'?p:'parts/')+n,document.baseURI).href})('${encodedName}')`,
    { window: { atumParts: partsVal }, document: { baseURI: `http://127.0.0.1:${out.address().port}/${two.now.page}/` }, URL },
  )
  const parsedMap = JSON.parse(atumPartsJson)
  assert.equal((await fetch(resolveLater(parsedMap, 'data/far%20away/s.bin'))).status, 200)
  assert.equal(await (await fetch(resolveLater(parsedMap, 'assets/cafe.pck'))).text(), 'pck-v1')
  assert.equal(await (await fetch(resolveLater(parsedMap, 'data/steady/ground.bin'))).text(), 'kept stretch')
  assert.equal(resolveLater('../parts-old/', 'data/r1.bin'), `http://127.0.0.1:${out.address().port}/parts-old/data/r1.bin`)
  const three = make('new road', 'b')
  assert.deepEqual([three.fresh, three.gone], [[false, true], []])
  // Unchanged folder & .pck keep their exact part-<hash> address and never re-send; unchanged file in the changed folder still shares one inode.
  assert.equal(three.now.parts['data/steady/'], two.now.parts['data/steady/'], 'unchanged folder keeps its address')
  assert.equal(three.now.parts['assets/cafe.pck'], two.now.parts['assets/cafe.pck'], 'unchanged parcel keeps its address')
  assert.notEqual(three.now.parts['data/'], two.now.parts['data/'], 'changed folder gets a fresh address')
  assert.equal(statSync(join(place, two.now.parts['data/'], 'same.bin')).ino, statSync(join(place, three.now.parts['data/'], 'same.bin')).ino, 'what did not change is kept twice')
  assert.deepEqual([(await get(`${two.now.parts['data/']}/r1.bin`)).words, (await get(`${three.now.parts['data/']}/r1.bin`)).words, (await get(`${one.now.page}/index.js`)).code, (await get('mine.txt')).words], ['old road', 'new road', 200, 'stays'])
  // A second game beside the first, in a folder of its own.
  const second = publish(from, join(place, 'story'))
  assert.ok((await get('story/')).words.includes(`<base href="${second.now.page}/">`) && (await get('')).words.includes(`<base href="${three.now.page}/">`))
  assert.equal((await ask2('/story')).heads.location, './story/')
  assert.equal((await ask2('/story?chapter=3')).heads.location, './story/?chapter=3')
  symlinkSync('story', join(place, 'new story'))
  assert.equal((await ask2('/new%20story')).heads.location, './new%20story/')
  assert.equal((await get('new%20story/')).words, (await get('story/')).words)
  assert.deepEqual([(await get('story')).words === (await get('story/')).words, (await get(`story/${second.now.page}/index.js`)).kept, (await get('story/')).kept], [true, 'public, max-age=31536000, immutable', 'no-cache'])
  // However many follow, a version goes only when it was replaced long ago; and an older page may come back.
  for (const script of ['c', 'd', 'e', 'f']) assert.deepEqual(make('new road', script).gone, [])
  const later = Date.now() + 31 * 86400e3, back = publish(from, place, 30, later)
  assert.ok(back.gone.includes(one.now.page) && back.gone.includes(two.now.parts['data/']) && !back.gone.includes(back.now.parts['data/']) && !back.gone.includes(back.now.parts['data/steady/']))
  assert.deepEqual([(await get(`${one.now.page}/index.js`)).code, (await get(`${back.now.parts['data/']}/same.bin`)).words, (await get(`${back.now.parts['data/steady/']}/ground.bin`)).words, (await get('mine.txt')).words], [404, 'the same', 'kept stretch', 'stays'])
  for (const wrong of [NaN, -1]) assert.throws(() => publish(from, place, wrong))
  assert.equal(publish(relative(process.cwd(), from), relative(process.cwd(), place), 0).now.page, back.now.page)
  // A lean page: only the packed file where there is one, handed out packed or unpacked, and what was never packed as it is.
  writeFileSync(join(from, 'parts/data/long.bin'), words)
  execFileSync('node', [join(web, 'pack.mjs'), from])
  writeFileSync(join(from, 'parts/data/unpacked.bin'), 'as it is')
  const thin = publish(from, join(place, 'lean'), 30, Date.now(), true), long = `/lean/${thin.now.parts['data/']}/long.bin`
  assert.ok(!existsSync(join(place, long)) && existsSync(join(place, long + '.br')) && existsSync(join(place, 'lean', thin.now.parts['data/'], 'unpacked.bin')))
  const bring = (path, headers = {}) => new Promise((then) => request({ port: out.address().port, host: '127.0.0.1', path, headers }, (r) => { const all = []; r.on('data', (d) => all.push(d)).on('end', () => then({ code: r.statusCode, heads: r.headers, body: Buffer.concat(all) })) }).end())
  const tight = await bring(long, { 'accept-encoding': 'br' }), wide = await bring(long)
  assert.deepEqual([tight.heads['content-encoding'], tight.heads['content-type'], brotliDecompressSync(tight.body).toString() === words], ['br', 'application/octet-stream', true])
  assert.deepEqual([wide.code, wide.heads['content-encoding'], wide.heads['content-length'], wide.body.toString() === words, tight.heads.etag === wide.heads.etag], [200, undefined, undefined, true, false])
  assert.equal((await bring(long, { 'accept-encoding': 'br', 'if-none-match': tight.heads.etag })).code, 304)
  assert.equal((await bring(long + '.none')).code, 404)
  // A page that takes a name while the old one is being sent: what is told and what is sent are the same file.
  writeFileSync(join(place, 'swap.txt'), 'a'.repeat(3e6))
  const swap = await new Promise((then) => request({ port: out.address().port, host: '127.0.0.1', path: '/swap.txt' }, (r) => {
    let n = 0
    writeFileSync(join(place, 'swap.new'), 'b'.repeat(4e6))
    renameSync(join(place, 'swap.new'), join(place, 'swap.txt'))
    r.on('data', (d) => { n += d.filter((c) => c === 97).length }).on('end', () => then([Number(r.headers['content-length']), n]))
  }).end())
  assert.deepEqual(swap, [3e6, 3e6])
  // Shared piece pool (p/<20-hex>) with versions.json GC and serve.mjs immutable rules.
  {
    const src = join(work, 'shared-src'), pub = join(work, 'shared-pub')
    const writeBuild = (piece0, piece1, script) => {
      rmSync(src, { recursive: true, force: true })
      mkdirSync(src, { recursive: true })
      writeFileSync(join(src, 'index.html'), '<html><head><title>s</title></head></html>')
      writeFileSync(join(src, 'index.js'), script)
      writeFileSync(join(src, 'index.pck.00'), piece0)
      writeFileSync(join(src, 'index.pck.01'), piece1)
      writeFileSync(join(src, 'pieces.js'), `window.atumPieces = {"index.pck":[["index.pck.00",${piece0.length}],["index.pck.01",${piece1.length}]]}\n`)
      execFileSync('node', [join(web, 'pack.mjs'), src])
    }
    const readListed = (dest) => {
      const base = readFileSync(join(dest, 'index.html'), 'utf8').match(/<base href="(.+?)"/)[1]
      const jsPath = existsSync(join(dest, base, 'pieces.js'))
        ? readFileSync(join(dest, base, 'pieces.js'), 'utf8')
        : brotliDecompressSync(readFileSync(join(dest, base, 'pieces.js.br'))).toString()
      const box = { window: {} }
      vm.runInNewContext(jsPath, box)
      return { base, pieces: JSON.parse(JSON.stringify(box.window.atumPieces['index.pck'])) }
    }
    const day = 86400e3, t0 = 1_700_000_000_000
    const pA = Buffer.alloc(1024, 1), pB = Buffer.alloc(512, 2), pC = Buffer.alloc(512, 3), pD = Buffer.alloc(512, 4)
    // v1 uses [A, B] at day 0; v2 uses [A, C] at day 1 (both --lean --shared).
    writeBuild(pA, pB, 'v1')
    const v1 = publish(src, pub, 30, t0, true, true)
    const list1 = readListed(pub)
    assert.ok(list1.pieces.every(([name]) => /^\.\.\/p\/[0-9a-f]{20}$/.test(name)), 'shared publish must rewrite pieces to ../p/<20-hex>')
    const idA = list1.pieces[0][0].slice(5), idB = list1.pieces[1][0].slice(5)
    assert.ok(!existsSync(join(pub, v1.now.page, 'index.pck.00.br')) && existsSync(join(pub, 'p', idA + '.br')) && existsSync(join(pub, 'p', idB + '.br')))
    writeFileSync(join(pub, 'p', 'note.txt'), 'keep me')

    writeBuild(pA, pC, 'v2')
    const v2 = publish(src, pub, 30, t0 + day, true, true)
    const list2 = readListed(pub)
    assert.equal(list2.pieces[0][0], list1.pieces[0][0], 'unchanged piece keeps exact ../p/<hash> across updates')
    assert.notEqual(list2.pieces[1][0], list1.pieces[1][0], 'changed piece gets fresh ../p/<hash>')
    const idC = list2.pieces[1][0].slice(5)

    // v3 uses [A, D] at day 32: v1 expires (replaced at day 1, age 31d >= 30d), v2 stays kept (replaced at day 32, age 0d).
    // GC MUST delete B (only in expired v1), and MUST NOT delete A (shared by expired v1 and kept v2/v3) or C (used only by kept v2)!
    writeBuild(pA, pD, 'v3')
    const v3 = publish(src, pub, 30, t0 + 32 * day, true, true)
    const idD = readListed(pub).pieces[1][0].slice(5)
    assert.ok(v3.gone.includes(v1.now.page), 'expired v1 folder must be removed')
    assert.ok(!existsSync(join(pub, 'p', idB + '.br')), 'piece B used only by expired v1 must be deleted')
    assert.ok(existsSync(join(pub, 'p', idA + '.br')), 'piece A shared with kept versions must NOT be deleted')
    assert.ok(existsSync(join(pub, 'p', idC + '.br')), 'piece C used by kept v2 must NOT be deleted')
    assert.ok(existsSync(join(pub, 'p', idD + '.br')), 'piece D used by current v3 must exist')
    assert.ok(existsSync(join(pub, 'p', 'note.txt')), 'non-piece file in p/ must never be deleted')

    // serve.mjs serves p/<20-hex> as immutable (both compressed and decompressed) and resolves /v-.../../p/<hash>.
    const sharedSrv = createServer(handler(pub)).listen(0, '127.0.0.1')
    await new Promise((then) => sharedSrv.once('listening', then))
    const sPort = sharedSrv.address().port
    const sFetch = (path, headers = {}) => new Promise((then) => request({ port: sPort, host: '127.0.0.1', path, headers }, (r) => { const all = []; r.on('data', (d) => all.push(d)).on('end', () => then({ code: r.statusCode, heads: r.headers, body: Buffer.concat(all) })) }).end())
    const gotBr = await sFetch(`/p/${idA}`, { 'accept-encoding': 'br' })
    assert.equal(gotBr.code, 200)
    assert.equal(gotBr.heads['content-encoding'], 'br')
    assert.equal(gotBr.heads['cache-control'], 'public, max-age=31536000, immutable')
    assert.ok(brotliDecompressSync(gotBr.body).equals(pA))
    const gotRaw = await sFetch(`/p/${idC}`)
    assert.equal(gotRaw.code, 200)
    assert.equal(gotRaw.heads['content-encoding'], undefined)
    assert.equal(gotRaw.heads['cache-control'], 'public, max-age=31536000, immutable')
    assert.ok(gotRaw.body.equals(pC))
    assert.equal((await sFetch(`/p/${idB}`)).code, 404, 'deleted piece B returns 404')
    sharedSrv.closeAllConnections(); sharedSrv.close()

    // Non-shared v4 at day 65 expires v2 (replaced day 32) while v3 is still kept (replaced day 65):
    // C goes, while A and D (still used by kept shared v3) MUST survive a non-shared publish!
    writeBuild(pA, pD, 'v4')
    publish(src, pub, 30, t0 + 65 * day, true, false)
    assert.ok(!existsSync(join(pub, 'p', idC + '.br')), 'piece C of expired v2 must be deleted')
    assert.ok(existsSync(join(pub, 'p', idA + '.br')) && existsSync(join(pub, 'p', idD + '.br')), 'pieces of kept shared v3 must survive a non-shared publish')
    // Non-shared v5 at day 96 expires v3 -> now A and D are cleaned up too, note.txt stays.
    writeBuild(pA, pD, 'v5')
    publish(src, pub, 30, t0 + 96 * day, true, false)
    assert.ok(!existsSync(join(pub, 'p', idA + '.br')) && !existsSync(join(pub, 'p', idD + '.br')), 'pieces of expired v3 must be cleaned up')
    assert.ok(existsSync(join(pub, 'p', 'note.txt')))

    // Non-lean shared publish keeps BOTH raw p/<id> and p/<id>.br under the SAME 20-hex id.
    const pubFull = join(work, 'shared-full')
    writeBuild(pA, pB, 'full')
    publish(src, pubFull, 30, t0, false, true)
    const fullList = readListed(pubFull)
    const fullId0 = fullList.pieces[0][0].slice(5)
    assert.equal(fullId0, idA, 'lean and non-lean shared publish must derive identical piece id')
    assert.ok(existsSync(join(pubFull, 'p', fullId0)) && existsSync(join(pubFull, 'p', fullId0 + '.br')))
  }
  out.close()
  server.close()
  assert.deepEqual(['br', 'gzip, br', '*', 'BR;Q=0.5', 'gzip, br;q=0', 'br; q=0.0', '*;q=0', 'gzip', undefined].map((said) => takes(said, 'br')), [true, true, true, true, false, false, false, false, false])
} finally { rmSync(work, { recursive: true, force: true }) }

// A game in pieces over a line that breaks in each of them, one that falls silent and one that brings something else first.
{
  const page = join(tmpdir(), `steady-${process.pid}`)
  mkdirSync(page)
  try {
    const game = Buffer.concat(Array.from({ length: 9766 }, (_, i) => Buffer.alloc(4096, i % 251)))
    for (const size of [game.length, 20e6]) {
      writeFileSync(join(page, 'index.pck'), game.subarray(0, size))
      writeFileSync(join(page, 'index.wasm'), 'engine')
      execFileSync('node', [join(web, 'pack.mjs'), page])
      const window = { fetch }
      vm.runInNewContext(readFileSync(join(page, 'pieces.js'), 'utf8'), { window })
      const names = window.atumPieces['index.pck'].map(([name]) => name)
      assert.deepEqual([names.length, existsSync(join(page, 'index.pck')), readdirSync(page).filter((f) => /pck\.\d\d$/.test(f)).length], [Math.ceil(size / (16 << 20)), false, names.length])
      const asked = {}
      const server = createServer((r, a) => {
        const name = r.url.slice(1), bytes = readFileSync(join(page, name)), turn = asked[name] = (asked[name] ?? 0) + 1
        if (name === names[0] && turn === 1) return a.writeHead(503).end()
        if (name === names[0] && turn === 2) { a.writeHead(200); return a.write('one moment') }
        if (turn < 4) { a.writeHead(200, { 'content-length': bytes.length }); a.write(bytes.subarray(0, bytes.length * turn / 4 | 0)); return setTimeout(() => r.socket.destroy(), 30) }
        a.writeHead(200).end(bytes)
      }).listen(0, '127.0.0.1')
      await new Promise((then) => server.once('listening', then))
      vm.runInNewContext(readFileSync(join(web, 'steady.js'), 'utf8'), { window, setTimeout, clearTimeout, AbortController, Promise, Math, Object, Error, ReadableStream, Response })
      Object.assign(window.atumSteady, { patience: 300, pause: 5 })
      const at = `http://127.0.0.1:${server.address().port}/`
      const got = await window.fetch(at + 'index.pck'), wasm = await window.fetch(at + 'index.wasm')
      assert.ok(got.ok && wasm.headers.get('content-type') === 'application/wasm')
      const bytes = Buffer.from(await got.arrayBuffer())
      // The silent answer brought ten letters of something else, which nobody can tell from the game: only a line that breaks is mended here, not a server that lies.
      assert.ok(bytes.length === size && bytes.subarray(10).equals(game.subarray(10, size)), 'the game is not whole')
      assert.equal(await wasm.text(), 'engine')
      assert.ok(window.atumSteady.broken >= names.length * 3 && !window.atumSteady.waits)
      // One that never comes is given up in the end, and other files go their own way.
      window.atumSteady.tries = 2
      window.atumPieces.lost = [['lost', 5]]
      server.removeAllListeners('request')
      server.on('request', (r, a) => a.writeHead(404).end())
      await assert.rejects((await window.fetch(at + 'lost')).arrayBuffer())
      assert.equal((await window.fetch(at + 'other')).status, 404)
      // F7: optional programs.json listed in atumPieces must NOT enter steady.js's 40-try retry loop on 404 or hang forever.
      const shellSrc = readFileSync(join(web, 'shell.html'), 'utf8')
      const paintLine = shellSrc.match(/const paint = [^\n]+/)?.[0]
      assert.ok(paintLine, 'shell.html must define const paint = ...')
      window.atumPieces['programs.json'] = [['programs.json', 100]]
      window.atumSteady.broken = 0
      window.atumSteady.waits = false
      window.atumSteady.tries = 5
      window.atumSteady.pause = 50
      let progReqs = 0
      server.removeAllListeners('request')
      server.on('request', (r, a) => { progReqs++; a.writeHead(404).end() })
      const runShellPaint = async (deadlineMs) => {
        if (deadlineMs !== undefined && window.atumSteady) window.atumSteady.optionalPatience = deadlineMs
        let begun = null
        const box = vm.createContext({
          window, fetch: (u, o) => window.fetch(u === 'programs.json' ? at + u : u, o),
          atumSteady: window.atumSteady,
          atumAhead: { begin: (_c, txt) => { begun = txt } },
          document: { getElementById: () => ({}) },
          console: { warn: () => {} },
        })
        const paintExpr = paintLine.replace('programs.json', at + 'programs.json').replace('const paint = ', '')
        await vm.runInContext(paintExpr, box)
        return begun
      }
      const t404 = performance.now()
      const res404 = await runShellPaint(120)
      assert.equal(res404, null, '404 programs.json must skip atumAhead.begin')
      assert.equal(progReqs, 1, 'optional programs.json must be tried at most once on 404, outside steady.js retries')
      assert.equal(window.atumSteady.broken, 0, 'optional programs.json 404 must not increment atumSteady.broken')
      assert.equal(window.atumSteady.waits, false, 'optional programs.json 404 must not set atumSteady.waits')
      assert.ok(performance.now() - t404 < 250, '404 programs.json must return promptly')
      // Stalled programs.json must abort after its short optional deadline without blocking start.
      progReqs = 0
      server.removeAllListeners('request')
      server.on('request', () => { progReqs++ })
      const tHang = performance.now()
      const resHang = await runShellPaint(60)
      assert.equal(resHang, null, 'timed-out programs.json must skip atumAhead.begin')
      assert.equal(progReqs, 1, 'timed-out programs.json must not retry')
      assert.ok(performance.now() - tHang < 300, 'stalled programs.json must time out at its short deadline')
      // When present (200), optional fetch still delivers the text to atumAhead.begin.
      progReqs = 0
      server.removeAllListeners('request')
      server.on('request', (r, a) => { progReqs++; a.writeHead(200).end('{"ok":1}') })
      assert.equal(await runShellPaint(200), '{"ok":1}', '200 programs.json must pass text to atumAhead.begin')
      assert.equal(progReqs, 1)
      server.closeAllConnections()
      server.close()
    }
  } finally { rmSync(page, { recursive: true, force: true }) }
}

// steady.js: sliding-window concurrency (6 desktop / 2 phone), out-of-order reassembly, readPack single buffer, clean-EOF retry, abort on failure, and Cache Storage piece cache.
{
  const steadySrc = readFileSync(join(web, 'steady.js'), 'utf8')
  const baseURI = 'http://127.0.0.1:1/v-0123456789ab/'
  const synthCount = 12, synthSize = 64
  const synthPieces = Array.from({ length: synthCount }, (_, i) => [`index.pck.${String(i).padStart(2, '0')}`, synthSize])
  const synthBuffers = synthPieces.map(([, sz], i) => Buffer.alloc(sz, i + 1))
  let active = 0, maxActive = 0, midFailed = false
  const makePipe = (mobile) => {
    const ctx = {
      document: { baseURI }, URL, Response, ReadableStream, AbortController, Uint8Array, Map, Promise, Math, Object, Error, clearTimeout, setTimeout,
      atumMobile: mobile,
      atumPieces: { 'index.pck': synthPieces },
      async fetch(name) {
        const idx = Number(name.split('.').at(-1))
        active++
        maxActive = Math.max(maxActive, active)
        try {
          // Earlier pieces finish slower than later ones to force out-of-order completion.
          await new Promise((resolve) => setTimeout(resolve, (synthCount - idx) * 3))
          if (idx === 7 && !midFailed) {
            midFailed = true
            return new Response(Buffer.alloc(10))
          }
          return new Response(synthBuffers[idx])
        } finally { active-- }
      },
    }
    ctx.window = ctx
    vm.runInNewContext(steadySrc, ctx)
    ctx.atumSteady.pause = 5
    return ctx
  }
  const desk = makePipe(false)
  const piped = await desk.fetch('index.pck')
  assert.equal(piped.headers.get('content-length'), String(synthCount * synthSize))
  assert.deepEqual(Buffer.from(await piped.arrayBuffer()), Buffer.concat(synthBuffers))
  assert.equal(maxActive, 6, `Expected 6-way desktop sliding window, got ${maxActive}`)
  assert.equal(desk.atumSteady.concurrency, 6)
  assert.equal(desk.atumSteady.broken, 1)
  assert.equal(desk.atumSteady.waits, false)
  // Phone concurrency = 2, plus readPack single pre-sized buffer + oversized/truncated guards.
  maxActive = 0
  const mob = makePipe(true)
  assert.equal(mob.atumSteady.concurrency, 2)
  const progress = [], totalBytes = synthCount * synthSize
  const read = (n) => mob.atumSteady.readPack('index.pck', n, (f) => progress.push(f))
  assert.deepEqual(Buffer.from(await read(totalBytes)), Buffer.concat(synthBuffers))
  assert.equal(maxActive, 2, `Expected 2-way mobile sliding window, got ${maxActive}`)
  assert.equal(progress.at(-1), 1)
  await assert.rejects(read(totalBytes + 1), /Truncated/)
  await assert.rejects(read(totalBytes - 1), /Oversized/)
  await assert.rejects(read(0), /Missing game pack size/)
  // Permanent mid-stream failure aborts in-flight siblings cleanly.
  let abortedSiblings = 0
  const failCtx = {
    document: { baseURI }, URL, Response, ReadableStream, AbortController, Uint8Array, Map, Promise, Math, Object, Error, clearTimeout, setTimeout,
    atumPieces: { 'index.pck': [['index.pck.00', 8], ['index.pck.01', 8], ['index.pck.02', 8]] },
    fetch(name, opts) {
      if (name === 'index.pck.01') return Promise.resolve(new Response(null, { status: 503 }))
      if (name === 'index.pck.02') return new Promise((_, rej) => { opts?.signal?.addEventListener('abort', () => { abortedSiblings++; rej(new Error('aborted')) }) })
      return Promise.resolve(new Response(Buffer.alloc(8, 7)))
    },
  }
  failCtx.window = failCtx
  vm.runInNewContext(steadySrc, failCtx)
  failCtx.atumSteady.tries = 3
  failCtx.atumSteady.pause = 0
  const failedRes = await failCtx.fetch('index.pck')
  await assert.rejects(failedRes.arrayBuffer(), /503/)
  assert.equal(failCtx.atumSteady.broken, 4)
  assert.ok(abortedSiblings >= 1, 'permanent piece failure must abort in-flight siblings')
  // Cache Storage fast path in atumSteady.piece: hit on warm reload, stale-version pruning, corrupt eviction, oversized guard, storage-blocked fallback, and shelf bypass.
  const store = new Map([['atum-pck-v-000000000000', new Map()]])
  const mockCaches = {
    async open(name) {
      if (!store.has(name)) store.set(name, new Map())
      const bucket = store.get(name)
      return {
        async match(key) { const buf = bucket.get(key); return buf ? new Response(buf) : undefined },
        async put(key, response) { bucket.set(key, Buffer.from(await response.arrayBuffer())) },
        async delete(key) { return bucket.delete(key) },
      }
    },
    async keys() { return Array.from(store.keys()) },
    async delete(name) { return store.delete(name) },
  }
  let netCalls = 0
  const cacheCtx = {
    document: { baseURI }, URL, Response, ReadableStream, AbortController, Uint8Array, Map, Promise, Math, Object, Error, clearTimeout, setTimeout,
    caches: mockCaches,
    fetch(name) {
      netCalls++
      if (name === 'oversized') return Promise.resolve(new Response(Buffer.alloc(12, 3)))
      return Promise.resolve(new Response(Buffer.alloc(16, 9)))
    },
  }
  cacheCtx.window = cacheCtx
  vm.runInNewContext(steadySrc, cacheCtx)
  const cold = await cacheCtx.atumSteady.piece('index.pck.00', 16, false)
  assert.deepEqual(Buffer.from(cold), Buffer.alloc(16, 9))
  assert.equal(netCalls, 1)
  assert.equal(cacheCtx.atumSteady.cache.misses, 1)
  await new Promise((r) => setTimeout(r, 15))
  assert.equal(store.has('atum-pck-v-000000000000'), false, 'stale version cache must be pruned')
  const warm = await cacheCtx.atumSteady.piece('index.pck.00', 16, false)
  assert.deepEqual(Buffer.from(warm), Buffer.alloc(16, 9))
  assert.equal(netCalls, 1, 'warm reload must hit Cache Storage')
  assert.equal(cacheCtx.atumSteady.cache.hits, 1)
  const activeBucket = store.get('atum-pck-v-0123456789ab')
  activeBucket.set(new URL('index.pck.00', baseURI).href, Buffer.alloc(4))
  const healed = await cacheCtx.atumSteady.piece('index.pck.00', 16, false)
  assert.deepEqual(Buffer.from(healed), Buffer.alloc(16, 9))
  assert.equal(netCalls, 2, 'corrupt cached entry must be evicted and re-fetched')
  await assert.rejects(cacheCtx.atumSteady.piece('oversized', 8, false), /oversized piece/)
  const denied = { ...cacheCtx, get caches() { throw new Error('Storage blocked') } }
  denied.window = denied
  vm.runInNewContext(steadySrc, denied)
  assert.deepEqual(Buffer.from(await denied.atumSteady.piece('index.pck.00', 16, false)), Buffer.alloc(16, 9))
  // When atumShelf is active, Cache Storage is bypassed and old atum-pck-* caches are cleared.
  const shelfCtx = { ...cacheCtx, atumShelf: {} }
  shelfCtx.window = shelfCtx
  vm.runInNewContext(steadySrc, shelfCtx)
  await shelfCtx.atumSteady.piece('index.pck.00', 16, false)
  await new Promise((r) => setTimeout(r, 15))
  assert.equal(store.size, 0, 'active atumShelf must clear atum-pck-* Cache Storage')
}

// A graphics card that keeps count. A shader with BAD in it does not compile.
// The courier, with its worker in a room of its own: whole files, an answer that is not 200, a line that breaks and one that is given up.
{
  const large = Buffer.alloc(900000, 7), held = []
  let rest
  const server = createServer((r, a) => {
    if (r.url === '/large') { a.writeHead(200); a.write(large.subarray(0, 400000)); rest = () => a.end(large.subarray(400000)) } else if (r.url === '/none') a.writeHead(404).end('no')
    else if (r.url === '/some') a.writeHead(206).end('half')
    else if (r.url === '/broken') { a.writeHead(200, { 'content-length': 10 }); a.write('half'); setTimeout(() => r.socket.destroy(), 50) } else { a.writeHead(200); a.write('x'); held.push(new Promise((then) => r.socket.once('close', () => then('closed')))) }
  }).listen(0, '127.0.0.1')
  await new Promise((then) => server.once('listening', then))
  class Worker {
    constructor(text) {
      const room = vm.createContext({ fetch, AbortController, performance, Uint8Array, Map, postMessage: (data) => setTimeout(() => this.onmessage({ data })) })
      vm.runInContext(text, room)
      this.postMessage = (data) => setTimeout(() => room.onmessage({ data }))
    }
  }
  const window = {}
  vm.runInNewContext(readFileSync(join(web, 'courier.js'), 'utf8'), { window, Worker, Map, Blob: class { constructor(parts) { this.text = parts.join('') } }, URL: { createObjectURL: (blob) => blob.text } })
  const { atumCourier } = window, at = `http://127.0.0.1:${server.address().port}`
  const until = async (done) => { for (let i = 0; i < 200 && !done(); i++) await new Promise((then) => setTimeout(then, 20)); assert.ok(done()) }
  ;['large', 'none', 'broken', 'held'].forEach((name, i) => atumCourier.ask(i + 1, `${at}/${name}`))
  assert.equal(atumCourier.code(1), -1)
  await until(() => atumCourier.come(1) > 0)
  assert.ok(atumCourier.come(1) < large.length && atumCourier.code(1) === -1, 'it says that all is there too early')
  rest()
  await until(() => atumCourier.code(1) >= 0 && atumCourier.code(2) >= 0 && atumCourier.code(3) >= 0)
  assert.deepEqual([1, 2, 3, 4].map(atumCourier.code), [200, 404, 0, -1])
  assert.equal(atumCourier.size(1), large.length, 'courier reports exact byte size')
  const firstChunk = atumCourier.slice(1, 0, 262144)
  assert.ok(Buffer.from(firstChunk).equals(large.subarray(0, 262144)), 'courier slices first chunk')
  atumCourier.release(firstChunk)
  if (typeof ArrayBuffer.prototype.transfer === 'function') assert.equal(firstChunk.byteLength, 0, 'courier release detaches chunk buffer')
  assert.ok(Buffer.from(atumCourier.slice(1, 262144, 1000000)).equals(large.subarray(262144)), 'courier slices tail chunk')
  assert.equal(atumCourier.slice(1, large.length, large.length + 10), null, 'courier slice past end returns null')
  assert.ok(Buffer.from(atumCourier.take(1)).equals(large) && atumCourier.code(1) === 0, 'a file is not whole, or handed out twice')
  atumCourier.drop(4)
  atumCourier.ask(5, `${at}/some`)
  await until(() => atumCourier.code(5) >= 0)
  assert.equal(atumCourier.code(5), 206, 'a part of a file is taken for the whole')
  assert.equal(await Promise.race([held[0], new Promise((then) => setTimeout(then, 3000))]), 'closed', 'what was given up goes on coming')
  server.closeAllConnections()
  server.close()
}

function browser(parallel, refuses = 'BAD', record = true, dpr = 1) {
  const card = { compiled: 0, linked: 0, deleted: 0, sent: [] }
  class WebGL2RenderingContext {
    COMPILE_STATUS = 1; LINK_STATUS = 2
    createShader(kind) { return { of: kind } }
    shaderSource(s, text) { s.text = text; card.sent.push(text) }
    compileShader(s) { s.ok = !s.text.includes('BAD') && !s.text.includes(refuses); card.compiled++ }
    getShaderParameter(s, what) { assert.equal(what, 1); return s.ok }
    getShaderInfoLog(s) { return s.ok ? '' : `bad: ${s.text.match(/#define F .*/)}` }
    deleteShader() {}
    createProgram() { return { with: [] } }
    attachShader(p, s) { p.with.push(s) }
    transformFeedbackVaryings(p, names, mode) { p.out = names; p.how = mode }
    linkProgram(p) { p.linked = p.with.length === 2 && p.with.every((s) => s.ok); p.polls = 0; card.linked++ }
    detachShader(p, s) { p.with = p.with.filter((one) => one !== s) }
    isContextLost() { return !!this.lost }
    getProgramParameter(p, what) { return what === 'done' ? !this.stalled && p.polls++ > 1 : p.linked }
    getProgramInfoLog(p) { return p.linked ? '' : 'bad' }
    deleteProgram(p) { p.gone = true; card.deleted++ }
    vertexAttribPointer(...it) { card.corner = it }
    texImage2D(...it) { card.store = it }
    renderbufferStorageMultisample(...it) { card.store = it }
    get canvas() { return { width: 2940, height: 1660 } }
    useProgram(p) { assert.ok(!p || p.linked, 'draws with what was never made'); card.using = p }
    getUniformLocation(p, name) { assert.ok(p.linked); return { p, name } }
    getExtension(name) { return name === 'KHR_parallel_shader_compile' ? (parallel ? { COMPLETION_STATUS_KHR: 'done' } : null) : name === 'EXT_known' || (name === 'EXT_color_buffer_float' && this.halves) ? {} : null }
    getInternalformatParameter(_what, kind) { return Int32Array.from(kind === 0x881a ? { 4: [4, 2], 2: [2], 0: [] }[this.halves] : [4, 2]) }
  }
  for (const name of ['getActiveAttrib', 'getActiveUniform', 'getActiveUniformBlockName', 'getActiveUniformBlockParameter', 'getActiveUniforms', 'getAttribLocation', 'getFragDataLocation', 'getTransformFeedbackVarying', 'getUniform', 'getUniformBlockIndex', 'getUniformIndices', 'uniformBlockBinding', 'validateProgram']) WebGL2RenderingContext.prototype[name] = () => 0
  class HTMLCanvasElement extends EventTarget { id = 'canvas'; getContext(_kind, how) { this.how ??= how; return (this.gl ??= new WebGL2RenderingContext()) } }
  const scene = vm.createContext({ WebGL2RenderingContext, HTMLCanvasElement, performance, setTimeout, console, devicePixelRatio: dpr })
  scene.window = scene
  scene.atumAheadRecord = record
  for (const script of ['ahead.js', 'renderer.js']) vm.runInContext(readFileSync(join(web, script), 'utf8'), scene)
  return { scene, card, canvas: new HTMLCanvasElement() }
}
const wrong = 'frag_color.rgb *= exposure;\nadditive_light_color *= exposure;\nfrag_color.rgb += additive_light_color;'
const vertex = (n) => `#version 300 es\n${'same\n'.repeat(40)}instance_color.zw = unpackHalf2x16(instance_color_custom_data_input.y);\n#define V ${n}\nvoid main() {}`
const fragment = (n) => `#version 300 es\n${'same\n'.repeat(40)}#define F ${n}\nvoid main() {\n${wrong}\n}`
{
  // A road that is stored upside down: the way out of its own shadow goes toward the eye, in every word of that line.
  const { canvas, scene, card } = browser(false), gl = canvas.getContext('webgl2'), s = gl.createShader(35633)
  const ask = readFileSync(join(web, 'renderer.js'), 'utf8').match(/const ask = '(.*)'/)[1]
  gl.shaderSource(s, `#version 300 es\nvoid main() {\n${ask}\n}`)
  gl.compileShader(s)
  gl.getShaderParameter(s, gl.COMPILE_STATUS)
  const [turn, line] = card.sent.at(-1).split('\n').slice(2)
  assert.ok(turn.startsWith('vec3 atum_way = dot(normal_interp, vertex_interp) > 0.0 ? -normal_interp'))
  assert.ok(line.startsWith('vec3 base_normal_bias = normalize(atum_way)') && !line.includes('normal_interp'))
  assert.deepEqual([scene.atumRenderer.shade, scene.atumRenderer.strange], [1, 0])
  // renderer.js guards: no WebGL2RenderingContext does not throw; missing/duplicate void main() increments strange; width > 0.75 * canvas.width stays RGB10_A2.
  const noGl = { window: null }
  noGl.window = noGl
  vm.runInNewContext(readFileSync(join(web, 'renderer.js'), 'utf8'), noGl)
  assert.equal(noGl.atumRenderer, undefined, 'renderer.js must be a no-op without WebGL2RenderingContext')
  const noMain = `#version 300 es\nvoid entry() {\n${wrong}\n}`
  const sNoMain = gl.createShader(35632)
  gl.shaderSource(sNoMain, noMain)
  gl.compileShader(sNoMain)
  assert.equal(card.sent.at(-1), noMain, 'shader without void main() must not be modified')
  assert.equal(scene.atumRenderer.strange, 1, 'missing void main() must increment strange')
  const twoMains = `#version 300 es\nvoid main() {}\nvoid main() {\n${wrong}\n}`
  const sTwoMains = gl.createShader(35632)
  gl.shaderSource(sTwoMains, twoMains)
  gl.compileShader(sTwoMains)
  assert.equal(card.sent.at(-1), twoMains, 'shader with two void main() must not be modified')
  assert.equal(scene.atumRenderer.strange, 2, 'duplicate void main() must increment strange')
  scene.devicePixelRatio = 2
  gl.halves = 4
  gl.texImage2D(3553, 0, 0x8059, Math.floor(2940 * 0.75) + 1, 826, 0, 6408, 0x8368, null)
  assert.equal(card.store[2], 0x8059, 'buffer wider than 75% of canvas must stay RGB10_A2')
  gl.texImage2D(3553, 0, 0x8059, Math.floor(2940 * 0.75), 826, 0, 6408, 0x8368, null)
  assert.equal(card.store[2], 0x881a, 'buffer at 75% of canvas upgrades to RGBA16F on dense display')
}
const make = (gl, v, f, out, mode = 7) => {
  const program = gl.createProgram()
  for (const [kind, text] of [[35633, v], [35632, f]]) {
    const s = gl.createShader(kind)
    gl.shaderSource(s, text)
    gl.compileShader(s)
    if (!gl.getShaderParameter(s, gl.COMPILE_STATUS)) return gl.getShaderInfoLog(s)
    gl.attachShader(program, s)
  }
  if (out) gl.transformFeedbackVaryings(program, out, mode)
  gl.linkProgram(program)
  if (gl.getProgramParameter(program, gl.LINK_STATUS)) gl.useProgram(program)
  return program
}
const how = { alpha: false, antialias: false }
const game = (gl) => { make(gl, vertex(1), fragment(1)); make(gl, vertex(1), fragment(2)); make(gl, vertex(1), fragment(2)); make(gl, vertex(2), fragment(1), ['moved']) }
for (const parallel of [true, false]) {
  // The run that writes the list: nothing is made ahead, everything works as ever.
  const first = browser(parallel), on = first.canvas.getContext('webgl2', how)
  on.getExtension('EXT_known')
  on.getExtension('EXT_strange')
  game(on)
  assert.equal(first.scene.atumRenderer.strange, 0)
  assert.ok(first.card.sent.every((text) => text.includes('atum_base') || text.includes('instance_color = vec4(1.0)')), 'the page did not mend the shaders')
  first.scene.atumAhead.seen()
  make(on, vertex(3), fragment(3))
  const list = first.scene.atumAhead.list(), plan = JSON.parse(list)
  assert.deepEqual([plan.first, plan.programs.length, plan.shaders.length, plan.context, plan.extensions], [4, 5, 6, how, ['EXT_known']])
  assert.ok(plan.lines.length < 40, 'lines that are the same are kept once')
  // The next visit.
  const next = browser(parallel), { atumAhead } = next.scene
  atumAhead.begin(next.canvas, list)
  await atumAhead.ready
  assert.ok(next.card.linked >= 4 && atumAhead.done === 4)
  await new Promise((then) => setTimeout(then, 200))
  const gl = next.canvas.getContext('webgl2', how), before = { ...next.card }
  assert.equal(JSON.stringify(next.canvas.how), JSON.stringify({ ...how, powerPreference: 'high-performance' }))
  game(gl)
  make(gl, vertex(3), fragment(3))
  assert.deepEqual([atumAhead.taken, atumAhead.missed, next.card.compiled, next.card.linked], [5, 0, before.compiled, before.linked])
  // Another way of giving back what moved is another program.
  const other = make(gl, vertex(2), fragment(1), ['moved'], 8)
  assert.ok(!other.ahead && other.how === 8 && other.linked)
  // Numbers of a corner in bytes and halves: as many as there are. Whole ones, and what is none of theirs, stay as Godot says.
  for (const [given, got] of [[[6, 1, 5121, true, 40, 12], 4], [[7, 2, 5131, false, 40, 12], 4], [[9, 1, 5131, false, 40, 12], 2], [[22, 1, 5120, true, 40, 12], 4], [[6, 4, 5126, false, 40, 12], 4], [[6, 1, 5126, false, 40, 12], 1], [[3, 1, 5121, true, 40, 12], 1], [[10, 1, 5121, true, 40, 12], 1]]) {
    gl.vertexAttribPointer(...given)
    assert.deepEqual(next.card.corner, given.with(1, got))
  }
  // What keeps the world before it is enlarged holds the sun on a dense screen, and what is poured into it as well. The page's own picture, scans, depth and an ordinary screen stay as they are.
  const plain = [3553, 0, 0x8059, 1470, 826, 0, 6408, 0x8368, null], whole = [3553, 0, 0x881a, 1470, 826, 0, 6408, 5131, null], many = [36161, 4, 0x8059, 1470, 826]
  for (const [dense, can, given, got] of [[2, true, plain, whole], [2, true, many, many.with(2, 0x881a)], [2, true, plain.with(3, 2940), plain.with(3, 2940)], [2, true, plain.with(8, new Uint8Array(4)), plain.with(8, new Uint8Array(4))],
    [2, true, many.with(2, 0x88f0), many.with(2, 0x88f0)], [1, true, plain, plain], [1, true, many, many], [2, false, plain, plain], [2, false, many, many], [2, 2, plain, plain], [2, 2, many, many], [2, 0, many, many], [2, true, many, many.with(2, 0x881a)]].map(([d, can, ...more]) => [d, can === true ? 4 : can, ...more])) {
    next.scene.devicePixelRatio = dense
    // How often a point may be sampled in halves. Less than what Godot counts on is as good as nothing.
    gl.halves = can
    gl[given.length === 9 ? 'texImage2D' : 'renderbufferStorageMultisample'](...given)
    assert.deepEqual(next.card.store, got)
  }
  // Not on the list: made the old way out of one that is known and one that is not. A broken one is found where Godot looks for it.
  assert.ok(make(gl, vertex(1), fragment(9)).linked)
  assert.equal(atumAhead.missed, 2)
  assert.equal(make(gl, vertex(1), fragment('BAD')), 'bad: #define F BAD')
  assert.equal(JSON.parse(atumAhead.list()).programs.length, 7)

  // Who only plays needs no list. Its words are let go once all are made, and every shader still comes: the ones made ahead, a known one a second time and a new one.
  const play = browser(parallel, 'BAD', false)
  play.scene.atumAhead.begin(play.canvas, list)
  await play.scene.atumAhead.ready
  await new Promise((then) => setTimeout(then, 200))
  assert.deepEqual(JSON.parse(play.scene.atumAhead.list()).lines, [], 'the words of the shaders are kept')
  const played = play.canvas.getContext('webgl2', how)
  game(played)
  for (const n of [3, 3, 9]) assert.ok(played.getProgramParameter(make(played, vertex(n), fragment(n)), played.LINK_STATUS))
  assert.deepEqual([play.scene.atumAhead.taken, play.scene.atumAhead.missed], [5, 2])

  // Wanted before their turn: the one that is being made is waited for, the one that is not yet begun is made at once, and neither is made twice.
  const long = JSON.parse(list), soon = browser(parallel)
  long.first = 1
  soon.scene.atumAhead.begin(soon.canvas, JSON.stringify(long))
  soon.scene.atumAhead.seen()
  const early = soon.canvas.getContext('webgl2', how)
  for (const n of [1, 3]) assert.ok(early.getProgramParameter(make(early, vertex(n), fragment(n)), early.LINK_STATUS))
  await soon.scene.atumAhead.ready
  await new Promise((then) => setTimeout(then, 400))
  game(early)
  const { waited, hurried, missed, done } = soon.scene.atumAhead
  assert.deepEqual([waited, hurried, missed, done], parallel ? [2, 0, 1, 1] : [1, 1, 1, 1])
  assert.equal(soon.card.linked, 6)
  // The next list begins with what this run asked for, in that order, and has all the rest.
  const order = JSON.parse(soon.scene.atumAhead.list())
  assert.equal(order.programs.length, 6)
  assert.equal(order.shaders.length, 6)
  assert.deepEqual(order.programs.slice(0, 2), [plan.programs[0], plan.programs[4]])

  // A shader on the list that does not compile here is found out where Godot asks.
  const third = browser(parallel, '#define F 3'), ahead = third.scene.atumAhead
  ahead.begin(third.canvas, list)
  await ahead.ready
  await new Promise((then) => setTimeout(then, 200))
  const on3 = third.canvas.getContext('webgl2', how)
  const bad = third.card.sent.find((text) => text.includes('#define F 3'))
  const s3 = on3.createShader(35632)
  // As Godot would send it: before the page mends it.
  on3.shaderSource(s3, fragment(3))
  on3.compileShader(s3)
  assert.ok(bad && !on3.getShaderParameter(s3, on3.COMPILE_STATUS) && on3.getShaderInfoLog(s3) === 'bad: #define F 3', 'a broken shader is called sound')
  // And before anybody has tried it, its program says so.
  const untried = browser(parallel, '#define F 3'), at = untried.canvas
  untried.scene.atumAhead.begin(at, JSON.stringify({ ...plan, first: 0, programs: [...Array(12).fill(plan.programs[0]), ...plan.programs] }))
  const broken = make(at.getContext('webgl2', how), vertex(3), fragment(3))
  assert.ok(!at.gl.getProgramParameter(broken, at.gl.LINK_STATUS) && at.gl.getProgramInfoLog(broken) === 'bad\nbad: #define F 3', 'a broken program is called sound')
  // Linked again, a program answers for itself: with a broken part it is broken.
  const twice = make(on3, vertex(1), fragment(1))
  assert.ok(twice.ahead)
  const [, second] = twice.parts
  on3.detachShader(twice, second)
  on3.attachShader(twice, s3)
  on3.linkProgram(twice)
  assert.ok(!twice.ahead && !on3.getProgramParameter(twice, on3.LINK_STATUS), 'the first link answers for the second')
  on3.detachShader(twice, s3)
  on3.attachShader(twice, second)
  on3.linkProgram(twice)
  assert.ok(on3.getProgramParameter(twice, on3.LINK_STATUS), 'what was set aside cannot be made after all')
  // Another picture beside it gets none of them.
  const beside = new third.scene.WebGL2RenderingContext()
  assert.ok(!make(beside, vertex(1), fragment(2)).ahead)
  // The graphics card forgets: before all is made, and after.
  third.canvas.dispatchEvent(new Event('webglcontextlost'))
  assert.ok(!make(on3, vertex(1), fragment(2)).ahead, 'a program of a lost picture is handed out')
  const fourth = browser(parallel)
  fourth.canvas.getContext('webgl2', how).lost = true
  fourth.scene.atumAhead.begin(fourth.canvas, list)
  await fourth.scene.atumAhead.ready
  // The list that such a run would write is still whole, and one that is cut short does not hold the next visit.
  const after = JSON.parse(fourth.scene.atumAhead.list())
  assert.deepEqual([after.first, after.programs.length], [4, 5])
  const fifth = browser(parallel)
  fifth.scene.atumAhead.begin(fifth.canvas, JSON.stringify({ ...plan, programs: plan.programs.slice(0, 2) }))
  await fifth.scene.atumAhead.ready

  // By occasion and by screen density: record 1x and 2x with dusk/night/rain, then play on 2x.
  const rec1 = browser(parallel, 'BAD', true, 1), gl1 = rec1.canvas.getContext('webgl2', how)
  make(gl1, vertex(1), fragment(1)) // early, 1x
  rec1.scene.atumAhead.seen()
  make(gl1, vertex(1), fragment(10)) // drive, 1x-only
  rec1.scene.atumAhead.at('dusk')
  make(gl1, vertex(1), fragment(11)) // dusk, 1x-only
  const list1 = rec1.scene.atumAhead.list()

  const rec2 = browser(parallel, 'BAD', true, 2), gl2 = rec2.canvas.getContext('webgl2', how)
  rec2.scene.atumAhead.begin(rec2.canvas, list1)
  await rec2.scene.atumAhead.ready
  make(gl2, vertex(1), fragment(1)) // early, shared 1x+2x
  rec2.scene.atumAhead.seen()
  make(gl2, vertex(1), fragment(20)) // drive, 2x
  rec2.scene.atumAhead.at('dusk')
  const duskShared = make(gl2, vertex(1), fragment(21)) // dusk, also used at night
  make(gl2, vertex(1), fragment(22)) // dusk-only
  rec2.scene.atumAhead.at('night')
  gl2.useProgram(duskShared) // marks duskShared as needed at night too
  make(gl2, vertex(1), fragment(23)) // night-only
  const list2 = rec2.scene.atumAhead.list()
  rec2.scene.atumAhead.at('ice snow')
  make(gl2, vertex(1), fragment(24))
  const both = JSON.parse(rec2.scene.atumAhead.list())
  const iceSnow = (1 << both.occasions.indexOf('ice')) | (1 << both.occasions.indexOf('snow'))
  assert.ok(both.programs.some((r) => r[3] === iceSnow), 'two names became one occasion')

  // In play on 2x: only 2x early + drive (2 programs) are made at startup; 1x and dusk/night wait in compact standby.
  const play2 = browser(parallel, 'BAD', false, 2), a2 = play2.scene.atumAhead
  a2.begin(play2.canvas, list2)
  await a2.ready
  await new Promise((then) => setTimeout(then, 150))
  assert.equal(play2.card.linked, 2, 'only active density early + drive should compile at start')
  assert.equal(a2.pending('dusk'), 2)
  assert.equal(a2.readyFor('dusk'), false)
  // Ask for dusk ahead of time: both dusk programs compile in background, then Godot takes one and over('dusk') frees the unclaimed one.
  await a2.soon('dusk', true)
  assert.equal(a2.readyFor('dusk'), true)
  assert.equal(play2.card.linked, 4)
  const g2 = play2.canvas.getContext('webgl2', how)
  make(g2, vertex(1), fragment(1))
  make(g2, vertex(1), fragment(20))
  make(g2, vertex(1), fragment(21))
  assert.deepEqual([a2.taken, a2.missed, a2.hurried], [3, 0, 0])
  const delBefore = play2.card.deleted
  a2.over('dusk')
  assert.equal(play2.card.deleted, delBefore + 1, 'unclaimed dusk-only program should be deleted on over()')
  assert.equal(a2.pending('dusk'), 1, 'untaken dusk program stays re-preparable in standby')
  // Night skips duskShared (already taken by Godot) and compiles only night-only (1 program).
  assert.equal(a2.pending('night'), 1)
  await a2.soon('night', true)
  assert.equal(play2.card.linked, 5)
  make(g2, vertex(1), fragment(23))
  assert.deepEqual([a2.taken, a2.missed, a2.hurried], [4, 0, 0])

  // A cancelled ask releases its caller, even if a later visit never comes.
  const dropped = a2.soon('dusk')
  a2.over('dusk')
  const settled = (p) => Promise.race([p.then(() => true), new Promise((resolve) => setTimeout(() => resolve(false), 500))])
  assert.ok(await settled(dropped), 'over left a caller waiting for a cancelled occasion')
  await a2.soon('dusk')
  make(g2, vertex(1), fragment(22))
  assert.deepEqual(JSON.parse(a2.list()).lines, [], 'claimed the last standby program but kept all its source')

  const failed = browser(parallel, '#define F 23', false, 2), a3 = failed.scene.atumAhead
  a3.begin(failed.canvas, list2)
  await a3.ready
  assert.ok(await settled(a3.soon('night', true)) && a3.readyFor('night'), 'a refused link holds the curtain shut')
  assert.equal(make(failed.canvas.gl, vertex(1), fragment(23)), 'bad: #define F 23')
  if (parallel) {
    // A driver that never reports completion must not prevent engine.start().
    const slow = browser(true, 'BAD', false, 2), a4 = slow.scene.atumAhead
    let time = 0
    slow.scene.performance = { now: () => time }
    slow.canvas.getContext('webgl2', how).stalled = true
    a4.begin(slow.canvas, list2)
    time = 120000
    assert.ok(await settled(a4.ready) && slow.card.deleted === slow.card.linked, 'an unresponsive driver held startup or kept its programs')
  }
}

// courier.js: inflate failure must keep the original bytes and fall through with code 200 (not null whole -> code 0).
{
  const raw = new Uint8Array([0x01, 0x02, 0x03, 0x04, 0x05])
  let workerSrc = ''
  const msgs = []
  let onWorkerMsg = null
  const mockWorker = class {
    constructor(url) {
      this._fn = vm.runInNewContext(`(() => { let onmessage; const postMessage = (d) => __out(d); ${workerSrc}; return (d) => onmessage({ data: d }) })()`, {
        __out: (d) => { msgs.push(d); if (this.onmessage) this.onmessage({ data: d }) },
        fetch: async () => ({ status: 200, body: new Blob([raw]).stream() }),
        AbortController, Blob, DecompressionStream, Map, Uint8Array, performance,
      })
    }
    postMessage(data) { Promise.resolve().then(() => this._fn(data)) }
  }
  const window = {}
  const mockBlob = class extends Blob {
    constructor(parts, opts) { super(parts, opts); if (opts?.type === 'text/javascript') workerSrc = String(parts[0]) }
  }
  vm.runInNewContext(readFileSync(join(web, 'courier.js'), 'utf8'), {
    window, Worker: mockWorker, Blob: mockBlob, URL: { createObjectURL: () => 'blob:mock' }, Map,
  })
  window.atumCourier.ask(1, 'http://mock/bad.bin', 'inflate')
  for (let i = 0; i < 40 && window.atumCourier.code(1) < 0; i++) await new Promise((r) => setTimeout(r, 15))
  assert.equal(window.atumCourier.code(1), 200, 'courier inflate fallback lost raw bytes and returned code 0')
  assert.equal(window.atumCourier.inflated(1), false, 'courier marked invalid deflate as inflated')
  assert.deepEqual(Array.from(new Uint8Array(window.atumCourier.peek(1))), Array.from(raw), 'courier inflate fallback altered raw bytes')
  window.atumCourier.drop(1)
}

// heap.mjs: narrow _emscripten_resize_heap growth step (~4%, min 8 MiB, max 16 MiB) and fail unless matched once.
{
  const sample = `var _emscripten_resize_heap=requestedSize=>{var oldSize=HEAPU8.length;for(var cutDown=1;cutDown<=4;cutDown*=2){${OLD_HEAP_STEP};return Math.max(requestedSize,overGrownHeapSize)}}`
  const patched = patchHeap(sample)
  assert.ok(!patched.includes(OLD_HEAP_STEP))
  assert.throws(() => patchHeap('var unrelated=1;'), /found 0/)
  assert.throws(() => patchHeap(OLD_HEAP_STEP + ';' + OLD_HEAP_STEP), /found 2/)
  const stepOf = (oldMiB, reqMiB) => {
    const box = { HEAPU8: { length: oldMiB * 1048576 }, Math }
    vm.runInNewContext(patched, box)
    return box._emscripten_resize_heap(reqMiB * 1048576) / 1048576
  }
  assert.equal(stepOf(64, 65), 72, '64 MiB grows by min 8 MiB -> 72 MiB')
  assert.equal(stepOf(250, 251), 260, '250 MiB grows by 4% (+10 MiB) -> 260 MiB')
  assert.ok(Math.abs(stepOf(344, 345) - (344 + 344 * 0.04)) < 1e-6, '344 MiB grows by ~4% (+13.76 MiB)')
  assert.equal(stepOf(344, 374), 374, '344 MiB needing +30 MiB grows to 374 MiB without +68 MiB overshoot')
  assert.equal(stepOf(500, 501), 516, '500 MiB caps step at max 16 MiB -> 516 MiB')
}

// Proposal 1 (ahead.js pipeline recording, 0-pixel pre-warm with full GL state restoration, quiet skip, budget cap, throttling, reload prefer, progress).
{
  // Authoritative WebGL 1.0 + WebGL 2.0 IDL valid getParameter(pname) enums (excludes bind targets like 0x8CA8 READ_FRAMEBUFFER).
  const VALID_WEBGL2_PNAMES = new Set([
    0x0B21, 0x0B44, 0x0B45, 0x0B46, 0x0B70, 0x0B71, 0x0B72, 0x0B73, 0x0B74,
    0x0B90, 0x0B91, 0x0B92, 0x0B93, 0x0B94, 0x0B95, 0x0B96, 0x0B97, 0x0B98,
    0x0BA2, 0x0BD0, 0x0BE2, 0x0C02, 0x0C10, 0x0C11, 0x0C22, 0x0C23,
    0x0CF2, 0x0CF3, 0x0CF4, 0x0CF5, 0x0D02, 0x0D03, 0x0D04, 0x0D05,
    0x0D33, 0x0D3A, 0x0D50, 0x0D52, 0x0D53, 0x0D54, 0x0D55, 0x0D56, 0x0D57,
    0x1F00, 0x1F01, 0x1F02, 0x2A00, 0x8005, 0x8009, 0x8037, 0x8038,
    0x8069, 0x806A, 0x806D, 0x806E, 0x8073, 0x809E, 0x80A0, 0x80A8, 0x80A9, 0x80AA, 0x80AB,
    0x80C8, 0x80C9, 0x80CA, 0x80CB, 0x80E8, 0x80E9, 0x8192, 0x846D, 0x846E,
    0x84E0, 0x84E8, 0x84FD, 0x8514, 0x851C, 0x85B5, 0x86A3,
    0x8800, 0x8801, 0x8802, 0x8803, 0x8824, 0x8825, 0x8826, 0x8827, 0x8828, 0x8829, 0x882A, 0x882B, 0x882C,
    0x882D, 0x882E, 0x882F, 0x8830, 0x8831, 0x8832, 0x8833, 0x8834, 0x883D,
    0x8869, 0x8872, 0x8894, 0x8895, 0x88ED, 0x88EF, 0x88FF, 0x8919,
    0x8A28, 0x8A2B, 0x8A2D, 0x8A2E, 0x8A2F, 0x8A30, 0x8A31, 0x8A32, 0x8A33, 0x8A34,
    0x8B49, 0x8B4A, 0x8B4B, 0x8B4C, 0x8B4D, 0x8B8B, 0x8B8C, 0x8B8D,
    0x8C1D, 0x8C80, 0x8C89, 0x8C8A, 0x8C8B, 0x8C8F,
    0x8CA3, 0x8CA4, 0x8CA5, 0x8CA6, 0x8CA7, 0x8CAA, 0x8CDF, 0x8D57, 0x8D69, 0x8D6B,
    0x8DFB, 0x8DFC, 0x8DFD, 0x8E22, 0x8E23, 0x8E24, 0x8E25,
    0x8F36, 0x8F37, 0x9111, 0x9122, 0x9123, 0x9124, 0x9125, 0x9240, 0x9241, 0x9243,
  ])
  const makeStatefulEnv = ({ generic = null, record = false, dpr = 1, badFormats = new Set(), slowSync = false, slowDrawMs = 0, storage = new Map(), clock = false } = {}) => {
    const draws = [], errors = []
    let nextId = 1, syncPolls = 0, rafCb = null, timersScheduled = 0
    let fencesCreated = 0, fencesDeleted = 0, flushesAfterFence = 0, fenceNeedsFlush = false, extraMs = 0
    const doc = new EventTarget()
    doc.hidden = false
    // Drive animation ticks and timer callbacks on the same clock in the frame pacing tests.
    // A busy CI host can pause Node between two otherwise identical graphics calls.
    const queue = []
    let time = 1
    const trackedSetTimeout = (fn, ms) => {
      timersScheduled++
      if (!clock) return setTimeout(fn, ms)
      queue.push({ fn, at: time + ms })
      return timersScheduled
    }
    const advance = (ms) => {
      const until = time + ms
      for (let count = 0; queue.length; count++) {
        assert.ok(count < 1000, 'timer loop made no progress')
        queue.sort((a, b) => a.at - b.at)
        if (queue[0].at > until) break
        const { fn, at } = queue.shift()
        time = at
        fn()
      }
      time = until
    }
    let stallSync = slowSync
    const perf = { now: () => (clock ? time : performance.now()) + extraMs }
    class StatefulGL {
      COMPILE_STATUS = 1; LINK_STATUS = 2
      constructor() {
        this.st = {
          prog: null, vao: null, drawFbo: null, readFbo: null, arrBuf: null, ubo: null,
          ubo0: null, ubo0Start: 0, ubo0Size: 0, actTex: 33984, tex2d: new Map(), texArr: new Map(), texCube: new Map(), rb: null,
          vp: [0, 0, 1280, 720], scOn: false, sc: [0, 0, 1280, 720],
          bOn: false, bSrcRgb: 1, bDstRgb: 0, bSrcA: 1, bDstA: 0, bEqRgb: 32774, bEqA: 32774,
          dOn: false, dFunc: 513, dMask: true, cOn: false, cMode: 1029, sOn: false,
          cm: [true, true, true, true], disc: false, tfActive: false, tfPaused: false,
        }
        this.glErr = 0
        this.badPnames = []
        this.paramQueries = 0
        this.errorChecks = 0
        this.linked = 0
        this.inFlightMax = 0
        this._inFlight = 0
      }
      snapshot() {
        const s = this.st
        return {
          ...s,
          tex2d: Object.fromEntries([...s.tex2d.entries()].filter(([, v]) => v != null).map(([k, v]) => [k, v.id])),
          prog: s.prog?.id ?? null, vao: s.vao?.id ?? null,
          drawFbo: s.drawFbo?.id ?? null, readFbo: s.readFbo?.id ?? null,
          arrBuf: s.arrBuf?.id ?? null, ubo: s.ubo?.id ?? null, ubo0: s.ubo0?.id ?? null, rb: s.rb?.id ?? null,
          vp: [...s.vp], sc: [...s.sc], cm: [...s.cm],
        }
      }
      getExtension(n) { return n === 'KHR_parallel_shader_compile' ? { COMPLETION_STATUS_KHR: 'done' } : {} }
      isContextLost() { return false }
      getError() { this.errorChecks++; const e = this.glErr; this.glErr = 0; return e }
      createShader(k) { return { id: nextId++, k } }
      shaderSource(s, t) { s.text = t }
      compileShader(s) { s.ok = !s.text.includes('BAD') }
      getShaderParameter(s) { return s.ok }
      getShaderInfoLog() { return '' }
      deleteShader() {}
      createProgram() { return { id: nextId++, with: [], samplers: { u_tex: 0, u_cube: 0 } } }
      attachShader(p, s) { p.with.push(s) }
      detachShader(p, s) { p.with = p.with.filter((x) => x !== s) }
      transformFeedbackVaryings(p, n, m) { p.out = n; p.how = m }
      linkProgram(p) { p.linked = true; p.polls = 0; this.linked++; this._inFlight++; if (this._inFlight > this.inFlightMax) this.inFlightMax = this._inFlight }
      getProgramParameter(p, w) {
        if (w === 'done') { if (++p.polls > 1) { this._inFlight = Math.max(0, this._inFlight - 1); return true } return false }
        if (w === 0x8B89) return this.inputs?.length ?? 0 // ACTIVE_ATTRIBUTES
        if (w === 0x8B86) return 2 // 2 active uniforms (sampler2D + samplerCube)
        return p.linked
      }
      getActiveAttrib(_p, i) { return this.inputs[i] }
      getAttribLocation(_p, name) { return this.inputs.find(a => a.name === name).location }
      getActiveUniform(_p, i) { return i === 0 ? { name: 'u_tex', type: 0x8B5E, size: 1 } : { name: 'u_cube', type: 0x8B60, size: 1 } }
      getUniformLocation(p, name) { return { p, name } }
      uniform1i(loc, val) { loc.p.samplers[loc.name] = val }
      getProgramInfoLog() { return '' }
      deleteProgram(p) { p.gone = true }
      useProgram(p) { this.st.prog = p }
      createBuffer() { return { id: nextId++, bytes: 0 } }
      deleteBuffer() {}
      bindBuffer(t, b) { if (t === 34962) this.st.arrBuf = b; else if (t === 0x8A11) this.st.ubo = b }
      bindBufferBase(t, idx, b) { if (t === 0x8A11 && idx === 0) { this.st.ubo = b; this.st.ubo0 = b; this.st.ubo0Start = 0; this.st.ubo0Size = 0 } }
      bindBufferRange(t, idx, b, st, sz) { if (t === 0x8A11 && idx === 0) { this.st.ubo = b; this.st.ubo0 = b; this.st.ubo0Start = st; this.st.ubo0Size = sz } }
      bufferData(t, d) { const b = t === 34962 ? this.st.arrBuf : this.st.ubo; if (b) b.bytes = d?.byteLength ?? 0 }
      createVertexArray() { return { id: nextId++, en: new Set(), at: new Map(), div: new Map() } }
      deleteVertexArray() {}
      bindVertexArray(v) { this.st.vao = v }
      enableVertexAttribArray(i) { this.st.vao?.en.add(i) }
      disableVertexAttribArray(i) { this.st.vao?.en.delete(i) }
      vertexAttribPointer(i, sz, ty, norm, str, off) { this.st.vao?.at.set(i, [0, sz, ty, norm, str, off]) }
      vertexAttribIPointer(i, sz, ty, str, off) { this.st.vao?.at.set(i, [1, sz, ty, 0, str, off]) }
      vertexAttribDivisor(i, d) { this.st.vao?.div.set(i, d) }
      createFramebuffer() { return { id: nextId++, att: new Map(), bufs: null, bad: false } }
      deleteFramebuffer() {}
      bindFramebuffer(t, f) { if (t === 36160) { this.st.drawFbo = f; this.st.readFbo = f } else if (t === 36009) this.st.drawFbo = f; else if (t === 36008) this.st.readFbo = f }
      createTexture() { return { id: nextId++, fmt: 0 } }
      deleteTexture() {}
      activeTexture(u) { this.st.actTex = u }
      bindTexture(t, tex) { if (t === 3553) this.st.tex2d.set(this.st.actTex, tex) }
      texImage2D(_t, _l, fmt) { const tex = this.st.tex2d.get(this.st.actTex); if (tex) tex.fmt = fmt }
      texStorage2D(_t, _l, fmt) {
        if (badFormats.has(fmt)) { this.glErr = 0x0500; if (this.st.drawFbo) this.st.drawFbo.bad = true; return }
        const tex = this.st.tex2d.get(this.st.actTex); if (tex) tex.fmt = fmt
      }
      createRenderbuffer() { return { id: nextId++, fmt: 0, samp: 1 } }
      deleteRenderbuffer() {}
      bindRenderbuffer(_t, r) { this.st.rb = r }
      renderbufferStorage(_t, fmt) {
        if (badFormats.has(fmt)) { this.glErr = 0x0500; if (this.st.drawFbo) this.st.drawFbo.bad = true; return }
        if (this.st.rb) { this.st.rb.fmt = fmt; this.st.rb.samp = 1 }
      }
      renderbufferStorageMultisample(_t, samp, fmt) {
        if (badFormats.has(fmt) || samp > 8) throw new Error('unsupported msaa')
        if (this.st.rb) { this.st.rb.fmt = fmt; this.st.rb.samp = samp }
      }
      framebufferTexture2D(_t, att, _tt, tex) { if (this.st.drawFbo) { this.st.drawFbo.att.set(att, tex); if (tex && badFormats.has(tex.fmt)) this.st.drawFbo.bad = true } }
      framebufferRenderbuffer(_t, att, _rt, rb) { if (this.st.drawFbo) { this.st.drawFbo.att.set(att, rb); if (rb && badFormats.has(rb.fmt)) this.st.drawFbo.bad = true } }
      drawBuffers(b) { if (this.st.drawFbo) this.st.drawFbo.bufs = Array.from(b) }
      checkFramebufferStatus() { return this.st.drawFbo?.bad ? 36054 : 36053 }
      viewport(x, y, w, h) { this.st.vp = [x, y, w, h] }
      scissor(x, y, w, h) { this.st.sc = [x, y, w, h] }
      enable(c) { if (c === 0x0C11) this.st.scOn = true; else if (c === 0x0BE2) this.st.bOn = true; else if (c === 0x0B71) this.st.dOn = true; else if (c === 0x0B44) this.st.cOn = true; else if (c === 0x0B90) this.st.sOn = true; else if (c === 0x8C89) this.st.disc = true }
      disable(c) { if (c === 0x0C11) this.st.scOn = false; else if (c === 0x0BE2) this.st.bOn = false; else if (c === 0x0B71) this.st.dOn = false; else if (c === 0x0B44) this.st.cOn = false; else if (c === 0x0B90) this.st.sOn = false; else if (c === 0x8C89) this.st.disc = false }
      isEnabled(c) { return c === 0x0C11 ? this.st.scOn : c === 0x0BE2 ? this.st.bOn : c === 0x0B71 ? this.st.dOn : c === 0x0B44 ? this.st.cOn : c === 0x0B90 ? this.st.sOn : c === 0x8C89 ? this.st.disc : false }
      blendFunc(a, b) { this.st.bSrcRgb = this.st.bSrcA = a; this.st.bDstRgb = this.st.bDstA = b }
      blendFuncSeparate(a, b, c, d) { this.st.bSrcRgb = a; this.st.bDstRgb = b; this.st.bSrcA = c; this.st.bDstA = d }
      blendEquation(a) { this.st.bEqRgb = this.st.bEqA = a }
      blendEquationSeparate(a, b) { this.st.bEqRgb = a; this.st.bEqA = b }
      depthFunc(f) { this.st.dFunc = f }
      depthMask(m) { this.st.dMask = !!m }
      cullFace(m) { this.st.cMode = m }
      colorMask(r, g, b, a) { this.st.cm = [!!r, !!g, !!b, !!a] }
      getParameter(p) {
        this.paramQueries++
        if (!VALID_WEBGL2_PNAMES.has(p)) {
          this.glErr = 0x0500
          this.badPnames.push(p)
          return null
        }
        const s = this.st
        switch (p) {
          case 0x8B8D: return s.prog; case 0x85B5: return s.vao; case 0x8CA6: return s.drawFbo; case 0x8CAA: return s.readFbo
          case 0x8894: return s.arrBuf; case 0x8A28: return s.ubo; case 0x84E0: return s.actTex
          case 0x8069: return s.tex2d.get(s.actTex) ?? null
          case 0x8C1D: return s.texArr.get(s.actTex) ?? null
          case 0x8514: return s.texCube.get(s.actTex) ?? null
          case 0x8CA7: return s.rb; case 0x0BA2: return Int32Array.from(s.vp); case 0x0C10: return Int32Array.from(s.sc)
          case 0x80C9: return s.bSrcRgb; case 0x80C8: return s.bDstRgb; case 0x80CB: return s.bSrcA; case 0x80CA: return s.bDstA
          case 0x8009: return s.bEqRgb; case 0x883D: return s.bEqA; case 0x0B74: return s.dFunc; case 0x0B72: return s.dMask
          case 0x0B45: return s.cMode; case 0x0C23: return [...s.cm]
          case 0x8E24: return s.tfActive; case 0x8E23: return s.tfPaused
          default: return null
        }
      }
      getIndexedParameter(p, idx) {
        if (idx !== 0) return null
        return p === 0x8A28 ? this.st.ubo0 : p === 0x8A29 ? this.st.ubo0Start : p === 0x8A2A ? this.st.ubo0Size : null
      }
      drawArrays(mode, first, count) {
        if (this.st.tfActive && !this.st.tfPaused) { this.glErr = 0x0502; throw new Error('drawArrays while transform feedback active') }
        if (slowDrawMs > 0) extraMs += slowDrawMs
        draws.push({
          mode, first, count, generic: generic && { ...generic }, prog: this.st.prog?.id, scissor: [...this.st.sc], scOn: this.st.scOn, vp: [...this.st.vp],
          fbo: this.st.drawFbo?.id ?? null, samplers: { ...(this.st.prog?.samplers ?? {}) }, uboBytes: this.st.ubo0?.bytes ?? 0,
        })
      }
      drawElements(mode, count) { this.drawArrays(mode, 0, count) }
      drawArraysInstanced(mode, first, count) { this.drawArrays(mode, first, count) }
      drawElementsInstanced(mode, count) { this.drawArrays(mode, 0, count) }
      drawRangeElements(mode, _s, _e, count) { this.drawArrays(mode, 0, count) }
      flush() { if (fenceNeedsFlush) { flushesAfterFence++; fenceNeedsFlush = false } }
      fenceSync() { fencesCreated++; fenceNeedsFlush = true; return { id: nextId++, polls: 0 } }
      getSyncParameter(s) { syncPolls++; return stallSync ? 0x9118 : (++s.polls >= 1 ? 0x9119 : 0x9118) }
      deleteSync() { fencesDeleted++ }
      get canvas() { return { width: 1280, height: 720 } }
    }
    if (generic) Object.assign(StatefulGL.prototype, {
      getVertexAttrib(i, pname) { return pname === 0x8626 ? generic[i] : null },
      vertexAttribI4uiv(i, val) { generic[i] = new Uint32Array(val) },
      vertexAttribI4iv(i, val) { generic[i] = new Int32Array(val) },
      vertexAttrib4fv(i, val) { generic[i] = new Float32Array(val) },
    })
    for (const n of ['getActiveUniformBlockName', 'getActiveUniformBlockParameter', 'getActiveUniforms', 'getFragDataLocation', 'getTransformFeedbackVarying', 'getUniform', 'getUniformBlockIndex', 'getUniformIndices', 'uniformBlockBinding', 'validateProgram']) StatefulGL.prototype[n] = () => 0
    class HTMLCanvasElement extends EventTarget { id = 'canvas'; getContext() { return (this.gl ??= new StatefulGL()) } }
    const localStorage = { getItem: (k) => storage.get(k) ?? null, setItem: (k, v) => storage.set(k, String(v)), removeItem: (k) => storage.delete(k) }
    const ctx = vm.createContext({
      WebGL2RenderingContext: StatefulGL, HTMLCanvasElement, performance: perf, setTimeout: trackedSetTimeout, console, devicePixelRatio: dpr,
      Uint8Array, Uint16Array, Uint32Array, Int32Array, localStorage, document: doc,
      requestAnimationFrame: (fn) => { rafCb = fn; return 1 },
    })
    ctx.window = ctx
    ctx.atumAheadRecord = record
    vm.runInContext(readFileSync(join(web, 'ahead.js'), 'utf8'), ctx)
    return {
      ctx, canvas: new HTMLCanvasElement(), draws, errors, doc, advance, tickRaf: (t) => rafCb?.(t),
      setStallSync: (v) => { stallSync = v },
      getSyncPolls: () => syncPolls, getTimers: () => timersScheduled,
      getFenceStats: () => ({ created: fencesCreated, deleted: fencesDeleted, flushesAfterFence }),
    }
  }

  // 1. Record pipelines across early, drive, town, and big_sur.
  const rec = makeStatefulEnv({ record: true })
  const rgl = rec.canvas.getContext('webgl2')
  const vao1 = rgl.createVertexArray()
  rgl.bindVertexArray(vao1)
  rgl.enableVertexAttribArray(0)
  rgl.vertexAttribPointer(0, 3, 5126, false, 12, 0)
  rgl.vertexAttribDivisor(0, 0)
  const fbo1 = rgl.createFramebuffer()
  const tex1 = rgl.createTexture()
  rgl.bindTexture(3553, tex1)
  rgl.texStorage2D(3553, 1, 0x8058, 1280, 720)
  rgl.bindFramebuffer(36009, fbo1)
  rgl.framebufferTexture2D(36009, 36064, 3553, tex1, 0)
  rgl.enable(0x0B71); rgl.depthFunc(515); rgl.depthMask(true); rgl.enable(0x0B44); rgl.cullFace(1029)
  const pEarly = make(rgl, vertex(1), fragment(1))
  rgl.drawArrays(4, 0, 36)
  // Second pipeline on same program (default FBO + blend enabled).
  rgl.bindFramebuffer(36009, null)
  rgl.enable(0x0BE2); rgl.blendFuncSeparate(770, 771, 1, 771)
  rgl.drawArrays(4, 0, 6)
  rec.ctx.atumAhead.seen()
  make(rgl, vertex(2), fragment(2))
  rgl.drawArrays(4, 0, 12) // drive
  rec.ctx.atumAhead.at('town')
  make(rgl, vertex(3), fragment(3))
  rgl.drawArrays(4, 0, 12) // town
  rec.ctx.atumAhead.at('big_sur')
  make(rgl, vertex(4), fragment(4))
  rgl.drawArrays(4, 0, 12) // big_sur
  const pipeList = rec.ctx.atumAhead.list()
  const parsedPipe = JSON.parse(pipeList)
  assert.ok(parsedPipe.pipelines && parsedPipe.pipelines.fbos.length === 2, 'recorded FBO descriptors')
  assert.deepEqual(parsedPipe.pipelines.byProgram.map((p) => p.length), [2, 1, 1, 1], 'recorded per-program pipeline counts')

  // 2. Full GL state preservation + 0-pixel scissor draw + unique sampler units + UBO binding.
  const play = makeStatefulEnv({ record: false })
  const pgl = play.canvas.getContext('webgl2')
  // Put every GL register into a non-default state BEFORE ahead.js warms pipelines!
  const sentinelProg = pgl.createProgram(); pgl.useProgram(sentinelProg)
  const sentinelVao = pgl.createVertexArray(); pgl.bindVertexArray(sentinelVao)
  const sentinelDrawFbo = pgl.createFramebuffer(), sentinelReadFbo = pgl.createFramebuffer()
  pgl.bindFramebuffer(36009, sentinelDrawFbo); pgl.bindFramebuffer(36008, sentinelReadFbo)
  const sentinelArr = pgl.createBuffer(); pgl.bindBuffer(34962, sentinelArr)
  const sentinelUbo = pgl.createBuffer(); pgl.bindBufferRange(0x8A11, 0, sentinelUbo, 256, 512)
  const sentinelTex = pgl.createTexture(); pgl.activeTexture(33986); pgl.bindTexture(3553, sentinelTex)
  const sentinelRb = pgl.createRenderbuffer(); pgl.bindRenderbuffer(36161, sentinelRb)
  pgl.viewport(17, 29, 640, 360)
  pgl.enable(0x0C11); pgl.scissor(11, 22, 333, 444)
  pgl.enable(0x0BE2); pgl.blendFuncSeparate(770, 771, 1, 772); pgl.blendEquationSeparate(32774, 32778)
  pgl.enable(0x0B71); pgl.depthFunc(516); pgl.depthMask(false)
  pgl.enable(0x0B44); pgl.cullFace(1028)
  pgl.enable(0x0B90); pgl.colorMask(true, false, true, false); pgl.enable(0x8C89)
  const beforeSnap = pgl.snapshot()

  play.ctx.atumAhead.begin(play.canvas, pipeList)
  await play.ctx.atumAhead.ready
  assert.deepEqual(pgl.badPnames, [], 'ahead.js queried invalid WebGL2 getParameter enum(s)')
  assert.deepEqual(pgl.snapshot(), beforeSnap, 'pipeline pre-warm altered WebGL state!')
  assert.equal(play.draws.length, 3, 'warmed 2 early + 1 drive pipelines behind boot curtain')
  assert.ok(play.draws.every((d) => d.count === 3 && d.scOn === true && d.scissor.join(',') === '0,0,0,0' && d.vp.join(',') === '0,0,1,1'), 'all warm draws must be 0-pixel scissor degenerate triangles')
  assert.ok(play.draws.every((d) => d.samplers.u_tex !== d.samplers.u_cube && d.uboBytes >= 65536), 'warm draws assign distinct sampler units and bind a scratch UBO')
  assert.equal(play.ctx.atumAhead.pipesWarmed, 3)
  assert.equal(play.ctx.atumAhead.pipesSkipped, 0)
  // progress(names) counts both link + pipeline warms for standby occasions.
  assert.deepEqual({ ...play.ctx.atumAhead.progress('big_sur') }, { done: 0, total: 2 })
  await play.ctx.atumAhead.soon('big_sur', true)
  assert.deepEqual({ ...play.ctx.atumAhead.progress('big_sur') }, { done: 2, total: 2 })
  assert.deepEqual(pgl.snapshot(), beforeSnap, 'scene curtain pre-warm also leaves WebGL state untouched')

  // 3. Quiet skip for unsupported FBO format, throwing MSAA sample count, and invalid VAO attribute.
  const badPlan = JSON.parse(pipeList)
  badPlan.pipelines.fbos.push({ att: [[36064, 'T', 0x9999, 1]] }) // unsupported texture format
  badPlan.pipelines.fbos.push({ att: [[36064, 'R', 0x8058, 16]] }) // throwing MSAA samples
  badPlan.pipelines.vaos.push([[0, 0, 99, 5126, 0, 12, 0]]) // invalid attrib size 99
  badPlan.pipelines.byProgram[0].push([2, 0, 0], [3, 0, 0], [0, 1, 0])
  const badEnv = makeStatefulEnv({ record: false, badFormats: new Set([0x9999]) })
  const bgl = badEnv.canvas.getContext('webgl2')
  const badBefore = bgl.snapshot()
  badEnv.ctx.atumAhead.begin(badEnv.canvas, JSON.stringify(badPlan))
  await badEnv.ctx.atumAhead.ready
  assert.deepEqual(bgl.snapshot(), badBefore, 'quietly skipped bad pipelines still restore GL state')
  assert.equal(bgl.getError(), 0, 'bad pipelines must drain GL errors')
  assert.equal(badEnv.ctx.atumAhead.pipesWarmed, 3)
  assert.equal(badEnv.ctx.atumAhead.pipesSkipped, 3)

  // A recorded layout can lack the integer attribute of an active
  // program. A float fallback at that location would be a WebGL error.
  const typed = makeStatefulEnv({ record: false })
  const vgl = typed.canvas.getContext('webgl2')
  vgl.inputs = [{ name: 'weights', location: 0, size: 1, type: 0x8B51 },
                { name: 'bones', location: 7, size: 1, type: 0x8DC8 }]
  const typedPlan = JSON.parse(pipeList)
  const layouts = typedPlan.pipelines.vaos
  const base = layouts[0]
  const n = layouts.length
  layouts.push([...base, [7, 0, 4, 5123, 0, 8, 0]],  // float-converted
               [...base, [7, 1, 4, 5122, 0, 8, 0]],  // signed instead of unsigned
               [...base, [7, 1, 4, 5123, 0, 8, 0]])  // genuine uvec4
  typedPlan.pipelines.byProgram[0].push([0, n, 0], [0, n + 1, 0], [0, n + 2, 0])
  const untouched = vgl.snapshot()
  typed.ctx.atumAhead.begin(typed.canvas, JSON.stringify(typedPlan))
  await typed.ctx.atumAhead.ready
  assert.equal(typed.draws.length, 1, 'only the unsigned integer layout can warm this program')
  assert.equal(typed.ctx.atumAhead.pipesSkipped, 5)
  assert.deepEqual(vgl.snapshot(), untouched, 'skipping mismatched vertex inputs changed GL state')

  // The font and skeleton shaders have unbound integer inputs. Defaults
  // belong to the context, including their numerical type, across VAOs.
  const oldDefaults = { 7: new Float32Array([.25, .5, 1, 1]), 8: new Uint32Array([9, 5, 4, 2]),
    9: new Float32Array([1, 0, 0, 1]), 10: new Int32Array([2, -1, 1, 9]) }
  const generic = { ...oldDefaults }
  const masked = makeStatefulEnv({ generic })
  masked.canvas.getContext('webgl2').inputs = [...vgl.inputs, { name: 'axis', location: 8, size: 1, type: 0x8B55 },
    { name: 'basis', location: 9, size: 1, type: 0x8B5A }]
  masked.ctx.atumAhead.begin(masked.canvas, JSON.stringify(typedPlan))
  await masked.ctx.atumAhead.ready
  assert.equal(masked.draws.length, 4)
  assert.equal(masked.ctx.atumAhead.pipesSkipped, 2)
  assert.deepEqual(masked.draws[0].generic[7], new Uint32Array([0, 0, 0, 1]))
  assert.deepEqual(masked.draws[0].generic[8], new Int32Array([0, 0, 0, 1]))
  assert.deepEqual([...masked.draws[0].generic[10]], [0, 0, 0, 1])
  assert.equal(masked.draws[0].generic[10].constructor.name, 'Float32Array')
  assert.deepEqual(generic, oldDefaults, 'generic inputs must retain the game’s values and types')

  // 4. Boot budget cap: slow GPU fence stops waiting once bootBudgetMs is spent.
  const budEnv = makeStatefulEnv({ record: false, slowSync: true, slowDrawMs: 20 })
  assert.ok(budEnv.ctx.atumAhead.bootBudgetMs <= 250, 'returning players should not wait seconds for optional warm draws')
  budEnv.ctx.atumAhead.bootBudgetMs = 30
  const tBud = performance.now()
  budEnv.ctx.atumAhead.begin(budEnv.canvas, pipeList)
  await budEnv.ctx.atumAhead.ready
  assert.ok(budEnv.getFenceStats().created > 0, 'boot budget test must actually create a fence')
  assert.ok(performance.now() - tBud < 500, 'boot warm-up must exit promptly when bootBudgetMs is spent')

  // 5. Open-play throttling: skips ticks when last rAF > 22 ms and caps in-flight links to <= 2.
  const thrEnv = makeStatefulEnv({ record: false })
  thrEnv.ctx.atumAhead.begin(thrEnv.canvas, pipeList)
  await thrEnv.ctx.atumAhead.ready
  thrEnv.ctx.atumAhead.seen()
  thrEnv.ctx.curtain = 'open'
  thrEnv.tickRaf(100); thrEnv.tickRaf(140) // 40 ms slow frame!
  const beforeSlowLinks = thrEnv.canvas.gl.linked
  thrEnv.ctx.atumAhead.soon('town', false)
  await new Promise((r) => setTimeout(r, 120))
  assert.equal(thrEnv.canvas.gl.linked, beforeSlowLinks, 'must pause background links while frame time > 22 ms')
  thrEnv.tickRaf(156) // 16 ms healthy frame!
  await new Promise((r) => setTimeout(r, 220))
  assert.ok(thrEnv.canvas.gl.linked > beforeSlowLinks, 'resumes background links once frames are healthy')

  // 6. Reload in the middle of the trip (prefer('big_sur')): prepares big_sur FIRST and skips Santa Monica drive at boot!
  const sharedStorage = new Map()
  const preEnv = makeStatefulEnv({ record: false, storage: sharedStorage })
  preEnv.ctx.atumAhead.prefer('big_sur')
  assert.equal(sharedStorage.get('atumAheadPlace'), 'big_sur')
  const reloadEnv = makeStatefulEnv({ record: false, storage: sharedStorage })
  reloadEnv.ctx.atumAhead.begin(reloadEnv.canvas, pipeList)
  await reloadEnv.ctx.atumAhead.ready
  assert.equal(reloadEnv.ctx.atumAhead.readyFor('big_sur'), true, 'reloaded place big_sur must be ready at boot')
  assert.equal(reloadEnv.ctx.atumAhead.readyFor('drive'), false, 'Santa Monica drive stays deferred when reloading at big_sur')
  assert.equal(reloadEnv.canvas.gl.linked, 2, 'only early + big_sur linked on mid-trip reload')

  // 7. F8: sampler uniforms reset to 0 before program goes to Godot, and warming skips while transform feedback is active & unpaused.
  const f8Env = makeStatefulEnv({ record: false })
  const f8gl = f8Env.canvas.getContext('webgl2')
  f8Env.ctx.atumAhead.begin(f8Env.canvas, pipeList)
  await f8Env.ctx.atumAhead.ready
  assert.ok(f8Env.draws.every((d) => d.samplers.u_tex !== d.samplers.u_cube), 'warm draw used unique sampler units')
  const handed = make(f8gl, vertex(1), fragment(1))
  assert.ok(handed.ahead, 'expected warmed program from ahead')
  assert.deepEqual(handed.ahead.samplers, { u_tex: 0, u_cube: 0 }, 'sampler uniforms must be reset to 0 before handing program to Godot')
  // Transform feedback active & unpaused: warming must wait (no draw, no GL error), then proceed once paused.
  const drawsBeforeTf = f8Env.draws.length
  f8gl.st.tfActive = true
  f8gl.st.tfPaused = false
  const tfDone = f8Env.ctx.atumAhead.soon('big_sur', true)
  await new Promise((r) => setTimeout(r, 80))
  assert.equal(f8Env.draws.length, drawsBeforeTf, 'must not issue warm draws while transform feedback is active and unpaused')
  assert.equal(f8gl.getError(), 0, 'transform feedback guard must leave zero GL errors')
  f8gl.st.tfPaused = true
  await tfDone
  assert.equal(f8Env.draws.length, drawsBeforeTf + 1, 'warm draw must resume once transform feedback is paused')

  // 8. F9: density bitmask on each pipeline tuple; filter before queueing; older 3-element tuples still work.
  const recD1 = makeStatefulEnv({ record: true, dpr: 1 }), glD1 = recD1.canvas.getContext('webgl2')
  const vD1 = glD1.createVertexArray(); glD1.bindVertexArray(vD1); glD1.enableVertexAttribArray(0); glD1.vertexAttribPointer(0, 3, 5126, false, 12, 0)
  const fD1 = glD1.createFramebuffer(), tD1 = glD1.createTexture()
  glD1.bindTexture(3553, tD1); glD1.texStorage2D(3553, 1, 0x8058, 1280, 720)
  glD1.bindFramebuffer(36009, fD1); glD1.framebufferTexture2D(36009, 36064, 3553, tD1, 0)
  make(glD1, vertex(1), fragment(1))
  glD1.drawArrays(4, 0, 6)
  const listD1 = recD1.ctx.atumAhead.list()
  const recD2 = makeStatefulEnv({ record: true, dpr: 2 }), glD2 = recD2.canvas.getContext('webgl2')
  recD2.ctx.atumAhead.begin(recD2.canvas, listD1)
  await recD2.ctx.atumAhead.ready
  const vD2 = glD2.createVertexArray(); glD2.bindVertexArray(vD2); glD2.enableVertexAttribArray(0); glD2.vertexAttribPointer(0, 3, 5126, false, 12, 0)
  const fD2 = glD2.createFramebuffer(), tD2 = glD2.createTexture()
  glD2.bindTexture(3553, tD2); glD2.texStorage2D(3553, 1, 0x881A, 2560, 1440)
  glD2.bindFramebuffer(36009, fD2); glD2.framebufferTexture2D(36009, 36064, 3553, tD2, 0)
  make(glD2, vertex(1), fragment(1))
  glD2.drawArrays(4, 0, 6)
  // Also draw the shared default FBO at dpr=2 (not dpr=1) and record a shared pipeline at both densities via a second draw into RGBA8.
  const listD12 = recD2.ctx.atumAhead.list()
  const parsedD12 = JSON.parse(listD12)
  assert.equal(parsedD12.pipelines.byProgram[0].length, 2, 'program shared across 1x and 2x has 2 density-specific pipelines')
  assert.deepEqual(parsedD12.pipelines.byProgram[0].map((t) => t[3]), [1, 2], 'each pipeline tuple stores its density bitmask')
  const playD1 = makeStatefulEnv({ record: false, dpr: 1 })
  playD1.ctx.atumAhead.begin(playD1.canvas, listD12)
  await playD1.ctx.atumAhead.ready
  assert.equal(playD1.ctx.atumAhead.pipesAll, 1, 'dpr=1 must filter out dpr=2-only pipeline before queueing')
  assert.equal(playD1.ctx.atumAhead.pipesWarmed, 1)
  assert.equal(playD1.draws.length, 1)
  const playD2 = makeStatefulEnv({ record: false, dpr: 2 })
  playD2.ctx.atumAhead.begin(playD2.canvas, listD12)
  await playD2.ctx.atumAhead.ready
  assert.equal(playD2.ctx.atumAhead.pipesAll, 1, 'dpr=2 must filter out dpr=1-only pipeline before queueing')
  assert.equal(playD2.ctx.atumAhead.pipesWarmed, 1)
  // Older 3-element pipeline tuples without density bitmask still work.
  const legacyPlan = JSON.parse(listD12)
  legacyPlan.pipelines.byProgram = legacyPlan.pipelines.byProgram.map((arr) => arr.map(([fi, vi, si]) => [fi, vi, si]))
  const playLegacy = makeStatefulEnv({ record: false, dpr: 1 })
  playLegacy.ctx.atumAhead.begin(playLegacy.canvas, JSON.stringify(legacyPlan))
  await playLegacy.ctx.atumAhead.ready
  assert.equal(playLegacy.ctx.atumAhead.pipesAll, 2, 'legacy 3-element pipeline list must still work')
  assert.equal(playLegacy.ctx.atumAhead.pipesWarmed, 2)

  // 9. F4: steady 30 fps machine prepares work, bounded postponements guarantee progress under spikes, hidden tab schedules no timers.
  const fps30 = makeStatefulEnv({ record: false, clock: true })
  fps30.ctx.atumAhead.begin(fps30.canvas, pipeList)
  fps30.advance(100)
  await fps30.ctx.atumAhead.ready
  fps30.ctx.atumAhead.seen()
  fps30.ctx.curtain = 'open'
  for (let i = 0; i < 8; i++) fps30.tickRaf(100 + i * 33.4) // steady 30 fps
  const linkedBefore30 = fps30.canvas.gl.linked
  fps30.ctx.atumAhead.soon('town', false)
  fps30.advance(320)
  assert.ok(fps30.canvas.gl.linked > linkedBefore30 && fps30.ctx.atumAhead.readyFor('town'), 'steady 30 fps machine must prepare background work instead of starving at 22 ms')
  // Sustained spike well above steady frame time: postpones initially, then forces 1 single item after bounded postponements.
  const linkedBeforeSpike = fps30.canvas.gl.linked
  fps30.tickRaf(500); fps30.tickRaf(620) // 120 ms spike!
  fps30.ctx.atumAhead.soon('big_sur', false)
  fps30.advance(120)
  assert.equal(fps30.canvas.gl.linked, linkedBeforeSpike, 'spike above steady frame time should postpone initially')
  fps30.advance(600)
  assert.ok(fps30.canvas.gl.linked > linkedBeforeSpike, 'bounded postponements must eventually make progress on 1 item')
  // Hidden tab: stops scheduling timers while hidden, resumes on visibilitychange.
  const hidEnv = makeStatefulEnv({ record: false, clock: true })
  hidEnv.ctx.atumAhead.begin(hidEnv.canvas, pipeList)
  hidEnv.advance(100)
  await hidEnv.ctx.atumAhead.ready
  hidEnv.ctx.atumAhead.seen()
  hidEnv.ctx.curtain = 'open'
  hidEnv.advance(120) // let initial drive settle
  hidEnv.doc.hidden = true
  const timersHiddenBefore = hidEnv.getTimers()
  hidEnv.ctx.atumAhead.soon('town', false)
  hidEnv.advance(220)
  assert.equal(hidEnv.getTimers(), timersHiddenBefore, 'must not schedule timers while tab is hidden')
  hidEnv.doc.hidden = false
  hidEnv.doc.dispatchEvent(new Event('visibilitychange'))
  hidEnv.advance(320)
  assert.equal(hidEnv.ctx.atumAhead.readyFor('town'), true, 'must resume background work when tab becomes visible')

  // 10. F5: flush after fenceSync; an unsignaled fence times out during urgent work, gives up warming, releases waiters, and stops timers.
  const f5Plan = JSON.parse(pipeList)
  // Give big_sur (program 3) two pipelines so the first draw creates a fence that blocks the second pipeline.
  f5Plan.pipelines.byProgram[3].push([0, 0, 0, 1])
  const stuckEnv = makeStatefulEnv({ record: false, slowSync: false, slowDrawMs: 20 })
  stuckEnv.ctx.atumAhead.syncTimeoutMs = 40
  stuckEnv.ctx.atumAhead.begin(stuckEnv.canvas, JSON.stringify(f5Plan))
  await stuckEnv.ctx.atumAhead.ready
  // Now stall fences specifically when urgent scene work runs.
  stuckEnv.setStallSync(true)
  const beforeUrgFences = stuckEnv.getFenceStats().created
  const urgentWait = stuckEnv.ctx.atumAhead.soon('big_sur', true)
  const resolved = await Promise.race([urgentWait.then(() => true), new Promise((r) => setTimeout(() => r(false), 500))])
  const afterStats = stuckEnv.getFenceStats()
  assert.ok(afterStats.created > beforeUrgFences, 'F5 test must really create a fence during urgent work')
  assert.ok(afterStats.flushesAfterFence >= afterStats.created, 'gl.flush() must be called after fenceSync()')
  assert.equal(resolved, true, 'urgent waiter must resolve after unsignaled fence times out')
  assert.equal(stuckEnv.ctx.atumAhead.pending('big_sur'), 0, 'pending must reach 0 after warming gives up')
  assert.equal(afterStats.deleted, afterStats.created, 'timed-out fence must be deleted')
  await new Promise((r) => setTimeout(r, 80))
  const timersAfterDone = stuckEnv.getTimers()
  await new Promise((r) => setTimeout(r, 120))
  assert.equal(stuckEnv.getTimers(), timersAfterDone, 'timers must stop completely after unsignaled fence gives up')

  // 11. F2 & F3 (engine): drive stays in standby on fresh start (can be dropped via over('drive') and rebuilt via soon('drive', true));
  // reloading at big_sur then returning to SM via soon('drive', true) builds drive; multi-occasion prefer('big_sur town') boots both.
  const f2Fresh = makeStatefulEnv({ record: false })
  f2Fresh.ctx.atumAhead.begin(f2Fresh.canvas, pipeList)
  await f2Fresh.ctx.atumAhead.ready
  assert.equal(f2Fresh.ctx.atumAhead.readyFor('drive'), true, 'fresh start compiles drive')
  const delBeforeDrive = f2Fresh.canvas.gl.linked
  f2Fresh.ctx.atumAhead.over('drive')
  assert.ok(f2Fresh.ctx.atumAhead.pending('drive') > 0, 'after over(drive), exclusive drive rows must remain rebuildable in standby')
  await f2Fresh.ctx.atumAhead.soon('drive', true)
  assert.equal(f2Fresh.ctx.atumAhead.readyFor('drive'), true, 'returning to drive must rebuild exclusive drive rows')
  assert.ok(f2Fresh.canvas.gl.linked > delBeforeDrive, 'rebuilding drive must re-link its dropped exclusive program')
  // Reload at big_sur (prefer('big_sur')), then return to Santa Monica (soon('drive', true)).
  const bixbyStore = new Map()
  const f2Save = makeStatefulEnv({ record: false, storage: bixbyStore })
  f2Save.ctx.atumAhead.prefer('big_sur')
  const f2Rel = makeStatefulEnv({ record: false, storage: bixbyStore })
  f2Rel.ctx.atumAhead.begin(f2Rel.canvas, pipeList)
  await f2Rel.ctx.atumAhead.ready
  assert.equal(f2Rel.ctx.atumAhead.readyFor('big_sur'), true)
  assert.ok(f2Rel.ctx.atumAhead.pending('drive') > 0, 'drive is deferred after reload at big_sur')
  await f2Rel.ctx.atumAhead.soon('drive', true)
  assert.equal(f2Rel.ctx.atumAhead.readyFor('drive'), true, 'returning from Bixby to SM prepares deferred drive')
  // Multi-occasion prefer (e.g. evening reload: 'big_sur town' or 'drive evening').
  const eveStore = new Map()
  const f3Save = makeStatefulEnv({ record: false, storage: eveStore })
  f3Save.ctx.atumAhead.prefer('big_sur town')
  const f3Rel = makeStatefulEnv({ record: false, storage: eveStore })
  f3Rel.ctx.atumAhead.begin(f3Rel.canvas, pipeList)
  await f3Rel.ctx.atumAhead.ready
  assert.equal(f3Rel.ctx.atumAhead.readyFor('big_sur town'), true, 'multi-occasion prefer prepares all named occasions at boot')
  assert.ok(f3Rel.ctx.atumAhead.pending('drive') > 0, 'unpreferred drive stays deferred during multi-occasion reload')

  // 12. F6: batching GL state save/restore and error drains avoids per-pipeline getParameter/getError IPC overhead.
  const f6Plan = JSON.parse(pipeList)
  // Give early program 0 ten distinct valid pipelines (different blend/depth modes on cached FBOs) warmed in one boot batch.
  for (let k = 1; k < 10; k++) {
    const si = f6Plan.pipelines.states.push([1, [770, 771, 1, 771], [32774, 32774], k & 1, 513 + (k % 4), k & 1, 0, 1029, 0, 15, 4]) - 1
    f6Plan.pipelines.byProgram[0].push([0, 0, si, 1])
  }
  const f6Env = makeStatefulEnv({ record: false })
  const f6gl = f6Env.canvas.getContext('webgl2')
  const f6Before = f6gl.snapshot()
  f6Env.ctx.atumAhead.begin(f6Env.canvas, JSON.stringify(f6Plan))
  await f6Env.ctx.atumAhead.ready
  assert.deepEqual(f6gl.snapshot(), f6Before, 'batched warm must still restore every GL state register')
  assert.deepEqual(f6gl.badPnames, [], 'batched warm must query only valid WebGL2 pnames')
  assert.equal(f6Env.ctx.atumAhead.pipesWarmed, 12)
  assert.ok(f6gl.paramQueries < 120, `too many getParameter calls for 12 batched pipelines: ${f6gl.paramQueries}`)
  assert.ok(f6gl.errorChecks < 15, `too many synchronous getError calls for 12 batched pipelines: ${f6gl.errorChecks}`)
}

// pack.mjs: Godot 4.7.2 trackFailures, connectAudio, heap growth patch, BOM-safe piece cutting, and incremental rebuild.
{
  const dir = mkdtempSync(join(tmpdir(), 'pack-mends-'))
  try {
    const sample = `// GodotFS
GodotAudio.ctx=ctx;
var _emscripten_resize_heap=requestedSize=>{var oldSize=HEAPU8.length;for(var cutDown=1;cutDown<=4;cutDown*=2){${OLD_HEAP_STEP};return Math.max(requestedSize,overGrownHeapSize)}};
function writeFile(path, buffer) { FS.writeFile(path,new Uint8Array(buffer)) }
new ReadableStream({
  start(controller) {
\t\t\t\tonloadprogress(reader, controller).then(() => controller.close())
  }
})`
    writeFileSync(join(dir, 'index.js'), sample)
    writeFileSync(join(dir, 'index.html'), '<html><head></head></html>')
    // A pack whose 16 MiB boundary lands on a UTF-16LE BOM (0xff 0xfe): pack.mjs must cut shorter so no piece begins with a BOM.
    const odd = Buffer.alloc((16 << 20) + 17, 12)
    odd[0] = 0x47; odd[1] = 0x44; odd[2] = 0x50; odd[3] = 0x43 // GDPC
    odd.set([0xff, 0xfe], 16 << 20)
    odd[odd.length - 1] = 45
    writeFileSync(join(dir, 'index.pck'), odd)
    execFileSync('node', [join(web, 'pack.mjs'), dir])
    const patched = readFileSync(join(dir, 'index.js'), 'utf8')
    assert.ok(patched.includes('return onloadprogress(reader, controller).then('), 'pack.mjs did not apply trackFailures')
    assert.ok(patched.includes('GodotAudio.ctx=ctx;window.atumAudio?.(ctx);'), 'pack.mjs did not apply connectAudio')
    assert.ok(!patched.includes(OLD_HEAP_STEP), 'pack.mjs did not apply heap.mjs')
    // Verify trackFailures actually propagates rejection and connectAudio hands ctx to window.atumAudio.
    const ctx = {}, GodotAudio = {}
    let linked
    const stream = vm.runInNewContext(patched, {
      ctx, GodotAudio, HEAPU8: { length: 64 * 1048576 }, Math,
      window: { atumAudio(audio) { linked = audio } },
      ReadableStream, reader: {}, async onloadprogress() { throw new Error('interrupted') },
    })
    assert.equal(linked, ctx, 'connectAudio did not pass AudioContext to window.atumAudio')
    assert.equal(GodotAudio.ctx, ctx)
    await assert.rejects(stream.getReader().read(), /interrupted/, 'trackFailures did not propagate stream failure')
    // Verify BOM-safe piece sizes and exact byte reconstruction.
    const pieceBox = { window: {} }
    vm.runInNewContext(readFileSync(join(dir, 'pieces.js'), 'utf8'), pieceBox)
    const cut = JSON.parse(JSON.stringify(pieceBox.window.atumPieces['index.pck']))
    assert.deepEqual(cut, [['index.pck.00', (16 << 20) - 4096], ['index.pck.01', 4096 + 17]])
    assert.ok(Buffer.concat(cut.map(([name]) => readFileSync(join(dir, name)))).equals(odd))
    // Incremental rebuild: re-running pack.mjs leaves index.js and its .br mtime untouched (idempotent patches).
    const brBefore = statSync(join(dir, 'index.js.br')).mtimeMs
    execFileSync('node', [join(web, 'pack.mjs'), dir])
    assert.equal(readFileSync(join(dir, 'index.js'), 'utf8'), patched, 'pack.mjs is not idempotent on index.js')
    assert.equal(statSync(join(dir, 'index.js.br')).mtimeMs, brBefore, 'incremental rebuild re-compressed unchanged index.js')
    // Unit checks on template-mismatch errors and all three BOM signatures (UTF-16LE, UTF-16BE, UTF-8).
    assert.throws(() => trackFailures('unknown template'), /progress wrapper/)
    assert.throws(() => trackFailures(patched), /progress wrapper/)
    assert.throws(() => connectAudio('unknown template'), /AudioContext/)
    for (const bom of [[0xff, 0xfe], [0xfe, 0xff], [0xef, 0xbb, 0xbf]]) {
      assert.equal(hasBom(Buffer.from(bom)), true)
      const buf = Buffer.alloc(20480, 7)
      buf.set(bom, 16384)
      assert.equal(chooseChunk(buf, 16384), 12288)
    }
    assert.equal(hasBom(Buffer.from('GDPC')), false)
  } finally { rmSync(dir, { recursive: true, force: true }) }
}
console.log('PASS page')
process.exit()
