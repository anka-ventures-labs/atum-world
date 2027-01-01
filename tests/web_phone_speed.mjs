// tools/play/web phone speedups: opt-in WebGL2 state deduplication & sync IPC query cache,
// honest KHR_parallel_shader_compile deferred verification & broken shader reporting,
// strict switch, lost/restored context handling, and opt-in horizon rebuild throttling.
// All tests run on invented input with zero game-specific names.
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { dirname, join } from 'node:path'
import { fileURLToPath } from 'node:url'
import vm from 'node:vm'

const web = join(dirname(fileURLToPath(import.meta.url)), '../tools/play/web')
const rendererSrc = readFileSync(join(web, 'renderer.js'), 'utf8')
const horizonSrc = readFileSync(join(web, 'horizon.js'), 'utf8')
const aheadSrc = readFileSync(join(web, 'ahead.js'), 'utf8')

// Full stateful WebGL2 simulator that records every underlying call count and captures
// exact GL state at each draw call so patch-ON vs patch-OFF equivalence is checked strictly.
function makeGlEnv({ atumWeb, atumMobile = false, search = '', parallel = true, compilePolls = 2, loadAhead = false } = {}) {
  const counts = { total: 0, byName: {} }
  const draws = []
  const reads = []
  const consoleErrors = []
  const events = []
  const domNodes = new Map()
  let nextId = 1

  const bump = (name) => {
    counts.total++
    counts.byName[name] = (counts.byName[name] || 0) + 1
  }

  class SimGL {
    COMPILE_STATUS = 0x8B81
    LINK_STATUS = 0x8B82
    BYTE = 5120
    UNSIGNED_BYTE = 5121
    HALF_FLOAT = 5131
    TEXTURE_2D = 0x0DE1
    RGBA = 6408
    RGB10_A2 = 0x8059
    RGBA16F = 0x881a
    RENDERBUFFER = 0x8d41
    SAMPLES = 0x80a9

    constructor(canvas) {
      this.canvas = canvas
      this.lost = false
      this._initRegs()
    }

    _initRegs() {
      const defVao = { id: 0, en: 0, div: new Int32Array(16), ebo: null }
      this.regs = {
        vao: defVao, defVao,
        prog: null,
        unit: 0x84C0,
        tex: new Map(), // "unit:target" -> texId
        arrayBuf: null, uboBuf: null,
        uboBase: new Array(32).fill(null),
        uboRange: new Array(32).fill(''),
        fboDraw: null, fboRead: null, rb: null,
        caps: new Map([[0x0C11, false], [0x0BD0, true]]),
        depthMask: true, cullFace: 0x0405, frontFace: 0x0901,
        vp: [0, 0, 800, 600], sc: [0, 0, 800, 600],
        beq: [0x8006, 0x8006], bf: [1, 0, 1, 0],
      }
    }

    isContextLost() { return this.lost }

    getExtension(name) {
      if (name === 'KHR_parallel_shader_compile') return parallel ? { COMPLETION_STATUS_KHR: 0x91B1 } : null
      if (name === 'EXT_color_buffer_float') return {}
      return null
    }
    getInternalformatParameter() { return Int32Array.from([4, 2]) }

    createVertexArray() { return { id: nextId++, en: 0, div: new Int32Array(16), ebo: null } }
    bindVertexArray(v) { bump('bindVertexArray'); this.regs.vao = v || this.regs.defVao }
    deleteVertexArray(v) { bump('deleteVertexArray'); if (v && this.regs.vao === v) this.regs.vao = this.regs.defVao }
    enableVertexAttribArray(i) { bump('enableVertexAttribArray'); this.regs.vao.en |= (1 << i) }
    disableVertexAttribArray(i) { bump('disableVertexAttribArray'); this.regs.vao.en &= ~(1 << i) }
    vertexAttribDivisor(i, d) { bump('vertexAttribDivisor'); if (i < 16) this.regs.vao.div[i] = d }
    vertexAttribPointer() { bump('vertexAttribPointer') }

    createBuffer() { return { id: nextId++ } }
    bindBuffer(target, buf) {
      bump('bindBuffer')
      const b = buf || null
      if (target === 0x8893) this.regs.vao.ebo = b
      else if (target === 0x8892) this.regs.arrayBuf = b
      else if (target === 0x8A11) this.regs.uboBuf = b
    }
    bindBufferBase(target, idx, buf) {
      bump('bindBufferBase')
      const b = buf || null
      if (target === 0x8A11) {
        this.regs.uboBuf = b
        if (idx >= 0 && idx < 32) { this.regs.uboBase[idx] = b; this.regs.uboRange[idx] = 'full' }
      }
    }
    bindBufferRange(target, idx, buf, off, sz) {
      bump('bindBufferRange')
      const b = buf || null
      if (target === 0x8A11) {
        this.regs.uboBuf = b
        if (idx >= 0 && idx < 32) { this.regs.uboBase[idx] = b; this.regs.uboRange[idx] = `${off}:${sz}` }
      }
    }
    deleteBuffer(buf) {
      bump('deleteBuffer')
      if (!buf) return
      if (this.regs.arrayBuf === buf) this.regs.arrayBuf = null
      if (this.regs.uboBuf === buf) this.regs.uboBuf = null
      if (this.regs.vao.ebo === buf) this.regs.vao.ebo = null
      for (let i = 0; i < 32; i++) if (this.regs.uboBase[i] === buf) { this.regs.uboBase[i] = null; this.regs.uboRange[i] = '' }
    }

    createTexture() { return { id: nextId++, w: 0, h: 0 } }
    activeTexture(u) { bump('activeTexture'); this.regs.unit = u }
    bindTexture(target, tex) { bump('bindTexture'); this.regs.tex.set(`${this.regs.unit}:${target}`, tex || null) }
    deleteTexture(tex) {
      bump('deleteTexture')
      for (const [k, v] of this.regs.tex) if (v === tex) this.regs.tex.set(k, null)
    }
    texImage2D(target, _lvl, _fmt, w, h) {
      bump('texImage2D')
      const norm = target >= 0x8515 && target <= 0x851A ? 0x8513 : target
      const t = this.regs.tex.get(`${this.regs.unit}:${norm}`)
      if (t) { t.w = w; t.h = h }
    }
    texStorage2D(target, _lvls, _fmt, w, h) {
      bump('texStorage2D')
      const t = this.regs.tex.get(`${this.regs.unit}:${target}`)
      if (t) { t.w = w; t.h = h }
    }
    texStorage3D(target, _lvls, _fmt, w, h) {
      bump('texStorage3D')
      const t = this.regs.tex.get(`${this.regs.unit}:${target}`)
      if (t) { t.w = w; t.h = h }
    }
    texImage3D(target, _lvl, _fmt, w, h) {
      bump('texImage3D')
      const t = this.regs.tex.get(`${this.regs.unit}:${target}`)
      if (t) { t.w = w; t.h = h }
    }

    createRenderbuffer() { return { id: nextId++, w: 0, h: 0 } }
    bindRenderbuffer(_t, rb) { bump('bindRenderbuffer'); this.regs.rb = rb || null }
    deleteRenderbuffer(rb) { bump('deleteRenderbuffer'); if (this.regs.rb === rb) this.regs.rb = null }
    renderbufferStorage(_t, _f, w, h) { bump('renderbufferStorage'); if (this.regs.rb) { this.regs.rb.w = w; this.regs.rb.h = h } }
    renderbufferStorageMultisample(_t, _s, _f, w, h) { bump('renderbufferStorageMultisample'); if (this.regs.rb) { this.regs.rb.w = w; this.regs.rb.h = h } }

    createFramebuffer() { return { id: nextId++, att: new Map(), complete: true } }
    bindFramebuffer(target, fbo) {
      bump('bindFramebuffer')
      const f = fbo || null
      if (target === 0x8D40) { this.regs.fboDraw = f; this.regs.fboRead = f }
      else if (target === 0x8CA9) this.regs.fboDraw = f
      else if (target === 0x8CA8) this.regs.fboRead = f
    }
    deleteFramebuffer(fbo) {
      bump('deleteFramebuffer')
      if (this.regs.fboDraw === fbo) this.regs.fboDraw = null
      if (this.regs.fboRead === fbo) this.regs.fboRead = null
    }
    framebufferTexture2D(_t, att, _tt, tex) {
      bump('framebufferTexture2D')
      if (this.regs.fboDraw) { this.regs.fboDraw.att.set(att, tex); this.regs.fboDraw.complete = !tex?.broken }
    }
    framebufferTextureLayer(_t, att, tex) {
      bump('framebufferTextureLayer')
      if (this.regs.fboDraw) { this.regs.fboDraw.att.set(att, tex); this.regs.fboDraw.complete = !tex?.broken }
    }
    framebufferRenderbuffer(_t, att, _rt, rb) {
      bump('framebufferRenderbuffer')
      if (this.regs.fboDraw) { this.regs.fboDraw.att.set(att, rb); this.regs.fboDraw.complete = !rb?.broken }
    }
    drawBuffers(bufs) { bump('drawBuffers'); if (this.regs.fboDraw) this.regs.fboDraw.bufs = Array.from(bufs) }
    checkFramebufferStatus(target) {
      bump('checkFramebufferStatus')
      if (this.lost) return 0
      const f = target === 0x8CA8 ? this.regs.fboRead : this.regs.fboDraw
      if (!f) return 0x8CD5
      for (const att of f.att.values()) if (att && att.w === 0 && att.h === 0 && att.needsSize) return 0x8CD6
      return f.complete ? 0x8CD5 : 0x8CD6
    }

    createShader(kind) { return { id: nextId++, kind, src: '', ok: false, polls: 0, deleted: false } }
    shaderSource(s, text) { s.src = text }
    compileShader(s) { bump('compileShader'); s.ok = !s.src.includes('SYNTAX_ERROR'); s.polls = 0 }
    getShaderParameter(s, pname) {
      bump('getShaderParameter')
      if (this.lost) return null
      if (pname === 0x91B1) return ++s.polls >= compilePolls
      if (pname === 0x8B81) return s.ok
      return null
    }
    getShaderInfoLog(s) { return s.ok ? '' : `ERROR: 0:1: '${s.src.trim()}' failed to compile` }
    deleteShader(s) { bump('deleteShader'); if (s) s.deleted = true }

    createProgram() { return { id: nextId++, shaders: [], linked: false, polls: 0, uniforms: new Map(), deleted: false } }
    attachShader(p, s) { p.shaders.push(s) }
    detachShader(p, s) { p.shaders = p.shaders.filter((x) => x !== s) }
    linkProgram(p) {
      bump('linkProgram')
      p.linked = p.shaders.length === 2 && p.shaders.every((s) => s.ok) && !p.forceLinkFail
      p.polls = 0
      p.uniforms.clear()
    }
    getProgramParameter(p, pname) {
      bump('getProgramParameter')
      if (this.lost) return null
      if (pname === 0x91B1) return ++p.polls >= compilePolls
      if (pname === 0x8B82) return p.linked
      return null
    }
    getProgramInfoLog(p) { return p.linked ? '' : 'ERROR: program link mismatch' }
    deleteProgram(p) { bump('deleteProgram'); if (p) p.deleted = true; if (this.regs.prog === p) this.regs.prog = null }
    useProgram(p) { bump('useProgram'); this.regs.prog = p || null }
    // Real WebGL2 returns a fresh WebGLUniformLocation object on every getUniformLocation call!
    getUniformLocation(p, name) { bump('getUniformLocation'); return { prog: p, name } }
    uniform1ui(loc, v) { bump('uniform1ui'); if (loc && this.regs.prog === loc.prog) loc.prog.uniforms.set(loc.name, ['u', v >>> 0]) }
    uniform1i(loc, v) { bump('uniform1i'); if (loc && this.regs.prog === loc.prog) loc.prog.uniforms.set(loc.name, ['i', v | 0]) }
    uniform1f(loc, v) { bump('uniform1f'); if (loc && this.regs.prog === loc.prog) loc.prog.uniforms.set(loc.name, ['f', +v]) }
    uniform1uiv(loc, d) { bump('uniform1uiv'); if (loc && this.regs.prog === loc.prog) loc.prog.uniforms.set(loc.name, ['u', d[0] >>> 0]) }
    uniform1iv(loc, d) { bump('uniform1iv'); if (loc && this.regs.prog === loc.prog) loc.prog.uniforms.set(loc.name, ['i', d[0] | 0]) }
    uniform1fv(loc, d) { bump('uniform1fv'); if (loc && this.regs.prog === loc.prog) loc.prog.uniforms.set(loc.name, ['f', +d[0]]) }

    enable(cap) { bump('enable'); this.regs.caps.set(cap, true) }
    disable(cap) { bump('disable'); this.regs.caps.set(cap, false) }
    depthMask(f) { bump('depthMask'); this.regs.depthMask = !!f }
    cullFace(m) { bump('cullFace'); this.regs.cullFace = m }
    frontFace(m) { bump('frontFace'); this.regs.frontFace = m }
    viewport(x, y, w, h) { bump('viewport'); this.regs.vp = [x, y, w, h] }
    scissor(x, y, w, h) { bump('scissor'); this.regs.sc = [x, y, w, h] }
    blendEquation(m) { bump('blendEquation'); this.regs.beq = [m, m] }
    blendEquationSeparate(r, a) { bump('blendEquationSeparate'); this.regs.beq = [r, a] }
    blendFunc(s, d) { bump('blendFunc'); this.regs.bf = [s, d, s, d] }
    blendFuncSeparate(sr, dr, sa, da) { bump('blendFuncSeparate'); this.regs.bf = [sr, dr, sa, da] }

    getParameter(pname) {
      bump('getParameter')
      if (this.lost) return null
      switch (pname) {
        case 0x0C11: return !!this.regs.caps.get(0x0C11)
        case 0x8CA6: return this.regs.fboDraw
        case 0x8CAA: return this.regs.fboRead
        case 0x8B8D: return this.regs.prog
        case 0x8894: return this.regs.arrayBuf
        case 0x84E0: return this.regs.unit
        case 0x8CA7: return this.regs.rb
        case 0x8069: return this.regs.tex.get(`${this.regs.unit}:3553`) ?? null
        default: return 0
      }
    }

    snapshot() {
      const r = this.regs
      return {
        vao: r.vao.id,
        vaoEn: r.vao.en,
        vaoDiv: Array.from(r.vao.div),
        ebo: r.vao.ebo?.id ?? null,
        prog: r.prog?.id ?? null,
        uniforms: r.prog ? Object.fromEntries([...r.prog.uniforms.entries()].sort()) : {},
        unit: r.unit,
        tex: Object.fromEntries([...r.tex.entries()].filter(([, v]) => v != null).map(([k, v]) => [k, v.id]).sort()),
        arrayBuf: r.arrayBuf?.id ?? null,
        uboBuf: r.uboBuf?.id ?? null,
        uboBase: r.uboBase.map((b, i) => (b ? `${b.id}@${r.uboRange[i]}` : null)),
        fboDraw: r.fboDraw?.id ?? null,
        fboRead: r.fboRead?.id ?? null,
        rb: r.rb?.id ?? null,
        caps: Object.fromEntries([...r.caps.entries()].sort((a, b) => a[0] - b[0])),
        depthMask: r.depthMask,
        cullFace: r.cullFace,
        frontFace: r.frontFace,
        vp: [...r.vp],
        sc: [...r.sc],
        beq: [...r.beq],
        bf: [...r.bf],
      }
    }

    drawElements(mode, count) { draws.push({ op: 'drawElements', mode, count, state: this.snapshot() }) }
    drawArrays(mode, first, count) { draws.push({ op: 'drawArrays', mode, first, count, state: this.snapshot() }) }
  }

  for (const m of ['getActiveAttrib', 'getActiveUniform', 'getActiveUniformBlockName', 'getActiveUniformBlockParameter', 'getActiveUniforms', 'getAttribLocation', 'getFragDataLocation', 'getTransformFeedbackVarying', 'getUniform', 'getUniformBlockIndex', 'getUniformIndices', 'uniformBlockBinding', 'validateProgram', 'transformFeedbackVaryings']) {
    SimGL.prototype[m] = () => 0
  }

  class SimCanvas extends EventTarget {
    id = 'canvas'
    width = 1280
    height = 720
    getContext() { return (this.gl ??= new SimGL(this)) }
  }

  const body = {
    children: [],
    append(el) { this.children.push(el); if (el.id) domNodes.set(el.id, el) },
  }
  const document = {
    body,
    getElementById: (id) => domNodes.get(id) ?? null,
    createElement: (tag) => ({ tag, id: '', textContent: '', style: {}, attrs: {}, setAttribute(k, v) { this.attrs[k] = v } }),
  }

  const ctx = vm.createContext({
    WebGL2RenderingContext: SimGL,
    HTMLCanvasElement: SimCanvas,
    atumWeb,
    atumMobile,
    location: { search },
    URLSearchParams,
    CustomEvent,
    Event,
    document,
    performance,
    setTimeout,
    clearTimeout,
    console: { error: (...a) => consoleErrors.push(a.join(' ')), warn() {} },
    dispatchEvent: (ev) => { events.push(ev); return true },
  })
  ctx.window = ctx
  if (loadAhead) vm.runInContext(aheadSrc, ctx)
  vm.runInContext(rendererSrc, ctx)
  const canvas = new SimCanvas()
  const gl = canvas.getContext('webgl2')
  return { ctx, canvas, gl, counts, draws, reads, consoleErrors, events, domNodes }
}

