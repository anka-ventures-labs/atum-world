"""Somebody's face as each renderer draws it, beside the picture it was made from: python tiers.py NAME [SCALE] [again]

A game is seen through two renderers: the full one of an app, and the simple one of a browser (Compatibility, which WebGL 2
follows). Nobody is finished who was looked at in one of them. This draws the head of `make.py`'s `draw` step through the camera that
was solved for the picture, and measures it against the picture at the same places of the face:

  skin      how far the colour of forehead and cheeks is from the picture's, as a difference in CIE Lab (2 is hard to see, 10 is another person)
  whites    how light the white of an eye is beside the cheek, and how much redder than blue. Lighter and colder than the picture is a stare
  modelling how far light and shade go apart across the face, at the size of a cheek. Less than the picture is flat, more is hard
  detail    how much the skin varies at the size of pores and fine lines, of what the picture shows. Far below 1 is wax

`full` is the full renderer. `page` is a page in a browser: page.py packs the stage for the web and draws it in a Chromium, with
what tools/play/web/renderer.js mends on the way to the graphics card. That is what somebody who plays in a browser sees, and it
takes a quarter of an hour without a graphics card. `simple` is the simple renderer of a desktop, with shaders turned as a build for
a browser turns them: a minute, and NOT what a page shows. A desktop adds a sun that casts a shadow to the sky's light as a screen
shows colours, which a page mends; so in that column the sun casts no shadow, which makes a desktop add them as a page does: right in
colour, and without the shade of chin and hair that a page has. It says quickly whether somebody can be drawn there at all.

Environment: ATUM_HUMANS; STAGE, a project with addons/anka_world, and GODOT_FULL, a command that starts Godot 4 with its full
renderer; STAGE_WEB, a copy of the project whose shaders display/simple_files.gd has turned, with GODOT_WEB, a command for the
simple renderer, and, for the page, WEB_TEMPLATE and GODOT as page.py wants them. A column whose things are missing is left out.
NAME/drawn/head.json must be there: make.py NAME from draw to draw. SCALE (2) draws that many times the pixels of make.py's head.
`again` draws nothing and measures what was drawn the last time, whichever columns are there.

Writes NAME/tiers.png (picture, then the columns; front and three quarters, eyes at one place and one size) and NAME/tiers.json.
Without a graphics card everything runs on software drivers: the picture is the same, the time is not.
"""
import json
import os
import shutil
import subprocess
import sys
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
EYES = (33, 133), (263, 362)          # the corners of each eye among MediaPipe's 478 points
LIDS = ((33, 7, 163, 144, 145, 153, 154, 155, 133, 173, 157, 158, 159, 160, 161, 246), (263, 249, 390, 373, 374, 380, 381, 382, 362, 398, 384, 385, 386, 387, 388, 466))
IRIS = ((468, 469, 470, 471, 472), (473, 474, 475, 476, 477))
OVAL = (10, 338, 297, 332, 284, 251, 389, 356, 454, 323, 361, 288, 397, 365, 379, 378, 400, 377, 152, 148, 176, 149, 150, 136, 172, 58, 132, 93, 234, 127, 162, 21, 54, 103, 67, 109)
SKIN = (151, 50, 280)          # middle of the forehead, both cheeks
APART = 63.          # millimetres between the middles of the eyes, as features.py takes them
FINE = .5          # millimetres to a pixel at which faces are compared


def lab(rgb):
    """CIE Lab (D65) of sRGB colours from 0 to 255."""
    c = np.asarray(rgb, float)/255; c = np.where(c > .04045, ((c+.055)/1.055)**2.4, c/12.92); x = c@np.array([[.4124, .3576, .1805], [.2126, .7152, .0722], [.0193, .1192, .9505]]).T/[.95047, 1., 1.08883]
    f = np.where(x > .008856, np.cbrt(x), 7.787*x+16/116); return np.stack([116*f[..., 1]-16, 500*(f[..., 0]-f[..., 1]), 200*(f[..., 1]-f[..., 2])], -1)


def level(img, marks, reach=(110, 120, 170)):
    """One face out of a picture, upright, the eyes at one place and FINE millimetres to a pixel: the picture and its marks. `reach`: millimetres to each side, above and below the eyes."""
    import cv2
    a, b = marks[list(EYES[0])].mean(0), marks[list(EYES[1])].mean(0); d = b-a; k = APART/np.linalg.norm(d)/FINE; c, s = d/np.linalg.norm(d); R = k*np.array([[c, s], [-s, c]]); at = np.array([reach[0], reach[1]])/FINE; t = at-R@((a+b)/2)
    size = (int(2*reach[0]/FINE), int((reach[1]+reach[2])/FINE)); out = cv2.warpAffine(img, np.hstack([R, t[:, None]]), size, flags=cv2.INTER_AREA if k < 1 else cv2.INTER_CUBIC, borderMode=cv2.BORDER_REPLICATE); return out, marks@R.T+t


