# 7-segment LED glyphs: char = 2 cols x 3 rows (16x48 px), '.' = 1 col
W,H=16,48
def blank(w=W): return [[0]*w for _ in range(H)]
def rect(g,x0,y0,x1,y1):
    for y in range(y0,y1+1):
        for x in range(x0,x1+1): g[y][x]=1
SEG={'a':(4,2,11,4),'b':(12,5,14,21),'c':(12,26,14,42),'d':(4,43,11,45),
     'e':(1,26,3,42),'f':(1,5,3,21),'g':(4,22,11,24)}
DIG={'0':'abcdef','1':'bc','2':'abdeg','3':'abcdg','4':'bcfg','5':'acdfg','6':'acdefg',
     '7':'abc','8':'abcdefg','9':'abcdfg','-':'g','p':'abefg'}
chars={}
for ch,segs in DIG.items():
    g=blank()
    for s in segs: rect(g,*SEG[s])
    chars[ch]=(g,2)
g=blank(); rect(g,4,15,11,17); rect(g,4,30,11,32); chars['=']=(g,2)
g=blank()
for y in range(6,43):
    t=abs(y-24)/18.0; xc=int(round(3+t*9))
    for x in range(xc-1,xc+2):
        if 0<=x<16: g[y][x]=1
chars['<']=(g,2)
g=blank(8); rect(g,3,42,5,45); chars['.']=(g,1)
order="0123456789.-=<p"
USED={0xC0,0xC3,0xC4,0xC5,0xC6,0xC7,0xC8,0xC9,0xCD,0xD8,0xDB,0xDC,0xDF}
pool9=[c for c in range(0xC0,0xE0) if c not in USED]
pool=list(range(0x80,0xB0))+list(range(0xE0,0xFA))
glyphs={}; nextc=[]
mapping={}
for ch in order:
    g,w=chars[ch]; codes=[]
    for r in range(3):
        for c in range(2):
            if c>=w: codes.append(0x20); continue
            bm=tuple(sum((g[r*16+y][c*8+x]<<(7-x)) for x in range(8)) for y in range(16))
            if not any(bm): codes.append(0x20); continue
            if bm not in glyphs:
                need9 = c==0 and w==2 and any(b&1 for b in bm)
                p = pool9 if need9 and pool9 else pool
                glyphs[bm]=p.pop(0)
            codes.append(glyphs[bm])
    mapping[ch]=(codes,w)
out=["led_chars: db \"%s\",0"%order, "led_w:"]
out.append("        db "+",".join(str(mapping[c][1]) for c in order))
out.append("led_map:")
for c in order: out.append("        db "+",".join("0%02Xh"%x for x in mapping[c][0]))
out.append("LED_N equ %d"%len(glyphs))
out.append("led_glyphs:")
for bm,code in glyphs.items():
    out.append("        db 0%02Xh,"%code+",".join("0%02Xh"%b for b in bm))
open("led.inc","w").write("\n".join(out)+"\n")
print(len(glyphs),"glyphs; pool9 left",len(pool9),"pool left",len(pool))
