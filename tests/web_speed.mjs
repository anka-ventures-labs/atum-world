// tools/play/web: packs that are not held twice, what stands behind a wall, and what each kind of drawing costs, on a file system, a town and a graphics card made of words.
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { runInNewContext } from 'node:vm'
import { own, owned } from '../tools/play/web/own.mjs'

const read = (name) => readFileSync(new URL('../tools/play/web/' + name, import.meta.url), 'utf8')
{
  const godot = 'FS.writeFile(path,new Uint8Array(buffer))'
  const files = {}, kept = []
  const FS = {
    // As Emscripten does it: a copy, unless the bytes may be taken.
    writeFile(path, bytes, how) { files[path] = { contents: how?.canOwn ? bytes : bytes.slice(), usedBytes: bytes.length }; kept.push(how?.canOwn ?? false) },
    analyzePath: (path) => ({ object: files[path] ?? null }), unlink(path) { delete files[path] },
  }
  const heap = new Uint8Array(32)
  const make = (js) => new Function('FS', 'HEAPU8', 'path', 'buffer', js).bind(null, FS, heap)
  const write = make(own(godot, ['index.pck', 'boot.pck'], /^\/tmp\/town-\w+\.pck$/))
  const pack = new ArrayBuffer(16)
  make(godot)('boot.pck', pack)
  assert.notEqual(files['boot.pck'].contents.buffer, pack, 'as Godot has it, a pack is copied')
  write('boot.pck', pack)
  assert.equal(files['boot.pck'].contents.buffer, pack, 'a pack is held twice')
  const whole = new Uint8Array(16)
  write('index.pck', whole)
  assert.equal(files['index.pck'].contents, whole)
  // What somebody else may still write into is copied: a save, a part of a buffer, the engine's own memory.
  for (const [path, bytes] of [['user/save', pack], ['index.pck', whole.subarray(1)], ['index.pck', heap], ['index.pck', heap.buffer]]) {
    write(path, bytes)
    assert.notEqual(files[path].contents.buffer, bytes.buffer ?? bytes, path)
  }
  const town = new ArrayBuffer(16)
  write('/tmp/town-north.pck', town)
  assert.equal(files['/tmp/town-north.pck'].contents.buffer, town)
  write('/tmp/town-north.pck', null)
  assert.ok(!files['/tmp/town-north.pck'] && town.byteLength === 0, 'the memory of a pack that is done stays')
  write('/tmp/town-north.pck', null)
  // Somebody who still has the file open reads nothing, and not memory that is gone.
  write('/tmp/town-south.pck', new ArrayBuffer(16))
  const open = files['/tmp/town-south.pck']
  write('/tmp/town-south.pck', null)
  assert.deepEqual([open.contents, open.usedBytes], [null, 0])
  // Any other path does with null what Godot does: the file is emptied, and stays.
  write('user/save', null)
  assert.equal(files['user/save'].contents.length, 0)
  // A disk-backed shelf object (shelf.js) mounts through atumMount instead of writing bytes into MEMFS.
  let mounted = null
  write('index.pck', { atumMount(fsArg, p) { mounted = [fsArg === FS, p] } })
  assert.deepEqual(mounted, [true, 'index.pck'])
  assert.equal(own(own(godot, ['a']), ['a']), own(godot, ['a']), 'turned twice')
  assert.equal(own(own(`before;${godot};after`, ['a']), ['b'], /x/), own(`before;${godot};after`, ['b'], /x/), 'other files did not count')
  assert.ok(owned(own(godot, ['a'])) && !owned(godot))
  assert.throws(() => own('another engine', ['a']), /exactly once/)
  assert.throws(() => own(godot + godot, ['a']), /exactly once/)
}
{
  const window = {}
  runInNewContext(read('horizon.js'), { window })
  const create = (walls, boxes) => window.atumHorizon.create(JSON.stringify([walls.flat(), boxes.flat()]))
  const wall = [0, 0, 10, 5, 6, .5], house = [-2, -.1, 26, 2, 6.5, 29]
  const town = create([wall], [house,
    [-1, 0, 4, 1, 3, 6], [-1, 0, 9, 1, 4, 15], [-1, 0, 26, 1, 15, 29], [10, 0, 26, 20, 4, 29], [-1, -8, 26, 1, 3, 29]])
  // Only the house: not what stands on this side, goes through the wall, looks over it, stands beside it or reaches below it.
  assert.equal(town.update(0, 2, 0, true), '-1')
  assert.equal(town.update(0, 2, 0, true), '')
  assert.equal(town.update(0, 7, 0, true), '1')
  assert.equal(town.update(0, 2, 0, true), '-1')
  assert.equal(town.update(0, 2, 0, false), '1')
  // Turning on the spot uses what is known of the place, and still says the same as a fresh look.
  const turn = create([wall], [house, [-1, 0, 4, 1, 3, 6], [10, 0, 26, 20, 4, 29]])
  assert.equal(turn.update(0, 2, 0, true, '[-1,0,0,-5]'), '-1,-2')
  assert.equal(turn.update(0, 2, 0, true, '[1,0,0,-5]'), '-3')
  assert.equal(turn.update(0, 2, 0, true, ''), '2,3')
  assert.equal(create([[-3, 0, 10, 2.999, 6, .1], [3, 0, 10, 2.999, 6, .1]], [house]).update(0, 2, 0, true), '', 'a slit narrower than a step stays open')
  // Every box that it hides in a made-up town, against rays that know nothing of it.
  let state = 123
  const next = () => (state = Math.imul(state, 1664525) + 1013904223 >>> 0) / 4294967296
  const walls = Array.from({ length: 60 }, () => [next() * 110 - 55, -1, next() * 110 - 55, next() * 8, next() * 8 + 1, next() * 8])
  const boxes = Array.from({ length: 300 }, () => { const x = next() * 260 - 130, z = next() * 260 - 130; return [x, 0, z, x + next() * 12, 1 + next() * 12, z + next() * 12] })
  const grid = create(walls, boxes), hidden = new Set()
  let rays = 0
  for (let step = 0; step < 32; step++) {
    const x = next() * 70 - 35, y = 1 + next() * 5, z = next() * 70 - 35
    for (const id of grid.update(x, y, z, true).split(',').filter(Boolean).map(Number)) id < 0 ? hidden.add(-id - 1) : hidden.delete(id - 1)
    for (const index of hidden) for (let point = 0; point < 9; point++) {
      const b = boxes[index], [dx, dy, dz] = [x, y, z].map((eye, k) => (point === 8 ? (b[k] + b[k + 3]) / 2 : b[point & 1 << k ? k + 3 : k]) - eye)
      assert.ok(walls.some(([cx, low, cz, w, high, d]) => {
        const t = (cx - x) / dx, u = (cz - z) / dz
        return (t > 0 && t < 1 && Math.abs(z + dz * t - cz) < d && y + dy * t > low && y + dy * t < high) || (u > 0 && u < 1 && Math.abs(x + dx * u - cx) < w && y + dy * u > low && y + dy * u < high)
      }), 'something in plain sight was hidden')
      rays++
    }
  }
  assert.ok(rays > 1000)
  // Veil visibility.test.mjs edge cases: camera crossing wall, cube seams, frustum batch visibility, and phone 256-bin mode.
  assert.equal(town.update(0, 2, 0, true), '-1')
  assert.equal(town.update(0, 2, 20, true), '1,-2')
  for (const sign of [-1, 1]) {
    const edge = [sign * 10, 0, sign * 10, 3, 6, 3]
    const a = sign * 27, b = sign * 28
    const corner = [Math.min(a, b), 0, Math.min(a, b), Math.max(a, b), 5, Math.max(a, b)]
    assert.equal(create([edge], [corner]).update(0, 2, 0, true), '-1')
    assert.equal(create([[...edge.slice(0, 5), .01]], [corner]).update(0, 2, 0, true), '')
  }
  const row = create([], [[-3, 0, 10, -2, 2, 11], [2, 0, 10, 3, 2, 11], [-1, 0, 10, 1, 2, 11]])
  assert.equal(row.update(0, 2, 0, true, '[1,0,0,0]'), '-2')
  assert.equal(row.update(0, 2, 0, true, '[-1,0,0,0]'), '-1,2')
  assert.equal(row.update(0, 2, 0, false), '1')
  // Desktop defaults to 512 bins; phone mode (window.atumMobile or { mobile: true }) uses 256 bins and Float32Array while staying conservative.
  assert.equal(town.width, 512)
  const mobWin = { atumMobile: true }
  runInNewContext(read('horizon.js'), { window: mobWin })
  const mobGrid = mobWin.atumHorizon.create(JSON.stringify([walls.flat(), boxes.flat()]))
  assert.equal(mobGrid.width, 256)
  const optGrid = window.atumHorizon.create(JSON.stringify([[wall].flat(), [house].flat()]), { mobile: true })
  assert.equal(optGrid.width, 256)
  assert.equal(optGrid.update(0, 2, 0, true), '-1')
  // Check conservative oracle in 256-bin phone mode too.
  const mobHidden = new Set()
  let mobRays = 0
  state = 456
  for (let step = 0; step < 24; step++) {
    const x = next() * 70 - 35, y = 1 + next() * 5, z = next() * 70 - 35
    for (const id of mobGrid.update(x, y, z, true).split(',').filter(Boolean).map(Number)) id < 0 ? mobHidden.add(-id - 1) : mobHidden.delete(id - 1)
    for (const index of mobHidden) for (let point = 0; point < 9; point++) {
      const b = boxes[index], [dx, dy, dz] = [x, y, z].map((eye, k) => (point === 8 ? (b[k] + b[k + 3]) / 2 : b[point & 1 << k ? k + 3 : k]) - eye)
      assert.ok(walls.some(([cx, low, cz, w, high, d]) => {
        const t = (cx - x) / dx, u = (cz - z) / dz
        return (t > 0 && t < 1 && Math.abs(z + dz * t - cz) < d && y + dy * t > low && y + dy * t < high) || (u > 0 && u < 1 && Math.abs(x + dx * u - cx) < w && y + dy * u > low && y + dy * u < high)
      }), 'phone 256-bin mode hid something in plain sight')
      mobRays++
    }
  }
  assert.ok(mobRays > 500)
}
{
  // A card whose frames take as long as what is drawn: shapes 4 ms, bones 1, sun 2, the picture 7.
  let now = 0, due = []
  const cost = { shape: 4, skin: 1, sun: 2, main: 7 }
  let busy = 0, asked = []
  class Card {
    canvas = { width: 1280, height: 720 }
    FRAGMENT_SHADER = 1; DRAW_FRAMEBUFFER = 2; READ_FRAMEBUFFER = 3; COLOR_ATTACHMENT0 = 4; FRAMEBUFFER_ATTACHMENT_OBJECT_TYPE = 5; NONE = 0; TRIANGLES = 4; TRIANGLE_STRIP = 5; TRIANGLE_FAN = 6; DEPTH_TEST = 7
    getShaderSource(s) { return s }
    getFramebufferAttachmentParameter() { return this.now.flat ? 0 : 1 }
    bindFramebuffer(to, f) { if (to !== 3) this.now = f }
    viewport() {} enable() {} disable() {} useProgram() {} attachShader() {} beginTransformFeedback() {} endTransformFeedback() {}
    drawElements() { busy += cost[asked] ?? 0 } drawArrays() { busy += cost[asked] ?? 0 } drawElementsInstanced() { busy += cost[asked] ?? 0 } drawArraysInstanced() { busy += cost[asked] ?? 0 }
  }
  const timers = []
  const window = { requestAnimationFrame: (then) => due.push(then) }
  const box = { window, WebGL2RenderingContext: Card, structuredClone, setTimeout: (then, ms) => timers.push([now + ms, then]), Promise, Object, Math, WeakMap }
  runInNewContext(read('probe.js'), box)
  const gl = new Card(), shaped = { id: 1 }, boned = { id: 2 }, sun = { flat: true }, view = {}
  gl.attachShader(shaped, '#define USE_BLEND_SHAPES\n')
  gl.attachShader(boned, '#define USE_SKELETON\n')
  // With the 3D picture smaller than the page, and then as large, where only the depth test tells it from the interface in the same buffer.
  let scale = [1088, 612]
  const game = () => {
    window.requestAnimationFrame(game)
    gl.beginTransformFeedback(4)
    asked = 'shape'; gl.useProgram(shaped); gl.drawArrays(0, 0, 30)
    asked = 'skin'; gl.useProgram(boned); gl.drawArrays(0, 0, 30)
    gl.endTransformFeedback()
    asked = 'sun'; gl.enable(7); gl.bindFramebuffer(2, sun); gl.viewport(0, 0, 2048, 2048); gl.drawElements(4, 300, 0, 0)
    asked = 'main'; gl.bindFramebuffer(2, view); gl.viewport(0, 0, ...scale); gl.drawElementsInstanced(4, 30, 0, 0, 5); asked = ''; gl.drawElements(5, 12, 0, 0)
    gl.disable(7); if (scale[0] === 1280) gl.drawElementsInstanced(4, 6, 0, 0, 2); gl.bindFramebuffer(2, null); gl.viewport(0, 0, 1280, 720); gl.drawArrays(4, 0, 3); gl.drawElementsInstanced(4, 6, 0, 0, 9)
  }
  window.requestAnimationFrame(game)
  let done = null
  const run = async (work) => {
    done = null
    work.then((v) => { done = [v] }, (e) => { done = [e] })
    for (let i = 0; i < 20000 && !done; i++) {
      const all = due
      due = []
      busy = 0
      for (const then of all) then(now)
      now += 1 + busy
      for (let k = timers.length - 1; k >= 0; k--) if (timers[k][0] <= now) timers.splice(k, 1)[0][1]()
      await null; await null; await null
    }
    return done?.[0]
  }
  const list = async () => Array.from(await run(window.atumProbe.frame()), ([k, size, , triangles]) => `${k} ${size} ${triangles}`).slice(2)
  const bones = ['shape', 'skin']
  const small = ['sun 2048x2048 100', 'main 1088x612 50', 'main 1088x612 10', 'post 1280x720 1', 'ui 1280x720 18']
  await run(window.atumProbe.frame())
  assert.deepEqual(await list(), small, 'the second frame is sorted already')
  await run(new Promise((then) => box.setTimeout(then, 1000)))
  assert.deepEqual(await list(), small)
  const frame = await run(window.atumProbe.frame())
  assert.deepEqual(Array.from(frame.slice(0, 2), ([k, , , triangles]) => [k, triangles]), bones.map((k) => [k, 0]), 'points are no triangles')
  // Another picture in the page does not disturb.
  const other = new Card()
  other.viewport(0, 0, 9, 9); other.disable(7); other.drawArrays(4, 0, 3)
  const said = await run(window.atumProbe.compare(['shape', 'skin', 'sun', 'main'], { seconds: 0.5, rounds: 3 }))
  assert.equal(said.frame.median, 15)
  assert.deepEqual(['shape', 'skin', 'sun', 'main'].map((k) => said.saves[k].median), [4, 5, 2, 7])
  assert.deepEqual([said.saves.main.n, said.saves.main.draws, said.saves.sun.triangles, window.atumProbe.without], [3, 2, 100, ''])
  scale = [1280, 720]
  await run(new Promise((then) => box.setTimeout(then, 1000)))
  assert.deepEqual(await list(), ['sun 2048x2048 100', 'main 1280x720 50', 'main 1280x720 10', 'ui 1280x720 4', 'post 1280x720 1', 'ui 1280x720 18'])
  assert.equal((await run(window.atumProbe.compare(['main'], { seconds: 0.5, rounds: 3 }))).saves.main.median, 7)
}
console.log('PASS packs held once, what stands behind a wall, and the cost of each kind of drawing')
