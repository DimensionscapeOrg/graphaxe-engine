"""Makes the sample's ship: models/ship.glb and its texture, models/ship.png.

    python tools/make_ship.py

Needs Pillow. The nose points along +Z and up is +Y, as glTF has it. What is made is the sample's own.
"""
import json
import math
import os
import random
import struct

from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SIZE = 1024
BIG = 2
random.seed(11)

# Where each part is painted, in pixels of the texture: left, top, right, bottom.
HULL = (0, 0, 512, 640)
WING_TOP = (512, 0, 1024, 384)
WING_UNDER = (512, 384, 1024, 640)
ENGINE = (0, 640, 384, 896)
GLASS = (384, 640, 640, 896)
FIN = (640, 640, 896, 896)
GLOW = (896, 640, 1024, 768)
DARK = (896, 768, 1024, 896)

PALE = (196, 206, 216)
GREY = (120, 134, 150)
STEEL = (72, 84, 100)
ORANGE = (232, 118, 40)
TEAL = (46, 150, 168)


def lerp(a, b, t):
    return a + (b - a) * t


def shade(color, amount):
    return tuple(max(0, min(255, int(c * amount))) for c in color)


class Mesh:
    def __init__(self):
        self.positions = []
        self.uvs = []
        self.triangles = []

    def vertex(self, position, uv):
        self.positions.append(position)
        self.uvs.append(uv)
        return len(self.positions) - 1

    def quad(self, a, b, c, d):
        self.triangles.append((a, b, c))
        self.triangles.append((a, c, d))

    def grid(self, rows, close=False):
        """Joins rows of vertex numbers with quads."""
        for i in range(len(rows) - 1):
            for j in range(len(rows[i]) - 1):
                a, b, c, d = rows[i][j], rows[i][j + 1], rows[i + 1][j + 1], rows[i + 1][j]
                self.quad(a, b, c, d)

    def normals(self, crease=52.0):
        """A normal for each corner: smooth across gentle bends, sharp across edges. Returns the split vertices."""
        faces = []
        around = {}
        for index, (a, b, c) in enumerate(self.triangles):
            p, q, r = self.positions[a], self.positions[b], self.positions[c]
            u = [q[i] - p[i] for i in range(3)]
            v = [r[i] - p[i] for i in range(3)]
            n = (u[1] * v[2] - u[2] * v[1], u[2] * v[0] - u[0] * v[2], u[0] * v[1] - u[1] * v[0])
            faces.append(n)
            for corner in (p, q, r):
                around.setdefault(tuple(round(x, 5) for x in corner), []).append(index)

        limit = math.cos(math.radians(crease))
        out = {}
        positions, normals, uvs, indices = [], [], [], []
        for index, triangle in enumerate(self.triangles):
            n = faces[index]
            size = math.sqrt(sum(x * x for x in n))
            if size < 1e-12:
                continue
            for corner in triangle:
                p = self.positions[corner]
                total = [0.0, 0.0, 0.0]
                for other in around[tuple(round(x, 5) for x in p)]:
                    m = faces[other]
                    length = math.sqrt(sum(x * x for x in m))
                    if length < 1e-12:
                        continue
                    if sum(n[i] * m[i] for i in range(3)) / (size * length) >= limit:
                        for i in range(3):
                            total[i] += m[i]
                length = math.sqrt(sum(x * x for x in total)) or 1.0
                normal = tuple(round(x / length, 4) for x in total)
                key = (corner, normal)
                if key not in out:
                    out[key] = len(positions)
                    positions.append(p)
                    normals.append(normal)
                    uvs.append(self.uvs[corner])
                indices.append(out[key])
        return positions, normals, uvs, indices


def place(area, u, v):
    """A point of a part's own picture, 0 to 1 each way, as a texture coordinate, kept off its edges."""
    left, top, right, bottom = area
    inset = 3.0
    return (lerp(left + inset, right - inset, u) / SIZE, lerp(top + inset, bottom - inset, v) / SIZE)


def ring(around, half_width, above, below, power):
    """A rounded box, from the middle of the belly, up the right side and back down the left."""
    points = []
    for i in range(around + 1):
        angle = -math.pi / 2 + 2 * math.pi * i / around
        c, s = math.cos(angle), math.sin(angle)
        x = math.copysign(abs(c) ** (2 / power), c) * half_width
        y = math.copysign(abs(s) ** (2 / power), s) * (above if s > 0 else below)
        points.append((x, y))
    return points


