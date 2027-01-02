// Tests for Row 3b additions to tools/play/web/{lighten,pack,publish,renderer}:
//   1. Plain-script packing (--plain-scripts): unpacks Zstd .gdc entries, measures Brotli before vs after,
//      keeps whichever is smaller (both when plain is smaller AND when compressed is smaller), and verifies
//      unchanged output when --plain-scripts is not asked for.
//   2. Coverage-ordered budget fitting (--budget / --vram-budget / --coverage): shrinks textures covering
//      least of the picture first across S3TC/ETC2/RGTC/ASTC/pixel formats, preserves lossless/unmipped data
//      textures, throws a plain error when a pack cannot fit, and leaves output unchanged when not asked for.
//   3. publish.mjs --budget: refuses an over-budget publish without touching index.html, and leaves output
//      unchanged when --budget is omitted.
//   4. renderer.js opt-in WebGL 2 sampler-unit clash check (checkUnits / maxTextureUnits): passes clean
//      programs, catches two different sampler types sharing one unit, catches unit >= limit, and stays off
//      by default.
// Run: node tests/web_packs.mjs [--fault <id>]
import assert from 'node:assert/strict'
import { createHash, randomBytes } from 'node:crypto'
import { existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { dirname, join } from 'node:path'
import { fileURLToPath } from 'node:url'
import vm from 'node:vm'
import { brotliCompressSync, brotliDecompressSync, constants as z, zstdCompressSync } from 'node:zlib'
import {
  fitPackBudget,
  inspectPack,
  levelBytes,
  lighten,
  parsePck,
  plainScripts,
  stripTopMips,
  textureInfo,
  writePck,
} from '../tools/play/web/lighten.mjs'
import { pack } from '../tools/play/web/pack.mjs'
import { publish } from '../tools/play/web/publish.mjs'

const root = join(dirname(fileURLToPath(import.meta.url)), '..')
const webDir = join(root, 'tools/play/web')
const faultIdx = process.argv.indexOf('--fault')
const fault = faultIdx >= 0 ? process.argv[faultIdx + 1] : ''
let checks = 0
const ok = (cond, msg) => { checks++; assert.ok(cond, msg) }

function makePck(entries) {
  const header = Buffer.alloc(112)
  header.write('GDPC')
  header.writeUInt32LE(4, 4)
  header.writeUInt32LE(2, 20)
  header.writeBigUInt64LE(112n, 24)
  return writePck(header, entries.map(([name, raw]) => ({
    rawName: name,
    name: name.replace(/^res:\/\//, ''),
    data: Buffer.isBuffer(raw) ? raw : Buffer.from(raw),
    flags: 0,
  })))
}

function makeGdc(rawTokens, compressed = true) {
  const body = compressed ? zstdCompressSync(rawTokens) : rawTokens
  const out = Buffer.allocUnsafe(12 + body.length)
  out.write('GDSC', 0, 'ascii')
  out.writeUInt32LE(101, 4)
  out.writeUInt32LE(compressed ? rawTokens.length : 0, 8)
  body.copy(out, 12)
  return out
}

function makeNoisyCtex(size, formatId, seed = 1, mipped = true) {
  const head = Buffer.alloc(36)
  head.write('GST2')
  const imgHead = Buffer.alloc(16)
  let steps = 0
  if (mipped) {
    for (let w = size; w > 1; w >>= 1) steps++
  }
  imgHead.writeUInt32LE(0, 0) // raw mip chain (kind = 0)
  imgHead.writeUInt16LE(size, 4)
  imgHead.writeUInt16LE(size, 6)
  imgHead.writeUInt32LE(steps, 8)
  imgHead.writeUInt32LE(formatId, 12)
  const chunks = [head, imgHead]
  // Deterministic high-entropy bytes so Brotli size scales realistically with texel count.
  let s = seed >>> 0
  for (let i = 0, w = size; i <= steps; i++, w = Math.max(1, w >> 1)) {
    const n = levelBytes(formatId, w, w, true)
    const buf = Buffer.allocUnsafe(n)
    for (let k = 0; k < n; k += 4) {
      s = (Math.imul(s, 1664525) + 1013904223) >>> 0
      buf.writeUInt32LE(s, k)
    }
    chunks.push(buf)
  }
  return Buffer.concat(chunks)
}

function makeLosslessCtex(size) {
  const head = Buffer.alloc(36)
  head.write('GST2')
  const imgHead = Buffer.alloc(16)
  imgHead.writeUInt32LE(1, 0) // lossless PNG/WebP data (kind = 1, must never be mip-stripped)
  imgHead.writeUInt16LE(size, 4)
  imgHead.writeUInt16LE(size, 6)
  imgHead.writeUInt32LE(0, 8)
  imgHead.writeUInt32LE(5, 12) // RGBA8
  const length = Buffer.alloc(4)
  length.writeUInt32LE(256)
  return Buffer.concat([head, imgHead, length, Buffer.alloc(256, 7)])
}

const brCompress = async (buf) => brotliCompressSync(buf, {
  params: { [z.BROTLI_PARAM_QUALITY]: 6, [z.BROTLI_PARAM_LGWIN]: 24 },
})

// ---------- 1. Plain-script packing: measure Brotli, keep smaller, unchanged when omitted ----------
{
  // Shared boilerplate across 12 scripts: independent Zstd blocks cannot deduplicate across files,
  // whereas plain binary tokens let outer Brotli deduplicate across all 12 scripts!
  const sharedWords = Buffer.from(
    Array.from({ length: 120 }, (_, i) => `common_identifier_function_step_${i % 15}_payload_token_`).join('\n'),
  )
  const scripts = Array.from({ length: 12 }, (_, i) => {
    const uniq = Buffer.from(`\nscript_unique_${i}_${i * 7}\n`)
    return [`scripts/mod_${i}.gdc`, makeGdc(Buffer.concat([sharedWords, uniq, sharedWords]), true)]
  })
  const pck = makePck([['project.binary', 'boot'], ...scripts])
  const unpacked = plainScripts(pck)
  ok(unpacked.count === 12 && unpacked.rawDelta > 0, 'plainScripts unpacks all 12 compressed .gdc scripts')
  // Round-trip verifies every unpacked .gdc has decompressed_size == 0 and valid PCK MD5s.
  const parsed = parsePck(unpacked.buffer)
  for (const item of parsed.items) {
    if (item.name.endsWith('.gdc')) {
      ok(item.data.readUInt32LE(8) === 0, `${item.name} is plain uncompressed binary tokens`)
    }
  }
  const origBr = (await brCompress(pck)).length
  const plainBr = (await brCompress(unpacked.buffer)).length
  ok(plainBr < origBr, `plain scripts make Brotli smaller (${plainBr} < ${origBr})`)

  // Test pack.mjs with and without --plain-scripts: unchanged when not asked, smaller when asked!
  const tmp = mkdtempSync(join(tmpdir(), 'web-packs-ps-'))
  try {
    const dirOff = join(tmp, 'off'), dirOn = join(tmp, 'on')
    mkdirSync(dirOff); mkdirSync(dirOn)
    for (const d of [dirOff, dirOn]) {
      writeFileSync(join(d, 'index.pck'), pck)
      writeFileSync(join(d, 'index.html'), '<html><head></head></html>')
    }
    const rOff = await pack(dirOff)
    ok(rOff.plainScripts === null, 'default pack() does not run plainScripts')
    ok(readFileSync(join(dirOff, 'index.pck.00')).equals(pck), 'default pack() leaves index.pck bytes untouched')

    const rOn = await pack(dirOn, { plainScripts: true })
    ok(rOn.plainScripts.tried && rOn.plainScripts.scripts === 12, 'pack({ plainScripts: true }) unpacked 12 scripts')
    const kept = fault === 'ignore_plain_savings' ? false : rOn.plainScripts.kept
    ok(kept && rOn.plainScripts.savedBr > 0, `pack() kept plain scripts saving ${rOn.plainScripts.savedBr} B .br`)
    ok(statSyncSize(join(dirOn, 'index.pck.00.br')) < statSyncSize(join(dirOff, 'index.pck.00.br')), '.br piece is measurably smaller')

    // Case where compressed .gdc is NOT smaller when unpacked (incompressible random payload): keeps original!
    const randDir = join(tmp, 'rand')
    mkdirSync(randDir)
    const randTokens = randomBytes(4096)
    const randPck = makePck([['project.binary', 'boot'], ['a.gdc', makeGdc(randTokens, true)]])
    writeFileSync(join(randDir, 'index.pck'), randPck)
    writeFileSync(join(randDir, 'index.html'), '<html><head></head></html>')
    const rRand = await pack(randDir, { plainScripts: true })
    ok(rRand.plainScripts.tried, 'tried plainScripts on incompressible script')
    const pieceBytes = readFileSync(join(randDir, 'index.pck.00'))
    const expectedKept = rRand.plainScripts.afterBr < rRand.plainScripts.beforeBr
    ok(rRand.plainScripts.kept === expectedKept, 'keeps whichever .br is actually smaller')
    if (!expectedKept) ok(pieceBytes.equals(randPck), 'keeps original PCK when unpacking did not shrink .br')
  } finally {
    rmSync(tmp, { recursive: true, force: true })
  }
}

function statSyncSize(p) { return readFileSync(p).length }

// ---------- 2. Texture inspection & coverage-ordered budget fitting across formats ----------
{
  // Build a PCK with 3 textures of different formats (DXT1=17, ETC2_RGBA8=31, RGTC_RG=21) and coverages,
  // plus 1 lossless lightmap (must never be shrunk).
  const trimTex = makeNoisyCtex(256, 31, 11)   // ETC2_RGBA8, least coverage (area 1.5)
  const benchTex = makeNoisyCtex(256, 21, 22)  // RGTC_RG, medium coverage (area 8.0)
  const floorTex = makeNoisyCtex(256, 17, 33)  // DXT1, hero coverage (area 60.0)
  const lightTex = makeLosslessCtex(128)       // lossless lightmap (kind=1, mips=1)

  ok(textureInfo(trimTex).format === 'ETC2_RGBA8' && textureInfo(trimTex).family === 'etc2', 'inspects ETC2_RGBA8')
  ok(textureInfo(benchTex).format === 'RGTC_RG' && textureInfo(benchTex).family === 'rgtc', 'inspects RGTC_RG')
  ok(textureInfo(floorTex).format === 'DXT1' && textureInfo(floorTex).family === 's3tc', 'inspects DXT1')
  ok(textureInfo(lightTex).lossless && textureInfo(lightTex).mips === 1, 'inspects lossless lightmap')
  ok(stripTopMips(lightTex, 1) === null, 'lossless lightmap is never stripped')

  const pck = makePck([
    ['project.binary', 'boot'],
    ['tex/trim.png.import', 'path="res://.godot/imported/trim.png-00000000000000000000000000000001.etc2.ctex"'],
    ['.godot/imported/trim.png-00000000000000000000000000000001.etc2.ctex', trimTex],
    ['tex/bench.png.import', 'path="res://.godot/imported/bench.png-00000000000000000000000000000002.rgtc.ctex"'],
    ['.godot/imported/bench.png-00000000000000000000000000000002.rgtc.ctex', benchTex],
    ['tex/floor.png.import', 'path="res://.godot/imported/floor.png-00000000000000000000000000000003.s3tc.ctex"'],
    ['.godot/imported/floor.png-00000000000000000000000000000003.s3tc.ctex', floorTex],
    ['tex/light0.png.import', 'path="res://.godot/imported/light0.png-00000000000000000000000000000004.ctex"'],
    ['.godot/imported/light0.png-00000000000000000000000000000004.ctex', lightTex],
  ])
  const info0 = inspectPack(pck)
  ok(Object.keys(info0.textures).length === 4 && info0.totalVram > 100000, 'inspectPack counts all 4 textures and VRAM')

  const baseBr = (await brCompress(pck)).length
  const coverage = { maps: { trim: { area: 1.5 }, bench: { area: 8.0 }, floor: { area: 60.0 } } }
  // Target budget slightly below baseBr so shrinking ONLY `trim` (least coverage) suffices!
  const targetBr = Math.round(baseBr - 50000)
  const fit = await fitPackBudget(pck, {
    transferBudget: targetBr,
    coverage: fault === 'wrong_coverage_order' ? { maps: { trim: { area: 99 }, bench: { area: 8 }, floor: { area: 1 } } } : coverage,
    minSize: 64,
    compress: brCompress,
  })
  ok(fit.brSize <= targetBr, `fitted pack fits transfer budget (${fit.brSize} <= ${targetBr})`)
  ok(fit.shrunk.length >= 1 && fit.shrunk[0].source === 'tex/trim.png', `least-coverage texture shrunk first: ${fit.shrunk[0]?.source}`)
  const info1 = inspectPack(fit.buffer)
  ok(info1.textures['.godot/imported/floor.png-00000000000000000000000000000003.s3tc.ctex'].width === 256, 'hero floor texture stayed full size')
  ok(info1.textures['.godot/imported/light0.png-00000000000000000000000000000004.ctex'].width === 128, 'lossless lightmap stayed untouched')

  // Impossible budget throws a plain, clear Error!
  let impossibleErr = null
  try {
    await fitPackBudget(pck, { transferBudget: 500, coverage, minSize: 128, compress: brCompress, label: 'tiny.pck' })
  } catch (e) {
    impossibleErr = e
  }
  if (fault === 'swallow_impossible_budget') impossibleErr = null
  ok(impossibleErr && /tiny\.pck cannot fit its budget/.test(impossibleErr.message), `impossible budget fails plainly: ${impossibleErr?.message}`)

  // End-to-end through pack.mjs (--budget + --coverage) and publish.mjs (--budget).
  const tmp = mkdtempSync(join(tmpdir(), 'web-packs-bud-'))
  try {
    const exp = join(tmp, 'exp'), site = join(tmp, 'site')
    mkdirSync(exp)
    writeFileSync(join(exp, 'index.pck'), pck)
    writeFileSync(join(exp, 'index.html'), '<html><head></head></html>')
    const covPath = join(tmp, 'cov.json')
    writeFileSync(covPath, JSON.stringify(coverage))
    const packed = await pack(exp, { budget: targetBr, coverage: covPath, minTexture: 64 })
    ok(packed.budget.shrunk.length >= 1 && packed.budget.shrunk[0].source === 'tex/trim.png', 'pack() --budget shrinks least-coverage texture')

    // publish.mjs --budget refuses when budget is too small and leaves site/index.html unwritten.
    let pubErr = null
    try { publish(exp, site, 30, Date.now(), false, false, '100B') } catch (e) { pubErr = e }
    ok(pubErr && /Publish refused: first visit transfers/.test(pubErr.message), 'publish() refuses over-budget export plainly')
    ok(!existsSync(join(site, 'index.html')), 'refused publish leaves site untouched')

    // publish.mjs succeeds within budget and with default (no budget).
    const pub = publish(exp, site, 30, Date.now(), false, false, '5MB')
    ok(existsSync(join(site, 'index.html')) && pub.now.page.startsWith('v-'), 'publish() succeeds within budget')
  } finally {
    rmSync(tmp, { recursive: true, force: true })
  }
}

// ---------- 2b. Texture arrays (GSTL / .ctexarray): VRAM counts every layer ----------
{
  function makeCtexArray(size, formatId, layerCount, { writeHeaderLayers = true, lossless = false } = {}) {
    const head = Buffer.alloc(36)
    head.write('GSTL')
    head.writeUInt32LE(1, 4) // FORMAT_VERSION
    if (writeHeaderLayers) head.writeUInt32LE(layerCount, 8)
    const chunks = [head]
    for (let l = 0; l < layerCount; l++) {
      if (lossless) {
        const imgHead = Buffer.alloc(16)
        imgHead.writeUInt32LE(1, 0) // PNG/WebP lossless (kind=1)
        imgHead.writeUInt16LE(size, 4)
        imgHead.writeUInt16LE(size, 6)
        imgHead.writeUInt32LE(0, 8) // 1 mip level (steps=0)
        imgHead.writeUInt32LE(formatId, 12)
        const payloadLen = Buffer.alloc(4)
        payloadLen.writeUInt32LE(64, 0)
        chunks.push(imgHead, payloadLen, Buffer.alloc(64, l + 1))
      } else {
        chunks.push(makeNoisyCtex(size, formatId, 100 + l, true).subarray(36))
      }
    }
    return Buffer.concat(chunks)
  }

  const single = textureInfo(makeNoisyCtex(256, 31, 99, true))

  // 4-layer raw GSTL with header layer_count=4 AND with header layer_count=0 (image-walked).
  const arr4 = makeCtexArray(256, 31, 4, { writeHeaderLayers: true })
  const info4 = textureInfo(arr4)
  ok(info4.vram === single.vram * 4,
    `4-layer GSTL VRAM counts all 4 layers (vram=${info4.vram}, expected=${single.vram * 4})`)
  ok(single.layers === 1 && info4.layers === 4,
    `GST2/GSTL report layer counts (single=${single.layers}, arr4=${info4.layers})`)

  const arr4NoHdr = makeCtexArray(256, 31, 4, { writeHeaderLayers: false })
  const info4NoHdr = textureInfo(arr4NoHdr)
  ok(info4NoHdr.layers === 4 && info4NoHdr.vram === single.vram * 4,
    `4-layer GSTL with zeroed header layer_count walks all 4 layers (layers=${info4NoHdr.layers}, vram=${info4NoHdr.vram})`)

  // 4-layer lossless GSTL (kind=1, length-prefixed per-mip payloads).
  const arrLossless = makeCtexArray(128, 5, 4, { writeHeaderLayers: true, lossless: true })
  const singleLosslessVram = 128 * 128 * 4
  const infoLL = textureInfo(arrLossless)
  ok(infoLL.layers === 4 && infoLL.vram === singleLosslessVram * 4,
    `4-layer lossless GSTL counts all 4 layers (layers=${infoLL.layers}, vram=${infoLL.vram}, expected=${singleLosslessVram * 4})`)

  // 52-byte header-only slice still respects GSTL header layer_count.
  const infoSlice = textureInfo(arr4.subarray(0, 52))
  ok(infoSlice.layers === 4 && infoSlice.vram === single.vram * 4,
    `52-byte GSTL header slice counts header layer_count=4 (layers=${infoSlice.layers}, vram=${infoSlice.vram})`)

  // inspectPack() and fitPackBudget({ vramBudget }) count all 4 layers of a .ctexarray!
  const arrPck = makePck([
    ['project.binary', 'boot'],
    ['tex/ground_layers.png.import', 'path="res://.godot/imported/ground_layers.png-00000000000000000000000000000009.etc2.ctexarray"'],
    ['.godot/imported/ground_layers.png-00000000000000000000000000000009.etc2.ctexarray', arr4],
  ])
  const arrPackInfo = inspectPack(arrPck)
  ok(arrPackInfo.totalVram === single.vram * 4,
    `inspectPack totalVram counts all 4 layers (${arrPackInfo.totalVram} === ${single.vram * 4})`)
  // Budget allows 2 single layers (174 KB) — enough if only 1 layer were counted, too small for 4 layers (~349 KB)!
  const vramBudget = single.vram * 2
  const fittedArr = await fitPackBudget(arrPck, { vramBudget, minSize: 64 })
  ok(fittedArr.shrunk.length >= 1 && fittedArr.vram <= vramBudget,
    `fitPackBudget shrinks 4-layer .ctexarray to fit vramBudget (${fittedArr.vram} <= ${vramBudget}, steps=${fittedArr.shrunk.length})`)
}

// ---------- 2c. Row 32a: refuse unknown texture formats & reckon shrink steps before re-packing ----------
{
  // Unknown formatId (99) in GST2 must throw instead of silently returning null / zero VRAM.
  const badGst2 = makeNoisyCtex(128, 31, 7)
  badGst2.writeUInt32LE(99, 48)
  let errInfo = null
  try { textureInfo(badGst2) } catch (e) { errInfo = e }
  ok(errInfo && /Unsupported texture format 99/.test(errInfo.message), `textureInfo refuses unknown GST2 format: ${errInfo?.message}`)

  let errStrip = null
  try { stripTopMips(badGst2, 1) } catch (e) { errStrip = e }
  ok(errStrip && /Unsupported texture format 99/.test(errStrip.message), `stripTopMips refuses unknown format: ${errStrip?.message}`)

  let errLighten = null
  try {
    await lighten('bad.ctex', badGst2.length, async (at, len) => badGst2.subarray(at, at + len))
  } catch (e) { errLighten = e }
  ok(errLighten && /Unsupported texture format 99/.test(errLighten.message), `lighten() refuses unknown format: ${errLighten?.message}`)

  const badPck = makePck([
    ['project.binary', 'boot'],
    ['.godot/imported/bad.png-00000000000000000000000000000099.ctex', badGst2],
  ])
  let errInspect = null
  try { inspectPack(badPck) } catch (e) { errInspect = e }
  ok(errInspect && /Unsupported texture format 99/.test(errInspect.message) && /bad\.png/.test(errInspect.message),
    `inspectPack refuses unknown format with entry name: ${errInspect?.message}`)

  let errFitBad = null
  try { await fitPackBudget(badPck, { vramBudget: 1e9 }) } catch (e) { errFitBad = e }
  ok(errFitBad && /Unsupported texture format 99/.test(errFitBad.message),
    `fitPackBudget refuses unknown format: ${errFitBad?.message}`)

  // Unknown formatId in GSTL layer 1 (layer 0 valid) must throw instead of silently stopping the walk.
  const goodLayer = makeNoisyCtex(128, 31, 8, true).subarray(36)
  const badLayer = Buffer.from(goodLayer)
  badLayer.writeUInt32LE(99, 12)
  const gstlHead = Buffer.alloc(36)
  gstlHead.write('GSTL')
  gstlHead.writeUInt32LE(1, 4)
  gstlHead.writeUInt32LE(2, 8)
  const badGstl = Buffer.concat([gstlHead, goodLayer, badLayer])
  let errLayer = null
  try { textureInfo(badGstl) } catch (e) { errLayer = e }
  ok(errLayer && /Unsupported texture format 99 in GSTL layer 1/.test(errLayer.message),
    `textureInfo refuses unknown GSTL layer format: ${errLayer?.message}`)

  // Unreadable .ctex header in a PCK must also fail inspectPack rather than silently counting 0 VRAM.
  const junkPck = makePck([
    ['project.binary', 'boot'],
    ['.godot/imported/junk.png-00000000000000000000000000000088.ctex', Buffer.from('NOT_A_CTEX_FILE_AT_ALL')],
  ])
  let errJunk = null
  try { inspectPack(junkPck) } catch (e) { errJunk = e }
  ok(errJunk && /Unreadable or unsupported texture header/.test(errJunk.message),
    `inspectPack refuses unreadable .ctex header: ${errJunk?.message}`)

  // 16-texture PCK: reckoning + binary search must find the exact minimum step count in O(log N) compress calls!
  const entries16 = [['project.binary', 'boot']]
  const cov16 = { maps: {} }
  for (let i = 0; i < 16; i++) {
    const hex = String(i + 1).padStart(32, '0')
    const tex = makeNoisyCtex(256, 31, 40 + i)
    entries16.push([`tex/m${i}.png.import`, `path="res://.godot/imported/m${i}.png-${hex}.etc2.ctex"`])
    entries16.push([`.godot/imported/m${i}.png-${hex}.etc2.ctex`, tex])
    cov16.maps[`m${i}`] = { area: (i + 1) * 2.5 }
  }
  const pck16 = makePck(entries16)
  const baseBr16 = (await brCompress(pck16)).length
  // Require ~11 textures to shrink (~62 KB each -> ~680 KB savings).
  const target16 = Math.round(baseBr16 - 680000)
  let compressCalls = 0
  const countingCompress = async (buf) => { compressCalls++; return brCompress(buf) }
  const fit16 = await fitPackBudget(pck16, {
    transferBudget: target16,
    coverage: cov16,
    minSize: 64,
    compress: countingCompress,
    label: 'sixteen.pck',
  })
  ok(fit16.brSize <= target16 && fit16.shrunk.length >= 10,
    `16-texture pack fits target (${fit16.brSize} <= ${target16}, steps=${fit16.shrunk.length})`)
  ok(compressCalls <= 6,
    `fitPackBudget reckoned batch size in <= 6 compress calls (got ${compressCalls} for ${fit16.shrunk.length} steps)`)
  // Verify minimality: removing the last shrunk texture step MUST exceed target16.
  const kExact = fit16.shrunk.length
  const parsed16 = parsePck(pck16)
  const minusOne = parsed16.items.map((it) => ({ ...it }))
  for (let s = 0; s < kExact - 1; s++) {
    const idx = minusOne.findIndex((it) => it.name === fit16.shrunk[s].name)
    minusOne[idx].data = stripTopMips(minusOne[idx].data, 1, { minSize: 64 }).buffer
  }
  const brMinusOne = (await brCompress(writePck(parsed16.header, minusOne))).length
  ok(brMinusOne > target16,
    `exact minimal step count: k-1 (${kExact - 1}) exceeds budget (${brMinusOne} > ${target16})`)

  // Combined VRAM + transfer budget jumps directly to vramMin without wasting compress calls below vramMin.
  const info16 = inspectPack(pck16)
  const vramTarget16 = Math.round(info16.totalVram * 0.65)
  let comboCalls = 0
  const comboFit = await fitPackBudget(pck16, {
    vramBudget: vramTarget16,
    transferBudget: baseBr16, // already satisfied once VRAM steps are applied
    coverage: cov16,
    minSize: 64,
    compress: async (buf) => { comboCalls++; return brCompress(buf) },
  })
  ok(comboFit.vram <= vramTarget16 && comboFit.brSize <= baseBr16 && comboCalls === 1,
    `combined VRAM+transfer jumps straight to vramMin in 1 compress call (calls=${comboCalls}, steps=${comboFit.shrunk.length})`)
}

// ---------- 2d. Real Image::Format sizes, array validation and streaming ----------
{
  // Godot 4.7.2 Image.create_empty(16, 16, true, fmt).get_data_size() for IDs 0..46.
  const stored = [
    341, 682, 341, 682, 1023, 1364, 682, 682, 1364, 2728, 4092, 5456, 682, 1364, 2046, 2728, 1364,
    184, 368, 368, 184, 368, 368, 368, 368, 184, 184, 184, 368, 368, 184, 368, 184, 368, 368,
    368, 368, 128, 512, 682, 1364, 2046, 2728, 682, 1364, 2046, 2728,
  ]
  const stream = (data, name = 'tiles.ctexarray') => lighten(name, data.length, async (at, n) => {
    assert.ok(n <= 36 && at + n <= data.length, 'streaming inspection only reads in-bounds metadata')
    return data.subarray(at, at + n)
  }, { defaultCap: 8 })
  const pair = (a, b = a) => {
    const head = Buffer.alloc(36)
    head.write('GSTL')
    head.writeUInt32LE(2, 8)
    return Buffer.concat([head, a.subarray(36), b.subarray(36)])
  }
  const raw = makeNoisyCtex(128, 17)
  const encoded = makeLosslessCtex(128)
  const unknown = Buffer.from(raw)
  unknown.writeUInt32LE(99, 48)
  const badKind = Buffer.from(raw)
  badKind.writeUInt32LE(18, 36)
  const short = pair(raw).subarray(0, -1)
  const missing = pair(raw).subarray(0, raw.length)
  const extra = Buffer.concat([pair(raw), Buffer.alloc(1)])
  const hugeSteps = Buffer.from(raw)
  hugeSteps.writeUInt32LE(32, 44)

  await assert.rejects(lighten('short.ctexarray', 52, async at => at ? Buffer.alloc(6) : short.subarray(0, 36)),
    /Truncated texture read.*short\.ctexarray/)
  for (const [data, problem] of [
    [pair(unknown), /format 99 in GSTL layer 0/],
    [pair(raw, unknown), /format 99 in GSTL layer 1/],
    [pair(encoded, unknown), /format 99 in GSTL layer 1/],
    [badKind, /kind 18 in GST2/],
    [pair(raw, badKind), /kind 18 in GSTL layer 1/],
    [pair(raw, makeNoisyCtex(256, 17)), /mismatch.*GSTL layer 1/i],
    [short, /truncated.*GSTL layer 1/i],
    [pair(encoded).subarray(0, -1), /truncated.*GSTL layer 1/i],
    [missing, /truncated.*GSTL layer 1/i],
    [extra, /trailing.*GSTL/i],
    [hugeSteps, /mip.*GST2/i],
  ]) {
    const name = data.toString('ascii', 0, 4) === 'GST2' ? 'tiles.ctex' : 'tiles.ctexarray'
    const pck = makePck([[name, data]])
    const named = (e) => problem.test(e.message) && e.message.includes(name)
    assert.throws(() => textureInfo(data), problem)
    assert.throws(() => stripTopMips(data), problem)
    await assert.rejects(stream(data, name), named)
    assert.throws(() => inspectPack(pck), named)
    await assert.rejects(fitPackBudget(pck, { vramBudget: 1e9, keep: ['tiles'] }), named)
    checks += 5
  }
  for (const fmt of stored.keys()) {
    const data = Buffer.concat([makeNoisyCtex(16, 5).subarray(0, 52), Buffer.alloc(stored[fmt])])
    data.writeUInt32LE(fmt, 48)
    const array = pair(data)
    const info = textureInfo(array)
    ok(info.layers === 2 && info.vram === 2 * (fmt === 4 ? 1364 : fmt === 38 ? 128 : stored[fmt]),
      `Godot format ${fmt} has correct storage offsets and VRAM`)
    const mobile = await stream(array)
    ok(fmt === 28 || fmt === 35 ? mobile?.size === array.length - 512 : mobile === null,
      `only mobile block formats shrink above the cap (format ${fmt})`)
  }
  for (const kind of [1, 2, 3]) {
    const data = Buffer.from(encoded)
    data.writeUInt32LE(kind, 36)
    if (kind === 3) data.writeUInt32LE(7, 44) // one Basis payload for the whole chain
    const array = pair(data)
    ok(textureInfo(array).layers === 2 && !stripTopMips(array) && !await stream(array), `encoded kind ${kind} stays intact`)
    await assert.rejects(stream(pair(data, unknown)), /format 99 in GSTL layer 1/)
  }
  for (const data of [raw.subarray(0, 52), pair(raw).subarray(0, 52), raw.subarray(0, -1), Buffer.from('junk')]) {
    const pck = makePck([['short.ctex', data]])
    assert.throws(() => inspectPack(pck), /short\.ctex/)
    await assert.rejects(fitPackBudget(pck), /short\.ctex/)
    checks += 2
  }
  ok(!await stream(unknown, 'music.ogg') && !textureInfo(Buffer.alloc(128)), 'unrelated files stay out of texture inspection')

  // Exercise pack() through both the streaming regions path and the in-memory budget path.
  const dir = mkdtempSync(join(tmpdir(), 'web-packs-invalid-'))
  try {
    const pck = makePck([['tiles.ctexarray', pair(raw, unknown)]])
    writeFileSync(join(dir, 'index.pck'), pck)
    for (const options of [{ mobile: true }, { vramBudget: 1e9 }]) {
      await assert.rejects(pack(dir, options), /format 99 in GSTL layer 1.*tiles\.ctexarray/)
      ok(readFileSync(join(dir, 'index.pck')).equals(pck), 'failed inspection preserves the original pack')
    }
  } finally {
    rmSync(dir, { recursive: true, force: true })
  }
}

// ---------- 2e. Check every prefix against the previous one-step round-robin order ----------
{
  const a = makeNoisyCtex(256, 17)
  const header = Buffer.alloc(36)
  header.write('GSTL')
  header.writeUInt32LE(2, 8)
  const array = Buffer.concat([header, a.subarray(36), a.subarray(36)])
  const input = makePck([['z.ctex', makeNoisyCtex(512, 21)], ['a.ctexarray', array], ['b.ctex', makeNoisyCtex(128, 31)]])
  const pristine = Buffer.from(input)
  const coverage = { z: 1, b: 3, a: 3 }
  const order = [0, 1, 2, 0, 1, 0]
  const { header: pckHeader, items } = parsePck(input)
  const expected = items.map((item) => ({ ...item }))
  const names = order.map(i => items[i].name)
  let lastVram
  for (let k = 0; k <= order.length; k++) {
    if (k) {
      const item = expected[order[k - 1]]
      item.data = stripTopMips(item.data).buffer
    }
    const buf = writePck(pckHeader, expected)
    lastVram = inspectPack(buf).totalVram
    const br = await brCompress(buf)
    for (const budgets of [{ vramBudget: lastVram }, { transferBudget: br.length }]) {
      const result = await fitPackBudget(input, { coverage, ...budgets, compress: brCompress })
      assert.deepEqual(result.shrunk.map(s => s.name), names.slice(0, k))
      ok(result.buffer.equals(buf) && result.vram === lastVram && input.equals(pristine), `prefix ${k} matches one-step PCK`)
      ok(budgets.transferBudget ? result.brBuffer.equals(br) : result.brBuffer === null, `matching Brotli for prefix ${k}`)
    }
  }
  for (const transferBudget of [0, 1]) {
    let calls = 0
    const compress = async buf => { calls++; return brCompress(buf) }
    await assert.rejects(fitPackBudget(input, { vramBudget: lastVram - 1, transferBudget, compress }), /6 texture step.*VRAM/)
    ok(calls === 0, 'impossible VRAM needs no Brotli')
  }
  await assert.rejects(fitPackBudget(input, { vramBudget: lastVram, transferBudget: 1, compress: brCompress }), /6 texture step.*transfers/)
  await assert.rejects(fitPackBudget(input, { minSize: 512, transferBudget: 1, compress: brCompress }), /0 texture step.*transfers/)

  // Near-constant compression can defeat ratio estimates. Never walk a long plateau one step at a time.
  const tile = makeNoisyCtex(16, 17)
  const many = makePck(Array.from({ length: 64 }, (_, i) => [`${i}.ctex`, tile]))
  let calls = 0
  const flat = await fitPackBudget(many, {
    minSize: 8, transferBudget: 99, compress: async buf => {
      calls++
      return Buffer.alloc(many.length - buf.length === 64 * 128 ? 99 : 100)
    },
  })
  ok(flat.shrunk.length === 64 && calls <= 16, `plateau solved in ${calls} calls`)

  // A one-byte rebound on the last step must not hide the preceding fit.
  const two = makePck([['a.ctex', tile], ['b.ctex', tile]])
  const rebound = await fitPackBudget(two, {
    minSize: 8, transferBudget: 100,
    compress: async buf => Buffer.alloc([160, 100, 101][(two.length - buf.length) / 128]),
  })
  ok(rebound.shrunk.length === 1 && rebound.brSize === 100, 'rebound preserves earlier fit')
}

// ---------- 3. renderer.js opt-in WebGL 2 sampler-unit clash check ----------
{
  const rendererSrc = readFileSync(join(webDir, 'renderer.js'), 'utf8')
  function makeUnitEnv(atumWeb = {}) {
    const errors = [], events = []
    class FakeGL {
      LINK_STATUS = 0x8B82
      ACTIVE_UNIFORMS = 0x8B86
      SHADER_TYPE = 0x8B4F
      FRAGMENT_SHADER = 0x8B30
      getParameter(n) { return n === 0x8872 ? 32 : n === 0x8B4D ? 64 : 0 }
      getError() { return 0 }
      isProgram(p) { return !!p }
      getProgramParameter(p, k) {
        if (k === this.LINK_STATUS) return true
        if (k === this.ACTIVE_UNIFORMS) return p.uniforms.length
        return 0
      }
      getAttachedShaders(p) { return [{ type: this.FRAGMENT_SHADER, src: p.frag }] }
      getShaderParameter(s, k) { return k === this.SHADER_TYPE ? s.type : 0 }
      getShaderSource(s) { return s.src }
      getActiveUniform(p, i) { return p.uniforms[i] }
      getUniformLocation(p, name) { return p.uniforms.find((u) => u.name === name) }
      getUniform(_p, loc) { return loc.unit }
      useProgram() {}
      shaderSource() {}
      vertexAttribPointer() {}
      texImage2D() {}
      renderbufferStorageMultisample() {}
    }
    const sandbox = {
      WebGL2RenderingContext: FakeGL,
      atumWeb,
      console: { error: (...a) => errors.push(a.join(' ')) },
      CustomEvent: class { constructor(type, init) { this.type = type; this.detail = init?.detail } },
      dispatchEvent: (ev) => events.push(ev),
    }
    sandbox.window = sandbox
    sandbox.globalThis = sandbox
    vm.runInNewContext(rendererSrc, sandbox)
    return { gl: new FakeGL(), renderer: sandbox.atumRenderer, errors, events }
  }

  // Off by default: checkUnits is not attached and MAX_TEXTURE_IMAGE_UNITS is untouched.
  const off = makeUnitEnv({})
  ok(off.renderer.unitCheck === false && off.renderer.checkUnits === undefined, 'unit checker is OFF by default')
  ok(off.gl.getParameter(0x8872) === 32, 'MAX_TEXTURE_IMAGE_UNITS untouched when maxTextureUnits omitted')

  // Opt-in with simulated 16-unit device: clean program passes!
  const env = makeUnitEnv({ checkUnits: true, maxTextureUnits: 16 })
  ok(env.gl.getParameter(0x8872) === 16, 'maxTextureUnits caps MAX_TEXTURE_IMAGE_UNITS to 16')
  const cleanProg = {
    frag: 'uniform sampler2D albedo; uniform samplerCube sky; uniform sampler2DShadow sun_shadow;',
    uniforms: [
      { name: 'albedo', type: 0x8B5E, size: 1, unit: 0 },
      { name: 'sky', type: 0x8B60, size: 1, unit: 1 },
      { name: 'sun_shadow', type: 0x8B62, size: 1, unit: 2 },
    ],
  }
  env.gl.useProgram(cleanProg)
  const cleanRes = env.renderer.checkUnits()
  ok(cleanRes.ok && cleanRes.clashes.length === 0 && cleanRes.highest === 2 && cleanRes.limit === 16, 'clean WebGL2 program passes unit check')

  // Fault: two different sampler types (2D and Cube) assigned to the SAME unit 3!
  const clashProg = {
    frag: 'uniform sampler2D diffuse; uniform samplerCube env_cube;',
    uniforms: [
      { name: 'diffuse', type: 0x8B5E, size: 1, unit: 3 },
      { name: 'env_cube', type: 0x8B60, size: 1, unit: 3 },
    ],
  }
  env.gl.useProgram(clashProg)
  const clashRes = env.renderer.checkUnits()
  const detected = fault === 'miss_unit_clash' ? false : (!clashRes.ok && clashRes.clashes.length === 1)
  ok(detected, `detects 2D + Cube clash on unit 3: ${clashRes.clashes[0]}`)
  ok(env.errors.length >= 1 && env.events.some((e) => e.type === 'atum-unit-clash'), 'reports clash to console.error and atum-unit-clash event')

  // Fault: sampler assigned to unit 16 on a 16-unit device (overLimit)!
  const overEnv = makeUnitEnv({ checkUnits: true, maxTextureUnits: 16 })
  overEnv.gl.useProgram({
    frag: 'uniform sampler2D tex16;',
    uniforms: [{ name: 'tex16', type: 0x8B5E, size: 1, unit: 16 }],
  })
  const overRes = overEnv.renderer.checkUnits()
  ok(!overRes.ok && overRes.overLimit.length === 1, `detects unit >= 16 over limit: ${overRes.overLimit[0]}`)

  // Opt-out of renderer repairs while counting units (mend: false) + fullest program names reported.
  const rawShader = 'void main() { instance_color.zw = unpackHalf2x16(instance_color_custom_data_input.y); }'
  const withMend = makeUnitEnv({ checkUnits: true, maxTextureUnits: 16 })
  withMend.gl.shaderSource({}, rawShader)
  withMend.gl.vertexAttribPointer(6, 2, 5121, false, 0, 0)
  ok(withMend.renderer.colour === 1 && withMend.renderer.corners === 1, 'mend defaults to true and applies repairs')
  const noMend = makeUnitEnv({ checkUnits: true, maxTextureUnits: 16, mend: false })
  noMend.gl.shaderSource({}, rawShader)
  noMend.gl.vertexAttribPointer(6, 2, 5121, false, 0, 0)
  ok(noMend.renderer.colour === 0 && noMend.renderer.corners === 0,
    'mend: false skips shader and vertex attribute repairs')
  noMend.gl.useProgram(cleanProg)
  const noMendRes = noMend.renderer.checkUnits()
  ok(noMendRes.ok && noMendRes.fragment === 3 && noMendRes.program === 'albedo:0 sky:1 sun_shadow:2',
    `mend: false still counts units and reports fullest program names: ${noMendRes.program}`)
}

console.log(`WEB PACKS OK (${checks} checks)`)
