"""Draws the sample's pictures: art/particles.png with its atlas, art/ground.png, and pex/embers_particle.png.

    python tools/make_art.py

Needs Pillow. Each is drawn four times its size and made smaller, for smooth edges. What is drawn is the sample's own.
"""
import math
import os
import random

from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BIG = 4
random.seed(5)


def blank(width, height):
    return Image.new("RGBA", (width * BIG, height * BIG), (255, 255, 255, 0))


def small(image):
    return image.resize((image.width // BIG, image.height // BIG), Image.LANCZOS)


def whole(image, alpha):
    """White everywhere, as solid as `alpha`, so soft edges don't darken."""
    out = Image.new("RGBA", image.size, (255, 255, 255, 0))
    out.putalpha(alpha)
    return out


def radial(size, falloff):
    image = Image.new("L", (size * BIG, size * BIG))
    half = size * BIG / 2
    pixels = image.load()
    for y in range(image.height):
        for x in range(image.width):
            far = min(1.0, math.hypot(x + 0.5 - half, y + 0.5 - half) / half)
            pixels[x, y] = int(255 * falloff(1.0 - far))
    return small(whole(image, image))


def streak(length, width, head):
    """A streak pointing right, solid at its head and gone by its tail."""
    image = Image.new("L", (length * BIG, width * BIG))
    pixels = image.load()
    for y in range(image.height):
        across = 1.0 - abs((y + 0.5) / image.height * 2 - 1)
        for x in range(image.width):
            along = (x + 0.5) / image.width
            tip = min(1.0, (1.0 - along) / head)
            pixels[x, y] = int(255 * min(1.0, along * 1.1) * tip * min(1.0, across * 1.6))
    return small(whole(image, image))


def flake(size):
    image = blank(size, size)
    draw = ImageDraw.Draw(image)
    half = size * BIG / 2
    for arm in range(6):
        angle = arm * math.pi / 3
        tip = (half + math.cos(angle) * half * 0.9, half + math.sin(angle) * half * 0.9)
        draw.line([(half, half), tip], fill=(255, 255, 255, 235), width=BIG)
        for side in (-0.6, 0.6):
            root = (half + math.cos(angle) * half * 0.5, half + math.sin(angle) * half * 0.5)
            draw.line([root, (root[0] + math.cos(angle + side) * half * 0.3, root[1] + math.sin(angle + side) * half * 0.3)],
                      fill=(255, 255, 255, 220), width=BIG)
    return small(image)


def leaf(size, turn):
    """A leaf pointing right, seen more or less edge on."""
    image = blank(size, size)
    draw = ImageDraw.Draw(image)
    half = size * BIG / 2
    points = []
    for step in range(33):
        along = step / 32
        points.append((along * 2 - 1, math.sin(along * math.pi) ** 0.8 * 0.48 * turn))
    outline = [(half + x * half * 0.95, half + y * half) for x, y in points] + [(half + x * half * 0.95, half - y * half) for x, y in reversed(points)]
    draw.polygon(outline, fill=(255, 255, 255, 255))
    draw.line([(half * 0.05, half), (half * 1.95, half)], fill=(170, 170, 170, 255), width=BIG)
    return small(image)


def ripple(width, height):
    image = blank(width, height)
    ImageDraw.Draw(image).ellipse([BIG, BIG, width * BIG - BIG, height * BIG - BIG], outline=(255, 255, 255, 255), width=BIG + 1)
    return small(image)


def smoke(size):
    image = Image.new("L", (size * BIG, size * BIG))
    draw = ImageDraw.Draw(image)
    half = size * BIG / 2
    for _ in range(14):
        angle, far = random.random() * math.tau, random.random() * half * 0.5
        reach = half * random.uniform(0.2, 0.42)
        x, y = half + math.cos(angle) * far, half + math.sin(angle) * far
        draw.ellipse([x - reach, y - reach, x + reach, y + reach], fill=random.randint(120, 220))
    image = image.filter(ImageFilter.GaussianBlur(size * BIG * 0.06))
    return small(whole(image, image))


def ring(size):
    image = Image.new("L", (size * BIG, size * BIG))
    ImageDraw.Draw(image).ellipse([size * BIG * 0.06, size * BIG * 0.06, size * BIG * 0.94, size * BIG * 0.94], outline=255, width=int(size * BIG * 0.05))
    image = image.filter(ImageFilter.GaussianBlur(BIG))
    return small(whole(image, image))


def pack(pictures, path):
    """Rows of pictures, tallest first, with two pixels between them."""
    width, gap = 256, 2
    x = y = gap
    row = 0
    places = []
    for name, picture in sorted(pictures.items(), key=lambda each: (-each[1].height, each[0])):
        if x + picture.width + gap > width:
            x, y, row = gap, y + row + gap, 0
        places.append((name, picture, x, y))
        x += picture.width + gap
        row = max(row, picture.height)
    page = Image.new("RGBA", (width, 128), (255, 255, 255, 0))
    lines = ['<?xml version="1.0" encoding="UTF-8"?>', '<TextureAtlas imagePath="%s.png">' % os.path.basename(path)]
    for name, picture, x, y in places:
        page.paste(picture, (x, y))
        lines.append('\t<SubTexture name="%s" x="%d" y="%d" width="%d" height="%d"/>' % (name, x, y, picture.width, picture.height))
    lines.append("</TextureAtlas>\n")
    page.save(path + ".png", optimize=True)
    with open(path + ".xml", "w", newline="\n") as file:
        file.write("\n".join(lines))


def ground(size):
    """Grass that meets itself at its edges."""
    image = Image.new("RGB", (size, size), (74, 104, 62))
    draw = ImageDraw.Draw(image)
    for _ in range(900):
        x, y, long = random.randrange(size), random.randrange(size), random.randint(2, 6)
        shade = random.randint(-16, 18)
        color = (74 + shade, 104 + shade, 62 + shade // 2)
        for dx in (-size, 0, size):
            for dy in (-size, 0, size):
                draw.line([(x + dx, y + dy), (x + dx + random.randint(-1, 1), y + dy - long)], fill=color)
    for _ in range(14):
        x, y, reach = random.randrange(size), random.randrange(size), random.randint(2, 5)
        for dx in (-size, 0, size):
            for dy in (-size, 0, size):
                draw.ellipse([x + dx - reach, y + dy - reach * 0.7, x + dx + reach, y + dy + reach * 0.7], fill=(112, 112, 104))
    return image


pictures = {
    "snow/dot": radial(8, lambda near: min(1.0, near * 1.8)),
    "snow/soft": radial(12, lambda near: near * near * (3 - 2 * near)),
    "snow/flake": flake(15),
    "sand/grain": radial(4, lambda near: min(1.0, near * 2.0)),
    "sand/streak": streak(14, 3, 0.3),
    "drop": streak(22, 3, 0.12).rotate(-90, expand=True),
    "ripple": ripple(22, 11),
    "spark": streak(26, 5, 0.2),
    "glow": radial(48, lambda near: near ** 2.2),
    "ring": ring(56),
    "smoke/0": smoke(40),
    "smoke/1": smoke(40),
    "smoke/2": smoke(40),
}
for index, turn in enumerate((1.0, 0.72, 0.3, 0.72)):
    pictures["leaf/%d" % index] = leaf(18, turn)
pack(pictures, os.path.join(HERE, "art", "particles"))
ground(256).save(os.path.join(HERE, "art", "ground.png"), optimize=True)
radial(32, lambda near: near ** 1.6).save(os.path.join(HERE, "pex", "embers_particle.png"), optimize=True)
