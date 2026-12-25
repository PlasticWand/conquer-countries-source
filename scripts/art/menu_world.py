"""The main menu's background (Bruno, 2026-12-25: the eight-colour patchwork
was a "sensory overload" and its made-up borders "not good at all"): today's
real countries, one soft colour per continent, thin borders and a comic
outline round the coasts, on the calm sea. It stands still. No Americas and
no Oceania: open sea lies behind the title and buttons at the left and the
match list at the right (Bruno, the same day: it "collides with the game UI").
On a PC there is room for Greenland beside the title, on a phone there isn't.

    python scripts/art/menu_world.py [naturalEarthFolder]

Land and borders: Natural Earth 1:50m (public domain, no credit needed),
github.com/nvkelso/natural-earth-vector, geojson/ne_50m_admin_0_countries and
ne_50m_admin_0_boundary_lines_land. Writes art/comic/world_w.png and
world_e.png, the two halves (Roblox shrinks a picture past 1024), and
world_w_pc.png, the west half with Greenland. Upload with
scripts/upload_images.py.
"""
import json
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy.ndimage import binary_dilation, distance_transform_edt, gaussian_filter, label

ROOT = Path(__file__).resolve().parents[2]
SRC = Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT.parent / "reference" / "natural-earth"
OUT = ROOT / "art" / "comic"
W, H, SS = 2048, 1024, 2
SEA, SHALLOW, INK = (76, 194, 255), (112, 208, 255), (26, 74, 132)
COLOURS = {
    "Europe": "#CFBBF3", "Africa": "#FFCD94", "Asia": "#F9BCC6",
    "Greenland": "#FFE48C",
}
BORDER = 0.80  # a border is its continent's colour, this much darker
SMALLEST = 90  # islands and lakes under this many pixels are left out
NORTH, SOUTH = 83.5, -57.0


def miller(lat: float) -> float:
    return 1.25 * math.log(math.tan(math.pi / 4 + 0.4 * math.radians(lat)))


TOP, BOTTOM = miller(NORTH), miller(SOUTH)


def at(point: list) -> tuple:
    lat = min(NORTH + 1, max(SOUTH - 3, point[1]))
    return ((point[0] + 180) / 360 * W * SS, (TOP - miller(lat)) / (TOP - BOTTOM) * H * SS)


def left_out(ring: list) -> bool:
    """Land of the three continents that lies where the others were: overseas
    parts and Russia's tip at the far left, and Indonesia's half of New Guinea."""
    west, north = min(p[0] for p in ring), max(p[1] for p in ring)
    return west < -30 or (west > 130 and north < 1)


def parts(geometry: dict) -> list:
    many = geometry["type"].startswith("Multi")
    return geometry["coordinates"] if many else [geometry["coordinates"]]


def load(name: str) -> list:
    return json.loads((SRC / f"{name}.geojson").read_text(encoding="utf-8"))["features"]


def picture(greenland: bool) -> Image.Image:
    names = list(COLOURS)
    shapes = []
    for f in load("ne_50m_admin_0_countries"):
        name = f["properties"]["NAME"]
        continent = name if name == "Greenland" and greenland else f["properties"]["CONTINENT"]
        if continent in COLOURS:
            for polygon in parts(f["geometry"]):
                if name != "Greenland" and left_out(polygon[0]):
                    continue
                rings = [[at(p) for p in ring] for ring in polygon]
                xs, ys = zip(*rings[0])
                shapes.append(((max(xs) - min(xs)) * (max(ys) - min(ys)), names.index(continent) + 1, rings))
    # The largest first, so a country inside another is drawn after its hole.
    shapes.sort(key=lambda s: -s[0])
    canvas = Image.new("L", (W * SS, H * SS), 0)
    draw = ImageDraw.Draw(canvas)
    for _, colour, rings in shapes:
        draw.polygon(rings[0], fill=colour)
        for hole in rings[1:]:
            draw.polygon(hole, fill=0)
    region = np.asarray(canvas)

    # Rounder, simpler coasts, without the specks.
    land = np.asarray(Image.fromarray(((region > 0) * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(3.4))) > 118
    for _ in range(2):  # the specks of land, then of water
        marks, _count = label(land)
        keep = np.bincount(marks.ravel()) >= SMALLEST * SS * SS
        keep[0] = False
        land = ~keep[marks]
    # Land the rounding added takes the nearest continent's colour.
    near = distance_transform_edt(region == 0, return_distances=False, return_indices=True)
    region = region[near[0], near[1]]

    lines = Image.new("L", (W * SS, H * SS), 0)
    pen = ImageDraw.Draw(lines)
    for f in load("ne_50m_admin_0_boundary_lines_land"):
        for line in parts(f["geometry"]) if f["geometry"]["type"].startswith("Multi") else [f["geometry"]["coordinates"]]:
            pen.line([at(p) for p in line], fill=255, width=4, joint="curve")
    border = np.asarray(lines.filter(ImageFilter.GaussianBlur(1.6))) > 105

    palette = np.zeros((len(names) + 1, 3))
    for i, name in enumerate(names):
        palette[i + 1] = [int(COLOURS[name][k:k + 2], 16) for k in (1, 3, 5)]
    img = np.empty((H * SS, W * SS, 3), np.uint8)
    img[:] = SEA
    img[gaussian_filter(land.astype(np.float32), 8 * SS) > 0.12] = SHALLOW
    img[land] = palette[region[land]].astype(np.uint8)
    line = border & land
    img[line] = (palette[region[line]] * BORDER).astype(np.uint8)
    coast = np.zeros_like(land)
    coast[:, 1:] |= land[:, 1:] != land[:, :-1]
    coast[1:] |= land[1:] != land[:-1]
    img[binary_dilation(coast, iterations=3)] = INK
    return Image.fromarray(img).resize((W, H), Image.LANCZOS)


def main() -> None:
    phone, pc = picture(False), picture(True)
    for name, whole, x0 in (("world_w", phone, 0), ("world_e", phone, W // 2), ("world_w_pc", pc, 0)):
        whole.crop((x0, 0, x0 + W // 2, H)).save(OUT / f"{name}.png", optimize=True)
        print(name, (OUT / f"{name}.png").stat().st_size // 1024, "KB")


main()
