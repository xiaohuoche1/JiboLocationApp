#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""生成季伯定位 App 图标（代码绘制，不用生图额度）"""
import os
from PIL import Image, ImageDraw, ImageFilter

OUT = os.path.join(os.path.dirname(__file__), "..", "Resources", "Assets.xcassets", "AppIcon.appiconset")

ACCENT = (46, 230, 168)
ALT = (52, 196, 255)


def vgrad(w, h, top, bottom):
    img = Image.new("RGB", (1, h))
    for y in range(h):
        t = 0 if h == 1 else y / (h - 1)
        img.putpixel((0, y), tuple(int(top[i] + (bottom[i] - top[i]) * t) for i in range(3)))
    return img.resize((w, h)).convert("RGBA")


def build(size=1024):
    img = vgrad(size, size, (13, 22, 36), (4, 6, 10))

    # 光斑
    layer = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    d.ellipse([-size * 0.25, -size * 0.3, size * 0.75, size * 0.7], fill=(46, 230, 168, 60))
    d.ellipse([size * 0.5, size * 0.45, size * 1.3, size * 1.25], fill=(52, 196, 255, 46))
    layer = layer.filter(ImageFilter.GaussianBlur(size * 0.12))
    img.alpha_composite(layer)

    # 定位针
    R = size * 0.195
    cx, cy = size / 2, size * 0.44
    shape = Image.new("L", (size, size), 0)
    sd = ImageDraw.Draw(shape)
    sd.ellipse([cx - R, cy - R, cx + R, cy + R], fill=255)
    sd.polygon([(cx - R * 0.66, cy + R * 0.62),
                (cx + R * 0.66, cy + R * 0.62),
                (cx, cy + R * 1.92)], fill=255)

    grad = vgrad(size, size, (108, 255, 208), (26, 176, 214))
    img.paste(grad, (0, 0), shape)

    # 针孔
    d2 = ImageDraw.Draw(img)
    r2 = R * 0.40
    d2.ellipse([cx - r2, cy - r2, cx + r2, cy + r2], fill=(8, 13, 20))

    # 底部两道弧，做一点科技感
    ring = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    rd = ImageDraw.Draw(ring)
    rd.arc([size * 0.18, size * 0.70, size * 0.82, size * 0.94],
           start=200, end=340, fill=(46, 230, 168, 170), width=int(size * 0.012))
    rd.arc([size * 0.28, size * 0.75, size * 0.72, size * 0.90],
           start=200, end=340, fill=(52, 196, 255, 110), width=int(size * 0.008))
    ring = ring.filter(ImageFilter.GaussianBlur(size * 0.004))
    img.alpha_composite(ring)

    return img.convert("RGB")


SIZES = {
    "Icon-20@2x.png": 40, "Icon-20@3x.png": 60,
    "Icon-29@2x.png": 58, "Icon-29@3x.png": 87,
    "Icon-40@2x.png": 80, "Icon-40@3x.png": 120,
    "Icon-60@2x.png": 120, "Icon-60@3x.png": 180,
    "Icon-1024.png": 1024,
}

if __name__ == "__main__":
    master = build(1024)
    for name, s in SIZES.items():
        master.resize((s, s), Image.LANCZOS).save(os.path.join(OUT, name))
    master.save(os.path.join(OUT, "..", "..", "..", "icon-preview.png"))
    print("icons:", ", ".join(SIZES))
