"""Готує Sprites.spriteatlas зі спрайтів Kenney: python scripts/sprites.py (Pillow, numpy)."""
import json, math, random, shutil
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont, ImageChops

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "Assets/Kenney"
OUT = ROOT / "Assets/Assets.xcassets/Sprites.spriteatlas"
T = 132  # клітинка 44 pt при 3x
INFO = {"author": "xcode", "version": 1}
random.seed(7)

shutil.rmtree(OUT, ignore_errors=True)
OUT.mkdir(parents=True)
(OUT / "Contents.json").write_text(json.dumps({"info": INFO}))
(OUT.parent / "Contents.json").write_text(json.dumps({"info": INFO}))
sheet = Image.open(SRC / "tiles.png").convert("RGBA")
people = Image.open(SRC / "characters.png").convert("RGBA")
saved = {}


def save(name, im):
    d = OUT / f"{name}.imageset"
    d.mkdir()
    im.save(d / f"{name}.png", optimize=True)
    (d / "Contents.json").write_text(json.dumps({"images": [{"filename": f"{name}.png", "idiom": "universal"}], "info": INFO}))
    saved[name] = im


def tile(n):
    n -= 1
    x, y = n % 27 * 128, n // 27 * 128
    return sheet.crop((x, y, x + 128, y + 128)).resize((T, T), Image.LANCZOS)


def join(rows):
    im = Image.new("RGBA", (T * len(rows[0]), T * len(rows)))
    for y, row in enumerate(rows):
        for x, n in enumerate(row):
            im.paste(tile(n), (x * T, y * T))
    return im


def trim(im):
    return im.crop(im.getbbox())


def hue(im, shift, sat=1.25):
    a = im.getchannel("A")
    h, s, v = im.convert("RGB").convert("HSV").split()
    h = h.point(lambda p: (p + shift) % 256)
    s = s.point(lambda p: min(255, int(p * sat)))
    out = Image.merge("HSV", (h, s, v)).convert("RGBA")
    out.putalpha(a)
    return out


def canvas(w, h, draw, k=4):
    im = Image.new("RGBA", (w * k, h * k))
    draw(ImageDraw.Draw(im), k)
    return im.resize((w, h), Image.LANCZOS)


def white(alpha):
    a = np.clip(alpha, 0, 1)
    out = np.full(a.shape + (4,), 255, np.uint8)
    out[..., 3] = (a * 255).astype(np.uint8)
    return Image.fromarray(out)


# Підлоги: світлі сірі заготовки, колір дає кімната
def floor(name, n, contrast=1.7):
    g = np.asarray(tile(n).convert("L")).astype(float)
    g = np.clip(238 + (g - np.percentile(g, 80)) * contrast, 150, 255).astype(np.uint8)
    save(name, Image.fromarray(g).convert("RGBA"))

floor("floor_check", 12, 2.4)
floor("floor_wood", 96)
floor("floor_wood2", 98)
floor("floor_carpet", 8, 1.2)
floor("floor_stone", 9)
save("floor_dance", canvas(T, T, lambda d, k: (
    d.rectangle((0, 0, T * k, T * k), fill=(120, 120, 130, 255)),
    d.rounded_rectangle((5 * k, 5 * k, (T - 5) * k, (T - 5) * k), 10 * k, fill=(215, 215, 220, 255)),
    d.rounded_rectangle((20 * k, 20 * k, (T - 20) * k, (T - 20) * k), 14 * k, fill=(255, 255, 255, 255)))))

# Меблі
save("sofa", hue(join([[447, 448, 449]]), 118))
save("sofa2", join([[474, 475, 476]]))
save("sofa3", join([[501, 502, 503]]))
save("armchair", tile(451))
save("table", tile(506))
bed = join([[48], [102]])
save("bed", hue(bed, 100))
desk = join([[507, 509]])
mon = trim(tile(537)).resize((92, 46), Image.LANCZOS)
desk.alpha_composite(mon, (86, 38))
save("desk", desk)
save("kitchen", join([[323, 321, 324]]))
save("bar", hue(join([[480, 481, 482]]), 200))
save("aquarium", join([[159, 160]]))
save("tv", join([[532, 533]]))
save("plant", tile(134))
save("crate", tile(129))
save("chair", tile(530))
for i, n in enumerate([370, 371, 372, 397, 398, 399, 424, 425, 426]):
    save(f"rug_{i}", hue(tile(n), 215))
