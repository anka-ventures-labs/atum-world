"""Where the cameras of a face's pictures really stood, read off the skin: one picture is laid on the head, looked at from where another
was taken, and must come to lie on it. How far each patch of skin lands from itself is how wrong shape or camera are.

An outline alone does not say it: a camera that is free to turn makes a head that is too broad look right (LESSONS.md, 30 December 2026).

    python lay.py NAME      the finished head of NAME: skin off by so many mm in the second and third picture, as fitted and at the best angle

A camera is a dict r (3 by 3), t (the pixel where `top` lies), s (pixels to a metre there), as picture.py has them; `far` is its distance.
About five seconds a picture. It needs texture that both pictures show: a face without spots, brows or lips in sight says nothing, and hair moves.
"""
import numpy as np, cv2


def rays(cam, top, far, shape, x0=0):
    """Eye and the way through each pixel, in the frame of the head."""
    h, w = shape; x, y = np.meshgrid(np.arange(w)+x0, np.arange(h)); s = cam['s']*far; d = np.stack([(x-cam['t'][0])/s, -(y-cam['t'][1])/s, -np.ones(x.shape)], -1)@cam['r']
    return np.asarray(top, float)+np.array([0, 0, far])@cam['r'], d


def onto(P, cam, top, far):
    q = (P-top)@cam['r'].T; k = far/(far-q[..., 2]); return np.stack([cam['t'][0]+q[..., 0]*k*cam['s'], cam['t'][1]-q[..., 1]*k*cam['s']], -1)


class Head:
    """A surface that can be asked what a camera sees of it."""
    def __init__(self, X, F):
        from embreex.rtcore_scene import EmbreeScene; from embreex.mesh_construction import TriangleMesh
        self.X, self.F = np.asarray(X, float), np.asarray(F, np.int64); self.scene = EmbreeScene(); TriangleMesh(self.scene, self.X[self.F].astype(np.float32))

    def sight(self, eye, way):
        """What lies first along each way: whether anything does, and the place."""
        w = way.reshape(-1, 3); o = np.broadcast_to(eye, w.shape); h = self.scene.run(np.ascontiguousarray(o, np.float32), np.ascontiguousarray(w, np.float32), output=True); on = h['primID'] >= 0
        P = o+w*np.where(on, h['tfar'], 0)[:, None]; return on.reshape(way.shape[:-1]), P.reshape(way.shape)

    def seen(self, cam, top, far, shape, x0=0): return self.sight(*rays(cam, top, far, shape, x0))


def laid(head, img, skin, one, other, top, far, shape, x0=0, slack=.003):
    """Picture `img` (taken by `one`, its skin marked in `skin`, both of the whole file) as `other` would see it on the head: the picture, where it shows skin, and the places."""
    on, P = head.seen(other, top, far, shape, x0); p = onto(P, one, top, far).astype(np.float32); eye = np.asarray(top, float)+np.array([0, 0, far])@one['r']
    hit, Q = head.sight(eye, P-eye); see = on & hit & (np.linalg.norm(Q-P, axis=-1) < slack) & (cv2.remap(skin.astype(np.uint8), p[..., 0], p[..., 1], cv2.INTER_NEAREST) > 0)
    return cv2.remap(img, p[..., 0], p[..., 1], cv2.INTER_CUBIC), see, P


def plain(img, wide=12):
    """Only what is small in it: light differs from one picture to the next, spots and edges do not."""
    y = cv2.cvtColor(img, cv2.COLOR_BGR2GRAY).astype(np.float32); return np.clip(128+(y-cv2.GaussianBlur(y, (0, 0), wide))*2.2, 0, 255).astype(np.uint8)


def drift(a, b, see, skin):
    """How far each pixel of `a`, one picture laid on the head, has to go to its like in `b`, and which of them to believe: skin in both, with something to see there."""
    flow = cv2.DISOpticalFlow_create(cv2.DISOPTICAL_FLOW_PRESET_MEDIUM); flow.setFinestScale(0); on = cv2.erode((see & skin).astype(np.uint8), np.ones((7, 7))) > 0; pa, pb = plain(np.where(see[..., None], a, b)), plain(b); f = flow.calc(pa, pb, None)
    edge = cv2.GaussianBlur(np.hypot(cv2.Sobel(pb.astype(np.float32), 5, 1, 0), cv2.Sobel(pb.astype(np.float32), 5, 0, 1)), (0, 0), 3); return f, on & (edge > np.median(edge[on])) if on.any() else on


def off(head, imgs, skins, cuts, cams, i, top, far):
    """Millimetres that the first picture lands off the i-th: the middle, nine tenths, and how many pixels say so."""
    part = slice(cuts[i], cuts[i+1]); b = imgs[:, part].copy(); g, see, _ = laid(head, imgs, skins & cut_(skins.shape, cuts, 0), cams[0], cams[i], top, far, b.shape[:2], cuts[i]); f, k = drift(g, b, see, skins[:, part])
    if k.sum() < 400: return float('nan'), float('nan'), int(k.sum())
    m = np.linalg.norm(f[k], axis=1)/cams[i]['s']*1000; return float(np.median(m)), float(np.quantile(m, .9)), int(k.sum())


