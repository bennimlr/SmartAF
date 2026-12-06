from PIL import Image, ImageDraw, ImageFont, ImageFilter
import json, os, sys
S=1024
def squircle_mask(size, inset, radius):
    m=Image.new('L',(size,size),0); d=ImageDraw.Draw(m)
    d.rounded_rectangle([inset,inset,size-inset,size-inset], radius=radius, fill=255)
    return m
img=Image.new('RGBA',(S,S),(0,0,0,0))
inset=100; rad=185
# shadow
sh=Image.new('RGBA',(S,S),(0,0,0,0)); sd=ImageDraw.Draw(sh)
sd.rounded_rectangle([inset,inset+14,S-inset,S-inset+14], radius=rad, fill=(0,0,0,90))
sh=sh.filter(ImageFilter.GaussianBlur(18)); img.alpha_composite(sh)
# background: paper with subtle vertical gradient
bg=Image.new('RGBA',(S,S)); bd=ImageDraw.Draw(bg)
for y in range(S):
    t=y/S
    c=(int(250-10*t), int(246-12*t), int(237-16*t), 255)
    bd.line([(0,y),(S,y)], fill=c)
mask=squircle_mask(S,inset,rad)
img.paste(bg,(0,0),mask)
d=ImageDraw.Draw(img)
# newspaper column lines (faint) on the left/right
ink=(28,38,64,255)
for i in range(6):
    y=330+i*62
    d.rounded_rectangle([190,y,330,y+14], radius=7, fill=(28,38,64,38))
    d.rounded_rectangle([694,y,834,y+14], radius=7, fill=(28,38,64,38))
# masthead rule
d.rectangle([190,262,834,270], fill=(28,38,64,200))
d.rectangle([190,278,834,281], fill=(28,38,64,120))
# amber highlighter stroke
hl=Image.new('RGBA',(S,S),(0,0,0,0)); hd=ImageDraw.Draw(hl)
hd.rounded_rectangle([352,575,672,690], radius=34, fill=(242,178,51,215))
hl=hl.rotate(-4, resample=Image.BICUBIC, center=(512,625))
img.alpha_composite(hl)
# big serif S
font=ImageFont.truetype('/usr/share/fonts/truetype/liberation/LiberationSerif-Bold.ttf', 560)
bbox=d.textbbox((0,0),'S',font=font)
w=bbox[2]-bbox[0]; h=bbox[3]-bbox[1]
d.text(((S-w)/2-bbox[0], 290-bbox[1]+ (560-h)/2 - 22), 'S', font=font, fill=ink)
# bottom rule
d.rectangle([190,822,834,826], fill=(28,38,64,150))
img.save('/tmp/icon/icon_1024.png')
out=sys.argv[1]; os.makedirs(out, exist_ok=True)
images=[]
for pt in [16,32,128,256,512]:
    for sc in [1,2]:
        px=pt*sc; name=f'icon_{pt}x{pt}{"@2x" if sc==2 else ""}.png'
        img.resize((px,px), Image.LANCZOS).save(os.path.join(out,name))
        images.append({'idiom':'mac','size':f'{pt}x{pt}','scale':f'{sc}x','filename':name})
json.dump({'images':images,'info':{'version':1,'author':'xcode'}}, open(os.path.join(out,'Contents.json'),'w'), indent=2)
