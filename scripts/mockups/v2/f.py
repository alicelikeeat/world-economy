from lib import *
import math
SRC='/mnt/project-files/world-economy-app/screenshots-darkcurrent-1.18.0/dc-05-gamenationmap.png'
base=background(SRC)
img=base.copy()
# dim the rest
img.alpha_composite(Image.new('RGBA',img.size,(5,8,15,120)))
status_bar(img)
glass(img,(250,30,955,160),65,dark=0.55,shadow=False)
t,dd=over(img); dd.rounded_rectangle((415,40,790,150),55,fill=(0,0,0,255)); img.alpha_composite(t)
text(img,(335,95),"$811M",36,MINT,anchor='mm',bold=True)
text(img,(872,95),"155天",28,anchor='mm',bold=True)
# lens
cx,cy,R=560,1060,330
src=base.crop((int(cx-R/1.8),int(cy+200-R/1.8),int(cx+R/1.8),int(cy+200+R/1.8))).resize((2*R,2*R),Image.LANCZOS)
# brighten
src=Image.blend(src,Image.new('RGBA',src.size,(255,255,255,255)),0.06)
m=Image.new('L',(2*R,2*R),0); ImageDraw.Draw(m).ellipse((0,0,2*R-1,2*R-1),fill=255)
sh=Image.new('RGBA',img.size,(0,0,0,0)); ImageDraw.Draw(sh).ellipse((cx-R,cy-R+20,cx+R,cy+R+30),fill=(0,0,0,160)); img.alpha_composite(sh.filter(ImageFilter.GaussianBlur(30)))
img.paste(src,(cx-R,cy-R),m)
# country outline glow inside lens (fake): mint polygon blob
g=Image.new('RGBA',img.size,(0,0,0,0)); gd=ImageDraw.Draw(g)
pts=[(cx-60,cy-220),(cx+40,cy-180),(cx+20,cy-60),(cx+90,cy+40),(cx+110,cy+170),(cx+30,cy+240),(cx-20,cy+150),(cx-10,cy+40),(cx-90,cy-80)]
gd.polygon(pts,fill=MINT+(40,),outline=MINT+(255,),width=5)
img.alpha_composite(g.filter(ImageFilter.GaussianBlur(6))); img.alpha_composite(g)
# rim: thick refractive edge
rim=Image.new('RGBA',img.size,(0,0,0,0)); rd=ImageDraw.Draw(rim)
for i in range(18):
    a=int(160*(1-i/18)**2)
    rd.ellipse((cx-R+i,cy-R+i,cx+R-i,cy+R-i),outline=(255,255,255,a),width=2)
img.alpha_composite(rim)
rim2=Image.new('RGBA',img.size,(0,0,0,0)); ImageDraw.Draw(rim2).arc((cx-R+6,cy-R+6,cx+R-6,cy+R-6),200,320,fill=(255,255,255,230),width=6)
img.alpha_composite(rim2.filter(ImageFilter.GaussianBlur(3)))
ImageDraw.Draw(rim2)
# orbiting bubbles
bub=[("渗透","35%",MINT,0.35,-150),("警觉","12",CORAL,0.12,-105),("国税","6.6%",WHITE,None,-55),("港口","海防",SKY,None,-10),("关系","2/5",PURPLE,0.4,35),("对手","黑潮 22%",CORAL,None,150)]
for lab,val,col,p,ang in bub:
    a=math.radians(ang); rr=R+150
    bx,by=cx+rr*math.cos(a), cy+rr*math.sin(a)
    bx=min(max(bx,130),1076)
    r=92
    glass(img,(bx-r,by-r,bx+r,by+r),r,tint=None if col==WHITE else col,strength=0.18,dark=0.25)
    if p is not None: arc(img,(bx-r+10,by-r+10,bx+r-10,by+r-10),p,col,width=7,glowr=5,track=False)
    text(img,(bx,by-24),lab,24,(210,214,222),anchor='mm')
    text(img,(bx,by+18),val,34 if len(val)<6 else 26,col if col!=WHITE else (255,255,255),anchor='mm',bold=True)
# title + actions
text(img,(80,1620),"越南",96,anchor='lm',bold=True)
text(img,(82,1700),"东南亚 · 已进入 · 灯塔在这里",30,(205,210,220),anchor='lm')
glass(img,(60,1770,1146,1900),65,tint=MINT,strength=0.5,dark=0.02,glow=MINT)
text(img,(603,1835),"往这里运货",46,anchor='mm',bold=True)
acts=[("资","暗中资助",MINT),("屋","安全屋",PURPLE),("设","城市设施",AMBER),("关","打通关系",SKY)]
for i,(ch,lab,col) in enumerate(acts):
    x=150+i*300
    glass(img,(x-85,1950,x+85,2120),85,tint=col,strength=0.25,dark=0.15)
    text(img,(x,2015),ch,46,col,anchor='mm',bold=True)
    text(img,(x,2075),lab,24,(225,228,236),anchor='mm')
text(img,(603,2230),"点透镜外面就收起 · 双指拉近看城市",26,(180,186,198),anchor='mm')
img.convert('RGB').save('F-country-lens.png')
