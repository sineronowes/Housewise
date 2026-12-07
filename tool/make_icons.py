#!/usr/bin/env python3
"""Builds launcher icons (legacy + adaptive), the in-app logo, the 512px store icon
and the 1024x500 feature graphic from assets_src/icon_source.jpg. Needs Pillow.
Run from the project root."""
import os
from PIL import Image, ImageDraw, ImageFont

SRC = "assets_src/icon_source.jpg"
CROP = (206, 206, 818, 818)       # the marble tile without its outer corners
NAVY = (7, 13, 26)
NAVY2 = (15, 26, 46)
GOLD = (217, 179, 107)
FONT = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"


def tile():
    return Image.open(SRC).convert("RGB").crop(CROP)


def rounded(img, px, radius_frac):
    img = img.resize((px, px), Image.LANCZOS).convert("RGBA")
    ss = 4
    mask = Image.new("L", (px * ss, px * ss), 0)
    ImageDraw.Draw(mask).rounded_rectangle(
        [0, 0, px * ss - 1, px * ss - 1], radius=int(px * ss * radius_frac), fill=255)
    mask = mask.resize((px, px), Image.LANCZOS)
    out = Image.new("RGBA", (px, px), (0, 0, 0, 0))
    out.paste(img, (0, 0), mask)
    return out


def adaptive_foreground(px):
    """Tile at about 64% of the canvas so the text stays inside the safe zone."""
    inner = int(px * 0.64)
    canvas = Image.new("RGBA", (px, px), (0, 0, 0, 0))
    t = rounded(tile(), inner, 0.16)
    canvas.paste(t, ((px - inner) // 2, (px - inner) // 2), t)
    return canvas


def font(size):
    try:
        return ImageFont.truetype(FONT, size)
    except OSError:
        return ImageFont.load_default()


def main():
    res = "assets_android/res"
    legacy = {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}
    fg = {"mdpi": 108, "hdpi": 162, "xhdpi": 216, "xxhdpi": 324, "xxxhdpi": 432}
    for k, px in legacy.items():
        os.makedirs(f"{res}/mipmap-{k}", exist_ok=True)
        rounded(tile(), px, 0.2).save(f"{res}/mipmap-{k}/ic_launcher.png")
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
                '    <color name="ic_launcher_background">#070D1A</color>\n</resources>\n')

    # in-app logo
    os.makedirs("assets", exist_ok=True)
    rounded(tile(), 160, 0.2).save("assets/logo.png", optimize=True)

    # Play Store icon (square, no transparency)
    os.makedirs("store", exist_ok=True)
    tile().resize((512, 512), Image.LANCZOS).save("store/icon_512.png")

    # feature graphic 1024x500
    W, H = 1024, 500
    bg = Image.new("RGB", (W, H), NAVY)
    px = bg.load()
    for y in range(H):
        for x in range(W):
            t = (x / W * 0.6 + y / H * 0.4)
            px[x, y] = tuple(int(NAVY[i] * (1 - t) + NAVY2[i] * t) for i in range(3))
    bg = bg.convert("RGBA")
    t = rounded(tile(), 380, 0.16)
    bg.paste(t, (70, 60), t)
    d = ImageDraw.Draw(bg)
    d.text((490, 205), "Housewise", font=font(68), fill=GOLD + (255,), anchor="lm")
    d.text((494, 285), "Financial & Utility Manager", font=font(28), fill=(232, 237, 247, 255), anchor="lm")
    d.text((494, 335), "Works offline  |  English + Urdu", font=font(24), fill=(147, 160, 184, 255), anchor="lm")
    bg.convert("RGB").save("store/feature_graphic_1024x500.png")
    print("icons written")


if __name__ == "__main__":
    main()
