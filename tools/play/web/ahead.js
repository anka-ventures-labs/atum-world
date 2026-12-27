// Shaders made ahead. Godot makes each one when something is first drawn with it, and waits: in a browser that is half a minute without any movement at the start, and a second here and
// there on the road. This makes all of them while the files are still travelling, many at a time as KHR_parallel_shader_compile lets it, and hands each one over when Godot asks for it.
//
// Which ones, only a run of the game can tell. `atumAhead.list()` in the console gives the list of all that were made so far; laid beside the page as programs.json it is what the next visit
// makes ahead. A shader that is missing from the list, or has changed since, is made the old way and counted in `atumAhead.missed`. This goes before renderer.js, so that the list holds what
// the graphics card really gets.
//
// The game cannot begin without those that it needs at once: `atumAhead.ready` waits for them alone. The others are made while somebody plays. To tell them apart, call `atumAhead.seen()` in the
// run that makes the list, as soon as the first picture is there.
(() => {
  const gl = WebGL2RenderingContext.prototype
  const { attachShader, compileShader, createProgram, createShader, deleteProgram, deleteShader, detachShader, getExtension, getProgramParameter, getShaderInfoLog, getShaderParameter, linkProgram, shaderSource, transformFeedbackVaryings } = gl
  const open = HTMLCanvasElement.prototype.getContext
  const TOGETHER = 24, LATER = 10

  const lines = [], line = new Map(), shaders = [], known = new Map(), programs = [], listed = new Map(), asked = new Map(), early = new Set(), extensions = new Set()
  let given = null, watching = true
  // What is ready, for the one picture (context) it was made in, and the shaders that are known to be sound there. Both are empty again if the graphics card forgets everything.
  const made = new Map(), sound = new Set()
  let home = null
  const told = window.atumAhead = { all: 0, done: 0, taken: 0, missed: 0, list, begin, seen: () => { watching = false }, ready: Promise.resolve() }

  const mark = (text) => {
    let a = 0xdeadbeef, b = 0x41c6ce57
    for (let i = 0; i < text.length; i++) { const c = text.charCodeAt(i); a = Math.imul(a ^ c, 2654435761); b = Math.imul(b ^ c, 1597334677) }
    return `${(a >>> 0).toString(36)}${(b >>> 0).toString(36)}${text.length.toString(36)}`
  }
  // A shader is thousands of lines of which all but some are in every other: only where each stretch of known lines begins and how long it is.
  const write = (text) => {
    const runs = []
    for (const one of text.split('\n')) {
      let at = line.get(one)
      if (at === undefined) { at = lines.push(one) - 1; line.set(one, at) }
      if (runs.length && runs.at(-2) + runs.at(-1) === at) runs[runs.length - 1]++
      else runs.push(at, 1)
    }
    return runs
  }
  const read = (runs) => { const out = []; for (let i = 0; i < runs.length; i += 2) for (let k = 0; k < runs[i + 1]; k++) out.push(lines[runs[i] + k]); return out.join('\n') }
  const note = (kind, key, text) => {
    let at = known.get(key)
    if (at === undefined) { at = shaders.push([kind, write(text)]) - 1; known.set(key, at) }
    return at
  }
  const keep = (key, row) => { if (listed.has(key)) listed.get(key).push(row); else listed.set(key, [row]) }
  const named = (vertex, fragment, varyings, mode) => `${vertex} ${fragment} ${varyings?.length ? `${varyings} ${mode}` : ''}`
  const nameOf = (program) => {
    const [vertex, fragment] = [35633, 35632].map((kind) => program.parts?.find((s) => s.kind === kind)?.key)
    return named(vertex, fragment, program.varyings, program.mode)
  }

  function list() {
    const rows = [...programs.filter((row) => early.has(row)), ...programs.filter((row) => !early.has(row))]
    return JSON.stringify({ context: given, extensions: [...extensions], first: early.size, lines, shaders, programs: rows })
  }

  // Everything on the list, in the picture that the game will draw into. Takes the list, answers when all is made.
  function begin(canvas, text) {
    const plan = JSON.parse(text)
    const on = open.call(canvas, 'webgl2', { ...plan.context, powerPreference: 'high-performance' })
    if (!on) return
    for (const name of plan.extensions) getExtension.call(on, name)
    const side = getExtension.call(on, 'KHR_parallel_shader_compile')
    for (const [i, one] of plan.lines.entries()) { lines.push(one); line.set(one, i) }
    const keys = plan.shaders.map(() => null), live = new Map(), uses = new Map()
    for (const [v, f] of plan.programs) for (const i of [v, f]) uses.set(i, (uses.get(i) ?? 0) + 1)
    const shader = (i) => {
      if (live.has(i)) return live.get(i)
      const [kind, runs] = plan.shaders[i], words = read(runs), it = createShader.call(on, kind)
      keys[i] = mark(words)
      shaderSource.call(on, it, words)
      compileShader.call(on, it)
      live.set(i, it)
      return it
    }
    plan.shaders.forEach(([kind, runs]) => shaders.push([kind, runs]))
    told.all = plan.first ?? plan.programs.length
    for (const row of plan.programs.slice(0, plan.first ?? 0)) early.add(row)
    given ??= plan.context
    const waiting = [...plan.programs], under = []
    let finish
    told.ready = new Promise((then) => { finish = then })
    home = on
    const forget = () => { home = null; made.clear(); sound.clear(); waiting.length = under.length = 0; finish() }
    canvas.addEventListener('webglcontextlost', forget)
    let ended = 0
    // Whatever goes wrong here must not keep the game from beginning.
    const turn = () => { try { if (home === on) step() } catch (why) { console.warn('No more shaders ahead:', why); forget() } }
    const step = () => {
      if (on.isContextLost()) return forget()
      for (let i = under.length - 1; i >= 0; i--) {
        const [program, key, parts] = under[i]
        if (side && !getProgramParameter.call(on, program, side.COMPLETION_STATUS_KHR)) continue
        under.splice(i, 1)
        ended++
        told.done = Math.min(ended, told.all)
        if (getProgramParameter.call(on, program, on.LINK_STATUS)) {
          made.set(key, [...(made.get(key) ?? []), program])
          for (const p of parts) sound.add(keys[p])
        }
        else deleteProgram.call(on, program)
        for (const p of parts) { uses.set(p, uses.get(p) - 1); if (!uses.get(p)) { deleteShader.call(on, live.get(p)); live.delete(p) } }
        if (!side) break
      }
      const began = performance.now()
      while (waiting.length && under.length < (!side ? 1 : ended < told.all ? TOGETHER : LATER) && performance.now() - began < (ended < told.all ? 12 : 3)) {
        const row = waiting.shift(), [v, f, varyings, mode] = row
        const program = createProgram.call(on)
        attachShader.call(on, program, shader(v))
        attachShader.call(on, program, shader(f))
        known.set(keys[v], v); known.set(keys[f], f)
        if (varyings) transformFeedbackVaryings.call(on, program, varyings, mode)
        linkProgram.call(on, program)
        const key = named(keys[v], keys[f], varyings, mode)
        programs.push(row); keep(key, row)
        under.push([program, key, [v, f]])
      }
      if (ended >= told.all) finish()
      if (waiting.length || under.length) setTimeout(turn, ended < told.all ? 4 : 15)
    }
    turn()
  }

  HTMLCanvasElement.prototype.getContext = function (kind, how) {
    if (kind === 'webgl2' && this.id === 'canvas' && how) given ??= { ...how }
    return open.call(this, kind, how)
  }
  gl.getExtension = function (name) { const it = getExtension.call(this, name); if (it) extensions.add(name); return it }
  gl.createShader = function (kind) { const it = createShader.call(this, kind); if (it) it.kind = kind; return it }
  gl.shaderSource = function (shader, text) { shader.words = text; shader.key = mark(text); shader.late = false }
  gl.compileShader = function (shader) {
    // One that was made ahead is not made again, unless it turns out to belong to a program that was not.
    if (this === home && sound.has(shader.key)) shader.late = true
    else now(this, shader)
  }
  const now = (on, shader) => { shader.late = false; shaderSource.call(on, shader, shader.words ?? read(shaders[known.get(shader.key)][1])); compileShader.call(on, shader) }
  gl.getShaderParameter = function (shader, what) { return shader.late && what === this.COMPILE_STATUS ? true : getShaderParameter.call(this, shader, what) }
  gl.getShaderInfoLog = function (shader) { return shader.late ? '' : getShaderInfoLog.call(this, shader) }
  gl.attachShader = function (program, shader) { (program.parts ??= []).push(shader); attachShader.call(this, program, shader) }
  gl.detachShader = function (program, shader) { program.parts = program.parts?.filter((s) => s !== shader); detachShader.call(this, program, shader) }
  gl.transformFeedbackVaryings = function (program, names, mode) { program.varyings = names; program.mode = mode; transformFeedbackVaryings.call(this, program, names, mode) }
  gl.linkProgram = function (program) {
    // Linked a second time, it is another program.
    if (program.ahead) { deleteProgram.call(this, program.ahead); program.ahead = undefined }
    const key = nameOf(program), ahead = this === home ? made.get(key)?.shift() : undefined, parts = program.parts ?? []
    if (ahead) { told.taken++; program.ahead = ahead }
    else {
      if (told.all) told.missed++
      for (const s of parts) if (s.late) now(this, s)
      linkProgram.call(this, program)
    }
    // Godot makes some twice, one for each of two materials that came out the same.
    const turn = asked.get(key) ?? 0
    asked.set(key, turn + 1)
    if (turn >= (listed.get(key)?.length ?? 0) && parts.length === 2) {
      const [v, f] = [35633, 35632].map((kind) => { const s = parts.find((one) => one.kind === kind); return note(kind, s.key, s.words) })
      const row = program.varyings ? [v, f, program.varyings, program.mode] : [v, f]
      programs.push(row)
      keep(key, row)
    }
    if (watching && listed.get(key)?.[turn]) early.add(listed.get(key)[turn])
    // Its words are on the list now, and can be read from there.
    for (const s of parts) if (known.has(s.key)) s.words = undefined
  }
  gl.deleteProgram = function (program) { if (program?.ahead) deleteProgram.call(this, program.ahead); deleteProgram.call(this, program) }
  // Whatever Godot asks of its own program it asks of the one that was made ahead.
  for (const name of ['getActiveAttrib', 'getActiveUniform', 'getActiveUniformBlockName', 'getActiveUniformBlockParameter', 'getActiveUniforms', 'getAttribLocation', 'getFragDataLocation', 'getProgramInfoLog',
    'getProgramParameter', 'getTransformFeedbackVarying', 'getUniform', 'getUniformBlockIndex', 'getUniformIndices', 'getUniformLocation', 'uniformBlockBinding', 'useProgram', 'validateProgram']) {
    const was = gl[name]
    gl[name] = function (program, a, b) { return was.call(this, program?.ahead ?? program, a, b) }
  }
})()
