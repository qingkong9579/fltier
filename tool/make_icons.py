"""生成 FlTier 图标：三体运动魔法阵（霓虹辉光版）。

为了"炫"，三层叠加：

  1. 深空底——径向渐变夜空 + 稀疏星点（由中心向外压暗）。
  2. 辉光层——线性渐变的线稿（青→蓝→紫→品红）复制一份做高斯模糊，
     垫在线稿下方；这就是霓虹灯管发光的做法。
  3. 线稿层——清晰的魔法阵：双环 + 刻度 + 内三角 + 放射线 + 中心环，
     三个顶点各一颗四芒星，星与星之间有轨道弧。

线条颜色用"渐变图 + 线稿 alpha 遮罩"实现，所以整枚阵是同一条渐变
在不同位置的颜色，而不是每条线单独取色。

用法：
    python tool/make_icons.py
"""
from PIL import Image, ImageDraw, ImageFilter, ImageChops
import os
import random
import math

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RES = os.path.join(ROOT, 'android', 'app', 'src', 'main', 'res')

DENSITIES = {'mdpi': 48, 'hdpi': 72, 'xhdpi': 96, 'xxhdpi': 144, 'xxxhdpi': 192}
ADAPTIVE_DP = {'mdpi': 108, 'hdpi': 162, 'xhdpi': 216, 'xxhdpi': 324, 'xxxhdpi': 432}

SAFE = 0.58

# 线稿渐变（左上 → 右下）
# 透明底配色：亮色线条 + 辉光，深浅背景都成立
STOPS = [
    (0.00, (56, 189, 248)),    # 天蓝
    (0.35, (59, 130, 246)),    # 蓝
    (0.68, (167, 139, 250)),   # 紫
    (1.00, (244, 114, 182)),   # 粉
]


def _stop_color(t):
    t = max(0.0, min(1.0, t))
    for i in range(len(STOPS) - 1):
        a, ca = STOPS[i]
        b, cb = STOPS[i + 1]
        if a <= t <= b:
            f = (t - a) / (b - a) if b > a else 0
            return tuple(int(ca[k] + (cb[k] - ca[k]) * f) for k in range(3))
    return STOPS[-1][1]


def _gradient(size):
    """对角线性渐变。"""
    small = 128
    img = Image.new('RGB', (small, small))
    px = img.load()
    for y in range(small):
        for x in range(small):
            px[x, y] = _stop_color((x / small * 0.6 + y / small * 0.4))
    return img.resize((size, size), Image.BICUBIC)


def _radial_night(size):
    """白色底。

    原本是深色星空，但白色底在浅色启动器与关于页上都更干净，
    也避免深底图标在深色壁纸上糊成一团。魔法阵线条随之压暗，
    参数见 STOPS。
    """
    # 透明：魔法阵本身是发光线条，压在实色块上会形成突兀的方块。
    # 交回启动器/关于页的底色，线条自然浮在上面。
    return Image.new('RGBA', (size, size), (0, 0, 0, 0))


def _radial_night_unused(size):
    """旧深色星空的实现，保留作参考。"""
    small = 160
    img = Image.new('RGB', (small, small))
    px = img.load()
    c = small / 2
    inner = (44, 30, 96)
    mid = (24, 18, 56)
    outer = (7, 8, 22)
    for y in range(small):
        for x in range(small):
            d = math.hypot(x - c, y - c) / c
            if d <= 0.55:
                t = d / 0.55
                col = tuple(int(inner[k] + (mid[k] - inner[k]) * t) for k in range(3))
            else:
                t = min(1.0, (d - 0.55) / 0.45)
                col = tuple(int(mid[k] + (outer[k] - mid[k]) * t) for k in range(3))
            px[x, y] = col
    return img.resize((size, size), Image.BICUBIC).convert('RGBA')


