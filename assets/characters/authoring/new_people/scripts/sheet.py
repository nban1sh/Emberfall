import sys; from PIL import Image,ImageDraw,ImageFont
N=['Steady','Veteran','Square','Lean','Long','Broad','Young','Hawk']; t,out=sys.argv[1:3]; rows=int(sys.argv[3]) if len(sys.argv)>3 else 2; a=Image.open(f'/tmp/work/out/{t}.png').convert('RGB'); w,h=500,560; o=Image.new('RGB',(2000,h*2*rows)); d=ImageDraw.Draw(o); f=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',26)
for i in range(8):
    for v in range(rows): o.paste(a.crop((i*w,v*h,i*w+w,v*h+h)),((i%4)*w,(i//4)*rows*h+v*h))
    d.text(((i%4)*w+13,(i//4)*rows*h+12),f'{i+1} {N[i]}',fill='white',font=f,stroke_width=2,stroke_fill='#222')
o.save(out,quality=90)