// Recorded realistic sequence of GL calls across shadow, opaque, transparent, and UI passes.
function replayRecordedTrace(gl, reads) {
  const vaoA = gl.createVertexArray(), vaoB = gl.createVertexArray()
  const vboA = gl.createBuffer(), vboB = gl.createBuffer(), eboA = gl.createBuffer(), eboB = gl.createBuffer()
  const uboScene = gl.createBuffer(), uboMat = gl.createBuffer()
  const texAlbedo = gl.createTexture(), texNormal = gl.createTexture(), texShadow = gl.createTexture(), texArray = gl.createTexture()
  const fboShadow = gl.createFramebuffer(), fboMain = gl.createFramebuffer()
  const rbDepth = gl.createRenderbuffer()
  const progShadow = gl.createProgram(), progOpaque = gl.createProgram()
  const vs = gl.createShader(0x8B31), fs = gl.createShader(0x8B30)
  gl.shaderSource(vs, '#version 300 es\nvoid main(){}')
  gl.shaderSource(fs, '#version 300 es\nvoid main(){}')
  gl.compileShader(vs); gl.compileShader(fs)
  gl.attachShader(progShadow, vs); gl.attachShader(progShadow, fs); gl.linkProgram(progShadow)
  gl.attachShader(progOpaque, vs); gl.attachShader(progOpaque, fs); gl.linkProgram(progOpaque)

  // Setup FBOs & attachments
  gl.bindFramebuffer(0x8D40, fboShadow)
  gl.activeTexture(0x84C0) // default TEXTURE0 (redundant on first call!)
  gl.bindTexture(0x0DE1, texShadow)
  gl.texImage2D(0x0DE1, 0, 0x81A6, 1024, 1024, 0, 0x1902, 0x1405, null)
  gl.framebufferTexture2D(0x8D40, 0x8D00, 0x0DE1, texShadow, 0)
  reads.push(gl.checkFramebufferStatus(0x8D40))
  reads.push(gl.checkFramebufferStatus(0x8D40)) // cached!

  gl.bindFramebuffer(0x8D40, fboMain)
  gl.bindRenderbuffer(0x8D41, rbDepth)
  gl.renderbufferStorageMultisample(0x8D41, 4, 0x88F0, 800, 600)
  gl.framebufferRenderbuffer(0x8D40, 0x821A, 0x8D41, rbDepth)
  gl.bindTexture(0x0DE1, texAlbedo)
  gl.texStorage2D(0x0DE1, 1, 0x8058, 800, 600)
  gl.framebufferTexture2D(0x8D40, 0x8CE0, 0x0DE1, texAlbedo, 0)
  reads.push(gl.checkFramebufferStatus(0x8D40))
  reads.push(gl.checkFramebufferStatus(0x8D40))

  // Unrelated texture upload must not disturb fboMain completeness, but resizing texAlbedo must invalidate it.
  gl.activeTexture(0x84C1)
  gl.bindTexture(0x0DE1, texNormal)
  gl.texImage2D(0x0DE1, 0, 0x1908, 64, 64, 0, 0x1908, 0x1401, null)
  reads.push(gl.checkFramebufferStatus(0x8D40))
  texAlbedo.needsSize = true
  gl.activeTexture(0x84C0)
  gl.bindTexture(0x0DE1, texAlbedo)
  gl.texImage2D(0x0DE1, 0, 0x1908, 0, 0, 0, 0x1908, 0x1401, null)
  reads.push(gl.checkFramebufferStatus(0x8D40)) // must re-query and see incomplete (0x8CD6)!
  gl.texImage2D(0x0DE1, 0, 0x1908, 800, 600, 0, 0x1908, 0x1401, null)
  reads.push(gl.checkFramebufferStatus(0x8D40)) // back to complete (0x8CD5)!

  // Two distinct WebGLUniformLocation handles for the SAME uniform name (must share cache cell!).
  const uInstA = gl.getUniformLocation(progOpaque, 'u_inst')
  const uInstB = gl.getUniformLocation(progOpaque, 'u_inst')
  const uBias = gl.getUniformLocation(progOpaque, 'u_bias')
  const uTex = gl.getUniformLocation(progOpaque, 'u_tex')

  // Simulate 4 draw passes with Godot-like redundant state setup between meshes.
  for (let pass = 0; pass < 4; pass++) {
    gl.bindFramebuffer(0x8D40, pass === 0 ? fboShadow : fboMain)
    gl.bindFramebuffer(0x8D40, pass === 0 ? fboShadow : fboMain)
    gl.viewport(0, 0, pass === 0 ? 1024 : 800, pass === 0 ? 1024 : 600)
    gl.viewport(0, 0, pass === 0 ? 1024 : 800, pass === 0 ? 1024 : 600)
    gl.enable(0x0B71); gl.enable(0x0B71) // DEPTH_TEST
    gl.depthMask(true); gl.depthMask(true)
    gl.enable(0x0B44); gl.cullFace(0x0405); gl.cullFace(0x0405)
    gl.frontFace(0x0901); gl.frontFace(0x0901)
    gl.disable(0x0C11); gl.disable(0x0C11) // SCISSOR_TEST already false
    reads.push(gl.getParameter(0x0C11))
    reads.push(gl.getParameter(0x8CA6)?.id ?? null)
    reads.push(gl.getParameter(0x8CAA)?.id ?? null)

    gl.useProgram(pass === 0 ? progShadow : progOpaque)
    gl.useProgram(pass === 0 ? progShadow : progOpaque)
    reads.push(gl.getParameter(0x8B8D)?.id ?? null)

    gl.bindBufferBase(0x8A11, 0, uboScene)
    gl.bindBufferBase(0x8A11, 0, uboScene)
    gl.bindBufferRange(0x8A11, 1, uboMat, pass * 256, 256)
    gl.bindBufferBase(0x8A11, 1, uboMat) // must NOT be skipped after bindBufferRange!

    for (let mesh = 0; mesh < 3; mesh++) {
      const vao = mesh < 2 ? vaoA : vaoB
      const vbo = mesh < 2 ? vboA : vboB
      const ebo = mesh < 2 ? eboA : eboB
      gl.bindVertexArray(vao); gl.bindVertexArray(vao)
      gl.enableVertexAttribArray(0); gl.enableVertexAttribArray(0)
      gl.disableVertexAttribArray(3) // already disabled
      gl.vertexAttribDivisor(0, 0); gl.vertexAttribDivisor(1, 1); gl.vertexAttribDivisor(1, 1)
      gl.bindBuffer(0x8892, vbo); gl.bindBuffer(0x8892, vbo)
      gl.bindBuffer(0x8893, ebo); gl.bindBuffer(0x8893, ebo)
      gl.activeTexture(0x84C0); gl.bindTexture(0x0DE1, texAlbedo); gl.bindTexture(0x0DE1, texAlbedo)
      gl.activeTexture(0x84C1); gl.bindTexture(0x0DE1, texNormal); gl.bindTexture(0x0DE1, texNormal)
      gl.activeTexture(0x84C2); gl.bindTexture(0x8C1A, texArray); gl.bindTexture(0x8C1A, texArray)
      reads.push(gl.getParameter(0x84E0))
      reads.push(gl.getParameter(0x8894)?.id ?? null)
      reads.push(gl.getParameter(0x8069)?.id ?? null)

      if (pass > 0) {
        gl.uniform1ui(uInstA, 42); gl.uniform1ui(uInstA, 42)
        // Mutate through second handle uInstB, then re-set 42 through uInstA (must NOT be wrongly skipped!).
        gl.uniform1ui(uInstB, 99)
        gl.uniform1ui(uInstA, 42)
        gl.uniform1f(uBias, 0.25); gl.uniform1f(uBias, 0.25)
        gl.uniform1f(uBias, -0.0); gl.uniform1f(uBias, +0.0) // Object.is distinguishes -0 and +0!
        gl.uniform1i(uTex, 1); gl.uniform1i(uTex, 1)
        if (mesh === 2) {
          gl.uniform1iv(uTex, new Int32Array([2]))
          gl.uniform1i(uTex, 1) // must NOT be skipped after uniform1iv!
        }
      }
      if (pass === 3) {
        gl.enable(0x0BE2); gl.enable(0x0BE2)
        gl.blendEquation(0x8006); gl.blendEquationSeparate(0x8006, 0x8006)
        gl.blendFunc(0x0302, 0x0303); gl.blendFuncSeparate(0x0302, 0x0303, 0x0302, 0x0303)
        gl.enable(0x0C11); gl.scissor(10, 20, 400, 300); gl.scissor(10, 20, 400, 300)
        reads.push(gl.getParameter(0x0C11))
      }
      gl.drawElements(4, 36)
    }
  }

  // Delete & rebind hygiene + default framebuffer status
  gl.bindFramebuffer(0x8D40, null)
  reads.push(gl.checkFramebufferStatus(0x8D40))
  gl.deleteBuffer(vboB); gl.deleteTexture(texNormal); gl.deleteVertexArray(vaoB); gl.deleteRenderbuffer(rbDepth)
  gl.drawArrays(4, 0, 3)
}

