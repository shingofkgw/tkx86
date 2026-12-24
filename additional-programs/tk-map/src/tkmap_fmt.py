# TK-Map data format (used by mkworld.py; the City Map Data Maker makes the same). See README "For engineers".
import math,struct,unicodedata
LAND,WATER,RIVER,BORDER,ROAD,MINOR,RAIL,SUBWAY=0,1,2,4,5,6,7,8
CITY,STATION,STREET,RIVNAME=0,1,2,3
LIMIT=65024
WUNIT=40960
def world(lon,lat):
    lat=max(-84.9,min(84.9,lat))
    return ((lon+180)/360*WUNIT,(0.5-math.log(math.tan(math.pi/4+math.radians(lat)/2))/(2*math.pi))*WUNIT)
def asc(s):
    s=unicodedata.normalize('NFKD',s);return ''.join(c for c in s if 32<=ord(c)<127).strip()
def quant(cs,g):
    o=[]
    for x,y in cs:
        p=(int(round(x/g)),int(round(y/g)))
        if not o or o[-1]!=p:o.append(p)
    return o
def feat(l):
    b=bytearray(struct.pack('<HHH',l[0][0],l[0][1],len(l)))
    for a,c in zip(l,l[1:]):
        dx,dy=c[0]-a[0],c[1]-a[1];m=max(abs(dx),abs(dy))
        if m<=7:b.append((dx+8)<<4|(dy+8))
        elif m<=127:b+=struct.pack('<Bbb',0,dx,dy)
        else:b+=struct.pack('<Bhh',15,dx,dy)
    return bytes(b)
def label(typ,lev,anch,text):
    t=text.encode('ascii')[:30]
    b=struct.pack('<BBBB',typ,lev,len(anch),len(t))
    for x,y in anch:b+=struct.pack('<HH',int(round(x)),int(round(y)))
    return b+t
def pack(kind,name,grid,shift0,levels,zbase,ext,start,wxy,lon0,lat0,klon,klat,width,layers,labels,capp,capn,stub=b''):
    """layers: [(type, minlevel, [feature bytes])], labels: [label bytes]"""
    H=len(stub);HL=82+6*len(layers);off=H+HL;tab=b'';body=b''
    for t,ml,fs in layers:
        d=b''.join(fs);tab+=struct.pack('<BBHH',t,ml,off,len(fs));off+=len(d);body+=d
    lo=off;body+=b''.join(labels)
    h=b'TKMAP1'+struct.pack('<BB',kind,len(layers))+name.encode('ascii')[:14].ljust(16,b'\0')
    h+=struct.pack('<HBBBB',grid,shift0,levels,zbase,0)
    h+=struct.pack('<HHHHHH',int(ext[0]),int(ext[1]),int(start[0]),int(start[1]),int(wxy[0]),int(wxy[1]))
    h+=struct.pack('<iiiii',lon0,lat0,klon,klat,width)+struct.pack('<HH',lo,len(labels))+bytes(capp).ljust(8,b'\0')+bytes(capn).ljust(8,b'\0')
    assert len(h)==82 and HL<=256
    return stub+h+tab+body