def hull(mesh):
    # z, half width, above, below, how square, how high the middle is
    sections = [
        (0.95, 0.004, 0.004, 0.004, 2.0, -0.030), (0.93, 0.022, 0.014, 0.012, 2.0, -0.029),
        (0.86, 0.048, 0.028, 0.022, 2.1, -0.026), (0.74, 0.074, 0.044, 0.034, 2.3, -0.021),
        (0.58, 0.098, 0.062, 0.046, 2.5, -0.015), (0.40, 0.120, 0.078, 0.058, 2.7, -0.009),
        (0.20, 0.142, 0.090, 0.068, 2.9, -0.004), (0.00, 0.160, 0.098, 0.076, 3.0, 0.000),
        (-0.20, 0.172, 0.102, 0.082, 3.1, 0.000), (-0.42, 0.174, 0.100, 0.084, 3.2, 0.000),
        (-0.62, 0.162, 0.090, 0.078, 3.2, 0.000), (-0.78, 0.140, 0.076, 0.066, 3.1, 0.002),
        (-0.86, 0.118, 0.062, 0.054, 3.0, 0.004),
    ]
    around = 32
    rows = []
    for z, width, above, below, power, middle in sections:
        v = (0.95 - z) / (0.95 + 0.86)
        rows.append([mesh.vertex((x, y + middle, z), place(HULL, i / around, v))
            for i, (x, y) in enumerate(ring(around, width, above, below, power))])
    mesh.grid([list(reversed(row)) for row in rows])
    cap(mesh, sections[-1][0], ring(around, sections[-1][1], sections[-1][2], sections[-1][3], sections[-1][4]), 0.0, sections[-1][5], DARK)


def cap(mesh, z, points, x, y, area, facing=-1):
    middle = mesh.vertex((x, y, z), place(area, 0.5, 0.5))
    reach = max(max(abs(a), abs(b)) for a, b in points)
    row = [mesh.vertex((x + a, y + b, z), place(area, 0.5 + a / reach * 0.48, 0.5 - b / reach * 0.48)) for a, b in points]
    for i in range(len(row) - 1):
        mesh.triangles.append((middle, row[i + 1], row[i]) if facing < 0 else (middle, row[i], row[i + 1]))


def canopy(mesh):
    rows = []
    along, across = 12, 14
    for i in range(along + 1):
        t = i / along
        z = lerp(0.60, 0.10, t)
        swell = math.sin(math.pi * min(1.0, t * 0.92 + 0.04)) ** 0.62
        width, height, base = 0.066 * swell, 0.078 * swell, lerp(0.036, 0.080, t)
        rows.append([mesh.vertex((-math.cos(math.pi * j / across) * width, base + math.sin(math.pi * j / across) * height, z),
            place(GLASS, j / across, t)) for j in range(across + 1)])
    mesh.grid(rows)


def slab(mesh, stations, side, top_area, under_area, picture):
    """A wing or fin through its stations: (origin, front z, back z, thickness), and the way it is thick."""
    # How far along, and how thick there, for a thin wing section.
    profile = [(0.0, 0.0), (0.03, 0.42), (0.12, 0.80), (0.32, 1.0), (0.60, 0.78), (0.86, 0.34), (1.0, 0.06)]
    for sign, area in ((1, top_area), (-1, under_area)):
        rows = []
        for origin, front, back, thickness, normal in stations:
            row = []
            for t, fat in profile:
                z = lerp(front, back, t)
                p = tuple(origin[i] + normal[i] * sign * fat * thickness / 2 for i in range(3))
                p = (p[0] * side, p[1], z)
                row.append(mesh.vertex(p, place(area, *picture(origin, z))))
            rows.append(row)
        outward = (sign > 0) != (side > 0)
        mesh.grid(rows if outward else [list(reversed(row)) for row in rows])
    # The tip, closed.
    origin, front, back, thickness, normal = stations[-1]
    upper, lower = [], []
    for t, fat in profile:
        z = lerp(front, back, t)
        for sign, into in ((1, upper), (-1, lower)):
            p = tuple(origin[i] + normal[i] * sign * fat * thickness / 2 for i in range(3))
            into.append(mesh.vertex((p[0] * side, p[1], z), place(DARK, t, 0.5)))
    mesh.grid([lower, upper] if side > 0 else [upper, lower])