// --- 1. Default OFF guarantee (even when phone: true / atumMobile: true) ---
{
  const def = makeGlEnv({ atumWeb: { phone: true }, atumMobile: true })
  assert.equal(def.ctx.atumRenderer.cache, false, 'glCache must be OFF by default')
  assert.equal(def.ctx.atumRenderer.parallel, false, 'parallelShaders must be OFF by default')
  assert.equal(def.ctx.atumRenderer.strict, true, 'strictShaders must be ON by default')
  const s = def.gl.createShader(0x8B31)
  def.gl.shaderSource(s, '#version 300 es\nSYNTAX_ERROR')
  def.gl.compileShader(s)
  assert.equal(def.gl.getShaderParameter(s, def.gl.COMPILE_STATUS), false, 'default strict mode sees broken shader immediately')
  const b = def.gl.createBuffer()
  def.gl.bindBuffer(0x8892, b); def.gl.bindBuffer(0x8892, b)
  assert.equal(def.counts.byName.bindBuffer, 2, 'default mode must not skip redundant GL calls')
  assert.equal(def.ctx.atumRenderer.skipped, 0)

  // 'mobile' mode respects atumMobile
  const mobOff = makeGlEnv({ atumWeb: { glCache: 'mobile', parallelShaders: 'mobile' }, atumMobile: false })
  assert.equal(mobOff.ctx.atumRenderer.cache, false)
  assert.equal(mobOff.ctx.atumRenderer.strict, true)
  const mobOn = makeGlEnv({ atumWeb: { glCache: 'mobile', parallelShaders: 'mobile' }, atumMobile: true })
  assert.equal(mobOn.ctx.atumRenderer.cache, true)
  assert.equal(mobOn.ctx.atumRenderer.strict, false)
}

