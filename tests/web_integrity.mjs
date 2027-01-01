import assert from 'node:assert/strict'
import { execFileSync } from 'node:child_process'
import { mkdtempSync, readFileSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import test from 'node:test'
import { runInNewContext } from 'node:vm'
import { pack } from '../tools/play/web/pack.mjs'

function folder(t) {
  const dir = mkdtempSync(join(tmpdir(), 'pack-'))
  t.after(() => execFileSync('python3', ['-c', 'import shutil, sys; shutil.rmtree(sys.argv[1])', dir]))
  return dir
}

test('piece 100 follows 99 on large packs', async (t) => {
  const dir = folder(t)
  const bytes = Buffer.concat(Array.from({ length: 102 }, (_, i) => Buffer.alloc(4096, i)))
  writeFileSync(join(dir, 'boot.pck'), bytes)
  const { list } = await pack(dir, { mobile: true, chunk: 4096 })
  assert.equal(list['boot.pck'][100][0], 'boot.pck.100')
  assert.ok(Buffer.concat(list['boot.pck'].map(([name]) => readFileSync(join(dir, name)))).equals(bytes))
})

test('a second pack cannot erase the only copies in a lean export', async (t) => {
  const dir = folder(t)
  writeFileSync(join(dir, 'index.pck'), 'game')
  writeFileSync(join(dir, 'index.wasm'), 'engine')
  await pack(dir, { lean: true })
  const names = ['index.wasm.br', 'index.pck.00.br', 'pieces.js.br']
  const read = () => names.map(name => readFileSync(join(dir, name)))
  const before = read()
  await assert.rejects(pack(dir, { lean: true }), /lean/)
  assert.deepEqual(read(), before)
})

const steady = readFileSync(new URL('../tools/play/web/steady.js', import.meta.url), 'utf8')
function loader(fetch) {
  const window = { fetch, atumPieces: { 'index.pck': [['index.pck.00', 4]] } }
  runInNewContext(steady, { window, Response, ReadableStream, AbortController, setTimeout, clearTimeout })
  Object.assign(window.atumSteady, { tries: 2, pause: 0 })
  return window.atumSteady
}

test('repeated clean short replies exhaust the retry budget', async () => {
  let calls = 0
  const client = loader(async () => new Response(++calls <= 4 ? 'bad' : 'game'))
  await assert.rejects(client.readPack('index.pck', 4), /3 of 4/)
  assert.equal(calls, 3)
})

test('a connection lost after the last data chunk cannot drop that chunk on retry', async () => {
  let calls = 0
  const client = loader(async () => ++calls > 1 ? new Response('game') : new Response(new ReadableStream({
    start(c) { c.enqueue(Buffer.from('game')) },
    pull(c) { c.error(new Error('connection lost')) },
  }, { highWaterMark: 0 })))
  assert.equal(Buffer.from(await client.readPack('index.pck', 4)).toString(), 'game')
  assert.equal(calls, 2)
})
