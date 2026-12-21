from lib import *
SRC='/mnt/project-files/world-economy-app/screenshots-darkcurrent-1.18.0/dc-05-gamenationmap.png'
img=background(SRC)
# slight vignette top/bottom
v=Image.new('RGBA',img.size,(0,0,0,0)); d=ImageDraw.Draw(v)
for i in range(260): d.line([(0,i),(W,i)],fill=(0,0,0,int(120*(1-i/260))))
for i in range(360): d.line([(0,H-i),(W,H-i)],fill=(0,0,0,int(140*(1-i/360))))
img.alpha_composite(v)
status_bar(img)

# 顶部：一颗玻璃岛（资金·天数·速度），外圈细光环=全球联合执法
bx=(150,185,1056,325)
glass(img,bx,70,tint=None,dark=0.30)
# enforcement light along the bottom edge of island
g=Image.new('RGBA',img.size,(0,0,0,0)); gd=ImageDraw.Draw(g)
gd.rounded_rectangle((bx[0]+60,bx[3]-9,bx[0]+60+(bx[2]-bx[0]-120)*0.43,bx[3]-3),3,fill=AMBER+(255,))
img.alpha_composite(g.filter(ImageFilter.GaussianBlur(6))); img.alpha_composite(g)
text(img,(215,236),"$811M",58,MINT,anchor='lm',bold=True)
text(img,(530,214),"第 155 天",30,(255,255,255),anchor='lm')
text(img,(530,262),"执法 43%",26,AMBER,anchor='lm')
# speed control as nested glass pill
glass(img,(800,212,1030,298),43,tint=MINT,strength=0.25,dark=0.15,shadow=False)
pause_icon(img,(860,255))
text(img,(960,255),"×1",38,MINT,anchor='mm',bold=True)

# 灯塔：左下角小球（一眼看到身份和追捕倒计时），新闻：岛下面短暂出现再缩成点
glass(img,(150,350,640,430),40,tint=AMBER,strength=0.28,dark=0.2)
dot(img,(195,390),12,AMBER)
text(img,(225,390),"灯塔 · 船东",30,anchor='lm')
glass(img,(510,360,628,420),30,tint=CORAL,strength=0.45,dark=0.1,shadow=False)
text(img,(569,390),"97 天",26,(255,220,215),anchor='mm',bold=True)
glass(img,(660,350,1056,430),40,dark=0.32)
dot(img,(700,390),9,CORAL)
text(img,(725,390),"越南警方开始盘问…",27,(235,235,240),anchor='lm')

# 国家速览卡（只占底部一小块，上滑看全部）
cb=(60,1880,1146,2250)
glass(img,cb,56,tint=MINT,strength=0.08,dark=0.30)
t,dd=over(img); dd.rounded_rectangle((563,1900,643,1910),5,fill=(255,255,255,110)); img.alpha_composite(t)
text(img,(110,1975),"印度",62,anchor='lm',bold=True)
text(img,(110,2035),"南亚 · 已进入 · 孟买港",28,(210,215,225),anchor='lm')
# two ring gauges
arc(img,(700,1930,820,2050),0.03,MINT,width=10)
text(img,(760,1990),"3%",28,MINT,anchor='mm',bold=True)
text(img,(760,2075),"渗透",24,(200,205,215),anchor='mm')
arc(img,(880,1930,1000,2050),0.0,CORAL,width=10)
text(img,(940,1990),"0",28,CORAL,anchor='mm',bold=True)
text(img,(940,2075),"警觉",24,(200,205,215),anchor='mm')
# primary action + 2 round secondary
glass(img,(100,2115,760,2215),50,tint=MINT,strength=0.45,dark=0.05,glow=MINT)
text(img,(430,2165),"往这里运货",38,anchor='mm',bold=True)
for i,(ch,col) in enumerate([("屋",PURPLE),("资",AMBER),("",WHITE)]):
    x=800+i*112
    glass(img,(x,2115,x+100,2215),50,tint=col,strength=0.30,dark=0.15,shadow=False)
    text(img,(x+50,2165),ch,34,col,anchor="mm",bold=True) if ch else more_icon(img,(x+50,2165))

# 底部：一条玻璃 Dock，中间的「+」凸出来（新航线），选中项下面有一滴液体
db=(60,2320,1146,2470)
glass(img,db,75,dark=0.32)
items=[("线","航线"),("升","升级"),None,("报","情报"),("帝","帝国")]
xs=[175,365,603,841,1031]
for x,it in zip(xs,items):
    if it is None: continue
    sel = it[1]=="航线"
    if sel:
        glass(img,(x-80,2338,x+80,2452),57,tint=MINT,strength=0.30,dark=0.05,shadow=False)
    text(img,(x,2378),it[0],38,MINT if sel else (235,238,245),anchor='mm',bold=True)
    text(img,(x,2428),it[1],22,MINT if sel else (190,195,205),anchor='mm')
# center + button raised
glass(img,(523,2270,683,2430),80,tint=MINT,strength=0.55,dark=0.0,glow=MINT)
text(img,(603,2350),"+",86,anchor='mm',bold=True)
# 世界 moved: map itself is the world; small globe toggle top-right? keep as long-press
img.convert('RGB').save('A-main-after.png')
