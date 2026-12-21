from PIL import Image, ImageDraw
from lib import F
S20='/mnt/project-files/world-economy-app/screenshots-darkcurrent-1.20.0/'
M1='/home/claude/mock/'
sets=[('1-主画面',[(S20+'dc-01-gameplay.png','现在'),(M1+'A-main-after.png','第一版'),('E-main-v2.png','第二版')],
  '第二版：不留任何固定面板。钱和天数贴着灵动岛两侧，执法进度就是屏幕顶边的一条光，灯塔状态贴在地图上的灯塔旁边，各国进度浮在国家上；所有按钮收进右下角一颗指令球，长按展开 5 个花瓣。'),
 ('2-国家',[(S20+'dc-01-gameplay.png','现在'),(M1+'B-country-after.png','第一版'),('F-country-lens.png','第二版')],
  '第二版：点一个国家，地图上出现一枚玻璃透镜把它放大、描出国界，6 个数据气泡绕着透镜转；下面一个大按钮加 4 个圆形动作。不再弹卡片，地图一直看得见。'),
 ('3-事件',[('/mnt/project-files/world-economy-app/screenshots-darkcurrent-1.17.0/dc-01-corona-research-event.png','现在'),(M1+'D-motion-storyboard.png','__skip__'),('G-event-cinema.png','第二版')],
  '第二版：要你决定的事变成全屏电影式画面：背后地图虚化，大字标题，两个大玻璃球往左滑或往右滑来选，第三个选项和「交给 AI」在下面；屏幕四边亮一圈流光，只亮一次。'),
 ('4-帝国面板',[(S20+'dc-02-gamenationbudget.png','现在'),(M1+'C-empire-after.png','第一版'),('H-empire-bubbles.png','第二版')],
  '第二版：最上面一个超大的净资产数字和走势线；各页像一叠卡片左右滑；预算变成一团液体气泡，泡的大小就是钱的多少，用手指捏大捏小，挤在一起会融成一团再分开。'),
 ('5-AI代管',[('/mnt/project-files/world-economy-app/screenshots-darkcurrent-1.17.0/dc-04-gameautomanage.png','现在'),(M1+'D-motion-storyboard.png','__skip__'),('I-ai-mode.png','第二版')],
  '第二版：AI 代管时屏幕四边有一圈柔和的渐变光（静止的），右上角一列玻璃气泡写着 AI 刚做了什么，下面是今天替你赚了多少和一个「我来接手」。')]
for name,items,cap in sets:
    items=[it for it in items if it[1]!='__skip__']
    w,h=480,1043
    n=len(items)
    out=Image.new('RGB',(w*n+50*(n+1),h+260),(14,16,24)); d=ImageDraw.Draw(out)
    for i,(p,lab) in enumerate(items):
        im=Image.open(p).convert('RGB').resize((w,h),Image.LANCZOS)
        x=50+i*(w+50)
        out.paste(im,(x,80))
        d.text((x,25),lab,font=F(34),fill=(255,255,255) if lab=='第二版' else (170,176,190))
    f=F(26); line=''; y=h+110; maxw=out.width-100
    for ch in cap:
        if f.getlength(line+ch)>maxw: d.text((50,y),line,font=f,fill=(230,232,238)); y+=38; line=''
        line+=ch
    d.text((50,y),line,font=f,fill=(230,232,238))
    out.save(f'第二版-{name}.png')
print('ok')
