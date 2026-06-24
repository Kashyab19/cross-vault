#!/usr/bin/env python3
"""Round 2 icon concepts — deliberately avoiding lock/keyhole/shield cliches.
Distinctive, minimal marks for an 'everything encrypted' manager. US palette."""
import math, os
from PIL import Image, ImageDraw, ImageFont

S = 512; SS = 4; N = S*SS; c = N/2
NAVY=(10,49,97,255); NAVY_DK=(6,30,62,255); RED=(179,25,66,255); WHITE=(246,248,251,255)

def base():
    img=Image.new("RGBA",(N,N),(0,0,0,0)); bg=Image.new("RGBA",(N,N),NAVY)
    gd=ImageDraw.Draw(bg)
    for y in range(N):
        t=y/N; gd.line([(0,y),(N,y)],fill=tuple(int(NAVY[i]*(1-t)+NAVY_DK[i]*t) for i in range(3))+(255,))
    m=Image.new("L",(N,N),0); ImageDraw.Draw(m).rounded_rectangle([0,0,N,N],radius=int(N*0.22),fill=255)
    img.paste(bg,(0,0),m); return img

def dots(img):
    """•••• — the universal mark of a masked secret. A password field, abstracted."""
    d=ImageDraw.Draw(img)
    r=N*0.055; gap=N*0.155; n=4
    total=(n-1)*gap; x0=c-total/2; y=c
    for i in range(n):
        col = RED if i==n-1 else WHITE
        x=x0+i*gap
        d.ellipse([x-r,y-r,x+r,y+r],fill=col)
    return img

def dots_field(img):
    """•••• inside a rounded 'field' — reads instantly as a secure input."""
    d=ImageDraw.Draw(img)
    fw,fh=N*0.56,N*0.30
    d.rounded_rectangle([c-fw/2,c-fh/2,c+fw/2,c+fh/2],radius=int(N*0.06),
                        outline=WHITE,width=int(N*0.018))
    r=N*0.045; gap=N*0.115; n=4; total=(n-1)*gap; x0=c-total/2
    for i in range(n):
        col=RED if i==n-1 else WHITE
        d.ellipse([x0+i*gap-r,c-r,x0+i*gap+r,c+r],fill=col)
    return img

def cipher_grid(img):
    """A 3x3 cipher matrix — some cells lit. Techy, encryption-block feel."""
    d=ImageDraw.Draw(img)
    cell=N*0.13; gap=N*0.045; size=3
    span=size*cell+(size-1)*gap; o=c-span/2
    lit={(0,0),(1,1),(2,0),(0,2),(2,2)}; red={(1,1)}
    for r_ in range(size):
        for cc in range(size):
            x=o+cc*(cell+gap); y=o+r_*(cell+gap)
            on=(r_,cc) in lit
            col = RED if (r_,cc) in red else (WHITE if on else None)
            if col:
                d.rounded_rectangle([x,y,x+cell,y+cell],radius=int(cell*0.28),fill=col)
            else:
                d.rounded_rectangle([x,y,x+cell,y+cell],radius=int(cell*0.28),
                                    outline=WHITE,width=int(N*0.010))
    return img

def redacted(img):
    """Stacked 'redacted' bars of varying width — any secret, hidden. Original + minimal."""
    d=ImageDraw.Draw(img)
    widths=[0.46,0.34,0.42]; cols=[WHITE,RED,WHITE]
    bh=N*0.085; gap=N*0.065
    total=len(widths)*bh+(len(widths)-1)*gap; y=c-total/2
    for w,col in zip(widths,cols):
        bw=N*w
        d.rounded_rectangle([c-bw/2,y,c-bw/2+bw,y+bh],radius=int(bh*0.5),fill=col)
        y+=bh+gap
    return img

def monogram_c(img):
    """A bold 'C' whose gap is bridged by a red bar — a clasp/seal. Brandable."""
    d=ImageDraw.Draw(img)
    R=N*0.26; w=int(N*0.10); box=[c-R,c-R,c+R,c+R]
    d.arc(box,start=300,end=240,fill=WHITE,width=w)
    # red clasp bridging the opening on the right
    a0=math.radians(300); a1=math.radians(240)
    p0=(c+R*math.cos(a0),c+R*math.sin(a0)); p1=(c+R*math.cos(a1),c+R*math.sin(a1))
    d.line([p0,p1],fill=RED,width=int(N*0.05))
    return img

V={"dots":dots,"dots_field":dots_field,"cipher_grid":cipher_grid,
   "redacted":redacted,"monogram_c":monogram_c}
os.makedirs("/tmp/cw_v2",exist_ok=True); thumbs=[]
for name,fn in V.items():
    out=fn(base()).resize((S,S),Image.LANCZOS)
    flat=Image.new("RGB",(S,S),NAVY[:3]); flat.paste(out,(0,0),out)
    flat.save(f"/tmp/cw_v2/{name}.png"); thumbs.append((name,flat))

cols=3; rows=2; pad=20; lbl=38
sheet=Image.new("RGB",(S*cols+pad*(cols+1),(S+lbl)*rows+pad*(rows+1)),(235,237,240))
ds=ImageDraw.Draw(sheet)
try: font=ImageFont.truetype("/System/Library/Fonts/Helvetica.ttc",28)
except: font=ImageFont.load_default()
for idx,(name,im) in enumerate(thumbs):
    r_,cc=divmod(idx,cols)
    x=pad+cc*(S+pad); y=pad+r_*(S+lbl+pad)
    sheet.paste(im,(x,y)); ds.text((x+6,y+S+4),name,fill=(20,20,20),font=font)
sheet.save("/tmp/cw_v2/sheet.png"); print("ok")
