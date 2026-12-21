from lib import *
import math
SRC='/mnt/project-files/world-economy-app/screenshots-darkcurrent-1.18.0/dc-05-gamenationmap.png'
img=background(SRC)
status_bar(img)
# 1. 屏幕顶边就是执法进度条：一条细光从左往右亮到 43%
g=Image.new('RGBA',img.size,(0,0,0,0)); gd=ImageDraw.Draw(g)
gd.rounded_rectangle((0,0,int(W*0.43),8),4,fill=AMBER+(255,))
img.alpha_composite(g.filter(ImageFilter.GaussianBlur(10))); img.alpha_composite(g)
# 2. 灵动岛两侧长出资金和天数（HUD 贴着刘海）
glass(img,(250,30,955,160),65,dark=0.55,shadow=False)
t,dd=over(img); dd.rounded_rectangle((415,40,790,150),55,fill=(0,0,0,255)); img.alpha_composite(t)
text(img,(335,95),"$811M",36,MINT,anchor='mm',bold=True)
text(img,(872,80),"155天",28,anchor='mm',bold=True)
text(img,(872,118),"×1",24,MINT,anchor='mm',bold=True)
# hide default status bar text area (time) - place time small left
# 3. 灯塔状态贴在地图上的灯塔旁边
bx=(640,700,1120,840)
glass(img,bx,40,tint=AMBER,strength=0.18,dark=0.35)
t,dd=over(img); dd.line((640,770,600,860),fill=AMBER+(200,),width=3); img.alpha_composite(t)
text(img,(675,740),"灯塔 · 船东",30,AMBER,anchor='lm',bold=True)
text(img,(675,795),"情报追查中",26,(220,224,232),anchor='lm')
glass(img,(930,750,1100,820),35,tint=CORAL,strength=0.45,dark=0.05,shadow=False)
text(img,(1015,785),"97天",28,(255,225,220),anchor='mm',bold=True)
# 4. 国家状态直接浮在国家上：小玻璃气泡+进度环
for (x,y,name,p,col) in [(250,1350,"越南",0.35,MINT),(830,1250,"中国",0.12,AMBER),(330,1750,"泰国",0.6,MINT)]:
    glass(img,(x-110,y-34,x+110,y+34),34,dark=0.35,shadow=False,blur=14)
    arc(img,(x-98,y-24,x-50,y+24),p,col,width=6,glowr=4)
    text(img,(x-35,y),name,28,anchor='lm',bold=True)
    text(img,(x+95,y),f"{int(p*100)}%",22,col,anchor='rm',bold=True)
# 5. 右下拇指位：一颗指令球，长按展开 5 个花瓣
cx,cy=1010,2380
petals=[("线","航线",MINT),("升","升级",AMBER),("报","情报",SKY),("帝","帝国",PURPLE),("界","世界",WHITE)]
R=400
for i,(ch,lab,col) in enumerate(petals):
    a=math.radians(180+i*22.5)
    px,py=cx+R*math.cos(a),cy+R*math.sin(a)*1.0
    glass(img,(px-64,py-64,px+64,py+64),64,tint=col if col!=WHITE else None,strength=0.28,dark=0.2,shadow=True)
    text(img,(px,py-12),ch,40,col if col!=WHITE else (240,240,245),anchor='mm',bold=True)
    text(img,(px,py+34),lab,22,(225,228,236),anchor='mm')
glass(img,(cx-115,cy-115,cx+115,cy+115),115,tint=MINT,strength=0.5,dark=0.0,glow=MINT)
text(img,(cx,cy-6),"+",100,anchor='mm',bold=True)
text(img,(cx,cy+70),"新航线",24,anchor='mm',bold=True)
# 左下：速度小球
glass(img,(60,2310,200,2450),70,dark=0.3)
pause_icon(img,(130,2380),h=36)
glass(img,(220,2330,340,2430),50,tint=MINT,strength=0.3,dark=0.15,shadow=False)
text(img,(280,2380),"×1",34,MINT,anchor='mm',bold=True)
img.convert('RGB').save('E-main-v2.png')
