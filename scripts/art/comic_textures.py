"""The Comic War UI's shared textures, drawn by code: white shapes that the
game tints (ImageColor3), black ink that stays black.

    python scripts/art/comic_textures.py        -> art/comic/*.png

  dots        halftone dots, tiles in both directions (white on clear)
  rays        a page's sun rays, from the middle (white on clear)
  page        a page's yellow with its quiet rays, opaque (tinted clear rays
              showed dashes along their edges)
  burst       a round starburst, white with a black ink edge
  slant       a leaning plate, white with an ink edge: its ends (64 wide) keep
              their shape, only the middle stretches (Comic.luau, leaning)
  slant_dots  the halftone of the leaning plate, dots cut by its own ink edge
              so they run into the corners: one row for each dot size, each a
              left end and a right end; slant_mid_<rows> is the middle, which
              repeats
  burst_wide  the same for a counter: 2 to 1, for a number and a picture
"""
import math
import random
from pathlib import Path

from PIL import Image, ImageDraw

OUT = Path(__file__).resolve().parents[2] / "art" / "comic"
SS = 4  # drawn this much larger, then reduced


def save(im: Image.Image, name: str, size: tuple[int, int]):
    im.resize(size, Image.LANCZOS).save(OUT / f"{name}.png", optimize=True)


def clear(w: int, h: int) -> Image.Image:
    # White under the transparency, so a reduced edge never turns grey.
    return Image.new("RGBA", (w * SS, h * SS), (255, 255, 255, 0))


def dots():
    size, n = 256, 8  # n x n cells, each with a dot and one between
    im = clear(size, size)
    d = ImageDraw.Draw(im)
    cell = size * SS / n
    r = cell * 0.2
    for y in range(-1, n + 1):
        for x in range(-1, n + 1):
            for ox, oy in ((0.25, 0.25), (0.75, 0.75)):
                cx, cy = (x + ox) * cell, (y + oy) * cell
                d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=(255, 255, 255, 255))
    save(im, "dots", (size, size))


def rays():
    size, n = 1024, 20
    im = clear(size, size)
    d = ImageDraw.Draw(im)
    c, far = size * SS / 2, size * SS * 1.5
    for i in range(n):
        a, b = 2 * math.pi * i / n, 2 * math.pi * (i + 0.5) / n
        d.polygon([(c, c), (c + far * math.cos(a), c + far * math.sin(a)), (c + far * math.cos(b), c + far * math.sin(b))], fill=(255, 255, 255, 255))
    save(im, "rays", (size, size))


def page():
    size, n = 1024, 20
    im = Image.new("RGB", (size * SS, size * SS), (255, 213, 46))
    d = ImageDraw.Draw(im)
    c, far = size * SS / 2, size * SS * 1.5
    for i in range(n):
        a, b = 2 * math.pi * i / n, 2 * math.pi * (i + 0.5) / n
        d.polygon([(c, c), (c + far * math.cos(a), c + far * math.sin(a)), (c + far * math.cos(b), c + far * math.sin(b))], fill=(255, 219, 74))
    save(im, "page", (size, size))


def star(w: int, h: int, points: int, dip: float, seed: int, ink: float) -> Image.Image:
    rng = random.Random(seed)
    im = clear(w, h)
    d = ImageDraw.Draw(im)
    cx, cy = w * SS / 2, h * SS / 2

    def ring(margin: float, inner: float) -> list[tuple[float, float]]:
        out = []
        local = random.Random(seed)
        for i in range(points * 2):
            a = 2 * math.pi * (i + 0.35 * (local.random() - 0.5)) / (points * 2)
            k = 1.0 if i % 2 == 0 else dip
            k *= 1 - 0.1 * local.random() if i % 2 == 0 else 1
            rx, ry = (cx - margin * SS) * k - inner * SS, (cy - margin * SS) * k - inner * SS
            out.append((cx + rx * math.cos(a), cy + ry * math.sin(a)))
        return out

    d.polygon(ring(4, 0), fill=(0, 0, 0, 255))
    d.polygon(ring(4, ink), fill=(255, 255, 255, 255))
    del rng
    return im


def slant():
    w, h, lean, ink = 512, 256, 24, 15
    im = clear(w, h)
    d = ImageDraw.Draw(im)
    s, side = SS, ink * 1.05
    d.polygon([(lean * s, 0), (w * s, 0), ((w - lean) * s, h * s), (0, h * s)], fill=(0, 0, 0, 255))

    def x(edge: float, y: float) -> float:
        return (edge + lean * (1 - y / h)) * s

    top, foot = ink, h - ink
    d.polygon([(x(side, top), top * s), (x(w - lean - side, top), top * s), (x(w - lean - side, foot), foot * s), (x(side, foot), foot * s)], fill=(255, 255, 255, 255))
    save(im, "slant", (w, h))


# Rows of dots down a plate, for low, middling and tall ones (Comic.dots picks).
DOT_ROWS = (4, 8, 12, 16)


def slant_dots():
    # The ends: a row of 256 for each size, x 0-64 the left, 64-128 the
    # right. Both ends and the 256 wide middle are whole numbers of dots.
    h, cap, lean, ink = 256, 64, 24, 15
    s, side = SS, ink * 1.05
    sheet = clear(128, 1024)
    for row, n in enumerate(DOT_ROWS):
        pitch = h / n
        r = pitch * 0.2

        def field(w: float) -> Image.Image:
            im = Image.new("L", (round(w * s), h * s), 0)
            d = ImageDraw.Draw(im)
            for j in range(-1, n + 1):
                for i in range(-2, int(w / pitch) + 3):
                    for ox, oy in ((0.25, 0.25), (0.75, 0.75)):
                        cx, cy = (i + ox) * pitch * s, (j + oy) * pitch * s
                        d.ellipse((cx - r * s, cy - r * s, cx + r * s, cy + r * s), fill=255)
            return im

        # Inside the ink: the slant's own white, taken from its ends.
        full = Image.new("L", (512 * s, h * s), 0)
        d = ImageDraw.Draw(full)

        def x(edge: float, y: float) -> float:
            return (edge + lean * (1 - y / h)) * s

        top, foot = ink, h - ink
        d.polygon([(x(side, top), top * s), (x(512 - lean - side, top), top * s), (x(512 - lean - side, foot), foot * s), (x(side, foot), foot * s)], fill=255)
        from PIL import ImageChops

        left = ImageChops.multiply(field(cap), full.crop((0, 0, cap * s, h * s)))
        right = ImageChops.multiply(field(cap), full.crop(((512 - cap) * s, 0, 512 * s, h * s)))
        middle = ImageChops.multiply(field(256), full.crop((128 * s, 0, 384 * s, h * s)))
        for mask, at in ((left, 0), (right, cap)):
            sheet.paste(Image.new("RGBA", mask.size, (255, 255, 255, 255)), (at * s, row * h * s), mask)
        mid = clear(256, h)
        mid.paste(Image.new("RGBA", middle.size, (255, 255, 255, 255)), (0, 0), middle)
        save(mid, f"slant_mid_{n}", (256, h))
    save(sheet, "slant_dots", (128, 1024))


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    dots()
    rays()
    page()
    slant()
    slant_dots()
    save(star(512, 512, 14, 0.76, 3, 13), "burst", (512, 512))
    save(star(768, 384, 18, 0.8, 8, 12), "burst_wide", (768, 384))
    for p in sorted(OUT.glob("*.png")):
        print(p.name, Image.open(p).size, p.stat().st_size // 1024, "KB")


if __name__ == "__main__":
    main()
