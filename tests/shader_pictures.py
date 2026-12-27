#!/usr/bin/env python3
"""No shader may have more pictures of its own than a browser leaves it.

WebGL gives a surface sixteen, and Godot's simple renderer counts its own from the end: sky, the sun's shadow, those of lamps, probes, the screen. Beyond that the shader does
not compile there and the surface is plain grey, which only the browser's console says. Several pictures of a kind go into one with display/stack.gd.
"""
import re
import sys
from shader_names import ROOT, parts

# The house fronts have eleven and are drawn in Chrome, with the sun's shadow. The ground had sixteen and was grey (28 December 2026).
MOST = 11


def pictures(path):
    text = ''.join(parts(path).values())
    return sum(int(many or 1) for many in re.findall(r'\buniform\s+(?:(?:lowp|mediump|highp)\s+)?u?i?sampler\w+\s+\w+\s*(?:\[(\d+)\])?', text))


if __name__ == '__main__':
    rows = sorted(((pictures(p), str(p.relative_to(ROOT))) for p in ROOT.rglob('*.gdshader')), reverse=True)
    if '--all' in sys.argv:
        for row in rows: print(*row)
    bad = [f'{name}: {n}' for n, name in rows if n > MOST]
    assert rows, 'No shaders?'
    sys.exit(f'More than {MOST} pictures: ' + ', '.join(bad) if bad else None)
