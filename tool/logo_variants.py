"""Render three QuotaLens logo variants into one preview sheet.

Run from the repository root (needs Pillow + numpy):

    python tool/logo_variants.py            # writes build/logo-variants.png
"""

from __future__ import annotations

import math
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
SS = 4
SIZE = 512

BG_TOP = (34, 24, 18)
BG_BOTTOM = (10, 8, 7)
AMBER = (255, 176, 103)
CORAL = (255, 90, 53)
GOLD = (255, 209, 102)


def _gradient(size, c0, c1, vertical=True):
    t = np.linspace(0, 1, size, dtype=np.float32)
    c0 = np.array(c0, np.float32)
    c1 = np.array(c1, np.float32)
    line = c0[None, :] + (c1 - c0)[None, :] * t[:, None]
    if vertical:
        return np.repeat(line[:, None, :], size, axis=1)
    return np.repeat(line[None, :, :], size, axis=0)


def _squircle(size, margin, n=5.0):
    half = size / 2
    r = half - margin
    ax = (np.arange(size, dtype=np.float32) + 0.5 - half) / r
    x = np.abs(ax)[None, :]
    y = np.abs(ax)[:, None]
    d = (x**n + y**n) ** (1.0 / n)
    edge = 1.5 / r
    return Image.fromarray((np.clip((1.0 - d) / edge, 0, 1) * 255).astype(np.uint8), "L")


def _bg(size):
    bg = _gradient(size, BG_TOP, BG_BOTTOM)
    ys, xs = np.mgrid[0:size, 0:size].astype(np.float32)
    cx, cy = size * 0.30, size * 0.18
    dist = np.sqrt((xs - cx) ** 2 + (ys - cy) ** 2) / (size * 0.85)
    glow = np.clip(1.0 - dist, 0, 1) ** 2 * 38
    bg = np.clip(bg + glow[:, :, None] * np.array([1.0, 0.55, 0.35], np.float32), 0, 255)
    return Image.fromarray(bg.astype(np.uint8), "RGB").convert("RGBA")


def _ring(size, cx, cy, r, thickness, c0=AMBER, c1=CORAL):
    mask = Image.new("L", (size, size), 0)
    d = ImageDraw.Draw(mask)
    d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=255)
    d.ellipse((cx - r + thickness, cy - r + thickness, cx + r - thickness, cy + r - thickness), fill=0)
    img = Image.fromarray(np.clip(_gradient(size, c0, c1), 0, 255).astype(np.uint8), "RGB").convert("RGBA")
    img.putalpha(mask)
    return img


def variant_lens(size):
    """Clean lens: gradient ring + solid pupil + highlight (no blades)."""
    c = _bg(size)
    cx = cy = size / 2
    r = size * 0.36
    c = Image.alpha_composite(c, _ring(size, cx, cy, r, r * 0.20))
    # pupil
    pupil = Image.new("L", (size, size), 0)
    ImageDraw.Draw(pupil).ellipse((cx - r * 0.34, cy - r * 0.34, cx + r * 0.34, cy + r * 0.34), fill=255)
    p = Image.new("RGBA", (size, size), (18, 13, 10, 0))
    p.putalpha(pupil)
    c = Image.alpha_composite(c, p)
    # inner rim
    rim = Image.new("L", (size, size), 0)
    ImageDraw.Draw(rim).ellipse(
        (cx - r * 0.62, cy - r * 0.62, cx + r * 0.62, cy + r * 0.62), outline=120, width=max(2, int(size * 0.008))
    )
    rim = rim.filter(ImageFilter.GaussianBlur(size * 0.003))
    rl = Image.new("RGBA", (size, size), (255, 209, 102, 0))
    rl.putalpha(rim)
    c = Image.alpha_composite(c, rl)
    # highlight
    hl = Image.new("L", (size, size), 0)
    ImageDraw.Draw(hl).arc(
        (cx - r * 0.74, cy - r * 0.74, cx + r * 0.74, cy + r * 0.74),
        start=205,
        end=255,
        fill=200,
        width=max(3, int(size * 0.016)),
    )
    hl = hl.filter(ImageFilter.GaussianBlur(size * 0.004))
    wl = Image.new("RGBA", (size, size), (255, 255, 255, 0))
    wl.putalpha(hl)
    return Image.alpha_composite(c, wl)