// --- 2. Recorded GL trace: exact state/picture equivalence (OFF vs ON) and saved call count ---
{
  const off = makeGlEnv({ atumWeb: {} })
  const on = makeGlEnv({ atumWeb: { glCache: true } })
  replayRecordedTrace(off.gl, off.reads)
  replayRecordedTrace(on.gl, on.reads)

  assert.equal(on.draws.length, off.draws.length, 'same number of draws')
  assert.deepEqual(on.draws, off.draws, 'EVERY draw call must see the exact same GL state with glCache ON vs OFF')
  assert.deepEqual(on.reads, off.reads, 'EVERY getParameter and checkFramebufferStatus answer must match')
  assert.deepEqual(on.gl.snapshot(), off.gl.snapshot(), 'final GL register state must match')

  const saved = off.counts.total - on.counts.total
  assert.equal(saved, on.ctx.atumRenderer.skipped, 'atumRenderer.skipped must equal exact calls saved')
  assert.ok(saved >= 120, `expected >= 120 redundant calls saved, got ${saved} (${off.counts.total} -> ${on.counts.total})`)
  assert.ok(on.counts.byName.getParameter === undefined, 'all tracked getParameter IPC queries should be served from cache')
  assert.ok((on.counts.byName.checkFramebufferStatus || 0) < (off.counts.byName.checkFramebufferStatus || 0), 'redundant checkFramebufferStatus calls must be saved')
  console.log(`GL cache equivalence OK: ${off.counts.total} -> ${on.counts.total} calls (${saved} saved, ${(100 * saved / off.counts.total).toFixed(1)}%)`)
}

