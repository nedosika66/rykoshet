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
for name, row, col, cloth in [("bat_man", 8, 1, (250, 246, 255)), ("gun_man", 8, 2, (58, 60, 98)), ("shot_man", 5, 5, None)]:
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
print(len(saved), "спрайтів")
