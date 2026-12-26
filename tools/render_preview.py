#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""按 SwiftUI 版式渲染三张界面预览（代码绘制，不占用生图额度）"""
import os
from PIL import Image, ImageDraw, ImageFont, ImageFilter

S = 2
W, H = 390, 844

C_BG      = (7, 10, 15)
C_CARD_T  = (26, 34, 45)
C_CARD_B  = (17, 23, 32)
C_TEXT    = (243, 246, 250)
C_DIM     = (140, 151, 168)
C_FAINT   = (89, 99, 116)
C_ACCENT  = (46, 230, 168)
C_ALT     = (52, 196, 255)
C_WARN    = (255, 177, 61)
C_DARK    = (9, 14, 20)
C_ACC_DIM = (36, 172, 128)
C_ALT_DIM = (44, 150, 196)

F_REG   = "/usr/share/fonts/opentype/noto/NotoSansCJK-Medium.ttc"
F_BOLD  = "/usr/share/fonts/opentype/noto/NotoSansCJK-Bold.ttc"
F_MONO  = "/usr/share/fonts/truetype/dejavu/DejaVuSansMono.ttf"
F_MONOB = "/usr/share/fonts/truetype/dejavu/DejaVuSansMono-Bold.ttf"

_cache = {}


def font(size, kind="reg"):
    key = (size, kind)
    if key in _cache:
        return _cache[key]
    p = int(round(size * S))
    if kind == "bold":
        f = ImageFont.truetype(F_BOLD, p, index=2)
    elif kind == "mono":
        f = ImageFont.truetype(F_MONO, p)
    elif kind == "monob":
        f = ImageFont.truetype(F_MONOB, p)
    else:
        f = ImageFont.truetype(F_REG, p, index=2)
    _cache[key] = f
    return f


def px(v):
    return int(round(v * S))


def text(d, xy, s, size, color, kind="reg", anchor="la"):
    d.text((px(xy[0]), px(xy[1])), s, font=font(size, kind), fill=color, anchor=anchor)


def wrap(d, s, size, kind, maxw):
    f = font(size, kind)
    lines, cur = [], ""
    for ch in s:
        if f.getlength(cur + ch) > px(maxw) and cur:
            lines.append(cur)
            cur = ch
        else:
            cur += ch
    if cur:
        lines.append(cur)
    return lines


def semi(img, fn):
    layer = Image.new("RGBA", img.size, (0, 0, 0, 0))
    fn(ImageDraw.Draw(layer))
    img.alpha_composite(layer)


def vgrad(w, h, top, bottom):
    img = Image.new("RGB", (1, max(h, 1)))
    for y in range(max(h, 1)):
        t = 0 if h <= 1 else y / (h - 1)
        img.putpixel((0, y), tuple(int(top[i] + (bottom[i] - top[i]) * t) for i in range(3)))
    return img.resize((max(w, 1), max(h, 1))).convert("RGBA")