// --- 3. Honest parallel shader compile: non-blocking valid shaders, loud broken shader reporting, strict switch, Safari fallback, ahead.js coexistence ---
{
  // 3a. Valid shaders compile non-blocking and verify cleanly once COMPLETION_STATUS_KHR becomes true.
  const good = makeGlEnv({ atumWeb: { parallelShaders: true }, compilePolls: 2 })
  const vs = good.gl.createShader(0x8B31), fs = good.gl.createShader(0x8B30)
  const p = good.gl.createProgram()
  good.gl.shaderSource(vs, '#version 300 es\nvoid main(){}')
  good.gl.shaderSource(fs, '#version 300 es\nvoid main(){}')
  good.gl.compileShader(vs)
  assert.equal(good.gl.getShaderParameter(vs, 0x8B81), true)
  good.gl.compileShader(fs)
  assert.equal(good.gl.getShaderParameter(fs, 0x8B81), true)
  good.gl.attachShader(p, vs); good.gl.attachShader(p, fs)
  good.gl.linkProgram(p)
  assert.equal(good.gl.getProgramParameter(p, 0x8B82), true)
  assert.equal(good.counts.byName.getShaderParameter || 0, 0, 'must not block synchronously on COMPILE_STATUS')
  assert.equal(good.counts.byName.getProgramParameter || 0, 0, 'must not block synchronously on LINK_STATUS')
  assert.equal(good.ctx.atumRenderer.parallel, true)
  assert.equal(good.ctx.atumRenderer.shaderSkips, 3)
  // Wait for async COMPLETION_STATUS_KHR polling to finish.
  await new Promise((r) => setTimeout(r, 120))
  assert.ok((good.counts.byName.getShaderParameter || 0) >= 4, 'poller must ask real COMPLETION_STATUS_KHR and COMPILE_STATUS asynchronously')
  assert.ok((good.counts.byName.getProgramParameter || 0) >= 2, 'poller must ask real COMPLETION_STATUS_KHR and LINK_STATUS asynchronously')
  assert.equal(good.ctx.atumRenderer.brokenShaders, 0)
  assert.equal(good.consoleErrors.length, 0)
  assert.equal(good.domNodes.size, 0)

  // 3b. Broken shader + immediate deleteShader: caught asynchronously and reported loudly to console, callback, event, and DOM!
  const cbErrors = []
  const bad = makeGlEnv({ atumWeb: { parallelShaders: true, onShaderError: (d) => cbErrors.push(d) }, compilePolls: 2 })
  const bvs = bad.gl.createShader(0x8B31), bfs = bad.gl.createShader(0x8B30)
  const bp = bad.gl.createProgram()
  bad.gl.shaderSource(bvs, '#version 300 es\nvoid main(){}')
  bad.gl.shaderSource(bfs, '#version 300 es\nSYNTAX_ERROR')
  bad.gl.compileShader(bvs); bad.gl.compileShader(bfs)
  assert.equal(bad.gl.getShaderParameter(bfs, 0x8B81), true, 'optimistic during parallel compile')
  bad.gl.attachShader(bp, bvs); bad.gl.attachShader(bp, bfs)
  bad.gl.linkProgram(bp)
  assert.equal(bad.gl.getProgramParameter(bp, 0x8B82), true, 'optimistic during parallel link')
  // Godot immediately deletes shaders after linking; renderer.js must defer delete until status is checked!
  bad.gl.deleteShader(bfs)
  assert.equal(bfs.deleted, false, 'deleteShader must defer until async status check finishes')
  await new Promise((r) => setTimeout(r, 120))
  assert.equal(bfs.deleted, true, 'deferred deleteShader must run once verification completes')
  assert.equal(bad.ctx.atumRenderer.brokenShaders, 2, 'must catch both broken fragment shader and failed program link')
  assert.equal(bad.ctx.atumRenderer.shaderErrors.length, 2)
  assert.equal(cbErrors.length, 2, 'onShaderError callback must fire for each failure')
  assert.equal(bad.events.filter((e) => e.type === 'atum-shader-error').length, 2, 'atum-shader-error CustomEvent must fire')
  assert.ok(bad.consoleErrors.some((m) => m.includes('[atumRenderer]') && m.includes('SYNTAX_ERROR')), 'console.error must report shader log loudly')
  const banner = bad.domNodes.get('atum-shader-error')
  assert.ok(banner && banner.attrs.role === 'alert' && banner.textContent.includes('Shader error'), 'page DOM alert must report broken shader')
  // After verification, asking status again returns the real false!
  assert.equal(bad.gl.getShaderParameter(bfs, 0x8B81), false, 'post-verification COMPILE_STATUS must return false')
  assert.equal(bad.gl.getProgramParameter(bp, 0x8B82), false, 'post-verification LINK_STATUS must return false')

  // 3c. Strict switch: window.atumWeb.strictShaders = true AND ?strictShaders=1 URL query override parallelShaders.
  for (const cfg of [
    { atumWeb: { parallelShaders: true, strictShaders: true } },
    { atumWeb: { parallelShaders: true }, search: '?strictShaders=1' },
  ]) {
    const strictEnv = makeGlEnv(cfg)
    assert.equal(strictEnv.ctx.atumRenderer.strict, true)
    assert.equal(strictEnv.ctx.atumRenderer.parallel, false)
    const ss = strictEnv.gl.createShader(0x8B30)
    strictEnv.gl.shaderSource(ss, '#version 300 es\nSYNTAX_ERROR')
    strictEnv.gl.compileShader(ss)
    assert.equal(strictEnv.gl.getShaderParameter(ss, 0x8B81), false, 'strict switch must fail synchronously')
    assert.equal(strictEnv.ctx.atumRenderer.shaderSkips, 0)
  }

  // 3d. Browser without KHR_parallel_shader_compile (e.g. Safari): stays synchronous and honest.
  const noExt = makeGlEnv({ atumWeb: { parallelShaders: true }, parallel: false })
  const ns = noExt.gl.createShader(0x8B30)
  noExt.gl.shaderSource(ns, '#version 300 es\nSYNTAX_ERROR')
  noExt.gl.compileShader(ns)
  assert.equal(noExt.gl.getShaderParameter(ns, 0x8B81), false, 'without extension must check synchronously')
  assert.equal(noExt.ctx.atumRenderer.parallel, false)
  assert.equal(noExt.ctx.atumRenderer.shaderSkips, 0)

  // 3e. Coexistence with ahead.js: shaders/programs owned by ahead.js (shader.late / program.ahead) are not falsely errored.
  const co = makeGlEnv({ atumWeb: { glCache: true, parallelShaders: true }, loadAhead: true })
  const sA = co.gl.createShader(0x8B31), sB = co.gl.createShader(0x8B30), pA = co.gl.createProgram()
  co.gl.shaderSource(sA, '#version 300 es\nvoid main(){}')
  co.gl.shaderSource(sB, '#version 300 es\nvoid main(){}')
  co.gl.compileShader(sA); co.gl.compileShader(sB)
  co.gl.attachShader(pA, sA); co.gl.attachShader(pA, sB); co.gl.linkProgram(pA)
  await new Promise((r) => setTimeout(r, 120))
  assert.equal(co.ctx.atumRenderer.brokenShaders, 0)
}

