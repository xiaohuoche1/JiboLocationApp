#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""季伯定位 · 界面预览渲染（浅色 + 地图主页 + 四格底栏）。代码绘制，不占用生图额度。"""
import os, math, urllib.request
from PIL import Image, ImageDraw, ImageFont, ImageFilter

S = 2
W, H = 390, 844

C_BG     = (242, 243, 245)
C_FIELD  = (241, 243, 246)
C_TEXT   = (17, 22, 29)
C_DIM    = (107, 116, 128)
C_FAINT  = (156, 164, 175)
C_ACCENT = (10, 132, 255)
C_ALT    = (84, 184, 255)
C_STROKE = (255, 255, 255, 30)
C_LINE   = (232, 235, 240)
C_WARN   = (219, 138, 22)

F_REG  = "/usr/share/fonts/opentype/noto/NotoSansCJK-Medium.ttc"
F_BOLD = "/usr/share/fonts/opentype/noto/NotoSansCJK-Bold.ttc"
F_MONO = "/usr/share/fonts/truetype/dejavu/DejaVuSansMono.ttf"
F_MONOB = "/usr/share/fonts/truetype/dejavu/DejaVuSansMono-Bold.ttf"

OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "preview")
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


def tw(s, size, kind="reg"):
    return font(size, kind).getlength(s) / S


def semi(img, fn):
    layer = Image.new("RGBA", img.size, (0, 0, 0, 0))
    fn(ImageDraw.Draw(layer))
    img.alpha_composite(layer)


def vgrad(w, h, top, bottom):
    im = Image.new("RGB", (1, max(h, 1)))
    for y in range(max(h, 1)):
        t = 0 if h <= 1 else y / (h - 1)
        im.putpixel((0, y), tuple(int(top[i] + (bottom[i] - top[i]) * t) for i in range(3)))
    return im.resize((max(w, 1), max(h, 1))).convert("RGBA")


