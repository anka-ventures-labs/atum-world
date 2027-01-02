#!/usr/bin/env python3
"""A local of a shared function must not have the name of a uniform of any shader that includes it.

Measured in 4.7.2 on 2 January 2027: in Forward+ a uniform declared after the function is read in place of the local, and nothing is said.
Compatibility reads the local. A parameter keeps its own value in both. A uniform declared before the function is an error that Godot tells itself.

A browser draws with WebGL 2, which cannot ask `textureQueryLod`: Godot refuses such a shader there, and only there. `smaller.gdshaderinc` answers the same on both.

And two things that GLSL leaves open, so that one card draws them and the next does not: `pow` of a number below nought, and `smoothstep` from a higher edge to a lower one.
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1] / 'addons/anka_world'
KIND = r'(?:float|int|uint|bool|[biu]?vec[234]|mat[234])'
# The `//` of `res://` is no remark.
BARE = re.compile(r'(?<!:)//[^\n]*|/\*.*?\*/', re.S)


def text_of(path):
    return BARE.sub('', path.read_text())


def parts(path, seen=None):
    """The file and everything it includes, each once."""
    seen = {} if seen is None else seen
    path = path.resolve()
    if path in seen:
        return seen
    seen[path] = text_of(path)
    for name in re.findall(r'#include\s+"([^"]+)"', seen[path]):
        found = ROOT / name.split('anka_world/', 1)[1] if name.startswith('res://') else path.parent / name
        if found.exists():
            parts(found, seen)
    return seen


def uniforms(text):
    return set(re.findall(r'\buniform\s+(?:(?:lowp|mediump|highp)\s+)?\w+\s+(\w+)', text))


def inner(text):
    """Names of locals: whatever is declared inside the braces of a function. Parameters and the members of a struct are none."""
    text = re.sub(r'\bstruct\s+\w+\s*\{[^}]*\}\s*;', '', text)
    names, depth, curly, at, deep = set(), [], [], 0, 0
    for sign in text:
        at += sign in '({['
        deep += (sign == '{') - (sign == '}')
        curly.append(deep)
        depth.append(at)
        at -= sign in ')}]'
    for found in re.finditer(r'\b' + KIND + r'\s+(\w+)', text):
        here = depth[found.start()]
        if curly[found.start()] == 0:
            continue
        names.add(found.group(1))
        # Then every name after a comma on the same level, up to the end of the declaration. A parameter after it has a kind of its own.
        for k in range(found.end(), len(text)):
            if depth[k] < here or (depth[k] == here and text[k] in ';)}'):
                break
            more = text[k] == ',' and depth[k] == here and re.match(r',\s*(\w+)\s*(?=[=,;\[])', text[k:])
            if more:
                names.add(more.group(1))
    return names


def clashes(path):
    files = parts(path)
    found = []
    for one, text in files.items():
        for other, more in files.items():
            for name in sorted(inner(text) & uniforms(more)):
                found.append((one.name, other.name, name))
    return found


# Shaders that still run smoothstep backwards. Every card seen so far draws what they mean; whoever works on one takes it off this list.
BACKWARDS = {'props/finish.gdshader', 'fronts/front.gdshaderinc', 'weapons/impact.gdshader', 'weapons/impact_mark.gdshader', 'weapons/flash.gdshader', 'roadside/pool.gdshader',
             'people/cloth.gdshader', 'planting/stem.gdshader', 'shore/wrack_plate.gdshader', 'landscape/ground.gdshader'}


def calls(text, name):
    """What stands between the brackets of every call of a function, each cut at its own commas."""
    for found in re.finditer(r'\b' + name + r'\s*\(', text):
        depth, args, here = 0, [''], found.end()
        while depth >= 0 and here < len(text):
            sign = text[here]
            depth += (sign in '([') - (sign in ')]')
            if sign == ',' and depth == 0: args.append('')
            elif depth >= 0: args[-1] += sign
            here += 1
        yield [a.strip() for a in args]


def number(text):
    try: return float(text)
    except ValueError: return None


def open_maths(text):
    """The calls whose result GLSL does not say, as far as one can read it off the text."""
    out = []
    for args in calls(text, 'smoothstep'):
        a, b = map(number, args[:2])
        if a is not None and b is not None and a >= b: out.append('smoothstep(%s)' % ', '.join(args))
    for args in calls(text, 'pow'):
        # A difference that nothing holds above nought, to a whole power: x * x says the same and is defined.
        if number(args[1]) not in (2.0, 3.0, 4.0) or re.match(r'(?:abs|max|clamp|saturate|length|distance)\s*\(', args[0]): continue
        if re.search(r'[\w.)\]]\s*-\s*[\w.(]', re.sub(r'\b(?:max|clamp|abs|length|distance|smoothstep|texture|mix|fract)\s*\((?:[^()]|\([^()]*\))*\)', '1', args[0])) and not re.match(r'\(?1\.0*\s*-', args[0]): out.append('pow(%s)' % ', '.join(args))
    return out


def not_in_a_browser(text):
    """Lines that ask textureQueryLod where the simple renderer would read them too."""
    out, spared = [], []
    for line in text.splitlines():
        line = line.strip()
        if line.startswith('#if'): spared.append(bool(re.search(r'CURRENT_RENDERER\s*!=\s*RENDERER_COMPATIBILITY', line)) or None if 'CURRENT_RENDERER == RENDERER_COMPATIBILITY' not in line else False)
        elif line.startswith('#else') and spared and spared[-1] is not None: spared[-1] = not spared[-1]
        elif line.startswith('#endif') and spared: spared.pop()
        elif 'textureQueryLod' in line and True not in spared: out.append(line)
    return out


def main():
    assert not_in_a_browser('#if CURRENT_RENDERER == RENDERER_COMPATIBILITY\na = 1.0;\n#else\na = textureQueryLod(m, q).x;\n#endif') == []
    assert not_in_a_browser('#ifdef PICTURED\na = textureQueryLod(m, q).x;\n#else\nb = textureQueryLod(m, q).x;\n#endif') == ['a = textureQueryLod(m, q).x;', 'b = textureQueryLod(m, q).x;']
    assert not_in_a_browser('#if CURRENT_RENDERER == RENDERER_COMPATIBILITY\na = textureQueryLod(m, q).x;\n#endif') == ['a = textureQueryLod(m, q).x;']
    assert open_maths('a = pow((off-.80)/.30, 2.); b = smoothstep(1.05, .55, x*.6);') == ['pow((off-.80)/.30, 2.)', 'smoothstep(1.05, .55, x*.6)'][::-1]
    assert not open_maths('a = pow(abs(off-.8), 2.) + pow(1.0 - n, 4.0) + pow(off/.24, 2.); b = 1.-smoothstep(.55, 1.05, g(x, 2.));')
    assert inner('float f(vec2 way, float b) { vec2 a = way, c = way; return a.x; }') == {'a', 'c'}
    assert inner('void f() { vec2 x = vec2(0.0), level = vec2(1.0); for (int i = 0, n = 3; i < n; i++) { float a[2] = {1.0, x.y}, b = g(x, level); } }') == {'x', 'level', 'i', 'n', 'a', 'b'}
    assert inner('vec3 g(vec2 q, in float t, out vec3 way) { vec3 back = vec3(q, t); return back; }') == {'back'}
    assert inner('struct Sun { vec3 light; }; void f() { float warm = 1.0; }') == {'warm'}
    assert 'res://a/b.gdshaderinc' in BARE.sub('', '#include "res://a/b.gdshaderinc" // told')
    assert uniforms('uniform vec2 span = vec2(1.0); uniform sampler2D map : repeat_enable;') == {'span', 'map'}
    wrong = []
    shaders = sorted(ROOT.rglob('*.gdshader'))
    for shader in shaders:
        for inside, outside, name in clashes(shader):
            wrong.append(f'{shader.relative_to(ROOT)}: `{name}` in {inside} is a uniform of {outside}')
    for one in sorted([*shaders, *ROOT.rglob('*.gdshaderinc')]):
        name = str(one.relative_to(ROOT))
        found = [f for f in open_maths(text_of(one)) if not (f.startswith('smoothstep') and name in BACKWARDS)]
        wrong += [f'{name}: GLSL does not say what {f} is' for f in found]
        wrong += [f'{name}: no browser draws `{line}`, take ANKA_SMALLER of smaller.gdshaderinc' for line in not_in_a_browser(text_of(one))]
        if name in BACKWARDS and not any(f.startswith('smoothstep') for f in open_maths(text_of(one))): wrong.append(f'{name} runs forwards now: take it off BACKWARDS')
    if wrong:
        sys.exit('\n'.join(wrong))
    print(f'SHADER NAMES OK: {len(shaders)} shaders')


if __name__ == '__main__':
    main()
