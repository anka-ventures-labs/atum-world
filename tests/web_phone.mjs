// tools/play/web phone pipeline: lighten.mjs, regions.mjs, shelf.js, thin.gd (Godot 4.7.2),
// and pack.mjs --mobile --volumes on invented game data (no game-specific names in engine code).
import assert from 'node:assert/strict'
import { execFileSync } from 'node:child_process'
import { createHash } from 'node:crypto'
import { existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { open } from 'node:fs/promises'
import { tmpdir } from 'node:os'
import { dirname, join } from 'node:path'
import { fileURLToPath } from 'node:url'
import { runInNewContext } from 'node:vm'
import { brotliDecompressSync } from 'node:zlib'
import { cap, lighten, md5 } from '../tools/play/web/lighten.mjs'
import { blocks, volumes } from '../tools/play/web/regions.mjs'
import { pack, patchEngine, serializeSync, syncedFS } from '../tools/play/web/pack.mjs'

const root = join(dirname(fileURLToPath(import.meta.url)), '..')
const web = join(root, 'tools/play/web')

// --- 1. lighten.mjs: mip-stripping on GST2/GSTL ASTC 4x4 & ETC2 RG11 with game-supplied rules ---
const area = (n) => Math.ceil(n / 4) ** 2 * 16
function makeCtexImage(n, format = 35) {
  const head = Buffer.alloc(16), steps = []
  for (let w = n, i = 1; ; w >>= 1, i++) { steps.push(Buffer.alloc(area(w), i)); if (w === 1) break }
  head.writeUInt16LE(n, 4); head.writeUInt16LE(n, 6); head.writeUInt32LE(steps.length - 1, 8); head.writeUInt32LE(format, 12)
  return Buffer.concat([head, ...steps])
}
const ctexHeader = (magic) => { const b = Buffer.alloc(36); b.write(magic); return b }
const cutDown = async (name, file, config, matchName) => {
  const read = async (at, n) => file.subarray(at, at + n)
  const less = await lighten(name, file.length, read, config, matchName)
  if (!less) return null
  const out = Buffer.concat(await Promise.all(less.parts.map((p) => p.bytes ?? read(p.start, p.size))))
  assert.equal(out.length, less.size)
  assert.deepEqual(await md5(less.parts, read), createHash('md5').update(out).digest())
  return out
}
{
  const small = await cutDown('a/stone.webp-1.astc.ctex', Buffer.concat([ctexHeader('GST2'), makeCtexImage(1024, 35)]))
  assert.equal(small.length, 36 + makeCtexImage(512, 35).length)
  assert.deepEqual(small.subarray(36, 52), makeCtexImage(512, 35).subarray(0, 16))
  assert.equal(small[52], 2, 'top mip (1) must be stripped so mip 2 becomes first')
  // ETC2 RG11 (format 28) and multi-layer GSTL (.ctexarray) work identically.
  const layers = await cutDown('a/brick.webp-1.etc2.ctexarray', Buffer.concat([ctexHeader('GSTL'), makeCtexImage(1024, 28), makeCtexImage(1024, 28)]))
  assert.equal(layers.length, 36 + 2 * makeCtexImage(512, 28).length)
  assert.equal(layers[36 + makeCtexImage(512, 28).length + 16], 2)
  // Small textures, RGBA8 (format 5), truncated files and non-textures stay untouched.
  assert.equal(await cutDown('a/stone.ctex', Buffer.concat([ctexHeader('GST2'), makeCtexImage(512)])), null)
  assert.equal(await cutDown('a/stone.ctex', Buffer.concat([ctexHeader('GST2'), makeCtexImage(1024, 5)])), null)
  assert.equal(await cutDown('a/stone.ctex', Buffer.concat([ctexHeader('GST2'), makeCtexImage(1024)]).subarray(0, 9000)), null)
  assert.equal(await cutDown('a/stone.res', Buffer.concat([ctexHeader('GST2'), makeCtexImage(1024)])), null)
  // Default cap has zero game-specific patterns; game-supplied rules override cleanly (including by source matchName).
  assert.equal(cap('x/hero_gear.webp', 2048), 512)
  assert.equal(cap('x/atlas.webp', 4096), 1024)
  const gameCaps = { defaultCap: 512, largeAt: 4096, largeCap: 1024, rules: [{ match: '/hero_|^art/closeup/', cap: 1024 }] }
  assert.equal(cap('x/hero_gear.webp', 2048, gameCaps), 1024)
  assert.equal(cap('x/chair_albedo.webp', 2048, gameCaps), 512)
  const keptBySource = await cutDown('.godot/imported/lens.webp-abc.ctex', Buffer.concat([ctexHeader('GST2'), makeCtexImage(1024)]), gameCaps, 'art/closeup/lens.webp')
  assert.equal(keptBySource, null, '1024 texture matched by source rule cap=1024 stays full size')
}

// --- 2. regions.mjs: off by default, declarative JSON volume split + lighten + pack.mjs --mobile --volumes ---
function buildPck(entries) {
  const header = Buffer.alloc(112)
  header.write('GDPC')
  header.writeUInt32LE(4, 4) // pack v4
  header.writeUInt32LE(2, 20) // PACK_REL_FILEBASE
  header.writeBigUInt64LE(112n, 24)
  const dataChunks = []
  const dirEntries = []
  let pos = 0
  for (const [name, raw] of entries) {
    const payload = Buffer.isBuffer(raw) ? raw : Buffer.from(raw)
    const padded = Math.ceil(payload.length / 16) * 16
    const paddedBuf = Buffer.alloc(padded)
    payload.copy(paddedBuf)
    dataChunks.push(paddedBuf)
    const nameBytes = Buffer.from(name, 'utf8')
    const namePad = Math.ceil(nameBytes.length / 4) * 4
    const entry = Buffer.alloc(4 + namePad + 36)
    entry.writeUInt32LE(namePad, 0)
    nameBytes.copy(entry, 4)
    entry.writeBigUInt64LE(BigInt(pos), 4 + namePad)
    entry.writeBigUInt64LE(BigInt(payload.length), 4 + namePad + 8)
    createHash('md5').update(payload).digest().copy(entry, 4 + namePad + 16)
    entry.writeUInt32LE(0, 4 + namePad + 32)
    dirEntries.push(entry)
    pos += padded
  }
  header.writeBigUInt64LE(BigInt(112 + pos), 32)
  const count = Buffer.alloc(4)
  count.writeUInt32LE(entries.length)
  return Buffer.concat([header, ...dataChunks, count, ...dirEntries])
}

function readPckEntries(buf) {
  assert.equal(buf.toString('ascii', 0, 4), 'GDPC')
  const offset = Number(buf.readBigUInt64LE(32))
  const count = buf.readUInt32LE(offset)
  const out = new Map()
  let at = offset + 4
  for (let i = 0; i < count; i++) {
    const nameSize = buf.readUInt32LE(at)
    const field = at + 4 + nameSize
    const name = buf.toString('utf8', at + 4, field).replace(/\0+$/, '')
    const start = Number(buf.readBigUInt64LE(field)) + 112
    const length = Number(buf.readBigUInt64LE(field + 8))
    const hash = buf.subarray(field + 16, field + 32)
    const payload = buf.subarray(start, start + length)
    assert.deepEqual(createHash('md5').update(payload).digest(), hash, `md5 mismatch for ${name}`)
    out.set(name, payload)
    at = field + 36
  }
  assert.equal(at, buf.length)
  return out
}

{
  const tmp = mkdtempSync(join(tmpdir(), 'regions-'))
  try {
    // Invented chapter game: Harbor (opening) + Island (chapter 2) + Shared buildings.
    mkdirSync(join(tmp, 'plans'), { recursive: true })
    writeFileSync(join(tmp, 'plans/harbor.json'), JSON.stringify({ structures: [{ kind: 'pier' }, { kind: 'warehouse' }] }))
    writeFileSync(join(tmp, 'plans/island.json'), JSON.stringify({ structures: [{ kind: 'lighthouse' }, { kind: 'warehouse' }, { kind: 'crane' }] }))
    writeFileSync(join(tmp, 'plans/cove.json'), JSON.stringify({ structures: [{ kind: 'crane' }] }))
    const configPath = join(tmp, 'volumes.json')
    const config = {
      keep: ['^maps/island/ways\\.json$'],
      volumes: [
        { id: 'island', match: ['^art/island/', '^maps/island/'] },
        { id: 'harbor', match: ['^art/harbor/'], excludeJson: true },
      ],
      plans: [
        { id: 'harbor', file: 'plans/harbor.json', key: 'structures', field: 'kind', shared: 'shared', keepFirst: true },
        { id: 'island', file: 'plans/island.json', key: 'structures', field: 'kind', shared: 'shared' },
        { id: 'cove', file: 'plans/cove.json', key: 'structures', field: 'kind', shared: 'shared' },
      ],
      meshFallback: 'harbor',
      volumePrefix: '/tmp/harbor-',
      lighten: { defaultCap: 512, largeAt: 4096, largeCap: 1024, rules: [{ match: 'compass', cap: 1024 }] },
    }
    writeFileSync(configPath, JSON.stringify(config))

    const wallTex = Buffer.concat([ctexHeader('GST2'), makeCtexImage(1024, 35)])
    const compassTex = Buffer.concat([ctexHeader('GST2'), makeCtexImage(1024, 35)])
    const pckBytes = buildPck([
      ['project.binary', 'core-boot'],
      ['maps/island/ways.json', '{"keep":true}'],
      ['maps/island/plan.json', '{"island":1}'],
      ['art/harbor/meta.json', '{"stay":1}'],
      ['art/harbor/wall.webp.import', 'path="res://.godot/imported/wall.webp-1111.ctex"'],
      ['.godot/imported/wall.webp-1111.ctex', wallTex],
      ['art/island/compass.webp.import', 'path="res://.godot/imported/compass.webp-2222.ctex"'],
      ['.godot/imported/compass.webp-2222.ctex', compassTex],
      ['.godot/imported/pier.glb-aaaa.scn', 'pier-mesh'],
      ['.godot/imported/warehouse.glb-bbbb.scn', 'warehouse-mesh'],
      ['.godot/imported/lighthouse.glb-cccc.scn', 'lighthouse-mesh'],
      ['.godot/imported/crane.glb-dddd.scn', 'crane-mesh'],
      ['.godot/imported/bench.glb-eeee.scn', 'bench-mesh'],
    ])
    const pckFile = join(tmp, 'test.pck')
    writeFileSync(pckFile, pckBytes)

    // Off by default: no config and no lighten returns the single unchanged index volume.
    const fh = await open(pckFile)
    try {
      const plain = await volumes(fh, pckBytes.length)
      assert.deepEqual(plain.map((v) => [v.id, v.size]), [['index', pckBytes.length]])

      // With config + lighten: splits accurately across tiny 17-byte blocks() chunks, lightens wallTex (not compassTex).
      const split = await volumes(fh, pckBytes.length, { config, baseDir: tmp, lighten: true })
      const byId = new Map()
      for (const vol of split) {
        const parts = []
        for await (const b of blocks(fh, vol, 17)) parts.push(b)
        const assembled = Buffer.concat(parts)
        assert.equal(assembled.length, vol.size)
        byId.set(vol.id, readPckEntries(assembled))
      }
      assert.deepEqual([...byId.keys()].sort(), ['harbor', 'index', 'island', 'shared'])
      assert.ok(byId.get('index').has('project.binary'))
      assert.ok(byId.get('index').has('maps/island/ways.json'), 'keep rule keeps file in index')
      assert.ok(byId.get('index').has('art/harbor/meta.json'), 'excludeJson keeps json in index')
      assert.ok(byId.get('index').has('art/harbor/wall.webp.import'), '.import stays in index')
      assert.ok(byId.get('harbor').has('.godot/imported/wall.webp-1111.ctex'))
      assert.equal(byId.get('harbor').get('.godot/imported/wall.webp-1111.ctex').length, 36 + makeCtexImage(512, 35).length, 'harbor wall texture must be lightened to 512')
      assert.ok(byId.get('harbor').has('.godot/imported/pier.glb-aaaa.scn'))
      assert.ok(byId.get('harbor').has('.godot/imported/warehouse.glb-bbbb.scn'), 'keepFirst keeps shared harbor/island mesh in harbor')
      assert.ok(byId.get('harbor').has('.godot/imported/bench.glb-eeee.scn'), 'unlisted mesh uses meshFallback')
      assert.ok(byId.get('island').has('maps/island/plan.json'))
      assert.ok(byId.get('island').has('.godot/imported/lighthouse.glb-cccc.scn'))
      assert.equal(byId.get('island').get('.godot/imported/compass.webp-2222.ctex').length, compassTex.length, 'compass rule keeps 1024')
      assert.ok(byId.get('shared').has('.godot/imported/crane.glb-dddd.scn'), 'mesh shared by island and cove goes to shared')
    } finally { await fh.close() }

    // End-to-end pack.mjs with --mobile --volumes --lean.
    const exportDir = join(tmp, 'export')
    mkdirSync(exportDir)
    writeFileSync(join(exportDir, 'index.pck'), pckBytes)
    writeFileSync(join(exportDir, 'index.html'), '<html><head></head></html>')
    writeFileSync(join(exportDir, 'index.js'), '// GodotFS\nFS.writeFile(path,new Uint8Array(buffer))')
    const packed = await pack(exportDir, { mobile: true, lean: true, volumesConfig: configPath })
    assert.deepEqual(Object.keys(packed.volumes).sort(), ['harbor', 'island', 'shared'])
    assert.ok(!existsSync(join(exportDir, 'index.pck')) && !existsSync(join(exportDir, 'pieces.js')) && existsSync(join(exportDir, 'pieces.js.br')))
    assert.ok(existsSync(join(exportDir, 'index.html')), 'lean keeps uncompressed index.html')
    const piecesBox = { window: {} }
    runInNewContext(brotliDecompressSync(readFileSync(join(exportDir, 'pieces.js.br'))).toString(), piecesBox)
    assert.ok(piecesBox.window.atumPieces['index.pck'].length === 1)
    assert.deepEqual(Object.keys(piecesBox.window.atumVolumes).sort(), ['harbor', 'island', 'shared'])
    const patchedJs = brotliDecompressSync(readFileSync(join(exportDir, 'index.js.br'))).toString()
    assert.ok(patchedJs.includes('atumMount') && patchedJs.includes('harbor-'), 'pack.mjs wires own.mjs for shelf and custom volumePrefix')
    const mem = {}, unlinkedVols = []
    const runPatched = new Function('FS', 'HEAPU8', 'path', 'buffer', patchedJs)
    const fakeFs = {
      writeFile(p, b) { mem[p] = { contents: b } },
      analyzePath: (p) => ({ object: mem[p] ?? null }),
      unlink(p) { unlinkedVols.push(p); delete mem[p] },
    }
    const volBuf = new Uint8Array(16)
    runPatched(fakeFs, new Uint8Array(8), '/tmp/harbor-island.pck', volBuf)
    runPatched(fakeFs, new Uint8Array(8), '/tmp/harbor-island.pck', null)
    assert.deepEqual(unlinkedVols, ['/tmp/harbor-island.pck'])
    assert.equal(volBuf.buffer.byteLength, 0, 'evicting custom volumePrefix pack detaches backing buffer')
  } finally { rmSync(tmp, { recursive: true, force: true }) }
}

// --- 3. shelf.js: desktop no-op, phone LRU + IndexedDB + blob renewal + volume unlink + prefetch-abort ---
{
  const source = readFileSync(join(web, 'shelf.js'), 'utf8')
  const desk = {}; desk.window = desk
  runInNewContext(source, desk)
  assert.equal(desk.atumShelf, undefined, 'shelf.js must stay off on desktop')

  // Wish 11: desktop can opt in explicitly via window.atumWeb = { shelf: true } without atumMobile.
  const deskOpt = { atumWeb: { shelf: true }, console: { error() {}, warn() {} } }
  deskOpt.window = deskOpt
  runInNewContext(source, deskOpt)
  assert.ok(deskOpt.atumShelf && typeof deskOpt.atumShelf.book === 'function', 'shelf.js must activate on desktop when atumWeb.shelf is true')
  const disabled = { atumWeb: { shelf: 'false' } }
  disabled.window = disabled
  runInNewContext(source, disabled)
  assert.equal(disabled.atumShelf, undefined, 'only an explicit boolean opts in')

  // Wish 08: serializeSync queues a follow-up IDBFS flush instead of dropping concurrent syncs, and exposes window.atumSyncFS.
  const rawEngine = 'const GodotFS={_syncing:false,copy_to_fs:(path,buffer)=>{FS.writeFile(path,new Uint8Array(buffer))},sync:function(){if(GodotFS._syncing){GodotRuntime.error("Already syncing!");return Promise.resolve()}GodotFS._syncing=true;return new Promise(function(resolve,reject){FS.syncfs(false,function(error){if(error){GodotRuntime.error(`Failed to save IDB file system: ${error.message}`)}GodotFS._syncing=false;resolve(error)})})}};const Module={};Module["copyToFS"]=GodotFS.copy_to_fs;return {GodotFS,Module};'
  assert.ok(!syncedFS(rawEngine))
  const patchedEngine = patchEngine(rawEngine)
  assert.ok(syncedFS(patchedEngine))
  assert.equal(patchEngine(patchedEngine), patchedEngine, 'serializeSync must be idempotent')
  assert.throws(() => serializeSync('no match'), /GodotFS\.sync/)
  const pendingCallbacks = []
  const errorsSync = []
  const fakeWin = {}
  const runtime = { error: (m) => errorsSync.push(m) }
  const fakeFS = { syncfs(populate, cb) { assert.equal(populate, false); pendingCallbacks.push(cb) } }
  const { GodotFS } = new Function('FS', 'GodotRuntime', 'window', patchedEngine)(fakeFS, runtime, fakeWin)
  assert.equal(typeof fakeWin.atumSyncFS, 'function', 'window.atumSyncFS must be exposed')
  const p1 = fakeWin.atumSyncFS()
  const p2 = GodotFS.sync()
  assert.equal(pendingCallbacks.length, 1, 'second concurrent sync waits for first')
  assert.equal(errorsSync.length, 0, 'no Already syncing! error on concurrent call')
  pendingCallbacks.shift()(null)
  assert.equal(pendingCallbacks.length, 1, 'queued follow-up sync runs immediately after first completes')
  pendingCallbacks.shift()(null)
  await Promise.all([p1, p2])
  assert.equal(pendingCallbacks.length, 0)
  const quota = new Error('quota')
  const batch = [GodotFS.sync(), GodotFS.sync(), fakeWin.atumSyncFS()]
  pendingCallbacks.shift()(quota)
  assert.equal(pendingCallbacks.length, 1, 'all concurrent calls share one follow-up')
  pendingCallbacks.shift()(null)
  assert.equal((await Promise.all(batch))[0], quota, 'the first caller must see the failed flush')
  const crash = new Function('FS', 'GodotRuntime', 'window', patchedEngine)({ syncfs() { throw quota } }, runtime, {}).GodotFS
  assert.equal(await crash.sync(), quota)
  assert.equal(crash._syncing, false, 'synchronous I/O failure wedged the queue')
  assert.equal(serializeSync(patchedEngine), patchedEngine)
  assert.equal(syncedFS('window.atumSyncFS=undefined'), false)
  assert.equal(patchEngine('IDBFS.syncfs(mount,false,done)'), 'IDBFS.syncfs(mount,false,done)')

  // Exercise the actual Keep bridge, including failures after write() returned.
  const helper = readFileSync(join(root, 'addons/anka_world/interface/keep.gd'), 'utf8').split('const _WEB_HELPER_JS := """')[1].split('"""')[0]
  const storage = new Map([['key', 'last-good']])
  const jobs = []
  const ctx = {
    localStorage: { setItem() { throw quota }, getItem: k => storage.get(k), removeItem: k => storage.delete(k) },
    atumSyncFS: () => new Promise((resolve, reject) => jobs.push({ resolve, reject })),
    IDBDatabase: class { transaction() {} },
  }
  ctx.window = ctx
  const nativeTx = ctx.IDBDatabase.prototype.transaction
  runInNewContext(helper, ctx)
  const bridge = ctx.__atumKeep
  const status = () => JSON.parse(bridge.statusJson())
  const settle = () => new Promise(resolve => setImmediate(resolve))
  assert.equal(ctx.IDBDatabase.prototype.transaction, nativeTx, 'the bridge must leave other databases alone')
  assert.equal(bridge.saveAndSync('key', 'new', false), 0)
  assert.equal(storage.get('key'), 'last-good', 'failed write discarded the last durable save')
  assert.equal(status().synced, false)
  assert.equal(bridge.saveAndSync('key', 'new', true), 2)
  bridge.requestSync()
  jobs.shift().reject(quota)
  await settle()
  assert.equal(jobs.length, 1, 'queued work lost on rejection')
  jobs.shift().resolve(quota)
  await settle()
  assert.ok(status().lastError && !status().syncing && !status().synced)
  assert.equal(bridge.saveAndSync('key', 'next', true), 0, 'last known failure must be reported while retrying')
  jobs.shift().resolve(null)
  await settle()
  assert.ok(status().synced && !status().lastError && status().idbOk)
  assert.equal(bridge.saveAndSync('key', 'del:100', true), 2)
  assert.equal(storage.get('key'), 'last-good')
  jobs.shift().resolve(null)
  await settle()
  assert.equal(storage.has('key'), false, 'a durable delete left a stale localStorage save to resurrect')
  ctx.atumSyncFS = () => { throw quota }
  bridge.requestSync()
  await settle()
  assert.ok(!status().synced && !status().syncing && status().lastError)

  const MB = 1024 * 1024
  let asked = 0, gone = false, flaky = 1, fetched = [], openedUrls = []
  let whole = Buffer.alloc(1)
  class XMLHttpRequest {
    open(method, url, wait) {
      assert.equal(wait, false)
      openedUrls.push(url)
      this.at = Number(url.split('?')[0].split('.').at(-1)) * MB
    }
    overrideMimeType(type) { assert.match(type, /x-user-defined/) }
    setRequestHeader() {}
    send() {
      asked++
      if (gone || flaky-- > 0) throw Error('offline')
      this.status = 200
      const b = Uint16Array.from(whole.subarray(this.at, this.at + MB), (v) => (v < 128 ? v : 0xf700 + v))
      this.responseText = Buffer.from(b.buffer).toString('utf16le')
    }
  }
  const errors = []
  const phone = {
    atumMobile: true,
    atumSteady: {
      waits: false,
      async piece(name, size, retry) {
        fetched.push(name)
        if (name.endsWith('.3') && !retry) throw Error('cut')
        return new Uint8Array(size)
      },
    },
    XMLHttpRequest, AbortController, performance,
    console: { error: (m) => errors.push(m), warn() {} },
    setTimeout: (f) => setTimeout(f, 0),
  }
  phone.window = phone
  runInNewContext(source, phone)

  const totalMB = Math.ceil(phone.atumShelf.room / MB) + 2
  whole = Buffer.alloc(totalMB * MB + 777)
  for (let i = 0; i < whole.length; i += 97) whole[i] = (i * 31) >> 3
  const parts = []
  for (let at = 0; at < whole.length; at += MB) parts.push([`index.pck.${parts.length}`, Math.min(MB, whole.length - at)])

  const seen = []
  await phone.atumShelf.fill(parts, (f) => seen.push(f))
  assert.equal(seen.at(-1), 1)
  assert.equal(fetched.length, parts.length + 1)
  assert.equal(phone.atumSteady.waits, false)

  const files = {}
  const FS = {
    ErrnoError: class extends Error {},
    writeFile(p) { files[p] = { stream_ops: { llseek: 1 } } },
    analyzePath: (p) => ({ object: files[p] }),
  }
  phone.atumShelf.book(parts).atumMount(FS, 'index.pck')
  const { usedBytes, stream_ops: ops } = files['index.pck']
  assert.equal(usedBytes, whole.length)
  assert.equal(ops.llseek, 1)
  const heap = new Uint8Array(3 * MB)
  for (const [at, n] of [[0, 112], [MB - 5, 10], [7 * MB + 3, 2 * MB + 9], [whole.length - 40, 400], [whole.length, 5]]) {
    const want = whole.subarray(at, at + n)
    assert.equal(ops.read(null, heap, 64, n, at), want.length)
    assert.ok(want.equals(heap.subarray(64, 64 + want.length)), `read ${n} at ${at}`)
  }
  for (let i = 0; i < parts.length; i++) ops.read(null, heap, 0, 16, i * MB)
  assert.ok(phone.atumShelf.held <= phone.atumShelf.room)
  const before = asked
  ops.read(null, heap, 0, 16, whole.length - 20)
  assert.equal(asked, before, 'an open piece must not be read again')
  gone = true
  assert.throws(() => ops.read(null, heap, 0, 16, 0), FS.ErrnoError)
  assert.match(errors[0], /unavailable/)

  // IndexedDB persistence: warm visit downloads nothing, prunes old pieces, and renews dead blob URLs.
  {
    const disk = new Map(), blobs = new Map()
    const request = (make) => { const r = {}; setTimeout(() => { try { r.result = make(); r.onsuccess() } catch (e) { r.error = e; r.onerror() } }); return r }
    let fails = 0, sent = 0, far = []
    const db = {
      transaction: () => ({
        objectStore: () => ({
          put: (v, k) => request(() => { if (fails-- > 0) throw new Error('Connection lost'); disk.set(k, v) }),
          get: (k) => request(() => disk.get(k)),
          delete: (k) => request(() => disk.delete(k)),
          getAllKeys: () => request(() => [...disk.keys()]),
        }),
      }),
    }
    const visit = (version, list) => {
      const page = {
        atumMobile: true,
        atumSteady: {
          waits: false,
          async piece(name, size) { sent++; const i = list.findIndex(([n]) => n === name); return new Uint8Array(whole.subarray(i * MB, i * MB + size)) },
        },
        performance, AbortController, Blob, setTimeout: (f, ms) => setTimeout(f, ms ?? 0), navigator: {},
        console: { error: (m) => errors.push(m), warn() {} },
        document: { baseURI: `https://x/${version}/` },
        indexedDB: { open: () => request(() => db) },
        atumPieces: { 'index.pck': list }, atumVolumes: {},
        URL: Object.assign(function (...a) { return new URL(...a) }, {
          createObjectURL: (b) => { const u = 'blob:' + blobs.size; blobs.set(u, b); return u },
          revokeObjectURL: (u) => blobs.delete(u),
        }),
        XMLHttpRequest: class {
          open(_, url) { this.url = url }
          overrideMimeType() {}
          setRequestHeader() {}
          send() {
            const i = list.findIndex(([n]) => n === this.url), b = blobs.get(this.url)
            if (i >= 0) far.push(i)
            else if (!b) throw Error('gone')
            const at = i >= 0 ? i : list.findIndex(([n]) => b === disk.get(new URL(n, page.document.baseURI).pathname))
            this.status = 200
            this.responseText = Buffer.from(Uint16Array.from(whole.subarray(at * MB, at * MB + MB), (v) => (v < 128 ? v : 0xf700 + v)).buffer).toString('utf16le')
          }
        },
      }
      page.window = page
      runInNewContext(source, page)
      return page
    }
    const list = parts.slice(0, 5).map(([, size], i) => ['../p/' + i, size])
    fails = 1
    await visit('v-1', list).atumShelf.fill(list, () => {})
    assert.equal(sent, 5); assert.equal(disk.size, 5)
    const again = visit('v-2', list.slice(0, 4))
    await again.atumShelf.fill(list.slice(0, 4), () => {})
    assert.equal(sent, 5, 'nothing downloaded twice on warm visit')
    assert.equal(disk.size, 4, 'stale version piece pruned from IndexedDB')
    const f = {}, F = { ErrnoError: class extends Error {}, writeFile(p) { f[p] = { stream_ops: {} } }, lookupPath: (p) => ({ node: f[p] }) }
    again.atumShelf.book(list.slice(0, 4)).atumMount(F, 'index.pck')
    const readAt = (i) => { const b = Buffer.alloc(64); f['index.pck'].stream_ops.read({}, b, 0, 64, i * MB + 9); assert.ok(b.equals(whole.subarray(i * MB + 9, i * MB + 73))) }
    readAt(0); readAt(1)
    assert.deepEqual(far, [])
    blobs.clear()
    readAt(2)
    assert.deepEqual(far, [2])
    await new Promise((r) => setTimeout(r, 60))
    readAt(3)
    assert.deepEqual(far, [2], 'blob URLs were renewed after background eviction')
  }

  // `soon` pieces wait in RAM once (asked === 0), then leave on first read.
  asked = 0; gone = false
  phone.atumSteady.piece = async (name, size) => { const at = Number(name.split('.').at(-1)) * MB; return new Uint8Array(whole.subarray(at, at + size)) }
  const two = parts.slice(0, 2).map(([name, size]) => ['x' + name, size])
  await phone.atumShelf.fill(two, () => {}, two)
  phone.atumShelf.book(two).atumMount(FS, 'two.pck')
  const quick = Buffer.alloc(MB)
  assert.equal(files['two.pck'].stream_ops.read({}, quick, 0, MB, 500), MB)
  assert.ok(quick.equals(whole.subarray(500, 500 + MB)))
  assert.equal(asked, 0)
  phone.atumShelf.clear()

  // Evicting a mounted volume frees its LRU bytes immediately; warmCoreOnUnlink warms index.pck without hardcoded names.
  const unlinked = []
  FS.unlink = (p) => { unlinked.push(p); delete files[p] }
  const chapter = parts.slice(0, 4).map(([name, size]) => ['chap.' + name, size])
  await phone.atumShelf.fill(chapter, () => {}, chapter)
  phone.atumShelf.book(chapter, { warmCoreOnUnlink: true }).atumMount(FS, '/tmp/atum-harbor.pck')
  const tmp = Buffer.alloc(64)
  files['/tmp/atum-harbor.pck'].stream_ops.read({}, tmp, 0, 16, 0)
  files['/tmp/atum-harbor.pck'].stream_ops.read({}, tmp, 0, 16, MB)
  const heldBefore = phone.atumShelf.held
  FS.unlink('/tmp/atum-harbor.pck')
  assert.equal(unlinked[0], '/tmp/atum-harbor.pck')
  assert.equal(phone.atumShelf.held, heldBefore - 2 * MB)

  // Sync read aborts in-flight prefetch for same piece and uses ?s=1 cache key so browsers cannot deadlock.
  let abortedUrl = null
  const phone2 = {
    atumMobile: true, atumSteady: {}, XMLHttpRequest, AbortController, performance,
    console: { error: (m) => errors.push(m), warn() {} }, setTimeout: (f) => setTimeout(f, 0),
    fetch(url, opts) {
      return new Promise((_, reject) => {
        opts?.signal?.addEventListener('abort', () => { abortedUrl = url; reject(new Error('aborted')) })
      })
    },
  }
  phone2.window = phone2
  runInNewContext(source, phone2)
  const files2 = {}, FS2 = { ErrnoError: class extends Error {}, writeFile(p) { files2[p] = { stream_ops: {} } }, lookupPath: (p) => ({ node: files2[p] }), unlink(p) { delete files2[p] } }
  const mini = parts.slice(0, 4)
  phone2.atumShelf.book(mini).atumMount(FS2, 'index.pck')
  phone2.atumShelf.book(chapter, { warmCoreOnUnlink: true }).atumMount(FS2, '/tmp/atum-harbor.pck')
  FS2.unlink('/tmp/atum-harbor.pck')
  await new Promise((r) => setTimeout(r, 20))
  openedUrls.length = 0; flaky = 0; gone = false
  assert.equal(files2['index.pck'].stream_ops.read({}, tmp, 0, 16, 3 * MB), 16)
  assert.equal(abortedUrl, 'index.pck.3')
  assert.equal(openedUrls[0], 'index.pck.3?s=1')
}

// --- 4. tools/play/thin.gd: compress imported .glb meshes and drop shadow_mesh in Godot 4.7.2 ---
{
  const godot = process.env.GODOT || (existsSync('/Applications/Godot 4.7.2.app/Contents/MacOS/Godot') ? '/Applications/Godot 4.7.2.app/Contents/MacOS/Godot' : 'godot')
  if (godot) {
    const proj = mkdtempSync(join(tmpdir(), 'thin-proj-'))
    try {
      mkdirSync(join(proj, 'art/props'), { recursive: true })
      writeFileSync(join(proj, 'project.godot'), 'config_version=5\n[application]\nconfig/name="ThinTest"\n')
      // Build an invented .glb sphere with normals and tangents via Godot itself, import it, then run thin.gd.
      writeFileSync(join(proj, 'make_glb.gd'), `extends SceneTree
func _init() -> void:
\tvar s := SphereMesh.new()
\ts.radial_segments = 32
\ts.rings = 16
\tvar mi := MeshInstance3D.new()
\tmi.name = "Buoy"
\tmi.mesh = ArrayMesh.new()
\tmi.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, s.get_mesh_arrays())
\tvar root := Node3D.new()
\troot.add_child(mi)
\tmi.owner = root
\tvar doc := GLTFDocument.new()
\tvar state := GLTFState.new()
\tdoc.append_from_scene(root, state)
\tdoc.write_to_filesystem(state, "res://art/props/buoy.glb")
\troot.free()
\tquit()
`)
      writeFileSync(join(proj, 'inspect.gd'), `extends SceneTree
func _init() -> void:
\tvar cfg := ConfigFile.new()
\tassert(cfg.load("res://art/props/buoy.glb.import") == OK)
\tvar scn: PackedScene = load(cfg.get_value("remap", "path"))
\tvar root := scn.instantiate()
\tvar mi: MeshInstance3D = root.find_children("*", "MeshInstance3D", true, false)[0]
\tvar m := mi.mesh as ArrayMesh
\tvar compressed := (m.surface_get_format(0) & Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES) != 0
\tvar has_shadow := m.shadow_mesh != null
\tvar aabb := m.get_aabb().size
\tprint("INSPECT compressed=%s shadow=%s aabb=%.4f,%.4f,%.4f" % [compressed, has_shadow, aabb.x, aabb.y, aabb.z])
\troot.free()
\tquit()
`)
      execFileSync(godot, ['--headless', '--path', proj, '--script', 'res://make_glb.gd'], { stdio: 'pipe' })
      execFileSync(godot, ['--headless', '--path', proj, '--import'], { stdio: 'pipe' })
      const beforeInspect = execFileSync(godot, ['--headless', '--path', proj, '--script', 'res://inspect.gd'], { encoding: 'utf8' })
      assert.match(beforeInspect, /INSPECT compressed=false shadow=true/, beforeInspect)
      // Running thin.gd without folder arguments must fail loudly (off by default, no hardcoded folder).
      assert.throws(() => execFileSync(godot, ['--headless', '--path', proj, '--script', join(root, 'tools/play/thin.gd')], { stdio: 'pipe' }))
      const thinOut = execFileSync(godot, ['--headless', '--path', proj, '--script', join(root, 'tools/play/thin.gd'), '--', 'res://art/props'], { encoding: 'utf8' })
      const m = thinOut.match(/thin\.gd: 1 scenes, (\d+) -> (\d+) bytes/)
      assert.ok(m && Number(m[2]) < Number(m[1]), `thin.gd did not shrink mesh VRAM: ${thinOut}`)
      const afterInspect = execFileSync(godot, ['--headless', '--path', proj, '--script', 'res://inspect.gd'], { encoding: 'utf8' })
      assert.match(afterInspect, /INSPECT compressed=true shadow=false/, afterInspect)
      assert.equal(beforeInspect.match(/aabb=[^\n]+/)[0], afterInspect.match(/aabb=[^\n]+/)[0], 'thin.gd altered mesh AABB')
    } finally { rmSync(proj, { recursive: true, force: true }) }
  } else {
    throw new Error(`Godot 4.7.2 binary not found at ${godot}`)
  }
}

// --- 5. shell.html: desktop streaming vs phone chapters (DPR cap, safe areas, landscape, audio, pointer lock, progress bar, watchdog, volumes) ---
{
  const shell = readFileSync(join(web, 'shell.html'), 'utf8')
  assert.ok(!/veil|lingzhou|Zhao|Ghost/i.test(shell), 'shell.html must contain zero game-specific names')
  assert.ok(shell.includes('$GODOT_PROJECT_NAME'), 'shell.html must use $GODOT_PROJECT_NAME')
  assert.ok(shell.includes('<link rel="preload" as="fetch" href="index.wasm" crossorigin>'))
  assert.ok(shell.includes('<script src="horizon.js"></script>'))
  assert.ok(shell.includes('<script src="shelf.js"></script>'))
  assert.ok(shell.indexOf('horizon.js') < shell.indexOf('$GODOT_URL'))
  assert.ok(shell.indexOf('renderer.js') < shell.indexOf('$GODOT_URL'))
  const envMatch = shell.match(/<script id="env">([\s\S]*?)<\/script>/)
  assert.ok(envMatch, 'shell.html must define <script id="env"> before loader scripts')
  const envScript = envMatch[1]
  const bootScript = shell.match(/<script>([\s\S]*?)<\/script>/)[1]
    .replace('$GODOT_THREADS_ENABLED', 'false')

  // Context A: Desktop without phone options -> behaves as today (no DPR cap, no landscape override, no audioSession, atumMobile=false).
  {
    let dpr = 3, w = 400, h = 800
    const audioSession = {}
    const desk = {
      navigator: { maxTouchPoints: 5, audioSession },
      matchMedia: (q) => ({ matches: q === '(pointer: coarse)' }),
      document: { getElementById: () => ({}), documentElement: { classList: { toggle() { throw new Error('desktop must not toggle upright') } } } },
      addEventListener() {},
      getComputedStyle: () => ({ paddingTop: '0px', paddingRight: '0px', paddingBottom: '0px', paddingLeft: '0px' }),
    }
    Object.defineProperty(desk, 'devicePixelRatio', { configurable: true, get: () => dpr })
    Object.defineProperty(desk, 'innerWidth', { configurable: true, get: () => w })
    Object.defineProperty(desk, 'innerHeight', { configurable: true, get: () => h })
    desk.window = desk
    runInNewContext(envScript, desk)
    assert.equal(desk.atumMobile, false, 'desktop without phone option must leave atumMobile false')
    assert.equal(desk.devicePixelRatio, 3, 'desktop without phone option must not cap DPR')
    assert.equal(desk.innerWidth, 400, 'desktop without phone option must not force landscape')
    assert.equal(audioSession.type, undefined, 'desktop without phone option must not touch audioSession')
  }

  // Context B: Phone options enabled -> coarse pointer detection, DPR cap <=2, safe areas, landscape lock, audioSession, Android fullscreen once, custom copy.
  for (const [coarse, points, expected] of [[true, 5, true], [true, 0, false], [false, 10, false]]) {
    const screen = {
      atumWeb: { phone: true },
      navigator: { maxTouchPoints: points },
      matchMedia: (q) => ({ matches: coarse && q === '(pointer: coarse)' }),
      document: { getElementById: () => ({}), querySelectorAll: () => [] },
    }
    screen.window = screen
    runInNewContext(envScript, screen)
    assert.equal(screen.atumMobile, expected)
  }
  {
    const heard = {}, asked = [], toggled = [], uprightStates = []
    let w = 402, h = 874
    const soundEl = { textContent: '' }, turnEls = [{ textContent: '' }, { textContent: '' }], headingEl = { textContent: '', append(el) { this.child = el } }
    const page = {
      atumWeb: { phone: true, title: 'Harbor Tale', subtitle: 'Chapter One', text: { turnPhone: 'Rotate device', soundTouch: 'Touch for audio' } },
      console,
      navigator: { maxTouchPoints: 5, audioSession: {}, vibrate() {} },
      matchMedia: (q) => ({ matches: q === '(pointer: coarse)' }),
      getComputedStyle: () => ({ paddingTop: '0px', paddingRight: '62px', paddingBottom: '21px', paddingLeft: '62px' }),
      addEventListener: (name, act) => { heard[name] = act },
      screen: { orientation: { lock: async (way) => { asked.push(way) } } },
      document: {
        getElementById: (id) => ({ sound: soundEl, title: headingEl })[id] ?? {},
        querySelectorAll: (sel) => (sel === '.turned' ? turnEls : []),
        createElement: (tag) => ({ tag, textContent: '' }),
        fullscreenElement: null,
        documentElement: {
          classList: { toggle: (cls, val) => toggled.push([cls, val]) },
          requestFullscreen: async () => { asked.push('full') },
        },
      },
    }
    Object.defineProperty(page, 'devicePixelRatio', { configurable: true, get: () => 3 })
    Object.defineProperty(page, 'innerWidth', { configurable: true, get: () => w })
    Object.defineProperty(page, 'innerHeight', { configurable: true, get: () => h })
    page.window = page
    runInNewContext(envScript, page)
    assert.equal(page.atumMobile, true)
    assert.equal(page.devicePixelRatio, 2, 'phone must cap devicePixelRatio at 2')
    assert.equal(page.innerWidth, 874, 'phone landscape must report max side as innerWidth')
    assert.equal(page.innerHeight, 402, 'phone landscape must report min side as innerHeight')
    assert.equal(page.atumScreen(), '0,62,21,62,874,402')
    assert.equal(page.atumCanShake, true)
    assert.equal(page.navigator.audioSession.type, 'playback')
    assert.equal(soundEl.textContent, 'Touch for audio')
    assert.equal(turnEls[0].textContent, 'Rotate device')
    assert.equal(headingEl.textContent, 'Harbor Tale')
    assert.equal(headingEl.child?.textContent, 'Chapter One')
    page.atumUpright((isUp) => uprightStates.push(isUp))
    assert.deepEqual(uprightStates, [true])
    w = 874; h = 402
    heard.resize()
    assert.deepEqual(uprightStates, [true, false])
    heard.touchend()
    await new Promise((r) => setTimeout(r, 0))
    assert.deepEqual(asked, ['full', 'landscape'])
    heard.touchend()
    assert.equal(asked.length, 2, 'fullscreen request must run at most once')
  }

  // Context B runtime: phone chapter shell boot, progress bar + rolling digit wheels, watchdog, stderr split, pointer lock denial, audio unlock, volume fetch & evict.
  {
    const synthSize = 64
    const synthPieces = [['index.pck.00', synthSize], ['index.pck.01', synthSize]]
    const harborPieces = [['harbor.pck.00', synthSize]]
    const islandPieces = [['island.pck.00', synthSize]]
    const stages = [], warnings = [], errors = [], widths = [], mounts = [], shelfFilled = []
    const style = { set transform(v) { widths.push(100 + parseFloat(v.match(/translateX\((.+)%\)/)[1])) } }
    const fill = { style, getBoundingClientRect() {} }
    const bar = { clientWidth: 200, setAttribute() {}, hidden: false }
    const say = { textContent: '' }
    const retry = { hidden: true }
    const much = { style: {} }
    const rows = [[], []]
    const wheels = rows.map((list) => ({ style: {}, animate(frames) { list.push(...frames); return { cancel() {} } } }))
    const wait = { remove: () => stages.push('ready') }
    const canvas = { requestPointerLock: () => Promise.reject(new Error('inactive document')) }
    const hint = { hidden: true }
    const docClasses = new Set()
    const events = {}
    let savedPace = null
    let watchdogFn = null, watchdogMsSeen = 0

    class Engine {
      static getMissingFeatures() { return [] }
      constructor(options) { this.options = options }
      init(name) { stages.push('init:' + name); return Promise.resolve() }
      copyToFS(path, data) { mounts.push([path, data]) }
      start({ args }) {
        stages.push(...args)
        ctx.atumWarming = true
        ctx.atumProgress(0, 0.4)
        setTimeout(() => {
          ctx.atumProgress(0.4, 1)
          stages.push('warmed')
          ctx.atumReady()
        }, 5)
        for (const line of ['WARNING: nav overlap', 'details', '   at: bake', 'unclassified', 'SCRIPT ERROR: bad']) {
          this.options.onPrintError(line)
        }
        return Promise.resolve()
      }
    }

    const ctx = {
      Engine,
      atumWeb: { phone: true, bootVolume: 'harbor', volumePrefix: '/tmp/harbor-', warmVolumes: ['island'], watchdogMs: 180000 },
      atumMobile: true,
      atumAhead: { all: 0, done: 0, ready: Promise.resolve(), begin() {} },
      atumSteady: { waits: false, once: async () => null },
      atumPieces: { 'index.pck': synthPieces },
      atumVolumes: { harbor: harborPieces, island: islandPieces },
      atumShelf: {
        async fill(parts, prog, soon) { shelfFilled.push([parts.length, soon?.length ?? 0]); prog(0.5); prog(1) },
        book(parts, opts) { return { shelfParts: parts, shelfOpts: opts } },
        clear() { stages.push('shelf:clear') },
      },
      localStorage: { getItem: () => null, setItem: (k, v) => { savedPace = [k, v] } },
      document: {
        getElementById: (id) => ({ wait, bar, 'bar-fill': fill, say, retry, much, canvas, sound: hint })[id] ?? null,
        querySelectorAll: (sel) => (sel === '#much span' ? wheels : []),
        body: { append: (el) => assert.equal(el, wait) },
        documentElement: { classList: { add: (c) => docClasses.add(c) } },
      },
      getComputedStyle: () => ({ transform: (widths.at(-1) ?? 0) * 2 - 200 }),
      DOMMatrix: class { constructor(x) { this.m41 = x } },
      addEventListener(name, fn) { events[name] = fn },
      performance, setInterval, clearInterval,
      setTimeout(fn, ms) {
        if (ms >= 60000) { watchdogFn = fn; watchdogMsSeen = ms; return 999 }
        return setTimeout(fn, ms)
      },
      clearTimeout(id) { if (id === 999) watchdogFn = null; else clearTimeout(id) },
      requestAnimationFrame(fn) { stages.push('frame'); fn() },
      console: { warn: (l) => warnings.push(l), error: (l) => errors.push(l) },
    }
    ctx.window = ctx
    const cfg = JSON.stringify({ executable: 'index', fileSizes: { 'index.pck': synthSize * 2 }, args: ['--mobile'] })
    runInNewContext(bootScript.replace('$GODOT_CONFIG', cfg), ctx)
    for (let i = 0; i < 80 && !docClasses.has('playing'); i++) await new Promise((r) => setTimeout(r, 5))
    assert.ok(docClasses.has('playing'), 'shell must add playing class after ready')
    for (const mark of ['start', 'loaded', 'ready']) assert.equal(typeof ctx.atumBoot[mark], 'number', `the phone page writes down when it was ${mark}`)
    assert.deepEqual(stages, ['init:index', 'frame', '--main-pack', 'index.pck', '--mobile', 'warmed', 'shelf:clear', 'frame', 'ready'])
    assert.equal(shelfFilled[0][0], 3, 'shelf.fill loads index + bootVolume together')
    assert.equal(shelfFilled[0][1], 1, 'bootVolume passed as soon pieces')
    assert.equal(mounts[0][0], 'index.pck')
    assert.equal(mounts[1][0], '/tmp/harbor-harbor.pck')
    assert.equal(mounts[1][1].shelfOpts?.warmCoreOnUnlink, true, 'bootVolume sets warmCoreOnUnlink')
    assert.deepEqual(mounts[2], ['/tmp/harbor-harbor.pck', null], 'bootVolume evicted once game signals atumReady')
    assert.equal(watchdogMsSeen, 180000, 'watchdog armed with 3-minute timeout')
    assert.equal(watchdogFn, null, 'watchdog cleared after ready')
    assert.equal(savedPace?.[0], 'atum-pace')
    assert.ok(widths.length >= 3 && widths.every((w, i) => !i || w >= widths[i - 1]), 'progress bar must never go backwards')
    assert.equal(widths.at(-1), 100)
    const row = (frame) => -parseFloat(frame.transform.match(/translateY\((.+)px\)/)[1]) / 30
    const numbers = rows[0].map((frame, i) => Math.round(row(frame) * 10 + row(rows[1][i])) + 0)
    assert.ok(numbers.every((n, i) => !i || n === numbers[i - 1] || n === numbers[i - 1] + 1), 'rolling wheels never jump or reverse')
    assert.deepEqual([numbers[0], numbers.at(-1)], [0, 100])
    assert.deepEqual(warnings, ['WARNING: nav overlap', 'details', '   at: bake'])
    assert.deepEqual(errors, ['unclassified', 'SCRIPT ERROR: bad'])
    // On-demand chapter volume fetch + warm flag + evict.
    assert.equal(ctx.atumHasVolume('island'), true)
    assert.equal(ctx.atumHasVolume('unknown'), false)
    assert.equal(ctx.atumFetchVolume('island'), false)
    assert.equal(ctx.atumFetchVolume('island'), false)
    for (let i = 0; i < 40 && mounts.length < 4; i++) await new Promise((r) => setTimeout(r, 5))
    assert.equal(ctx.atumFetchVolume('island'), true)
    assert.equal(mounts[3][0], '/tmp/harbor-island.pck')
    assert.equal(mounts[3][1].shelfOpts?.warm, true, 'warmVolumes marks deferred volume for warming')
    ctx.atumEvictVolume('island')
    assert.deepEqual(mounts[4], ['/tmp/harbor-island.pck', null])
    // Pointer lock denial warning.
    await canvas.requestPointerLock()
    assert.equal(warnings.at(-1), 'Pointer lock denied:')
    // AudioContext unlock inside user gesture.
    let resumes = 0
    const sound = {
      state: 'suspended',
      addEventListener(name, fn) { events[name] = fn },
      async resume() { resumes++; this.state = 'running'; events.statechange() },
    }
    ctx.atumAudio(sound)
    for (const ev of ['pointerdown', 'keydown', 'touchend', 'click']) {
      sound.state = 'suspended'; events.statechange()
      assert.equal(hint.hidden, false)
      events[ev]()
      assert.equal(hint.hidden, true)
      events[ev]()
    }
    assert.equal(resumes, 4)
  }

  // Context A runtime: open-world streaming desktop (boot.pck + programs.json shader warm-up + readPack, no phone options, no shelf).
  {
    const stages = [], preloaded = []
    let aheadText = null, resolveAhead
    const aheadReady = new Promise((r) => { resolveAhead = r })
    const wait = { remove: () => stages.push('wait:removed') }
    const bar = { hidden: false, setAttribute() {} }, fill = { style: {} }, say = { textContent: '' }, canvas = {}
    class Engine {
      static getMissingFeatures() { return [] }
      init(name) { stages.push('init:' + name); return Promise.resolve() }
      preloadFile(src, name) { preloaded.push([name, src instanceof ArrayBuffer ? src.byteLength : src]); return Promise.resolve() }
      start({ args }) { stages.push('start:' + args.join(' ')); return Promise.resolve() }
    }
    const ctx = {
      Engine,
      atumAhead: { all: 2, done: 0, ready: aheadReady, begin(_c, txt) { aheadText = txt } },
      atumSteady: {
        waits: false,
        once: async (url) => (url === 'programs.json' ? '{"programs":[]}' : null),
        readPack: async (_p, size, prog) => { prog(1); return new ArrayBuffer(size) },
      },
      atumPieces: { 'index.pck': [['index.pck.00', 128]], 'boot.pck': [['boot.pck.00', 32]] },
      document: { getElementById: (id) => ({ wait, bar, 'bar-fill': fill, say, canvas })[id] ?? null },
      performance, setInterval, clearInterval, setTimeout, clearTimeout,
      requestAnimationFrame(fn) { stages.push('frame'); fn() },
      console: { warn() {}, error(e) { throw e } },
    }
    ctx.window = ctx
    runInNewContext(bootScript.replace('$GODOT_CONFIG', JSON.stringify({ executable: 'index', fileSizes: { 'index.pck': 128 }, args: [] })), ctx)
    await new Promise((r) => setTimeout(r, 20))
    assert.equal(aheadText, '{"programs":[]}', 'desktop shell must feed programs.json to atumAhead.begin')
    assert.ok(!stages.includes('wait:removed'), 'shell must wait for atumAhead.ready before engine.start')
    resolveAhead()
    for (let i = 0; i < 40 && !stages.includes('wait:removed'); i++) await new Promise((r) => setTimeout(r, 5))
    assert.deepEqual(preloaded, [['boot.pck', 'boot.pck'], ['index.pck', 128]])
    assert.deepEqual(stages, ['init:index', 'frame', 'start:--main-pack index.pck', 'wait:removed'])
    for (const mark of ['start', 'loaded', 'ready']) assert.equal(typeof ctx.atumBoot[mark], 'number', `the desktop page writes down when it was ${mark}`)
  }

  // Watchdog fires with plain English slow-start message and unhides Retry button if game stalls during warming.
  {
    const say = { textContent: '' }, retry = { hidden: true }, bar = { hidden: false, setAttribute() {} }, fill = { style: {} }, wait = { remove() {} }
    let fireWatchdog = null
    class Engine {
      static getMissingFeatures() { return [] }
      init() { return Promise.resolve() }
      preloadFile() { return Promise.resolve() }
      start() { ctx.atumWarming = true; return Promise.resolve() }
    }
    const ctx = {
      Engine,
      atumWeb: { phone: true, watchdogMs: 5000, text: { slow: 'Still loading, please wait or retry.' } },
      atumAhead: { all: 0, done: 0, ready: Promise.resolve() },
      atumSteady: { waits: false, once: async () => null, readPack: async (_p, size, prog) => { prog(1); return new ArrayBuffer(size) } },
      atumPieces: { 'index.pck': [['index.pck.00', 64]] },
      document: { getElementById: (id) => ({ wait, bar, 'bar-fill': fill, say, retry, canvas: {} })[id] ?? null },
      performance, setInterval, clearInterval, clearTimeout,
      setTimeout(fn, ms) { if (ms === 5000) { fireWatchdog = fn; return 77 } return setTimeout(fn, ms) },
      requestAnimationFrame(fn) { fn() },
      console: { warn() {}, error(e) { throw e } },
    }
    ctx.window = ctx
    runInNewContext(bootScript.replace('$GODOT_CONFIG', JSON.stringify({ executable: 'index', fileSizes: { 'index.pck': 64 }, args: [] })), ctx)
    for (let i = 0; i < 40 && !fireWatchdog; i++) await new Promise((r) => setTimeout(r, 5))
    assert.ok(fireWatchdog, 'watchdog timer must be armed during warming')
    assert.equal(retry.hidden, true)
    fireWatchdog()
    assert.equal(say.textContent, 'Still loading, please wait or retry.')
    assert.equal(retry.hidden, false, 'watchdog must reveal retry button')
    ctx.atumReady()
  }
}

// --- 6. pack-select.js: real WebGL2 4x4 compressed block decode probe, handheld ordering, hash override, portable fallback ---
{
  const src = readFileSync(join(web, 'pack-select.js'), 'utf8')
  assert.ok(!/tourPack|veil/i.test(src), 'pack-select.js must use atumPack, never tourPack or veil')

  const EXPECTED_PIXELS = {
    0x83f0: [255, 0, 0, 255],
    0x83f3: [255, 0, 0, 128],
    0x8dbd: [255, 128, 0, 255],
    0x9274: [255, 2, 2, 255],
    0x9278: [255, 2, 2, 128],
    0x9272: [255, 128, 0, 255],
  }
  function makeEnv({ exts = [], formats = [], badFormat = null, glError = 0, maxTex = 8192, maxUnits = 16, coarse = false, hash = '', packs = undefined } = {}) {
    let lost = false, reloaded = 0, replacedHash = hash
    const uploaded = []
    class FakeGL {
      VERTEX_SHADER = 35633; FRAGMENT_SHADER = 35632; LINK_STATUS = 35714
      TEXTURE_2D = 3553; TEXTURE_MIN_FILTER = 10241; NEAREST = 9728; TRIANGLES = 4
      RGBA = 6408; UNSIGNED_BYTE = 5121; NO_ERROR = 0
      MAX_TEXTURE_SIZE = 3379; MAX_TEXTURE_IMAGE_UNITS = 34930; COMPRESSED_TEXTURE_FORMATS = 34467
      isContextLost() { return false }
      getParameter(p) {
        if (p === this.MAX_TEXTURE_SIZE) return maxTex
        if (p === this.MAX_TEXTURE_IMAGE_UNITS) return maxUnits
        if (p === this.COMPRESSED_TEXTURE_FORMATS) return formats
        return null
      }
      getSupportedExtensions() { return exts }
      getExtension(name) {
        if (name === 'WEBGL_lose_context') return { loseContext() { lost = true } }
        return exts.includes(name) ? {} : null
      }
      createProgram() { return {} }
      createShader() { return {} }
      shaderSource() {}
      compileShader() {}
      attachShader() {}
      deleteShader() {}
      linkProgram() {}
      getProgramParameter(_p, what) { return what === this.LINK_STATUS }
      useProgram() {}
      createTexture() { return {} }
      bindTexture() {}
      texParameteri() {}
      compressedTexImage2D(_t, _l, fmt, w, h, _b, data) {
        assert.equal(w, 4); assert.equal(h, 4)
        this.lastFmt = fmt
        uploaded.push([fmt, data.byteLength])
      }
      drawArrays() {}
      readPixels(_x, _y, _w, _h, _f, _t, out) {
        const px = this.lastFmt === badFormat ? [0, 0, 0, 0] : EXPECTED_PIXELS[this.lastFmt] || [0, 0, 0, 0]
        out.set(px)
      }
      getError() { return glError }
    }
    const canvas = { width: 0, height: 0, getContext: () => new FakeGL() }
    const ctx = {
      atumWeb: packs ? { packs } : undefined,
      document: { createElement: () => canvas },
      navigator: { userAgentData: { mobile: false } },
      matchMedia: (q) => ({ matches: coarse && q === '(pointer: coarse)' }),
      location: { get hash() { return replacedHash }, reload() { reloaded++ } },
      history: { state: null, replaceState(_s, _t, url) { replacedHash = url } },
      Uint8Array, Array, Object, Math, Boolean,
    }
    ctx.window = ctx
    runInNewContext(src, ctx)
    return { ctx, getLost: () => lost, getReloaded: () => reloaded, getHash: () => replacedHash, uploaded, canvas }
  }

  // Desktop GPU with S3TC + RGTC picks desktop pack and releases disposable context.
  const desk = makeEnv({
    exts: ['WEBGL_compressed_texture_s3tc', 'EXT_texture_compression_rgtc'],
    formats: [0x83f0, 0x83f3, 0x8dbd],
  })
  assert.equal(desk.ctx.atumPack.pick(), 'desktop.pck')
  assert.equal(desk.ctx.atumPack.family, 'desktop')
  assert.equal(desk.getLost(), true, 'probe must release disposable WebGL2 context')
  assert.equal(desk.canvas.width, 0, 'probe must shrink disposable canvas')
  assert.equal(desk.uploaded.length, 3, 'probe must actually upload and test all 3 desktop formats')

  // Broken driver that advertises RGTC but decodes black pixels is rejected -> falls back to portable!
  const broken = makeEnv({
    exts: ['WEBGL_compressed_texture_s3tc', 'EXT_texture_compression_rgtc'],
    formats: [0x83f0, 0x83f3, 0x8dbd],
    badFormat: 0x8dbd,
  })
  assert.equal(broken.ctx.atumPack.pick(), 'index.pck')
  assert.equal(broken.ctx.atumPack.family, 'portable')

  // Phone with ETC2 picks mobile pack (and respects custom filenames via window.atumWeb.packs).
  const mob = makeEnv({
    exts: ['WEBGL_compressed_texture_etc', 'WEBGL_compressed_texture_s3tc', 'EXT_texture_compression_rgtc'],
    formats: [0x9274, 0x9278, 0x9272, 0x83f0, 0x83f3, 0x8dbd],
    coarse: true,
    packs: { desktop: 'harbor.desktop.pck', mobile: 'harbor.mobile.pck', portable: 'harbor.pck' },
  })
  assert.equal(mob.ctx.atumPack.pick(), 'harbor.mobile.pck')
  assert.equal(mob.ctx.atumPack.family, 'mobile')

  // Low MAX_TEXTURE_SIZE or GL error falls back to portable.
  assert.equal(makeEnv({ exts: ['WEBGL_compressed_texture_etc'], formats: [0x9274, 0x9278, 0x9272], maxTex: 2048 }).ctx.atumPack.pick(), 'index.pck')
  assert.equal(makeEnv({ exts: ['WEBGL_compressed_texture_etc'], formats: [0x9274, 0x9278, 0x9272], glError: 0x0500 }).ctx.atumPack.pick(), 'index.pck')

  // Hash override #pack=portable skips probe; failed() rewrites hash preserving other params and reloads once.
  const forced = makeEnv({ exts: ['WEBGL_compressed_texture_s3tc', 'EXT_texture_compression_rgtc'], formats: [0x83f0, 0x83f3, 0x8dbd], hash: '#chapter=2&pack=portable' })
  assert.equal(forced.ctx.atumPack.pick(), 'index.pck')
  assert.equal(forced.uploaded.length, 0)
  assert.equal(forced.ctx.atumPack.failed(), false, 'failed() returns false when already on portable')
  const retry = makeEnv({ exts: ['WEBGL_compressed_texture_s3tc', 'EXT_texture_compression_rgtc'], formats: [0x83f0, 0x83f3, 0x8dbd], hash: '#chapter=2&pack=desktop' })
  assert.equal(retry.ctx.atumPack.pick(), 'desktop.pck')
  assert.equal(retry.ctx.atumPack.failed(), true)
  assert.equal(retry.getHash(), '#chapter=2&pack=portable')
  assert.equal(retry.getReloaded(), 1)
  assert.equal(retry.ctx.atumPack.failed(), true)
  assert.equal(retry.getReloaded(), 1, 'second failed() call does not trigger double reload')
}

console.log('PASS web phone pipeline (lighten, regions, shelf, thin.gd, shell, pack-select)')
