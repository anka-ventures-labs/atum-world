"""One sheet of drawn hair for everybody: python hairs.py [FILE.png] writes library/textures/strands_*.webp, or only the picture.

A hair is 0.07 mm thick. Locks that each had a picture of their own, 48 pixels for a centimetre, could show hairs of half a millimetre, 23 to a lock: slabs with a comb at the end.
Sixteen pictures that all locks of all heads share are fine enough for hairs of their own width, a hundred to a lock, and are one file of 2048 where every head had one of 4096.

What makes it hair at arm's length, where no single one can be seen, is that hairs keep together: a lock is some tufts, a tuft some strands, a strand some hairs, each drawn
together towards its end, each a little lighter or darker as a whole, and the lower ones in the shade of the upper. Told apart on all three scales, it still is hair three mips further down.

The sheet has no colour: red, green and blue are how light a place is beside its lock (linear 0.5 is the lock's own), alpha is cover. The colour comes with the lock, corner by corner
(groom.py, `fine`; person.gdshaderinc, `strands`). Roots are at the top. KINDS says which picture is for what and how broad a lock it is drawn for.
"""
import numpy as np

SIDE, WIDE, TALL = 2048, 256, 1024
THICK = .000085          # metres: a hair of dark, straight kind, and a little for what a camera spreads
# name: how many pictures, how broad such a lock is in metres, tufts, strands to a tuft, hairs to a strand, where the first ends, how far hairs of one tuft draw together, how much of the width it fills at its root
KINDS = {'lock': (5, .0125, (4, 5), (6, 8), (8, 11), .62, .80, .86), 'open': (4, .0115, (3, 5), (4, 6), (5, 8), .45, .85, .84), 'wisp': (3, .0070, (1, 3), (3, 5), (5, 7), .45, .93, .55), 'single': (2, .0070, (3, 5), (1, 2), (1, 2), .55, .30, .86), 'line': (2, .0080, (6, 8), (2, 4), (3, 4), .35, .55, .88)}


def tile(kind, rng, wide=WIDE, tall=TALL):
    """Cover and tone of one picture, `tall` by `wide`."""
    from scipy.interpolate import PchipInterpolator
    _, broad, tufts, strands, hairs, first, close, full = KINDS[kind]; y = np.linspace(0, 1, tall); px = wide/broad; x = np.arange(wide)+.5; cover = np.zeros((tall, wide), np.float32); tone = np.ones((tall, wide), np.float32)
    drift = lambda size, knots: PchipInterpolator(np.linspace(0, 1, knots), np.r_[0, rng.normal(0, size, knots-1)])(y); pull = lambda much, late: much*np.clip((y-late)/(1-late), 0, 1)**1.35
    count = rng.integers(*tufts, endpoint=True); middle = wide/2+drift(wide*.012, 4); all_ = []; own_ = {'lock': .30, 'open': .30, 'wisp': .24, 'single': .12, 'line': .18}[kind]
    for t in range(count):
        at = ((t+rng.uniform(.25, .75))/count-.5)*wide*full; to = at*rng.uniform(.70, 1.0); long_ = rng.uniform(first+.15, 1.) if t else 1.; tuft = middle+at+(to-at)*y**1.5+drift(wide*.020, 5); light = rng.normal(0, own_); high = rng.random(); n = rng.integers(*strands, endpoint=True)
        for s in range(n):
            off = ((s+rng.uniform(.1, .9))/n-.5)*wide*full/count*1.25; strand = off*(1-pull(close*rng.uniform(.8, 1.), rng.uniform(.05, .35)))+drift(wide*.012, 5); light_s = light+rng.normal(0, own_*.8); m = rng.integers(*hairs, endpoint=True); high_s = high+rng.normal(0, .35)
            for _ in range(m):
                fine = rng.normal(0, wide*full/count/n*.42)*(1-pull(close*rng.uniform(.6, 1.), rng.uniform(.1, .5)))+drift(wide*.007, 7); end = np.clip(long_*(1-(1-first)*rng.random()**2.2*.6), first*.8, 1.); start = rng.uniform(0, .20 if kind == 'line' else .05)
                w = THICK*px*rng.uniform(.75, 1.25)*np.clip((end-y)/.30, 0, 1)**.8*np.clip((y-start)/.05, 0, 1)**.7; all_.append((high_s+rng.normal(0, .25), tuft+strand+fine, w, np.exp(light_s+rng.normal(0, own_))*(1+.10*np.sin(6.283*(y*rng.uniform(.5, 1.5)+rng.random())))))
    all_.sort(key=lambda q: q[0]); last = max(len(all_)-1, 1)
    for i, (_, c, w, own) in enumerate(all_):          # from the deepest to the topmost, each in the shade of what comes after it
        out = np.abs(c/wide*2-1)/(1-8/wide); c = wide/2+np.sign(c-wide/2)*(wide/2-4)*np.where(out > .8, .8+.19*np.tanh((out-.8)/.2), out)          # one that strays bends back before the border: cut off there it was a straight edge
        lo = np.clip(np.floor(c-3).astype(int), 0, wide-1); k = np.clip(lo[:, None]+np.arange(8), 0, wide-1); on = np.clip(w[:, None]/2+.5-np.abs(x[k]-c[:, None]), 0, 1)*np.minimum(1, w[:, None]/.9); r = np.arange(tall)[:, None]
        deep = .32+.68*(i/last)**.8 if kind not in ('single', 'line') else 1.; tone[r, k] = tone[r, k]*(1-on)+(own*deep)[:, None]*on; cover[r, k] = 1-(1-cover[r, k])*(1-on)
    return cover, tone


