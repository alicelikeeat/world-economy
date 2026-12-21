from lib import *
SRC='/mnt/project-files/world-economy-app/screenshots-darkcurrent-1.18.0/dc-05-gamenationmap.png'
base=background(SRC)
def frame(k):
    img=base.copy(); status_bar(img)
    if k==0:
        bx=(150,185,1056,325)
        glass(img,bx,70,dark=0.30,shadow=False)
        aurora(img,bx,70,phase=0.55,span=0.5)
        text(img,(215,255),"$811M",58,MINT,anchor='lm',bold=True)
        text(img,(530,232),"AI 代管",30,anchor='lm',bold=True)
        text(img,(530,276),"正在想下一步…",26,(200,230,255),anchor='lm')
        cap="① AI 代管在想：一道流光沿着岛边走一圈（只走一圈，不循环）"
    elif k==1:
        bx=(110,185,1096,620)
        glass(img,bx,90,tint=AMBER,strength=0.10,dark=0.30)
        text(img,(603,300),"出事了",44,AMBER,anchor='mm',bold=True)
        text(img,(603,380),"新加坡海关临检",36,anchor='mm')
        cap="② 有事要你决定：岛像水滴一样往下拉长"
    elif k==2:
        bx=(50,185,1156,1300)
        glass(img,bx,80,tint=AMBER,strength=0.08,dark=0.40,blur=30,shadow=False)
        aurora(img,bx,80,colors=(AMBER,CORAL,PURPLE,SKY),phase=0.05,span=0.6)
        text(img,(110,300),"新加坡海关临检",54,anchor='lm',bold=True)
        text(img,(110,380),"一艘运电子件的船被拦下。港务长暗示可以通融。",30,(215,220,230),anchor='lm')
        for i,(t,sub,col) in enumerate([("付 $4M 通融","警觉 +2",AMBER),("走正规手续","耽误 6 天",SKY),("换港卸货","绕行 +$1.2M",PURPLE)]):
            y=480+i*250
            glass(img,(100,y,1106,y+210),50,tint=col,strength=0.22,dark=0.2,shadow=False)
            text(img,(160,y+80),t,40,col,anchor='lm',bold=True)
            text(img,(160,y+145),sub,28,(210,214,222),anchor='lm')
        cap="③ 岛变成事件卡：边上的流光只亮一次，选项是三块带颜色的玻璃"
    else:
        bx=(150,185,1056,325)
        g=Image.new('RGBA',img.size,(0,0,0,0)); ImageDraw.Draw(g).rounded_rectangle((bx[0]-10,bx[1]-10,bx[2]+10,bx[3]+10),80,outline=MINT+(220,),width=14)
        img.alpha_composite(g.filter(ImageFilter.GaussianBlur(18)))
        glass(img,bx,70,tint=MINT,strength=0.12,dark=0.28)
        text(img,(215,255),"$807M",58,MINT,anchor='lm',bold=True)
        text(img,(530,232),"已通融",30,anchor='lm',bold=True)
        text(img,(530,276),"−$4M · 警觉 +2",26,AMBER,anchor='lm')
        # little drops returning
        for i,(x,y,r) in enumerate([(603,420,26),(603,520,16),(603,590,9)]):
            glass(img,(x-r,y-r,x+r,y+r),r,tint=AMBER,strength=0.3,dark=0.1,shadow=False)
        cap="④ 选完卡片缩回岛里，数字滚动一下、岛边亮一下就停"
    return img.convert('RGB'),cap
frames=[frame(k) for k in range(4)]
w,h=420,913
strip=Image.new('RGB',(w*4+50*5,h+230),(14,16,24))
d=ImageDraw.Draw(strip)
for i,(im,cap) in enumerate(frames):
    x=50+i*(w+50)
    strip.paste(im.resize((w,h),Image.LANCZOS),(x,60))
    # wrap caption
    f=F(24); line=""; y=h+90
    for ch in cap:
        if f.getlength(line+ch)>w: d.text((x,y),line,font=f,fill=(230,232,238)); y+=34; line=""
        line+=ch
    d.text((x,y),line,font=f,fill=(230,232,238))
d.text((50,15),"动效：一颗会变形的玻璃岛（参考 Gemini 的流光和液体变形）",font=F(30),fill=(255,255,255))
strip.save('D-motion-storyboard.png')