def _starfield(size, seed=7):
    """稀疏星点，向外围略密。"""
    layer = Image.new('RGBA', (size, size), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    rnd = random.Random(seed)
    n = max(24, int(size * size / 9000))
    for _ in range(n):
        x = rnd.random() * size
        y = rnd.random() * size
        r = rnd.choice([0.6, 0.8, 1.0, 1.4]) * size / 512
        a = rnd.randint(50, 190)
        d.ellipse([x - r, y - r, x + r, y + r], fill=(220, 235, 255, a))
    return layer


def _sigil_mask(size, content_scale, ss=4):
    """魔法阵线稿的 alpha 遮罩。"""
    S = size * ss
    m = Image.new('L', (S, S), 0)
    d = ImageDraw.Draw(m)
    c = S / 2
    R = S * 0.5 * content_scale
    lw = max(2, int(S * 0.013))
    thin = max(1, int(S * 0.0085))

    # ---- 双环 ----
    r1 = R * 0.99
    d.ellipse([c - r1, c - r1, c + r1, c + r1], outline=255, width=lw)
    r2 = R * 0.87
    d.ellipse([c - r2, c - r2, c + r2, c + r2], outline=255, width=thin)

    # ---- 刻度环 ----
    ticks = 48
    for i in range(48):
        ang = 2 * math.pi * i / ticks
        major = (i % 4 == 0)
        r0 = r2 * 1.035
        r1t = r1 * 0.975 if major else r2 * 1.045
        x0, y0 = c + math.cos(ang) * r0, c + math.sin(ang) * r0
        x1, y1 = c + math.cos(ang) * r1t, c + math.sin(ang) * r1t
        d.line([x0, y0, x1, y1], fill=255, width=lw if major else max(1, thin - 1))

    # ---- 内三角 ----
    tri_r = r2 * 0.76
    verts = []
    for i in range(3):
        ang = -math.pi / 2 + 2 * math.pi * i / 3
        verts.append((c + math.cos(ang) * tri_r, c + math.sin(ang) * tri_r))
    d.polygon(verts, outline=255, width=lw)

    # ---- 放射线：中心 → 顶点 ----
    for (x, y) in verts:
        d.line([c, c, x, y], fill=255, width=thin)

    # ---- 顶点之间的轨道弧（三体互绕） ----
    for i in range(3):
        (x0, y0) = verts[i]
        (x1, y1) = verts[(i + 1) % 3]
        mx, my = (x0 + x1) / 2, (y0 + y1) / 2
        # 弧的圆心取中心到中点方向外推，得到向外鼓的弧
        dx, dy = mx - c, my - c
        L = math.hypot(dx, dy) or 1
        ux, uy = dx / L, dy / L
        ar = tri_r * 1.30
        ox, oy = c + ux * (ar - L), c + uy * (ar - L)
        box = [ox - ar, oy - ar, ox + ar, oy + ar]
        a0 = math.degrees(math.atan2(y0 - oy, x0 - ox))
        a1 = math.degrees(math.atan2(y1 - oy, x1 - ox))
        # 取较短的那段
        if a1 < a0:
            a0, a1 = a1, a0
        if a1 - a0 > 180:
            a0, a1 = a1, a0 + 360
        d.arc(box, start=a0, end=a1, fill=150, width=max(1, thin - 1))

    # ---- 中心环 ----
    cr = tri_r * 0.11
    d.ellipse([c - cr, c - cr, c + cr, c + cr], outline=255, width=lw)
    cc = cr * 0.34
    d.ellipse([c - cc, c - cc, c + cc, c + cc], fill=255)

    # ---- 三颗四芒星 ----
    star_r = tri_r * 0.235
    for (x, y) in verts:
        dx, dy = x - c, y - c
        L = math.hypot(dx, dy) or 1
        sx, sy = c + dx / L * tri_r * 1.02, c + dy / L * tri_r * 1.02
        inner = star_r * 0.30
        pts = []
        for i in range(8):
            ang = math.pi / 4 * i - math.pi / 2
            rad = star_r if i % 2 == 0 else inner
            pts.append((sx + math.cos(ang) * rad, sy + math.sin(ang) * rad))
        d.polygon(pts, fill=255)

    return m, S


def _colorized(mask, S):
    """用渐变给线稿上色。"""
    grad = _gradient(S)
    colored = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    colored.paste(grad, (0, 0), mask)
    # 保留线稿的 alpha（渐变的 alpha 是 255）
    colored.putalpha(mask)
    return colored


def _glow(colored, S, radius_ratio=0.030, strength=1.0):
    """把线稿模糊成辉光，缩小后再糊以提速。"""
    small = max(32, S // 3)
    tiny = colored.resize((small, small), Image.LANCZOS)
    r = max(1.0, small * radius_ratio)
    tiny = tiny.filter(ImageFilter.GaussianBlur(r))
    if strength != 1.0:
        a = tiny.getchannel('A').point(lambda v: min(255, int(v * strength)))
        tiny.putalpha(a)
    return tiny.resize((S, S), Image.BICUBIC)


def _render(size, content_scale, *, with_bg):
    ss = 4
    S = size * ss

    mask, S = _sigil_mask(size, content_scale, ss=ss)
    colored = _colorized(mask, S)
    sharp = colored  # 已经是渐变 + alpha

    if with_bg:
        canvas = _radial_night(S)
        # 透明底不铺星点：脱离夜空后它们只是零散噪点
    else:
        canvas = Image.new('RGBA', (S, S), (0, 0, 0, 0))

    # 辉光分两层：大范围柔光 + 贴近线条的亮边
    wide = _glow(colored, S, radius_ratio=0.055, strength=1.05)
    tight = _glow(colored, S, radius_ratio=0.016, strength=1.25)
    canvas = Image.alpha_composite(canvas, wide)
    canvas = Image.alpha_composite(canvas, tight)
    # 线稿本体
    canvas = Image.alpha_composite(canvas, sharp)

    # 星点中心的强光（白底上不需要）
    if with_bg and False:
        flare = Image.new('RGBA', (S, S), (0, 0, 0, 0))
        fd = ImageDraw.Draw(flare)
        c = S / 2
        r = S * 0.5 * content_scale * 0.76 * 1.02
        for i in range(3):
            ang = -math.pi / 2 + 2 * math.pi * i / 3
            x, y = c + math.cos(ang) * r, c + math.sin(ang) * r
            rr = S * 0.035
            fd.ellipse([x - rr, y - rr, x + rr, y + rr], fill=(255, 255, 255, 90))
        flare = flare.filter(ImageFilter.GaussianBlur(S * 0.012))
        canvas = Image.alpha_composite(canvas, flare)

    return canvas.resize((size, size), Image.LANCZOS)


def legacy(size):
    return _render(size, 0.92, with_bg=True)


def adaptive_fg(size):
    return _render(size, SAFE, with_bg=False)


def adaptive_bg(size):
    return _radial_night(size)


def main():
    for dens, px in DENSITIES.items():
        out = os.path.join(RES, f'mipmap-{dens}')
        os.makedirs(out, exist_ok=True)
        legacy(px).save(os.path.join(out, 'ic_launcher.png'))
        print('legacy', dens, px)

    for dens, px in ADAPTIVE_DP.items():
        out = os.path.join(RES, f'mipmap-{dens}')
        os.makedirs(out, exist_ok=True)
        adaptive_fg(px).save(os.path.join(out, 'ic_launcher_foreground.png'))
        adaptive_bg(px).save(os.path.join(out, 'ic_launcher_background.png'))
        print('adaptive', dens, px)

    anydpi = os.path.join(RES, 'mipmap-anydpi-v26')
    os.makedirs(anydpi, exist_ok=True)
    xml = '''<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@mipmap/ic_launcher_background" />
    <foreground android:drawable="@mipmap/ic_launcher_foreground" />
</adaptive-icon>
'''
    with open(os.path.join(anydpi, 'ic_launcher.xml'), 'w', encoding='utf-8', newline='\n') as f:
        f.write(xml)

    p = os.path.join(ROOT, 'build', 'icon-sigil-preview.png')
    os.makedirs(os.path.dirname(p), exist_ok=True)
    legacy(512).save(p)
    print('preview', p)


if __name__ == '__main__':
    main()