def wings(mesh):
    def picture(origin, z):
        return (max(0.0, min(1.0, (origin[0] - 0.10) / 0.72)), max(0.0, min(1.0, (0.42 - z) / 1.14)))

    def lean(degrees):
        angle = math.radians(degrees)
        return (-math.sin(angle), math.cos(angle), 0.0)

    for side in (1, -1):
        slab(mesh, [
            ((0.10, -0.004, 0), 0.42, -0.66, 0.060, lean(-4)), ((0.20, -0.010, 0), 0.30, -0.66, 0.056, lean(-4)),
            ((0.34, -0.020, 0), 0.08, -0.66, 0.048, lean(-4)), ((0.52, -0.034, 0), -0.13, -0.68, 0.036, lean(-4)),
            ((0.68, -0.046, 0), -0.31, -0.70, 0.026, lean(-4)), ((0.79, -0.054, 0), -0.43, -0.71, 0.016, lean(-4)),
        ], side, WING_TOP, WING_UNDER, picture)

        def upright(origin, z):
            return (max(0.0, min(1.0, (origin[1] + 0.06) / 0.30)), max(0.0, min(1.0, (-0.34 - z) / 0.56)))

        # A small fin at the wing's tip, and a tail fin that leans out.
        slab(mesh, [((0.782, -0.090, 0), -0.52, -0.72, 0.014, (-1.0, 0.0, 0.0)), ((0.790, -0.050, 0), -0.42, -0.74, 0.020, (-1.0, 0.0, 0.0)),
            ((0.806, 0.055, 0), -0.62, -0.82, 0.010, (-1.0, 0.0, 0.0))], side, FIN, FIN, upright)
        slab(mesh, [((0.128, 0.050, 0), -0.36, -0.80, 0.030, lean(66)), ((0.166, 0.120, 0), -0.52, -0.84, 0.024, lean(66)),
            ((0.206, 0.205, 0), -0.70, -0.90, 0.012, lean(66))], side, FIN, FIN, upright)


def tube(mesh, x, y, stations, area, around=20):
    rows = []
    first, last = stations[0][0], stations[-1][0]
    for z, radius in stations:
        rows.append([mesh.vertex((x + math.cos(2 * math.pi * i / around) * radius, y + math.sin(2 * math.pi * i / around) * radius, z),
            place(area, i / around, (first - z) / (first - last) if first != last else 0.0)) for i in range(around + 1)])
    mesh.grid([list(reversed(row)) for row in rows])


def disc(mesh, x, y, z, radius, area, facing, around=20):
    cap(mesh, z, [(math.cos(2 * math.pi * i / around) * radius, math.sin(2 * math.pi * i / around) * radius) for i in range(around + 1)], x, y, area, facing)


def engines(mesh):
    for side in (1, -1):
        x, y = 0.262 * side, 0.004
        tube(mesh, x, y, [(0.10, 0.052), (0.075, 0.064), (0.00, 0.074), (-0.25, 0.080), (-0.52, 0.078), (-0.70, 0.070), (-0.80, 0.060),
            (-0.90, 0.066), (-0.93, 0.066)], ENGINE)
        # The intake, a step in from its lip, and the nozzle with its glow inside.
        tube(mesh, x, y, [(0.02, 0.040), (0.10, 0.052)][::-1], DARK)
        disc(mesh, x, y, 0.095, 0.051, DARK, 1)
        disc(mesh, x, y, -0.925, 0.065, GLOW, -1)
        # Guns under the wings.
        tube(mesh, 0.470 * side, -0.062, [(0.22, 0.007), (0.215, 0.010), (0.12, 0.010), (0.115, 0.017), (-0.16, 0.019), (-0.30, 0.008)], ENGINE, 12)
        disc(mesh, 0.470 * side, -0.062, 0.22, 0.007, DARK, 1, 12)
    disc(mesh, 0.0, 0.006, -0.862, 0.040, GLOW, -1)


