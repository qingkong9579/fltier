"""用提供的插画生成 FlTier 的 launcher 图标。

源图是 1254×1254 的 RGB PNG，圆角矩形之外是纯黑填充（四角约 (1,1,1)）。
直接拿来做自适应图标会有两个问题：

  1. 不透明：自适应图标由系统按设备形状裁剪，黑角会被裁掉但仍可能露出
     边缘的黑边，所以先把圆角外的黑转成透明。
  2. 安全区：系统会再裁掉约 33% 的外沿，主体内容必须落在中间，
     否则猫娘的脸会被切掉。

处理方式：
  * 以「接近黑」为判据把外部填充抠成透明，并对边缘做一点羽化
  * 前景层按安全区缩放
  * 背景层用源图放大后模糊，避免裁切处出现纯色突兀

用法：
    python tool/make_icons_art.py <源图路径>
"""
import os
import sys

from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RES = os.path.join(ROOT, 'android', 'app', 'src', 'main', 'res')
ASSETS = os.path.join(ROOT, 'assets', 'images')

DENSITIES = {'mdpi': 48, 'hdpi': 72, 'xhdpi': 96, 'xxhdpi': 144, 'xxxhdpi': 192}
ADAPTIVE_DP = {'mdpi': 108, 'hdpi': 162, 'xhdpi': 216, 'xxhdpi': 324, 'xxxhdpi': 432}

# 自适应图标安全区：内容占画布的 66%
SAFE = 0.66


def cutout(path):
    """把圆角外的黑色填充抠掉，返回 RGBA。"""
    im = Image.open(path).convert('RGBA')
    w, h = im.size
    px = im.load()

    # 判据用亮度阈值：源图黑角约 (1,1,1)，内容最暗处也远高于此
    threshold = 18
    for y in range(h):
        for x in range(w):
            r, g, b, _ = px[x, y]
            if r <= threshold and g <= threshold and b <= threshold:
                px[x, y] = (r, g, b, 0)

    # 边缘 1px 羽化，避免硬锯齿
    alpha = im.getchannel('A').filter(ImageFilter.GaussianBlur(0.6))
    im.putalpha(alpha)
    return im


def legacy(size, art):
    """传统图标：内容占满，圆角外透明。"""
    return art.resize((size, size), Image.LANCZOS)


def adaptive_fg(size, art):
    """自适应前景：图形缩放并居中到安全区。"""
    canvas = Image.new('RGBA', (size, size), (0, 0, 0, 0))
    inner = int(size * SAFE)
    scaled = art.resize((inner, inner), Image.LANCZOS)
    off = (size - inner) // 2
    canvas.alpha_composite(scaled, (off, off))
    return canvas


def adaptive_bg(size, art):
    """自适应背景：源图放大模糊，保证与前景同色系、无突兀边缘。"""
    big = art.resize((size, size), Image.LANCZOS)
    # 没有透明区的地方也填上，否则裁切边缘会露黑
    flat = Image.new('RGBA', (size, size), (24, 40, 120, 255))
    flat.alpha_composite(big)
    return flat.convert('RGBA').filter(ImageFilter.GaussianBlur(size * 0.04))


def main():
    if len(sys.argv) < 2:
        print('usage: make_icons_art.py <source.png>')
        return
    src = sys.argv[1]

    art = cutout(src)
    print('cutout done', art.size)

    # 关于页/文档用的大图
    os.makedirs(ASSETS, exist_ok=True)
    art.resize((384, 384), Image.LANCZOS).save(
        os.path.join(ASSETS, 'app_icon.png')
    )

    for dens, px in DENSITIES.items():
        out = os.path.join(RES, f'mipmap-{dens}')
        os.makedirs(out, exist_ok=True)
        legacy(px, art).save(os.path.join(out, 'ic_launcher.png'))
        print('legacy', dens, px)

    for dens, px in ADAPTIVE_DP.items():
        out = os.path.join(RES, f'mipmap-{dens}')
        os.makedirs(out, exist_ok=True)
        adaptive_fg(px, art).save(os.path.join(out, 'ic_launcher_foreground.png'))
        adaptive_bg(px, art).save(os.path.join(out, 'ic_launcher_background.png'))
        print('adaptive', dens, px)

    prev = os.path.join(ROOT, 'build', 'icon-art-preview.png')
    os.makedirs(os.path.dirname(prev), exist_ok=True)
    legacy(512, art).save(prev)
    print('preview', prev)


if __name__ == '__main__':
    main()
