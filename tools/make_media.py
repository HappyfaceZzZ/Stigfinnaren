"""
Builds the addon's own textures (TGA, power-of-two sizes, white so they can be tinted).

    python tools/make_media.py

Writes to !Stigfinnaren/media/ and also PNG copies to tests/render/media/ for the
offline renderer. No dependencies (writes TGA and PNG by hand).
"""
import math
import os
import struct
import zlib

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "!Stigfinnaren", "media")
PNG_OUT = os.path.join(ROOT, "tests", "render", "media")
SS = 4  # supersampling for smooth edges


def render(w, h, inside):
    """inside(x, y) -> (r, g, b, a) or None, x/y in pixel units (float)."""
    px = []
    for y in range(h):
        row = []
        for x in range(w):
            acc = [0.0, 0.0, 0.0, 0.0]
            for sy in range(SS):
                for sx in range(SS):
                    c = inside(x + (sx + 0.5) / SS, y + (sy + 0.5) / SS)
                    if c:
                        a = c[3] / 255.0
                        acc[0] += c[0] * a; acc[1] += c[1] * a; acc[2] += c[2] * a; acc[3] += a
            n = SS * SS
            a = acc[3] / n
            if a > 0:
                row.append((round(acc[0] / acc[3]), round(acc[1] / acc[3]), round(acc[2] / acc[3]), round(a * 255)))
            else:
                row.append((0, 0, 0, 0))
        px.append(row)
    return px


def write_tga(path, px):
    h, w = len(px), len(px[0])
    head = struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, w, h, 32, 0x28)  # top-left origin, 8 alpha bits
    data = bytearray()
    for row in px:
        for r, g, b, a in row:
            data += bytes((b, g, r, a))
    with open(path, "wb") as f:
        f.write(head + data)


def write_png(path, px):
    h, w = len(px), len(px[0])
    raw = b"".join(b"\x00" + b"".join(bytes(p) for p in row) for row in px)
    def chunk(t, d):
        return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xffffffff)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(png)


WHITE = (255, 255, 255, 255)


def stripes(x, y):
    # 45 degree stripes, 4 px on / 4 px off, repeats every 8 px -> tiles seamlessly at 32
    return WHITE if ((x + y) % 8) < 4 else (255, 255, 255, 90)


def pill(x, y, w=32, h=16, r=7.5):
    cx = min(max(x, r), w - r)
    cy = min(max(y, r), h - r)
    return WHITE if (x - cx) ** 2 + (y - cy) ** 2 <= r * r else None


def dot(x, y):
    return WHITE if (x - 8) ** 2 + (y - 8) ** 2 <= 6.5 ** 2 else None


def inside_poly(x, y, poly):
    n, c = len(poly), False
    j = n - 1
    for i in range(n):
        xi, yi = poly[i]; xj, yj = poly[j]
        if (yi > y) != (yj > y) and x < (xj - xi) * (y - yi) / (yj - yi) + xi:
            c = not c
        j = i
    return c


def arrow(x, y):
    # same shape as the mockup: point up, notch at the bottom; left half darker gold
    outer = [(32, 3), (56, 50), (32, 39), (8, 50)]
    inner = [(32, 8), (52, 46), (32, 36), (12, 46)]
    if not inside_poly(x, y, outer):
        return None
    if not inside_poly(x, y, inner):
        return (58, 42, 0, 255)          # dark outline
    return (224, 168, 0, 255) if x < 32 else (255, 209, 0, 255)


def main():
    os.makedirs(OUT, exist_ok=True)
    os.makedirs(PNG_OUT, exist_ok=True)
    items = {
        "stripes": render(32, 32, stripes),
        "pill": render(32, 16, pill),
        "dot": render(16, 16, dot),
        "arrow": render(64, 64, arrow),
    }
    for name, px in items.items():
        write_tga(os.path.join(OUT, name + ".tga"), px)
        write_png(os.path.join(PNG_OUT, name + ".png"), px)
        print("wrote", name)


if __name__ == "__main__":
    main()