def panels(draw, area, color, columns, rows, spread=0.07):
    left, top, right, bottom = [v * BIG for v in area]
    draw.rectangle((left, top, right, bottom), fill=color)
    y = top
    while y < bottom:
        tall = (bottom - top) / rows * random.uniform(0.6, 1.4)
        x = left
        while x < right:
            wide = (right - left) / columns * random.uniform(0.6, 1.5)
            tone = shade(color, random.uniform(1 - spread, 1 + spread))
            draw.rectangle((x, y, min(right, x + wide), min(bottom, y + tall)), fill=tone, outline=shade(color, 0.66), width=BIG)
            for corner in ((x + 5 * BIG, y + 5 * BIG), (x + wide - 5 * BIG, y + 5 * BIG)):
                if corner[0] < right - 4 and corner[1] < bottom - 4 and tall > 14 * BIG:
                    draw.ellipse((corner[0] - BIG, corner[1] - BIG, corner[0] + BIG, corner[1] + BIG), fill=shade(color, 0.55))
            x += wide
        y += tall


def paint():
    image = Image.new("RGB", (SIZE * BIG, SIZE * BIG), STEEL)
    draw = ImageDraw.Draw(image)

    def box(area, u0, v0, u1, v1, color):
        left, top, right, bottom = area
        draw.rectangle([BIG * value for value in (lerp(left, right, u0), lerp(top, bottom, v0), lerp(left, right, u1), lerp(top, bottom, v1))], fill=color)

    def shape(area, points, color):
        left, top, right, bottom = area
        draw.polygon([(BIG * lerp(left, right, u), BIG * lerp(top, bottom, v)) for u, v in points], fill=color)

    # The hull: its belly at both edges of the picture and its back in the middle, the nose at the top.
    panels(draw, HULL, PALE, 9, 13)
    box(HULL, 0.0, 0.0, 0.14, 1.0, GREY)
    box(HULL, 0.86, 0.0, 1.0, 1.0, GREY)
    box(HULL, 0.0, 0.0, 1.0, 0.075, ORANGE)
    box(HULL, 0.0, 0.085, 1.0, 0.095, STEEL)
    for u in (0.355, 0.605):
        box(HULL, u, 0.42, u + 0.04, 0.97, ORANGE)
    box(HULL, 0.455, 0.56, 0.545, 0.90, STEEL)
    for i in range(8):
        box(HULL, 0.465, 0.575 + i * 0.04, 0.535, 0.593 + i * 0.04, shade(STEEL, 0.6))
    for u in (0.23, 0.74):
        box(HULL, u, 0.30, u + 0.03, 0.72, TEAL)

    # The wings: the root at the left and the leading edge at the top.
    panels(draw, WING_TOP, PALE, 7, 8)
    shape(WING_TOP, [(0.62, 0.0), (0.78, 0.0), (0.78, 1.0), (0.62, 1.0)], ORANGE)
    shape(WING_TOP, [(0.81, 0.0), (0.84, 0.0), (0.84, 1.0), (0.81, 1.0)], ORANGE)
    box(WING_TOP, 0.05, 0.86, 1.0, 0.875, STEEL)
    for u in (0.40, 0.58):
        box(WING_TOP, u, 0.875, u + 0.008, 1.0, STEEL)
    shape(WING_TOP, [(0.30, 0.52), (0.50, 0.62), (0.50, 0.70), (0.30, 0.60)], TEAL)
    panels(draw, WING_UNDER, GREY, 7, 6)
    box(WING_UNDER, 0.70, 0.0, 0.74, 1.0, ORANGE)

    # An engine's length runs down the picture.
    panels(draw, ENGINE, GREY, 8, 6)
    box(ENGINE, 0.0, 0.0, 1.0, 0.07, ORANGE)
    box(ENGINE, 0.0, 0.60, 1.0, 0.64, STEEL)
    box(ENGINE, 0.0, 0.82, 1.0, 1.0, shade(STEEL, 0.62))
    for i in range(24):
        box(ENGINE, i / 24, 0.84, i / 24 + 0.012, 1.0, shade(STEEL, 0.9))

    left, top, right, bottom = [v * BIG for v in GLASS]
    for y in range(top, bottom):
        t = (y - top) / (bottom - top)
        draw.line((left, y, right, y), fill=(int(lerp(26, 14, t)), int(lerp(112, 44, t)), int(lerp(150, 74, t))))
    shape(GLASS, [(0.56, 0.10), (0.68, 0.10), (0.74, 0.80), (0.62, 0.80)], (120, 202, 224))
    for v in (0.0, 0.34, 0.66, 0.96):
        box(GLASS, 0.0, v, 1.0, v + 0.035, STEEL)
    box(GLASS, 0.0, 0.0, 0.06, 1.0, STEEL)
    box(GLASS, 0.94, 0.0, 1.0, 1.0, STEEL)

    panels(draw, FIN, PALE, 4, 5)
    box(FIN, 0.70, 0.0, 1.0, 1.0, ORANGE)
    box(FIN, 0.62, 0.0, 0.66, 1.0, STEEL)
    draw.rectangle([v * BIG for v in DARK], fill=(26, 31, 38))

    left, top, right, bottom = [v * BIG for v in GLOW]
    middle = ((left + right) / 2, (top + bottom) / 2)
    draw.rectangle((left, top, right, bottom), fill=(20, 70, 130))
    for i in range(40):
        t = i / 39
        reach = (right - left) / 2 * (1 - t)
        color = (int(lerp(24, 236, t ** 1.2)), int(lerp(96, 250, t ** 0.8)), int(lerp(190, 255, t ** 0.5)))
        draw.ellipse((middle[0] - reach, middle[1] - reach, middle[0] + reach, middle[1] + reach), fill=color)

    # Wear: faint soft marks over everything but the glow and the glass.
    marks = Image.new("L", image.size, 0)
    scratch = ImageDraw.Draw(marks)
    for _ in range(900):
        x, y = random.uniform(0, image.width), random.uniform(0, 640 * BIG)
        scratch.line((x, y, x + random.uniform(-6, 6), y + random.uniform(10, 70) * BIG), fill=random.randint(16, 60), width=random.randint(1, 3))
    image = Image.composite(Image.new("RGB", image.size, shade(STEEL, 0.7)), image, marks.filter(ImageFilter.GaussianBlur(2)))
    return image.resize((SIZE, SIZE), Image.LANCZOS)


