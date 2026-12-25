#!/usr/bin/env python3
"""Иконка Lumen для всех платформ из одного описания (рисунок ниже).

Запуск из корня репозитория: python3 tool/make_icons.py  (нужен Pillow).
Пишет готовые файлы для Windows (.ico 16–256), macOS, iOS и Android.
Рисунок: лист с тремя строками и песочная плашка под ним. Иконок две, в цветах тёмного и
светлого стиля приложения (STYLES ниже); приложение ставит ту, что подходит к выбранному.
Зимой поверх фона гирлянда и снег (WINTER ниже).
"""
import io
import json
import math
import random
import struct
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
SS = 4  # сглаживание: рисуем крупнее и уменьшаем



def rgb(text):
    return tuple(int(text[i:i + 2], 16) for i in (0, 2, 4))


# Цвета иконки по стилям приложения. Основная — тёмная: она же видна до первого запуска.
STYLES = {
    "dark": dict(
        TOP=rgb("303848"), BOTTOM=rgb("1C202B"), PAPER=rgb("F4F1EB"), LINE=rgb("B9BEC4"), ACCENT=rgb("C8AB8A"),
        FLAKE=rgb("F2EEE7"), BULBS=[rgb("E3C49F"), rgb("8D999F"), rgb("F4F1EB"), rgb("8D999F")],
        WIRE=rgb("5C6779"), DRIFT=(rgb("A8B2BC"), rgb("F4F1EB")), GLOW=130, EDGE=(255, 255, 255, 31)),
    "light": dict(
        TOP=rgb("F7F4EE"), BOTTOM=rgb("E4DDD1"), PAPER=rgb("202430"), LINE=rgb("8D999F"), ACCENT=rgb("B6997A"),
        FLAKE=rgb("8D999F"), BULBS=[rgb("C39A6B"), rgb("444E5E"), rgb("8D999F"), rgb("444E5E")],
        # На светлом фоне сияние лампочек выглядит пятнами.
        WIRE=rgb("8D999F"), DRIFT=(rgb("B9C0C5"), (255, 255, 255)), GLOW=0, EDGE=(32, 36, 48, 26)),
}


def use(style):
    globals().update(STYLES[style])


use("dark")

# Размер листа относительно плитки, как в Lumen_exemple (1.0). Владелец
# просил лист не увеличивать: крупнее должна быть сама плитка.
GLYPH_SCALE = 1.0

# Зимнее оформление (выбрал владелец 08.12.2026: «Гирлянда + снег»):
# гирлянда сверху, снегопад и сугроб снизу, сам лист не меняется.
# После праздников поставить False и запустить скрипт ещё раз.
WINTER = True


def gradient(size):
    g = Image.new("RGB", (1, size))
    for y in range(size):
        t = y / max(size - 1, 1)
        g.putpixel((0, y), tuple(round(a + (b - a) * t) for a, b in zip(TOP, BOTTOM)))
    return g.resize((size, size))


def draw_glyph(img, box, scale=GLYPH_SCALE, small=False):
    """Рисует лист и плашку в квадрате box=(x, y, side), координаты как в SVG 0–100."""
    bx, by, side = box
    d = ImageDraw.Draw(img)

    def p(x, y):  # 0–100 → пиксели, масштаб вокруг центра рисунка (50, 50.5)
        return (bx + (50 + (x - 50) * scale) * side / 100,
                by + (50.5 + (y - 50.5) * scale) * side / 100)

    def rrect(x, y, w, h, r, fill):
        x0, y0 = p(x, y)
        x1, y1 = p(x + w, y + h)
        d.rounded_rectangle((x0, y0, x1, y1), radius=r * scale * side / 100, fill=fill)

    rrect(29, 18, 42, 50, 6, PAPER)
    # В маленьких размерах (16–32 px) три тонкие строки сливаются в серое
    # пятно: две строки потолще читаются лучше.
    lines = [(31.5, 63), (43, 54)] if small else [(32, 63), (40, 63), (48, 54)]
    stroke = 5.5 if small else 3
    for y, x_end in lines:
        rrect(37 - stroke / 2, y - stroke / 2, x_end - 37 + stroke, stroke, stroke / 2, LINE)
    rrect(35, 74, 30, 9, 4.5, ACCENT)