def cut_(shape, cuts, i): o = np.zeros(shape, bool); o[:, cuts[i]:cuts[i+1]] = True; return o


def angle(head, imgs, skins, cuts, cams, i, top, far, rounds=5, size=.006, line=None):
    """The i-th camera, turned, shifted and sized until the first picture lies on the i-th. The head stays as it is. `size`: how much it may grow by, about; how near a camera stood and how large
    somebody is look alike. `line`: points of the outline in that picture, and the way out at each. For a profile, where a cheek alone hardly says how far a head nods; not for three quarters,
    where the outline is what a wrong cheek spoils. Gives the camera that was given where too little skin is seen by both, or where nothing gets better."""
    from scipy.optimize import least_squares
    part = slice(cuts[i], cuts[i+1]); b = imgs[:, part].copy(); first = skins & cut_(skins.shape, cuts, 0); now = dict(r=np.asarray(cams[i]['r'], float), t=np.asarray(cams[i]['t'], float), s=float(cams[i]['s'])); s0 = now['s']; best, least = now, np.inf; rng = np.random.default_rng(0)
    for n in range(rounds+1):
        g, see, P = laid(head, imgs, first, cams[0], now, top, far, b.shape[:2], cuts[i]); f, k = drift(g, b, see, skins[:, part])
        if k.sum() < 400: return dict(best)
        e = float(np.median(np.linalg.norm(f[k], axis=1)))
        if e < least: best, least = now, e
        if n == rounds: return dict(best)
        y, x = np.where(k); o = rng.permutation(len(y))[:5000]; y, x = y[o], x[o]; Q = P[y, x]; want = np.c_[x+cuts[i], y]+f[y, x]; R0, t0, s_ = now['r'], now['t'], now['s']
        rim = edge(head, now, top, far, b.shape[:2], cuts[i], line) if line is not None else None; turned = lambda z: dict(r=cv2.Rodrigues(np.asarray(z[:3], float))[0]@R0, t=t0+z[3:5]*10, s=s_*np.exp(z[5]))
        z = least_squares(lambda z: np.r_[(onto(Q, turned(z), top, far)-want).ravel()/np.sqrt(len(Q)), np.log(turned(z)['s']/s0)/size, *([] if rim is None else [((onto(rim[0], turned(z), top, far)-rim[1])*rim[2]).sum(1)/np.sqrt(len(rim[1]))])], np.zeros(6), loss='soft_l1', x_scale=[.02, .02, .02, .2, .2, .01]).x; now = turned(z)


def edge(head, cam, top, far, shape, x0, line, reach=25):
    """The places of a head that make its outline for a camera, each with the point of `line` that it should lie on and the way out there."""
    from scipy.spatial import cKDTree
    on, P = head.seen(cam, top, far, shape, x0); c = max(cv2.findContours(on.astype(np.uint8), cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_NONE)[0], key=len)[:, 0]; d, j = cKDTree(c+[x0, 0]).query(line[0]); k = d < reach
    return P[c[j[k], 1], c[j[k], 0]], line[0][k], line[1][k]


def degrees(a, b):
    """The turn between two cameras."""
    return float(np.degrees(np.arccos(np.clip((np.trace(np.asarray(a['r'], float)@np.asarray(b['r'], float).T)-1)/2, -1, 1))))


def bare(a, cuts):
    """Where somebody's face is bare skin in the pictures: no hair nor what lies close to it, no cloth, no wall. BGR."""
    import hairmask; out = np.zeros(a.shape[:2], bool)
    for i in range(3): q = a[:, cuts[i]:cuts[i+1], ::-1].astype(np.float32); P = hairmask.classes(q); out[:, cuts[i]:cuts[i+1]] = (P[..., hairmask.FACE] > .5) & (cv2.dilate((hairmask.hair(q, P) > .4).astype(np.uint8), np.ones((9, 9))) == 0)
    return out


def finished(NAME):
    """The finished head of somebody with everything that this needs: head, picture, where its three parts begin, bare skin, cameras, top, far."""
    from picture import panels, ROOT
    Z = np.load(ROOT+NAME+'/face_fit.npz'); W = np.load(ROOT+NAME+'/wrap.npz', allow_pickle=True); X = W['X']+[0, float(W['low']), 0]; a, cut, _ = panels(ROOT+f'pictures/{NAME}/face.png'); F = W['F'].astype(int)
    return Head(X, F[np.isin(W['part'], ['head', 'neck'])[F].all(1)]), a, bare(a, cut), cut, [dict(r=Z[f'r{i}'].astype(float), t=Z[f't{i}'].astype(float), s=float(Z[f's{i}'])) for i in range(3)], Z['top'].astype(float), float(Z['far'])


if __name__ == '__main__':
    import sys
    H, a, skin, cut, cams, top, far = finished(sys.argv[1])
    for i, n in ((1, 'three quarters'), (2, 'profile')):
        c = angle(H, a, skin, cut, cams, i, top, far); p, q = off(H, a, skin, cut, cams, i, top, far), off(H, a, skin, cut, [cams[0], c, c], i, top, far)
        print('%s %s: skin off by %.2f mm, nine tenths within %.2f; at the best angle, %.1f degrees from there, %.2f and %.2f' % (sys.argv[1], n, p[0], p[1], degrees(cams[i], c), q[0], q[1]))
