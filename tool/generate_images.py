#!/usr/bin/env python3
"""Generates the synthetic test images served by this repro.

Every image is produced here from arithmetic, for running fully offline. The
default images come from `download_images.py` instead. Run from the project root:

    python3 tool/generate_images.py

Writes web/images/img_000.png ... img_171.png (640x480 each), which the app
loads over HTTP from its own origin so the repro needs no network access and
no CORS configuration.
"""

import colorsys
import os
import struct
import zlib

COUNT = 172
WIDTH = 640
HEIGHT = 480
OUT_DIR = os.path.join(os.path.dirname(__file__), "..", "web", "images")


def png_chunk(tag: bytes, data: bytes) -> bytes:
    return (
        struct.pack(">I", len(data))
        + tag
        + data
        + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)
    )


def make_png(index: int) -> bytes:
    """A distinct diagonal gradient per index, plus a binary bar code of the
    index across the top, so a tester can tell tiles apart at a glance and can
    still recognise a tile that has gone solid black."""
    hue = (index * 47 % 360) / 360.0
    r0, g0, b0 = colorsys.hsv_to_rgb(hue, 0.85, 0.95)
    r1, g1, b1 = colorsys.hsv_to_rgb((hue + 0.18) % 1.0, 0.9, 0.35)

    rows = bytearray()
    for y in range(HEIGHT):
        rows.append(0)  # PNG filter type 0 (None) for this scanline.
        for x in range(WIDTH):
            # Top band: the index rendered as 8 binary blocks, so no font is needed.
            if y < 56:
                bit = 7 - min(7, x * 8 // WIDTH)
                on = (index >> bit) & 1
                v = 255 if on else 24
                rows.extend((v, v, v))
                continue
            t = (x / WIDTH + y / HEIGHT) / 2.0
            rows.append(int(255 * (r0 + (r1 - r0) * t)))
            rows.append(int(255 * (g0 + (g1 - g0) * t)))
            rows.append(int(255 * (b0 + (b1 - b0) * t)))

    ihdr = struct.pack(">IIBBBBB", WIDTH, HEIGHT, 8, 2, 0, 0, 0)  # 8-bit RGB
    return (
        b"\x89PNG\r\n\x1a\n"
        + png_chunk(b"IHDR", ihdr)
        + png_chunk(b"IDAT", zlib.compress(bytes(rows), 6))
        + png_chunk(b"IEND", b"")
    )


def main() -> None:
    out = os.path.abspath(OUT_DIR)
    os.makedirs(out, exist_ok=True)
    for i in range(COUNT):
        with open(os.path.join(out, f"img_{i:03d}.png"), "wb") as f:
            f.write(make_png(i))
    print(f"wrote {COUNT} images to {out}")


if __name__ == "__main__":
    main()
