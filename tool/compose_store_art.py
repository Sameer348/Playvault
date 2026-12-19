"""Composes Play Store screenshots (1080x1920, captioned) and the feature
graphic (1024x500) from build/raw_shots/*.png and build/brand/*.png.
Run: python3 tool/compose_store_art.py"""
import os
from PIL import Image, ImageDraw, ImageFilter, ImageFont

root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
raw = os.path.join(root, 'build/raw_shots')
out = os.path.join(root, 'store/google_play/screenshots')
os.makedirs(out, exist_ok=True)
AV = '/System/Library/Fonts/Avenir Next.ttc'
font = lambda size, idx: ImageFont.truetype(AV, size, index=idx)  # 0 bold, 8 demi, 7 regular

BG_TOP, BG_BOT = (28, 54, 43), (12, 20, 17)
GOLD, CREAM, MUTED = (230, 184, 92), (242, 235, 221), (169, 183, 173)

def gradient(w, h, top, bot, glow=True):
    im = Image.new('RGB', (w, h))
    d = ImageDraw.Draw(im)
    for y in range(h):
        t = y / (h - 1)
        d.line([(0, y), (w, y)], fill=tuple(int(top[i] + (bot[i] - top[i]) * t) for i in range(3)))
    if glow:
        g = Image.new('L', (w, h), 0)
        ImageDraw.Draw(g).ellipse((-w * 0.3, -h * 0.25, w * 0.9, h * 0.35), fill=90)
        g = g.filter(ImageFilter.GaussianBlur(w * 0.15))
        im = Image.composite(Image.new('RGB', (w, h), (67, 181, 129)), im, g)
    return im

def wrap(d, text, f, maxw):
    words, lines, cur = text.split(), [], ''
    for w in words:
        t = (cur + ' ' + w).strip()
        if d.textlength(t, font=f) <= maxw:
            cur = t
        else:
            lines.append(cur); cur = w
    lines.append(cur)
    return lines

def phone(shot, width):
    """Screenshot in a rounded device frame with a soft shadow."""
    s = Image.open(shot).convert('RGB')
    h = int(s.height * width / s.width)
    s = s.resize((width, h), Image.LANCZOS)
    bezel = int(width * 0.028)
    W, H = width + bezel * 2, h + bezel * 2
    r_out, r_in = int(width * 0.13), int(width * 0.105)
    frame = Image.new('RGBA', (W, H), (0, 0, 0, 0))
    ImageDraw.Draw(frame).rounded_rectangle((0, 0, W - 1, H - 1), r_out, fill=(8, 12, 10, 255), outline=(70, 90, 80, 255), width=3)
    m = Image.new('L', (width, h), 0)
    ImageDraw.Draw(m).rounded_rectangle((0, 0, width - 1, h - 1), r_in, fill=255)
    frame.paste(s, (bezel, bezel), m)
    return frame

def shadow_paste(canvas, img, x, y, blur=40, alpha=150):
    sh = Image.new('RGBA', canvas.size, (0, 0, 0, 0))
    a = img.getchannel('A').point(lambda v: alpha if v else 0)
    blk = Image.new('RGBA', img.size, (0, 0, 0, 255)); blk.putalpha(a)
    sh.paste(blk, (x, y + 24), blk)
    sh = sh.filter(ImageFilter.GaussianBlur(blur))
    canvas.alpha_composite(sh)
    canvas.alpha_composite(img, (x, y))

SHOTS = [
    ('01_home.png', 'ONE APP, MANY GAMES', 'All your games in one app'),
    ('03_ludo.png', 'BOARD GAMES', 'Ludo for up to 4 players'),
    ('05_chess.png', 'PLAY THE COMPUTER', 'Chess with three levels'),
    ('07_water.png', 'COLOUR PUZZLES', 'Relax with Water Sort'),
    ('02_library.png', 'BROWSE BY CATEGORY', 'Puzzles, cards and words'),
    ('06_spider.png', 'CARD GAMES', 'Spider, Klondike, FreeCell'),
    ('04_details.png', 'YOUR WAY', 'Pick mode and players'),
    ('08_settings.png', 'PRIVATE BY DESIGN', 'No ads. No accounts.'),
]

W, H = 1080, 1920
for i, (src, kicker, title) in enumerate(SHOTS, 1):
    c = gradient(W, H, BG_TOP, BG_BOT).convert('RGBA')
    d = ImageDraw.Draw(c)
    fk, ft = font(36, 8), font(70, 0)
    d.text((W / 2, 120), kicker, font=fk, fill=GOLD, anchor='mm')
    y = 190
    for line in wrap(d, title, ft, W - 140):
        d.text((W / 2, y), line, font=ft, fill=CREAM, anchor='ma')
        y += 92
    ph = phone(os.path.join(raw, src), 640)
    px = (W - ph.width) // 2
    py = max(y + 50, 380)
    shadow_paste(c, ph, px, py)
    c.convert('RGB').save(os.path.join(out, f'{i:02d}_{src[3:]}'), optimize=True)

# Feature graphic 1024x500: brand mark + name + tagline + two phones.
FW, FH = 1024, 500
f = gradient(FW, FH, (30, 70, 52), (12, 22, 18)).convert('RGBA')
d = ImageDraw.Draw(f)
mark = Image.open(os.path.join(root, 'build/brand/icon_1024.png')).convert('RGBA').resize((132, 132), Image.LANCZOS)
mm = Image.new('L', (132, 132), 0); ImageDraw.Draw(mm).rounded_rectangle((0, 0, 131, 131), 30, fill=255)
mark.putalpha(mm)
shadow_paste(f, mark, 64, 92, blur=18, alpha=120)
d.text((64, 254), 'Playvault', font=font(72, 0), fill=CREAM)
d.text((66, 340), 'Offline games collection', font=font(32, 8), fill=GOLD)
d.text((66, 388), 'No ads  ·  No accounts  ·  No internet needed', font=font(22, 7), fill=MUTED)
for src, x, y, w in [('03_ludo.png', 640, 70, 190), ('07_water.png', 800, 40, 190)]:
    p = phone(os.path.join(raw, src), w)
    shadow_paste(f, p, x, y, blur=16, alpha=140)
f.convert('RGB').save(os.path.join(root, 'store/google_play/feature_graphic_1024x500.png'), optimize=True)
print('done')