// --- 4. Lost and restored WebGL context ---
{
  const env = makeGlEnv({ atumWeb: { glCache: true, parallelShaders: true }, compilePolls: 5 })
  const { gl, canvas, ctx } = env
  const vao = gl.createVertexArray(), buf = gl.createBuffer(), fbo = gl.createFramebuffer(), prog = gl.createProgram()
  const sh = gl.createShader(0x8B30)
  gl.bindVertexArray(vao)
  gl.bindBuffer(0x8892, buf)
  gl.bindFramebuffer(0x8D40, fbo)
  gl.useProgram(prog)
  gl.enable(0x0C11)
  assert.equal(gl.checkFramebufferStatus(0x8D40), 0x8CD5)
  assert.equal(gl.getParameter(0x8CA6), fbo)
  // Queue a broken shader right before context loss — context loss must NOT report false broken shader!
  gl.shaderSource(sh, '#version 300 es\nSYNTAX_ERROR')
  gl.compileShader(sh)

  // Lose context
  gl.lost = true
  canvas.dispatchEvent(new Event('webglcontextlost'))
  assert.equal(gl.checkFramebufferStatus(0x8D40), 0, 'lost context checkFramebufferStatus must return 0, never cached FRAMEBUFFER_COMPLETE')
  assert.equal(gl.getParameter(0x8CA6), null, 'lost context getParameter must return null, never stale cached FBO')
  assert.equal(gl.getParameter(0x0C11), null, 'lost context getParameter(SCISSOR_TEST) must return null')
  await new Promise((r) => setTimeout(r, 80))
  assert.equal(ctx.atumRenderer.brokenShaders, 0, 'lost context must not log bogus shader errors')

  // Restore context: underlying GL resets registers; cache must also be clean so re-binding passes through!
  gl.lost = false
  gl._initRegs()
  canvas.dispatchEvent(new Event('webglcontextrestored'))
  const beforeBindBuf = env.counts.byName.bindBuffer || 0
  const beforeEnable = env.counts.byName.enable || 0
  const beforeFbo = env.counts.byName.bindFramebuffer || 0
  gl.bindBuffer(0x8892, buf)
  gl.enable(0x0C11)
  gl.bindFramebuffer(0x8D40, fbo)
  assert.equal(env.counts.byName.bindBuffer, beforeBindBuf + 1, 'restored context must re-bind buffer instead of hitting pre-loss cache')
  assert.equal(env.counts.byName.enable, beforeEnable + 1, 'restored context must re-enable SCISSOR_TEST')
  assert.equal(env.counts.byName.bindFramebuffer, beforeFbo + 1, 'restored context must re-bind FBO')
  // And subsequent redundant calls after restore ARE deduplicated again!
  gl.bindBuffer(0x8892, buf)
  gl.enable(0x0C11)
  assert.equal(env.counts.byName.bindBuffer, beforeBindBuf + 1, 'deduplication resumes after restore')
  assert.equal(env.counts.byName.enable, beforeEnable + 1, 'cap deduplication resumes after restore')

  // Direct webglcontextlost + webglcontextrestored between frames (no getParameter while lost) must STILL reset cache!
  gl._initRegs()
  canvas.dispatchEvent(new Event('webglcontextlost'))
  canvas.dispatchEvent(new Event('webglcontextrestored'))
  const beforeBindBuf2 = env.counts.byName.bindBuffer || 0
  gl.bindBuffer(0x8892, buf)
  assert.equal(env.counts.byName.bindBuffer, beforeBindBuf2 + 1, 'event-only context restore must invalidate pre-loss cache')
}

