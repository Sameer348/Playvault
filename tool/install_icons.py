"""Installs build/brand/*.png (from tool/render_brand_test.dart) as the
Android launcher icons and the iOS app icon. Run: python3 tool/install_icons.py"""
import json, os
from PIL import Image, ImageDraw

root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
b = lambda n: Image.open(os.path.join(root, 'build/brand', n)).convert('RGBA')
icon, fg, bg = b('icon_1024.png'), b('adaptive_fg_1024.png'), b('adaptive_bg_1024.png')
res = os.path.join(root, 'android/app/src/main/res')

# Monochrome layer for Android 13 themed icons: the mark's silhouette.
mono = Image.new('RGBA', fg.size, (255, 255, 255, 0))
mono.putalpha(fg.getchannel('A'))

def rounded(img, px):
    im = img.resize((px, px), Image.LANCZOS)
    m = Image.new('L', (px * 4, px * 4), 0)
    ImageDraw.Draw(m).rounded_rectangle((0, 0, px * 4 - 1, px * 4 - 1), radius=px * 4 * 0.22, fill=255)
    im.putalpha(m.resize((px, px), Image.LANCZOS))
    return im

def circle(img, px):
    im = img.resize((px, px), Image.LANCZOS)
    m = Image.new('L', (px * 4, px * 4), 0)
    ImageDraw.Draw(m).ellipse((0, 0, px * 4 - 1, px * 4 - 1), fill=255)
    im.putalpha(m.resize((px, px), Image.LANCZOS))
    return im

for d, scale in [('mdpi', 1), ('hdpi', 1.5), ('xhdpi', 2), ('xxhdpi', 3), ('xxxhdpi', 4)]:
    out = os.path.join(res, f'mipmap-{d}')
    os.makedirs(out, exist_ok=True)
    legacy, layer = int(48 * scale), int(108 * scale)
    rounded(icon, legacy).save(os.path.join(out, 'ic_launcher.png'))
    circle(icon, legacy).save(os.path.join(out, 'ic_launcher_round.png'))
    fg.resize((layer, layer), Image.LANCZOS).save(os.path.join(out, 'ic_launcher_foreground.png'))
    bg.convert('RGB').resize((layer, layer), Image.LANCZOS).save(os.path.join(out, 'ic_launcher_background.png'))
    mono.resize((layer, layer), Image.LANCZOS).save(os.path.join(out, 'ic_launcher_monochrome.png'))

any_dir = os.path.join(res, 'mipmap-anydpi-v26')
os.makedirs(any_dir, exist_ok=True)
xml = '''<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@mipmap/ic_launcher_background"/>
    <foreground android:drawable="@mipmap/ic_launcher_foreground"/>
    <monochrome android:drawable="@mipmap/ic_launcher_monochrome"/>
</adaptive-icon>
'''
for n in ('ic_launcher.xml', 'ic_launcher_round.xml'):
    open(os.path.join(any_dir, n), 'w').write(xml)

# iOS: opaque, full bleed (the system applies the corner mask).
rgb = icon.convert('RGB')
appicon = os.path.join(root, 'ios/Runner/Assets.xcassets/AppIcon.appiconset')
contents = json.load(open(os.path.join(appicon, 'Contents.json')))
for img in contents['images']:
    px = int(round(float(img['size'].split('x')[0]) * int(img['scale'][:-1])))
    rgb.resize((px, px), Image.LANCZOS).save(os.path.join(appicon, img['filename']))

# Play Store listing icon: 512x512 PNG.
store = os.path.join(root, 'store/google_play')
os.makedirs(store, exist_ok=True)
rgb.resize((512, 512), Image.LANCZOS).save(os.path.join(store, 'icon_512.png'))
print('icons installed')