for i, n in enumerate([373, 374, 375, 400, 401, 402, 427, 428, 429]):
    save(f"rugb_{i}", hue(tile(n), 70))


def speaker(d, k):
    d.rounded_rectangle((8 * k, 8 * k, 124 * k, 124 * k), 14 * k, fill=(18, 14, 38, 255), outline=(255, 64, 190, 255), width=4 * k)
    for x, y, r in [(66, 78, 34), (66, 28, 13)]:
        d.ellipse(((x - r) * k, (y - r) * k, (x + r) * k, (y + r) * k), fill=(60, 48, 100, 255), outline=(150, 130, 220, 255), width=3 * k)
        q = r * 0.4
        d.ellipse(((x - q) * k, (y - q) * k, (x + q) * k, (y + q) * k), fill=(20, 16, 40, 255))
save("speaker", canvas(T, T, speaker))


def rack(d, k):
    d.rounded_rectangle((10 * k, 4 * k, 122 * k, 128 * k), 8 * k, fill=(24, 32, 62, 255), outline=(90, 120, 190, 255), width=4 * k)
    for i in range(6):
        y = 16 + i * 18
        d.rectangle((22 * k, y * k, 110 * k, (y + 11) * k), fill=(44, 58, 104, 255))
        for j, c in enumerate([(70, 255, 200), (255, 220, 70), (255, 70, 160)]):
            if (i * 2 + j) % 4 != 1:
                d.rectangle(((28 + j * 12) * k, (y + 3) * k, (34 + j * 12) * k, (y + 8) * k), fill=c + (255,))
save("rack", canvas(T, T, rack))


