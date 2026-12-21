from PIL import Image, ImageDraw
from lib import F
S='/mnt/project-files/world-economy-app/screenshots-darkcurrent-1.20.0/'
pairs=[('1-主画面',S+'dc-01-gameplay.png','A-main-after.png','主画面：地图被 4 条横条和国家卡盖掉一大半 → 一颗玻璃岛 + 底部速览卡，地图露出约 70%'),
       ('2-国家卡',S+'dc-01-gameplay.png','B-country-after.png','国家卡：一样大小的胶囊挤在一起、字被截断 → 两个大圆环、数字砖块、四个关系转盘、一个主按钮'),
       ('3-帝国面板',S+'dc-02-gamenationbudget.png','C-empire-after.png','帝国面板：两排标签 + 加减号 → 放大镜式导航、预算圆环、直接拖的液面条')]
for name,b,a,cap in pairs:
    w,h=560,1217
    out=Image.new('RGB',(w*2+150,h+230),(14,16,24)); d=ImageDraw.Draw(out)
    for i,(p,lab) in enumerate([(b,'现在（1.20.0）'),(a,'方案（示意图）')]):
        im=Image.open(p).convert('RGB').resize((w,h),Image.LANCZOS)
        x=50+i*(w+50)
        out.paste(im,(x,80))
        d.text((x,25),lab,font=F(34),fill=(255,255,255) if i else (190,195,205))
    f=F(26); line=''; y=h+110
    for ch in cap:
        if f.getlength(line+ch)>w*2+40: d.text((50,y),line,font=f,fill=(230,232,238)); y+=38; line=''
        line+=ch
    d.text((50,y),line,font=f,fill=(230,232,238))
    out.save(f'对比-{name}.png')
print('ok')
