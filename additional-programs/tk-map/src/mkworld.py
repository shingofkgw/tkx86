# Natural Earth (public domain) -> world.bin (drawer 2) and body.bin (goes into the TK-Map program)
import json,sys,math
from tkmap_fmt import *
from shapely.geometry import LineString,Polygon,Point
from shapely.ops import linemerge,unary_union,nearest_points
from shapely.strtree import STRtree
D=sys.argv[1];OUT=sys.argv[2];RL=int((sys.argv+['1'])[4]);BODY=int(sys.argv[3])
load=lambda f:json.load(open(f'{D}/{f}.json'))['features']
def rings(g):
    ps=[g['coordinates']] if g['type']=='Polygon' else g['coordinates']
    return [[world(*p[:2]) for p in r] for q in ps for r in q]
def lines(g):
    ls=[g['coordinates']] if g['type']=='LineString' else g['coordinates']
    return [[world(*p[:2]) for p in l] for l in ls]
def parts(g):
    if g.is_empty:return[]
    if g.geom_type=='LineString':return[g]
    return[q for h in getattr(g,'geoms',[]) for q in parts(h)]
def merge(f,k):
    return parts(linemerge(unary_union([LineString(l) for x in load(f) if x['geometry'] and k(x['properties']) for l in lines(x['geometry']) if len(l)>1])))
def thin(ls,d,mn):
    "drop a line that runs beside a longer one; drop short loose ends, keep short connectors"
    ls=sorted(ls,key=lambda l:-l.length);keep=[];ends={}
    for l in ls:
        for e in(l.coords[0],l.coords[-1]):ends[e]=ends.get(e,0)+1
    tree=STRtree(ls);kept=set()
    for i,l in enumerate(ls):
        n=[ls[j] for j in tree.query(l.buffer(d)) if j in kept]
        if n:
            u=unary_union(n);r=l.difference(u.buffer(d))
            if r.length<l.length*.35:continue
        c=(ends[l.coords[0]]>1)+(ends[l.coords[-1]]>1)
        if l.length<(mn*.25 if c==2 else mn if c==1 else mn*2):continue
        kept.add(i);keep.append(l)
    # throw away small groups of lines that touch nothing else
    tr=STRtree(keep);par=list(range(len(keep)))
    def root(i):
        while par[i]!=i:par[i]=par[par[i]];i=par[i]
        return i
    for i,l in enumerate(keep):
        for j in tr.query(l.buffer(5)):
            if j>i and l.distance(keep[j])<5:par[root(j)]=root(i)
    tot={}
    for i,l in enumerate(keep):tot[root(i)]=tot.get(root(i),0)+l.length
    return [l for i,l in enumerate(keep) if tot[root(i)]>300]
def polys(rs,tol,g,amin):
    o=[]
    for r in rs:
        if len(r)<4 or Polygon(r).area<amin:continue
        q=quant(LineString(r).simplify(tol,preserve_topology=False).coords,g)
        if len(q)>3 and q[0]==q[-1]:o.append(feat(q))
    return o
def lns(ls,tol,g):
    o=[]
    for l in ls:
        q=quant(l.simplify(tol).coords,g)
        if len(q)>1:o.append(feat(q))
    return o
land=[r for f in('ne_10m_land','ne_10m_minor_islands') for x in load(f) for r in rings(x['geometry'])]
lakes=[rings(x['geometry'])[0] for x in load('ne_10m_lakes') if x['properties']['scalerank']<=6]
bord=merge('ne_10m_admin_0_boundary_lines_land',lambda p:True)
riv=merge('ne_10m_rivers_lake_centerlines',lambda p:p['scalerank']<=4 or p['name'] in('Ishikari','Tone','Mogami'))
road=thin(merge('ne_10m_roads',lambda p:p['type'] in('Major Highway','Beltway','Unknown','Secondary Highway','Road') and p['scalerank']<=4),7,60)
rail=thin(merge('ne_10m_railroads',lambda p:p['scalerank']<=6),7,60)
stub=open(OUT+'/stub_world.bin','rb').read()
size=lambda ls:sum(len(f) for _,_,fs in ls for f in fs)
def fit(mk,budget):
    lo,hi=.5,60
    for _ in range(13):
        m=(lo+hi)/2
        if size(mk(m))>budget:lo=m
        else:hi=m
    return hi,mk(hi)
def coast(g):
    return lambda t:[(LAND,0,polys(land,t,g,(t*2.2)**2)),(WATER,0,polys(lakes,t*.8,g,min((t*4)**2,700))),(RIVER,0,lns(riv,t*1.5,g)),(BORDER,0,lns([b for b in bord if b.length>t*2],t*1.3,g))]
def net(g):return lambda t:[(ROAD,1,lns(road,t,g)),(RAIL,RL,lns(rail,t,g))]
def best(f,b):
    r=[(t+g*.5,g,t,l) for g in(2,4,6,8,10) for t,l in[fit(f(g),b)]];r.sort(key=lambda a:a[0]);print([(a[1],round(a[2],1)) for a in r]);return r[0]
hdr=dict(shift0=8,levels=6,zbase=0,ext=(WUNIT,WUNIT),start=world(2.6,36),wxy=(0,0),lon0=0,lat0=0,klon=0,klat=0,width=0)
_,g,t,L=best(coast,LIMIT-256-82-24)
w=pack(0,'World',g,layers=L,labels=[],capp=[8,14,20,30,40,40,40],capn=[],stub=stub,**hdr)
open(OUT+'/world.bin','wb').write(w);print('world',len(w),'grid',g,'tol',round(t,1),[(a,len(f),sum(map(len,f))) for a,_,f in L])
P=[x['properties'] for x in load('ne_10m_populated_places_simple')]
JP={'Nagoya','Fukuoka','Sendai','Kyoto','Niigata','Kanazawa','Kagoshima','Kobe','Yokohama'}
low={'Zibo'}
C=[]
for p in P:
    sr=p['scalerank'];jp=p['adm0name']=='Japan' and p['nameascii'] in JP
    big=sr<=2 or p['adm0cap'] or jp or p['pop_max']>4e6
    if p['nameascii'] in low or not(big or p['pop_max']>1.7e6 or sr<=3 and p['pop_max']>4.5e5):continue
    lev=0 if sr<=1 else 1 if sr==2 or p['pop_max']>3e6 else 2 if big else 3
    C.append((lev,-p['pop_max'],world(p['longitude'],p['latitude']),asc(p['nameascii'])))
C.sort();lab=[label(CITY,c[0],[c[2]],c[3]) for c in C];lb=sum(map(len,lab))
_,g,t,L=best(net,BODY-82-12-lb)
b=pack(2,'World',g,layers=L,labels=lab,capp=[],capn=[],**hdr)
open(OUT+'/body.bin','wb').write(b);print('body',len(b),'grid',g,'tol',round(t,1),[(a,len(f),sum(map(len,f))) for a,_,f in L],'cities',len(C),lb)
# latitude (1/1000 degree) and world width (km) for every 256 units of y
with open(OUT+'/lat.inc','w') as f:
    la=[math.degrees(2*math.atan(math.exp((0.5-i*256/WUNIT)*2*math.pi))-math.pi/2) for i in range(162)]
    f.write('lattab: dd '+','.join(str(round(a*1000)) for a in la)+'\nwidtab: dw '+','.join(str(round(40075*math.cos(math.radians(a)))) for a in la)+'\n')