def fill_round(img, box, radius, color):
    x0, y0, x1, y1 = [px(v) for v in box]
    r = max(0, min(px(radius), min(x1 - x0, y1 - y0) // 2))
    semi(img, lambda dd: dd.rounded_rectangle([x0, y0, x1 - 1, y1 - 1], radius=r, fill=color))


def stroke_round(img, box, radius, color, sw=1):
    x0, y0, x1, y1 = [px(v) for v in box]
    r = max(0, min(px(radius), min(x1 - x0, y1 - y0) // 2))
    semi(img, lambda dd: dd.rounded_rectangle([x0, y0, x1 - 1, y1 - 1], radius=r,
                                              outline=color, width=max(1, px(sw))))


def capsule(img, box, fill=None, outline=None, sw=1):
    x0, y0, x1, y1 = [px(v) for v in box]
    r = (y1 - y0) // 2
    if fill:
        semi(img, lambda dd: dd.rounded_rectangle([x0, y0, x1 - 1, y1 - 1], radius=r, fill=fill))
    if outline:
        semi(img, lambda dd: dd.rounded_rectangle([x0, y0, x1 - 1, y1 - 1], radius=r,
                                                  outline=outline, width=max(1, px(sw))))


def grad_round(img, box, radius, top, bottom):
    x0, y0, x1, y1 = [px(v) for v in box]
    w, h = x1 - x0, y1 - y0
    r = max(0, min(px(radius), min(w, h) // 2))
    g = vgrad(w, h, top, bottom)
    m = Image.new("L", (w, h), 0)
    ImageDraw.Draw(m).rounded_rectangle([0, 0, w - 1, h - 1], radius=r, fill=255)
    img.paste(g, (x0, y0), m)


def shadow(img, box, radius, blur=10, alpha=26, dy=4):
    x0, y0, x1, y1 = [px(v) for v in box]
    w, h = x1 - x0, y1 - y0
    layer = Image.new("RGBA", (w + px(60), h + px(60)), (0, 0, 0, 0))
    ImageDraw.Draw(layer).rounded_rectangle(
        [px(30), px(30), px(30) + w - 1, px(30) + h - 1], radius=px(radius), fill=(0, 0, 0, alpha))
    layer = layer.filter(ImageFilter.GaussianBlur(px(blur)))
    img.alpha_composite(layer, (x0 - px(30), y0 - px(30) + px(dy)))


def card(img, box, radius=20, fill=(255, 255, 255, 255), line=C_LINE):
    shadow(img, box, radius, blur=12, alpha=20, dy=5)
    fill_round(img, box, radius, fill)
    if line:
        stroke_round(img, box, radius, line + (255,) if len(line) == 3 else line, 0.8)


def hline(img, x0, y, x1, color=C_LINE):
    semi(img, lambda dd: dd.rectangle([px(x0), px(y), px(x1), px(y) + max(1, int(px(0.5)))],
                                      fill=color + (255,) if len(color) == 3 else color))


def circle(d, cx, cy, r, fill=None, outline=None, width=1):
    d.ellipse([px(cx - r), px(cy - r), px(cx + r), px(cy + r)],
              fill=fill, outline=outline, width=max(1, px(width)))


# ---------------------------------------------------------------- 地图底图
TILE = 14
XBASE, YBASE = 13308, 6239
COLS, ROWS = 3, 6
CACHE = "/tmp/amap_tiles"


def tile(z, x, y):
    os.makedirs(CACHE, exist_ok=True)
    p = os.path.join(CACHE, "%d_%d_%d.png" % (z, x, y))
    if os.path.exists(p) and os.path.getsize(p) > 2000:
        return Image.open(p).convert("RGB")
    url = ("https://webrd01.is.autonavi.com/appmaptile?lang=zh_cn&size=1&scale=1&style=8"
           "&x=%d&y=%d&z=%d" % (x, y, z))
    req = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"})
    data = urllib.request.urlopen(req, timeout=20).read()
    open(p, "wb").write(data)
    return Image.open(p).convert("RGB")


def map_background(w, h, cx, cy):
    """拼高德浅色瓦片，把 (cx,cy) 这一点放到画面 (w/2, h*0.46) 处。"""
    big = Image.new("RGB", (COLS * 512, ROWS * 512), (238, 240, 235))
    for r in range(ROWS):
        for c in range(COLS):
            t = tile(TILE, XBASE + c, YBASE + r).resize((512, 512), Image.LANCZOS)
            big.paste(t, (c * 512, r * 512))
    kx = (cx - XBASE + 0.5) * 512
    ky = (cy - YBASE + 0.5) * 512
    x0 = int(kx - w / 2)
    y0 = int(ky - h * 0.46)
    x0 = max(0, min(x0, big.width - w))
    y0 = max(0, min(y0, big.height - h))
    return big.crop((x0, y0, x0 + w, y0 + h)).convert("RGBA")


# ---------------------------------------------------------------- 通用装饰
def top_fade(img, h=120, alpha=235):
    layer = Image.new("RGBA", (img.width, px(h)), (255, 255, 255, 0))
    d = ImageDraw.Draw(layer)
    for y in range(px(h)):
        a = int(alpha * (1 - (y / float(px(h))) ** 1.6))
        d.line([(0, y), (img.width, y)], fill=(255, 255, 255, a))
    img.alpha_composite(layer, (0, 0))


def status_bar(img, dark=True):
    c = (17, 22, 29) if dark else (255, 255, 255)
    semi(img, lambda d: text(d, (26, 15), "21:10", 15, c, "bold"))
    # 信号 / wifi / 电池
    def draw(d):
        for i in range(4):
            bh = 3 + i * 2.2
            d.rounded_rectangle([px(310 + i * 5), px(26 - bh), px(313 + i * 5), px(26)],
                                radius=px(0.8), fill=c)
        for i in range(3):
            d.arc([px(334 - i * 2.6), px(18 - i * 1.2), px(348 + i * 2.6), px(30 + i * 1.2)],
                  200, 340, fill=c, width=px(1.6))
        d.rounded_rectangle([px(354), px(15), px(376), px(26)], radius=px(4),
                            outline=c, width=px(1))
        d.rounded_rectangle([px(356), px(17), px(370), px(24)], radius=px(2), fill=c)
        d.rounded_rectangle([px(377), px(19), px(379), px(22)], radius=px(1), fill=c)
    semi(img, draw)


def tabbar(img, active):
    box = (12, 782, 378, 838)
    shadow(img, box, 28, blur=16, alpha=30, dy=8)
    capsule(img, box, fill=(255, 255, 255, 255), outline=C_LINE, sw=0.8)
    items = [("虚拟定位", "north"), ("应用选择", "grid"),
             ("定位记录", "doc"), ("我的", "person")]
    seg = (378 - 12 - 10) / 4.0
    for i, (label, kind) in enumerate(items):
        cx = 12 + 5 + seg * (i + 0.5)
        on = (i == active)
        if on:
            fill_round(img, (cx - seg / 2 + 3, 787, cx + seg / 2 - 3, 833), 23,
                       C_ACCENT + (26,))
        col = C_ACCENT if on else C_DIM
        ic_y = 800
        def glyph(d, cx=cx, cy=ic_y, kind=kind, col=col):
            if kind == "north":
                d.polygon([(px(cx), px(cy - 7)), (px(cx + 5.2), px(cy + 6)),
                           (px(cx), px(cy + 3)), (px(cx - 5.2), px(cy + 6))], fill=col)
            elif kind == "grid":
                for gx in (-6, 0.6):
                    for gy in (-6, 0.6):
                        d.rounded_rectangle([px(cx + gx), px(cy + gy),
                                             px(cx + gx + 5.2), px(cy + gy + 5.2)],
                                            radius=px(1.6), fill=col)
            elif kind == "doc":
                d.rounded_rectangle([px(cx - 5.4), px(cy - 7), px(cx + 5.4), px(cy + 7)],
                                    radius=px(2), outline=col, width=px(1.6))
                for k in range(3):
                    d.rectangle([px(cx - 2.6), px(cy - 3.4 + k * 3.2),
                                 px(cx + 2.6), px(cy - 2.5 + k * 3.2)], fill=col)
            else:
                d.ellipse([px(cx - 3.6), px(cy - 7.4), px(cx + 3.6), px(cy - 0.2)], fill=col)
                d.arc([px(cx - 6.4), px(cy + 0.6), px(cx + 6.4), px(cy + 13)],
                      180, 360, fill=col, width=px(1.8))
        semi(img, glyph)
        text(ImageDraw.Draw(img), (cx, 816), label, 10, col, "reg", anchor="ma")


def toggle(img, box, on=True):
    x0, y0, x1, y1 = box
    capsule(img, box, fill=(C_ACCENT + (255,)) if on else ((229, 231, 235) + (255,)))
    r = (y1 - y0) / 2 - 2
    cy = (y0 + y1) / 2
    cx = x1 - 2 - r if on else x0 + 2 + r
    semi(img, lambda d: circle(d, cx, cy, r, fill=(255, 255, 255, 255)))


def round_button(img, cx, cy, r, icon, tint=C_TEXT, bg=(255, 255, 255, 250), border=True):
    if border:
        shadow(img, (cx - r, cy - r, cx + r, cy + r), r, blur=10, alpha=22, dy=4)
    semi(img, lambda d: circle(d, cx, cy, r, fill=bg))
    if border:
        semi(img, lambda d: circle(d, cx, cy, r, outline=C_LINE + (255,), width=0.8))

    def glyph(d):
        if icon == "back":
            d.arc([px(cx - 6.2), px(cy - 6.2), px(cx + 6.2), px(cy + 6.2)], 60, 340,
                  fill=tint, width=px(1.8))
            d.polygon([(px(cx - 1.2), px(cy - 8.2)), (px(cx + 4.2), px(cy - 7.4)),
                       (px(cx - 0.4), px(cy - 3.2))], fill=tint)
        elif icon == "info":
            circle(d, cx, cy, 7.2, outline=tint, width=1.5)
            d.ellipse([px(cx - 0.9), px(cy - 4.4), px(cx + 0.9), px(cy - 2.6)], fill=tint)
            d.rectangle([px(cx - 0.9), px(cy - 1.4), px(cx + 0.9), px(cy + 4.4)], fill=tint)
        elif icon == "pin":
            d.polygon([(px(cx), px(cy - 7)), (px(cx + 5.6), px(cy + 1)),
                       (px(cx), px(cy + 7)), (px(cx - 5.6), px(cy + 1))], fill=tint)
        elif icon == "star":
            pts = []
            for i in range(10):
                ang = math.radians(-90 + i * 36)
                rr = 7.4 if i % 2 == 0 else 3.2
                pts.append((px(cx + rr * math.cos(ang)), px(cy + rr * math.sin(ang) + 0.6)))
            d.polygon(pts, outline=tint, width=max(1, px(1.4)))
        elif icon == "scope":
            circle(d, cx, cy, 7, outline=tint, width=1.5)
            circle(d, cx, cy, 3, outline=tint, width=1.5)
            for a, b in (((cx, cy - 9), (cx, cy - 7)), ((cx, cy + 7), (cx, cy + 9)),
                         ((cx - 9, cy), (cx - 7, cy)), ((cx + 7, cy), (cx + 9, cy))):
                d.line([px(a[0]), px(a[1]), px(b[0]), px(b[1])], fill=tint, width=px(1.5))
    semi(img, glyph)


def check(img, cx, cy, on, size=23):
    r = size / 2
    if on:
        grad_round(img, (cx - r, cy - r, cx + r, cy + r), 7, C_ALT, C_ACCENT)
        def g(d):
            d.line([px(cx - 4), px(cy + 0.4), px(cx - 1.2), px(cy + 3.4)], fill=(255, 255, 255),
                   width=px(2.1))
            d.line([px(cx - 1.2), px(cy + 3.4), px(cx + 4.2), px(cy - 3.4)], fill=(255, 255, 255),
                   width=px(2.1))
        semi(img, g)
    else:
        fill_round(img, (cx - r, cy - r, cx + r, cy + r), 7, (241, 243, 246, 255))
        stroke_round(img, (cx - r, cy - r, cx + r, cy + r), 7, (214, 219, 226, 255), 1.1)


def app_glyph(img, x, y, size, tint, ch):
    fill_round(img, (x, y, x + size, y + size), 11, tint + (255,))
    semi(img, lambda d: text(d, (x + size / 2, y + size / 2 - 1), ch, size * 0.44,
                             (255, 255, 255), "bold", anchor="mm"))


APPS = [
    ("美团众包", "外卖", "com.sankuai.meituan.delivery", (255, 196, 0), "美", True),
    ("蜂鸟众包", "跑腿", "com.taobao.fleamarket.rider", (0, 176, 255), "蜂", True),
    ("京东秒送", "即时零售", "com.jd.jdsd", (226, 35, 26), "京", False),
    ("达达骑手", "同城配送", "com.dada.driver", (255, 122, 0), "达", False),
]


# ---------------------------------------------------------------- 页面 1：虚拟定位
def page_locate():
    img = map_background(W * S, H * S, 13309, 6242)
    shadow(img, (12, 598, 378, 772), 22, blur=18, alpha=26, dy=6)
    fill_round(img, (12, 598, 378, 772), 22, (255, 255, 255, 249))
    stroke_round(img, (12, 598, 378, 772), 22, C_LINE + (255,), 0.8)

    top_fade(img, 132)
    status_bar(img, dark=True)

    round_button(img, 33, 69, 19, "back")
    # 状态胶囊
    label = "虚拟定位中"
    wlab = tw(label, 13, "bold") + 34
    capsule(img, (195 - wlab / 2, 51, 195 + wlab / 2, 87), fill=(255, 255, 255, 255),
            outline=C_LINE, sw=0.8)
    semi(img, lambda d: circle(d, 195 - wlab / 2 + 16, 69, 3, fill=C_ACCENT + (255,)))
    semi(img, lambda d: text(d, (195 - wlab / 2 + 24, 69), label, 13, C_TEXT, "bold", anchor="lm"))
    round_button(img, 357, 69, 19, "info", tint=C_ACCENT)

    # 指南针
    shadow(img, (334, 96, 374, 136), 20, blur=10, alpha=22, dy=4)
    semi(img, lambda d: circle(d, 354, 116, 20, fill=(255, 255, 255, 255)))
    semi(img, lambda d: circle(d, 354, 116, 20, outline=C_LINE + (255,), width=0.8))

    def needle(d):
        d.polygon([(px(354), px(105)), (px(357), px(116)), (px(354), px(113)), (px(351), px(116))],
                  fill=C_ACCENT)
        d.polygon([(px(354), px(127)), (px(357), px(116)), (px(354), px(119)), (px(351), px(116))],
                  fill=C_FAINT)
        circle(d, 354, 116, 1.8, fill=C_TEXT)
    semi(img, needle)

    # 中心落点
    semi(img, lambda d: circle(d, 195, 388, 15, fill=(255, 255, 255, 255)))
    semi(img, lambda d: circle(d, 195, 388, 9, fill=C_ACCENT + (255,)))
    semi(img, lambda d: circle(d, 195, 388, 3, fill=(255, 255, 255, 255)))
    coord = "39.352010, 112.433265"
    wc = tw(coord, 11, "mono") + 18
    capsule(img, (195 - wc / 2, 412, 195 + wc / 2, 434), fill=(255, 255, 255, 245),
            outline=C_LINE, sw=0.8)
    semi(img, lambda d: text(d, (195, 423), coord, 11, C_TEXT, "mono", anchor="mm"))

    # 右侧按钮
    round_button(img, 354, 438, 22, "star", tint=C_DIM)
    round_button(img, 354, 492, 22, "pin", tint=(255, 255, 255), bg=C_ACCENT + (255,))
    round_button(img, 354, 546, 22, "scope", tint=C_DIM)

    # 底部面板
    text(ImageDraw.Draw(img), (26, 612), "落点坐标", 11, C_FAINT, "reg")
    semi(img, lambda d: text(d, (26, 626), coord, 16, C_TEXT, "mono"))
    chip = "搜索地址"
    wch = tw(chip, 11.5) + 34
    capsule(img, (352 - wch, 618, 352, 644), fill=C_ACCENT + (26,))
    def mag(d):
        cx, cy = 352 - wch + 15, 631
        d.ellipse([px(cx - 4), px(cy - 4), px(cx + 4), px(cy + 4)], outline=C_ACCENT, width=px(1.3))
        d.line([px(cx + 3), px(cy + 3), px(cx + 6), px(cy + 6)], fill=C_ACCENT, width=px(1.3))
    semi(img, mag)
    semi(img, lambda d: text(d, (352 - wch + 25, 631), chip, 11.5, C_ACCENT, "reg", anchor="lm"))
    hline(img, 26, 660, 352)

    # 地点行
    semi(img, lambda d: circle(d, 33, 682, 7, fill=C_ACCENT + (255,)))
    text(ImageDraw.Draw(img), (47, 682), "朔城区 · 张辽路", 14, C_TEXT, "reg", anchor="lm")
    toggle(img, (312, 672, 348, 692), True)

    # 主按钮
    grad_round(img, (26, 710, 352, 754), 14, C_ALT, C_ACCENT)
    text(ImageDraw.Draw(img), (189, 732), "保存并应用", 15, (255, 255, 255), "bold", anchor="mm")

    tabbar(img, 0)
    return img


# ---------------------------------------------------------------- 页面 2：应用选择
def page_apps():
    img = Image.new("RGBA", (W * S, H * S), C_BG + (255,))
    status_bar(img, dark=True)
    d = ImageDraw.Draw(img)

    text(d, (16, 50), "应用选择", 24, C_TEXT, "bold")
    text(d, (16, 83), "勾选才生效 · 星标收藏常用应用", 11.5, C_FAINT, "reg")
    wb = tw("已选 2", 12, "bold") + 22
    capsule(img, (374 - wb, 58, 374, 84), fill=C_ACCENT + (26,))
    semi(img, lambda dd: text(dd, (374 - wb / 2, 71), "已选 2", 12, C_ACCENT, "bold", anchor="mm"))

    # 搜索框
    fill_round(img, (16, 106, 374, 146), 12, (255, 255, 255, 255))
    stroke_round(img, (16, 106, 374, 146), 12, C_LINE + (255,), 0.8)
    semi(img, lambda dd: circle(dd, 32, 126, 5.2, outline=C_FAINT, width=1.5))
    semi(img, lambda dd: dd.line([px(36), px(130), px(40), px(134)], fill=C_FAINT, width=px(1.5)))
    text(d, (46, 126), "搜应用名或 bundle id", 13.5, C_FAINT, "reg", anchor="lm")

    # 筛选 chip
    chips = [("全部", True, 44), ("已选 2", False, 48), ("收藏 3", False, 48), ("含系统", False, 48)]
    x = 16
    for label, on, w in chips:
        ww = tw(label, 11.5, "bold" if on else "reg") + 20
        capsule(img, (x, 152, x + ww, 180),
                fill=(C_ACCENT + (30,)) if on else (255, 255, 255, 255),
                outline=None if on else C_LINE, sw=0.8)
        semi(img, lambda dd, x=x, ww=ww, label=label, on=on: text(
            dd, (x + ww / 2, 166), label, 11.5, C_ACCENT if on else C_DIM,
            "bold" if on else "reg", anchor="mm"))
        x += ww + 8


    rows = [
        ("美团众包", "com.sankuai.meituan.delivery", (255, 196, 0), "美", True),
        ("蜂鸟众包", "com.taobao.fleamarket.rider", (0, 176, 255), "蜂", True),
        ("京东秒送", "com.jd.jdsd", (226, 35, 26), "京", False),
        ("达达骑手", "com.dada.driver", (255, 122, 0), "达", False),
        ("顺丰同城急送", "com.sf.sfexpress", (28, 32, 38), "顺", False),
        ("闪送员", "com.ishansong.courier", (0, 190, 120), "闪", False),
        ("UU跑腿骑手", "com.uupt.runner", (255, 90, 60), "UU", False),
    ]
    top, rh, gap = 190, 58, 8
    for i, (name, bid, tint, ch, on) in enumerate(rows):
        y = top + i * (rh + gap)
        box = (16, y, 374, y + rh)
        shadow(img, box, 16, blur=9, alpha=14, dy=3)
        fill_round(img, box, 16, (255, 255, 255, 255))
        stroke_round(img, box, 16, (C_ACCENT + (90,)) if on else C_LINE + (255,), 0.9)
        app_glyph(img, 28, y + 10, 38, tint, ch)
        dd = ImageDraw.Draw(img)
        text(dd, (78, y + 14), name, 14.5, C_TEXT, "bold")
        text(dd, (78, y + 35), bid, 9.5, C_FAINT, "reg")
        star_y = y + rh / 2
        fav = i < 3
        def star(dd, cx=310, cy=star_y, fav=fav):
            pts = []
            for k in range(10):
                ang = math.radians(-90 + k * 36)
                rr = 7.2 if k % 2 == 0 else 3.0
                pts.append((px(cx + rr * math.cos(ang)), px(cy + rr * math.sin(ang) + 0.4)))
            if fav:
                dd.polygon(pts, fill=(245, 158, 11, 255))
            else:
                dd.polygon(pts, outline=C_FAINT, width=max(1, px(1.3)))
        semi(img, star)
        check(img, 346, y + rh / 2, on)

    fy = top + len(rows) * (rh + gap) + 4
    text(d, (20, fy), "共 128 个应用 · 收藏 3", 10.5, C_FAINT, "reg")
    text(d, (374, fy), "重新扫描", 11, C_ACCENT, "reg", anchor="rm")
    text(d, (300, fy), "清空", 11, C_DIM, "reg", anchor="rm")
    text(d, (270, fy), "全选", 11, C_DIM, "reg", anchor="rm")

    tabbar(img, 1)
    return img


# ---------------------------------------------------------------- 页面 3：定位记录
def page_records():
    img = Image.new("RGBA", (W * S, H * S), C_BG + (255,))
    status_bar(img, dark=True)
    d = ImageDraw.Draw(img)

    text(d, (16, 55), "定位记录", 24, C_TEXT, "bold")
    text(d, (16, 88), "共 3 条落点", 11.5, C_FAINT, "reg")
    capsule(img, (322, 58, 374, 84), fill=(255, 255, 255, 255), outline=C_LINE, sw=0.8)
    semi(img, lambda dd: text(dd, (348, 71), "清空", 12, C_DIM, "reg", anchor="mm"))

    rows = [
        ("朔城区 · 张辽路", "39.352010, 112.433265", "12-26 21:04", True),
        ("北京 · 天安门", "39.908722, 116.397499", "12-25 09:12", False),
        ("怀仁 · 仁德广场", "39.827561, 113.100142", "12-24 18:40", False),
    ]
    top = 116
    rh = 78
    card(img, (16, top, 374, top + rh * len(rows)), 20)
    for i, (name, coord, when, cur) in enumerate(rows):
        y = top + rh * i
        fill = C_ACCENT + (30,) if cur else C_FIELD + (255,)
        semi(img, lambda dd, y=y, cur=cur: circle(dd, 40, y + 26, 18, fill=fill))
        round_button(img, 40, y + 26, 0, "none", border=False)  # no-op keep simple
        semi(img, lambda dd, y=y, cur=cur: circle(dd, 40, y + 26, 4.6,
                                                 fill=(C_ACCENT if cur else C_DIM) + (255,)))
        text(d, (70, y + 14), name, 14, C_TEXT, "bold")
        if cur:
            wtag = tw("当前", 9, "bold") + 10
            capsule(img, (70 + tw(name, 14, "bold") + 8, y + 13,
                          70 + tw(name, 14, "bold") + 8 + wtag, y + 29),
                    fill=C_ACCENT + (30,))
            semi(img, lambda dd, y=y: text(dd, (70 + tw(name, 14, "bold") + 8 + wtag / 2, y + 21),
                                           "当前", 9, C_ACCENT, "bold", anchor="mm"))
        text(d, (70, y + 34), coord, 10.5, C_FAINT, "mono")
        text(d, (70, y + 51), when, 10, C_FAINT, "reg")
        capsule(img, (278, y + 24, 322, y + 54), fill=C_ACCENT + (26,))
        semi(img, lambda dd, y=y: text(dd, (300, y + 39), "使用", 12, C_ACCENT, "bold",
                                       anchor="mm"))

        def trash(d, y=y):
            x = 344
            d.rounded_rectangle([px(x - 5), px(y + 31), px(x + 5), px(y + 44)],
                                radius=px(1.6), outline=C_FAINT, width=px(1.3))
            d.line([px(x - 7), px(y + 29), px(x + 7), px(y + 29)], fill=C_FAINT, width=px(1.3))
            d.line([px(x - 2), px(y + 26), px(x + 2), px(y + 26)], fill=C_FAINT, width=px(1.3))
        semi(img, trash)
        if i < len(rows) - 1:
            hline(img, 30, y + rh, 360)

    text(d, (20, top + rh * len(rows) + 12), "最近保存的 30 条落点会留在这里，点「使用」直接回到该坐标。",
         10.5, C_FAINT, "reg")

    tabbar(img, 2)
    return img


# ---------------------------------------------------------------- 页面 4：我的
def page_mine():
    img = Image.new("RGBA", (W * S, H * S), C_BG + (255,))
    status_bar(img, dark=True)
    d = ImageDraw.Draw(img)

    # 品牌卡
    card(img, (16, 54, 374, 148), 20)
    grad_round(img, (34, 72, 92, 130), 16, C_ALT, C_ACCENT)
    semi(img, lambda dd: text(dd, (63, 99), "季", 28, (255, 255, 255), "bold", anchor="mm"))
    text(d, (108, 76), "季伯定位", 19, C_TEXT, "bold")
    text(d, (108, 104), "v1.0.0 · 定位控制台", 11.5, C_DIM, "reg")
    capsule(img, (300, 79, 358, 103), fill=C_ACCENT + (26,))
    semi(img, lambda dd: circle(dd, 312, 91, 3, fill=C_ACCENT + (255,)))
    semi(img, lambda dd: text(dd, (320, 91), "生效中", 11, C_ACCENT, "bold", anchor="lm"))

    # 开发者
    card(img, (16, 162, 374, 226), 18)
    fill_round(img, (30, 176, 66, 212), 10, C_FIELD + (255,))
    semi(img, lambda dd: circle(dd, 48, 190, 4.6, outline=C_ACCENT, width=1.6))
    semi(img, lambda dd: dd.arc([px(41), px(194), px(55), px(208)], 180, 360,
                                fill=C_ACCENT, width=px(1.6)))
    text(d, (80, 178), "开发者", 14, C_TEXT, "bold")
    text(d, (80, 199), "winaviation-tweaks", 10.5, C_FAINT, "mono")
    text(d, (358, 194), "季伯腾", 14, C_DIM, "bold", anchor="rm")

    # 生效模式
    card(img, (16, 240, 374, 448), 20)
    semi(img, lambda dd: circle(dd, 32, 262, 4.4, outline=C_ACCENT, width=1.6))
    text(d, (46, 254), "生效模式", 13, C_TEXT, "bold")
    modes = [("全局", "所有应用都返回这份坐标", True),
             ("指定应用", "仅「应用选择」里打勾的应用生效", False)]
    for i, (name, detail, on) in enumerate(modes):
        y = 286 + i * 62
        semi(img, lambda dd, y=y, on=on: circle(dd, 34, y + 20, 10,
                                                fill=(C_ACCENT + (255,)) if on else None,
                                                outline=None if on else (214, 219, 226, 255),
                                                width=1.4))
        if on:
            semi(img, lambda dd, y=y: circle(dd, 34, y + 20, 3.5, fill=(255, 255, 255, 255)))
        text(d, (54, y + 8), name, 14, C_TEXT, "bold")
        text(d, (54, y + 29), detail, 11, C_FAINT, "reg")
        if i == 0:
            hline(img, 54, 348, 360)
    text(d, (30, 396), "切换后立即写入配置", 10.5, C_FAINT, "reg")
    text(d, (30, 414), "已打开的应用下次启动或收到通知时重载", 10.5, C_FAINT, "reg")

    tabbar(img, 3)
    return img


def main():
    os.makedirs(OUT, exist_ok=True)
    jobs = [("01-虚拟定位.png", page_locate),
            ("02-应用选择.png", page_apps),
            ("03-定位记录.png", page_records),
            ("04-我的.png", page_mine)]
    for name, fn in jobs:
        im = fn().convert("RGB")
        p = os.path.join(OUT, name)
        im.save(p, quality=92)
        print("wrote", p, im.size)


if __name__ == "__main__":
    main()
