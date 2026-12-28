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
import { handler, takes } from '../tools/play/web/serve.mjs'
import { OLD_HEAP_STEP, patchHeap } from '../tools/play/web/heap.mjs'

const web = join(dirname(fileURLToPath(import.meta.url)), '../tools/play/web')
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
      server.closeAllConnections()
      server.close()
    }
  } finally { rmSync(page, { recursive: true, force: true }) }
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
console.log('PASS page')
process.exit()