def variant_q(size):
    """Q monogram: bold ring + tail, gradient."""
    c = _bg(size)
    cx, cy = size / 2, size * 0.47
    r = size * 0.27
    c = Image.alpha_composite(c, _ring(size, cx, cy, r, r * 0.30, GOLD, CORAL))
    # tail
    tail = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    d = ImageDraw.Draw(tail)
    d.line(
        (cx + r * 0.55, cy + r * 0.55, cx + r * 1.18, cy + r * 1.18),
        fill=CORAL + (255,),
        width=max(6, int(size * 0.055)),
    )
    c = Image.alpha_composite(c, tail)
    # pupil dot
    dot = Image.new("L", (size, size), 0)
    ImageDraw.Draw(dot).ellipse((cx - r * 0.16, cy - r * 0.16, cx + r * 0.16, cy + r * 0.16), fill=255)
    dl = Image.new("RGBA", (size, size), (255, 209, 102, 0))
    dl.putalpha(dot)
    return Image.alpha_composite(c, dl)


def variant_prism(size):
    """Prism: triangle splitting a beam into three colours."""
    c = _bg(size)
    cx, cy = size / 2, size * 0.52
    r = size * 0.30
    pts = [
        (cx, cy - r),
        (cx - r * 0.92, cy + r * 0.72),
        (cx + r * 0.92, cy + r * 0.72),
    ]
    # glass triangle
    tri = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    ImageDraw.Draw(tri).polygon(pts, fill=(255, 255, 255, 26), outline=AMBER + (230,), width=max(3, int(size * 0.010)))
    c = Image.alpha_composite(c, tri)
    # beam
    beam = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    bd = ImageDraw.Draw(beam)
    bd.line((cx - r * 1.35, cy - r * 0.10, cx - r * 0.10, cy + r * 0.05), fill=(255, 255, 255, 210), width=max(3, int(size * 0.012)))
    for i, col in enumerate([(255, 90, 53), (255, 176, 103), (255, 209, 102)]):
        y = cy + r * (0.05 + 0.16 * i)
        bd.line((cx + r * 0.10, cy + r * 0.05, cx + r * 1.30, y + r * 0.10), fill=col + (230,), width=max(3, int(size * 0.012)))
    c = Image.alpha_composite(c, beam)
    return c


def _finish(img, size, shape="squircle"):
    margin = size * 0.045
    if shape == "squircle":
        mask = _squircle(size, margin)
        inner = _squircle(size, margin + size * 0.004)
        rim = Image.fromarray(
            np.clip(np.asarray(mask, np.int16) - np.asarray(inner, np.int16), 0, 255).astype(np.uint8), "L"
        )
        rl = Image.new("RGBA", (size, size), (255, 255, 255, 0))
        rl.putalpha(rim.point(lambda v: int(v * 0.22)))
        img = Image.alpha_composite(img, rl)
        img.putalpha(mask)
    return img


def main():
    size = SIZE * SS
    variants = [("A · clean lens", variant_lens), ("B · Q monogram", variant_q), ("C · prism", variant_prism)]
    tiles = []
    for _, fn in variants:
        img = _finish(fn(size), size)
        tiles.append(img.resize((SIZE, SIZE), Image.LANCZOS))
    sheet = Image.new("RGB", (SIZE * 3 + 80, SIZE + 40), (24, 22, 20))
    for i, t in enumerate(tiles):
        sheet.paste(t, (20 + i * (SIZE + 20), 20), t)
    out = ROOT / "build" / "logo-variants.png"
    out.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(out)
    print(f"wrote {out}")


if __name__ == "__main__":
    main()
