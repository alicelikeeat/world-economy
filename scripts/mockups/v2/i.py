from lib import *
SRC='/mnt/project-files/world-economy-app/screenshots-darkcurrent-1.18.0/dc-05-gamenationmap.png'
img=background(SRC)
# static soft gradient glow around whole screen edge (drawn once, not animated)
g=Image.new('RGBA',img.size,(0,0,0,0)); gd=ImageDraw.Draw(g)
cols=[MINT,SKY,PURPLE,AMBER]
for i,c in enumerate(cols):
    gd.rounded_rectangle((0,0,W-1,H-1),120,outline=c+(150,),width=40-i*8)
g=g.filter(ImageFilter.GaussianBlur(40))
# make it gradient: tint by vertical blend
grad=Image.linear_gradient('L').resize(img.size)
mint=Image.new('RGBA',img.size,MINT+(0,)); pur=Image.new('RGBA',img.size,PURPLE+(0,))
mix=Image.composite(Image.new('RGBA',img.size,PURPLE+(255,)),Image.new('RGBA',img.size,MINT+(255,)),grad)
mix.putalpha(g.getchannel('A'))
img.alpha_composite(mix)
status_bar(img)
glass(img,(250,30,955,160),65,dark=0.55,shadow=False)
t,dd=over(img); dd.rounded_rectangle((415,40,790,150),55,fill=(0,0,0,255)); img.alpha_composite(t)
text(img,(335,95),"$811M",36,MINT,anchor='mm',bold=True)
text(img,(872,80),"AI",28,MINT,anchor='mm',bold=True)
text(img,(872,118),"代管中",22,(220,230,240),anchor='mm')
# decision feed on right
feed=[("刚刚","在河内开了第 3 间安全屋",PURPLE),("12 秒前","给越南海关打点 $2M",AMBER),("1 分钟前","新航线：海防 → 釜山",MINT),("2 分钟前","执法升高，先停两条走私线",CORAL)]
for i,(t_,s,col) in enumerate(feed):
    y=330+i*150; a=1.0-i*0.22
    glass(img,(330,y,1146,y+120),40,tint=col,strength=0.18*a,dark=0.35,shadow=False,edge=a)
    dot(img,(375,y+60),9,col)
    text(img,(405,y+40),s,30,anchor='lm',bold=True,alpha=int(255*a))
    text(img,(405,y+86),t_,22,(200,205,215),anchor='lm',alpha=int(255*a))
# today summary
glass(img,(60,1900,1146,2120),56,dark=0.35)
text(img,(110,1960),"AI 今天替你",28,(200,205,215),anchor='lm')
for i,(k,v,col) in enumerate([("赚了","+$18M",MINT),("开了","2 条线",SKY),("避开","1 次突袭",AMBER)]):
    x=110+i*340
    text(img,(x,2030),k,26,(200,205,215),anchor='lm')
    text(img,(x+70,2030),v,40,col,anchor='lm',bold=True)
glass(img,(60,2180,760,2300),60,tint=MINT,strength=0.5,dark=0.02,glow=MINT)
text(img,(410,2240),"我来接手",40,anchor='mm',bold=True)
glass(img,(790,2180,1146,2300),60,dark=0.3)
text(img,(968,2240),"看地图",34,anchor='mm')
img.convert('RGB').save('I-ai-mode.png')
