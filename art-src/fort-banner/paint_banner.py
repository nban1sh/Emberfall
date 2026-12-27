# Paints the fort's banner: a flame held in a ring of chain, gold on deep blue.
#   python3 art-src/fort-banner/paint_banner.py   (needs pillow) -> assets/props/fort_banner.png
from PIL import Image, ImageDraw, ImageFilter
import math, random
S=2; W,H=256*S,512*S
random.seed(4)
im=Image.new("RGB",(W,H),"#27457c"); d=ImageDraw.Draw(im)
for i in range(260):   # brushed cloth
    x=random.random()*W; y=random.random()*H; l=random.uniform(60,260)*S/2
    c=random.choice(["#22407a","#2c4d88","#1f3a6d","#305391"])
    d.line([(x,y),(x+random.uniform(-6,6),y+l)],fill=c,width=random.randint(3,11))
im=im.filter(ImageFilter.GaussianBlur(3)); d=ImageDraw.Draw(im)
gold="#d2a64c"; hi="#f3d48a"; lo="#7d5a24"
b=20*S
d.rectangle([0,0,W,b*1.5],fill=gold); d.rectangle([0,b*1.5-6,W,b*1.5],fill=lo); d.rectangle([0,0,W,8],fill=hi)
for x0,x1 in [(b*.6,b*1.1),(W-b*1.1,W-b*.6)]: d.rectangle([x0,b*1.5,x1,H],fill=gold)
cut=lambda x: H-90*S+ (abs(x-W/2)/(W/2))*80*S   # pointed foot? swallow: middle high
for x in range(0,W):
    y=cut(x); d.line([(x,y-26*S),(x,H)],fill=gold); d.line([(x,y-26*S),(x,y-24*S)],fill=lo); 
cx,cy=W/2,H*.42; R=82*S
n=12
for k in range(n):
    a=math.tau*k/n; x=cx+R*math.cos(a); y=cy+R*math.sin(a)
    link=Image.new("RGBA",(80*S,80*S),(0,0,0,0)); q=ImageDraw.Draw(link); m=40*S
    if k%2: 
        q.rounded_rectangle([m-25*S,m-12*S,m+25*S,m+12*S],12*S,outline=lo,width=9*S); q.rounded_rectangle([m-24*S,m-12*S,m+24*S,m+10*S],12*S,outline=gold,width=6*S)
    else: q.rounded_rectangle([m-25*S,m-5*S,m+25*S,m+5*S],5*S,fill=gold,outline=lo,width=2*S)
    link=link.rotate(-math.degrees(a)-90,resample=Image.BICUBIC); im.paste(link,(int(x-m),int(y-m)),link)
def flame(s,col,dy=0):
    P=[(0,-1.25),(.18,-.8),(.52,-.42),(.62,.05),(.5,.45),(.2,.68),(-.2,.68),(-.52,.42),(-.6,.0),(-.42,-.3),(-.3,-.62),(-.16,-.36),(-.08,-.8)]
    pts=[(cx+x*s,cy+y*s+dy) for x,y in P]
    # smooth
    out=[]
    for i in range(len(pts)):
        p0,p1,p2,p3=pts[i-1],pts[i],pts[(i+1)%len(pts)],pts[(i+2)%len(pts)]
        for t in [j/8 for j in range(8)]:
            out.append(tuple(.5*((2*p1[c])+(-p0[c]+p2[c])*t+(2*p0[c]-5*p1[c]+4*p2[c]-p3[c])*t*t+(-p0[c]+3*p1[c]-3*p2[c]+p3[c])*t**3) for c in (0,1)))
    d.polygon(out,fill=col)
d=ImageDraw.Draw(im)
flame(62*S,lo); flame(57*S,"#e8892e"); flame(34*S,"#ffd98a",14*S)
im=im.resize((256,512),Image.LANCZOS).convert("RGBA")
px=im.load()
for x in range(256):
    y0=int(cut(x*S)/S)
    for y in range(y0,512): px[x,y]=(0,0,0,0)
im.save("assets/props/fort_banner.png")
