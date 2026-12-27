// Laid before Godot's own audio worklet by pack.mjs. Without threads a game mixes its sound between two pictures, and when one comes late there is nothing to play: the worklet
// leaves silence, breaking off and coming back in one sample, which one hears as clicks. Here the last moment is played on instead, backwards from where it stopped, so it goes on
// without a step, fades if nothing comes for long, and gives way within a few milliseconds to what does come. Surf, tyres and wind hide it wholly, music and voices nearly.
const plainly = globalThis.registerProcessor
globalThis.registerProcessor = (name, Player) => plainly(name, class extends Player {
  process(inputs, outputs, more) {
    const going = super.process(inputs, outputs, more), out = outputs[0]
    if (!out?.length || !out[0].length) return going
    const n = out[0].length
    // 0.17 s remembered, up to 0.35 s played on, 5 ms to blend.
    const b = this.bridge_ ??= { past: out.map(() => new Float32Array(Math.round(sampleRate * 0.17))), at: 0, full: 0, back: 0, way: 1, loud: 0, over: 0 }
    const long = b.past[0].length, blend = Math.round(sampleRate * 0.005), fade = 1 / (sampleRate * 0.35)
    const silent = out.every((one) => one.every((v) => v === 0))
    if (silent && !b.over && b.full > n) { b.over = blend; b.back = 0; b.way = 1; b.loud = 1 }
    else if (!silent && !b.over) return this.keep_(out, n), going
    if (!b.over) return going
    for (let i = 0; i < n; i++) {
      const part = silent ? 1 : b.over / blend
      const from = (b.at - 1 - b.back + 2 * long) % long
      for (let c = 0; c < out.length; c++) out[c][i] = out[c][i] * (1 - part) + (b.past[c] ?? b.past[0])[from] * b.loud * b.loud * part
      b.back += b.way
      if (b.back >= Math.min(b.full, long) - 1 || b.back <= 0) b.way = -b.way
      b.loud = Math.max(0, b.loud - fade)
      if (!silent && --b.over === 0) {
        // The rest of this block is the game's own again, and what is remembered begins anew with it.
        b.full = 0
        return going
      }
    }
    if (silent) b.over = blend
    return going
  }

  keep_(out, n) {
    const b = this.bridge_, long = b.past[0].length
    for (let c = 0; c < b.past.length; c++) for (let i = 0; i < n; i++) b.past[c][(b.at + i) % long] = (out[c] ?? out[0])[i]
    b.at = (b.at + n) % long
    b.full = Math.min(long, b.full + n)
  }
})
