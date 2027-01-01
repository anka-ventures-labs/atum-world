"""Finished meshes into body.glb.bin and sheet.json. `kept` reuses the traced shade. WORK/vf9asset or ASSET names the folder."""
import sys,json,os,numpy as np,tools_path,car
from pathlib import Path
from tools.vehicles import pack
from tools.vehicles.common_cars import header_liner, plate_mounts
from tools.vehicles.vf_series import Highlights, optics, side_samples
OUT=Path(os.environ.get('ASSET','asset')); OUT.mkdir(exist_ok=True,parents=True)
G=dict(car.G)
rename={'face':'machined','stop':'brake','tread':'trim','lampbed':'bed'}
H={}
for (g,m),l in G.items(): H.setdefault((g,rename.get(m,m)),[]).extend(l)
glass=lambda p,**k:dict(kind='glass',passes=p,**k)
trim=lambda c,r,m=0.,**k:dict(kind='trim',pigment=c,rough=r,metal=m,**k)
lamp=lambda c,g,**k:dict(kind='lamp',pigment=c,glow=g,**k)
white,red,amber='#f4f8ff','#ff1c10','#ff7a10'
PAINTS={'VinFast Blue':dict(pigment='#1b2b66',metal=.35,flake=.5),'Neptune Grey':dict(pigment='#45454a',metal=.5,flake=.5),'Desat Silver':dict(pigment='#85888c',metal=.65,flake=.5),'Deep Ocean':dict(pigment='#184a40',metal=.45,flake=.6),'Crimson Red':dict(pigment='#860213',metal=.25,flake=.4),'Sunset Orange':dict(pigment='#a34808',metal=.35,flake=.5),'Brahminy White':dict(pigment='#c9cac6',metal=.05,flake=.25),'Jet Black':dict(pigment='#060607',metal=.1,flake=.3)}
F=dict(paint=dict(kind='paint',**PAINTS['VinFast Blue']),windscreen=glass(.6),tint=glass(.2),lens=glass(.88,tint='#ffffff',lamp=True),
 trim=trim('#1b1c1e',.6,stipple=.7),black=trim('#070708',.2),within=trim('#060607',.92),bed=trim('#1a1b1d',.3),lampred=trim('#170203',.12),rubber=trim('#232221',.86),rim=trim('#0d0d0f',.3),machined=trim('#b4b5b6',.34,.85),metal=trim('#8d8f92',.38,1.),badge=trim('#d0d3d6',.14,1.),chrome=trim('#d0d3d6',.10,1.),satin=trim('#b9bbbd',.30,1.),mirror=trim('#f2f4f5',.02,1.),caliper=trim('#3a3b3d',.45),reflector=trim('#6a0906',.12),marker=trim('#c2500a',.15),
 drl=lamp('#c3c7cb',white),beam=lamp('#34393f',white,rough=.12),tail=lamp('#4a0705',red,rough=.2),brake=lamp('#330403',red,rough=.2),reverse=lamp('#1d1214',white,rough=.2))
F.update({'turn-'+e:lamp('#b9bcc0' if e[0]=='f' else '#3a0a06',amber,rough=.2) for e in('fl','fr','rl','rr')})
optics(F, gap=.0045)
GL=['windscreen','tint','lens']
def lit(raw,*a,_first=pack.openness,**k):
    """Paint that lies under a strip, a badge or a plate holder sees nothing, and thinning would carry its black out from under them
    in long triangles. It takes the shade of the open paint beside it. Gaps, slits and the grille stay dark: they are off the sheet."""
    out=_first(raw,*a,**k); key=('body','paint'); v,n,f,_=raw[key]; x=np.abs(v[:,:1]); q=np.c_[x,v[:,1:]].astype(float); m=n*np.c_[np.sign(v[:,:1]+1e-9),np.ones((len(v),2))]
    u,w,d=car.W.foot(q); on=(d<.0012)&((car.W.frame(u,w)[2]*m).sum(1)>.97)&(out[key]<.45); print('covered paint',on.sum(),'of',len(v))
    out[key]=pack._uncover(v,n,out[key][:,None].astype(float),on,.12)[:,0].astype(np.float32); return out
