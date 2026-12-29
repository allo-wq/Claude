import subprocess,sys,random
from PIL import Image,ImageDraw,ImageFont,ImageFilter
out=sys.argv[1]
def f(size):
    p=subprocess.check_output(['fc-match','-f','%{file}|%{index}','Inter Display:style=Black']).decode().split('|')
    ft=ImageFont.truetype(p[0],size)
    try: ft.set_variation_by_axes([32,900])
    except Exception: pass
    return ft
random.seed(4)
def mk(i,t,sz,cuts,track=0):
    ft=f(sz); w=sum(int(ft.getlength(c))+track for c in t)
    im=Image.new('L',(w+160,int(sz*1.35)),0); d=ImageDraw.Draw(im); x=80
    for c in t:
        d.text((x,sz*0.05),c,font=ft,fill=255); x+=ft.getlength(c)+track
    for _ in range(cuts): # dry-brush slashes
        y=random.uniform(.25,1.05)*sz; x0=random.uniform(0,im.width*.8); l=random.uniform(.15,.5)*im.width; h=random.uniform(2,6)
        d.polygon([(x0,y),(x0+l,y-l*.10-h/2),(x0+l*.6,y-l*.05+h/2)],fill=0)
    im.save(f'{out}/t{i}.pgm')
mk(0,'STORM vs CRUST',260,16,-6); mk(1,'VESK',260,9,-2); mk(2,'THE STORM-CALLER',120,0,8); mk(3,'OTTO',260,9,-2); mk(4,'BAKER. ON HIS BREAK.',120,0,6); mk(5,'PERFECTLY TOASTED.',200,6,2)
