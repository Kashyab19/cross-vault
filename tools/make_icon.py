#!/usr/bin/env python3
"""CrossVault app icon: a cipher matrix that secretly spells 'C'.

Looks like encrypted noise — a grid of cells — until you notice the lit cells form a
letter. Meaning hidden in plain sight: the whole concept of the product in one mark.
Category-agnostic, distinctive, US palette (Old Glory navy + red on white).
Rendered at 4x, output 1024px, flattened (no alpha) for the App Store.
"""
import os
from PIL import Image, ImageDraw

S = 1024; SS = 4; N = S * SS; c = N / 2
NAVY=(10,49,97,255); NAVY_DK=(6,30,62,255); RED=(179,25,66,255); WHITE=(247,249,252,255)
# faint "ciphertext" cells — visible enough to read as a matrix, quiet enough to recede
FAINT=(255,255,255,28)

# --- background ---
img=Image.new("RGBA",(N,N),(0,0,0,0)); bg=Image.new("RGBA",(N,N),NAVY); gd=ImageDraw.Draw(bg)
for y in range(N):
    t=y/N; gd.line([(0,y),(N,y)],fill=tuple(int(NAVY[i]*(1-t)+NAVY_DK[i]*t) for i in range(3))+(255,))
m=Image.new("L",(N,N),0); ImageDraw.Draw(m).rounded_rectangle([0,0,N,N],radius=int(N*0.22),fill=255)
img.paste(bg,(0,0),m)
d=ImageDraw.Draw(img,"RGBA")

# --- 5x5 cipher matrix; lit cells spell C ---
g=5
cell=N*0.118
gap=N*0.040
span=g*cell+(g-1)*gap
o=c-span/2
C=["01110",
   "10001",
   "10000",
   "10001",
   "01110"]
RED_CELL=(0,2)   # top-middle accent — sits on the C's top bar
rad=int(cell*0.30)

for r_ in range(g):
    for cc in range(g):
        x=o+cc*(cell+gap); y=o+r_*(cell+gap)
        box=[x,y,x+cell,y+cell]
        if C[r_][cc]=="1":
            col = RED if (r_,cc)==RED_CELL else WHITE
            d.rounded_rectangle(box,radius=rad,fill=col)
        else:
            # faint filled cell = the surrounding "ciphertext"
            d.rounded_rectangle(box,radius=rad,fill=FAINT)

# --- downsample + flatten ---
final=img.resize((S,S),Image.LANCZOS)
flat=Image.new("RGB",(S,S),NAVY[:3]); flat.paste(final,(0,0),final)
out="App/Resources/Assets.xcassets/AppIcon.appiconset/icon_1024.png"
os.makedirs(os.path.dirname(out),exist_ok=True)
flat.save(out); flat.save("/tmp/cw_icon_preview.png")
print("wrote",out)
