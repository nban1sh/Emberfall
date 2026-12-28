"""Brings the rear corners of the shoulder plates in towards the shoulder blades, where they used to stand off the back
(most of all on women, whose backs are narrower than the plates were drawn for). Run it last, after stiff_plates.py:
  python3 assets/characters/authoring/tuck_shoulders.py assets/characters/emberforged/*_body.glb
Needs only numpy. A file that has been done is marked and left alone the next time."""
import os,re,sys
import numpy as np
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
import stiff_plates as sp
GAP,MOST=.035,.035   # metres: the room left over the back, and the furthest a corner moves
def tuck(path):
    j,acc=sp.read(path); name=os.path.basename(path)
    if j['asset'].get('extras',{}).get('tucked'): print(name,'was done already'); return
    pr=j['meshes'][0]['primitives'][0]; at=pr['attributes']; bones=[j['nodes'][i]['name'] for i in j['skins'][0]['joints']]; P=np.array(acc[at['POSITION']]); N=np.array(acc[at['NORMAL']]); I=acc[pr['indices']].reshape(-1,3).astype(int)
    side=np.array([bool(re.search('Arm|Plate|Shoulder',b)) for b in bones]); s=(acc[at['WEIGHTS_0']]*side[acc[at['JOINTS_0']]]).sum(1); x,z,y=abs(P[:,0]),P[:,1],-P[:,2]; isl=sp.pieces(P,I); n=isl.max()+1   # y: towards the back
    low=np.full(n,9.); np.minimum.at(low,isl,s); far=np.full(n,-9.); np.maximum.at(far,isl,y); on=((low>=.5)&(far>.17))[isl]&(z>1.2)&(x<.36)&(y>.10)
    zone=(x>.15)&(x<.21)&(z>1.32)&(z<1.42)
    if not (on&zone).any() or not (~on&zone&(s<.5)).any(): print(name,'has no such plates'); return
    d=float(np.clip(y[on&zone].max()-y[~on&zone&(s<.5)].max()-GAP,0,MOST)); ease=lambda t:(lambda t:t*t*(3-2*t))(np.clip(t,0,1))
    k=ease((.34-x)/.14)*ease((y-.10)/.11)*d*on; P[:,2]+=k.astype('f4')
    kinds=[(a['type'],a.get('normalized',False),j['bufferViews'][a['bufferView']].get('target')) for a in j['accessors']]; new=list(acc); new[at['POSITION']]=P.astype('<f4'); new[at['NORMAL']]=N
    j['asset'].setdefault('extras',{})['tucked']=True; sp.save(path,j,[(np.ascontiguousarray(a),*q) for a,q in zip(new,kinds)]); print(name,f'{d*1000:.0f} mm')
if __name__=='__main__':
    for f in sys.argv[1:]: tuck(f)
