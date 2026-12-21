from PIL import Image, ImageDraw, ImageFilter, ImageFont, ImageChops
W,H=1206,2622
FONT='/usr/share/fonts/truetype/wqy/wqy-zenhei.ttc'
def F(s): return ImageFont.truetype(FONT,s)
MINT=(94,242,194); AMBER=(255,209,102); CORAL=(255,107,92); PURPLE=(194,156,255); SKY=(115,199,255); WHITE=(255,255,255)

def background(src, y0=812, y1=2332):
    im=Image.open(src).convert('RGB')
    crop=im.crop((0,y0,im.width,y1))
    s=H/crop.height
    crop=crop.resize((int(crop.width*s),H),Image.LANCZOS)
    x=(crop.width-W)//2
    return crop.crop((x,0,x+W,H)).convert('RGBA')

def rrmask(size, box, r):
    m=Image.new('L',size,0); ImageDraw.Draw(m).rounded_rectangle(box,r,fill=255); return m

def glass(img, box, r, tint=None, strength=0.22, blur=22, dark=0.25, edge=1.0, shadow=True, glow=None):
    x0,y0,x1,y1=[int(v) for v in box]
    if shadow:
        sh=Image.new('RGBA',img.size,(0,0,0,0))
        ImageDraw.Draw(sh).rounded_rectangle((x0,y0+10,x1,y1+14),r,fill=(0,0,0,110))
        sh=sh.filter(ImageFilter.GaussianBlur(22)); img.alpha_composite(sh)
    if glow:
        g=Image.new('RGBA',img.size,(0,0,0,0))
        ImageDraw.Draw(g).rounded_rectangle((x0-6,y0-6,x1+6,y1+6),r+6,outline=glow+(200,),width=10)
        g=g.filter(ImageFilter.GaussianBlur(14)); img.alpha_composite(g)
    pad=blur*3
    region=img.crop((x0-pad,y0-pad,x1+pad,y1+pad)).filter(ImageFilter.GaussianBlur(blur))
    # lens: slight magnify of the center
    region=region.crop((pad,pad,pad+(x1-x0),pad+(y1-y0)))
    lay=region.copy()
    ov=Image.new('RGBA',lay.size,(10,14,24,int(255*dark)))
    lay.alpha_composite(ov)
    if tint:
        lay.alpha_composite(Image.new('RGBA',lay.size,tint+(int(255*strength),)))
    # top sheen
    sheen=Image.new('RGBA',lay.size,(0,0,0,0)); d=ImageDraw.Draw(sheen)
    h=lay.size[1]
    for i in range(int(h*0.55)):
        a=int(70*(1-i/(h*0.55))**2)
        d.line([(0,i),(lay.size[0],i)],fill=(255,255,255,a))
    lay.alpha_composite(sheen)
    m=rrmask(lay.size,(0,0,lay.size[0]-1,lay.size[1]-1),r)
    img.paste(lay,(x0,y0),m)
    # edge: bright top-left, dim bottom-right
    e=Image.new('RGBA',img.size,(0,0,0,0)); ed=ImageDraw.Draw(e)
    ed.rounded_rectangle((x0,y0,x1,y1),r,outline=(255,255,255,int(150*edge)),width=2)
    grad=Image.linear_gradient('L').rotate(45,expand=True).resize(img.size)
    e.putalpha(ImageChops.multiply(e.getchannel('A'),ImageChops.invert(grad).point(lambda v:min(255,v+60))))
    img.alpha_composite(e)
    # inner rim
    ir=Image.new('RGBA',img.size,(0,0,0,0))
    ImageDraw.Draw(ir).rounded_rectangle((x0+3,y0+3,x1-3,y1-3),max(1,r-3),outline=((tint or WHITE)+(50,)),width=2)
    img.alpha_composite(ir)

def text(img, xy, s, size, color=WHITE, anchor='la', bold=False, shadow=True, alpha=255):
    d=ImageDraw.Draw(img)
    f=F(size)
    if shadow:
        sh=Image.new('RGBA',img.size,(0,0,0,0))
        ImageDraw.Draw(sh).text(xy,s,font=f,fill=(0,0,0,170),anchor=anchor,stroke_width=1 if bold else 0,stroke_fill=(0,0,0,170))
        img.alpha_composite(sh.filter(ImageFilter.GaussianBlur(3)))
    d.text(xy,s,font=f,fill=color+(alpha,),anchor=anchor,stroke_width=1 if bold else 0,stroke_fill=color+(alpha,))

def arc(img, box, frac, color, width=8, start=-90, track=True, glowr=10):
    if track:
        t=Image.new('RGBA',img.size,(0,0,0,0)); ImageDraw.Draw(t).arc(box,0,360,fill=(255,255,255,45),width=width); img.alpha_composite(t)
    g=Image.new('RGBA',img.size,(0,0,0,0))
    ImageDraw.Draw(g).arc(box,start,start+360*frac,fill=color+(255,),width=width+6)
    img.alpha_composite(g.filter(ImageFilter.GaussianBlur(glowr)))
    ImageDraw.Draw(img).arc(box,start,start+360*frac,fill=color+(255,),width=width)