def write(mesh, path):
    positions, normals, uvs, indices = mesh.normals()
    assert len(positions) < 65536
    parts = [
        b"".join(struct.pack("<3f", *p) for p in positions), b"".join(struct.pack("<3f", *n) for n in normals),
        b"".join(struct.pack("<2f", *t) for t in uvs), b"".join(struct.pack("<H", i) for i in indices),
    ]
    views, body = [], b""
    for index, part in enumerate(parts):
        views.append({"buffer": 0, "byteOffset": len(body), "byteLength": len(part), "target": 34963 if index == 3 else 34962})
        body += part + b"\0" * (-len(part) % 4)
    document = {
        "asset": {"version": "2.0", "generator": "make_ship.py"}, "scene": 0, "scenes": [{"nodes": [0]}],
        "nodes": [{"name": "ship", "mesh": 0}],
        "meshes": [{"name": "ship", "primitives": [{"attributes": {"POSITION": 0, "NORMAL": 1, "TEXCOORD_0": 2}, "indices": 3, "material": 0}]}],
        "materials": [{"name": "ship", "doubleSided": True, "pbrMetallicRoughness": {"baseColorTexture": {"index": 0}, "metallicFactor": 0, "roughnessFactor": 0.5}}],
        "textures": [{"source": 0, "sampler": 0}], "images": [{"uri": "ship.png"}], "samplers": [{"magFilter": 9729, "minFilter": 9987}],
        "accessors": [
            {"bufferView": 0, "componentType": 5126, "count": len(positions), "type": "VEC3",
                "min": [min(p[i] for p in positions) for i in range(3)], "max": [max(p[i] for p in positions) for i in range(3)]},
            {"bufferView": 1, "componentType": 5126, "count": len(normals), "type": "VEC3"},
            {"bufferView": 2, "componentType": 5126, "count": len(uvs), "type": "VEC2"},
            {"bufferView": 3, "componentType": 5123, "count": len(indices), "type": "SCALAR"},
        ],
        "bufferViews": views, "buffers": [{"byteLength": len(body)}],
    }
    text = json.dumps(document, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    with open(path, "wb") as out:
        out.write(struct.pack("<4sII", b"glTF", 2, 12 + 8 + len(text) + 8 + len(body)))
        out.write(struct.pack("<I4s", len(text), b"JSON") + text + struct.pack("<I4s", len(body), b"BIN\0") + body)
    print(f"{len(positions)} vertices, {len(indices) // 3} triangles")


if __name__ == "__main__":
    os.makedirs(os.path.join(HERE, "models"), exist_ok=True)
    ship = Mesh()
    hull(ship)
    canopy(ship)
    wings(ship)
    engines(ship)
    write(ship, os.path.join(HERE, "models", "ship.glb"))
    paint().save(os.path.join(HERE, "models", "ship.png"), optimize=True)
