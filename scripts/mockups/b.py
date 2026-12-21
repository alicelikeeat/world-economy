from lib import *
SRC='/mnt/project-files/world-economy-app/screenshots-darkcurrent-1.18.0/dc-05-gamenationmap.png'
img=background(SRC)
status_bar(img)
# top island collapsed small (sheet open): island stays as a tiny pill
glass(img,(330,185,876,275),45,dark=0.3)
text(img,(380,230),"$811M",40,MINT,anchor='lm',bold=True)
text(img,(600,230),"第 155 天",28,anchor='lm')
pause_icon(img,(820,230),h=24)

sb=(30,330,1176,2330)
glass(img,sb,70,tint=MINT,strength=0.05,dark=0.42,blur=30)
t,dd=over(img); dd.rounded_rectangle((563,352,643,362),5,fill=(255,255,255,110)); img.alpha_composite(t)
text(img,(95,450),"印度",80,anchor='lm',bold=True)
text(img,(95,525),"南亚 · 已进入 · 灯塔在这里",30,(205,210,220),anchor='lm')
glass(img,(1010,405,1110,505),50,dark=0.2,shadow=False)
d=ImageDraw.Draw(img); d.line((1040,435,1080,475),fill=(255,255,255,255),width=6); d.line((1080,435,1040,475),fill=(255,255,255,255),width=6)

# hero gauges
for i,(lab,val,frac,col,sub) in enumerate([("渗透","3%",0.03,MINT,"目标 60%"),("警觉","0",0.0,CORAL,"平静")]):
    cx=300+i*600
    glass(img,(cx-250,580,cx+250,900),48,tint=col,strength=0.10,dark=0.25,shadow=False)
    arc(img,(cx-190,620,cx-30,780),max(frac,0.02),col,width=14)
    text(img,(cx-110,700),val,44,col,anchor='mm',bold=True)
    text(img,(cx+10,660),lab,34,anchor='lm',bold=True)
    text(img,(cx+10,715),sub,26,(200,205,215),anchor='lm')
    text(img,(cx-200,840),"+0.4% / 天" if i==0 else "执法 43%",26,(200,205,215),anchor='lm')

# tax/customs tiles
tiles=[("国税","6.6%"),("省税","5.0%"),("市税","0.7%"),("海关","一般"),("人均","$2.1k"),("腐败","61"),("港口","孟买"),("入境","正常")]
for i,(k,v) in enumerate(tiles):
    r,c=divmod(i,4)
    x=65+c*272; y=940+r*150
    glass(img,(x,y,x+252,y+130),32,dark=0.22,shadow=False,blur=14)
    text(img,(x+28,y+40),k,26,(190,196,208),anchor='lm')
    text(img,(x+28,y+92),v,40,anchor='lm',bold=True)

# levers: 4 round dials
text(img,(80,1275),"打通关系",32,anchor='lm',bold=True)
for i,(k,lv,col) in enumerate([("警察",2,SKY),("海关",1,PURPLE),("税务",0,AMBER),("情报",3,MINT)]):
    cx=190+i*275; cy=1420
    glass(img,(cx-95,cy-95,cx+95,cy+95),95,tint=col,strength=0.15,dark=0.2,shadow=False)
    for s in range(5):
        a0=-90+s*72+6; a1=a0+60
        t,dd=over(img); dd.arc((cx-80,cy-80,cx+80,cy+80),a0,a1,fill=(col+(255,)) if s<lv else (255,255,255,50),width=9); img.alpha_composite(t)
    text(img,(cx,cy-8),k,34,anchor='mm',bold=True)
    text(img,(cx,cy+34),f"{lv}/5",24,col,anchor='mm')

# deal chips
for i,(k,col) in enumerate([("已打点 25 天",WHITE),("派系 $9.0M",PURPLE),("政府协议",AMBER)]):
    x=[65,420,770][i]; w=[330,325,340][i]
    glass(img,(x,1560,x+w,1650),45,tint=col if col!=WHITE else None,strength=0.22,dark=0.22,shadow=False)
    text(img,(x+w//2,1605),k,30,col if col!=WHITE else (230,232,238),anchor='mm',bold=True)

# rival strip
glass(img,(65,1690,1141,1800),40,tint=CORAL,strength=0.16,dark=0.25,shadow=False)
dot(img,(115,1745),12,CORAL)
text(img,(145,1745),"银鲸 在这里 12%",32,anchor='lm',bold=True)
glass(img,(880,1712,1115,1778),33,tint=CORAL,strength=0.4,dark=0.1,shadow=False)
text(img,(997,1745),"商战中",28,(255,220,215),anchor='mm',bold=True)

# actions
glass(img,(65,1850,1141,1975),62,tint=MINT,strength=0.45,dark=0.05,glow=MINT)
text(img,(603,1912),"往这里运货",44,anchor='mm',bold=True)
glass(img,(65,2010,590,2120),55,tint=AMBER,strength=0.25,dark=0.15)
text(img,(327,2065),"城市设施",36,AMBER,anchor='mm',bold=True)
glass(img,(616,2010,1141,2120),55,tint=MINT,strength=0.25,dark=0.15)
text(img,(878,2065),"暗中资助 $22M",36,MINT,anchor='mm',bold=True)
glass(img,(65,2150,1141,2250),50,dark=0.25,shadow=False)
text(img,(603,2200),"盖一间安全屋 · $20M 起",32,(220,224,232),anchor='mm')
img.convert('RGB').save('B-country-after.png')
