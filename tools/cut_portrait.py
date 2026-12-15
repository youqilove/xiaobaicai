"""抠掉立绘的白底：从四边泛洪填充，保留脸内部的白色高光。

用法: python cut_portrait.py <in.png> <out.png>
"""
import sys
from PIL import Image, ImageDraw, ImageFilter


def key_white_bg(src: str, dst: str, thresh: int = 14) -> None:
    im = Image.open(src).convert("RGBA")
    w, h = im.size
    # 先合成到纯白，避免源图带半透明边
    flat = Image.new("RGBA", (w, h), (255, 255, 255, 255))
    flat.alpha_composite(im)
    im = flat

    seeds = []
    step = 24
    for x in range(0, w, step):
        seeds.append((x, 0))
        seeds.append((x, h - 1))
    for y in range(0, h, step):
        seeds.append((0, y))
        seeds.append((w - 1, y))

    for s in seeds:
        px = im.getpixel(s)
        if px[3] == 0:
            continue
        if min(px[0], px[1], px[2]) < 255 - thresh:
            continue
        ImageDraw.floodfill(im, s, (255, 255, 255, 0), thresh=thresh)

    bbox = im.getbbox()
    if bbox is None:
        print("空图？")
        return
    out = im.crop(bbox)
    out.save(dst)
    print("bbox", bbox, "->", out.size, dst)


if __name__ == "__main__":
    key_white_bg(sys.argv[1], sys.argv[2])