def draw_winter(img, box, small=False):
    """Гирлянда, снег и сугроб в квадрате box=(x, y, side), координаты 0–100.

    Рисуется под листом. В маленьких размерах (до 32 px) снежинки
    превращаются в шум, поэтому там только гирлянда и сугроб.
    """
    bx, by, side = box

    def P(x, y):
        return bx + x * side / 100, by + y * side / 100

    def k(v):
        return v * side / 100

    def ellipse(d, x0, y0, x1, y1, fill):
        d.ellipse((*P(x0, y0), *P(x1, y1)), fill=fill)

    def layer():
        return Image.new("RGBA", img.size, (0, 0, 0, 0))

    # Снегопад: точки и несколько крупных снежинок, мимо листа и гирлянды.
    if not small:
        snow = layer()
        d = ImageDraw.Draw(snow)
        rnd = random.Random(5)
        avoid = [(26, 15, 74, 86), (-3, -3, 103, 20)]
        placed = 0
        while placed < 55:
            x, y = rnd.uniform(4, 96), rnd.uniform(4, 96)
            if any(a[0] < x < a[2] and a[1] < y < a[3] for a in avoid):
                continue
            r = rnd.choice([0.55, 0.7, 0.9, 1.1])
            ellipse(d, x - r, y - r, x + r, y + r, FLAKE + (rnd.randint(110, 230),))
            placed += 1
        for x, y, r, a in [(14, 30, 4.4, 200), (86, 40, 3.6, 170), (15, 72, 3.0, 150), (85, 76, 4.0, 180)]:
            w = max(1, round(k(0.75)))
            cx, cy = P(x, y)
            for i in range(6):
                ang = math.pi / 3 * i - math.pi / 2
                d.line((cx, cy, cx + math.cos(ang) * k(r), cy + math.sin(ang) * k(r)),
                       fill=FLAKE + (a,), width=w)
                for t, length in ((0.5, 0.32), (0.75, 0.2)):
                    sx, sy = cx + math.cos(ang) * k(r) * t, cy + math.sin(ang) * k(r) * t
                    for s in (-1, 1):
                        b = ang + s * math.pi / 4
                        d.line((sx, sy, sx + math.cos(b) * k(r * length), sy + math.sin(b) * k(r * length)),
                               fill=FLAKE + (a,), width=w)
        img.alpha_composite(snow)

    # Сугроб по низу: голубоватая тень и белый снег поверх.
    drift = layer()
    d = ImageDraw.Draw(drift)
    for col, dy in ((DRIFT[0] + (255,), -0.8), (DRIFT[1] + (255,), 0)):
        pts = [P(0, 101)]
        for i in range(41):
            t = i / 40
            h = 3.2 * math.sin(t * math.pi * 1.7 + 0.6) + 2.2 * math.sin(t * math.pi * 4.1 + 1)
            pts.append(P(t * 100, 93 - h + dy))
        pts.append(P(100, 101))
        d.polygon(pts, fill=col)
    img.alpha_composite(drift)

    # Гирлянда: провисающий провод и лампочки (тёплая, акцент, белая).
    def curve(t):
        return 4 + 92 * t, 6 + 8 * math.sin(math.pi * t)

    wire = layer()
    glow = layer()
    d, g = ImageDraw.Draw(wire), ImageDraw.Draw(glow)
    d.line([P(*curve(i / 60)) for i in range(61)], fill=WIRE + (255,),
           width=max(1, round(k(0.45))), joint="curve")
    for i in range(7):
        x, y = curve((i + 0.5) / 7)
        c = BULBS[i % len(BULBS)]
        ellipse(g, x - 5, y - 1.5, x + 5, y + 8, c + (GLOW,))
        d.rounded_rectangle((*P(x - 1, y - 0.3), *P(x + 1, y + 1.3)), radius=k(0.3), fill=(90, 90, 98, 255))
        ellipse(d, x - 2.1, y + 0.7, x + 2.1, y + 6, c + (255,))
        if not small:
            ellipse(d, x - 1.1, y + 1.6, x - 0.2, y + 3, (255, 255, 255, 200))
    img.alpha_composite(glow.filter(ImageFilter.GaussianBlur(k(1.6))))
    img.alpha_composite(wire)


def finish(big, size):
    return big.resize((size, size), Image.LANCZOS)


def full_square(size):
    """Квадрат без прозрачности: iOS (система сама скругляет углы)."""
    s = size * SS
    img = gradient(s).convert("RGBA")
    if WINTER:
        draw_winter(img, (0, 0, s), small=size <= 32)
    draw_glyph(img, (0, 0, s), small=size <= 32)
    return finish(img, size).convert("RGB")


