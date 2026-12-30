"""tools/people: nothing asks for a tool that is not there.

The tools are scripts that import each other with `from x import *` and run each other by file name, so taking
one out can leave another broken until somebody runs that step. This reads them without running them. Standard
library only: it holds on a machine that has none of their packages.

python3 tests/people_imports.py [FOLDER]     FOLDER in place of tools/people, to see it fail
"""
import ast
import os
import re
import sys

HERE = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'tools', 'people')
# What the tools import from outside this folder. A new package goes in here; a name that is neither here, nor a
# tool, nor in the standard library is a tool that was taken out or never written.
OUTSIDE = {'PIL', 'assets', 'bpy', 'cv2', 'embreex', 'fast_simplification', 'gnm', 'igl', 'mediapipe', 'mhr', 'moderngl', 'numpy', 'people', 'pyarrow',
           'pygarment', 'pymeshlab', 'requests', 'scipy', 'tools', 'torch', 'vehicles', 'warp', 'xatlas', 'yaml'}

tools = {f[:-3] for f in os.listdir(HERE) if f.endswith('.py')}
scripts = {f for d in (os.path.join(HERE, 'godot'), os.path.dirname(os.path.abspath(__file__))) if os.path.isdir(d) for f in os.listdir(d)}          # the tools' own, and tests that proof.py names
wrong, read = [], 0
for name in sorted(tools):
    text = open(os.path.join(HERE, name+'.py'), encoding='utf-8').read(); read += 1
    for node in ast.walk(ast.parse(text)):
        asked = [a.name for a in node.names] if isinstance(node, ast.Import) else [node.module] if isinstance(node, ast.ImportFrom) and node.module and not node.level else []
        for a in asked:
            a = a.split('.')[0]
            if a not in tools and a not in OUTSIDE and a not in sys.stdlib_module_names: wrong.append(f'{name}.py imports {a}, which is no tool here and no known package')
        # a tool run by its file name, as make.py does: 'hair.py', or a script for Godot: 'pack.gd'
        if isinstance(node, ast.Constant) and isinstance(node.value, str):
            if re.fullmatch(r'[a-z_]+\.py', node.value) and node.value[:-3] not in tools: wrong.append(f'{name}.py runs {node.value}, which is not here')
            if re.fullmatch(r'[a-z_]+\.gd', node.value) and node.value not in scripts: wrong.append(f'{name}.py names {node.value}, which is neither in godot/ nor a test')
for name in sorted(f for f in os.listdir(HERE) if f.endswith('.sh')):
    for a in re.findall(r'\b([a-z_]+)\.py\b', re.sub(r'#.*', '', open(os.path.join(HERE, name), encoding='utf-8').read())):
        if a not in tools: wrong.append(f'{name} runs {a}.py, which is not here')
if wrong:
    print('\n'.join(sorted(set(wrong)))); sys.exit(1)
assert read > 40, f'only {read} tools were read in {HERE}'
print(f'PEOPLE IMPORTS OK: {read} tools')
