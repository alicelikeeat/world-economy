from lib import *
import math
SRC='/mnt/project-files/world-economy-app/screenshots-darkcurrent-1.18.0/dc-05-gamenationmap.png'
img=background(SRC)
blurred=img.filter(ImageFilter.GaussianBlur(26))
img=blurred
img.alpha_composite(Image.new('RGBA',img.size,(6,8,16,150)))
# whole-screen aurora edge (static image; animates once)
aurora(img,(8,8,W-8,H-8),110,colors=(AMBER,CORAL,PURPLE,SKY,MINT),width=10,blur=30,phase=0.62,span=0.75)
status_bar(img)
# countdown ring
glass(img,(523,230,683,390),80,tint=AMBER,strength=0.35,dark=0.1,glow=AMBER)
text(img,(603,310),"关",64,AMBER,anchor='mm',bold=True)
text(img,(603,470),"新加坡 · 海关",32,(210,214,222),anchor='mm')
text(img,(603,580),"港务长",110,anchor='mm',bold=True)
text(img,(603,720),"想要一点「好处」",86,AMBER,anchor='mm',bold=True)
for i,l in enumerate(["一艘运电子件的船被拦在 3 号泊位。","他说，今晚之前一切都还好商量。"]):
    text(img,(603,860+i*56),l,34,(220,224,232),anchor='mm')
# two big orbs
for (cx,lab,sub,col,arrow) in [(300,"付 $4M","警觉 +2 · 马上放行",AMBER,"←"),(906,"走正规","耽误 6 天 · 没风险",SKY,"→")]:
    cy=1400; R=230
    glass(img,(cx-R,cy-R,cx+R,cy+R),R,tint=col,strength=0.35,dark=0.05,glow=col)
    text(img,(cx,cy-40),lab,60,anchor='mm',bold=True)
    text(img,(cx,cy+40),sub,26,(235,238,245),anchor='mm')
    text(img,(cx,cy+R+60),("← 往左滑" if arrow=="←" else "往右滑 →"),28,col,anchor='mm',bold=True)
# third option
glass(img,(240,1860,966,1970),55,tint=PURPLE,strength=0.25,dark=0.2)
text(img,(603,1915),"换港卸货 · 绕行 +$1.2M",34,PURPLE,anchor='mm',bold=True)
glass(img,(380,2030,826,2120),45,dark=0.3,shadow=False)
text(img,(603,2075),"交给 AI 决定",30,(220,224,232),anchor='mm')
text(img,(603,2250),"选完以后卡片缩回顶上的玻璃岛，钱数滚动一下",26,(170,176,190),anchor='mm')
img.convert('RGB').save('G-event-cinema.png')
