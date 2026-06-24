#!/usr/bin/env python3
"""Generate several app-icon symbol options in the US palette for review."""
import math, os
from PIL import Image, ImageDraw, ImageFont

S = 512
SS = 4
N = S * SS
NAVY = (10, 49, 97, 255)
NAVY_DK = (7, 35, 71, 255)
RED = (179, 25, 66, 255)
WHITE = (245, 247, 250, 255)
GOLD = (216, 178, 92, 255)

def base():
    img = Image.new("RGBA", (N, N), (0, 0, 0, 0))
    bg = Image.new("RGBA", (N, N), NAVY)
    gd = ImageDraw.Draw(bg)
    for y in range(N):
        t = y / N
        gd.line([(0, y), (N, y)], fill=tuple(int(NAVY[i]*(1-t)+NAVY_DK[i]*t) for i in range(3))+(255,))
    mask = Image.new("L", (N, N), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0,0,N,N], radius=int(N*0.22), fill=255)
    img.paste(bg, (0,0), mask)
    return img

c = N/2

def keyhole(img):
    """A keyhole in a shield — security, ties to the lock thesis."""
    d = ImageDraw.Draw(img)
    # shield
    w = N*0.30
    top = c - N*0.26
    pts = [(c-w, top), (c+w, top), (c+w, c+N*0.04),
           (c, c+N*0.30), (c-w, c+N*0.04)]
    d.polygon(pts, fill=WHITE)
    # keyhole
    r = N*0.075
    d.ellipse([c-r, c-N*0.10-r, c+r, c-N*0.10+r], fill=NAVY)
    d.polygon([(c-r*0.55, c-N*0.10), (c+r*0.55, c-N*0.10),
               (c+r*0.95, c+N*0.10), (c-r*0.95, c+N*0.10)], fill=NAVY)
    # red accent dot at top
    d.ellipse([c-N*0.018, top+N*0.03, c+N*0.018, top+N*0.066], fill=RED)
    return img

def monogram(img):
    """A clean geometric 'C' ring with a red gap (open vault)."""
    d = ImageDraw.Draw(img)
    R = N*0.26
    width = int(N*0.085)
    box = [c-R, c-R, c+R, c+R]
    d.arc(box, start=320, end=220, fill=WHITE, width=width)
    # red endpoint caps
    for ang in (320, 220):
        x = c + R*math.cos(math.radians(ang))
        y = c + R*math.sin(math.radians(ang))
        d.ellipse([x-width/2, y-width/2, x+width/2, y+width/2], fill=RED)
    return img

def stacked_cards(img):
    """Three offset cards — literal wallet."""
    d = ImageDraw.Draw(img)
    cw, ch = N*0.46, N*0.30
    offs = [(-N*0.07, N*0.10, RED), (0, 0, WHITE), (N*0.07, -N*0.10, GOLD)]
    for dx, dy, col in offs:
        x0, y0 = c-cw/2+dx, c-ch/2+dy
        d.rounded_rectangle([x0, y0, x0+cw, y0+ch], radius=int(N*0.035), fill=col)
    # magnetic stripe on top card
    d.rectangle([c-cw/2+N*0.07, c-ch/2-N*0.10+N*0.05, c+cw/2+N*0.07, c-ch/2-N*0.10+N*0.085], fill=NAVY)
    return img

def aperture_smooth(img):
    """Cleaner iris: concentric ring with offset opening + red lens."""
    d = ImageDraw.Draw(img)
    R = N*0.27
    d.ellipse([c-R, c-R, c+R, c+R], outline=WHITE, width=int(N*0.05))
    # six short blades inside
    rin = N*0.13
    for i in range(6):
        a = math.radians(60*i+15)
        x0 = c + rin*math.cos(a); y0 = c + rin*math.sin(a)
        x1 = c + (R-N*0.05)*math.cos(a+0.5); y1 = c + (R-N*0.05)*math.sin(a+0.5)
        d.line([(x0,y0),(x1,y1)], fill=WHITE, width=int(N*0.022))
    d.ellipse([c-rin*0.5, c-rin*0.5, c+rin*0.5, c+rin*0.5], fill=RED)
    return img

variants = {"keyhole": keyhole, "monogram": monogram,
            "cards": stacked_cards, "aperture2": aperture_smooth}

os.makedirs("/tmp/cw_variants", exist_ok=True)
thumbs = []
for name, fn in variants.items():
    img = fn(base())
    out = img.resize((S, S), Image.LANCZOS)
    flat = Image.new("RGB", (S, S), NAVY[:3]); flat.paste(out, (0,0), out)
    p = f"/tmp/cw_variants/{name}.png"; flat.save(p); thumbs.append((name, flat))

# contact sheet 2x2 with labels
pad, lbl = 24, 40
sheet = Image.new("RGB", (S*2+pad*3, S*2+pad*3+lbl*2), (235,237,240))
ds = ImageDraw.Draw(sheet)
try: font = ImageFont.truetype("/System/Library/Fonts/Helvetica.ttc", 30)
except: font = ImageFont.load_default()
for idx,(name,im) in enumerate(thumbs):
    r,cc = divmod(idx,2)
    x = pad+cc*(S+pad); y = pad+r*(S+pad+lbl)
    sheet.paste(im,(x,y)); ds.text((x+6,y+S+4), name, fill=(20,20,20), font=font)
sheet.save("/tmp/cw_variants/sheet.png")
print("ok")