def names():
    """The kind of each picture of the sheet, in order: eight to a row."""
    return [k for k, v in KINDS.items() for _ in range(v[0])]


def corner(i):
    """Left, top, right and bottom of picture i in texture coordinates, a pixel and a half inside its border."""
    x, y = i % (SIDE//WIDE)*WIDE, i//(SIDE//WIDE)*TALL; return (x+1.5)/SIDE, (y+1.5)/SIDE, (x+WIDE-1.5)/SIDE, (y+TALL-1.5)/SIDE


def sheet(seed=5):
    """The whole sheet, (SIDE, SIDE, 4) from 0 to 1, tone in linear light. Where nothing is drawn stands the tone of the nearest hair: a mip mixes it in."""
    import cv2
    rng = np.random.default_rng(seed); out = np.zeros((SIDE, SIDE, 4), np.float32)
    for i, k in enumerate(names()):
        a, t = tile(k, rng); t = t/max(float((t*a).sum()/a.sum()), 1e-6); s = (9, 31, 121); m = sum(cv2.GaussianBlur(a, (0, 0), q/3)/q for q in s); t = np.where(a > .02, t, sum(cv2.GaussianBlur(t*a, (0, 0), q/3)/q for q in s)/np.maximum(m, 1e-6)); t[m < 1e-5] = 1.
        x, y = i % (SIDE//WIDE)*WIDE, i//(SIDE//WIDE)*TALL; out[y:y+TALL, x:x+WIDE, :3] = (t*.5)[..., None]; out[y:y+TALL, x:x+WIDE, 3] = a
    return out


def picture():
    a = sheet().clip(0, 1); a[..., :3] = np.where(a[..., :3] <= .0031308, a[..., :3]*12.92, 1.055*np.maximum(a[..., :3], 1e-9)**(1/2.4)-.055); return (a*255).round().astype(np.uint8)


def covered():
    """A place of the sheet that is all hair, as texture coordinates that count downwards, and its tone in linear light beside the lock's own. For what is no hair, as the band round a tail: all of it is drawn with that one point."""
    a = sheet(); m = np.array([[a[j-2:j+3, i-2:i+3, 3].min() for i in range(20, WIDE-20, 3)] for j in range(60, 420, 4)]); j, i = np.unravel_index(m.argmax(), m.shape); y, x = 60+4*j, 20+3*i; return (x+.5)/SIDE, (y+.5)/SIDE, float(a[y, x, 0]*2)


if __name__ == '__main__':
    import sys; from PIL import Image
    if len(sys.argv) > 1: Image.fromarray(picture()).save(sys.argv[1])
    else: import library; library.strand_textures()
