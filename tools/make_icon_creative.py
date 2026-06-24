#!/usr/bin/env python3
"""Creative 'makes people ask' icon concepts — each hides a meaning.
The mark should provoke curiosity (fitting for an encryption product: hidden in plain sight)."""
import math, os
from PIL import Image, ImageDraw, ImageFont

S=512; SS=4; N=S*SS; c=N/2
NAVY=(10,49,97,255); NAVY_DK=(6,30,62,255); RED=(179,25,66,255); WHITE=(246,248,251,255)
FAINT=(255,255,255,38)

def base():
    img=Image.new("RGBA",(N,N),(0,0,0,0)); bg=Image.new("RGBA",(N,N),NAVY); gd=ImageDraw.Draw(bg)
    for y in range(N):
        t=y/N; gd.line([(0,y),(N,y)],fill=tuple(int(NAVY[i]*(1-t)+NAVY_DK[i]*t) for i in range(3))+(255,))
    m=Image.new("L",(N,N),0); ImageDraw.Draw(m).rounded_rectangle([0,0,N,N],radius=int(N*0.22),fill=255)
    img.paste(bg,(0,0),m); return img

def braille_c(img):
    """Braille for 'C' (dots 1 & 4 = top row) in a 2x3 cell. A hidden letter — people ask 'why two dots?'.
    Shown with all 6 cell positions faint, the 'C' dots solid (one red)."""
    d=ImageDraw.Draw(img)
    r=N*0.055; faint_r=N*0.052
    colx=[c-N*0.10, c+N*0.10]; rowy=[c-N*0.165, c, c+N*0.165]
    onpos={(0,0),(0,1)}  # top row both -> Braille 'C'
    redpos={(0,1)}
    for ri,y in enumerate(rowy):
        for ci,x in enumerate(colx):
            if (ri,ci) in onpos:
                col = RED if (ri,ci) in redpos else WHITE
                d.ellipse([x-r,y-r,x+r,y+r],fill=col)
            else:
                d.ellipse([x-faint_r,y-faint_r,x+faint_r,y+faint_r],fill=FAINT)
    return img

def hidden_c_grid(img):
    """A 5x5 cipher matrix whose LIT cells spell the letter 'C'. Looks abstract until you see it."""
    d=ImageDraw.Draw(img)
    g=5; cell=N*0.092; gap=N*0.028
    span=g*cell+(g-1)*gap; o=c-span/2
    C=["01110","10001","10000","10001","01110"]  # letter C
    for r_ in range(g):
        for cc in range(g):
            x=o+cc*(cell+gap); y=o+r_*(cell+gap)
            if C[r_][cc]=="1":
                col=RED if (r_,cc)==(0,2) else WHITE
                d.rounded_rectangle([x,y,x+cell,y+cell],radius=int(cell*0.3),fill=col)
            else:
                d.rounded_rectangle([x,y,x+cell,y+cell],radius=int(cell*0.3),fill=FAINT)
    return img

def sigil(img):
    """An invented cipher glyph — looks like a character from an unknown alphabet."""
    d=ImageDraw.Draw(img)
    w=int(N*0.07)
    # vertical spine
    d.line([(c,c-N*0.22),(c,c+N*0.22)],fill=WHITE,width=w)
    # upper-left hook
    d.arc([c-N*0.20,c-N*0.24,c+N*0.0,c-N*0.04],start=90,end=270,fill=WHITE,width=w)
    # lower-right hook
    d.arc([c-N*0.0,c+N*0.04,c+N*0.20,c+N*0.24],start=270,end=90,fill=WHITE,width=w)
    # red node at center
    d.ellipse([c-N*0.05,c-N*0.05,c+N*0.05,c+N*0.05],fill=RED)
    return img

def cross_negative(img):
    """A disc with a '+' (Cross) cut as negative space, one quadrant red — 'CrossVault', hidden."""
    R=N*0.27
    layer=Image.new("RGBA",(N,N),(0,0,0,0)); ld=ImageDraw.Draw(layer)
    ld.ellipse([c-R,c-R,c+R,c+R],fill=WHITE)
    # red quadrant accent
    ld.pieslice([c-R,c-R,c+R,c+R],start=-90,end=0,fill=RED)
    # cut a plus out of the middle (negative space to navy)
    aw=N*0.075; al=N*0.34
    ld.rectangle([c-aw/2,c-al/2,c+aw/2,c+al/2],fill=(0,0,0,0))
    ld.rectangle([c-al/2,c-aw/2,c+al/2,c+aw/2],fill=(0,0,0,0))
    # composite with transparency punching through to background
    out=img.copy()
    # Need the plus to show navy bg: paste layer where alpha>0
    out.alpha_composite(layer)
    return out

V={"braille_c":braille_c,"hidden_c_grid":hidden_c_grid,"sigil":sigil,"cross_negative":cross_negative}
os.makedirs("/tmp/cw_cr",exist_ok=True); thumbs=[]
for name,fn in V.items():
    res=fn(base())
    out=res.resize((S,S),Image.LANCZOS)
    flat=Image.new("RGB",(S,S),NAVY[:3]); flat.paste(out,(0,0),out)
    flat.save(f"/tmp/cw_cr/{name}.png"); thumbs.append((name,flat))

cols=2; rows=2; pad=22; lbl=40
sheet=Image.new("RGB",(S*cols+pad*(cols+1),(S+lbl)*rows+pad*(rows+1)),(235,237,240))
ds=ImageDraw.Draw(sheet)
try: font=ImageFont.truetype("/System/Library/Fonts/Helvetica.ttc",30)
except: font=ImageFont.load_default()
for idx,(name,im) in enumerate(thumbs):
    r_,cc=divmod(idx,cols); x=pad+cc*(S+pad); y=pad+r_*(S+lbl+pad)
    sheet.paste(im,(x,y)); ds.text((x+6,y+S+4),name,fill=(20,20,20),font=font)
sheet.save("/tmp/cw_cr/sheet.png"); print("ok")