// --- 5. horizon.js opt-in wall-horizon throttling (step / pad) ---
{
  const walls = [[0, 0, 10, 5, 6, 0.5], [14, 0, 0, 0.5, 6, 6]]
  const boxes = [[-2, 0, 24, 2, 5, 28], [20, 0, -2, 24, 5, 2], [-1, 0, 4, 1, 2, 6]]
  const src = JSON.stringify([walls.flat(), boxes.flat()])

  // Default (off): step === 0, pad === 0.05, every 0.05 m camera step rebuilds the horizon.
  const defWin = { atumMobile: true, atumWeb: { phone: true } }
  vm.runInNewContext(horizonSrc, { window: defWin })
  const strictGrid = defWin.atumHorizon.create(src)
  assert.equal(strictGrid.step, 0, 'horizonStep must be 0 (OFF) by default even on phone')
  assert.equal(strictGrid.pad, 0.05, 'horizonPad must default to 0.05')
  for (let i = 0; i < 10; i++) strictGrid.update(i * 0.05, 2, 0, true)
  assert.equal(strictGrid.rebuilds, 10, 'default horizon rebuilds on every camera position change')

  // Opt-in via window.atumWeb.horizonStep = 0.35: rebuilds only after moving > 0.35 m (2 rebuilds vs 10!).
  const optWin = { atumMobile: true, atumWeb: { phone: true, horizonStep: 0.35 } }
  vm.runInNewContext(horizonSrc, { window: optWin })
  const lazyGrid = optWin.atumHorizon.create(src)
  assert.equal(lazyGrid.step, 0.35)
  assert.ok(Math.abs(lazyGrid.pad - 0.45) < 1e-9, `expected pad 0.45, got ${lazyGrid.pad}`)
  for (let i = 0; i < 10; i++) lazyGrid.update(i * 0.05, 2, 0, true)
  assert.equal(lazyGrid.rebuilds, 2, `expected 2 rebuilds over 0.45 m with 0.35 m step, got ${lazyGrid.rebuilds}`)
  // Turning on the spot (same x, y, z, different frustum planes) triggers 0 extra rebuilds.
  lazyGrid.update(0.45, 2, 0, true, '[1,0,0,0]')
  lazyGrid.update(0.45, 2, 0, true, '[-1,0,0,0]')
  assert.equal(lazyGrid.rebuilds, 2, 'turning on the spot never rebuilds horizon')
  // Frustum padding check: a box 0.25 m outside plane x <= 0 is culled with pad=0.05 but kept with pad=0.45.
  const edgeSrc = JSON.stringify([[], [[0.25, 0, 10, 1.25, 2, 11]].flat()])
  const sEdge = defWin.atumHorizon.create(edgeSrc)
  const lEdge = optWin.atumHorizon.create(edgeSrc)
  assert.equal(sEdge.update(0, 2, 0, true, '[1,0,0,0]'), '-1', 'strict pad=0.05 culls box 0.25 m outside plane')
  assert.equal(lEdge.update(0, 2, 0, true, '[1,0,0,0]'), '', 'relaxed pad=0.45 keeps box 0.25 m outside plane')
  console.log(`Horizon throttle OK: 10 steps -> ${strictGrid.rebuilds} rebuilds (off) vs ${lazyGrid.rebuilds} rebuilds (step=0.35)`)
}

console.log('PASS web phone speed (glCache equivalence, honest parallel shaders, strict switch, lost context, horizon throttle)')
