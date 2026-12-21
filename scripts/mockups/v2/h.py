from lib import *
import math
SRC='/mnt/project-files/world-economy-app/screenshots-darkcurrent-1.18.0/dc-05-gamenationmap.png'
img=background(SRC).filter(ImageFilter.GaussianBlur(30))
img.alpha_composite(Image.new('RGBA',img.size,(6,8,16,170)))
status_bar(img)
# hero number + sparkline
text(img,(70,250),"帝国 · 净资产",30,(200,205,215),anchor='lm')
text(img,(66,345),"$1.92B",120,MINT,anchor='lm',bold=True)
text(img,(70,440),"+$4.1M / 天 · 国家评级 A",32,(220,224,232),anchor='lm')
pts=[(700+i*25, 380-30*math.sin(i/3.0)-i*4) for i in range(18)]
g=Image.new('RGBA',img.size,(0,0,0,0)); ImageDraw.Draw(g).line(pts,fill=MINT+(255,),width=6,joint='curve')
img.alpha_composite(g.filter(ImageFilter.GaussianBlur(8))); img.alpha_composite(g)
# card deck: back cards peeking
deck=[("股市",SKY),("手下",AMBER),("基地",PURPLE)]
for i,(n,col) in enumerate(deck):
    off=(3-i)*34
    glass(img,(90+off*0.5,520+off*0.2,1116-off*0.5,640),44,tint=col,strength=0.2,dark=0.35,shadow=False,blur=12)
    text(img,(603,560+off*0.2),n,24,(200,205,215),anchor='mm')
glass(img,(60,600,1146,760),48,tint=MINT,strength=0.15,dark=0.25)
text(img,(110,680),"国家 · 预算",44,anchor='lm',bold=True)
text(img,(1100,680),"← 左右滑换页 →",26,(190,196,208),anchor='rm')
# liquid bubbles (metaball)
seg=[("港口物流",24,SKY,(380,1080)),("公共服务",20,MINT,(800,1060)),("海关监管",16,PURPLE,(600,1360)),("安保应急",14,CORAL,(300,1500)),("公关游说",14,AMBER,(900,1450)),("研发数据",12,(150,230,255),(620,1700))]
mask=Image.new('L',img.size,0); md=ImageDraw.Draw(mask)
for _,p,_,(x,y) in seg:
    r=60+p*7.5
    md.ellipse((x-r,y-r,x+r,y+r),fill=255)
goo=mask.filter(ImageFilter.GaussianBlur(40)).point(lambda v:255 if v>110 else 0)
# frosted fill for goo
fro=img.filter(ImageFilter.GaussianBlur(20)).copy()
fro.alpha_composite(Image.new('RGBA',img.size,(20,26,40,150)))
sheen=Image.new('RGBA',img.size,(0,0,0,0))
img.paste(fro,(0,0),goo)
edge=goo.filter(ImageFilter.FIND_EDGES).filter(ImageFilter.GaussianBlur(2)).point(lambda v:min(255,v*4))
img.paste(Image.new('RGBA',img.size,(255,255,255,255)),(0,0),edge.point(lambda v:int(v*0.6)))
for name,p,col,(x,y) in seg:
    r=60+p*7.5
    c=Image.new('RGBA',img.size,(0,0,0,0)); ImageDraw.Draw(c).ellipse((x-r+14,y-r+14,x+r-14,y+r-14),fill=col+(95,))
    img.alpha_composite(c.filter(ImageFilter.GaussianBlur(6)))
    h=Image.new('RGBA',img.size,(0,0,0,0)); ImageDraw.Draw(h).ellipse((x-r*0.55,y-r*0.8,x+r*0.35,y-r*0.35),fill=(255,255,255,55))
    img.alpha_composite(h.filter(ImageFilter.GaussianBlur(10)))
    text(img,(x,y-18),f"{p}%",int(36+p*1.2),anchor='mm',bold=True)
    text(img,(x,y+int(30+p*0.8)),name,26,(235,238,245),anchor='mm')
    if p<18: dot(img,(int(x+r*0.62),int(y-r*0.62)),10,CORAL)
text(img,(603,1960),"捏住气泡放大缩小，就是多给或少给预算；两个泡挤在一起会融成一团再分开",28,(200,205,215),anchor='mm')
text(img,(603,2010),"右上角红点 = 不够用",26,CORAL,anchor='mm')
# bottom controls
for i,(k,on) in enumerate([("紧",False),("正常",True),("松",False)]):
    x=140+i*230
    glass(img,(x-95,2120,x+95,2220),50,tint=MINT if on else None,strength=0.35,dark=0.15 if on else 0.3,shadow=False)
    text(img,(x,2170),k,32,MINT if on else (215,218,226),anchor='mm',bold=on)
glass(img,(790,2120,1146,2220),50,tint=AMBER,strength=0.3,dark=0.15)
text(img,(968,2170),"自动分配",32,AMBER,anchor='mm',bold=True)
img.convert('RGB').save('H-empire-bubbles.png')
