"""python3 side.py : silhouettes of the reference pictures, half widths and depths by height, in cm of our people"""
import numpy as np
from PIL import Image
a=Image.open('/mnt/user-data/uploads/7ace365f-image.png').convert('RGB'); print(a.size); k=a.width/2576
box={'f_side':(560,40,720,712),'f_back':(1610,40,2250,712),'m_side':(500,770,800,1440),'m_back':(1570,770,2290,1440)}
o=Image.new('RGB',(2000,1500))
x=0
for i,(n,b) in enumerate(box.items()):
    c=a.crop(tuple(int(v*k) for v in b)); h=740; c=c.resize((int(c.width*h/c.height),h),3); o.paste(c,((0,300)[i%2] if i<2 else (0,340)[i%2],(i//2)*750))
o.save('/tmp/ref/refs.png')