def bar(img, box, frac, color, h=None):
    x0,y0,x1,y1=box; r=(y1-y0)//2
    d=ImageDraw.Draw(img)
    t=Image.new('RGBA',img.size,(0,0,0,0)); ImageDraw.Draw(t).rounded_rectangle(box,r,fill=(255,255,255,40)); img.alpha_composite(t)
    xe=x0+max(y1-y0,(x1-x0)*frac)
    g=Image.new('RGBA',img.size,(0,0,0,0))
    ImageDraw.Draw(g).rounded_rectangle((x0,y0,xe,y1),r,fill=color+(255,))
    img.alpha_composite(g.filter(ImageFilter.GaussianBlur(8)))
    d.rounded_rectangle((x0,y0,xe,y1),r,fill=color+(255,))
    t=Image.new('RGBA',img.size,(0,0,0,0)); ImageDraw.Draw(t).rounded_rectangle((x0+4,y0+2,xe-4,y0+(y1-y0)//2),r//2,fill=(255,255,255,80)); img.alpha_composite(t)

def dot(img, c, r, color, glow=True):
    if glow:
        g=Image.new('RGBA',img.size,(0,0,0,0))
        ImageDraw.Draw(g).ellipse((c[0]-r*2,c[1]-r*2,c[0]+r*2,c[1]+r*2),fill=color+(150,))
        img.alpha_composite(g.filter(ImageFilter.GaussianBlur(r)))
    ImageDraw.Draw(img).ellipse((c[0]-r,c[1]-r,c[0]+r,c[1]+r),fill=color+(255,))

def rr_point(box,r,t):
    import math
    x0,y0,x1,y1=box; w=x1-x0-2*r; h=y1-y0-2*r
    q=math.pi*r/2
    segs=[('l',w,(x0+r,y0),(1,0)),('a',q,(x1-r,y0+r),-90),('l',h,(x1,y0+r),(0,1)),('a',q,(x1-r,y1-r),0),
          ('l',w,(x1-r,y1),(-1,0)),('a',q,(x0+r,y1-r),90),('l',h,(x0,y1-r),(0,-1)),('a',q,(x0+r,y0+r),180)]
    per=sum(sg[1] for sg in segs); s=(t%1.0)*per
    for kind,L,p,extra in segs:
        if s<=L:
            if kind=='l': return (p[0]+extra[0]*s,p[1]+extra[1]*s)
            ang=math.radians(extra+90*s/L); return (p[0]+r*math.cos(ang),p[1]+r*math.sin(ang))
        s-=L
    return (x0+r,y0)

def aurora(img, box, r, colors=(MINT,SKY,PURPLE,AMBER), width=7, blur=18, phase=0.0, span=0.45):
    """Gemini 式流光边：沿圆角边走一段渐变光（画在玻璃上面）"""
    import math
    g=Image.new('RGBA',img.size,(0,0,0,0)); d=ImageDraw.Draw(g)
    n=500
    for i in range(n):
        px,py=rr_point(box,r,phase+span*i/n)
        k=i/n*(len(colors)-1); a=int(k); fr=k-a; b=min(a+1,len(colors)-1)
        col=tuple(int(colors[a][j]*(1-fr)+colors[b][j]*fr) for j in range(3))
        alpha=int(255*math.sin(math.pi*i/n)**0.7)
        d.ellipse((px-width,py-width,px+width,py+width),fill=col+(alpha,))
    img.alpha_composite(g.filter(ImageFilter.GaussianBlur(blur)))
    img.alpha_composite(g.filter(ImageFilter.GaussianBlur(blur/2)))
    img.alpha_composite(g.filter(ImageFilter.GaussianBlur(1.5)))

def status_bar(img):
    text(img,(165,98),"9:41",46,anchor='mm',bold=True,shadow=False)
    ImageDraw.Draw(img).rounded_rectangle((415,40,790,150),55,fill=(0,0,0,255))
    text(img,(1040,98),"▂▄▆  ●",30,anchor='mm',shadow=False)

def icon_glyph(img,c,ch,size,color=WHITE):
    text(img,c,ch,size,color,anchor='mm',bold=True)

def pause_icon(img,c,h=30,color=WHITE):
    d=ImageDraw.Draw(img); x,y=c
    d.rounded_rectangle((x-12,y-h//2,x-4,y+h//2),3,fill=color+(255,))
    d.rounded_rectangle((x+4,y-h//2,x+12,y+h//2),3,fill=color+(255,))

def more_icon(img,c,color=WHITE):
    d=ImageDraw.Draw(img); x,y=c
    for k in (-16,0,16): d.ellipse((x+k-5,y-5,x+k+5,y+5),fill=color+(255,))

def status_bar(img):
    text(img,(165,98),"9:41",46,anchor='mm',bold=True,shadow=False)
    d=ImageDraw.Draw(img)
    d.rounded_rectangle((415,40,790,150),55,fill=(0,0,0,255))
    for i,h in enumerate([12,18,24,30]):
        d.rounded_rectangle((900+i*14,110-h,910+i*14,110),2,fill=(255,255,255,255))
    d.rounded_rectangle((980,84,1040,112),8,outline=(255,255,255,200),width=3)
    d.rounded_rectangle((985,89,1035,107),5,fill=MINT+(255,))

def over(img):
    """在一张透明图层上画，画完叠上去（带透明度的线和块要这样画）"""
    t=Image.new('RGBA',img.size,(0,0,0,0)); return t, ImageDraw.Draw(t)