def measured(face, marks):
    """What is asked of a face that level() has laid out: name -> number. `face` is RGB from 0 to 255."""
    import cv2
    h, w = face.shape[:2]; Y = face.astype(np.float32)@np.array([.2126, .7152, .0722], np.float32); yy, xx = np.mgrid[0:h, 0:w]
    disc = lambda p, mm: (xx-p[0])**2+(yy-p[1])**2 < (mm/FINE)**2
    poly = lambda ids: cv2.fillPoly(np.zeros((h, w), np.uint8), [marks[list(ids)].round().astype(np.int32)], 1) > 0
    inside = cv2.erode(poly(OVAL).astype(np.uint8), np.ones((9, 9), np.uint8)) > 0; skin = [disc(marks[i], 9.) & inside for i in SKIN]; cheeks = skin[1] | skin[2]; all_ = skin[0] | cheeks
    # A strand of the fringe across the forehead is no detail of skin, though it is the finest there: it made .28 of the picture's detail .71. What is far darker than the skin round it goes, with a millimetre beside it
    strand = cv2.dilate((Y < .72*np.median(Y[cheeks])).astype(np.uint8), np.ones((5, 5), np.uint8)) > 0; all_ = all_ & ~strand if (all_ & ~strand).sum() > .2*all_.sum() else all_
    whites, warm = [], []
    for lids, iris in zip(LIDS, IRIS):
        # Between the lids and outside the iris lie lashes, rims and corners too, and in a small picture they are most of it: the lightest fifth is the white itself.
        ring = np.linalg.norm(marks[list(iris[1:])]-marks[iris[0]], axis=1).mean(); white = poly(lids) & ~disc(marks[iris[0]], ring*1.25*FINE)
        if white.sum() > 12: top = Y[white] >= np.quantile(Y[white], .8); whites.append(float(np.median(Y[white][top]))); warm.append(float(np.median(face[white][top][:, 0]/np.maximum(face[white][top][:, 2], 1.))))
    oval = cv2.erode(poly(OVAL).astype(np.uint8), np.ones((15, 15), np.uint8)) > 0; broad = cv2.GaussianBlur(Y, (0, 0), 3./FINE); lo, hi = np.quantile(broad[oval], [.1, .9])
    keep = 1.-strand.astype(np.float32); fine = Y-cv2.GaussianBlur(Y*keep, (0, 0), 1.5/FINE)/np.maximum(cv2.GaussianBlur(keep, (0, 0), 1.5/FINE), 1e-3)          # a strand darkens nothing beside it either
    return {'skin': [float(v) for v in np.median(face[all_], 0)], 'whites': float(np.mean(whites)/max(np.median(Y[cheeks]), 1.)) if whites else float('nan'),
            'warmth': float(np.mean(warm)) if warm else float('nan'),
            'modelling': float((hi-lo)/max(np.median(broad[oval]), 1.)), 'detail': float(fine[all_].std())}


def beside(a, b):
    """The drawn face `a` against the picture `b`, both as measured() gave them: skin as a difference in Lab, detail as a share, the rest as they are with the picture's in brackets."""
    return {'skin': float(np.linalg.norm(lab(a['skin'])-lab(b['skin']))), 'whites': [a['whites'], b['whites']], 'warmth': [a['warmth'], b['warmth']], 'modelling': [a['modelling'], b['modelling']], 'detail': a['detail']/max(b['detail'], 1e-6)}


def whites(taken, marks, drawing, found, views=(0, 1)):
    """How light the white of the eyes is beside the cheek, in a picture and in a drawing of it: (picture, drawn), the middle of those of
    `views` in which a face was found in both. `taken`, `drawing`: RGB; `marks`, `found`: their 478 points for each view, or None."""
    both = [(measured(*level(taken, marks[i]))['whites'], measured(*level(drawing, found[i]))['whites']) for i in views if marks[i] is not None and found[i] is not None]
    both = [q for q in both if np.isfinite(q).all()]; return tuple(float(v) for v in np.mean(both, 0)) if both else (float('nan'), float('nan'))