def tile(size, inset, radius, shadow=False, border=False, scale=GLYPH_SCALE):
    """Скруглённая плитка на прозрачном фоне (Windows, macOS, старый Android).

    inset и radius — доли стороны иконки.
    """
    s = size * SS
    img = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    x0 = round(s * inset)
    side = s - 2 * x0
    r = side * radius
    mask = Image.new("L", (s, s), 0)
    ImageDraw.Draw(mask).rounded_rectangle((x0, x0, x0 + side - 1, x0 + side - 1), radius=r, fill=255)
    if shadow:  # тень как у иконок macOS
        sh = Image.new("RGBA", (s, s), (0, 0, 0, 0))
        sh.putalpha(mask.point(lambda v: v * 0.35))
        sh = sh.transform((s, s), Image.AFFINE, (1, 0, 0, 0, 1, -s * 0.01))
        sh = sh.filter(ImageFilter.GaussianBlur(s * 0.012))
        img.alpha_composite(sh)
    body = gradient(s).convert("RGBA")
    if WINTER:
        draw_winter(body, (x0, x0, side), small=size <= 32)
    draw_glyph(body, (x0, x0, side), scale=scale, small=size <= 32)
    if border:
        ImageDraw.Draw(body).rounded_rectangle(
            (x0 + SS, x0 + SS, x0 + side - 1 - SS, x0 + side - 1 - SS),
            radius=r - SS, outline=EDGE, width=max(1, s // 512))
    body.putalpha(mask)
    img.alpha_composite(body)
    return finish(img, size)


def png_bytes(im):
    buf = io.BytesIO()
    im.save(buf, "PNG", optimize=True)
    return buf.getvalue()


def write_ico(path, images):
    """ICO из нескольких PNG: каждый размер нарисован отдельно, без растяжения."""
    data = [png_bytes(im) for im in images]
    head = struct.pack("<HHH", 0, 1, len(images))
    offset = 6 + 16 * len(images)
    entries = b""
    for im, blob in zip(images, data):
        w = im.width if im.width < 256 else 0
        entries += struct.pack("<BBBBHHII", w, w, 0, 0, 1, 32, len(blob), offset)
        offset += len(blob)
    path.write_bytes(head + entries + b"".join(data))


def save(im, rel):
    path = ROOT / rel
    path.parent.mkdir(parents=True, exist_ok=True)
    im.save(path, "PNG", optimize=True)


def windows(name=""):
    # Плитка во весь квадрат без полей, как у других программ на панели задач
    # (GitHub, Терминал): иначе рядом с ними иконка кажется мельче.
    sizes = [16, 20, 24, 32, 40, 48, 64, 96, 128, 256]
    write_ico(ROOT / "windows/runner/resources" / f"app_icon{name}.ico",
              [tile(n, inset=0, radius=0.18, border=n >= 32) for n in sizes])


def macos():
    # Сетка Apple: плитка 824 из 1024 с тенью, так выглядят все иконки в доке.
    folder = "macos/Runner/Assets.xcassets/AppIcon.appiconset"
    for n in [16, 32, 64, 128, 256, 512, 1024]:
        save(tile(n, inset=100 / 1024, radius=185 / 824, shadow=n >= 64, border=n >= 128),
             f"{folder}/app_icon_{n}.png")


def ios(name=""):
    folder = ROOT / f"ios/Runner/Assets.xcassets/AppIcon{name}.appiconset"
    for item in json.loads((folder / "Contents.json").read_text())["images"]:
        pt = float(item["size"].split("x")[0])
        px = round(pt * int(item["scale"][0]))
        save(full_square(px), folder.relative_to(ROOT) / item["filename"])


def android(name=""):
    res = "android/app/src/main/res"
    # Адаптивная иконка (Android 8+): холст 108 dp, видно круг/квадрат 72 dp
    # в центре. Рисунок в безопасной зоне 66 dp, по размеру как на других
    # платформах относительно видимой части.
    for density, k in [("mdpi", 1), ("hdpi", 1.5), ("xhdpi", 2), ("xxhdpi", 3), ("xxxhdpi", 4)]:
        n = round(108 * k)
        visible = n * SS * 72 / 108
        off = (n * SS - visible) / 2
        bg = gradient(n * SS).convert("RGBA")
        if WINTER:  # украшения на фоне, в видимой части
            draw_winter(bg, (off, off, visible))
        save(finish(bg, n).convert("RGB"), f"{res}/drawable-{density}/ic_launcher{name}_background.png")
        fg = Image.new("RGBA", (n * SS, n * SS), (0, 0, 0, 0))
        draw_glyph(fg, (off, off, visible))
        save(finish(fg, n), f"{res}/drawable-{density}/ic_launcher{name}_foreground.png")
        # Старые Android (до 8): готовая плитка 48 dp.
        m = round(48 * k)
        save(tile(m, inset=1 / 48, radius=0.2), f"{res}/mipmap-{density}/ic_launcher{name}.png")


def sources():
    """Крупные PNG для дизайна и для экранов приложения."""
    save(full_square(1024), "assets/icon/icon-square.png")
    save(tile(1024, inset=100 / 1024, radius=185 / 824, shadow=True, border=True),
         "assets/icon/icon-rounded.png")


if __name__ == "__main__":
    windows()
    macos()
    ios()
    android()
    sources()
    use("light")
    windows("_light")
    ios("Light")
    android("_light")
    # Mac меняет иконку в доке картинкой, пока приложение открыто.
    save(tile(1024, inset=100 / 1024, radius=185 / 824, shadow=True, border=True),
         "macos/Runner/Assets.xcassets/DockIconLight.imageset/icon.png")
    print("Иконки обновлены.")
