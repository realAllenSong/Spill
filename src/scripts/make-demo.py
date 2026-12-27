#!/usr/bin/env python3
"""Animates Spill's own renders into the README demo (assets/demo.gif and assets/demo.mp4).

    spill render island.png --panel --island --light --demo
    spill render mouth.png  --mouth --island
    spill render mouth2.png --mouth --island --swallowed
    spill art glyph glyph.png
    scripts/make-demo.py island.png mouth.png mouth2.png glyph.png assets

The island, the drop target and the tiles are Spill's real interface (generic sample items). The menu bar around them,
the pointer, the timing and the item's menu (grey placeholder lines) are staged.
"""
import math
import os
import subprocess
import sys
import tempfile

from PIL import Image, ImageDraw, ImageFilter, ImageFont

island_p, mouth_p, swallowed_p, glyph_p, out_dir = sys.argv[1:6]
W, H = 2000, 600          # 2x canvas
OUT_W = 1000
FPS = 25
BAR_H = 66
CX = W // 2
NOTCH = (CX - 200, 0, CX + 200, 62)
PAPER_TOP, PAPER_BOT = (0xF3, 0xF0, 0xEA), (0xE9, 0xE4, 0xDB)


def font(size, weight="Regular"):
    f = ImageFont.truetype("/System/Library/Fonts/SFNS.ttf", size)
    try:
        f.set_variation_by_name(weight)
    except Exception:
        pass
    return f


def ease(t):
    t = max(0.0, min(1.0, t))
    return 1 - (1 - t) ** 3


def ease_io(t):
    t = max(0.0, min(1.0, t))
    return 3 * t * t - 2 * t * t * t


def lerp(a, b, t):
    return a + (b - a) * t


def white_glyph(height):
    sheet = Image.open(glyph_p).convert("RGBA").crop((320, 0, 640, 230))
    lum = sheet.convert("L")
    bg = lum.getpixel((2, 2))
    alpha = lum.point(lambda v: max(0, min(255, round((v - bg) * 255 / max(1, 255 - bg)))))
    box = alpha.point(lambda v: 255 if v > 60 else 0).getbbox()
    g = Image.new("RGBA", sheet.size, (255, 255, 255, 0))
    g.putalpha(alpha)
    g = g.crop(box)
    return g.resize((round(g.width * height / g.height), height), Image.LANCZOS)


# ---- static layers
background = Image.new("RGBA", (W, H))
d = ImageDraw.Draw(background)
for y in range(H):
    t = y / (H - 1)
    d.line([(0, y), (W, y)], fill=tuple(round(PAPER_TOP[i] + (PAPER_BOT[i] - PAPER_TOP[i]) * t) for i in range(3)) + (255,))

WORDS = ["Finder", "File", "Edit", "View", "Go", "Window", "Help"]
GLYPH = white_glyph(34)
GX = NOTCH[2] + 40                      # Spill's icon, first slot right of the notch
SLOT0 = GX + 84                         # the first ordinary item
SLOT_W = 72


