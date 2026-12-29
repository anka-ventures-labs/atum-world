"""Load a captured scan: metres, y up, facing +z. Cached as npz."""
import numpy as np,os,sys,json
from PIL import Image
from trimath import normals
Image.MAX_IMAGE_PIXELS=None
ROOT=os.path.join(os.environ.get('ATUM_HUMANS') or os.path.expanduser('~/.local/share/atum-world/humans'),'')
HERE=os.path.dirname(os.path.abspath(__file__)); WORK=ROOT+'work/'
if os.path.isdir(WORK): os.chdir(WORK)          # models, pictures of progress and downloaded files live here
def noted(key, **what):
    """Keeps in KEY/fitted.json how close a step came: proof.py holds everybody to it."""
    p=ROOT+key+'/fitted.json'; d=json.load(open(p)) if os.path.exists(p) else {}; d.update({k.replace('__',', ').replace('_',' '):round(float(v),3) for k,v in what.items()}); json.dump(d,open(p,'w'),indent=1)
def settings(key): return json.load(open(f'{HERE}/{key}.json'))
def load(key,stem):
    c=ROOT+key+'/scan.npz'
    if not os.path.exists(c):
        v=[];t=[];f=[];g=[]
        for l in open(ROOT+f'{key}/{stem}.obj'):
            if l[:2]=='v ': v.append(l.split()[1:4])
            elif l[:3]=='vt ': t.append(l.split()[1:3])
            elif l[:2]=='f ':
                q=[a.split('/') for a in l.split()[1:]]; assert len(q)==3; f.append([a[0] for a in q]); g.append([a[1] for a in q])
        v=np.array(v,np.float64); v=np.stack([-v[:,0],v[:,2],v[:,1]],1)   # z up, facing +y -> y up, facing +z
        np.savez(c,v=v.astype(np.float32),t=np.array(t,np.float32),f=np.array(f,np.int32)-1,g=np.array(g,np.int32)-1)
    d=np.load(c); return d['v'],d['f'],d['t'],d['g']
def whom(people):
    """Of the people in library.json those that ATUM_ONLY names (lead,nell), or all: a new person need not wait for everybody else to be dressed again."""
    only=[k for k in os.environ.get('ATUM_ONLY','').split(',') if k]; return {k:v for k,v in people.items() if not only or k in only}
# The colour of a surface at its points, and which points share an edge: what hair.py asks of a labelled surface.
def vcolor(key,v,f,t,g):
    im=np.asarray(Image.open(ROOT+key+'/color8k.jpg')); h,w=im.shape[:2]
    uv=np.zeros((len(v),2)); uv[f.ravel()]=t[g.ravel()]
    x=(uv[:,0]*w).astype(int).clip(1,w-2); y=((1-uv[:,1])*h).astype(int).clip(1,h-2)
    return np.mean([im[y+a,x+b] for a in(-1,0,1) for b in(-1,0,1)],0)/255
def adj(f,n):
    import scipy.sparse as sp
    e=np.vstack([f[:,[0,1]],f[:,[1,2]],f[:,[2,0]]]); a=sp.coo_matrix((np.ones(len(e)),(e[:,0],e[:,1])),(n,n)).tocsr(); return ((a+a.T)>0).astype(np.float32)