def said(name, view, m):
    return '%-7s %-15s skin %4.1f off   whites %.2f (%.2f), red to blue %.2f (%.2f)   modelling %.2f (%.2f)   detail %.2f of the picture' % (name, view, m['skin'], *m['whites'], *m['warmth'], *m['modelling'], m['detail'])


def drawn(godot, stage, spec, into):
    """Runs stage.gd with one renderer. Gives the picture it wrote, or says why there is none."""
    os.makedirs(into, exist_ok=True); json.dump(spec, open(into+'/head.json', 'w')); screen = ['xvfb-run', '-a'] if not os.environ.get('DISPLAY') and shutil.which('xvfb-run') else []
    q = subprocess.run([*screen, *godot.split(), '--audio-driver', 'Dummy', '--path', stage, '--script', os.path.join(HERE, 'godot', 'stage.gd'), '--', ROOT+'library', 'game', into+'/head.json', into], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, errors='replace').stdout
    bad = [l for l in q.split('\n') if l.startswith(('ERROR', 'SCRIPT ERROR', 'SHADER ERROR'))]
    if bad or not os.path.exists(into+'/head.png'): raise SystemExit(f'{godot}: '+(bad[0] if bad else 'nothing was drawn')+'\n'+q[-1500:])
    return into+'/head.png'


if __name__ == '__main__':
    if len(sys.argv) < 2: raise SystemExit(__doc__)
    import cv2
    from scan import *
    from picture import panels, landmarks
    again = 'again' in sys.argv; sys.argv = [a for a in sys.argv if a != 'again']
    NAME = sys.argv[1]; scale = float(sys.argv[2]) if len(sys.argv) > 2 else 2.; at = ROOT+NAME+'/'
    if not os.path.exists(at+'drawn/head.json'): raise SystemExit(f'there is no {NAME}/drawn/head.json: make.py {NAME} from draw to draw')
    spec = json.load(open(at+'drawn/head.json')); spec['head']['size'] = [int(v*scale) for v in spec['head']['size']]; w = spec['head']['size'][0]
    a, cut, _ = panels(ROOT+f'pictures/{NAME}/face.png', bare=False); taken = landmarks(a, cut); views = ('front', 'three quarters'); rows, out = {}, {}
    rows['picture'] = [level(a[..., ::-1].copy(), taken[i]) for i in range(2)]; mine = [measured(*r) for r in rows['picture']]
    for tier, godot, stage in (('full', os.environ.get('GODOT_FULL'), os.environ.get('STAGE')), ('simple', os.environ.get('GODOT_WEB'), os.environ.get('STAGE_WEB')), ('page', os.environ.get('WEB_TEMPLATE') and os.environ.get('GODOT'), os.environ.get('STAGE_WEB'))):
        if again and os.path.exists(at+'tiers/'+tier+'/head.png'): godot = stage = 'as drawn'
        if not godot or not stage: print('--', tier, 'left out: no', {'full': 'GODOT_FULL and STAGE', 'simple': 'GODOT_WEB and STAGE_WEB', 'page': 'WEB_TEMPLATE, GODOT and STAGE_WEB'}[tier]); continue
        how = {'head': {**spec['head'], 'shadows': tier != 'simple'}}          # see the head of this file
        if again: d = cv2.imread(at+'tiers/'+tier+'/head.png')
        elif tier == 'page':
            import page; told = page.draw(how, at+'tiers/page'); print('   the page was drawn by', told['card'], 'and mended', told['mended']); d = cv2.imread(at+'tiers/page/head.png')
        else: d = cv2.imread(drawn(godot, stage, how, at+'tiers/'+tier))
        found = landmarks(d, [0, w, 2*w, 3*w])
        if found[0] is None or found[1] is None: raise SystemExit(f'{tier}: no face was found in what was drawn, see {at}tiers/{tier}/head.png')
        rows[tier] = [level(d[..., ::-1].copy(), found[i]) for i in range(2)]; out[tier] = {v: beside(measured(*rows[tier][i]), mine[i]) for i, v in enumerate(views)}
        for v in views: print(said(tier, v, out[tier][v]))
    sheet = np.vstack([np.hstack([np.pad(rows[t][i][0], ((0, 0), (0, 12), (0, 0))) for t in rows]) for i in range(2)]); Image.fromarray(sheet.astype(np.uint8)).save(at+'tiers.png')
    json.dump({'columns': list(rows), 'rows': list(views), 'millimetres to a pixel': FINE, 'against the picture': out}, open(at+'tiers.json', 'w'), indent=1); print('->', at+'tiers.png')