# Вулиця, парк, порт, метро, дах
floor("floor_grass", 2, 1.6)
floor("floor_sand", 5, 1.3)
floor("floor_water", 19, 1.5)
save("floor_asphalt", Image.fromarray(np.clip(226 + np.random.default_rng(5).normal(0, 7, (T // 3, T // 3)), 180, 255).astype(np.uint8)).resize((T, T), Image.BICUBIC).convert("RGBA"))


def marked(name, boxes):
    im = saved["floor_asphalt"].copy()
    im = Image.fromarray((np.asarray(im) * [0.86, 0.86, 0.86, 1]).astype(np.uint8))
    for b in boxes:
        ImageDraw.Draw(im).rectangle(b, fill=(255, 255, 255, 255))
    save(name, im)

save("floor_road", Image.fromarray((np.asarray(saved["floor_asphalt"]) * [0.86, 0.86, 0.86, 1]).astype(np.uint8)))
marked("floor_line", [(60, 14, 71, 90)])
marked("floor_lineh", [(14, 60, 90, 71)])
marked("floor_bay", [(0, 0, 7, T)])
marked("floor_zebra", [(10, 0, 34, T), (76, 0, 100, T)])
hedge = Image.new("RGBA", (T, T), (255, 255, 255, 255))
d = ImageDraw.Draw(hedge)
for _ in range(60):
    x, y, r, c = random.randint(0, T), random.randint(0, T), random.randint(8, 20), random.randint(185, 250)
    d.ellipse((x - r, y - r, x + r, y + r), fill=(c, c, c, 255))
save("wall_hedge", hedge)


def brick(d, k):
    d.rectangle((0, 0, T * k, T * k), fill=(205, 205, 205, 255))
    for r in range(4):
        for c in range(-1, 3):
            x, y = c * 66 + (33 if r % 2 else 0), r * 33
            d.rectangle(((x + 2) * k, (y + 2) * k, (x + 64) * k, (y + 31) * k), fill=(236, 236, 236, 255) if (r + c) % 3 else (255, 255, 255, 255))
save("wall_brick", canvas(T, T, brick, 2))
save("tree", tile(183))
save("tree_big", join([[181, 182], [208, 209]]))
save("tree2", hue(tile(186), 225))
save("tree2_big", hue(join([[184, 185], [211, 212]]), 225))
save("column", tile(358))
save("vent", tile(367))
save("bench", trim(join([[467, 467]])).resize((T * 2 - 24, 62), Image.LANCZOS))
hbed = join([[48], [102]])
g = np.asarray(hbed).astype(float)
grey = g[..., :3].mean(-1, keepdims=True)
g[..., :3] = np.clip(grey * 0.55 + np.array([120, 160, 165]) * 0.75, 0, 255)
save("ward_bed", Image.fromarray(g.astype(np.uint8)))


def car(body, dark):
    def f(d, k):
        r = lambda x0, y0, x1, y1, q, c: d.rounded_rectangle((x0 * k, y0 * k, x1 * k, y1 * k), q * k, fill=c + (255,))
        for x in (10, 106):
            for y in (38, 190):
                r(x, y, x + 16, y + 44, 5, (18, 14, 30))
        r(14, 6, 118, 258, 30, dark)
        r(18, 10, 114, 254, 27, body)
        r(26, 74, 106, 116, 10, (40, 52, 92))
        r(30, 78, 102, 108, 8, (120, 210, 255))
        r(26, 196, 106, 226, 9, (40, 52, 92))
        r(30, 112, 102, 200, 12, dark)
        r(33, 115, 99, 197, 10, body)
        r(24, 14, 46, 24, 4, (255, 244, 190))
        r(86, 14, 108, 24, 4, (255, 244, 190))
        r(24, 242, 46, 250, 4, (255, 50, 80))
        r(86, 242, 108, 250, 4, (255, 50, 80))
    return canvas(T, T * 2, f, 2)

for i, (b, k) in enumerate([((255, 64, 150), (150, 20, 90)), ((40, 205, 235), (12, 110, 150)), ((255, 205, 60), (170, 115, 20)), ((240, 240, 255), (120, 120, 160))]):
    im = car(b, k)
    save(f"car_{i}", im)
    save(f"carh_{i}", im.rotate(-90, expand=True))


def container(body, dark):
    def f(d, k):
        d.rounded_rectangle((3 * k, 3 * k, 129 * k, 393 * k), 6 * k, fill=dark + (255,))
        d.rectangle((9 * k, 9 * k, 123 * k, 387 * k), fill=body + (255,))
        for y in range(18, 384, 18):
            d.rectangle((14 * k, y * k, 118 * k, (y + 6) * k), fill=dark + (255,))
    return canvas(T, T * 3, f, 2)

for i, (b, k) in enumerate([((255, 92, 92), (165, 40, 60)), ((60, 150, 255), (24, 80, 170)), ((255, 170, 60), (180, 100, 24))]):
    im = container(b, k)
    save(f"box_{i}", im)
    save(f"boxh_{i}", im.rotate(90, expand=True))


def train(d, k):
    r = lambda x0, y0, x1, y1, q, c: d.rounded_rectangle((x0 * k, y0 * k, x1 * k, y1 * k), q * k, fill=c + (255,))
    r(8, 4, 256, 656, 26, (60, 66, 110))
    r(14, 10, 250, 650, 22, (205, 214, 240))
    r(14, 60, 40, 600, 4, (255, 60, 150))
    r(224, 60, 250, 600, 4, (255, 60, 150))
    for y in range(80, 600, 130):
        r(70, y, 194, y + 80, 12, (150, 162, 205))
        r(84, y + 14, 180, y + 66, 8, (110, 120, 170))
    r(50, 18, 214, 44, 8, (110, 220, 255))
    r(50, 616, 214, 642, 8, (110, 220, 255))
save("train", canvas(T * 2, T * 5, train, 2))


def cooler(d, k):
    r = lambda x0, y0, x1, y1, q, c: d.rounded_rectangle((x0 * k, y0 * k, x1 * k, y1 * k), q * k, fill=c + (255,))
    r(10, 10, 254, 254, 14, (70, 78, 120))
    r(18, 18, 246, 246, 10, (190, 200, 228))
    d.ellipse((44 * k, 44 * k, 220 * k, 220 * k), fill=(60, 66, 105, 255))
    for i in range(6):
        a = i * math.pi / 3
        d.pieslice((56 * k, 56 * k, 208 * k, 208 * k), math.degrees(a), math.degrees(a) + 32, fill=(140, 152, 200, 255))
    d.ellipse((114 * k, 114 * k, 150 * k, 150 * k), fill=(230, 236, 255, 255))
save("cooler", canvas(T * 2, T * 2, cooler, 2))
save("lamp", canvas(T, T, lambda d, k: (d.ellipse((42 * k, 42 * k, 90 * k, 90 * k), fill=(40, 34, 70, 255)),
     d.ellipse((50 * k, 50 * k, 82 * k, 82 * k), fill=(255, 244, 200, 255)))))
save("barrel", canvas(T, T, lambda d, k: (d.ellipse((20 * k, 20 * k, 112 * k, 112 * k), fill=(120, 16, 40, 255)),
     d.ellipse((26 * k, 26 * k, 106 * k, 106 * k), fill=(255, 62, 70, 255)), d.ellipse((38 * k, 38 * k, 94 * k, 94 * k), outline=(150, 20, 45, 255), width=5 * k),
     d.polygon([(66 * k, 46 * k), (88 * k, 84 * k), (44 * k, 84 * k)], fill=(255, 220, 60, 255)))))
save("shield", canvas(30, 120, lambda d, k: (d.rounded_rectangle((2 * k, 2 * k, 28 * k, 118 * k), 12 * k, fill=(20, 8, 40, 255)),
     d.rounded_rectangle((7 * k, 7 * k, 23 * k, 113 * k), 8 * k, fill=(120, 225, 255, 255)), d.rectangle((7 * k, 54 * k, 23 * k, 66 * k), fill=(255, 255, 255, 255)))))
save("exit", canvas(264, 264, lambda d, k: (d.rounded_rectangle((8 * k, 8 * k, 256 * k, 256 * k), 26 * k, fill=(235, 235, 245, 255)),
     d.rounded_rectangle((24 * k, 24 * k, 240 * k, 240 * k), 18 * k, fill=(150, 150, 175, 255)),
     [d.polygon([(x * k, y * k) for x, y in [(132, o), (210, o + 66), (210, o + 96), (132, o + 34), (54, o + 96), (54, o + 66)]], fill=(255, 255, 255, 255)) for o in (50, 108)]), 2))


def stairs(d, k):
    n = 8
    for i in range(n):
        c = 70 + i * 24
        d.rectangle((0, (264 - (i + 1) * 33) * k, 264 * k, (264 - i * 33) * k), fill=(c, c, min(255, c + 20), 255))
        d.rectangle((0, (264 - (i + 1) * 33) * k, 264 * k, (264 - (i + 1) * 33 + 5) * k), fill=(255, 255, 255, 255))
    for x in (0, 250):
        d.rectangle((x * k, 0, (x + 14) * k, 264 * k), fill=(40, 34, 80, 255))
save("stairs", canvas(264, 264, stairs, 2))

leaf = trim(tile(469)).resize((T, 34), Image.LANCZOS)
save("door", leaf)
save("glass", trim(tile(436)).resize((T, 26), Image.LANCZOS))

# Світло й тіні
g = np.linspace(1, 0, 84)[:, None] ** 1.6
save("shade_top", white(np.repeat(g, T, 1)))
g = np.linspace(1, 0, 42)[None, :] ** 1.6
save("shade_side", white(np.repeat(g, T, 0)))
yy, xx = np.mgrid[-1:1:192j, -1:1:192j]
save("soft", white(np.clip(1 - np.hypot(xx, yy), 0, 1) ** 1.7))
box = Image.new("L", (160, 160), 0)
ImageDraw.Draw(box).rounded_rectangle((26, 26, 134, 134), 16, fill=255)
save("soft_box", white(np.asarray(box.filter(ImageFilter.GaussianBlur(9))) / 255))
v = np.abs(np.linspace(-1, 1, 42))[:, None]
save("neon", white(np.repeat(np.maximum(np.exp(-(v / 0.09) ** 2), 0.42 * np.exp(-(v / 0.42) ** 2) * (1 - v)), T, 1)))
save("pixel", Image.new("RGBA", (12, 12), (255, 255, 255, 255)))
save("dot", canvas(36, 36, lambda d, k: d.ellipse((k, k, 35 * k, 35 * k), fill="white")))
save("ring", canvas(192, 192, lambda d, k: d.ellipse((4 * k, 4 * k, 188 * k, 188 * k), outline="white", width=9 * k)))
save("chevron", canvas(90, 90, lambda d, k: d.polygon([(x * k, y * k) for x, y in
     [(18, 8), (44, 8), (80, 45), (44, 82), (18, 82), (54, 45)]], fill="white")))
save("star", canvas(42, 42, lambda d, k: d.polygon([((21 + math.cos(i * math.pi / 5 - math.pi / 2) * (20 if i % 2 == 0 else 9)) * k,
     (21 + math.sin(i * math.pi / 5 - math.pi / 2) * (20 if i % 2 == 0 else 9)) * k) for i in range(10)], fill="white")))

# Зброя, сліди, уламки
save("bullet", canvas(48, 15, lambda d, k: d.rounded_rectangle((0, 2 * k, 47 * k, 13 * k), 6 * k, fill="white")))
save("shell", canvas(21, 11, lambda d, k: (d.rounded_rectangle((0, 0, 20 * k, 10 * k), 2 * k, fill=(255, 205, 80, 255)),
     d.rectangle((0, 0, 5 * k, 10 * k), fill=(190, 130, 30, 255)))))
save("round", canvas(26, 62, lambda d, k: (d.rounded_rectangle((2 * k, 0, 24 * k, 44 * k), 11 * k, fill=(255, 140, 70, 255)),
     d.rectangle((2 * k, 24 * k, 24 * k, 60 * k), fill=(255, 214, 84, 255)), d.rectangle((0, 54 * k, 26 * k, 61 * k), fill=(214, 156, 40, 255)))))
save("bat", canvas(108, 22, lambda d, k: (d.polygon([(0, 7 * k), (0, 15 * k), (60 * k, 20 * k), (98 * k, 21 * k), (107 * k, 16 * k),
     (107 * k, 6 * k), (98 * k, 1 * k), (60 * k, 2 * k)], fill=(58, 30, 20, 255)),
     d.polygon([(4 * k, 9 * k), (4 * k, 13 * k), (60 * k, 17 * k), (97 * k, 18 * k), (103 * k, 14 * k), (103 * k, 8 * k), (97 * k, 4 * k),
     (60 * k, 5 * k)], fill=(255, 190, 110, 255)), d.rectangle((0, 7 * k, 24 * k, 15 * k), fill=(255, 60, 120, 255)))))
save("shard_wood", trim(tile(265)).resize((66, 60), Image.LANCZOS))
save("shard_wood2", trim(tile(266)).resize((48, 42), Image.LANCZOS))
save("shard_glass", trim(tile(264)).resize((48, 48), Image.LANCZOS))
save("shard_glass2", trim(tile(291)).resize((26, 28), Image.LANCZOS))


def splat(size, drops, spread, core):
    k = 3
    im = Image.new("L", (size * k, size * k), 0)
    d = ImageDraw.Draw(im)
    c = size * k / 2
    for i in range(drops + 9):
        a = random.uniform(0, 2 * math.pi)
        far = 0 if i < 9 else random.uniform(0.45, spread)
        r = (core * random.uniform(0.6, 1) if i < 9 else random.uniform(0.02, 0.075)) * size * k
        q = random.uniform(0, core * 0.7) if i < 9 else far
        x, y = c + math.cos(a) * q * size * k / 2, c + math.sin(a) * q * size * k / 2
        d.ellipse((x - r, y - r, x + r, y + r), fill=255)
    a = np.asarray(im.resize((size, size), Image.LANCZOS)) / 255
    return white(a)

for i in range(4):
    save(f"blood_{i}", splat(150, 16, 0.92, 0.17))
save("pool", splat(210, 8, 0.85, 0.27))


# Персонажі: тіло в центрі кадру, контур для читабельності
def person(row, col, outline, cloth=None, width=5):
    cx, cy = 110 + col * 240, 125 + row * 240
    cut = people.crop((cx - 84, cy - 100, cx + 166, cy + 100))
    im = Image.new("RGBA", (332, 200))
    im.paste(cut, (82, 0))
    a = np.asarray(im).astype(float)
    a[..., 3] = np.where(a[..., 3] < 90, 0, a[..., 3])  # прибрати вбудовану тінь
    if cloth:
        rgb = a[..., :3]
        mx, mn = rgb.max(-1), rgb.min(-1)
        x = np.arange(332)[None, :]
        suit = (mx < 84) & (mx - mn < 10) & (x < 236)
        lum = np.clip(mx / 66, 0.45, 1.1)[..., None]
        a[..., :3] = np.where(suit[..., None], np.clip(np.array(cloth) * lum, 0, 255), rgb)
    im = Image.fromarray(a.clip(0, 255).astype(np.uint8))
    im = im.resize((round(332 * 0.62), round(200 * 0.62)), Image.LANCZOS)
    pad = Image.new("RGBA", (im.width + 16, im.height + 16))
    pad.paste(im, (8, 8))
    rim = pad.getchannel("A").filter(ImageFilter.MaxFilter(width * 2 - 1)).filter(ImageFilter.GaussianBlur(0.8))
    back = Image.new("RGBA", pad.size, outline + (0,))
    back.putalpha(rim)
    return Image.alpha_composite(back, pad)

DARK = (20, 8, 40)
hero = (255, 214, 40)
save("hero", person(8, 3, (255, 255, 255), hero))
save("hero_dead", person(8, 0, (90, 60, 20), hero))
for name, row, col, cloth in [("bat_man", 8, 1, (250, 246, 255)), ("gun_man", 8, 2, (58, 60, 98)), ("shot_man", 5, 5, None),
                             ("runner", 1, 1, None), ("guard", 7, 1, None), ("sniper", 6, 3, None)]:
    save(name, person(row, col, DARK, cloth))
    save(name + "_dead", person(row, 0, DARK, cloth))
save("boss", person(3, 5, (255, 210, 70), (225, 24, 84)))
save("boss_dead", person(3, 0, DARK, (225, 24, 84)))


# Неонові вивіски (для additive blend)
def sign(name, text, color, size=78):
    font = ImageFont.truetype("C:/Windows/Fonts/ariblk.ttf", size)
    l, t, r, b = font.getbbox(text, stroke_width=3)
    w, h = r - l + 80, b - t + 80
    line = Image.new("L", (w, h), 0)
    ImageDraw.Draw(line).text((40 - l, 40 - t), text, font=font, fill=0, stroke_width=4, stroke_fill=255)
    inner = Image.new("L", (w, h), 0)
    ImageDraw.Draw(inner).text((40 - l, 40 - t), text, font=font, fill=255)
    tube = ImageChops.subtract(line, inner.filter(ImageFilter.MinFilter(3)))
    f = lambda r: np.asarray(tube.filter(ImageFilter.GaussianBlur(r))).astype(float) / 255
    glow = np.clip(f(3) * 1.3 + f(10) * 1.7 + f(20) * 1.2, 0, 1)[..., None]
    core = (np.asarray(tube).astype(float) / 255)[..., None]
    rgb = np.clip(np.array(color) * (1 - core * 0.65) + 255 * core * 0.65, 0, 255)
    save(name, Image.fromarray(np.concatenate([rgb, np.clip(glow + core, 0, 1) * 255], -1).astype(np.uint8)))

PINK, CYAN, GOLD, LIME = (255, 50, 170), (40, 225, 255), (255, 205, 50), (120, 255, 120)
sign("sign_motel", "МОТЕЛЬ", PINK)
sign("sign_rooms", "КІМНАТИ", CYAN)
sign("sign_1986", "1986", GOLD)
sign("sign_office", "ОФІС", CYAN)
sign("sign_247", "24/7", LIME)
sign("sign_sale", "ПРОДАЖ", PINK)
sign("sign_club", "КЛУБ", PINK, 92)
sign("sign_disco", "ДИСКО", CYAN)
sign("sign_vip", "VIP", GOLD)
for name, text, color in [("bar", "БАР", PINK), ("taxi", "ТАКСІ", GOLD), ("coffee", "КАВА", CYAN), ("park", "ПАРК", LIME), ("cinema", "КІНО", PINK),
                          ("parking", "ПАРКІНГ", CYAN), ("stop", "СТОП", PINK), ("hospital", "ЛІКАРНЯ", CYAN), ("pharmacy", "АПТЕКА", LIME),
                          ("dock", "ДОК 7", GOLD), ("cargo", "ВАНТАЖ", CYAN), ("metro", "МЕТРО", PINK), ("track", "КОЛІЯ 2", GOLD),
                          ("sky", "ВЕЖА", CYAN), ("night", "НІЧ", PINK)]:
    sign("sign_" + name, text, color)
print(len(saved), "спрайтів")