if __name__=='__main__':
    # Keep the taller rear plate below the ledge on the tailgate.
    plates = [
        dict(center=[round(float(x), 4) for x in car.front_plate], size=[.520, .110], tilt=0., front=True),
        dict(center=[0., .829, 2.574], size=[.520, .110], tilt=0., front=False),
    ]
    plate_mounts(H, plates)
    kept='kept' in sys.argv; pack.openness=lit
    if 'quick' in sys.argv: pack.openness=lambda raw,*a,**k:{}          # no traced shade: only to look at shapes
    used={m for _,m in H}; print('no finish:',used-set(F))
    H['wheel-fl','rubber']; os.makedirs(os.path.dirname(os.environ.get('TMP_BAKE','tmp/bake')) or '.',exist_ok=True)
    keep_paint = Highlights(bonnet=(.927, .975, -2.38, -1.196),
                            doors=(.853, .451, 1.168, -.945, 1.212))
    wing = (.760, .886, 1.084, -1.89, -1.30)
    held = keep_paint.held(H, wing=wing)
    # Short edges here carry the deep shadow of an undercut or a mounted part.
    # Removing them spreads the shade across the exposed panel.
    stations = np.vstack([v for v, *_ in H["body", "paint"]])
    x, y, z = stations.T
    recess = (abs(x) < .465) & (y > .685) & (y < .99) & (z > 2.41)
    fin = (abs(x) < .085) & (y > 1.55) & (z > 1.84) & (z < 2.16)
    intake = (abs(x) > .325) & (y < .410) & (z < -2.18)
    held["paint"] = np.vstack([held["paint"], car.spoiler_top, car.spoiler_bottom,
                               car.step_bends, car.mirror_seam, stations[recess | fin | intake]])
    # The B and C pillar covers curve with the panes. Their rolled edges may still thin.
    posts = [car.spoiler_bottom, car.mirror_seam, car.mirror_mount]
    for v, n, *_ in H["body", "black"]:
        keep = side_samples(v, (.54, 1.19, 1.573, .026, .244), n, .62)
        keep |= side_samples(v, (.55, 1.247, 1.592, .897, 1.395), n, .62)
        posts.append(v[keep])
    held["black"] = np.vstack(posts)
    held["turn-fr"] = car.indicator[0]
    held["turn-fl"] = car.indicator[0] * [-1, 1, 1]
    held["trim"] = np.vstack([car.blades[0], car.step_bends])
    held["within"] = np.vstack([car.frame_bends, car.step_bends, car.intake_bends])
    # Follow the outer ceramic, 45 mm beyond the clear opening.
    header = car.Q.eval(np.linspace(0., 1., 81), np.ones(81))
    header[0, 0] = 0.
    header_liner(H, held, header, rear=.049)
    # Keep the leading edge of each rear door window. Long triangles
    # from the rolled edge used to put a sharp kink into the glass.
    post = (.56, 1.16, 1.58, .100, .320)
    held["tint"] = np.vstack([v[side_samples(v, post)] for v, *_ in H["body", "tint"]])
    mirrors = dict(
        paint=dict(keep_slivers=True), tint=dict(keep_slivers=True),
        windscreen=dict(error=.000065, turn=.32, keep_slivers=True),
    )
    # The reverse strip is only 16 mm high. Preserve the small roll around its edge.
    n=pack.write(H,str(OUT/'body.glb.bin'),error=dict(paint=.0003,black=.0012,within=.004,rubber=.00225,rim=.0014,machined=.0007,metal=.0015,caliper=.002,trim=.0012,tint=.0006,windscreen=.0006,lens=.0006,chrome=.0004,badge=.0001,satin=.0008,bed=.002,reverse=.00005),usual=.0006,
        turn=dict(lens=.025),mirrors=mirrors,held=held,tone=dict(paint=.002,black=.0012,satin=.0025,chrome=.0015),rounded=('rubber','metal','caliper','drl','mirror'),
        shade=dict(clear=GL,ground=[-.93,-2.3,.93,2.45],alone=['wheel-fl','wheel-fr','wheel-rl','wheel-rr'],samples=int(os.environ.get("SAMPLES", 64))),kept=kept,tmp=os.environ.get('TMP_BAKE','tmp/bake'))
    by={}; [by.__setitem__(k.split('_')[1],by.get(k.split('_')[1],0)+v) for k,v in n.items()]; print(sorted(by.items(),key=lambda q:-q[1]))
    V=np.vstack([m[0] for l in H.values() for m in l]); lo,hi=V.min(0),V.max(0); body=np.vstack([m[0] for (g,f),l in H.items() if f=='paint' for m in l]); print('bounds',lo.round(3),hi.round(3))
    r4=lambda q:[round(float(a),4) for a in q]
    parts={}
    for e,s,z in (('fl',-1,-1),('fr',1,-1),('rl',-1,1),('rr',1,1)):
        piv=r4((s*(car.WX-.12),car.WY,z*1.5745)); parts['wheel-'+e]=dict(role='wheel',pivot=piv,radius=.3767); parts['hub-'+e]=dict(role='hub',pivot=piv)
    S=dict(version=1,id='vinfast_vf9',units='metres, X right, Y up, -Z forward, origin on the ground between the axles',size=[5.118,2.004,1.696],ends=r4((-lo[2],hi[2])),parts=parts,finishes={k:v for k,v in F.items() if k in used},
      plates=plates,
      lights=dict(own_turns=[],beam=dict(at=r4((0,.93,lo[2]-.02)),reach=26.0,low=.3),glow=dict(front=[.74,.93,-2.27],rear=[.80,1.10,2.40])),
      paints=PAINTS,share=.5,credit='"VinFast VF 9" by Atum World, github.com/anka-ventures-labs/atum-world, measured from photographs',driver=[-.41,1.32,-.02])
    (OUT/'sheet.json').write_text(json.dumps(S,indent=1)+'\n')