def draw_bar(img, items, shown=None):
    """`items`: x positions of the generic item pills right of Spill's icon. `shown`: an item brought into view."""
    bar = Image.new("RGBA", (W, BAR_H), (0x2B, 0x28, 0x26, 255))
    bd = ImageDraw.Draw(bar)
    widths = [int(bd.textlength(w_, font=font(29))) + 34 for w_ in WORDS]
    x = NOTCH[0] - 40 - sum(widths) + 34
    for i, word in enumerate(WORDS):
        bd.text((x, 15), word, font=font(29, "Semibold" if i == 0 else "Regular"), fill=(0xF2, 0xEF, 0xEA, 255))
        x += widths[i]
    bd.rounded_rectangle(NOTCH[:2] + (NOTCH[2], NOTCH[3]), radius=26, fill=(0, 0, 0, 255))
    bd.rectangle([NOTCH[0], -40, NOTCH[2], 20], fill=(0, 0, 0, 255))
    gx = GX
    if shown is not None:
        icon, alpha = shown
        ic = icon.copy()
        ic.putalpha(ic.split()[3].point(lambda a: int(a * alpha)))
        bar.alpha_composite(ic, (GX, (BAR_H - ic.height) // 2))
        gx = GX + int(SLOT_W * alpha)
    bar.alpha_composite(GLYPH, (gx, (BAR_H - GLYPH.height) // 2))
    for x in items:
        bd.rounded_rectangle([x + (gx - GX), 21, x + (gx - GX) + 40, 46], radius=7, fill=(0xCF, 0xCB, 0xC4, 150))
    img.alpha_composite(bar, (0, 0))


def shadowed(canvas, img, xy, offset=26, blur=40, alpha=70):
    pad = blur * 3
    sh = Image.new("RGBA", (img.width + pad * 2, img.height + pad * 2), (0, 0, 0, 0))
    mask = img.split()[3].point(lambda a: int(a * alpha / 255))
    sh.paste((0, 0, 0, 255), (pad, pad), mask)
    canvas.alpha_composite(sh.filter(ImageFilter.GaussianBlur(blur)), (xy[0] - pad, xy[1] - pad + offset))
    canvas.alpha_composite(img, xy)


def hanging(src, t, shadow=True):
    """`src` (a render with 48 px padding and a notch-wide neck) grown out of the notch by `t` in 0..1."""
    box = src.split()[3].getbbox()
    body = src.crop(box)
    w = round(lerp(NOTCH[2] - NOTCH[0], body.width, t))
    h = round(lerp(NOTCH[3], body.height, t))
    if w < 2 or h < 2:
        return None
    part = body.resize((w, h), Image.LANCZOS)
    return part, (CX - w // 2, 0)


def place(canvas, src, t):
    r = hanging(src, t)
    if r is None:
        return
    part, xy = r
    if t > 0.05:
        shadowed(canvas, part, xy, alpha=int(70 * t))
    else:
        canvas.alpha_composite(part, xy)


def pointer(canvas, x, y, pressed=False):
    s = 0.85 if pressed else 1.0
    pts = [(0, 0), (0, 34), (9, 26), (16, 41), (22, 38), (15, 24), (26, 24)]
    pts = [(x + px * s * 1.25, y + py * s * 1.25) for px, py in pts]
    dd = ImageDraw.Draw(canvas)
    dd.polygon(pts, fill=(0, 0, 0, 255), outline=(255, 255, 255, 255))


def label(canvas, text, alpha):
    if alpha <= 0:
        return
    layer = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
    dd = ImageDraw.Draw(layer)
    f = font(30, "Medium")
    tw = dd.textlength(text, font=f)
    dd.text(((W - tw) / 2, H - 70), text, font=f, fill=(0x6B, 0x65, 0x5E, int(255 * alpha)))
    canvas.alpha_composite(layer)


island = Image.open(island_p).convert("RGBA")
mouth = Image.open(mouth_p).convert("RGBA")
swallowed = Image.open(swallowed_p).convert("RGBA")

# The third tile ("Cloud Sync") of the island render, in canvas coordinates once the island is open, and its icon
# redrawn white for the menu bar.
ib = island.split()[3].getbbox()
TILE = (CX - (ib[2] - ib[0]) // 2 + (420 - ib[0]), 280 - ib[1])
tile_icon = island.crop((392, 252, 448, 304))
lum = tile_icon.convert("L")
white = Image.new("RGBA", tile_icon.size, (255, 255, 255, 0))
white.putalpha(lum.point(lambda v: 255 if v > 120 else 0))
TILE_ICON = white.resize((40, 37), Image.LANCZOS)

ITEMS = [SLOT0 + i * SLOT_W for i in range(5)]


def menu(canvas, x, t):
    """The opened item's menu: a placeholder, it belongs to whatever app the item is."""
    if t <= 0:
        return
    w, h = 300, round(190 * ease(t))
    layer = Image.new("RGBA", (w, max(h, 1)), (0, 0, 0, 0))
    dd = ImageDraw.Draw(layer)
    dd.rounded_rectangle([0, 0, w - 1, 189], radius=14, fill=(0xF7, 0xF5, 0xF1, 255), outline=(0xD8, 0xD3, 0xCB, 255))
    for i, lw in enumerate([200, 150, 230, 120]):
        dd.rounded_rectangle([22, 26 + i * 40, 22 + lw, 40 + i * 40], radius=7, fill=(0xD9, 0xD4, 0xCC, 255))
    shadowed(canvas, layer, (x, BAR_H + 6), offset=14, blur=24, alpha=50)


frames = []


def frame(build):
    img = background.copy()
    build(img)
    frames.append(img.convert("RGB").resize((OUT_W, OUT_W * H // W), Image.LANCZOS))


def hold(seconds, build):
    for _ in range(round(seconds * FPS)):
        frame(build)


def tween(seconds, build):
    n = max(1, round(seconds * FPS))
    for i in range(n):
        t = (i + 1) / n
        frame(lambda img, t=t: build(img, t))


# ---- scene 1: click the notch, the island grows, click an item, its menu opens where it normally would
start = (1500, 330)
hold(0.5, lambda img: (draw_bar(img, ITEMS), pointer(img, *start)))
tween(0.7, lambda img, t: (draw_bar(img, ITEMS), label(img, "Click the notch", t),
                           pointer(img, lerp(start[0], CX, ease_io(t)), lerp(start[1], 30, ease_io(t)))))
tween(0.12, lambda img, t: (draw_bar(img, ITEMS), label(img, "Click the notch", 1), pointer(img, CX, 30, True)))
tween(0.4, lambda img, t: (draw_bar(img, ITEMS), place(img, island, ease(t)), label(img, "Click the notch", 1),
                           pointer(img, CX, 30)))
hold(0.5, lambda img: (draw_bar(img, ITEMS), place(img, island, 1), label(img, "Click the notch", 1), pointer(img, CX, 30)))
tween(0.6, lambda img, t: (draw_bar(img, ITEMS), place(img, island, 1), label(img, "Click an item", t),
                           pointer(img, lerp(CX, TILE[0], ease_io(t)), lerp(30, TILE[1], ease_io(t)))))
tween(0.12, lambda img, t: (draw_bar(img, ITEMS), place(img, island, 1), label(img, "Click an item", 1),
                            pointer(img, *TILE, True)))
tween(0.3, lambda img, t: (draw_bar(img, ITEMS, (TILE_ICON, ease(t))), place(img, island, 1 - ease(t)),
                           label(img, "Click an item", 1), pointer(img, *TILE)))
tween(0.3, lambda img, t: (draw_bar(img, ITEMS, (TILE_ICON, 1)), menu(img, GX - 10, t),
                           label(img, "Its menu opens where it normally would", t), pointer(img, *TILE)))
hold(1.4, lambda img: (draw_bar(img, ITEMS, (TILE_ICON, 1)), menu(img, GX - 10, 1),
                       label(img, "Its menu opens where it normally would", 1), pointer(img, *TILE)))
tween(0.35, lambda img, t: (draw_bar(img, ITEMS, (TILE_ICON, 1 - ease(t))), label(img, "Then it is tucked away again", t),
                            pointer(img, *TILE)))
hold(0.7, lambda img: (draw_bar(img, ITEMS), label(img, "Then it is tucked away again", 1), pointer(img, *TILE)))

# ---- scene 2: Command-drag an item onto the notch; it opens, takes it, closes
src_i = 3
src_x = ITEMS[src_i]
rest = ITEMS[:src_i] + [x - SLOT_W for x in ITEMS[src_i + 1:]]  # the items on its right close the gap
grab = (src_x + 20, 33)


def item_pill(img, x, y, scale=1.0, alpha=1.0):
    w, h = 40 * scale, 25 * scale
    layer = Image.new("RGBA", img.size, (0, 0, 0, 0))
    ImageDraw.Draw(layer).rounded_rectangle([x - w / 2, y - h / 2, x + w / 2, y + h / 2], radius=7 * scale,
                                            fill=(0x8A, 0x84, 0x7C, int(255 * alpha)))
    img.alpha_composite(layer)


tween(0.6, lambda img, t: (draw_bar(img, ITEMS), label(img, "Command-drag an item onto the notch", t),
                           pointer(img, lerp(TILE[0], grab[0], ease_io(t)), lerp(TILE[1], grab[1], ease_io(t)))))
target = (CX, 140)


def drag(img, t):
    x, y = lerp(grab[0], target[0], ease_io(t)), lerp(grab[1], target[1], ease_io(t))
    k = ease_io(min(1, max(0, (t - 0.1) / 0.3)))
    draw_bar(img, ITEMS[:src_i] + [x - SLOT_W * k for x in ITEMS[src_i + 1:]])
    place(img, mouth, ease(min(1, t * 1.6)))
    item_pill(img, x, y)
    label(img, "Command-drag an item onto the notch", 1)
    pointer(img, x + 8, y + 6, True)


tween(1.0, drag)


def swallow(img, t):
    draw_bar(img, rest)
    place(img, mouth if t < 0.5 else swallowed, 1)
    item_pill(img, target[0], target[1] - 30 * t, 1 - 0.8 * t, 1 - t)
    label(img, "It opens, takes it, and closes", 1)
    pointer(img, target[0] + 8, target[1] + 6)


tween(0.4, swallow)
tween(0.35, lambda img, t: (draw_bar(img, rest), place(img, swallowed, 1 - ease(t)),
                            label(img, "It opens, takes it, and closes", 1), pointer(img, target[0] + 8, target[1] + 6)))
hold(1.2, lambda img: (draw_bar(img, rest), label(img, "It opens, takes it, and closes", 1),
                       pointer(img, target[0] + 8, target[1] + 6)))

# ---- write
os.makedirs(out_dir, exist_ok=True)
with tempfile.TemporaryDirectory() as tmp:
    for i, f in enumerate(frames):
        f.save(f"{tmp}/f{i:04d}.png")
    mp4 = f"{out_dir}/demo.mp4"
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-framerate", str(FPS), "-i", f"{tmp}/f%04d.png",
                    "-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "20", "-movflags", "+faststart", mp4], check=True)
    gif = f"{out_dir}/demo.gif"
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-framerate", str(FPS), "-i", f"{tmp}/f%04d.png",
                    "-vf", "fps=20,scale=900:-1:flags=lanczos,split[a][b];[a]palettegen=max_colors=96[p];[b][p]paletteuse=dither=bayer:bayer_scale=4",
                    gif], check=True)
print(f"{len(frames)} frames, {len(frames) / FPS:.1f} s ->", mp4, gif)
