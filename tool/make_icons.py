#!/usr/bin/env python3
"""Generates launcher icons (legacy + adaptive), the 512px store icon and the
1024x500 feature graphic. Needs Pillow. Run from the project root."""
import os
from PIL import Image, ImageDraw, ImageFont

TEAL = (15, 118, 110)
TEAL_DARK = (8, 78, 74)
GOLD = (245, 179, 1)
FONT = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
SS = 4  # supersampling


def font(size):
    try:
        return ImageFont.truetype(FONT, size)
    except OSError:
        return ImageFont.load_default()


def gradient(size_w, size_h):
    img = Image.new("RGB", (size_w, size_h), TEAL)
    px = img.load()
    for y in range(size_h):
        t = y / max(1, size_h - 1)
        c = tuple(int(TEAL[i] * (1 - t) + TEAL_DARK[i] * t) for i in range(3))
        for x in range(size_w):
            px[x, y] = c
    return img


def draw_house(d, cx, cy, s):
    """White house with a gold 'Rs' coin. s = overall width of the roof."""
    white = (255, 255, 255, 255)
    d.polygon([(cx - 0.5 * s, cy - 0.02 * s), (cx, cy - 0.5 * s), (cx + 0.5 * s, cy - 0.02 * s)], fill=white)
    d.rounded_rectangle([cx - 0.38 * s, cy - 0.06 * s, cx + 0.38 * s, cy + 0.44 * s], radius=0.05 * s, fill=white)
    r = 0.21 * s
    cyc = cy + 0.2 * s
    d.ellipse([cx - r, cyc - r, cx + r, cyc + r], fill=GOLD + (255,))
    f = font(int(0.2 * s))
    d.text((cx, cyc), "Rs", font=f, fill=TEAL_DARK + (255,), anchor="mm")


def square_icon(px, rounded):
    big = px * SS
    bg = gradient(big, big).convert("RGBA")
    d = ImageDraw.Draw(bg)
    draw_house(d, big / 2, big * 0.5, big * 0.62)
    if rounded:
        mask = Image.new("L", (big, big), 0)
        ImageDraw.Draw(mask).rounded_rectangle([0, 0, big - 1, big - 1], radius=int(big * 0.22), fill=255)
        out = Image.new("RGBA", (big, big), (0, 0, 0, 0))
        out.paste(bg, (0, 0), mask)
        bg = out
    return bg.resize((px, px), Image.LANCZOS)


def adaptive_foreground(px):
    big = px * SS
    img = Image.new("RGBA", (big, big), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    draw_house(d, big / 2, big * 0.52, big * 0.46)  # stays inside the 66dp safe zone
    return img.resize((px, px), Image.LANCZOS)


def main():
    res = "assets_android/res"
    legacy = {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}
    fg = {"mdpi": 108, "hdpi": 162, "xhdpi": 216, "xxhdpi": 324, "xxxhdpi": 432}
    for k, px in legacy.items():
        os.makedirs(f"{res}/mipmap-{k}", exist_ok=True)
        square_icon(px, True).save(f"{res}/mipmap-{k}/ic_launcher.png")
    for k, px in fg.items():
        os.makedirs(f"{res}/drawable-{k}", exist_ok=True)
        adaptive_foreground(px).save(f"{res}/drawable-{k}/ic_launcher_foreground.png")
    os.makedirs(f"{res}/mipmap-anydpi-v26", exist_ok=True)
    with open(f"{res}/mipmap-anydpi-v26/ic_launcher.xml", "w") as f:
        f.write('<?xml version="1.0" encoding="utf-8"?>\n'
                '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
                '    <background android:drawable="@color/ic_launcher_background"/>\n'
                '    <foreground android:drawable="@drawable/ic_launcher_foreground"/>\n'
                '</adaptive-icon>\n')
    os.makedirs(f"{res}/values", exist_ok=True)
    with open(f"{res}/values/ic_launcher_background.xml", "w") as f:
        f.write('<?xml version="1.0" encoding="utf-8"?>\n<resources>\n'
                '    <color name="ic_launcher_background">#0F766E</color>\n</resources>\n')

    os.makedirs("store", exist_ok=True)
    icon = square_icon(512, False).convert("RGB")
    icon.save("store/icon_512.png")

    # feature graphic 1024x500
    W, H = 1024, 500
    bg = gradient(W * 2, H * 2).convert("RGBA")
    d = ImageDraw.Draw(bg)
    tile = square_icon(512, True).resize((560, 560), Image.LANCZOS)
    bg.paste(tile, (90, 120), tile)
    d.text((720, 380), "Housewise", font=font(132), fill=(255, 255, 255, 255), anchor="lm")
    d.text((724, 560), "Budget, bills and everyday tools", font=font(68), fill=(204, 251, 241, 255), anchor="lm")
    d.text((724, 680), "Works offline  |  English + Urdu", font=font(58), fill=(153, 246, 228, 255), anchor="lm")
    bg.resize((W, H), Image.LANCZOS).convert("RGB").save("store/feature_graphic_1024x500.png")
    print("icons written")


if __name__ == "__main__":
    main()
