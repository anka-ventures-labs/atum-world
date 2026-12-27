// Three mistakes of Godot's simple renderer (4.7), put right on the way to the graphics card. The page changes the words of the renderer's own shader; Godot stays as it was released.
//
// Light: it turns the light of a shadowed sun into a screen colour by itself and then adds two screen colours. Two halves of a light add up to far more than the light that way, and
// whatever the sun shines on comes out white. The same draw call holds both, so here they are added as light first. A second shadowed lamp on the same thing is still added the old way.
//
// Colour: many things of one kind that bring numbers of their own (use_custom_data) and no colours are drawn as if each had brought the colour black.
//
// Corners: of the four numbers that a corner may bring in bytes or halves (CUSTOM0 to CUSTOM3) only a quarter or half arrive, since it counts them by four bytes each. Far cars were all white
// that way, for the part that says "this is paint" was lost.
//
// atumRenderer in the console tells how many shaders were changed, and how many looked like it and were strange: more than none means that another Godot needs other words here.
(() => {
  const base = 'frag_color.rgb *= exposure;'
  const sun = 'additive_light_color *= exposure;'
  const last = 'frag_color.rgb += additive_light_color;'
  const own = 'instance_color.zw = unpackHalf2x16(instance_color_custom_data_input.y);'
  const seen = window.atumRenderer = { light: 0, colour: 0, corners: 0, strange: 0 }
  const once = (text, ...parts) => parts.every((part) => text.split(part).length === 2) || (seen.strange++, false)
  const mend = (text) => {
    if (text.includes(own) && once(text, own)) {
      seen.colour++
      text = text.replace(own, `${own}\nif (instance_color_custom_data_input.x == 0u && instance_color_custom_data_input.y == 0u) instance_color = vec4(1.0);`)
    }
    if (text.includes(last) && once(text, base, sun, last)) {
      seen.light++
      text = text
        .replace(base, `atum_base = frag_color.rgb;\n${base}`)
        .replace(sun, `#ifdef BASE_PASS\nadditive_light_color += atum_base;\n#endif\n${sun}`)
        .replace(last, `#ifdef BASE_PASS\nfrag_color.rgb = additive_light_color;\n#else\n${last}\n#endif`)
        .replace('void main() {', 'vec3 atum_base = vec3(0.0);\nvoid main() {')
    }
    return text
  }
  const gl = WebGL2RenderingContext.prototype
  const send = gl.shaderSource
  gl.shaderSource = function (shader, text) { return send.call(this, shader, mend(text)) }
  // CUSTOM0 to CUSTOM3 are the places 6 to 9 of a corner, and 16 further on for where it was a frame ago.
  const BYTE = 5120, UNSIGNED_BYTE = 5121, HALF_FLOAT = 5131
  const point = gl.vertexAttribPointer
  gl.vertexAttribPointer = function (at, size, type, ...more) {
    const place = at % 16
    if (place > 5 && place < 10 && size < 3 && (type === UNSIGNED_BYTE || type === BYTE || type === HALF_FLOAT)) {
      seen.corners++
      size = type === HALF_FLOAT ? size * 2 : 4
    }
    return point.call(this, at, size, type, ...more)
  }
})()