def card(img, box, r=22, top=C_CARD_T, bottom=C_CARD_B, stroke=(255, 255, 255, 20), sw=1):
    x0, y0, x1, y1 = [px(v) for v in box]
    w, h = x1 - x0, y1 - y0
    r = max(0, min(px(r), min(w, h) // 2))
    g = vgrad(w, h, top, bottom)
    mask = Image.new("L", (w, h), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, w - 1, h - 1], radius=r, fill=255)
    img.paste(g, (x0, y0), mask)
    if stroke:
        semi(img, lambda dd: dd.rounded_rectangle([x0, y0, x1 - 1, y1 - 1], radius=r,
                                                  outline=stroke, width=px(sw)))


def fill_round(img, box, radius, color):
    x0, y0, x1, y1 = [px(v) for v in box]
    r = max(0, min(px(radius), min(x1 - x0, y1 - y0) // 2))
    semi(img, lambda dd: dd.rounded_rectangle([x0, y0, x1 - 1, y1 - 1], radius=r, fill=color))


def stroke_round(img, box, radius, color, sw=1):
    x0, y0, x1, y1 = [px(v) for v in box]
    r = max(0, min(px(radius), min(x1 - x0, y1 - y0) // 2))
    semi(img, lambda dd: dd.rounded_rectangle([x0, y0, x1 - 1, y1 - 1], radius=r,
                                              outline=color, width=px(sw)))


def capsule(img, box, fill=None, outline=None, sw=1):
    x0, y0, x1, y1 = [px(v) for v in box]
    r = (y1 - y0) // 2
    if fill:
        semi(img, lambda dd: dd.rounded_rectangle([x0, y0, x1 - 1, y1 - 1], radius=r, fill=fill))
    if outline:
        semi(img, lambda dd: dd.rounded_rectangle([x0, y0, x1 - 1, y1 - 1], radius=r,
                                                  outline=outline, width=px(sw)))


def gradient_capsule(img, box, top=(56, 205, 255), bottom=C_ACCENT, radius=None):
    x0, y0, x1, y1 = [px(v) for v in box]
    w, h = x1 - x0, y1 - y0
    r = radius if radius is not None else h / 2
    r = max(0, min(px(r), min(w, h) // 2))
    g = vgrad(w, h, top, bottom)
    mask = Image.new("L", (w, h), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, w - 1, h - 1], radius=r, fill=255)
    img.paste(g, (x0, y0), mask)


def hline(img, x0, y, x1, alpha=22):
    semi(img, lambda dd: dd.rectangle([px(x0), px(y), px(x1), px(y) + max(1, px(0.5))],
                                      fill=(255, 255, 255, alpha)))


def vline(img, x, y0, y1, alpha=22):
    semi(img, lambda dd: dd.rectangle([px(x), px(y0), px(x) + max(1, px(0.5)), px(y1)],
                                      fill=(255, 255, 255, alpha)))


def glow(img, specs):
    layer = Image.new("RGBA", img.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    for box, color in specs:
        d.ellipse([px(box[0]), px(box[1]), px(box[2]), px(box[3])], fill=color)
    layer = layer.filter(ImageFilter.GaussianBlur(px(58)))
    img.alpha_composite(layer)


# ---------------- 图标（不透明色） ----------------

def glyph_location(d, cx, cy, color, s=1.0):
    d.polygon([(px(cx), px(cy - 6.4 * s)), (px(cx + 6.4 * s), px(cy + 6.0 * s)),
               (px(cx), px(cy + 2.8 * s)), (px(cx - 6.4 * s), px(cy + 6.0 * s))], fill=color)


def glyph_grid(d, cx, cy, color, s=1.0):
    g, w = 1.9 * s, 4.6 * s
    for dx in (-1, 1):
        for dy in (-1, 1):
            x = cx + (dx * (w + g)) / 2 - w / 2
            y = cy + (dy * (w + g)) / 2 - w / 2
            d.rounded_rectangle([px(x), px(y), px(x + w), px(y + w)], radius=px(1.3), fill=color)


def glyph_person(d, cx, cy, color, s=1.0):
    r = 3.0 * s
    d.ellipse([px(cx - r), px(cy - 6.4 * s), px(cx + r), px(cy - 0.4 * s)], fill=color)
    d.pieslice([px(cx - 5.6 * s), px(cy - 0.8 * s), px(cx + 5.6 * s), px(cy + 8.8 * s)],
               start=180, end=360, fill=color)


def glyph_scope(d, cx, cy, color, s=1.0):
    r = 5.4 * s
    d.ellipse([px(cx - r), px(cy - r), px(cx + r), px(cy + r)], outline=color, width=px(1.4))
    d.ellipse([px(cx - 1.3), px(cy - 1.3), px(cx + 1.3), px(cy + 1.3)], fill=color)


def glyph_check(d, cx, cy, color, s=1.0):
    d.line([(px(cx - 3.6 * s), px(cy + 0.2 * s)),
            (px(cx - 1.0 * s), px(cy + 3.0 * s)),
            (px(cx + 4.0 * s), px(cy - 3.2 * s))],
           fill=color, width=px(2.2), joint="curve")


def glyph_slider(d, cx, cy, color, s=1.0):
    for dy, off in ((-3.6, -1.8), (3.6, 1.8)):
        d.rounded_rectangle([px(cx - 5.8), px(cy + dy - 1.1), px(cx + 5.8), px(cy + dy + 1.1)],
                            radius=px(1.1), fill=color)
        d.ellipse([px(cx + off - 2.3), px(cy + dy - 2.3), px(cx + off + 2.3), px(cy + dy + 2.3)],
                  fill=C_CARD_B, outline=color, width=px(1.3))


def glyph_pin(d, cx, cy, color, s=1.0):
    r = 2.7 * s
    d.ellipse([px(cx - r), px(cy - r * 1.7), px(cx + r), px(cy + r * 0.3)],
              outline=color, width=px(1.35))
    d.line([(px(cx), px(cy + r * 0.3)), (px(cx), px(cy + 4.4 * s))], fill=color, width=px(1.35))


def glyph_stack(d, cx, cy, color, s=1.0):
    for i, y in enumerate((-4.2, 0.0, 4.2)):
        if i == 1:
            d.rounded_rectangle([px(cx - 5.8), px(cy + y - 1.5), px(cx + 5.8), px(cy + y + 1.5)],
                                radius=px(1.3), fill=color)
        else:
            d.rounded_rectangle([px(cx - 5.0), px(cy + y - 1.1), px(cx + 5.0), px(cy + y + 1.1)],
                                radius=px(1.1), outline=color, width=px(1.15))


# ---------------- 通用块 ----------------

def status_bar(d):
    text(d, (28, 14), "9:41", 13.5, C_TEXT, "bold")
    x = 300
    for i in range(4):
        h = 3 + i * 2.1
        d.rounded_rectangle([px(x + i * 4.4), px(26.5 - h), px(x + i * 4.4 + 2.8), px(26.5)],
                            radius=px(1), fill=C_TEXT)
    cx, cy = 336, 22
    for r in (3.4, 6.2, 9.0):
        d.arc([px(cx - r), px(cy - r), px(cx + r), px(cy + r)], start=222, end=318,
              fill=C_TEXT, width=px(1.5))
    d.ellipse([px(cx - 1.1), px(cy - 1.4), px(cx + 1.1), px(cy + 0.8)], fill=C_TEXT)
    d.rounded_rectangle([px(350), px(16), px(371), px(27)], radius=px(3.2), outline=C_TEXT,
                        width=px(1.1))
    d.rounded_rectangle([px(352.4), px(18.4), px(366), px(24.6)], radius=px(1.4), fill=C_TEXT)
    d.rounded_rectangle([px(372), px(19.6), px(374), px(23.4)], radius=px(0.9), fill=C_TEXT)


def tab_bar(img, sel):
    card(img, (26, 780, 364, 832), r=26, top=(25, 32, 43), bottom=(25, 32, 43),
         stroke=(255, 255, 255, 16))
    d = ImageDraw.Draw(img)
    cells = [(31, 140.3), (140.3, 249.7), (249.7, 359)]
    centers = [(a + b) / 2 for a, b in cells]
    labels = ["定位", "应用选择", "我的"]
    icons = [glyph_location, glyph_grid, glyph_person]

    for i, cx in enumerate(centers):
        if i == sel:
            label = labels[i]
            tw = font(12.5, "bold").getlength(label) / S
            total = 13 + 4 + tw
            start = cx - total / 2
            gradient_capsule(img, (start - 16, 787, start + total + 16, 825))
            icons[i](d, start + 6.5, 806, C_DARK, 0.92)
            text(d, (start + 17, 799.5), label, 12.5, C_DARK, "bold")
        else:
            icons[i](d, cx, 806, C_DIM, 0.92)


def app_glyph(img, d, x, y, ch, tint):
    lite = tuple(min(255, int(c + (255 - c) * 0.26)) for c in tint)
    card(img, (x, y, x + 42, y + 42), r=12, top=lite, bottom=tint, stroke=(255, 255, 255, 34))
    text(d, (x + 21, y + 9.0), ch, 18, C_DARK, "bold", anchor="ma")


def checkbox(img, d, x, y, on):
    if on:
        gradient_capsule(img, (x, y, x + 24, y + 24), radius=8)
        glyph_check(d, x + 12, y + 12, C_DARK, 1.0)
    else:
        fill_round(img, (x, y, x + 24, y + 24), 8, (255, 255, 255, 10))
        stroke_round(img, (x, y, x + 24, y + 24), 8, (255, 255, 255, 50), 1.2)


def toggle(img, d, x, y, on=True):
    w, h = 46, 28
    if on:
        capsule(img, (x, y, x + w, y + h), fill=C_ACCENT)
    else:
        capsule(img, (x, y, x + w, y + h), fill=(255, 255, 255, 34))
    kx = x + w - 14.5 if on else x + 14.5
    d.ellipse([px(kx - 11), px(y + 3), px(kx + 11), px(y + 25)], fill=(250, 252, 255))


def radio(img, d, cx, cy, on):
    if on:
        d.ellipse([px(cx - 10.5), px(cy - 10.5), px(cx + 10.5), px(cy + 10.5)], fill=C_ACCENT)
        d.ellipse([px(cx - 4), px(cy - 4), px(cx + 4), px(cy + 4)], fill=(12, 17, 24))
    else:
        semi(img, lambda dd: dd.ellipse([px(cx - 10.5), px(cy - 10.5), px(cx + 10.5), px(cy + 10.5)],
                                        outline=(255, 255, 255, 62), width=px(1.25)))


def base_canvas(sel):
    img = Image.new("RGBA", (W * S, H * S), C_BG + (255,))
    glow(img, [((-120, -150, 210, 190), (46, 230, 168, 54)),
               ((230, 130, 520, 430), (52, 196, 255, 42)),
               ((70, 700, 360, 950), (46, 230, 168, 26))])
    d = ImageDraw.Draw(img)
    status_bar(d)
    return img, d


# ---------------- 屏 1：定位 ----------------

def screen_locate():
    img, d = base_canvas(0)
    text(d, (20, 46), "季伯定位", 25, C_TEXT, "bold")
    text(d, (20, 80), "自定义坐标 · 选应用 · 一开即用", 12, C_FAINT)

    capsule(img, (284, 56, 370, 84), fill=(46, 230, 168, 28), outline=(46, 230, 168, 78))
    d.ellipse([px(296), px(66.5), px(302), px(72.5)], fill=C_ACCENT)
    text(d, (308, 63.5), "已生效", 11.5, C_ACCENT, "bold")

    card(img, (20, 108, 370, 310))
    text(d, (38, 126), "当前自定义坐标", 12, C_DIM)
    glyph_scope(d, 348, 133, C_ACC_DIM, 1.0)

    text(d, (38, 155), "纬度 LAT", 10, C_FAINT, "bold")
    text(d, (38, 168), "39.908722", 18.5, C_TEXT, "monob")
    vline(img, 196, 162, 200)
    text(d, (212, 155), "经度 LNG", 10, C_FAINT, "bold")
    text(d, (212, 168), "116.397499", 18.5, C_TEXT, "monob")

    glyph_pin(d, 42.5, 214, C_ACC_DIM, 1.0)
    text(d, (52, 208), "北京市 · 天安门", 12.5, C_DIM)

    hline(img, 38, 236, 352)

    gradient_capsule(img, (38, 250, 76, 288), radius=12)
    glyph_location(d, 57, 269, C_DARK, 1.0)
    text(d, (88, 253), "启用自定义定位", 15, C_TEXT, "bold")
    text(d, (88, 277), "全局生效", 11.5, C_DIM)
    toggle(img, d, 310, 260)

    card(img, (20, 326, 370, 608))
    glyph_slider(d, 48, 350, C_ACC_DIM, 0.9)
    text(d, (62, 342), "修改坐标", 13.5, C_DIM, "bold")

    text(d, (38, 372), "纬度", 10.5, C_FAINT)
    card(img, (38, 386, 198, 430), r=13, top=(15, 20, 27), bottom=(15, 20, 27),
         stroke=(255, 255, 255, 16))
    text(d, (50, 397), "39.908722", 14.5, C_TEXT, "monob")

    text(d, (208, 372), "经度", 10.5, C_FAINT)
    card(img, (208, 386, 352, 430), r=13, top=(15, 20, 27), bottom=(15, 20, 27),
         stroke=(255, 255, 255, 16))
    text(d, (220, 397), "116.397499", 14.5, C_TEXT, "monob")

    text(d, (38, 442), "地点名称", 10.5, C_FAINT)
    card(img, (38, 456, 352, 500), r=13, top=(15, 20, 27), bottom=(15, 20, 27),
         stroke=(255, 255, 255, 16))
    text(d, (50, 467), "北京市 · 天安门", 14.5, C_TEXT)

    gradient_capsule(img, (38, 516, 352, 562), radius=14)
    text(d, (195, 529), "保存坐标", 15, C_DARK, "bold", anchor="ma")
    text(d, (38, 572), "经纬度需为十进制度，纬度 ±90、经度 ±180 以内", 10.5, C_FAINT)

    card(img, (20, 624, 370, 736))
    glyph_stack(d, 47, 648, C_ACC_DIM, 0.9)
    text(d, (60, 640), "生效范围", 13.5, C_DIM, "bold")
    capsule(img, (312, 637, 352, 659), fill=(46, 230, 168, 30))
    text(d, (332, 643), "全局", 11, C_ACCENT, "bold", anchor="ma")
    text(d, (38, 667), "手机上所有应用都使用这一份坐标", 12.5, C_DIM)
    text(d, (38, 697), "生效模式在「我的」里切换", 11, C_FAINT)

    tab_bar(img, 0)
    return img


# ---------------- 屏 2：应用选择 ----------------

def screen_apps():
    img, d = base_canvas(1)
    text(d, (20, 46), "应用选择", 25, C_TEXT, "bold")
    text(d, (20, 80), "勾选的应用才使用自定义坐标", 12, C_FAINT)
    capsule(img, (296, 56, 370, 84), fill=(46, 230, 168, 28), outline=(46, 230, 168, 74))
    text(d, (333, 63.5), "已选 2", 11.5, C_ACCENT, "bold", anchor="ma")

    capsule(img, (20, 104, 86, 136), fill=(255, 255, 255, 12))
    glyph_check(d, 40, 120, C_DIM, 0.85)
    text(d, (50, 112), "全选", 12, C_DIM, "bold")
    capsule(img, (96, 104, 166, 136), fill=(255, 255, 255, 12))
    text(d, (131, 112), "清空", 12, C_DIM, "bold", anchor="ma")
    text(d, (352, 113), "当前：全局", 11, C_FAINT, anchor="ra")

    apps = [("美", (255, 197, 61), "美团众包", "众包 · 骑手端 · com.sankuai…", True),
            ("蜂", (53, 183, 255), "蜂鸟众包", "众包 · 骑手端 · com.taobao.f…", True),
            ("京", (255, 77, 79), "京东秒送", "即时零售 · 骑手端 · com.jd.jdsd", False),
            ("达", (255, 138, 61), "达达骑手", "众包 · 骑手端 · com.dada.driver", False)]

    card(img, (20, 152, 370, 456))
    for i, (glyph, tint, name, sub, on) in enumerate(apps):
        top = 152 + i * 76
        app_glyph(img, d, 36, top + 17, glyph, tint)
        text(d, (94, top + 17), name, 15, C_TEXT, "bold")
        text(d, (94, top + 41), sub, 10.5, C_FAINT, "reg")
        checkbox(img, d, 330, top + 26, on)
        if i < 3:
            hline(img, 90, top + 76, 352, 20)

    card(img, (20, 472, 370, 590))
    glyph_pin(d, 46, 493, C_ALT_DIM, 1.25)
    text(d, (62, 484), "两件事分开看", 13, C_TEXT, "bold")
    body = "生效模式为「全局」时，所有应用都用这份坐标，本页勾选只作预设保存；切成「指定应用」后，只有打勾的应用生效。"
    y = 508
    for line in wrap(d, body, 11.5, "reg", 286):
        text(d, (62, y), line, 11.5, C_DIM)
        y += 17

    text(d, (24, 606), "列表里的 bundle id 为占位值，与真机不符时改 Models.swift 一行", 10, C_FAINT)

    tab_bar(img, 1)
    return img


# ---------------- 屏 3：我的 ----------------

def screen_mine():
    img, d = base_canvas(2)

    card(img, (20, 56, 370, 172))
    gradient_capsule(img, (38, 78, 104, 144), radius=19)
    text(d, (71, 90), "季", 31, C_DARK, "bold", anchor="ma")
    text(d, (120, 86), "季伯定位", 20, C_TEXT, "bold")
    text(d, (120, 118), "v1.0.0 · 定位控制台", 11.5, C_DIM, "reg")

    card(img, (20, 188, 370, 264))
    card(img, (36, 206, 74, 244), r=11, top=(28, 36, 47), bottom=(28, 36, 47),
         stroke=(255, 255, 255, 16))
    glyph_person(d, 55, 226, C_ACC_DIM, 0.95)
    text(d, (86, 205), "开发者", 14.5, C_TEXT, "bold")
    text(d, (86, 228), "winaviation-tweaks", 9.8, C_FAINT, "mono")
    text(d, (352, 216), "季伯腾", 14.5, C_DIM, "bold", anchor="ra")

    card(img, (20, 280, 370, 512))
    glyph_slider(d, 47, 306, C_ACC_DIM, 0.9)
    text(d, (60, 298), "生效模式", 13.5, C_DIM, "bold")

    radio(img, d, 38, 352, True)
    text(d, (70, 333), "全局", 14.5, C_TEXT, "bold")
    text(d, (70, 356), "手机上所有应用都使用这一份坐标", 11, C_FAINT)
    hline(img, 68, 388, 352, 20)

    radio(img, d, 38, 424, False)
    text(d, (70, 405), "指定应用", 14.5, C_TEXT, "bold")
    text(d, (70, 428), "只有勾选的应用使用这一份坐标", 11, C_FAINT)

    y = 460
    for line in wrap(d, "切换后立即写入配置，已打开的应用会在下次启动或收到通知时重载", 10.5, "reg", 296):
        text(d, (38, y), line, 10.5, C_FAINT)
        y += 15

    tab_bar(img, 2)
    return img


if __name__ == "__main__":
    out_dir = os.path.join(os.path.dirname(__file__), "..", "preview")
    os.makedirs(out_dir, exist_ok=True)
    for name, fn in (("01-定位.png", screen_locate),
                     ("02-应用选择.png", screen_apps),
                     ("03-我的.png", screen_mine)):
        img = fn()
        img.convert("RGB").save(os.path.join(out_dir, name))
        print("ok", name, img.size)
