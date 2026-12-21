from lib import *
import math
SRC='/mnt/project-files/world-economy-app/screenshots-darkcurrent-1.18.0/dc-05-gamenationmap.png'
img=background(SRC)
status_bar(img)
sb=(0,200,1206,2622)
glass(img,sb,70,dark=0.50,blur=34,shadow=False)
t,dd=over(img); dd.rounded_rectangle((563,222,643,232),5,fill=(255,255,255,110)); img.alpha_composite(t)
text(img,(70,320),"帝国",72,anchor='lm',bold=True)
for i,(k,v,col) in enumerate([("净资产","$1.92B",MINT),("日收入","$4.1M",AMBER),("国家评级","A",SKY)]):
    x=70+i*360
    text(img,(x,410),k,26,(190,196,208),anchor='lm')
    text(img,(x,460),v,44,col,anchor='lm',bold=True)

# lens navigation: icon bubbles, selected one magnified with label
items=[("人","手下"),("序","秩序"),("股","股市"),("商","商战"),("产","产业"),("基","基地"),("地","地下"),("国","国家")]
glass(img,(40,520,1166,680),80,dark=0.30,shadow=False)
sel=7
ws=[170 if i==sel else 122 for i in range(8)]
x=70; xs=[]
for w in ws: xs.append(x+w/2); x+=w+4
for i,(x,(ch,lab)) in enumerate(zip(xs,items)):
    if i==sel:
        glass(img,(x-80,532,x+80,668),68,tint=MINT,strength=0.40,dark=0.0,glow=MINT,shadow=False)
        text(img,(x,580),ch,46,anchor='mm',bold=True)
        text(img,(x,638),lab,24,anchor='mm',bold=True)
    else:
        scale=1.0-0.06*abs(i-sel) if abs(i-sel)<3 else 0.82
        text(img,(x,600),ch,int(42*scale),(225,228,236),anchor='mm',bold=True)
# sub segmented with liquid blob
glass(img,(40,710,1166,810),50,dark=0.30,shadow=False)
subs=["概览","预算","产业","债券","居民"]
for i,s in enumerate(subs):
    x=150+i*226
    if i==1:
        glass(img,(x-100,720,x+100,800),40,tint=MINT,strength=0.35,dark=0.0,shadow=False)
        text(img,(x,760),s,32,MINT,anchor='mm',bold=True)
    else:
        text(img,(x,760),s,30,(210,214,222),anchor='mm')

# donut of allocation
cx,cy,R=300,1080,190
seg=[("港口物流",0.24,SKY),("海关监管",0.16,PURPLE),("公共服务",0.20,MINT),("安保应急",0.14,CORAL),("公关游说",0.14,AMBER),("研发数据",0.12,(150,230,255))]
glass(img,(40,850,1166,1320),56,dark=0.25,shadow=False)
a=-90
for name,fr,col in seg:
    b=a+fr*360
    g=Image.new('RGBA',img.size,(0,0,0,0)); ImageDraw.Draw(g).arc((cx-R,cy-R,cx+R,cy+R),a+1.5,b-1.5,fill=col+(255,),width=46)
    img.alpha_composite(g.filter(ImageFilter.GaussianBlur(10))); img.alpha_composite(g)
    a=b
text(img,(cx,cy-20),"$0.44M",44,anchor='mm',bold=True)
text(img,(cx,cy+30),"每天",26,(200,205,215),anchor='mm')
# level pills
for i,(k,on) in enumerate([("紧",False),("正常",True),("松",False)]):
    x=590+i*175
    glass(img,(x,900,x+155,980),40,tint=MINT if on else None,strength=0.35,dark=0.15 if on else 0.25,shadow=False)
    text(img,(x+77,940),k,30,MINT if on else (215,218,226),anchor='mm',bold=on)
text(img,(600,1050),"拖动下面的液面分钱",30,anchor='lm',bold=True)
text(img,(600,1100),"4 项不够，钱先给标红的",26,CORAL,anchor='lm')
glass(img,(590,1160,1120,1250),45,tint=AMBER,strength=0.2,dark=0.15,shadow=False)
text(img,(855,1205),"按建议自动分配",30,AMBER,anchor='mm',bold=True)

# rows with liquid fill sliders
y=1370
for name,fr,col in seg:
    ok = name in ("港口物流","公共服务")
    glass(img,(40,y,1166,y+170),44,dark=0.24,shadow=False,blur=16)
    dot(img,(85,y+55),10,col)
    text(img,(110,y+55),name,32,anchor='lm',bold=True)
    text(img,(1120,y+55),("够用" if ok else "不够"),28,MINT if ok else CORAL,anchor='rm',bold=True)
    # liquid track
    x0,x1=80,1126; ty=y+95
    t,dd=over(img); dd.rounded_rectangle((x0,ty,x1,ty+50),25,fill=(255,255,255,28)); img.alpha_composite(t)
    xe=x0+(x1-x0)*fr/0.30
    need=x0+(x1-x0)*0.20/0.30
    g=Image.new('RGBA',img.size,(0,0,0,0)); ImageDraw.Draw(g).rounded_rectangle((x0,ty,xe,ty+50),25,fill=col+(200,))
    img.alpha_composite(g.filter(ImageFilter.GaussianBlur(9))); img.alpha_composite(g)
    t,dd=over(img); dd.rounded_rectangle((x0+6,ty+4,xe-6,ty+20),8,fill=(255,255,255,90)); img.alpha_composite(t)
    t,dd=over(img); dd.line((need,ty-6,need,ty+56),fill=(255,255,255,160),width=3); img.alpha_composite(t)
    text(img,(xe-20,ty+25),f"{int(fr*100)}%",28,anchor='rm',bold=True)
    y+=200
img.convert('RGB').save('C-empire-after.png')
