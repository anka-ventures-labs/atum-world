// node pack.mjs FOLDER: lays a Brotli copy (.br) beside every file of a page that gets smaller by it, for serve.mjs or any server that knows them. Files that have not changed keep theirs.
// The game itself is cut into pieces before that, and pieces.js tells steady.js which: over a line that breaks a file of a hundred megabytes never arrives.
import { readdirSync, readFileSync, statSync, utimesSync, writeFileSync, rmSync, existsSync } from 'node:fs'
import { join, resolve } from 'node:path'
import { pathToFileURL } from 'node:url'
import { brotliCompress, constants as z } from 'node:zlib'
import { promisify } from 'node:util'
import { own, owned } from './own.mjs'
import { NEW_HEAP_STEP, patchHeap } from './heap.mjs'

const squeeze = promisify(brotliCompress)
export const LARGE = 16 << 20

const PROGRESS = '\n\t\t\t\tonloadprogress(reader, controller).then('
const PROGRESS_FIXED = '\n\t\t\t\treturn onloadprogress(reader, controller).then('
const AUDIO = 'GodotAudio.ctx=ctx;'
const AUDIO_HOOK = 'window.atumAudio?.(ctx);'

// shelf.js reads a piece synchronously as x-user-defined text. Browsers take a leading
// UTF-16 or UTF-8 BOM for another encoding regardless of MIME type and corrupt the piece.
export const hasBom = (b) =>
  (b.length >= 2 && ((b[0] === 0xff && b[1] === 0xfe) || (b[0] === 0xfe && b[1] === 0xff))) ||
  (b.length >= 3 && b[0] === 0xef && b[1] === 0xbb && b[2] === 0xbf)

// Shrink the piece size in 4 KiB steps until no piece starts with a BOM.
// Keeping every piece except the last the same size lets shelf.js seek by division.
export function chooseChunk(bytes, startChunk = LARGE) {
  for (let chunk = startChunk; chunk >= 4096; chunk -= 4096) {
    let bad = false
    for (let at = 0; at < bytes.length; at += chunk) {
      if (hasBom(bytes.subarray(at, Math.min(bytes.length, at + 3)))) { bad = true; break }
    }
    if (!bad) return chunk
  }
  throw new Error('Could not find a BOM-free piece size')
}

export const tracked = (js) => js.includes(PROGRESS_FIXED)

// Godot 4.7.2's progress wrapper discards the read promise, leaving startGame pending
// forever when a stream breaks. Returning it lets ReadableStream propagate failures.
export function trackFailures(js) {
  if (js.split(PROGRESS).length !== 2) throw new Error('Check the Godot Web progress wrapper for this template')
  return js.replace(PROGRESS, PROGRESS_FIXED)
}

export const connectedAudio = (js) => js.includes(AUDIO + AUDIO_HOOK)

// Hand the shell Godot's AudioContext so it can unlock sound inside a user gesture
// on phones and desktops without opening a second context.
export function connectAudio(js) {
  if (js.split(AUDIO).length !== 2) throw new Error('Check the Godot Web AudioContext setup for this template')
  return js.replace(AUDIO, AUDIO + AUDIO_HOOK)
}

export function patchEngine(js, { names = ['index.pck', 'boot.pck'], temporary = null } = {}) {
  if (js.includes('GodotFS') && !owned(js)) js = own(js, names, temporary)
  if (js.includes('onloadprogress(') && !tracked(js)) js = trackFailures(js)
  if (js.includes('GodotAudio') && !connectedAudio(js)) js = connectAudio(js)
  if (js.includes('_emscripten_resize_heap') && !js.includes(NEW_HEAP_STEP)) js = patchHeap(js)
  return js
}

export async function pack(folder, { chunk = LARGE, temporary = null } = {}) {
  const list = {}
  for (const name of ['index.pck', 'boot.pck']) {
    const esc = name.replace('.', '\\.')
    if (existsSync(join(folder, name))) {
      for (const f of readdirSync(folder)) if (new RegExp(`^${esc}\\.\\d+(\\.br)?$`).test(f)) rmSync(join(folder, f))
      const all = readFileSync(join(folder, name))
      const step = chooseChunk(all, chunk)
      for (let i = 0; i * step < all.length; i++) {
        writeFileSync(join(folder, `${name}.${String(i).padStart(2, '0')}`), all.subarray(i * step, (i + 1) * step))
      }
      rmSync(join(folder, name))
    }
    const cut = readdirSync(folder).filter((f) => new RegExp(`^${esc}\\.\\d+$`).test(f)).sort()
    if (cut.length) list[name] = cut.map((f) => [f, statSync(join(folder, f)).size])
  }
  // Patch Godot's engine wrapper once; leave unchanged files untouched so .br mtimes hold.
  const engine = join(folder, 'index.js')
  if (existsSync(engine)) {
    const before = readFileSync(engine, 'utf8')
    const after = patchEngine(before, { temporary })
    if (after !== before) writeFileSync(engine, after)
  }
  // The sound that goes on when a picture comes late.
  const player = join(folder, 'index.audio.worklet.js')
  if (existsSync(player)) {
    const bridge = readFileSync(new URL('bridge.js', import.meta.url), 'utf8'), existing = readFileSync(player, 'utf8')
    if (!existing.startsWith(bridge)) writeFileSync(player, bridge + existing)
  }
  for (const f of ['index.wasm', 'programs.json']) if (existsSync(join(folder, f))) list[f] = [[f, statSync(join(folder, f)).size]]
  writeFileSync(join(folder, 'pieces.js'), `window.atumPieces = ${JSON.stringify(list)}\n`)
  const files = readdirSync(folder, { recursive: true, withFileTypes: true }).filter((f) => f.isFile()).map((f) => join(f.parentPath, f.name))
  for (const f of files) if (f.endsWith('.br') && !existsSync(f.slice(0, -3))) rmSync(f)
  let plain = 0, packed = 0
  const one = async (file) => {
    const { size, mtime } = statSync(file)
    plain += size
    const to = file + '.br'
    if (!existsSync(to) || statSync(to).mtimeMs !== mtime.getTime()) {
      // Nine is within some hundredths of the best and thirty times as fast.
      const out = await squeeze(readFileSync(file), { params: { [z.BROTLI_PARAM_QUALITY]: 9, [z.BROTLI_PARAM_LGWIN]: 24, [z.BROTLI_PARAM_SIZE_HINT]: size } })
      writeFileSync(to, out)
      utimesSync(to, mtime, mtime)
    }
    const less = statSync(to).size
    packed += Math.min(size, less)
    return [file.slice(folder.length + 1), less]
  }
  const todo = files.filter((f) => !f.endsWith('.br'))
  const rows = []
  await Promise.all([0, 1, 2].map(async () => { while (todo.length) rows.push(await one(todo.pop())) }))
  const first = rows.filter(([name]) => !name.startsWith('parts/')).reduce((a, [, n]) => a + n, 0)
  return { list, plain, packed, first }
}

if (process.argv[1] && import.meta.url === pathToFileURL(resolve(process.argv[1])).href) {
  const folder = process.argv[2]
  const { plain, packed, first } = await pack(folder)
  console.log(`${(plain / 1e6).toFixed(0)} MB travel as ${(packed / 1e6).toFixed(0)}: ${(first / 1e6).toFixed(0)} before the game begins, the rest on the way`)
}
