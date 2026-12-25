"""The map's comic building icons as one sheet of two layers (Bruno's pick B,
2026-12-25): the owner's part, white, tinted in the game, and the ink with
everything else and a white edge round it.

    python scripts/art/building_sheet.py

Reads art/map/building_icons/team/*.png (magenta = the owner's part), writes
art/map/building_icons/building_sheet.png. BuildingArt.luau has the layout.
"""
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

HERE = Path(__file__).resolve().parents[2] / "art/map/building_icons"
# In the order of the atlas columns (UnitVisuals).
NAMES = ["city", "port", "factory", "defense", "sam", "silo", "airfield", "artillery", "railgun", "coastal", "fieldworks"]
SIZE, PITCH, CELL, ACROSS = 1024, 204, 192, 5
ART, EDGE = 176, 8.5  # the drawing's box and the white edge, in pixels


def layers(name):
    im = Image.open(HERE / "team" / f"{name}.png").convert("RGBA")
    a = np.asarray(im).astype(float) / 255
    rgb, alpha = a[..., :3], a[..., 3]
    m = np.clip(np.minimum(rgb[..., 0], rgb[..., 2]) - rgb[..., 1], 0, 1)
    m[m < 0.03] = 0
    # Under the ink too, so no seam shows between the layers.
    own = Image.fromarray((np.clip(m * 1.02, 0, 1) * 255).astype("uint8")).filter(ImageFilter.MaxFilter(7))
    own = np.minimum(np.asarray(own) / 255, alpha)
    tint = np.dstack([np.ones_like(rgb), own])
    left = np.clip(1 - m, 1e-3, 1)[..., None]
    magenta = m[..., None] * np.array([1, 0, 1])
    ink = np.dstack([np.clip((rgb - magenta) / left, 0, 1), alpha * (1 - m)])
    whole = np.dstack([np.zeros_like(rgb), alpha])

    def small(x):
        return Image.fromarray((x * 255 + 0.5).astype("uint8"), "RGBA").resize((ART, ART), Image.LANCZOS)

    def cell(x):
        out = Image.new("RGBA", (CELL, CELL), (255, 255, 255, 0))
        o = (CELL - ART) // 2
        out.paste(small(x), (o, o))
        return out

    # The white edge: everything within EDGE of the drawing (a real distance, so it is even).
    shape = np.asarray(cell(whole))[..., 3] / 255
    solid = np.pad(shape > 0.5, 10)
    d = np.full((CELL, CELL), 1e9)
    for dy in range(-10, 11):
        for dx in range(-10, 11):
            near = solid[10 + dy:10 + dy + CELL, 10 + dx:10 + dx + CELL]
            d = np.where(near, np.minimum(d, dy * dy + dx * dx), d)
    edge = np.clip(EDGE - np.sqrt(d) + 0.5, 0, 1)
    # The edge lies round the drawing only: the owner's part shows from below.
    inked = np.asarray(cell(ink)).astype(float) / 255
    round_ = edge * (1 - shape)
    ia = inked[..., 3]
    out = ia + round_ * (1 - ia)
    col = (inked[..., :3] * ia[..., None] + (round_ * (1 - ia))[..., None]) / np.maximum(out, 1e-3)[..., None]
    col[out < 1 / 255] = 1
    top = Image.fromarray((np.dstack([np.clip(col, 0, 1), out]) * 255 + 0.5).astype("uint8"), "RGBA")
    t = np.asarray(cell(tint)).copy()
    t[..., :3] = 255
    return Image.fromarray(t, "RGBA"), top


def main():
    sheet = Image.new("RGBA", (SIZE, SIZE), (255, 255, 255, 0))
    for i, name in enumerate(NAMES):
        for k, im in enumerate(layers(name)):
            n = i * 2 + k
            sheet.paste(im, (n % ACROSS * PITCH + 6, n // ACROSS * PITCH + 6))
    sheet.save(HERE / "building_sheet.png", optimize=True)
    # A look at them put together, as the game does.
    look = Image.new("RGBA", (len(NAMES) * 110, 3 * 110), (150, 190, 140, 255))
    for r, (color, px) in enumerate([((240, 92, 100), 96), ((250, 190, 215), 60), ((80, 145, 225), 28)]):
        for i in range(len(NAMES)):
            for k in (0, 1):
                n = i * 2 + k
                x, y = n % ACROSS * PITCH + 6, n // ACROSS * PITCH + 6
                c = sheet.crop((x, y, x + CELL, y + CELL))
                if k == 0:
                    c = Image.composite(Image.new("RGBA", c.size, color + (255,)), Image.new("RGBA", c.size, color + (0,)), c.getchannel("A"))
                c = c.resize((px, px), Image.LANCZOS)
                look.alpha_composite(c, (i * 110 + 55 - px // 2, r * 110 + 55 - px // 2))
    look.convert("RGB").save(HERE / "sheet_check.png")


if __name__ == "__main__":
    main()
