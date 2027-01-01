#!/usr/bin/env python3
"""No shader may have more pictures of its own than a browser leaves it.

WebGL gives a surface sixteen, and Godot's simple renderer counts its own from the end: sky, the sun's shadow, those of lamps, probes, the screen. Beyond that the shader does
not compile there and the surface is plain grey, which only the browser's console says. Several pictures of a kind go into one with display/stack.gd.
"""
import re
import sys
from shader_names import ROOT, text_of

# The house fronts have eleven and are drawn in Chrome, with the sun's shadow. The ground had sixteen and was grey (28 December 2026).
MOST = 11


SIMPLE = 'RENDERER_COMPATIBILITY'


def left(text, renderer=SIMPLE):
    """What a renderer reads of a text: the other side of `#if CURRENT_RENDERER` is no part of its program. Both sides of every other question count."""
    out, stack = [], []
    for line in text.split('\n'):
        word = line.split()[0] if line.split() else ''
        if word in ('#if', '#ifdef', '#ifndef'):
            asked = re.fullmatch(r'#if\s+CURRENT_RENDERER\s*(==|!=)\s*(RENDERER_\w+)', line.strip())
            stack.append(None if not asked else (asked[2] == renderer) == (asked[1] == '=='))
        elif word == '#else': stack[-1] = None if stack[-1] is None else not stack[-1]
        elif word == '#elif': stack[-1] = None
        elif word == '#endif': stack.pop()
        elif False not in stack: out.append(line)
    assert not stack, 'An #if without its end'
    return '\n'.join(out)


def program(path, renderer=SIMPLE, seen=None):
    """A shader and all that it includes there, each once."""
    seen = {} if seen is None else seen
    path = path.resolve()
    if path not in seen:
        seen[path] = left(text_of(path), renderer)
        for name in re.findall(r'#include\s+"([^"]+)"', seen[path]):
            found = ROOT / name.split('anka_world/', 1)[1] if name.startswith('res://') else path.parent / name
            if found.exists(): program(found, renderer, seen)
    return ''.join(seen.values())


def pictures(path):
    text = program(path)
    return sum(int(many or 1) for many in re.findall(r'\buniform\s+(?:(?:lowp|mediump|highp)\s+)?u?i?sampler\w+\s+\w+\s*(?:\[(\d+)\])?', text))


if __name__ == '__main__':
    asked = 'a\n#if CURRENT_RENDERER != RENDERER_COMPATIBILITY\nb\n#ifdef X\nc\n#endif\n#else\nd\n#endif\n#ifdef Y\ne\n#else\nf\n#endif'
    assert left(asked).split() == list('adef') and left(asked, 'RENDERER_FORWARD_PLUS').split() == list('abcef')
    # Rooms and guests behind the panes are what the browser does without, and nobody else.
    for name in ('cell', 'shell'):
        front = ROOT / f'fronts/{name}.gdshader'
        for key in ('anka_front_rooms;', 'anka_front_guests;'):
            said = [re.sub(r'\s*:[^;]*', '', program(front, one)) for one in (SIMPLE, 'RENDERER_FORWARD_PLUS')]
            assert [key in one for one in said] == [False, True], f'{name}: {key}'
    rows = sorted(((pictures(p), str(p.relative_to(ROOT))) for p in ROOT.rglob('*.gdshader')), reverse=True)
    if '--all' in sys.argv:
        for row in rows: print(*row)
    bad = [f'{name}: {n}' for n, name in rows if n > MOST]
    assert rows, 'No shaders?'
    sys.exit(f'More than {MOST} pictures: ' + ', '.join(bad) if bad else None)
