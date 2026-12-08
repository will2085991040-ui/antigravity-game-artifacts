# /// script
# requires-python = ">=3.11"
# dependencies = ["pillow>=10.0.0", "numpy>=1.26.0"]
# ///
"""
Candy Bunny Tower (兔兔们的糖果屋) — Kawaii Procedural Illustration Factory.

Painterly 3x-supersampled hand-drawn storybook illustration engine combining:
  - Starbucks x Cinnamoroll warm cocoa-brown (#6D4C3D) organic crayon/ink outlines
  - Usagi Shima ultra-chubby marshmallow silhouettes, Gaussian strawberry blushes & star catchlights
  - Kamio Japan cold-press watercolor paper grain, edge pigment pooling & crisp #FFFDF7 die-cut sticker borders

STRICTLY preserves all 21 existing AI hero PNGs by default (--keep-ai).

Usage:
  uv run tools/kawaii_art_factory.py
  uv run tools/kawaii_art_factory.py --only bunnies --id caramel_pudding
  uv run tools/kawaii_art_factory.py --only floors --contact-sheet
"""
from __future__ import annotations

import argparse
import hashlib
import json
import math
import os
import sys
import time
from concurrent.futures import ProcessPoolExecutor, as_completed
from pathlib import Path
from typing import Any

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

if hasattr(sys.stdout, "reconfigure"):
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
if hasattr(sys.stderr, "reconfigure"):
    sys.stderr.reconfigure(encoding="utf-8", errors="replace")

SCRIPT_DIR = Path(__file__).resolve().parent
PROJECT_ROOT = SCRIPT_DIR.parent
DATA_DIR = PROJECT_ROOT / "data"
ART_DIR = PROJECT_ROOT / "assets" / "art"
CONTACT_SHEET_DEFAULT = Path(
    r"C:\Users\mine\.gemini\antigravity\brain\54e31417-27b6-497d-a777-46cab5e92abf\scratch\art_factory_contact_sheet.png"
)

# ==============================================================================
# 21 PROTECTED AI HERO PNGs — NEVER OVERWRITTEN UNLESS --force-overwrite-ai
# ==============================================================================
PROTECTED_AI_FILES: frozenset[str] = frozenset({
    "bunnies/lop_cinnamoroll.png",
    "bunnies/lop_cream.png",
    "bunnies/strawberry_cream.png",
    "events/cloud_balloon_bunny.png",
    "events/event_rain_dew_frog.png",
    "events/sugar_jar_fairy.png",
    "floors/floor_1.png",
    "furniture/arcade_candy_console.png",
    "helpers/helper_choco_mole.png",
    "pets/pet_mochi_duckling.png",
    "pets/pet_sugar_hedgehog.png",
    "rest/rest_cotton_tree.png",
    "rest/rest_hot_spring.png",
    "rest/rest_piano.png",
    "rest/rest_trampoline.png",
    "stations/ing_apple.png",
    "stations/master_chocolate.png",
    "stations/master_gummy.png",
    "stations/master_hard_candy.png",
    "tower/ground_garden.png",
    "tower/piggy_bank.png",
})

# ==============================================================================
# SIGNATURE STORYBOOK PALETTE & COLOR UTILITIES
# ==============================================================================
INK_HEX = "#6D4C3D"
INK_DARK_HEX = "#583A2C"
INK_SOFT_HEX = "#8A6655"
STICKER_WHITE = (255, 253, 247)
CREAM_HEX = "#FFF6E8"
CREAM_WARM = "#FFF0D8"
WOOD_LIGHT = "#D9A87A"
WOOD_MID = "#C48E5E"
WOOD_DARK = "#9E6C44"
BLUSH_PINK = "#F9A3BC"
STAR_GOLD = "#FFE28A"
STAR_DEEP = "#F5C259"
MINT_SOFT = "#DCECE5"
PINK_SOFT = "#F9B8CE"
LAVENDER_SOFT = "#D8C8F2"
SKY_SOFT = "#CBEAF8"


def hex_rgb(h: str, fallback: tuple[int, int, int] = (249, 184, 206)) -> tuple[int, int, int]:
    if not isinstance(h, str):
        return fallback
    s = h.strip().lstrip("#")
    if len(s) == 6:
        try:
            return (int(s[0:2], 16), int(s[2:4], 16), int(s[4:6], 16))
        except ValueError:
            return fallback
    return fallback


def mix_rgb(c1: tuple[int, int, int], c2: tuple[int, int, int], t: float) -> tuple[int, int, int]:
    t = max(0.0, min(1.0, t))
    return (
        int(round(c1[0] + (c2[0] - c1[0]) * t)),
        int(round(c1[1] + (c2[1] - c1[1]) * t)),
        int(round(c1[2] + (c2[2] - c1[2]) * t)),
    )


def lighten(c: tuple[int, int, int], t: float = 0.28) -> tuple[int, int, int]:
    return mix_rgb(c, (255, 252, 244), t)


def darken(c: tuple[int, int, int], t: float = 0.24) -> tuple[int, int, int]:
    # Warm storybook shade (never dead gray — leans subtly toward warm cocoa-plum)
    return mix_rgb(c, (112, 74, 62), t)


def saturate_warm(c: tuple[int, int, int], boost: float = 0.14) -> tuple[int, int, int]:
    avg = (c[0] + c[1] + c[2]) / 3.0
    r = max(0, min(255, int(c[0] + (c[0] - avg) * boost)))
    g = max(0, min(255, int(c[1] + (c[1] - avg) * boost)))
    b = max(0, min(255, int(c[2] + (c[2] - avg) * boost)))
    return (r, g, b)


def stable_seed(text: str) -> int:
    return int(hashlib.md5(text.encode("utf-8")).hexdigest()[:8], 16)


# ==============================================================================
# COLD-PRESS WATERCOLOR PAPER GRAIN CACHE (Precomputed Seamless NumPy Tile)
# ==============================================================================
_PAPER_TILE: np.ndarray | None = None


def get_paper_tile(size: int = 256) -> np.ndarray:
    global _PAPER_TILE
    if _PAPER_TILE is not None and _PAPER_TILE.shape[0] == size:
        return _PAPER_TILE
    rng = np.random.default_rng(20260718)
    # Two-octave cold-press cotton fiber grain (medium tooth + soft watercolor clouding)
    coarse = rng.normal(0.0, 1.0, (size // 4, size // 4)).astype(np.float32)
    c_img = Image.fromarray(np.clip((coarse * 42 + 128), 0, 255).astype(np.uint8), "L")
    c_up = np.asarray(
        c_img.resize((size, size), Image.Resampling.BICUBIC).filter(ImageFilter.GaussianBlur(2.2)),
        dtype=np.float32,
    )
    c_up = (c_up - 128.0) / 128.0

    fine = rng.normal(0.0, 1.0, (size, size)).astype(np.float32)
    f_img = Image.fromarray(np.clip((fine * 42 + 128), 0, 255).astype(np.uint8), "L")
    f_sm = np.asarray(f_img.filter(ImageFilter.GaussianBlur(1.4)), dtype=np.float32)
    f_sm = (f_sm - 128.0) / 128.0

    # Subtle cold-press watercolor tooth (velvety gouache warmth, never sandy)
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32)
    weave = 0.08 * np.sin(xx * 0.35) * np.cos(yy * 0.35)
    tile = 0.64 * c_up + 0.28 * f_sm + weave
    tile = tile / (np.std(tile) + 1e-6)
    _PAPER_TILE = tile.astype(np.float32)
    return _PAPER_TILE


def sample_paper(w: int, h: int, ox: int = 0, oy: int = 0) -> np.ndarray:
    tile = get_paper_tile(256)
    ys = (np.arange(h) + oy) % 256
    xs = (np.arange(w) + ox) % 256
    return tile[np.ix_(ys, xs)]


# ==============================================================================
# ORGANIC GEOMETRY BUILDERS (Hand-Drawn Wobble Polygons & Curves)
# ==============================================================================
def subdivide_poly(pts: list[tuple[float, float]], closed: bool = True, step: float = 14.0) -> list[tuple[float, float]]:
    if len(pts) < 2:
        return list(pts)
    out: list[tuple[float, float]] = []
    n = len(pts)
    count = n if closed else n - 1
    for i in range(count):
        x0, y0 = pts[i]
        x1, y1 = pts[(i + 1) % n]
        dist = math.hypot(x1 - x0, y1 - y0)
        segs = max(1, int(round(dist / max(step, 4.0))))
        for s in range(segs):
            t = s / segs
            out.append((x0 + (x1 - x0) * t, y0 + (y1 - y0) * t))
    if not closed:
        out.append(pts[-1])
    return out


def wobble_poly(
    pts: list[tuple[float, float]],
    seed: int = 1,
    amp: float = 2.6,
    closed: bool = True,
    step: float = 16.0,
) -> list[tuple[float, float]]:
    dense = subdivide_poly(pts, closed=closed, step=step)
    n = len(dense)
    if n < 3 or amp <= 0.01:
        return dense
    ph1 = (seed % 997) * 0.017
    ph2 = ((seed // 13) % 991) * 0.029
    ph3 = ((seed // 41) % 887) * 0.043
    out: list[tuple[float, float]] = []
    for i in range(n):
        p_prev = dense[(i - 1) % n] if closed else dense[max(0, i - 1)]
        p_next = dense[(i + 1) % n] if closed else dense[min(n - 1, i + 1)]
        tx = p_next[0] - p_prev[0]
        ty = p_next[1] - p_prev[1]
        tl = math.hypot(tx, ty) or 1.0
        nx, ny = -ty / tl, tx / tl
        u = (i / n) * math.tau
        # Smooth organic pencil drift along normal
        d = amp * (
            0.55 * math.sin(u * 2.0 + ph1)
            + 0.30 * math.sin(u * 5.0 + ph2)
            + 0.15 * math.cos(u * 9.0 + ph3)
        )
        if not closed:
            # Taper wobble gently at endpoints
            edge_fade = math.sin(math.pi * i / max(1, n - 1))
            d *= edge_fade
        out.append((dense[i][0] + nx * d, dense[i][1] + ny * d))
    return out


def ellipse_pts(
    cx: float, cy: float, rx: float, ry: float, segs: int = 44, rot: float = 0.0
) -> list[tuple[float, float]]:
    cs, sn = math.cos(rot), math.sin(rot)
    pts = []
    for i in range(segs):
        a = math.tau * i / segs
        lx, ly = math.cos(a) * rx, math.sin(a) * ry
        pts.append((cx + lx * cs - ly * sn, cy + lx * sn + ly * cs))
    return pts


def pear_pts(
    cx: float, cy: float, rx_top: float, rx_bot: float, ry: float, segs: int = 48
) -> list[tuple[float, float]]:
    """Chubby Usagi-Shima marshmallow / mochi pear body silhouette."""
    pts = []
    for i in range(segs):
        a = math.tau * i / segs
        sy = math.sin(a)
        # Smooth blend from narrower top to plumper bottom
        w_t = 0.5 + 0.5 * sy
        rx = rx_top * (1.0 - w_t) + rx_bot * w_t
        # Subtle flat-cozy grounded underside
        y_mod = ry * sy
        if sy > 0.55:
            y_mod = ry * (0.55 + (sy - 0.55) * 0.78)
        pts.append((cx + math.cos(a) * rx, cy + y_mod))
    return pts


def rounded_rect_pts(
    x0: float, y0: float, x1: float, y1: float, r: float, corner_segs: int = 7
) -> list[tuple[float, float]]:
    w, h = max(1.0, x1 - x0), max(1.0, y1 - y0)
    r = max(0.0, min(r, min(w, h) * 0.48))
    if r < 1.5:
        return [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]
    corners = [
        (x1 - r, y0 + r, -math.pi * 0.5, 0.0),
        (x1 - r, y1 - r, 0.0, math.pi * 0.5),
        (x0 + r, y1 - r, math.pi * 0.5, math.pi),
        (x0 + r, y0 + r, math.pi, math.pi * 1.5),
    ]
    pts: list[tuple[float, float]] = []
    for ccx, ccy, a0, a1 in corners:
        for i in range(corner_segs + 1):
            ang = a0 + (a1 - a0) * (i / corner_segs)
            pts.append((ccx + math.cos(ang) * r, ccy + math.sin(ang) * r))
    return pts


def arch_pts(x0: float, y0: float, x1: float, y1: float, segs: int = 24) -> list[tuple[float, float]]:
    w, h = x1 - x0, y1 - y0
    ar = min(w * 0.5, h * 0.52)
    cx = (x0 + x1) * 0.5
    cy = y0 + ar
    pts = [(x0, y1)]
    for i in range(segs + 1):
        ang = math.pi * (1.0 - i / segs)
        pts.append((cx + math.cos(ang) * (w * 0.5), cy - math.sin(ang) * ar))
    pts.append((x1, y1))
    return pts


def cloud_pts(
    cx: float, cy: float, rx: float, ry: float, bumps: int = 8, bump_amp: float = 0.14, segs: int = 64
) -> list[tuple[float, float]]:
    pts = []
    for i in range(segs):
        a = math.tau * i / segs
        sc = 1.0 + bump_amp * abs(math.sin(a * bumps * 0.5))
        pts.append((cx + math.cos(a) * rx * sc, cy + math.sin(a) * ry * sc))
    return pts


def star_pts(
    cx: float, cy: float, r_out: float, r_in: float, points: int = 5, rot: float = -math.pi / 2
) -> list[tuple[float, float]]:
    pts = []
    for i in range(points * 2):
        r = r_out if i % 2 == 0 else r_in
        a = rot + math.pi * i / points
        pts.append((cx + math.cos(a) * r, cy + math.sin(a) * r))
    return pts


def heart_pts(cx: float, cy: float, r: float, segs: int = 44) -> list[tuple[float, float]]:
    pts = []
    for i in range(segs):
        t = math.tau * i / segs
        x = 16.0 * (math.sin(t) ** 3)
        y = -(13.0 * math.cos(t) - 5.0 * math.cos(2 * t) - 2.0 * math.cos(3 * t) - math.cos(4 * t))
        pts.append((cx + x * r / 17.5, cy + y * r / 17.5))
    return pts


def quad_bezier(
    p0: tuple[float, float], p1: tuple[float, float], p2: tuple[float, float], segs: int = 20
) -> list[tuple[float, float]]:
    pts = []
    for i in range(segs + 1):
        t = i / segs
        u = 1.0 - t
        x = u * u * p0[0] + 2 * u * t * p1[0] + t * t * p2[0]
        y = u * u * p0[1] + 2 * u * t * p1[1] + t * t * p2[1]
        pts.append((x, y))
    return pts


def cubic_bezier(
    p0: tuple[float, float],
    p1: tuple[float, float],
    p2: tuple[float, float],
    p3: tuple[float, float],
    segs: int = 24,
) -> list[tuple[float, float]]:
    pts = []
    for i in range(segs + 1):
        t = i / segs
        u = 1.0 - t
        x = u**3 * p0[0] + 3 * u * u * t * p1[0] + 3 * u * t * t * p2[0] + t**3 * p3[0]
        y = u**3 * p0[1] + 3 * u * u * t * p1[1] + 3 * u * t * t * p2[1] + t**3 * p3[1]
        pts.append((x, y))
    return pts


# ==============================================================================
# CRAYON PAINTER — SUPERSAMPLED WATERCOLOR & HAND-INKED ENGINE
# ==============================================================================
class CrayonPainter:
    """
    High-craft 3x supersampled painterly storybook illustration canvas.
    Every filled shape gets directional warm-cream lighting, cozy pastel underside
    shading, watercolor edge pigment pooling, cold-press cotton paper grain, and
    warm cocoa-brown organic hand-inked crayon outlines.
    """

    def __init__(self, width: int, height: int, seed: int = 1, ink_hex: str = INK_HEX) -> None:
        self.w = width
        self.h = height
        self.seed = seed
        self.shape_counter = 0
        self.ink = hex_rgb(ink_hex, (109, 76, 61))
        self.img = Image.new("RGBA", (width, height), (0, 0, 0, 0))
        self.draw = ImageDraw.Draw(self.img, "RGBA")

    def _next_seed(self) -> int:
        self.shape_counter += 1
        return self.seed + self.shape_counter * 131

    def watercolor_fill(
        self,
        pts: list[tuple[float, float]],
        base_color: tuple[int, int, int],
        alpha: int = 255,
        shade_strength: float = 0.22,
        light_strength: float = 0.24,
        pool_strength: float = 0.09,
        grain_strength: float = 0.024,
        gloss: bool = False,
        wobble_amp: float = 0.0,
        shade_color: tuple[int, int, int] | None = None,
        light_color: tuple[int, int, int] | None = None,
    ) -> list[tuple[float, float]]:
        s = self._next_seed()
        poly = wobble_poly(pts, seed=s, amp=wobble_amp, closed=True) if wobble_amp > 0 else pts
        if len(poly) < 3:
            return poly

        xs = [p[0] for p in poly]
        ys = [p[1] for p in poly]
        pad = 12
        x0 = max(0, int(math.floor(min(xs))) - pad)
        y0 = max(0, int(math.floor(min(ys))) - pad)
        x1 = min(self.w, int(math.ceil(max(xs))) + pad)
        y1 = min(self.h, int(math.ceil(max(ys))) + pad)
        bw, bh = x1 - x0, y1 - y0
        if bw <= 1 or bh <= 1:
            return poly

        local_poly = [(p[0] - x0, p[1] - y0) for p in poly]
        mask_img = Image.new("L", (bw, bh), 0)
        ImageDraw.Draw(mask_img).polygon(local_poly, fill=255)
        mask_arr = np.asarray(mask_img, dtype=np.float32) / 255.0

        # Soft blurred mask gives cheap accurate interior distance for watercolor pooling!
        pool_r = max(2.2, min(11.0, min(bw, bh) * 0.06))
        blurred = np.asarray(mask_img.filter(ImageFilter.GaussianBlur(pool_r)), dtype=np.float32) / 255.0
        # Edge pooling peaks just inside the silhouette boundary
        edge_band = np.clip((1.0 - blurred) * 2.1, 0.0, 1.0) * mask_arr

        # Directional warm top-left cream light + bottom-right warm pastel shade
        yy, xx = np.mgrid[0:bh, 0:bw].astype(np.float32)
        u = xx / max(1.0, bw - 1.0)
        v = yy / max(1.0, bh - 1.0)
        diag = 0.56 * u + 0.64 * v  # 0 at top-left, ~1.2 at bottom-right

        light_w = np.clip((0.52 - diag) * 1.9, 0.0, 1.0) ** 1.4
        shade_w = np.clip((diag - 0.52) * 1.85, 0.0, 1.0) ** 1.35

        # Subtle lower-rim bounce shadow (cozy cel-watercolor bottom rim!)
        bottom_rim = np.clip((v - 0.68) * 3.0, 0.0, 1.0) ** 1.6

        base = np.array(base_color, dtype=np.float32)
        hi_col = np.array(light_color if light_color else lighten(base_color, 0.58), dtype=np.float32)
        sh_col = np.array(shade_color if shade_color else darken(base_color, 0.34), dtype=np.float32)
        pool_col = np.array(darken(saturate_warm(base_color, 0.25), 0.28), dtype=np.float32)

        rgb = np.empty((bh, bw, 3), dtype=np.float32)
        rgb[:] = base

        # Apply light, shadow, bottom rim, and watercolor pigment pooling
        lt = (light_w * light_strength)[..., None]
        sh = np.clip(shade_w * shade_strength + bottom_rim * (shade_strength * 0.45), 0.0, 0.65)[..., None]
        pl = (edge_band * pool_strength)[..., None]

        rgb = rgb * (1.0 - lt) + hi_col * lt
        rgb = rgb * (1.0 - sh) + sh_col * sh
        rgb = rgb * (1.0 - pl) + pool_col * pl

        # Cold-press cotton watercolor paper texture (~4.5%)
        if grain_strength > 0.001:
            paper = sample_paper(bw, bh, x0 + (s % 193), y0 + ((s // 7) % 197))
            rgb = rgb + (paper * (grain_strength * 255.0))[..., None]

        # Optional glossy candy specular sheen on top-left
        if gloss:
            gx = (u - 0.30) / 0.22
            gy = (v - 0.25) / 0.14
            g_spot = np.exp(-0.5 * (gx * gx + gy * gy)) * 0.52
            rgb = rgb * (1.0 - g_spot[..., None]) + 255.0 * g_spot[..., None]

        rgba = np.empty((bh, bw, 4), dtype=np.uint8)
        rgba[..., :3] = np.clip(rgb, 0, 255).astype(np.uint8)
        rgba[..., 3] = np.clip(mask_arr * alpha, 0, 255).astype(np.uint8)

        patch = Image.fromarray(rgba, "RGBA")
        self.img.alpha_composite(patch, (x0, y0))
        return poly

    def crayon_stroke(
        self,
        pts: list[tuple[float, float]],
        width: float = 11.0,
        color: tuple[int, int, int] | None = None,
        closed: bool = True,
        alpha: int = 255,
        wobble_amp: float = 0.0,
    ) -> None:
        """Organic variable-weight cocoa crayon/brush-pen outline with rounded caps."""
        if len(pts) < 2:
            return
        s = self._next_seed()
        poly = wobble_poly(pts, seed=s, amp=wobble_amp, closed=closed) if wobble_amp > 0 else pts
        col = color if color is not None else self.ink
        rgba = (col[0], col[1], col[2], alpha)

        n = len(poly)
        segs = n if closed else n - 1
        ph = (s % 313) * 0.05
        draw = self.draw

        for i in range(segs):
            p0 = poly[i]
            p1 = poly[(i + 1) % n]
            # Gentle hand-inked pressure variation
            mod = 1.0 + 0.13 * math.sin(i * 0.55 + ph) + 0.06 * math.cos(i * 1.3 + ph * 1.7)
            w = max(1.5, width * mod)
            r = w * 0.5
            draw.line([p0, p1], fill=rgba, width=max(1, int(round(w))))
            draw.ellipse([p0[0] - r, p0[1] - r, p0[0] + r, p0[1] + r], fill=rgba)
        if not closed:
            p_end = poly[-1]
            r = width * 0.5
            draw.ellipse([p_end[0] - r, p_end[1] - r, p_end[0] + r, p_end[1] + r], fill=rgba)

    def shape(
        self,
        pts: list[tuple[float, float]],
        fill: tuple[int, int, int],
        stroke_w: float = 11.0,
        stroke_col: tuple[int, int, int] | None = None,
        wobble: float = 2.4,
        alpha: int = 255,
        shade: float = 0.22,
        light: float = 0.24,
        pool: float = 0.09,
        grain: float = 0.024,
        gloss: bool = False,
        shade_color: tuple[int, int, int] | None = None,
        light_color: tuple[int, int, int] | None = None,
    ) -> list[tuple[float, float]]:
        poly = self.watercolor_fill(
            pts,
            fill,
            alpha=alpha,
            shade_strength=shade,
            light_strength=light,
            pool_strength=pool,
            grain_strength=grain,
            gloss=gloss,
            wobble_amp=wobble,
            shade_color=shade_color,
            light_color=light_color,
        )
        if stroke_w > 0.2:
            self.crayon_stroke(poly, width=stroke_w, color=stroke_col, closed=True, alpha=min(255, alpha + 30))
        return poly

    def soft_blush(
        self, cx: float, cy: float, rx: float, ry: float, color: tuple[int, int, int], alpha: int = 175
    ) -> None:
        """Gaussian airbrushed strawberry/peach rosy cheek blush."""
        blur_r = max(4.0, min(rx, ry) * 0.58)
        pad = int(blur_r * 3) + 6
        x0 = max(0, int(cx - rx) - pad)
        y0 = max(0, int(cy - ry) - pad)
        x1 = min(self.w, int(cx + rx) + pad)
        y1 = min(self.h, int(cy + ry) + pad)
        bw, bh = x1 - x0, y1 - y0
        if bw <= 2 or bh <= 2:
            return
        layer = Image.new("RGBA", (bw, bh), (0, 0, 0, 0))
        d = ImageDraw.Draw(layer, "RGBA")
        d.ellipse(
            [cx - rx - x0, cy - ry - y0, cx + rx - x0, cy + ry - y0],
            fill=(color[0], color[1], color[2], alpha),
        )
        layer = layer.filter(ImageFilter.GaussianBlur(blur_r))
        self.img.alpha_composite(layer, (x0, y0))

    def soft_glow(
        self, cx: float, cy: float, rx: float, ry: float, color: tuple[int, int, int], alpha: int = 95
    ) -> None:
        self.soft_blush(cx, cy, rx, ry, color, alpha=alpha)

    def glossy_highlight(
        self, cx: float, cy: float, rx: float, ry: float, rot: float = -0.35, alpha: int = 210
    ) -> None:
        pts = ellipse_pts(cx, cy, rx, ry, segs=20, rot=rot)
        self.draw.polygon(pts, fill=(255, 255, 255, alpha))

    def sparkle(
        self, cx: float, cy: float, r: float, color: tuple[int, int, int] = (255, 232, 146), outline: bool = True
    ) -> None:
        pts = star_pts(cx, cy, r, r * 0.28, points=4, rot=0.0)
        self.draw.polygon(pts, fill=(color[0], color[1], color[2], 245))
        if outline and r >= 14:
            self.crayon_stroke(pts, width=max(3.5, r * 0.14), closed=True)
        # Tiny bright center dot
        cr = max(2.0, r * 0.16)
        self.draw.ellipse([cx - cr, cy - cr, cx + cr, cy + cr], fill=(255, 255, 255, 240))

    def ribbon_bow(
        self,
        cx: float,
        cy: float,
        scale: float,
        color: tuple[int, int, int],
        accent: tuple[int, int, int] | None = None,
        stroke_w: float = 9.0,
    ) -> None:
        acc = accent if accent else lighten(color, 0.32)
        # Trailing ribbon tails
        for side in (-1, 1):
            tail = [
                (cx + side * 6 * scale, cy + 6 * scale),
                (cx + side * 34 * scale, cy + 44 * scale),
                (cx + side * 18 * scale, cy + 40 * scale),
                (cx + side * 12 * scale, cy + 52 * scale),
                (cx + side * 2 * scale, cy + 16 * scale),
            ]
            self.shape(tail, darken(color, 0.10), stroke_w=stroke_w * 0.85, wobble=1.5)
        # Left & right plump bow loops
        for side in (-1, 1):
            loop = ellipse_pts(cx + side * 32 * scale, cy - 2 * scale, 30 * scale, 21 * scale, segs=26, rot=side * 0.16)
            self.shape(loop, color, stroke_w=stroke_w, wobble=1.8, gloss=True)
            # Inner fold crease
            self.crayon_stroke(
                [(cx + side * 12 * scale, cy - 1 * scale), (cx + side * 30 * scale, cy - 5 * scale)],
                width=stroke_w * 0.55,
                color=darken(color, 0.35),
                closed=False,
            )
        # Center knot
        knot = ellipse_pts(cx, cy, 13 * scale, 12 * scale, segs=20)
        self.shape(knot, acc, stroke_w=stroke_w * 0.9, wobble=1.0, gloss=True)

    def kawaii_eye(
        self, cx: float, cy: float, rx: float, ry: float, happy_arc: bool = False
    ) -> None:
        if happy_arc:
            arc = quad_bezier((cx - rx * 1.1, cy + ry * 0.25), (cx, cy - ry * 1.15), (cx + rx * 1.1, cy + ry * 0.25), 14)
            self.crayon_stroke(arc, width=max(6.0, rx * 0.45), color=(76, 48, 38), closed=False)
            return
        espresso = (68, 43, 34)
        amber_glow = (148, 96, 70)
        eye = ellipse_pts(cx, cy, rx, ry, segs=28)
        self.draw.polygon(eye, fill=(espresso[0], espresso[1], espresso[2], 255))
        # Subtle warm caramel bottom iris crescent (matches strawberry_cream.png!)
        iris = ellipse_pts(cx, cy + ry * 0.34, rx * 0.62, ry * 0.34, segs=18)
        self.draw.polygon(iris, fill=(amber_glow[0], amber_glow[1], amber_glow[2], 190))
        # Upper-left big glossy white catchlight + bottom-right mini star catchlight
        self.glossy_highlight(cx - rx * 0.26, cy - ry * 0.30, rx * 0.34, ry * 0.30, rot=-0.2, alpha=250)
        self.glossy_highlight(cx + rx * 0.28, cy + ry * 0.26, rx * 0.16, ry * 0.15, rot=0.0, alpha=230)

    def kawaii_face(
        self,
        cx: float,
        cy: float,
        scale: float = 1.0,
        blush_col: tuple[int, int, int] = (249, 168, 194),
        eye_sep: float = 64.0,
        eye_r: tuple[float, float] = (17.0, 21.0),
        nose_col: tuple[int, int, int] = (232, 134, 152),
        happy_eyes: bool = False,
        wink_right: bool = False,
        mouth_style: str = "bunny_w",
    ) -> None:
        es = eye_sep * scale
        erx, ery = eye_r[0] * scale, eye_r[1] * scale
        # Soft airbrushed Gaussian cheeks FIRST so eyes sit crisply on top
        self.soft_blush(cx - es * 1.18, cy + 28 * scale, 34 * scale, 22 * scale, blush_col, alpha=165)
        self.soft_blush(cx + es * 1.18, cy + 28 * scale, 34 * scale, 22 * scale, blush_col, alpha=165)
        # Cute tiny white shine dots on cheeks (classic Kamio sticker touch!)
        self.glossy_highlight(cx - es * 1.24, cy + 24 * scale, 5.5 * scale, 3.2 * scale, rot=-0.25, alpha=160)
        self.glossy_highlight(cx + es * 1.12, cy + 24 * scale, 5.5 * scale, 3.2 * scale, rot=-0.25, alpha=160)

        self.kawaii_eye(cx - es, cy, erx, ery, happy_arc=happy_eyes)
        self.kawaii_eye(cx + es, cy, erx, ery, happy_arc=(happy_eyes or wink_right))

        # Tiny cute nose & mouth
        ny = cy + 16 * scale
        if mouth_style == "bunny_w":
            # Tiny rosy oval/triangle nose
            nose = ellipse_pts(cx, ny, 7.5 * scale, 5.2 * scale, segs=16)
            self.draw.polygon(nose, fill=(nose_col[0], nose_col[1], nose_col[2], 245))
            self.crayon_stroke(nose, width=max(3.5, 4.2 * scale), closed=True)
            # Sweet w mouth
            m_l = quad_bezier((cx - 17 * scale, ny + 14 * scale), (cx - 8 * scale, ny + 25 * scale), (cx, ny + 12 * scale), 12)
            m_r = quad_bezier((cx, ny + 12 * scale), (cx + 8 * scale, ny + 25 * scale), (cx + 17 * scale, ny + 14 * scale), 12)
            self.crayon_stroke(m_l, width=max(4.5, 5.8 * scale), closed=False)
            self.crayon_stroke(m_r, width=max(4.5, 5.8 * scale), closed=False)
        elif mouth_style == "smile":
            sm = quad_bezier((cx - 15 * scale, ny + 8 * scale), (cx, ny + 22 * scale), (cx + 15 * scale, ny + 8 * scale), 12)
            self.crayon_stroke(sm, width=max(4.5, 5.5 * scale), closed=False)
        elif mouth_style == "beak":
            bk = ellipse_pts(cx, ny + 5 * scale, 18 * scale, 10 * scale, segs=20)
            self.shape(bk, (255, 179, 107), stroke_w=max(5.0, 6.5 * scale), wobble=1.2, gloss=True)

    def flower(
        self,
        cx: float,
        cy: float,
        r: float,
        petal_col: tuple[int, int, int],
        center_col: tuple[int, int, int] = (255, 226, 138),
        petals: int = 5,
        stroke_w: float = 6.5,
    ) -> None:
        for i in range(petals):
            a = math.tau * i / petals - math.pi / 2
            px = cx + math.cos(a) * r * 0.56
            py = cy + math.sin(a) * r * 0.56
            p = ellipse_pts(px, py, r * 0.44, r * 0.36, segs=18, rot=a)
            self.shape(p, petal_col, stroke_w=stroke_w, wobble=1.2, grain=0.03)
        c = ellipse_pts(cx, cy, r * 0.30, r * 0.30, segs=16)
        self.shape(c, center_col, stroke_w=stroke_w * 0.8, wobble=0.6, gloss=True)

    def berry(
        self, cx: float, cy: float, r: float, color: tuple[int, int, int] = (242, 122, 146), stroke_w: float = 6.5
    ) -> None:
        body = pear_pts(cx, cy, r * 0.92, r * 0.62, r * 1.04, segs=28)
        # Flip pear vertically for strawberry teardrop (wide top, cute pointed tip bottom)
        body = [(x, cy * 2 - y) for (x, y) in body]
        self.shape(body, color, stroke_w=stroke_w, wobble=1.2, gloss=True)
        # Tiny cream seeds
        for sx, sy in [(-0.32, -0.05), (0.28, -0.02), (0.0, 0.25), (-0.18, 0.45), (0.20, 0.42)]:
            self.draw.ellipse(
                [cx + sx * r - r * 0.08, cy + sy * r - r * 0.11, cx + sx * r + r * 0.08, cy + sy * r + r * 0.11],
                fill=(255, 246, 220, 235),
            )
        # Leafy green crown
        leaf_col = (146, 206, 140)
        for ang in (-0.75, 0.0, 0.75):
            lx = cx + math.sin(ang) * r * 0.45
            ly = cy - r * 0.88 + abs(ang) * r * 0.14
            lp = ellipse_pts(lx, ly, r * 0.34, r * 0.18, segs=14, rot=ang * 0.6)
            self.shape(lp, leaf_col, stroke_w=stroke_w * 0.7, wobble=0.7)

    def leaf(
        self, cx: float, cy: float, rx: float, ry: float, rot: float = -0.4,
        color: tuple[int, int, int] = (158, 212, 152), stroke_w: float = 6.5
    ) -> None:
        pts = ellipse_pts(cx, cy, rx, ry, segs=22, rot=rot)
        self.shape(pts, color, stroke_w=stroke_w, wobble=1.2, gloss=False)
        cs, sn = math.cos(rot), math.sin(rot)
        self.crayon_stroke(
            [(cx - rx * 0.65 * cs, cy - rx * 0.65 * sn), (cx + rx * 0.65 * cs, cy + rx * 0.65 * sn)],
            width=max(2.5, stroke_w * 0.45),
            color=darken(color, 0.35),
            closed=False,
        )


# ==============================================================================
# DIE-CUT WHITE STICKER HALO + TIGHT-CROP LANCZOS FINISHER
# ==============================================================================
def add_sticker_halo_and_finish(
    img_hi: Image.Image,
    target_w: int,
    target_h: int | None = None,
    halo_px_final: float = 6.5,
    margin_ratio: float = 0.06,
    add_halo: bool = True,
    align_bottom: bool = False,
) -> Image.Image:
    """
    Tight-crops the supersampled illustration, applies a smooth circular
    #FFFDF7 warm-white die-cut sticker halo, centers cleanly with breathing
    margin, and Lanczos downsamples to crisp target dimensions.
    """
    th = target_h if target_h is not None else target_w
    bbox = img_hi.getbbox()
    if bbox is None:
        return Image.new("RGBA", (target_w, th), (0, 0, 0, 0))

    cropped = img_hi.crop(bbox)
    cw, ch = cropped.size
    # Estimate supersample ratio relative to target
    scale = max(cw / max(1, target_w), ch / max(1, th), 1.5)
    halo_hi = max(3, int(round(halo_px_final * scale))) if add_halo else 0

    pad = halo_hi + max(12, int(round(max(cw, ch) * 0.04)))
    work = Image.new("RGBA", (cw + pad * 2, ch + pad * 2), (0, 0, 0, 0))
    work.paste(cropped, (pad, pad))

    if add_halo and halo_hi > 0:
        alpha = work.getchannel("A")
        # Threshold solid silhouette alpha (>150) so soft outer ambient glows NEVER create square sticker halo boxes!
        solid_alpha = alpha.point(lambda v: 255 if v > 150 else 0)
        # Smooth circular dilation via GaussianBlur + smooth sigmoid ramp (100% round corners, zero square artifacts!)
        blur_r = halo_hi * 0.92
        dil = np.asarray(solid_alpha.filter(ImageFilter.GaussianBlur(blur_r)), dtype=np.float32) / 255.0
        # Ramp smoothly around low threshold to create crisp uniform circular border
        halo_alpha = np.clip((dil - 0.065) / 0.085, 0.0, 1.0)
        # Apply gentle 1px feather on the outer sticker cut
        halo_a_img = Image.fromarray((halo_alpha * 255).astype(np.uint8), "L").filter(ImageFilter.GaussianBlur(1.1))
        halo_layer = Image.new("RGBA", work.size, (STICKER_WHITE[0], STICKER_WHITE[1], STICKER_WHITE[2], 255))
        halo_layer.putalpha(halo_a_img)
        halo_layer.alpha_composite(work)
        work = halo_layer

    # Final tight crop & frame fit
    wbbox = work.getbbox()
    if wbbox:
        work = work.crop(wbbox)
    ww, wh = work.size
    avail_w = int(round(target_w * (1.0 - 2.0 * margin_ratio)))
    avail_h = int(round(th * (1.0 - 2.0 * margin_ratio)))
    fit = min(avail_w / max(1, ww), avail_h / max(1, wh))
    nw = max(1, int(round(ww * fit)))
    nh = max(1, int(round(wh * fit)))
    resized = work.resize((nw, nh), Image.Resampling.LANCZOS)

    out = Image.new("RGBA", (target_w, th), (0, 0, 0, 0))
    ox = (target_w - nw) // 2
    oy = (th - nh - int(th * margin_ratio * 0.7)) if align_bottom else (th - nh) // 2
    out.alpha_composite(resized, (ox, max(0, oy)))
    return out


# ==============================================================================
# CATEGORY 1: 47 REMAINING BUNNY BREEDS (384x384, Usagi Shima x Cinnamoroll)
# ==============================================================================
def render_bunny(breed: dict[str, Any]) -> Image.Image:
    bid = breed["id"]
    seed = stable_seed("bunny_" + bid)
    S = 1152  # 3x supersampled for 384x384!
    p = CrayonPainter(S, S, seed=seed)

    fur = hex_rgb(breed.get("fur_color_hex", "#FFF5E4"), (255, 245, 228))
    inner = hex_rgb(breed.get("ear_inner_hex", "#FAD4E0"), (250, 212, 224))
    blush = hex_rgb(breed.get("blush_hex", "#F9B8CE"), (249, 184, 206))
    acc = hex_rgb(breed.get("accent_hex", "#DCECE5"), (220, 236, 229))
    ear_style = breed.get("ear_style", "lop")
    rarity = breed.get("rarity", "common")
    low = bid.lower()

    cx = S * 0.50
    head_y = S * 0.45
    body_y = S * 0.71
    sw = 13.5  # Rich hand-drawn cocoa ink (~4.5px at 384px!)

    # 1) Fluffy cotton tail peeking behind right hip
    tail = cloud_pts(cx + 158, body_y + 52, 58, 52, bumps=7, bump_amp=0.14)
    p.shape(tail, lighten(fur, 0.35), stroke_w=sw * 0.9, wobble=2.6)

    # 2) Upright ears go BEHIND the head silhouette (lop ears go in front/side)
    def draw_upright_ears(mini: bool = False) -> None:
        eh = 152 if mini else 224
        ew = 70 if mini else 80
        tilt_base = 0.20 if mini else 0.14
        for side in (-1, 1):
            ex = cx + side * (98 if mini else 94)
            ey = head_y - (162 if mini else 204)
            rot = side * tilt_base
            ear_out = ellipse_pts(ex, ey, ew, eh * 0.54, segs=36, rot=rot)
            p.shape(ear_out, fur, stroke_w=sw, wobble=3.2)
            # Optional dipped ear tip color for caramel/berry/choco/toffee/star breeds
            if any(k in low for k in ("caramel", "choco", "truffle", "berry", "cherry", "rose", "honey", "lemon", "sakura", "mocha", "macchiato", "brown_sugar", "apple", "chestnut", "cocoa")):
                tip_col = acc if any(k in low for k in ("caramel", "brown_sugar", "macchiato", "truffle")) else inner
                tip_y = ey - eh * 0.28
                tip_x = ex + side * math.sin(tilt_base) * eh * 0.25
                tip = ellipse_pts(tip_x, tip_y, ew * 0.68, eh * 0.22, segs=22, rot=rot)
                p.watercolor_fill(tip, tip_col, alpha=165, shade_strength=0.12, grain_strength=0.02)
                p.crayon_stroke(ear_out, width=sw, closed=True)
            # Soft inner ear pastel oval
            in_pts = ellipse_pts(ex + side * 2, ey + 14, ew * 0.50, eh * 0.35, segs=26, rot=rot)
            p.shape(in_pts, inner, stroke_w=sw * 0.55, wobble=1.8, shade=0.12, pool=0.06)

    if ear_style == "upright":
        draw_upright_ears(mini=False)
    elif ear_style == "mini_upright":
        draw_upright_ears(mini=True)

    # 3) Chubby rounded little feet peeking at bottom
    for side in (-1, 1):
        foot = ellipse_pts(cx + side * 90, body_y + 166, 60, 38, segs=26, rot=side * 0.12)
        p.shape(foot, fur, stroke_w=sw * 0.92, wobble=2.4)
        p.soft_blush(cx + side * 90, body_y + 168, 22, 13, inner, alpha=130)

    # 4) Ultra-chubby marshmallow pear body (extra plump for upright breeds too!)
    body_w_boost = 1.12 if ear_style in ("upright", "mini_upright") else 1.04
    body = pear_pts(cx, body_y, 158 * body_w_boost, 198 * body_w_boost, 174, segs=52)
    p.shape(body, fur, stroke_w=sw, wobble=3.4)

    # Cream belly patch (soft Usagi Shima warmth!)
    belly_col = lighten(fur, 0.52) if sum(fur) < 690 else mix_rgb(fur, (255, 252, 242), 0.7)
    belly = ellipse_pts(cx, body_y + 24, 114 * body_w_boost, 104, segs=36)
    p.watercolor_fill(belly, belly_col, alpha=215, shade_strength=0.10, light_strength=0.18, pool_strength=0.04)

    # Coat markings: spots, Dutch stripes, boba pearls, or starry speckles
    if any(k in low for k in ("taro", "boba", "sesame", "oat", "cookie", "biscuit", "peanut", "almond", "vanilla")):
        spot_col = darken(acc, 0.08) if "boba" in low or "sesame" in low else acc
        for sx, sy, sr in [(-112, body_y + 38, 22), (118, body_y + 14, 18), (-82, body_y + 102, 16), (92, body_y + 92, 20)]:
            p.watercolor_fill(ellipse_pts(cx + sx, sy, sr, sr * 0.85, 18), spot_col, alpha=165, grain_strength=0.02)
    elif any(k in low for k in ("star", "aurora", "celestial", "moon", "rainbow", "goldleaf", "lavender")):
        for sx, sy, sr in [(-108, body_y + 26, 20), (112, body_y + 32, 17), (0, body_y + 92, 15)]:
            p.sparkle(cx + sx, sy, sr, (255, 232, 146), outline=False)

    # 5) Big round marshmallow head with extra-chubby cheeks!
    head = pear_pts(cx, head_y, 204 * body_w_boost, 242 * body_w_boost, 186, segs=56)
    p.shape(head, fur, stroke_w=sw, wobble=3.2)

    # Head tuft / fluffy hair curl on forehead (for fluffy_lop & sweet breeds)
    if ear_style == "fluffy_lop" or (seed % 3 == 0):
        tuft = cloud_pts(cx - 12, head_y - 172, 54, 34, bumps=5, bump_amp=0.18)
        p.shape(tuft, lighten(fur, 0.15), stroke_w=sw * 0.82, wobble=1.8)

    # 6) Lop / Fluffy Lop Ears draped cozily alongside cheeks!
    if ear_style in ("lop", "fluffy_lop"):
        is_fluffy = (ear_style == "fluffy_lop")
        for side in (-1, 1):
            ex = cx + side * (224 if is_fluffy else 206)
            ey = head_y + (68 if is_fluffy else 56)
            rot = side * (-0.34 if is_fluffy else -0.22)
            if is_fluffy:
                ear_pts = cloud_pts(ex, ey, 92, 178, bumps=8, bump_amp=0.11, segs=56)
                # Rotate cloud points gently around (ex, ey)
                cs, sn = math.cos(rot), math.sin(rot)
                ear_pts = [(ex + (x - ex) * cs - (y - ey) * sn, ey + (x - ex) * sn + (y - ey) * cs) for x, y in ear_pts]
            else:
                ear_pts = pear_pts(ex, ey, 58, 92, 162, segs=44)
                cs, sn = math.cos(rot), math.sin(rot)
                ear_pts = [(ex + (x - ex) * cs - (y - ey) * sn, ey + (x - ex) * sn + (y - ey) * cs) for x, y in ear_pts]
            p.shape(ear_pts, fur, stroke_w=sw, wobble=2.8)
            # Soft blush/inner tint on lower ear curve
            p.soft_blush(ex + side * 8, ey + 55, 48, 62, inner, alpha=130)
            # Ear tip accent dip or tiny stars on legendary/epic lop breeds
            if rarity in ("epic", "legendary"):
                p.sparkle(ex + side * 12, ey + 64, 22, (255, 228, 138), outline=True)
            elif any(k in low for k in ("caramel", "brown_sugar", "macchiato", "chestnut", "milk_tea")):
                p.soft_blush(ex + side * 14, ey + 96, 52, 46, acc, alpha=155)

    # 7) Expressive Usagi Shima Kawaii Face!
    wink = (seed % 7 == 0)
    happy = (seed % 11 == 0)
    p.kawaii_face(
        cx,
        head_y + 16,
        scale=1.32,
        blush_col=saturate_warm(blush, 0.22),
        eye_sep=76.0,
        eye_r=(20.5, 25.0),
        nose_col=darken(blush, 0.14),
        happy_eyes=happy,
        wink_right=wink,
        mouth_style="bunny_w",
    )

    # 8) Neck Accessory (Grosgrain Bow / Scalloped Lace Collar / Golden Bell!)
    neck_y = head_y + 178
    if rarity == "legendary":
        # Scalloped pastel lace collar + golden star clasp
        for i in range(-3, 4):
            sx = cx + i * 32
            sy = neck_y + 14 - abs(i) * 3
            p.shape(ellipse_pts(sx, sy, 22, 18, 16), (255, 252, 245), stroke_w=sw * 0.6, wobble=1.0)
        p.ribbon_bow(cx, neck_y + 6, 1.35, acc, lighten(acc, 0.35), stroke_w=sw * 0.78)
        p.sparkle(cx, neck_y + 6, 20, (255, 230, 128), outline=True)
    elif seed % 3 == 0:
        # Pastel collar band + cute golden bell!
        collar = rounded_rect_pts(cx - 88, neck_y - 8, cx + 88, neck_y + 20, 12)
        p.shape(collar, acc, stroke_w=sw * 0.75, wobble=1.6)
        bell = ellipse_pts(cx, neck_y + 24, 24, 23, 22)
        p.shape(bell, (255, 224, 126), stroke_w=sw * 0.75, wobble=1.0, gloss=True)
        p.draw.ellipse([cx - 6, neck_y + 24, cx + 6, neck_y + 34], fill=p.ink)
    else:
        p.ribbon_bow(cx, neck_y + 8, 1.28, acc, inner, stroke_w=sw * 0.78)

    # 9) Cute Head / Ear Charm matching theme (Berry / Flower / Crown / Beret / Leaf!)
    if any(k in low for k in ("sakura", "rose", "lavender", "osmanthus", "violet")):
        p.flower(cx + 115, head_y - 125, 48, acc if "osmanthus" in low else inner, (255, 226, 138), stroke_w=sw * 0.65)
    elif any(k in low for k in ("strawberry", "cherry", "raspberry", "berry", "apple", "peach")):
        p.berry(cx + 112, head_y - 122, 42, darken(inner, 0.08), stroke_w=sw * 0.65)
    elif any(k in low for k in ("matcha", "mint", "pistachio", "melon", "pear")):
        p.leaf(cx - 18, head_y - 188, 36, 18, rot=-0.55, color=acc, stroke_w=sw * 0.65)
        p.leaf(cx + 22, head_y - 185, 32, 16, rot=0.45, color=lighten(acc, 0.25), stroke_w=sw * 0.65)
    elif rarity == "legendary" or "empress" in low or "goldleaf" in low:
        # Mini golden pastel princess crown!
        cr = [
            (cx - 58, head_y - 168), (cx - 68, head_y - 232), (cx - 26, head_y - 196),
            (cx, head_y - 246), (cx + 26, head_y - 196), (cx + 68, head_y - 232), (cx + 58, head_y - 168),
        ]
        p.shape(cr, (255, 226, 132), stroke_w=sw * 0.72, wobble=1.8, gloss=True)
        p.shape(ellipse_pts(cx, head_y - 192, 14, 14, 16), inner, stroke_w=sw * 0.45)
    elif seed % 4 == 1:
        # Tiny tilted pastel beret!
        ber = ellipse_pts(cx + 68, head_y - 166, 76, 40, segs=28, rot=0.28)
        p.shape(ber, acc, stroke_w=sw * 0.78, wobble=2.0, gloss=True)
        p.crayon_stroke([(cx + 80, head_y - 202), (cx + 90, head_y - 224)], width=sw * 0.65, closed=False)

    # 10) Stubby chubby front paws + cute miniature held prop (lollipop / teacup / heart / star)!
    prop_type = seed % 4
    if prop_type == 0:
        # Holding a cute swirl lollipop!
        lx, ly = cx + 84, body_y + 18
        p.crayon_stroke([(lx - 18, ly + 108), (lx, ly)], width=sw * 0.75, color=(235, 222, 206), closed=False)
        p.crayon_stroke([(lx - 18, ly + 108), (lx, ly)], width=sw * 1.15, closed=False)
        p.crayon_stroke([(lx - 18, ly + 108), (lx, ly)], width=sw * 0.55, color=(255, 248, 236), closed=False)
        p.shape(ellipse_pts(lx, ly - 10, 56, 56, 32), acc, stroke_w=sw * 0.78, wobble=1.8, gloss=True)
        # Spiral inside lollipop
        sp = [(lx + math.cos(t) * t * 5.2, ly - 10 + math.sin(t) * t * 5.2) for t in [i * 0.35 for i in range(1, 23)]]
        p.crayon_stroke(sp, width=sw * 0.48, color=lighten(inner, 0.45), closed=False)
    elif prop_type == 1:
        # Holding a tiny steaming pastry cup / teacup!
        tx, ty = cx + 10, body_y + 42
        cup = rounded_rect_pts(tx - 44, ty - 28, tx + 44, ty + 46, 22)
        p.shape(cup, lighten(acc, 0.3), stroke_w=sw * 0.75, wobble=1.8, gloss=True)
        p.shape(ellipse_pts(tx, ty - 24, 42, 16, 22), (255, 250, 240), stroke_w=sw * 0.55)
        p.shape(heart_pts(tx, ty + 14, 16), inner, stroke_w=sw * 0.45)
    elif prop_type == 2:
        # Holding a glossy candy star!
        p.shape(star_pts(cx + 8, body_y + 40, 52, 26, 5), (255, 228, 138), stroke_w=sw * 0.75, wobble=1.6, gloss=True)

    # Paws tucked warmly higher up on chest (like strawberry_cream.png & lop_cream.png, well clear of bottom feet!)
    for side in (-1, 1):
        px = cx + side * (86 if prop_type != 3 else 68)
        py = body_y + 10
        paw = ellipse_pts(px, py, 44, 34, segs=24, rot=side * -0.45)
        p.shape(paw, fur, stroke_w=sw * 0.85, wobble=2.0)

    # 11) Rare/Epic/Legendary ambient sparkles!
    if rarity in ("rare", "epic", "legendary"):
        p.sparkle(cx - 245, head_y - 140, 28, (255, 230, 138))
        p.sparkle(cx + 252, head_y - 60, 22, lighten(acc, 0.25))
    if rarity == "legendary":
        p.sparkle(cx - 210, body_y + 110, 24, (255, 212, 232))

    return add_sticker_halo_and_finish(p.img, 384, 384, halo_px_final=8.5, margin_ratio=0.055)


# ==============================================================================
# CATEGORY 2: 62 REMAINING INGREDIENT STATIONS (384x384, Matching ing_apple.png)
# ==============================================================================
def _draw_station_centerpiece(p: CrayonPainter, sid: str, cx: float, cy: float, col: tuple[int, int, int], sw: float) -> None:
    """Draws a bespoke unmistakable ingredient prop on top of the bakery counter!"""
    low = sid.lower()
    cream = (255, 249, 236)
    wood = hex_rgb(WOOD_MID)
    leaf_g = (150, 206, 140)

    def draw_basket(bx: float, by: float, bw: float, bh: float) -> None:
        pts = [
            (bx - bw * 0.54, by - bh * 0.32), (bx + bw * 0.54, by - bh * 0.32),
            (bx + bw * 0.40, by + bh * 0.52), (bx - bw * 0.40, by + bh * 0.52),
        ]
        p.shape(pts, (216, 165, 114), stroke_w=sw * 0.85, wobble=2.2)
        # Woven wicker lines
        for row in (-0.06, 0.22):
            p.crayon_stroke(
                [(bx - bw * 0.45, by + bh * row), (bx + bw * 0.45, by + bh * row)],
                width=sw * 0.42, color=darken(wood, 0.28), closed=False,
            )
        # Rim
        p.shape(rounded_rect_pts(bx - bw * 0.58, by - bh * 0.46, bx + bw * 0.58, by - bh * 0.20, 14), (232, 188, 138), stroke_w=sw * 0.78, wobble=1.5)

    def draw_glass_jar(jx: float, jy: float, jw: float, jh: float, fill_c: tuple[int, int, int], lid_c: tuple[int, int, int] = (216, 165, 114)) -> None:
        jar = rounded_rect_pts(jx - jw * 0.5, jy - jh * 0.42, jx + jw * 0.5, jy + jh * 0.50, jw * 0.28)
        p.shape(jar, lighten(fill_c, 0.16), stroke_w=sw * 0.82, wobble=1.8, gloss=True)
        # Sweet liquid fill inside
        liq = rounded_rect_pts(jx - jw * 0.41, jy - jh * 0.14, jx + jw * 0.41, jy + jh * 0.41, jw * 0.20)
        p.watercolor_fill(liq, fill_c, alpha=230, gloss=True)
        # Cork/wood lid
        lid = rounded_rect_pts(jx - jw * 0.36, jy - jh * 0.62, jx + jw * 0.36, jy - jh * 0.34, 12)
        p.shape(lid, lid_c, stroke_w=sw * 0.78, wobble=1.4)
        p.glossy_highlight(jx - jw * 0.22, jy - jh * 0.10, jw * 0.10, jh * 0.24, rot=-0.08, alpha=205)

    if any(k in low for k in ("strawberry", "raspberry", "mulberry", "blueberry", "cloud_berry")):
        # Overflowing woven basket of plump berries + little cream sauce jar!
        for ox, oy, r in [(-56, -42, 34), (0, -56, 38), (54, -40, 34), (-30, -24, 34), (28, -24, 34)]:
            if "strawberry" in low:
                p.berry(cx - 24 + ox, cy + oy, r, col, stroke_w=sw * 0.65)
            else:
                p.shape(ellipse_pts(cx - 24 + ox, cy + oy, r, r * 0.94, 24), col, stroke_w=sw * 0.68, wobble=1.4, gloss=True)
                p.leaf(cx - 24 + ox + r * 0.4, cy + oy - r * 0.65, r * 0.4, r * 0.2, rot=0.5, color=leaf_g, stroke_w=sw * 0.45)
        draw_basket(cx - 24, cy + 28, 224, 130)
        draw_glass_jar(cx + 136, cy + 28, 84, 114, lighten(col, 0.2), (242, 184, 200))

    elif any(k in low for k in ("honey", "osmanthus", "starlight_honeydew")):
        # Plump golden honey pot with wooden dipper + dripping amber honey!
        pot = pear_pts(cx - 20, cy + 10, 96, 118, 102)
        p.shape(pot, (255, 214, 108), stroke_w=sw * 0.88, wobble=2.2, gloss=True)
        # Honey drip waves around rim
        for dx, dy, dr in [(-64, -54, 22), (-22, -40, 26), (24, -48, 24), (62, -58, 20)]:
            p.shape(ellipse_pts(cx - 20 + dx, cy + dy, dr, dr * 1.1, 18), (248, 186, 68), stroke_w=sw * 0.55)
        p.shape(rounded_rect_pts(cx - 102, cy - 92, cx + 62, cy - 54, 16), (222, 168, 112), stroke_w=sw * 0.78)
        # Honey dipper sticking out
        p.crayon_stroke([(cx + 14, cy - 72), (cx + 104, cy - 164)], width=sw * 1.15, color=(196, 140, 88), closed=False)
        p.crayon_stroke([(cx + 14, cy - 72), (cx + 104, cy - 164)], width=sw * 1.45, closed=False)
        p.crayon_stroke([(cx + 14, cy - 72), (cx + 104, cy - 164)], width=sw * 0.75, color=(226, 174, 120), closed=False)
        p.shape(ellipse_pts(cx + 106, cy - 164, 34, 26, 20, rot=-0.75), (232, 176, 108), stroke_w=sw * 0.72)
        if "osmanthus" in low:
            p.flower(cx - 20, cy + 20, 32, (255, 228, 116), (240, 168, 60), stroke_w=sw * 0.5)
        draw_glass_jar(cx + 138, cy + 36, 78, 104, col)

    elif any(k in low for k in ("caramel", "brown_sugar", "cinnamon", "sweet_potato")):
        # Copper candy-boiling cauldron pot with wooden stirring spoon + swirl steam!
        pot = pear_pts(cx - 16, cy + 16, 108, 124, 96)
        p.shape(pot, (206, 134, 88), stroke_w=sw * 0.88, wobble=2.2, gloss=True)
        p.shape(ellipse_pts(cx - 16, cy - 62, 112, 34, 32), col, stroke_w=sw * 0.75, gloss=True)
        # Wooden spoon
        p.crayon_stroke([(cx + 16, cy - 60), (cx + 88, cy - 156)], width=sw * 1.3, closed=False)
        p.crayon_stroke([(cx + 16, cy - 60), (cx + 88, cy - 156)], width=sw * 0.75, color=(226, 180, 128), closed=False)
        # Cute cinnamon swirl / sugar cubes beside pot
        p.shape(ellipse_pts(cx + 136, cy + 54, 52, 42, 24), lighten(col, 0.25), stroke_w=sw * 0.75, gloss=True)
        sp = [(cx + 136 + math.cos(t) * t * 4.0, cy + 54 + math.sin(t) * t * 3.2) for t in [i * 0.4 for i in range(1, 18)]]
        p.crayon_stroke(sp, width=sw * 0.48, color=darken(col, 0.32), closed=False)

    elif any(k in low for k in ("matcha", "earl_grey", "buckwheat", "mint")):
        # Ceramic matcha/tea bowl (chawan) + bamboo whisk + potted herb/tea leaves!
        bowl = [
            (cx - 118, cy - 46), (cx + 84, cy - 46), (cx + 68, cy + 72),
            (cx + 42, cy + 92), (cx - 76, cy + 92), (cx - 102, cy + 72),
        ]
        p.shape(bowl, (246, 236, 218), stroke_w=sw * 0.85, wobble=2.0)
        p.shape(ellipse_pts(cx - 17, cy - 44, 98, 28, 30), col, stroke_w=sw * 0.65, gloss=True)
        # Cute bamboo whisk / tea leaves rising
        for lx, ly, rot in [(-52, -92, -0.5), (-10, -112, 0.0), (34, -90, 0.55)]:
            p.leaf(cx + lx, cy + ly, 42, 22, rot=rot, color=col if "mint" in low or "matcha" in low else leaf_g, stroke_w=sw * 0.65)
        # Side teapot / caddy
        p.shape(ellipse_pts(cx + 138, cy + 40, 56, 54, 28), lighten(col, 0.22), stroke_w=sw * 0.78, gloss=True)
        p.shape(ellipse_pts(cx + 138, cy - 12, 24, 14, 18), darken(col, 0.14), stroke_w=sw * 0.65)

    elif any(k in low for k in ("lemon", "yuzu", "orange", "cucumber_lime", "golden_kiwi", "starfruit")):
        # Sunlit citrus / sliced fruit basket + fresh half-slice showing juicy segments!
        for ox, oy, r in [(-58, -42, 42), (4, -54, 46), (56, -34, 40)]:
            p.shape(ellipse_pts(cx - 26 + ox, cy + oy, r, r * 0.92, 26), col, stroke_w=sw * 0.72, wobble=1.5, gloss=True)
        p.leaf(cx - 74, cy - 88, 34, 16, rot=-0.5, color=leaf_g, stroke_w=sw * 0.55)
        draw_basket(cx - 26, cy + 28, 224, 128)
        # Juicy cut citrus/kiwi/starfruit slice leaning in front right!
        sx, sy = cx + 136, cy + 36
        if "starfruit" in low:
            p.shape(star_pts(sx, sy, 68, 34, 5), col, stroke_w=sw * 0.78, wobble=1.6, gloss=True)
            p.shape(star_pts(sx, sy, 46, 22, 5), lighten(col, 0.45), stroke_w=sw * 0.45)
        else:
            p.shape(ellipse_pts(sx, sy, 62, 62, 32), col, stroke_w=sw * 0.78, wobble=1.5)
            p.shape(ellipse_pts(sx, sy, 48, 48, 28), lighten(col, 0.48), stroke_w=sw * 0.45)
            for k in range(6):
                a = math.pi * k / 6
                p.crayon_stroke([(sx - math.cos(a) * 44, sy - math.sin(a) * 44), (sx + math.cos(a) * 44, sy + math.sin(a) * 44)], width=sw * 0.35, color=cream, closed=False)

    elif any(k in low for k in ("sakura", "rose_petal", "lavender", "violet_sugar")):
        # Crystal apothecary flower jar + blooming pastel flower bouquet!
        draw_glass_jar(cx - 56, cy + 16, 136, 164, lighten(col, 0.25), (242, 198, 212))
        for fx, fy, fr in [(-78, -96, 46), (-20, -122, 52), (34, -88, 46), (-52, 22, 30), (132, 32, 48)]:
            p.flower(cx + fx, cy + fy, fr, col, (255, 228, 138), petals=5, stroke_w=sw * 0.62)
        p.ribbon_bow(cx - 56, cy - 52, 0.85, darken(col, 0.14), stroke_w=sw * 0.62)

    elif any(k in low for k in ("espresso", "oat_milk", "vanilla_cream", "seasalt_cheese", "popping_cola", "madagascar_vanilla")):
        # Glass milk/soda pitcher + cute ceramic cream cup or cheese wedge!
        if "cheese" in low:
            # Cream cheese wedge + cute sea-salt shaker
            wedge = [(cx - 118, cy + 68), (cx + 42, cy + 74), (cx + 62, cy - 36), (cx - 72, cy - 68)]
            p.shape(wedge, (255, 232, 148), stroke_w=sw * 0.85, wobble=2.0, gloss=True)
            for hx, hy, hr in [(-48, 12, 18), (6, -8, 14), (-8, 36, 15)]:
                p.shape(ellipse_pts(cx + hx, cy + hy, hr, hr * 0.85, 16), (244, 196, 98), stroke_w=sw * 0.45)
            draw_glass_jar(cx + 136, cy + 22, 82, 120, col, (198, 224, 238))
        else:
            # Milk bottle / espresso carafe / soda bottle with foam crown!
            body = pear_pts(cx - 42, cy + 16, 56, 86, 112)
            p.shape(body, col, stroke_w=sw * 0.85, wobble=2.0, gloss=True)
            p.shape(rounded_rect_pts(cx - 82, cy - 114, cx - 2, cy - 78, 12), cream, stroke_w=sw * 0.72)
            p.shape(rounded_rect_pts(cx - 102, cy - 4, cx + 18, cy + 48, 10), cream, stroke_w=sw * 0.55)
            p.shape(heart_pts(cx - 42, cy + 22, 18), darken(col, 0.25), stroke_w=sw * 0.42)
            # Accompanying foaming cup / pastries
            cup = rounded_rect_pts(cx + 76, cy - 2, cx + 178, cy + 84, 24)
            p.shape(cup, cream, stroke_w=sw * 0.80, wobble=1.8, gloss=True)
            p.shape(cloud_pts(cx + 127, cy - 14, 52, 26, bumps=5, bump_amp=0.16), lighten(col, 0.4), stroke_w=sw * 0.65)

    elif any(k in low for k in ("pineapple", "mango", "watermelon", "dragonfruit", "musk_melon", "coconut", "banana")):
        # Exotic tropical fruit centerpiece with crisp halved cross-section!
        if "watermelon" in low:
            # Big smiling juicy watermelon slice!
            arc_r = 128
            slice_pts = [(cx - arc_r, cy + 38)]
            for i in range(25):
                a = math.pi * (i / 24)
                slice_pts.append((cx - math.cos(a) * arc_r, cy + 38 - math.sin(a) * arc_r * 0.88))
            p.shape(slice_pts, (132, 206, 146), stroke_w=sw * 0.88, wobble=2.2)
            inner_s = [(cx + (x - cx) * 0.84, cy + 34 + (y - (cy + 38)) * 0.84) for x, y in slice_pts]
            p.shape(inner_s, col, stroke_w=sw * 0.55, gloss=True)
            for sx, sy in [(-46, -12), (0, -34), (48, -10), (-22, 10), (26, 12)]:
                p.draw.ellipse([cx + sx - 7, cy + sy - 10, cx + sx + 7, cy + sy + 10], fill=(82, 54, 44))
        elif "pineapple" in low:
            for ang in (-0.55, -0.2, 0.2, 0.55):
                p.leaf(cx - 12 + ang * 70, cy - 118, 48, 20, rot=-math.pi / 2 + ang, color=(136, 204, 132), stroke_w=sw * 0.65)
            p.shape(ellipse_pts(cx - 12, cy + 6, 86, 104, 34), col, stroke_w=sw * 0.88, wobble=2.2, gloss=True)
            for d in (-48, 0, 48):
                p.crayon_stroke([(cx - 64 + d * 0.4, cy - 58), (cx + 40 + d * 0.4, cy + 68)], width=sw * 0.4, color=darken(col, 0.35), closed=False)
                p.crayon_stroke([(cx + 40 + d * 0.4, cy - 58), (cx - 64 + d * 0.4, cy + 68)], width=sw * 0.4, color=darken(col, 0.35), closed=False)
            draw_glass_jar(cx + 132, cy + 38, 76, 102, lighten(col, 0.2))
        elif "banana" in low:
            # Curved golden bananas + cream sundae bowl!
            for bx, by, rot in [(-58, -14, -0.35), (-14, -26, -0.15), (34, -10, 0.15)]:
                ban = quad_bezier((cx + bx - 54, cy + by - 46), (cx + bx, cy + by + 56), (cx + bx + 64, cy + by - 30), 16)
                ban += quad_bezier((cx + bx + 64, cy + by - 30), (cx + bx + 4, cy + by + 10), (cx + bx - 54, cy + by - 46), 16)
                p.shape(ban, col, stroke_w=sw * 0.78, wobble=1.5, gloss=True)
            draw_basket(cx - 10, cy + 44, 210, 105)
        else:
            # Plump whole tropical fruit + appetizing cut half!
            p.shape(ellipse_pts(cx - 56, cy + 6, 92, 86, 32), col, stroke_w=sw * 0.88, wobble=2.2, gloss=True)
            p.leaf(cx - 56, cy - 86, 40, 20, rot=-0.45, color=leaf_g, stroke_w=sw * 0.65)
            # Cut half right
            p.shape(ellipse_pts(cx + 88, cy + 28, 78, 74, 30), col, stroke_w=sw * 0.82, wobble=1.8)
            p.shape(ellipse_pts(cx + 88, cy + 28, 60, 56, 26), lighten(col, 0.62) if "dragon" not in low else (252, 248, 250), stroke_w=sw * 0.5)
            if "dragon" in low:
                for dx, dy in [(-24, -12), (0, -24), (24, -8), (-16, 16), (14, 18), (0, 2)]:
                    p.draw.ellipse([cx + 88 + dx - 5, cy + 28 + dy - 5, cx + 88 + dx + 5, cy + 28 + dy + 5], fill=(76, 52, 48))

    elif any(k in low for k in ("hazelnut", "almond", "walnut", "peanut", "pistachio", "chestnut", "macadamia", "ruby_cocoa", "black_sesame", "gingerbread")):
        if "gingerbread" in low:
            # Cute frosted gingerbread bunny/cookie on wooden bakery tray!
            tray = rounded_rect_pts(cx - 140, cy + 42, cx + 140, cy + 92, 18)
            p.shape(tray, (236, 198, 152), stroke_w=sw * 0.8)
            p.shape(ellipse_pts(cx - 32, cy - 28, 68, 64, 28), col, stroke_w=sw * 0.82, wobble=2.0)
            p.shape(ellipse_pts(cx - 32, cy + 34, 58, 44, 26), col, stroke_w=sw * 0.78, wobble=1.8)
            p.kawaii_face(cx - 32, cy - 26, scale=0.48, blush_col=(249, 174, 194), mouth_style="smile")
            draw_glass_jar(cx + 112, cy + 16, 86, 118, (255, 224, 134))
        elif "chestnut_montblanc" in low:
            # Signature swirled chestnut Mont Blanc dessert dome + chestnuts!
            p.shape(ellipse_pts(cx - 16, cy + 56, 122, 38, 30), cream, stroke_w=sw * 0.82)
            dome = arch_pts(cx - 102, cy - 72, cx + 70, cy + 56, 24)
            p.shape(dome, col, stroke_w=sw * 0.85, wobble=2.0, gloss=True)
            for ry in (-42, -16, 10, 34):
                p.crayon_stroke([(cx - 86, cy + ry), (cx + 56, cy + ry)], width=sw * 0.55, color=darken(col, 0.25), closed=False)
            p.shape(ellipse_pts(cx - 16, cy - 82, 32, 26, 20), (146, 94, 64), stroke_w=sw * 0.7, gloss=True)
            draw_glass_jar(cx + 132, cy + 32, 78, 104, lighten(col, 0.22))
        else:
            # Cozy basket brimming with plump nuts / cocoa pods / sesame!
            for ox, oy, r, rot in [(-54, -40, 36, -0.3), (0, -56, 40, 0.0), (54, -36, 36, 0.35), (-26, -18, 34, 0.15), (28, -20, 34, -0.2)]:
                nut = ellipse_pts(cx - 24 + ox, cy + oy, r, r * 0.82, 22, rot=rot)
                p.shape(nut, col, stroke_w=sw * 0.68, wobble=1.4, gloss=True)
                p.shape(ellipse_pts(cx - 24 + ox, cy + oy - r * 0.42, r * 0.55, r * 0.28, 14, rot=rot), darken(col, 0.24), stroke_w=sw * 0.42)
            draw_basket(cx - 24, cy + 28, 226, 130)
            draw_glass_jar(cx + 136, cy + 28, 82, 110, lighten(col, 0.28))

    elif any(k in low for k in ("red_bean_mochi", "taro_purple_yam")):
        # Stacked plump pastel mochi balls on a wooden tray + ceramic bowl!
        p.shape(rounded_rect_pts(cx - 144, cy + 44, cx + 108, cy + 90, 18), (226, 184, 136), stroke_w=sw * 0.8)
        for mx, my, mr in [(-68, 16, 54), (24, 16, 54), (-22, -46, 54)]:
            m = pear_pts(cx + mx, cy + my, mr * 0.86, mr * 1.04, mr * 0.82)
            p.shape(m, lighten(col, 0.28), stroke_w=sw * 0.78, wobble=1.8, gloss=True)
        p.leaf(cx - 22, cy - 102, 34, 16, rot=-0.35, color=leaf_g, stroke_w=sw * 0.55)
        draw_glass_jar(cx + 138, cy + 26, 78, 108, col)

    else:
        # Classic orchard fruit basket (peach, cherry, grape, lychee, green apple, mangosteen, fig, apricot, snow pear, pomegranate, rum raisin)
        is_cluster = any(k in low for k in ("grape", "rum_raisin", "cherry"))
        if is_cluster:
            offsets = [(-44, -64, 28), (0, -70, 30), (44, -62, 28), (-28, -32, 30), (26, -32, 30), (0, -8, 30)]
        else:
            offsets = [(-56, -42, 42), (0, -56, 46), (56, -40, 42), (-26, -20, 40), (28, -22, 40)]
        for ox, oy, r in offsets:
            p.shape(ellipse_pts(cx - 24 + ox, cy + oy, r, r * 0.96, 26), col, stroke_w=sw * 0.72, wobble=1.6, gloss=True)
        p.leaf(cx - 72, cy - 96, 36, 18, rot=-0.5, color=leaf_g, stroke_w=sw * 0.58)
        p.leaf(cx + 26, cy - 100, 34, 16, rot=0.45, color=lighten(leaf_g, 0.2), stroke_w=sw * 0.58)
        draw_basket(cx - 24, cy + 28, 224, 130)
        draw_glass_jar(cx + 136, cy + 28, 82, 114, lighten(col, 0.16), (242, 198, 152))


def render_station(st: dict[str, Any]) -> Image.Image:
    sid = st["id"]
    seed = stable_seed("station_" + sid)
    S = 1152  # 3x supersampled for 384x384!
    p = CrayonPainter(S, S, seed=seed)

    col = hex_rgb(st.get("color_hex", "#F9B8CE"))
    cream = (255, 248, 234)
    wood_l = hex_rgb(WOOD_LIGHT)
    wood_m = hex_rgb(WOOD_MID)
    wood_d = hex_rgb(WOOD_DARK)
    sw = 13.0

    # Vary stall silhouette gently across 3 classic cozy bakery designs (matching ing_apple.png!)
    variant = seed % 3
    cx = S * 0.50

    # 1) Back vertical wooden awning posts (left & right)
    post_xs = (210, 916) if variant != 2 else (228, 898)
    for px in post_xs:
        post = rounded_rect_pts(px - 22, 232, px + 22, 740, 10)
        p.shape(post, wood_m, stroke_w=sw * 0.88, wobble=2.2)

    # 2) Lower honey-wood counter body & open storage shelf with cute jars/bowls!
    # Back cabinet legs
    for lx in (210, 916):
        p.shape(rounded_rect_pts(lx - 24, 650, lx + 24, 982, 10), wood_d, stroke_w=sw * 0.88, wobble=2.0)

    # Lower recessed shelf panel
    shelf_bg = rounded_rect_pts(222, 704, 904, 916, 14)
    p.shape(shelf_bg, darken(wood_m, 0.12), stroke_w=sw * 0.85, wobble=2.2)

    # Little storage jars & spice pots neatly lined up on the bottom shelf (like ing_apple.png!)
    jar_cols = [lighten(col, 0.18), (255, 232, 166), (206, 234, 222), (249, 198, 214), lighten(col, 0.35)]
    for i, jx in enumerate(range(300, 845, 118)):
        jc = jar_cols[(i + seed) % len(jar_cols)]
        jh = 82 + ((i + seed) % 3) * 14
        jar = rounded_rect_pts(jx - 36, 892 - jh, jx + 36, 896, 16)
        p.shape(jar, jc, stroke_w=sw * 0.68, wobble=1.4, gloss=True)
        p.shape(rounded_rect_pts(jx - 28, 892 - jh - 18, jx + 28, 892 - jh + 4, 8), wood_l, stroke_w=sw * 0.58)

    # Lower shelf wooden plank ledge
    p.shape(rounded_rect_pts(198, 892, 928, 944, 14), wood_l, stroke_w=sw * 0.90, wobble=2.2)

    # Front counter legs (slightly taller & lighter for crisp 3/4 depth)
    for lx in (198, 928):
        p.shape(rounded_rect_pts(lx - 26, 636, lx + 26, 1004, 12), wood_l, stroke_w=sw * 0.90, wobble=2.2)

    # Optional cute cart wheel on left/right for variant 1!
    if variant == 1:
        for wx in (250, 876):
            p.shape(ellipse_pts(wx, 972, 62, 62, 28), wood_m, stroke_w=sw * 0.85, wobble=1.8)
            p.shape(ellipse_pts(wx, 972, 34, 34, 20), cream, stroke_w=sw * 0.65)
            p.shape(ellipse_pts(wx, 972, 14, 14, 14), col, stroke_w=sw * 0.55)

    # 3) Main Countertop Surface (slightly angled 3/4 cozy bakery table top!)
    top_poly = [
        (166, 616), (222, 540), (930, 540), (986, 616),
    ]
    p.shape(top_poly, lighten(wood_l, 0.22), stroke_w=sw * 0.92, wobble=2.4)
    # Front fascia lip of counter with cute drawer / scalloped wood trim
    front_lip = rounded_rect_pts(166, 614, 986, 718, 16)
    p.shape(front_lip, wood_l, stroke_w=sw * 0.92, wobble=2.4)
    # Wood plank grain strokes & charming brass drawer pull in center
    p.shape(rounded_rect_pts(370, 636, 782, 696, 12), lighten(wood_l, 0.14), stroke_w=sw * 0.62, wobble=1.6)
    p.shape(ellipse_pts(cx, 666, 18, 18, 18), (255, 224, 134), stroke_w=sw * 0.58, gloss=True)

    # 4) HERO INGREDIENT CENTERPIECE ON COUNTERTOP (Boldly scaled up 1.38x like ing_apple.png!)
    prop_canvas = CrayonPainter(S, S, seed=seed + 77)
    _draw_station_centerpiece(prop_canvas, sid, cx, 500, col, sw * 0.88)
    pbbox = prop_canvas.img.getbbox()
    if pbbox:
        pcrop = prop_canvas.img.crop(pbbox)
        sc = 1.36
        nw = min(740, int(round(pcrop.width * sc)))
        nh = min(380, int(round(pcrop.height * sc)))
        # Preserve aspect ratio cleanly
        fit = min(nw / max(1, pcrop.width), nh / max(1, pcrop.height))
        rw, rh = max(1, int(round(pcrop.width * fit))), max(1, int(round(pcrop.height * fit)))
        pres = pcrop.resize((rw, rh), Image.Resampling.LANCZOS)
        p.img.alpha_composite(pres, (int(cx - rw * 0.5), int(596 - rh)))

    # 5) Striped Scalloped Pastel Awning Canopy overhead (iconic Starbucks x Cinnamoroll bakery vibe!)
    awn_y0, awn_y1 = 144, 326
    awn_x0, awn_x1 = 148, 1004
    num_stripes = 7
    stripe_w = (awn_x1 - awn_x0) / num_stripes
    # Subtle arched/sloped canopy top
    for i in range(num_stripes):
        sx0 = awn_x0 + i * stripe_w
        sx1 = sx0 + stripe_w
        # Slight top perspective taper
        tx0 = 194 + i * ((958 - 194) / num_stripes)
        tx1 = 194 + (i + 1) * ((958 - 194) / num_stripes)
        scol = col if i % 2 == 0 else cream
        panel = [(tx0, awn_y0), (tx1, awn_y0), (sx1, awn_y1), (sx0, awn_y1)]
        p.shape(panel, scol, stroke_w=sw * 0.80, wobble=2.0, shade=0.18, light=0.22)
        # Plump rounded scalloped valances hanging along bottom edge of awning!
        sc_cx = (sx0 + sx1) * 0.5
        sc_r = stripe_w * 0.52
        scallop = ellipse_pts(sc_cx, awn_y1 + 6, sc_r, sc_r * 0.52, segs=22)
        p.shape(scallop, scol, stroke_w=sw * 0.78, wobble=1.6)

    # Top wooden roof beam bar with rounded finials
    p.shape(rounded_rect_pts(178, 122, 974, 158, 16), wood_l, stroke_w=sw * 0.88, wobble=2.0)
    # Cute garland charms hanging along the roof bar!
    for gx in (280, 440, 600, 760, 890):
        if variant == 0:
            p.flower(gx, 162, 24, col, (255, 228, 136), petals=5, stroke_w=sw * 0.48)
        elif variant == 1:
            p.shape(star_pts(gx, 164, 24, 11, 5), (255, 228, 138), stroke_w=sw * 0.48, gloss=True)
        else:
            p.shape(heart_pts(gx, 164, 22), col, stroke_w=sw * 0.48, gloss=True)

    # Cozy warm sparkles
    p.sparkle(162, 412, 26, (255, 232, 146))
    p.sparkle(992, 392, 22, lighten(col, 0.35))

    return add_sticker_halo_and_finish(p.img, 384, 384, halo_px_final=8.5, margin_ratio=0.05)


# ==============================================================================
# CATEGORY 3: 55 REMAINING REST FACILITIES (384x384, Bespoke Storybook Props)
# ==============================================================================
def render_rest_station(rs: dict[str, Any]) -> Image.Image:
    rid = rs["id"]
    seed = stable_seed("rest_" + rid)
    S = 1152
    p = CrayonPainter(S, S, seed=seed)

    acc = hex_rgb(rs.get("accent_hex", "#FAD4E2"))
    cream = (255, 248, 234)
    wood_l = hex_rgb(WOOD_LIGHT)
    wood_m = hex_rgb(WOOD_MID)
    wood_d = hex_rgb(WOOD_DARK)
    leaf_g = (150, 208, 144)
    pink = hex_rgb(PINK_SOFT)
    gold = (255, 226, 138)
    sw = 13.0
    cx, cy = S * 0.50, S * 0.54
    low = rid.lower()

    # Bespoke hand-drawn storybook illustrations covering ALL 55 rest facilities!
    if "garden" in low or "greenhouse" in low or "ikebana" in low:
        if "greenhouse" in low:
            # Glass pastel conservatory dome + potted mint & tiny watering can!
            frame = arch_pts(206, 178, 946, 926, 30)
            p.shape(frame, (226, 246, 242), stroke_w=sw, wobble=2.6, gloss=True)
            # Pane crossbars
            for mx in (385, 576, 767):
                p.crayon_stroke([(mx, 224), (mx, 916)], width=sw * 0.58, color=wood_m, closed=False)
            p.crayon_stroke([(214, 540), (938, 540)], width=sw * 0.58, color=wood_m, closed=False)
            # Potted plants inside
            for px, pc in [(356, acc), (576, (162, 218, 152)), (796, pink)]:
                p.shape([(px - 58, 760), (px + 58, 760), (px + 42, 888), (px - 42, 888)], (224, 158, 118), stroke_w=sw * 0.78)
                for ang in (-0.6, 0.0, 0.6):
                    p.leaf(px + ang * 65, 704, 52, 28, rot=ang - 0.8, color=leaf_g, stroke_w=sw * 0.62)
                p.flower(px, 668, 42, pc, gold, stroke_w=sw * 0.55)
            p.shape(rounded_rect_pts(178, 888, 974, 956, 18), wood_l, stroke_w=sw * 0.9)
        elif "ikebana" in low:
            # Wooden tokonoma stand + glazed ceramic vase + sakura candy branches!
            p.shape(rounded_rect_pts(224, 796, 928, 884, 18), wood_m, stroke_w=sw * 0.9)
            for lx in (284, 868):
                p.shape(rounded_rect_pts(lx - 26, 876, lx + 26, 952, 10), wood_d, stroke_w=sw * 0.82)
            # Curved branches arching gracefully
            br1 = quad_bezier((560, 560), (420, 340), (268, 250), 18)
            br2 = quad_bezier((586, 560), (740, 360), (880, 290), 18)
            p.crayon_stroke(br1, width=sw * 1.1, color=wood_d, closed=False)
            p.crayon_stroke(br2, width=sw * 1.1, color=wood_d, closed=False)
            # Plump pastel porcelain vase
            vase = pear_pts(576, 660, 74, 134, 156)
            p.shape(vase, (236, 244, 248), stroke_w=sw * 0.92, wobble=2.2, gloss=True)
            p.shape(ellipse_pts(576, 514, 78, 24, 24), cream, stroke_w=sw * 0.72)
            for fx, fy, fr in [(296, 268, 52), (412, 344, 58), (512, 412, 46), (728, 364, 56), (846, 306, 50), (632, 274, 48)]:
                p.flower(fx, fy, fr, acc, gold, stroke_w=sw * 0.62)
        else:
            # Sugar Flower Garden raised wooden flowerbed + blossoms + watering can!
            p.shape(rounded_rect_pts(178, 636, 974, 916, 26), wood_l, stroke_w=sw, wobble=2.6)
            for py in (730, 824):
                p.crayon_stroke([(188, py), (964, py)], width=sw * 0.52, color=wood_d, closed=False)
            p.shape(ellipse_pts(576, 624, 384, 76, 36), (168, 128, 98), stroke_w=sw * 0.82)
            for bx, by, fc in [(310, 520, pink), (455, 456, acc), (595, 496, gold), (745, 462, pink), (855, 536, acc)]:
                p.crayon_stroke([(bx, 620), (bx, by)], width=sw * 0.65, color=leaf_g, closed=False)
                p.leaf(bx - 32, by + 62, 36, 18, rot=-0.5, color=leaf_g, stroke_w=sw * 0.5)
                p.flower(bx, by, 62, fc, gold if fc != gold else cream, stroke_w=sw * 0.68)

    elif "hammock" in low:
        # Cozy Lush Waffle Hammock between blooming wooden posts + plump pillows & pastel throw!
        p.shape(ellipse_pts(cx, 916, 396, 62, 30), (194, 228, 176), stroke_w=sw * 0.82)
        for px in (188, 964):
            p.shape(rounded_rect_pts(px - 32, 240, px + 32, 926, 16), wood_m, stroke_w=sw * 0.95, wobble=2.2)
            p.shape(ellipse_pts(px, 230, 44, 36, 22), wood_l, stroke_w=sw * 0.82)
            p.leaf(px + (46 if px < 500 else -46), 312, 42, 20, rot=(0.4 if px < 500 else -0.4), color=leaf_g, stroke_w=sw * 0.6)
        p.crayon_stroke([(214, 356), (308, 496)], width=sw * 0.95, closed=False)
        p.crayon_stroke([(938, 356), (844, 496)], width=sw * 0.95, closed=False)
        # Thick plump golden waffle hammock body!
        top_c = quad_bezier((256, 466), (576, 560), (896, 466), 22)
        bot_c = quad_bezier((896, 466), (576, 854), (256, 466), 22)
        p.shape(top_c + bot_c, acc, stroke_w=sw * 1.0, wobble=2.6, gloss=True)
        for gx in range(340, 820, 68):
            p.crayon_stroke([(gx, 520), (gx, 720)], width=sw * 0.45, color=darken(acc, 0.28), closed=False)
        # Draped strawberry pastel blanket & TWO plump cream pillows!
        p.shape(rounded_rect_pts(488, 536, 756, 742, 46), pink, stroke_w=sw * 0.82, wobble=2.2, gloss=True)
        p.shape(ellipse_pts(398, 532, 108, 66, 28, rot=0.16), cream, stroke_w=sw * 0.85, wobble=2.0, gloss=True)
        p.shape(ellipse_pts(748, 540, 88, 54, 24, rot=-0.16), (220, 238, 228), stroke_w=sw * 0.78, gloss=True)
        p.ribbon_bow(200, 354, 0.95, pink, cream, stroke_w=sw * 0.68)
        p.ribbon_bow(952, 354, 0.95, pink, cream, stroke_w=sw * 0.68)
        for fx in (260, 892):
            p.flower(fx, 904, 40, pink, gold, stroke_w=sw * 0.58)

    elif "swing" in low:
        # Macaron Swing / Rainbow Cloud Swing!
        if "rainbow" in low:
            rb_cols = [(249, 184, 206), (255, 224, 150), (190, 234, 212), (192, 224, 248), (218, 200, 242)]
            for idx, rc in enumerate(rb_cols):
                r_out = 430 - idx * 38
                arc = [(cx + math.cos(math.pi * (1 - t / 30)) * r_out, 740 - math.sin(math.pi * (1 - t / 30)) * r_out) for t in range(31)]
                p.crayon_stroke(arc, width=42, color=rc, closed=False)
            p.crayon_stroke([(cx + math.cos(math.pi * (1 - t / 30)) * 448, 740 - math.sin(math.pi * (1 - t / 30)) * 448) for t in range(31)], width=sw * 0.85, closed=False)
            for rx in (428, 724):
                p.crayon_stroke([(rx, 372), (rx, 738)], width=sw * 0.68, closed=False)
            p.shape(cloud_pts(cx, 764, 210, 78, bumps=8, bump_amp=0.14), (255, 253, 248), stroke_w=sw * 0.92, wobble=2.2)
            p.sparkle(312, 340, 34, gold)
            p.sparkle(846, 360, 28, pink)
        else:
            # Rich Storybook Floral Macaron Swing with Vine Canopy, Ground Turf & Juicy Double Macaron Seat!
            p.shape(ellipse_pts(cx, 928, 396, 56, 32), (194, 228, 178), stroke_w=sw * 0.82)
            p.crayon_stroke([(224, 926), (324, 216), (828, 216), (928, 926)], width=sw * 3.4, closed=False)
            p.crayon_stroke([(224, 926), (324, 216), (828, 216), (928, 926)], width=sw * 2.1, color=wood_l, closed=False)
            for rx in (408, 744):
                p.crayon_stroke([(rx, 232), (rx, 704)], width=sw * 0.92, color=wood_d, closed=False)
                p.ribbon_bow(rx, 578, 0.72, pink, cream, stroke_w=sw * 0.55)
            # Giant thick luscious double-decker Macaron Cushion Seat + Cream Filling + Strawberry!
            p.shape(rounded_rect_pts(328, 744, 824, 828, 40), acc, stroke_w=sw * 0.95, gloss=True)
            p.shape(cloud_pts(cx, 736, 236, 34, bumps=9, bump_amp=0.14), cream, stroke_w=sw * 0.75)
            p.shape(rounded_rect_pts(328, 636, 824, 724, 42), lighten(acc, 0.14), stroke_w=sw * 0.98, gloss=True)
            p.berry(cx + 128, 608, 42, (238, 114, 138), stroke_w=sw * 0.62)
            # Lush flowering vine across top beam!
            for lx in range(340, 820, 92):
                p.leaf(lx, 236, 46, 22, rot=0.35 if (lx // 92) % 2 == 0 else -0.35, color=leaf_g, stroke_w=sw * 0.55)
            for fx, fc in [(348, pink), (496, gold), (656, cream), (804, pink)]:
                p.flower(fx, 218, 52, fc, gold if fc != gold else pink, stroke_w=sw * 0.62)
            for fx in (276, 876):
                p.flower(fx, 912, 42, pink, gold, stroke_w=sw * 0.58)

    elif any(k in low for k in ("picnic", "feast", "parfait", "teahouse", "latte_pour")):
        # Cozy Food/Tea Picnic / Parfait / Chiffon Cake / Latte Table!
        if "picnic" in low:
            # Angled gingham picnic mat + wobbly caramel pudding + basket!
            mat = [(168, 760), (316, 540), (968, 540), (984, 888), (184, 888)]
            p.shape(mat, (255, 246, 224), stroke_w=sw * 0.92, wobble=2.6)
            for gx in range(280, 920, 120):
                p.crayon_stroke([(gx, 560), (gx - 30, 872)], width=28, color=acc, alpha=110, closed=False)
            # Giant wobbly caramel pudding centerpiece on plate!
            p.shape(ellipse_pts(490, 728, 174, 58, 32), cream, stroke_w=sw * 0.82)
            pud = [(384, 716), (416, 544), (564, 544), (596, 716)]
            p.shape(pud, (255, 228, 134), stroke_w=sw * 0.88, wobble=2.0, gloss=True)
            # Caramel sauce cap
            cap = cloud_pts(490, 554, 86, 36, bumps=6, bump_amp=0.14)
            p.shape(cap, (186, 114, 72), stroke_w=sw * 0.78, gloss=True)
            p.berry(490, 496, 34, (238, 116, 138), stroke_w=sw * 0.6)
            # Picnic basket right
            p.shape(rounded_rect_pts(678, 574, 886, 748, 22), wood_l, stroke_w=sw * 0.85, wobble=2.0)
            p.shape(rounded_rect_pts(664, 544, 900, 594, 16), wood_m, stroke_w=sw * 0.8)
        elif "feast" in low:
            # 3-Tier Strawberry Chiffon Cake Table!
            p.shape(rounded_rect_pts(198, 756, 954, 842, 22), cream, stroke_w=sw * 0.9)
            for lx in (256, 896):
                p.shape(rounded_rect_pts(lx - 26, 836, lx + 26, 958, 10), wood_l, stroke_w=sw * 0.85)
            # 3-tier cake
            for ty, tw, th, tc in [(642, 340, 122, acc), (512, 250, 118, cream), (398, 164, 102, pink)]:
                p.shape(rounded_rect_pts(cx - tw * 0.5, ty, cx + tw * 0.5, ty + th, 24), tc, stroke_w=sw * 0.85, gloss=True)
                p.shape(cloud_pts(cx, ty + 8, tw * 0.52, 24, bumps=7, bump_amp=0.16), (255, 253, 248), stroke_w=sw * 0.62)
            p.berry(cx, 346, 46, (238, 108, 134), stroke_w=sw * 0.68)
        elif "teahouse" in low:
            # Tatami mat + low wood tea table + matcha teapot & dango!
            p.shape(rounded_rect_pts(154, 718, 998, 926, 26), (214, 232, 186), stroke_w=sw * 0.92)
            p.shape(rounded_rect_pts(276, 610, 876, 696, 18), wood_m, stroke_w=sw * 0.88)
            for lx in (326, 826):
                p.shape(rounded_rect_pts(lx - 24, 692, lx + 24, 804, 10), wood_d, stroke_w=sw * 0.82)
            # Matcha teapot + cups + dango
            p.shape(ellipse_pts(482, 514, 92, 78, 30), acc, stroke_w=sw * 0.88, gloss=True)
            p.shape(ellipse_pts(482, 434, 42, 20, 20), darken(acc, 0.14), stroke_w=sw * 0.72)
            for cx2 in (676, 774):
                p.shape(rounded_rect_pts(cx2 - 36, 526, cx2 + 36, 608, 18), cream, stroke_w=sw * 0.75, gloss=True)
                p.shape(ellipse_pts(cx2, 530, 32, 12, 18), acc, stroke_w=sw * 0.45)
        else:
            # Parfait bar / Latte pour-over bar counter with tall sundaes or latte art!
            p.shape(rounded_rect_pts(198, 594, 954, 924, 24), wood_l, stroke_w=sw * 0.95, wobble=2.4)
            p.shape(rounded_rect_pts(166, 548, 986, 616, 18), cream, stroke_w=sw * 0.90)
            if "latte" in low:
                # Gooseneck kettle + bunny-latte mug!
                p.shape(pear_pts(420, 444, 64, 94, 106), (218, 172, 134), stroke_w=sw * 0.85, gloss=True)
                p.crayon_stroke([(504, 480), (586, 412), (620, 446)], width=sw * 0.85, color=wood_d, closed=False)
                p.shape(rounded_rect_pts(620, 428, 816, 550, 36), cream, stroke_w=sw * 0.85, gloss=True)
                p.shape(ellipse_pts(718, 434, 92, 28, 24), (214, 170, 130), stroke_w=sw * 0.65)
                p.shape(ellipse_pts(718, 434, 42, 18, 18), cream, stroke_w=sw * 0.4)
            else:
                # Tall pastel fruit parfait glasses!
                for gx, gc in [(380, pink), (576, gold), (772, (186, 232, 212))]:
                    glass = [(gx - 62, 354), (gx + 62, 354), (gx + 34, 524), (gx - 34, 524)]
                    p.shape(glass, gc, stroke_w=sw * 0.82, gloss=True)
                    p.shape(cloud_pts(gx, 336, 66, 42, bumps=6, bump_amp=0.16), cream, stroke_w=sw * 0.72)
                    p.berry(gx, 280, 26, (238, 114, 138), stroke_w=sw * 0.52)

    elif any(k in low for k in ("carousel", "pony", "rockinghorse")):
        if "carousel" in low:
            # Pastel striped lollipop carousel with mini ponies & alternating roof panels!
            p.shape(ellipse_pts(cx, 892, 376, 82, 36), cream, stroke_w=sw * 0.95)
            p.shape(ellipse_pts(cx, 850, 356, 72, 36), acc, stroke_w=sw * 0.90)
            p.shape(rounded_rect_pts(cx - 42, 368, cx + 42, 846, 16), gold, stroke_w=sw * 0.82)
            for idx_p, (px, py, pc) in enumerate([(344, 646, cream), (576, 696, pink), (808, 636, (210, 238, 226))]):
                p.crayon_stroke([(px, 344), (px, 846)], width=sw * 1.5, closed=False)
                p.crayon_stroke([(px, 344), (px, 846)], width=sw * 0.85, color=gold, closed=False)
                # Adorable chibi carousel pony silhouette!
                p.shape(ellipse_pts(px, py, 94, 58, 26), pc, stroke_w=sw * 0.82, gloss=True)
                p.shape(ellipse_pts(px - 62, py - 56, 48, 38, 20, rot=-0.25), pc, stroke_w=sw * 0.78, gloss=True)
                p.shape(ellipse_pts(px, py - 24, 42, 22, 16), gold if idx_p != 1 else acc, stroke_w=sw * 0.52)
                p.kawaii_eye(px - 74, py - 58, 9, 11)
            # Alternating striped pastel tent roof!
            for s_i in range(6):
                x_l = 186 + s_i * ((966 - 186) / 6)
                x_r = 186 + (s_i + 1) * ((966 - 186) / 6)
                scol = acc if s_i % 2 == 0 else cream
                p.shape([(cx, 152), (x_r, 386), (x_l, 386)], scol, stroke_w=sw * 0.85, wobble=1.8, gloss=True)
                p.shape(ellipse_pts((x_l + x_r) * 0.5, 392, (x_r - x_l) * 0.54, 40, 18), scol, stroke_w=sw * 0.78)
            p.shape(star_pts(cx, 134, 52, 24, 5), gold, stroke_w=sw * 0.78, gloss=True)
        else:
            # Cute Biscuit Pony / Wafer Rocking Horse!
            # Curved wooden rocker blades
            rock = quad_bezier((208, 820), (576, 978), (944, 820), 22)
            p.crayon_stroke(rock, width=sw * 3.0, closed=False)
            p.crayon_stroke(rock, width=sw * 1.8, color=wood_l, closed=False)
            # Pony legs
            for lx in (420, 720):
                p.crayon_stroke([(lx, 620), (lx - 18, 870)], width=sw * 2.4, closed=False)
                p.crayon_stroke([(lx, 620), (lx - 18, 870)], width=sw * 1.4, color=acc, closed=False)
            # Plump horse body + arched neck & head + cute mane + saddle
            p.shape(ellipse_pts(576, 616, 206, 108, 32), acc, stroke_w=sw * 0.92, wobble=2.4, gloss=True)
            p.shape(ellipse_pts(576, 560, 88, 52, 24), pink, stroke_w=sw * 0.78, gloss=True)
            neck = [(392, 594), (326, 388), (446, 370), (492, 558)]
            p.shape(neck, acc, stroke_w=sw * 0.88, wobble=2.0)
            p.shape(ellipse_pts(354, 378, 108, 72, 28, rot=-0.22), acc, stroke_w=sw * 0.9, wobble=2.0, gloss=True)
            p.kawaii_eye(334, 368, 15, 19)
            p.soft_blush(358, 398, 26, 16, pink, alpha=165)
            p.shape(cloud_pts(448, 424, 52, 86, bumps=6, bump_amp=0.16), cream, stroke_w=sw * 0.72)
            p.shape(cloud_pts(796, 600, 68, 48, bumps=6, bump_amp=0.16), cream, stroke_w=sw * 0.75)

    elif any(k in low for k in ("campfire", "hearth", "fireworks")):
        if "hearth" in low:
            # Cozy brick miniature fireplace + roaring warm flame + cocoa mug on mantel!
            p.shape(rounded_rect_pts(206, 322, 946, 926, 24), (242, 224, 202), stroke_w=sw * 0.95, wobble=2.4)
            p.shape(rounded_rect_pts(168, 286, 984, 358, 18), wood_m, stroke_w=sw * 0.92)
            p.shape(arch_pts(356, 486, 796, 922, 24), (92, 64, 54), stroke_w=sw * 0.9)
            # Glowing warm flame
            p.soft_glow(cx, 740, 180, 160, (255, 196, 102), alpha=120)
            fl = [(cx, 546), (cx + 92, 742), (cx + 68, 860), (cx - 68, 860), (cx - 92, 742)]
            p.shape(fl, (255, 166, 96), stroke_w=sw * 0.82, wobble=3.0, gloss=True)
            p.shape(ellipse_pts(cx, 780, 56, 68, 22), (255, 232, 138), stroke_w=sw * 0.55)
            # Cocoa mug with marshmallows on mantel!
            p.shape(rounded_rect_pts(512, 174, 640, 286, 24), acc, stroke_w=sw * 0.82, gloss=True)
            p.shape(cloud_pts(576, 170, 56, 24, bumps=5, bump_amp=0.16), cream, stroke_w=sw * 0.65)
        elif "fireworks" in low:
            # Festive pastel candy fireworks crate + bursting star-flowers above!
            p.shape(rounded_rect_pts(356, 648, 796, 926, 24), acc, stroke_w=sw * 0.92, wobble=2.2, gloss=True)
            for sx, sy, sr, sc in [(310, 326, 92, pink), (576, 228, 114, gold), (840, 344, 88, (186, 228, 248))]:
                p.soft_glow(sx, sy, sr * 1.2, sr * 1.2, sc, alpha=110)
                p.shape(star_pts(sx, sy, sr, sr * 0.42, 8), sc, stroke_w=sw * 0.72, gloss=True)
                p.crayon_stroke([(cx, 648), (sx, sy + sr * 0.4)], width=sw * 0.5, color=lighten(sc, 0.3), closed=False)
        else:
            # Star Campfire with logs, warm flames, stone ring & marshmallow stick!
            p.soft_glow(cx, 560, 260, 220, (255, 204, 112), alpha=120)
            for rot in (-0.32, 0.32):
                log = rounded_rect_pts(cx - 210, 740, cx + 210, 822, 26)
                cs, sn = math.cos(rot), math.sin(rot)
                log = [(cx + (x - cx) * cs - (y - 781) * sn, 781 + (x - cx) * sn + (y - 781) * cs) for x, y in log]
                p.shape(log, wood_m, stroke_w=sw * 0.88, wobble=2.2)
            fl = [(cx, 320), (cx + 150, 620), (cx + 124, 780), (cx - 124, 780), (cx - 150, 620)]
            p.shape(fl, (255, 168, 92), stroke_w=sw * 0.9, wobble=3.4, gloss=True)
            p.shape(ellipse_pts(cx, 650, 88, 112, 26), (255, 232, 134), stroke_w=sw * 0.65)
            # Stone ring
            for sx in range(266, 896, 124):
                p.shape(ellipse_pts(sx, 846, 68, 44, 20), (218, 204, 192), stroke_w=sw * 0.8)
            # Marshmallow skewer!
            p.crayon_stroke([(896, 360), (660, 520)], width=sw * 0.85, closed=False)
            p.shape(rounded_rect_pts(618, 490, 692, 558, 18), cream, stroke_w=sw * 0.78, gloss=True)

    elif any(k in low for k in ("fountain", "surf", "waterslide", "watermill")):
        if "watermill" in low:
            # Cozy timber house + spinning honey-wood waterwheel in amber maple syrup pool!
            p.shape(ellipse_pts(cx, 886, 364, 72, 34), (242, 186, 108), stroke_w=sw * 0.88, gloss=True)
            p.shape(rounded_rect_pts(234, 412, 654, 868, 22), cream, stroke_w=sw * 0.92)
            p.shape([(184, 440), (444, 212), (704, 440)], acc, stroke_w=sw * 0.95)
            # Waterwheel on right
            wx, wy = 716, 646
            p.shape(ellipse_pts(wx, wy, 198, 198, 36), wood_l, stroke_w=sw * 0.92, wobble=2.2)
            p.shape(ellipse_pts(wx, wy, 134, 134, 30), (242, 226, 196), stroke_w=sw * 0.75)
            for k in range(8):
                a = math.tau * k / 8
                p.crayon_stroke([(wx, wy), (wx + math.cos(a) * 194, wy + math.sin(a) * 194)], width=sw * 0.78, color=wood_d, closed=False)
            p.shape(ellipse_pts(wx, wy, 36, 36, 18), gold, stroke_w=sw * 0.7)
        elif "waterslide" in low:
            # Peach syrup spiral waterslide into pastel cloud splash pool!
            p.shape(ellipse_pts(cx, 856, 376, 98, 36), (192, 236, 250), stroke_w=sw * 0.95, gloss=True)
            # Curved glossy peach slide chute
            ch1 = cubic_bezier((300, 240), (880, 320), (220, 620), (740, 820), 28)
            p.crayon_stroke(ch1, width=148, closed=False)
            p.crayon_stroke(ch1, width=122, color=acc, closed=False)
            p.crayon_stroke(ch1, width=78, color=lighten(acc, 0.35), closed=False)
            # Ladder steps on left
            p.crayon_stroke([(260, 240), (240, 820)], width=sw * 1.2, color=wood_m, closed=False)
            p.sparkle(750, 790, 36, (255, 255, 255))
        elif "surf" in low:
            # Soda Wave Pool + Lemon Slice Surfboard!
            p.shape(ellipse_pts(cx, 810, 396, 134, 36), acc, stroke_w=sw * 0.95, gloss=True)
            wave = cloud_pts(cx, 668, 320, 118, bumps=7, bump_amp=0.16)
            p.shape(wave, lighten(acc, 0.32), stroke_w=sw * 0.85, gloss=True)
            # Lemon surfboard!
            sb = ellipse_pts(cx + 26, 512, 112, 238, 32, rot=0.35)
            p.shape(sb, (255, 232, 126), stroke_w=sw * 0.92, wobble=2.2, gloss=True)
            p.shape(ellipse_pts(cx + 26, 512, 74, 178, 28, rot=0.35), cream, stroke_w=sw * 0.55)
        else:
            # Tiered Pearl Bubble Fountain + floating pastel bubbles!
            p.shape(ellipse_pts(cx, 824, 344, 108, 36), (236, 246, 252), stroke_w=sw * 0.95)
            p.shape(ellipse_pts(cx, 804, 294, 78, 32), acc, stroke_w=sw * 0.72, gloss=True)
            p.shape(rounded_rect_pts(cx - 56, 464, cx + 56, 788, 20), cream, stroke_w=sw * 0.85)
            p.shape(ellipse_pts(cx, 540, 210, 62, 30), (246, 250, 255), stroke_w=sw * 0.85)
            p.shape(ellipse_pts(cx, 528, 172, 42, 26), acc, stroke_w=sw * 0.62, gloss=True)
            for bx, by, br, bc in [(340, 312, 62, acc), (576, 244, 78, pink), (806, 332, 56, gold), (464, 412, 44, (218, 200, 246))]:
                p.shape(ellipse_pts(bx, by, br, br, 26), lighten(bc, 0.35), stroke_w=sw * 0.68, alpha=215, gloss=True)
                p.glossy_highlight(bx - br * 0.3, by - br * 0.3, br * 0.24, br * 0.16, rot=-0.5, alpha=245)

    elif any(k in low for k in ("armchair", "croissant", "teepee", "observatory", "yoga_mat", "burrow_tower")):
        if "croissant" in low:
            # Giant Flaky Golden Crescent Croissant Sleeping Nest with Plush Pillow & Berry Cushion!
            # Layered flaky golden crescent lobes wrapping a super cozy center!
            for lx, ly, rx, ry, rot in [
                (cx - 246, 682, 132, 118, -0.55), (cx + 246, 682, 132, 118, 0.55),
                (cx - 178, 526, 156, 132, -0.35), (cx + 178, 526, 156, 132, 0.35),
                (cx, 444, 198, 138, 0.0),
            ]:
                p.shape(ellipse_pts(lx, ly, rx, ry, 28, rot=rot), acc, stroke_w=sw * 0.95, wobble=2.2, gloss=True)
            # Plump pastel plush inner cushion + mini pillow + strawberry blanket!
            p.shape(ellipse_pts(cx, 668, 256, 156, 34), cream, stroke_w=sw * 0.92, wobble=2.2, gloss=True)
            p.shape(ellipse_pts(cx - 56, 636, 108, 66, 26, rot=-0.12), pink, stroke_w=sw * 0.78, gloss=True)
            p.shape(ellipse_pts(cx + 84, 688, 118, 68, 26, rot=0.14), (220, 238, 228), stroke_w=sw * 0.75, gloss=True)
            p.ribbon_bow(cx - 56, 636, 0.72, cream, gold, stroke_w=sw * 0.55)
            p.sparkle(250, 340, 34, gold)
        elif "teepee" in low:
            # Waffle Cone Teepee Tent with cushions inside!
            p.crayon_stroke([(576, 174), (484, 300)], width=sw * 1.2, color=wood_m, closed=False)
            p.crayon_stroke([(576, 174), (668, 300)], width=sw * 1.2, color=wood_m, closed=False)
            tent = [(214, 906), (576, 210), (938, 906)]
            p.shape(tent, acc, stroke_w=sw * 0.98, wobble=2.6, gloss=True)
            # Inner doorway opening + pastel pillows
            door = [(444, 906), (576, 512), (708, 906)]
            p.shape(door, (132, 92, 76), stroke_w=sw * 0.85)
            p.shape(ellipse_pts(520, 846, 72, 48, 22), pink, stroke_w=sw * 0.72, gloss=True)
            p.shape(ellipse_pts(626, 854, 68, 44, 22), cream, stroke_w=sw * 0.72, gloss=True)
            p.ribbon_bow(576, 476, 1.0, pink, stroke_w=sw * 0.68)
        elif "observatory" in low:
            # Starry Cloud Observatory Rug + Brass Telescope!
            p.shape(cloud_pts(cx, 774, 384, 152, bumps=10, bump_amp=0.10), acc, stroke_w=sw * 0.92, wobble=2.4)
            for sx, sy in [(380, 774), (764, 780), (576, 834)]:
                p.shape(star_pts(sx, sy, 32, 14, 5), gold, stroke_w=sw * 0.5)
            # Brass telescope on wooden tripod
            for lx in (444, 576, 708):
                p.crayon_stroke([(576, 512), (lx, 754)], width=sw * 1.15, color=wood_m, closed=False)
            tube = rounded_rect_pts(356, 360, 796, 464, 26)
            cs, sn = math.cos(-0.42), math.sin(-0.42)
            tube = [(576 + (x - 576) * cs - (y - 412) * sn, 412 + (x - 576) * sn + (y - 412) * cs) for x, y in tube]
            p.shape(tube, gold, stroke_w=sw * 0.92, wobble=2.0, gloss=True)
            p.sparkle(832, 260, 40, gold)
        elif "yoga" in low:
            # Cloud Yoga Mat + rolled bolster + lotus cushion!
            mat = [(194, 780), (356, 540), (964, 624), (802, 896)]
            p.shape(mat, acc, stroke_w=sw * 0.95, wobble=2.6, gloss=True)
            p.shape(ellipse_pts(276, 658, 56, 128, 26, rot=0.52), lighten(acc, 0.25), stroke_w=sw * 0.85)
            p.shape(cloud_pts(584, 674, 134, 66, bumps=7, bump_amp=0.15), cream, stroke_w=sw * 0.82, gloss=True)
            p.flower(584, 564, 58, pink, gold, stroke_w=sw * 0.65)
        elif "burrow_tower" in low:
            # Plush 2-tier Bunny Climbing Condo Tower!
            p.shape(rounded_rect_pts(224, 834, 928, 926, 24), acc, stroke_w=sw * 0.92)
            for px in (364, 788):
                p.shape(rounded_rect_pts(px - 36, 468, px + 36, 840, 14), wood_l, stroke_w=sw * 0.85)
            # Cozy cubby house on middle tier
            p.shape(rounded_rect_pts(310, 514, 640, 728, 26), cream, stroke_w=sw * 0.88)
            p.shape(arch_pts(402, 578, 548, 724, 18), (118, 84, 68), stroke_w=sw * 0.78)
            # Top perch cushion with bunny ears!
            p.shape(rounded_rect_pts(520, 344, 886, 468, 28), pink, stroke_w=sw * 0.88, gloss=True)
            p.shape(ellipse_pts(704, 344, 152, 42, 26), cream, stroke_w=sw * 0.75)
        else:
            # Overstuffed Cream Puff Armchair!
            p.shape(rounded_rect_pts(256, 286, 896, 760, 110), acc, stroke_w=sw * 0.98, wobble=2.8, gloss=True)
            p.shape(rounded_rect_pts(220, 560, 932, 876, 86), lighten(acc, 0.14), stroke_w=sw * 0.95, wobble=2.6, gloss=True)
            for ax in (244, 908):
                p.shape(ellipse_pts(ax, 668, 82, 134, 28), acc, stroke_w=sw * 0.9, wobble=2.2)
            p.shape(ellipse_pts(cx, 540, 118, 74, 26), pink, stroke_w=sw * 0.78, gloss=True)
            for lx in (310, 842):
                p.shape(rounded_rect_pts(lx - 26, 862, lx + 26, 948, 12), wood_m, stroke_w=sw * 0.82)

    elif any(k in low for k in ("guitar", "karaoke", "dj_booth", "timpani")):
        # Music & Stage Rest Stations!
        if "guitar" in low:
            # Cute caramel acoustic guitar leaning on mini stage!
            p.shape(ellipse_pts(cx, 872, 340, 68, 32), wood_l, stroke_w=sw * 0.88)
            # Guitar body (double figure-8)
            p.shape(ellipse_pts(cx, 704, 178, 154, 32), acc, stroke_w=sw * 0.95, gloss=True)
            p.shape(ellipse_pts(cx, 514, 132, 114, 28), acc, stroke_w=sw * 0.92, gloss=True)
            p.shape(ellipse_pts(cx, 578, 56, 56, 22), (96, 62, 46), stroke_w=sw * 0.78)
            p.shape(rounded_rect_pts(cx - 28, 184, cx + 28, 496, 10), wood_d, stroke_w=sw * 0.85)
            p.shape(rounded_rect_pts(cx - 48, 136, cx + 48, 222, 14), wood_m, stroke_w=sw * 0.82)
            p.ribbon_bow(cx, 444, 0.95, pink, stroke_w=sw * 0.68)
        elif "dj_booth" in low:
            # Pastel Vinyl DJ Booth with Dual Mint-Choco Turntables!
            p.shape(rounded_rect_pts(184, 524, 968, 916, 28), acc, stroke_w=sw * 0.95, wobble=2.4)
            p.shape(rounded_rect_pts(166, 470, 986, 558, 18), cream, stroke_w=sw * 0.9)
            for vx in (370, 782):
                p.shape(ellipse_pts(vx, 424, 128, 74, 30), (96, 70, 60), stroke_w=sw * 0.82)
                p.shape(ellipse_pts(vx, 424, 48, 28, 22), (186, 232, 212) if vx < 500 else pink, stroke_w=sw * 0.6)
            # Big pastel headphones hanging in front
            p.shape(ellipse_pts(cx, 728, 132, 48, 24), gold, stroke_w=sw * 0.78, gloss=True)
        elif "timpani" in low:
            # Caramel Pudding Timpani Kettledrums + mallets!
            for dx, dy, r in [(394, 620, 178), (758, 650, 162)]:
                bowl = arch_pts(dx - r, dy, dx + r, dy + r * 1.25, 22)
                bowl = [(x, dy * 2 + r * 1.25 - y) for x, y in bowl]
                p.shape(bowl, (214, 144, 88), stroke_w=sw * 0.9, gloss=True)
                p.shape(ellipse_pts(dx, dy, r, r * 0.42, 30), acc, stroke_w=sw * 0.85, gloss=True)
            # Crossed mallets
            p.crayon_stroke([(454, 310), (636, 540)], width=sw * 0.9, color=wood_m, closed=False)
            p.crayon_stroke([(704, 310), (520, 540)], width=sw * 0.9, color=wood_m, closed=False)
            p.shape(ellipse_pts(454, 310, 34, 34, 18), cream, stroke_w=sw * 0.72)
            p.shape(ellipse_pts(704, 310, 34, 34, 18), pink, stroke_w=sw * 0.72)
        else:
            # Strawberry Karaoke Music-Box Stage!
            p.shape(ellipse_pts(cx, 868, 356, 78, 32), acc, stroke_w=sw * 0.92, gloss=True)
            p.crayon_stroke([(cx, 380), (cx, 868)], width=sw * 1.4, closed=False)
            p.crayon_stroke([(cx, 380), (cx, 868)], width=sw * 0.8, color=gold, closed=False)
            p.berry(cx, 336, 94, acc, stroke_w=sw * 0.88)
            p.ribbon_bow(cx, 486, 1.15, pink, stroke_w=sw * 0.75)
            p.sparkle(312, 340, 34, gold)
            p.sparkle(840, 360, 30, pink)

    elif any(k in low for k in ("easel", "embroidery", "ceramic", "postbox", "knitting", "yarn")):
        if "easel" in low:
            # Artist wooden easel + frosted biscuit canvas!
            for lx in (310, 576, 842):
                p.crayon_stroke([(576, 198), (lx, 938)], width=sw * 1.5, color=wood_m, closed=False)
            p.shape(rounded_rect_pts(296, 260, 856, 684, 24), cream, stroke_w=sw * 0.95, wobble=2.2)
            # Cute painting of a pastel candy rainbow on canvas!
            p.shape(heart_pts(576, 460, 108), pink, stroke_w=sw * 0.75, gloss=True)
            p.sparkle(420, 360, 28, gold)
            p.sparkle(740, 380, 26, acc)
            p.shape(rounded_rect_pts(256, 672, 896, 728, 16), wood_l, stroke_w=sw * 0.88)
        elif "ceramic" in low:
            # Pottery wheel + cute bunny-ear ceramic mug!
            p.shape(rounded_rect_pts(240, 740, 912, 916, 28), wood_l, stroke_w=sw * 0.92)
            p.shape(ellipse_pts(cx, 696, 286, 78, 32), (222, 212, 200), stroke_w=sw * 0.9)
            # Bunny mug being sculpted!
            p.shape(ellipse_pts(cx - 56, 368, 34, 86, 20, rot=-0.12), acc, stroke_w=sw * 0.82)
            p.shape(ellipse_pts(cx + 56, 368, 34, 86, 20, rot=0.12), acc, stroke_w=sw * 0.82)
            p.shape(rounded_rect_pts(cx - 126, 440, cx + 126, 684, 52), acc, stroke_w=sw * 0.92, gloss=True)
            p.kawaii_face(cx, 558, scale=0.72, blush_col=pink, mouth_style="bunny_w")
        elif "postbox" in low:
            # Sakura Postcard Writing Desk + Pink Postbox!
            p.shape(rounded_rect_pts(206, 560, 946, 646, 18), wood_l, stroke_w=sw * 0.92)
            for lx in (256, 896):
                p.shape(rounded_rect_pts(lx - 26, 642, lx + 26, 938, 10), wood_m, stroke_w=sw * 0.88)
            # Envelope with heart seal + mini postbox!
            p.shape(rounded_rect_pts(276, 424, 576, 560, 14), cream, stroke_w=sw * 0.82)
            p.crayon_stroke([(286, 434), (426, 514), (566, 434)], width=sw * 0.65, closed=False)
            p.shape(heart_pts(426, 502, 24), pink, stroke_w=sw * 0.5)
            p.shape(arch_pts(646, 286, 876, 560, 20), acc, stroke_w=sw * 0.9, gloss=True)
            p.shape(rounded_rect_pts(696, 392, 826, 420, 8), (112, 74, 62), stroke_w=sw * 0.55)
        elif "embroidery" in low:
            # Wooden embroidery hoop stand with stitched candy motif!
            p.shape(rounded_rect_pts(310, 840, 842, 916, 22), wood_l, stroke_w=sw * 0.9)
            p.shape(rounded_rect_pts(cx - 28, 676, cx + 28, 846, 10), wood_m, stroke_w=sw * 0.85)
            p.shape(ellipse_pts(cx, 464, 256, 256, 36), wood_l, stroke_w=sw * 0.95)
            p.shape(ellipse_pts(cx, 464, 214, 214, 34), cream, stroke_w=sw * 0.8)
            p.flower(cx, 464, 96, acc, gold, stroke_w=sw * 0.68)
            p.ribbon_bow(cx, 214, 1.0, pink, stroke_w=sw * 0.68)
        else:
            # Knitting / Spun-Sugar Yarn Basket overflowing with fluffy pastel yarn balls!
            for bx, by, br, bc in [(420, 486, 128, acc), (696, 512, 120, pink), (564, 392, 118, (206, 234, 222))]:
                p.shape(ellipse_pts(bx, by, br, br, 28), bc, stroke_w=sw * 0.85, wobble=2.2, gloss=True)
                for k in (-34, 0, 34):
                    arc = quad_bezier((bx - br * 0.72, by + k), (bx, by + k - 34), (bx + br * 0.72, by + k), 12)
                    p.crayon_stroke(arc, width=sw * 0.45, color=darken(bc, 0.28), closed=False)
            # Wicker basket below
            bask = [(210, 588), (942, 588), (856, 916), (296, 916)]
            p.shape(bask, wood_l, stroke_w=sw * 0.95, wobble=2.4)
            p.shape(rounded_rect_pts(184, 548, 968, 616, 22), lighten(wood_l, 0.16), stroke_w=sw * 0.9)
            # Knitting needles poking out
            p.crayon_stroke([(280, 260), (464, 520)], width=sw * 0.9, closed=False)
            p.shape(ellipse_pts(280, 260, 26, 26, 16), gold, stroke_w=sw * 0.65)

    elif any(k in low for k in ("donut_wheel", "gym", "hopper_ball", "soccer", "mini_golf", "seesaw", "sled")):
        if "donut_wheel" in low:
            # Giant Frosted Sprinkled Donut Running Wheel on wooden A-stand!
            p.shape(ellipse_pts(cx, 496, 336, 336, 40), (236, 186, 134), stroke_w=sw * 0.98, wobble=2.6, gloss=True)
            p.shape(cloud_pts(cx, 480, 310, 304, bumps=10, bump_amp=0.06), acc, stroke_w=sw * 0.72)
            p.shape(ellipse_pts(cx, 496, 132, 132, 30), (255, 253, 247), stroke_w=sw * 0.92)
            # Cute sprinkles!
            for sx, sy, sc in [(370, 320, gold), (740, 330, (186, 232, 212)), (576, 230, cream), (310, 520, pink), (840, 510, gold)]:
                p.shape(rounded_rect_pts(sx - 24, sy - 10, sx + 24, sy + 10, 8), sc, stroke_w=sw * 0.45)
            p.crayon_stroke([(cx, 496), (344, 924)], width=sw * 1.8, color=wood_m, closed=False)
            p.crayon_stroke([(cx, 496), (808, 924)], width=sw * 1.8, color=wood_m, closed=False)
            p.shape(rounded_rect_pts(266, 896, 886, 948, 16), wood_l, stroke_w=sw * 0.9)
        elif "seesaw" in low:
            # Pocky Biscuit Seesaw!
            p.shape([(464, 906), (cx, 668), (688, 906)], wood_m, stroke_w=sw * 0.92)
            # Tilted strawberry-dipped pocky plank
            pl = [(174, 520), (968, 760), (944, 834), (150, 594)]
            p.shape(pl, (232, 186, 134), stroke_w=sw * 0.95, wobble=2.2)
            dip = [(554, 634), (968, 760), (944, 834), (530, 708)]
            p.shape(dip, acc, stroke_w=sw * 0.85, gloss=True)
            p.shape(ellipse_pts(256, 512, 64, 34, 20), cream, stroke_w=sw * 0.72)
            p.shape(ellipse_pts(876, 704, 64, 34, 20), cream, stroke_w=sw * 0.72)
        elif "soccer" in low:
            # Mint Sugar Turf Soccer Goal + Lollipop Ball!
            p.shape(ellipse_pts(cx, 840, 384, 108, 34), acc, stroke_w=sw * 0.92)
            p.crayon_stroke([(266, 820), (266, 360), (886, 360), (886, 820)], width=sw * 2.2, closed=False)
            p.crayon_stroke([(266, 820), (266, 360), (886, 360), (886, 820)], width=sw * 1.3, color=cream, closed=False)
            for gx in range(350, 860, 86):
                p.crayon_stroke([(gx, 372), (gx, 810)], width=sw * 0.38, color=(212, 232, 224), closed=False)
            p.shape(ellipse_pts(cx, 780, 96, 96, 30), cream, stroke_w=sw * 0.88, gloss=True)
            p.shape(star_pts(cx, 780, 48, 22, 5), pink, stroke_w=sw * 0.55)
        elif "mini_golf" in low:
            # Mint Putting Green + Candy Cane Putter + Pink Flag!
            p.shape(ellipse_pts(cx, 774, 388, 152, 36), acc, stroke_w=sw * 0.95, gloss=True)
            p.shape(ellipse_pts(716, 738, 48, 22, 20), (96, 66, 54), stroke_w=sw * 0.65)
            p.crayon_stroke([(716, 738), (716, 240)], width=sw * 0.9, closed=False)
            p.shape([(716, 246), (896, 310), (716, 386)], pink, stroke_w=sw * 0.82)
            p.shape(ellipse_pts(420, 774, 34, 34, 20), cream, stroke_w=sw * 0.72, gloss=True)
            p.crayon_stroke([(340, 290), (340, 774), (402, 774)], width=sw * 1.4, color=pink, closed=False)
        elif "sled" in low:
            # Shaved-Ice Snow Hill + Wooden Sled + Strawberry Syrup!
            hill = [(154, 906), (340, 310), (720, 486), (998, 906)]
            p.shape(hill, (236, 248, 255), stroke_w=sw * 0.95, wobble=2.8, gloss=True)
            p.shape(cloud_pts(380, 344, 152, 68, bumps=6, bump_amp=0.16), pink, stroke_w=sw * 0.75, gloss=True)
            # Cute sled sliding down
            p.shape(rounded_rect_pts(550, 560, 816, 636, 18), wood_l, stroke_w=sw * 0.85)
            p.crayon_stroke([(520, 668), (846, 668)], width=sw * 1.1, color=wood_d, closed=False)
        else:
            # Boba Hopper Ball / Mochi Gym Dumbbells!
            p.shape(ellipse_pts(cx, 620, 256, 248, 36), acc, stroke_w=sw * 0.98, wobble=2.6, gloss=True)
            # Cute bunny ear handles on hopper ball
            p.shape(ellipse_pts(cx - 102, 340, 44, 92, 22, rot=-0.25), lighten(acc, 0.2), stroke_w=sw * 0.85)
            p.shape(ellipse_pts(cx + 102, 340, 44, 92, 22, rot=0.25), lighten(acc, 0.2), stroke_w=sw * 0.85)
            p.kawaii_face(cx, 610, scale=1.05, blush_col=pink, mouth_style="smile")

    elif any(k in low for k in ("scooter", "gelato_cart", "marshmallow_tv", "arcade", "cabinet")):
        if "gelato_cart" in low:
            # Striped Umbrella Gelato Pushcart!
            p.shape(rounded_rect_pts(240, 560, 868, 862, 26), acc, stroke_w=sw * 0.95, gloss=True)
            p.shape(rounded_rect_pts(214, 520, 896, 584, 16), cream, stroke_w=sw * 0.88)
            for wx in (356, 756):
                p.shape(ellipse_pts(wx, 886, 74, 74, 28), wood_m, stroke_w=sw * 0.85)
                p.shape(ellipse_pts(wx, 886, 30, 30, 18), cream, stroke_w=sw * 0.65)
            # Umbrella pole & striped canopy
            p.crayon_stroke([(cx, 224), (cx, 536)], width=sw * 1.1, color=wood_m, closed=False)
            umb = arch_pts(210, 174, 942, 386, 28)
            p.shape(umb, pink, stroke_w=sw * 0.92, gloss=True)
            p.shape(arch_pts(420, 178, 732, 386, 20), cream, stroke_w=sw * 0.72)
            # Giant double-scoop gelato cone!
            p.shape([(492, 468), (576, 540), (660, 468)], wood_l, stroke_w=sw * 0.72)
            p.shape(ellipse_pts(540, 440, 62, 58, 24), (186, 232, 180), stroke_w=sw * 0.78, gloss=True)
            p.shape(ellipse_pts(612, 440, 62, 58, 24), pink, stroke_w=sw * 0.78, gloss=True)
        elif "scooter" in low:
            # Pastel Macaron Vespa Scooter!
            for wx in (310, 840):
                p.shape(ellipse_pts(wx, 824, 96, 96, 28), (112, 82, 70), stroke_w=sw * 0.88)
                p.shape(ellipse_pts(wx, 824, 54, 54, 22), cream, stroke_w=sw * 0.72)
            p.shape(rounded_rect_pts(266, 560, 868, 796, 86), acc, stroke_w=sw * 0.95, gloss=True)
            p.shape(rounded_rect_pts(688, 360, 816, 620, 38), lighten(acc, 0.2), stroke_w=sw * 0.88)
            p.shape(ellipse_pts(836, 424, 48, 48, 20), gold, stroke_w=sw * 0.78, gloss=True)
            p.shape(rounded_rect_pts(356, 514, 594, 594, 30), pink, stroke_w=sw * 0.82, gloss=True)
        elif "marshmallow_tv" in low:
            # Retro Rounded Marshmallow Bunny-Ear TV!
            p.crayon_stroke([(476, 336), (364, 174)], width=sw * 1.1, closed=False)
            p.crayon_stroke([(676, 336), (788, 174)], width=sw * 1.1, closed=False)
            p.shape(ellipse_pts(364, 174, 28, 28, 16), pink, stroke_w=sw * 0.7)
            p.shape(ellipse_pts(788, 174, 28, 28, 16), gold, stroke_w=sw * 0.7)
            p.shape(rounded_rect_pts(184, 322, 968, 862, 84), acc, stroke_w=sw * 0.98, wobble=2.6, gloss=True)
            p.shape(rounded_rect_pts(256, 392, 740, 788, 52), (222, 242, 250), stroke_w=sw * 0.85, gloss=True)
            p.kawaii_face(498, 574, scale=0.95, blush_col=pink, mouth_style="smile")
            for dy in (464, 588, 712):
                p.shape(ellipse_pts(852, dy, 44, 44, 20), gold if dy < 500 else cream, stroke_w=sw * 0.75)
            for lx in (310, 842):
                p.shape(rounded_rect_pts(lx - 26, 854, lx + 26, 948, 14), wood_m, stroke_w=sw * 0.85)
        else:
            # Whack-a-Mole Arcade / Retro Pixel Candy Cabinet!
            p.shape(rounded_rect_pts(240, 210, 912, 938, 54), acc, stroke_w=sw * 0.98, wobble=2.4, gloss=True)
            p.shape(rounded_rect_pts(310, 286, 842, 576, 32), (255, 246, 218) if "cabinet" in low else (142, 102, 78), stroke_w=sw * 0.88)
            if "mole" in low:
                # Peeking chubby cocoa mole!
                p.shape(arch_pts(476, 356, 676, 568, 22), (168, 122, 94), stroke_w=sw * 0.82)
                p.kawaii_face(cx, 456, scale=0.68, blush_col=pink, mouth_style="bunny_w")
            else:
                p.shape(star_pts(cx, 434, 84, 38, 5), gold, stroke_w=sw * 0.72, gloss=True)
            # Arcade buttons & joystick
            p.shape(rounded_rect_pts(280, 616, 872, 738, 22), cream, stroke_w=sw * 0.82)
            p.shape(ellipse_pts(420, 650, 38, 38, 20), pink, stroke_w=sw * 0.72, gloss=True)
            for bx, bc in [(640, gold), (748, (176, 228, 208))]:
                p.shape(ellipse_pts(bx, 676, 34, 26, 20), bc, stroke_w=sw * 0.68)

    elif any(k in low for k in ("pinata", "blocks", "balloon_dart", "slingshot", "windchime", "magic_stage")):
        if "pinata" in low:
            # Wooden frame with hanging pastel star piñata!
            p.crayon_stroke([(232, 938), (232, 210), (920, 210), (920, 938)], width=sw * 1.8, color=wood_m, closed=False)
            p.crayon_stroke([(cx, 214), (cx, 412)], width=sw * 0.8, closed=False)
            p.shape(star_pts(cx, 540, 210, 104, 5), acc, stroke_w=sw * 0.95, wobble=2.6, gloss=True)
            p.shape(star_pts(cx, 540, 128, 62, 5), pink, stroke_w=sw * 0.65)
            p.sparkle(380, 740, 32, gold)
            p.sparkle(770, 760, 28, (186, 232, 212))
        elif "blocks" in low:
            # Sugar-Cube Fairy Castle Blocks!
            p.shape(rounded_rect_pts(224, 620, 524, 916, 24), acc, stroke_w=sw * 0.92, gloss=True)
            p.shape(rounded_rect_pts(524, 620, 928, 916, 24), pink, stroke_w=sw * 0.92, gloss=True)
            p.shape(rounded_rect_pts(356, 386, 796, 646, 24), cream, stroke_w=sw * 0.92, gloss=True)
            p.shape([(326, 404), (cx, 174), (826, 404)], gold, stroke_w=sw * 0.92, gloss=True)
            p.shape(arch_pts(498, 728, 654, 914, 18), wood_m, stroke_w=sw * 0.8)
        elif "windchime" in low:
            # Wooden stand + painted glass koi windchimes!
            p.crayon_stroke([(240, 938), (240, 224), (912, 224), (912, 938)], width=sw * 1.8, color=wood_m, closed=False)
            for wx, wc in [(412, acc), (576, pink), (740, gold)]:
                p.crayon_stroke([(wx, 228), (wx, 344)], width=sw * 0.65, closed=False)
                p.shape(arch_pts(wx - 74, 336, wx + 74, 496, 20), lighten(wc, 0.25), stroke_w=sw * 0.82, gloss=True)
                p.shape(rounded_rect_pts(wx - 28, 520, wx + 28, 760, 12), wc, stroke_w=sw * 0.72)
        elif "magic_stage" in low:
            # Velvet Magician Top-Hat Stage + Wand + Starburst!
            p.shape(ellipse_pts(cx, 854, 344, 78, 34), acc, stroke_w=sw * 0.95)
            # Upside-down top hat overflowing with magic stars!
            p.shape(rounded_rect_pts(340, 464, 812, 846, 36), (118, 94, 168), stroke_w=sw * 0.95, gloss=True)
            p.shape(rounded_rect_pts(340, 740, 812, 816, 12), gold, stroke_w=sw * 0.78)
            p.shape(ellipse_pts(cx, 468, 310, 72, 32), (142, 114, 194), stroke_w=sw * 0.92)
            for sx, sy, sr, sc in [(380, 290, 56, gold), (576, 210, 72, pink), (774, 304, 52, (192, 236, 248))]:
                p.shape(star_pts(sx, sy, sr, sr * 0.45, 5), sc, stroke_w=sw * 0.68, gloss=True)
        elif "slingshot" in low:
            # Wooden Berry Slingshot + Gummy Bullseye Target!
            p.crayon_stroke([(380, 916), (380, 560), (266, 310)], width=sw * 2.4, color=wood_m, closed=False)
            p.crayon_stroke([(380, 560), (494, 310)], width=sw * 2.4, color=wood_m, closed=False)
            p.crayon_stroke([(266, 324), (380, 412), (494, 324)], width=sw * 0.95, color=acc, closed=False)
            # Cute bullseye target right
            for tr, tc in [(178, acc), (124, cream), (68, gold)]:
                p.shape(ellipse_pts(764, 588, tr, tr, 28), tc, stroke_w=sw * 0.78)
        else:
            # Jelly Balloon Dart Carnival Stall!
            p.shape(rounded_rect_pts(198, 224, 954, 886, 32), wood_l, stroke_w=sw * 0.95)
            p.shape(rounded_rect_pts(240, 270, 912, 740, 22), cream, stroke_w=sw * 0.82)
            for bx, by, bc in [(380, 412, pink), (576, 404, gold), (772, 418, (186, 232, 212)), (464, 588, (196, 224, 248)), (688, 588, acc)]:
                p.shape(ellipse_pts(bx, by, 76, 88, 24), bc, stroke_w=sw * 0.78, gloss=True)
            p.shape(rounded_rect_pts(174, 728, 978, 916, 22), acc, stroke_w=sw * 0.92)
    else:
        # Cozy fallback pastel cushion pavilion
        p.shape(rounded_rect_pts(224, 380, 928, 886, 68), acc, stroke_w=sw * 0.95, gloss=True)
        p.shape(cloud_pts(cx, 380, 310, 118, bumps=7, bump_amp=0.14), cream, stroke_w=sw * 0.88)
        p.flower(cx, 620, 84, pink, gold, stroke_w=sw * 0.7)

    p.sparkle(178, 280, 26, gold)
    p.sparkle(974, 310, 22, lighten(acc, 0.3))
    return add_sticker_halo_and_finish(p.img, 384, 384, halo_px_final=8.5, margin_ratio=0.05)


# ==============================================================================
# CATEGORY 4: 192 GLOSSY CANDY DISH ICONS (192x192, 3x Supersampled = 576x576)
# ==============================================================================
def render_candy(candy: dict[str, Any]) -> Image.Image:
    cid = candy["id"]
    seed = stable_seed("candy_" + cid)
    S = 576  # 3x supersampled for 192x192!
    p = CrayonPainter(S, S, seed=seed)

    col = hex_rgb(candy.get("color_hex", "#F9B8CE"))
    line = candy.get("master_line", "hard_candy")
    cream = (255, 250, 238)
    gold = (255, 226, 136)
    pink = (249, 178, 202)
    choco = (128, 82, 62)
    leaf_g = (150, 210, 142)
    sw = 10.5
    cx, cy = S * 0.50, S * 0.50
    sub = seed % 4
    low = cid.lower()

    if line == "hard_candy":
        if sub == 0:
            # Classic Swirl Lollipop with ribbon bow on stick!
            p.crayon_stroke([(cx - 42, cy + 206), (cx + 12, cy + 14)], width=sw * 1.9, closed=False)
            p.crayon_stroke([(cx - 42, cy + 206), (cx + 12, cy + 14)], width=sw * 1.0, color=cream, closed=False)
            p.shape(ellipse_pts(cx + 14, cy - 34, 152, 152, 38), col, stroke_w=sw * 1.05, wobble=2.0, gloss=True)
            # Creamy pastel spiral swirl
            sp = [
                (cx + 14 + math.cos(t) * t * 11.2, cy - 34 + math.sin(t) * t * 11.2)
                for t in [i * 0.28 for i in range(1, 38)]
            ]
            p.crayon_stroke(sp, width=sw * 1.1, color=lighten(col, 0.58), closed=False)
            p.glossy_highlight(cx - 42, cy - 92, 44, 24, rot=-0.5, alpha=215)
            p.ribbon_bow(cx - 10, cy + 108, 0.92, darken(col, 0.14), cream, stroke_w=sw * 0.72)
        elif sub == 1:
            # Twisted Cellophane Bonbon Candy with glossy stripes & crinkle tails!
            # Left & right wrapper tails
            l_tail = [(cx - 122, cy), (cx - 228, cy - 86), (cx - 216, cy), (cx - 228, cy + 86)]
            r_tail = [(cx + 122, cy), (cx + 228, cy - 86), (cx + 216, cy), (cx + 228, cy + 86)]
            p.shape(l_tail, lighten(col, 0.25), stroke_w=sw * 0.92, wobble=1.8)
            p.shape(r_tail, lighten(col, 0.25), stroke_w=sw * 0.92, wobble=1.8)
            # Plump candy center pillow
            p.shape(ellipse_pts(cx, cy, 146, 118, 36), col, stroke_w=sw * 1.05, wobble=2.0, gloss=True)
            # Diagonal cream sugar bands
            for dx in (-52, 0, 52):
                p.crayon_stroke([(cx + dx - 28, cy - 88), (cx + dx + 28, cy + 88)], width=sw * 1.35, color=lighten(col, 0.56), alpha=190, closed=False)
            p.glossy_highlight(cx - 48, cy - 48, 44, 20, rot=-0.35, alpha=220)
        elif sub == 2:
            # Crystal Star Hard Candy on scalloped porcelain mini-plate!
            p.shape(ellipse_pts(cx, cy + 108, 186, 62, 32), cream, stroke_w=sw * 0.95)
            p.shape(star_pts(cx, cy - 8, 174, 88, 5), col, stroke_w=sw * 1.05, wobble=2.2, gloss=True)
            p.shape(star_pts(cx, cy - 8, 98, 48, 5), lighten(col, 0.42), stroke_w=sw * 0.55)
            p.glossy_highlight(cx - 40, cy - 68, 32, 16, rot=-0.4, alpha=225)
        else:
            # Konpeito Crystal Star-Sugar Cluster in cute candy glass dish!
            p.shape(ellipse_pts(cx, cy + 114, 182, 58, 32), cream, stroke_w=sw * 0.92)
            cluster = [
                (-66, 36, 72, col), (66, 38, 70, lighten(col, 0.24)),
                (0, -48, 80, mix_rgb(col, gold, 0.28)),
            ]
            for ox, oy, r, kc in cluster:
                p.shape(star_pts(cx + ox, cy + oy, r, r * 0.62, 7, rot=ox * 0.02), kc, stroke_w=sw * 0.85, wobble=1.5, gloss=True)

    elif line == "gummy":
        if sub == 0:
            # Translucent Bouncy Kawaii Gummy Bear!
            # Ears
            for side in (-1, 1):
                p.shape(ellipse_pts(cx + side * 86, cy - 148, 46, 44, 22), col, stroke_w=sw * 0.95, gloss=True)
            # Limbs
            for side in (-1, 1):
                p.shape(ellipse_pts(cx + side * 124, cy + 28, 46, 38, 22, rot=side * 0.4), col, stroke_w=sw * 0.9, gloss=True)
                p.shape(ellipse_pts(cx + side * 84, cy + 142, 50, 42, 22), col, stroke_w=sw * 0.92, gloss=True)
            # Plump gummy torso & head
            p.shape(pear_pts(cx, cy + 54, 108, 128, 114), col, stroke_w=sw * 1.0, wobble=2.0, gloss=True)
            p.shape(ellipse_pts(cx, cy - 66, 118, 98, 32), col, stroke_w=sw * 1.0, wobble=2.0, gloss=True)
            # Translucent inner jelly glow + cute face!
            p.soft_glow(cx, cy + 48, 70, 62, lighten(col, 0.55), alpha=150)
            p.kawaii_face(cx, cy - 64, scale=0.66, blush_col=pink, mouth_style="smile")
            p.glossy_highlight(cx - 54, cy - 114, 34, 18, rot=-0.4, alpha=220)
        elif sub == 1:
            # Wobbly Pastel Jelly / Pudding Dome Cup on saucer with cream swirl!
            p.shape(ellipse_pts(cx, cy + 124, 198, 64, 34), cream, stroke_w=sw * 0.95)
            dome = [(cx - 146, cy + 106), (cx - 114, cy - 66), (cx + 114, cy - 66), (cx + 146, cy + 106)]
            p.shape(dome, col, stroke_w=sw * 1.02, wobble=2.4, gloss=True)
            # Glossy syrup top cap
            p.shape(cloud_pts(cx, cy - 62, 118, 48, bumps=7, bump_amp=0.14), darken(col, 0.16), stroke_w=sw * 0.85, gloss=True)
            # Whipped cream dollop + fruit/leaf garnish
            p.shape(cloud_pts(cx, cy - 116, 56, 36, bumps=5, bump_amp=0.18), cream, stroke_w=sw * 0.72, gloss=True)
            p.leaf(cx + 42, cy - 134, 30, 14, rot=0.35, color=leaf_g, stroke_w=sw * 0.55)
            p.glossy_highlight(cx - 72, cy + 10, 26, 58, rot=0.12, alpha=200)
        elif sub == 2:
            # Squishy Kawaii Pastel Mochi / Daifuku on wooden dish!
            p.shape(ellipse_pts(cx, cy + 114, 194, 62, 32), (226, 184, 136), stroke_w=sw * 0.92)
            mochi = pear_pts(cx, cy + 16, 152, 184, 134)
            p.shape(mochi, lighten(col, 0.22), stroke_w=sw * 1.05, wobble=2.4, gloss=True)
            p.kawaii_face(cx, cy + 28, scale=0.82, blush_col=pink, mouth_style="bunny_w")
            # Cute fruit/leaf topper
            p.berry(cx, cy - 122, 42, darken(col, 0.12), stroke_w=sw * 0.72)
        else:
            # Sugar-Dusted Juicy Gummy Heart with translucent inner glow!
            p.shape(heart_pts(cx, cy + 12, 192), col, stroke_w=sw * 1.08, wobble=2.2, gloss=True)
            p.shape(heart_pts(cx, cy + 16, 126), lighten(col, 0.36), stroke_w=0, alpha=165)
            p.glossy_highlight(cx - 76, cy - 58, 44, 24, rot=-0.55, alpha=230)
            p.leaf(cx + 96, cy - 124, 38, 18, rot=0.45, color=leaf_g, stroke_w=sw * 0.65)

    else:  # chocolate
        if sub == 0:
            # Velvety Ribbon-Topped Chocolate Truffle in pleated pastel paper cup!
            cup = [(cx - 146, cy + 28), (cx + 146, cy + 28), (cx + 112, cy + 154), (cx - 112, cy + 154)]
            p.shape(cup, lighten(col, 0.42), stroke_w=sw * 0.95, wobble=1.8)
            for px in range(-88, 96, 44):
                p.crayon_stroke([(cx + px, cy + 34), (cx + px * 0.8, cy + 148)], width=sw * 0.45, color=darken(col, 0.2), closed=False)
            # Round glossy chocolate truffle dome
            truf_col = mix_rgb(choco, col, 0.45)
            p.shape(ellipse_pts(cx, cy - 14, 134, 124, 36), truf_col, stroke_w=sw * 1.05, wobble=2.0, gloss=True)
            # Zigzag pastel ganache icing drizzle!
            zig = [(cx - 98, cy - 42), (cx - 42, cy - 72), (cx - 12, cy - 22), (cx + 46, cy - 64), (cx + 98, cy - 18)]
            p.crayon_stroke(zig, width=sw * 1.35, color=lighten(col, 0.35), closed=False)
            p.shape(ellipse_pts(cx, cy - 124, 28, 28, 18), gold, stroke_w=sw * 0.62, gloss=True)
        elif sub == 1:
            # Dipped Artisanal Chocolate Bar with pastel flavor dip & sprinkles!
            bar = rounded_rect_pts(cx - 134, cy - 164, cx + 134, cy + 164, 26)
            p.shape(bar, mix_rgb(choco, col, 0.32), stroke_w=sw * 1.05, wobble=2.2, gloss=True)
            # Chocolate square grooves
            for gx in (-54, 54):
                for gy in (-92, 0, 92):
                    p.shape(rounded_rect_pts(cx + gx - 42, cy + gy - 34, cx + gx + 42, cy + gy + 34, 10), mix_rgb(choco, col, 0.42), stroke_w=sw * 0.55)
            # Diagonal melted pastel cream dip on top corner!
            dip = [(cx - 136, cy - 166), (cx + 136, cy - 166), (cx + 136, cy - 22), (cx + 42, cy + 12), (cx - 48, cy - 36), (cx - 136, cy - 6)]
            p.shape(dip, lighten(col, 0.22), stroke_w=sw * 0.85, wobble=2.2, gloss=True)
            p.berry(cx + 38, cy - 92, 34, darken(col, 0.14), stroke_w=sw * 0.6)
        elif sub == 2:
            # Chocolate Ganache Tartlet with whipped cream swirl!
            tart = [(cx - 162, cy + 18), (cx + 162, cy + 18), (cx + 128, cy + 138), (cx - 128, cy + 138)]
            p.shape(tart, (226, 178, 122), stroke_w=sw * 0.98, wobble=2.2)
            p.shape(ellipse_pts(cx, cy + 14, 166, 56, 32), mix_rgb(choco, col, 0.4), stroke_w=sw * 0.92, gloss=True)
            # Swirled cream crown
            p.shape(cloud_pts(cx, cy - 42, 108, 62, bumps=7, bump_amp=0.16), lighten(col, 0.36), stroke_w=sw * 0.85, gloss=True)
            p.shape(cloud_pts(cx, cy - 98, 66, 42, bumps=5, bump_amp=0.18), cream, stroke_w=sw * 0.72, gloss=True)
            p.shape(heart_pts(cx, cy - 134, 28), col, stroke_w=sw * 0.55, gloss=True)
        else:
            # Cute Bunny-Shaped Milk-Chocolate Medallion Bonbon with Cream Icing Ears!
            truf_col = mix_rgb((162, 106, 82), col, 0.42)
            for side in (-1, 1):
                p.shape(ellipse_pts(cx + side * 66, cy - 144, 42, 94, 22, rot=side * 0.16), truf_col, stroke_w=sw * 0.95, gloss=True)
                p.shape(ellipse_pts(cx + side * 66, cy - 142, 22, 54, 16, rot=side * 0.16), lighten(col, 0.36), stroke_w=sw * 0.45)
            p.shape(ellipse_pts(cx, cy + 18, 156, 138, 36), truf_col, stroke_w=sw * 1.05, wobble=2.2, gloss=True)
            p.kawaii_face(cx, cy + 20, scale=0.86, blush_col=lighten(col, 0.28), mouth_style="bunny_w")
            p.ribbon_bow(cx, cy + 142, 0.95, lighten(col, 0.25), gold, stroke_w=sw * 0.68)

    # Tiny magic sugar sparkle on every candy icon!
    p.sparkle(cx + 168, cy - 156, 32, gold, outline=True)
    p.sparkle(cx - 174, cy + 126, 22, lighten(col, 0.4), outline=False)

    return add_sticker_halo_and_finish(p.img, 192, 192, halo_px_final=5.0, margin_ratio=0.055)


# ==============================================================================
# CATEGORY 5: 17 REMAINING FLOOR BACKGROUNDS (720x360 RGB Full-Bleed!)
# Strictly matches floor_1.png geometry & tower_floor_view.gd alignment:
#   - Ceiling miter beam y=0..40, side walls x=0..48 & x=672..720
#   - Central arched window x=309..411, y=91..223 (exact night overlay fit!)
#   - Floor deck planks aligned cleanly at y=316..360 (unobstructed lower area!)
# ==============================================================================
def render_floor(fl: dict[str, Any]) -> Image.Image:
    fidx = int(fl["floor_index"])
    tid = fl.get("theme_id", f"floor_{fidx}")
    seed = stable_seed(f"floor_{fidx}_{tid}")
    # 2x supersampled (1440x720 -> Lanczos 720x360) for razor-sharp hand-painted detail!
    W, H = 1440, 720
    p = CrayonPainter(W, H, seed=seed)

    wall = hex_rgb(fl.get("wall_color_hex", "#FFF5E4"))
    stripe = hex_rgb(fl.get("stripe_color_hex", "#DCECE5"))
    wood = hex_rgb(fl.get("wood_color_hex", "#D6A577"))
    wood_d = darken(wood, 0.26)
    wood_l = lighten(wood, 0.22)
    cream = (255, 250, 240)
    sw = 5.4  # ~2.7px hand-inked outline at 720x360 matching floor_1.png!

    # 1) Full-bleed painterly vertical pastel watercolor stripes on back wall (y=58..632)
    stripe_w = 46  # ~23px at final 720w, identical rhythm to floor_1.png!
    wall_arr = np.empty((H, W, 3), dtype=np.float32)
    xx = np.arange(W, dtype=np.float32)
    yy = np.arange(H, dtype=np.float32)
    # Softly wavy hand-painted stripe edge!
    wave = 2.6 * np.sin(yy[:, None] * 0.022 + (seed % 31))
    stripe_idx = np.floor((xx[None, :] + wave) / stripe_w).astype(np.int32)
    is_alt = (stripe_idx % 2 == 1)[..., None]
    c_w = np.array(wall, dtype=np.float32)
    c_s = np.array(stripe, dtype=np.float32)
    wall_arr[:] = np.where(is_alt, c_s, c_w)

    # Soft center warm storybook glow + cozy edge vignette (just like floor_1.png!)
    nx = (xx[None, :] - W * 0.5) / (W * 0.52)
    ny = (yy[:, None] - H * 0.44) / (H * 0.58)
    rad = np.sqrt(nx * nx + ny * ny)
    vign = np.clip((rad - 0.52) * 0.36, 0.0, 0.24)[..., None]
    glow = np.clip((0.85 - rad) * 0.18, 0.0, 0.14)[..., None]
    wall_arr = wall_arr * (1.0 - vign) + np.array([152.0, 112.0, 92.0], dtype=np.float32) * vign
    wall_arr = wall_arr * (1.0 - glow) + np.array([255.0, 252.0, 242.0], dtype=np.float32) * glow

    # Cold-press watercolor paper tooth across entire wall (creamy smooth gouache!)
    paper = sample_paper(W, H, seed % 256, (seed // 17) % 256)
    wall_arr = np.clip(wall_arr + (paper * 5.2)[..., None], 0, 255).astype(np.uint8)
    bg = Image.fromarray(wall_arr, "RGB").convert("RGBA")
    p.img.paste(bg, (0, 0))

    # 2) Subtle Lower Cozy Wainscoting (y=504..616) — airy & quiet so stations pop!
    wain_c = mix_rgb(wall, wood_l, 0.22)
    p.watercolor_fill([(88, 504), (1352, 504), (1352, 620), (88, 620)], wain_c, alpha=165, shade_strength=0.14, grain_strength=0.04)
    for wx in range(132, 1320, 68):
        p.crayon_stroke([(wx, 512), (wx, 612)], width=2.8, color=darken(wood, 0.16), alpha=90, closed=False)
    # Cream chair-rail trim bar
    p.shape([(86, 496), (1354, 496), (1354, 510), (86, 510)], cream, stroke_w=3.8, wobble=1.0, grain=0.03)

    # 3) HERO CENTRAL ARCHED BAKERY WINDOW (Exact pixel alignment to tower_floor_view.gd night overlay:
    #    at 720x360 glass is (309, 91, 102, 132) -> at 2x (1440x720) glass is x=618..822, y=182..446!)
    # Sky backdrop themed per floor!
    if fidx in (12, 18):
        sky_top, sky_bot = (128, 122, 196), (222, 198, 246)
    elif fidx in (9, 11, 16):
        sky_top, sky_bot = (242, 198, 224), (255, 242, 224)
    elif fidx in (2, 5, 6, 10, 14):
        sky_top, sky_bot = (255, 218, 164), (255, 246, 214)
    elif fidx in (4, 17):
        sky_top, sky_bot = (196, 234, 218), (246, 250, 228)
    else:
        sky_top, sky_bot = (184, 224, 248), (252, 244, 224)

    # Outer carved wooden window frame
    win_outer = arch_pts(594, 158, 846, 462, 28)
    p.shape(win_outer, wood, stroke_w=sw * 1.15, wobble=2.0)

    # Sky inside window glass
    win_glass = arch_pts(618, 182, 822, 444, 26)
    p.watercolor_fill(win_glass, mix_rgb(sky_top, sky_bot, 0.45), light_color=sky_bot, shade_color=sky_top, shade_strength=0.38, light_strength=0.32, grain_strength=0.03)
    # Puffy watercolor clouds or tiny stars inside window!
    if fidx in (12, 18):
        for sx, sy, sr in [(672, 248, 14), (768, 232, 12), (720, 284, 10), (656, 336, 9), (784, 344, 11)]:
            p.sparkle(sx, sy, sr, (255, 238, 166), outline=False)
    else:
        p.watercolor_fill(cloud_pts(688, 304, 68, 34, 6, 0.14), (255, 253, 246), alpha=225, shade_strength=0.08)
        p.watercolor_fill(cloud_pts(768, 376, 62, 30, 6, 0.14), (255, 252, 244), alpha=215, shade_strength=0.08)
        if fidx in (3, 8, 9):
            # Floating sakura/rose petals outside!
            for px, py in [(660, 250), (754, 272), (712, 360)]:
                p.draw.ellipse([px - 8, py - 5, px + 8, py + 5], fill=(249, 184, 206, 220))
    # Inner glass stroke & wooden cross mullions (matching floor_1.png!)
    p.crayon_stroke(win_glass, width=sw * 0.9, closed=True)
    p.shape(rounded_rect_pts(712, 184, 728, 444, 4), wood, stroke_w=sw * 0.72, wobble=1.0)
    p.shape(rounded_rect_pts(618, 314, 822, 330, 4), wood, stroke_w=sw * 0.72, wobble=1.0)

    # Cozy ruffled pastel curtains draped neatly on the sides of the window (clear of central glass!)
    curt_col = mix_rgb(stripe, (255, 246, 240), 0.35)
    for side in (-1, 1):
        cx0 = 594 if side == -1 else 846
        c_pts = [
            (cx0 + side * 4, 190), (cx0 + side * 56, 198),
            (cx0 + side * 64, 326), (cx0 + side * 38, 348),
            (cx0 + side * 66, 448), (cx0 + side * 12, 448),
            (cx0 + side * 24, 342),
        ]
        p.shape(c_pts, curt_col, stroke_w=sw * 0.8, wobble=1.8)
        p.ribbon_bow(cx0 + side * 42, 342, 0.38, darken(stripe, 0.16), cream, stroke_w=sw * 0.55)

    # Thick carved wooden windowsill
    p.shape(rounded_rect_pts(578, 444, 862, 474, 10), wood_l, stroke_w=sw * 1.0, wobble=1.6)

    # 4) Subtle Decorative Upper Wall Accents (Petite Pastel Wreath / Mini Framed Sweet / Upper Shelf)
    # Strictly positioned at x=410..520 and x=920..1030 (100% clear of Rest Alcoves at 2x x=108..316 & x=1124..1332!)
    acc_col = darken(stripe, 0.12)
    for sx in (460, 980):
        # Cute petite wooden wall shelf with 2 tiny pastel candy jars / teapot!
        p.shape(rounded_rect_pts(sx - 66, 272, sx + 66, 290, 6), wood_l, stroke_w=sw * 0.82, wobble=1.2)
        p.shape(rounded_rect_pts(sx - 44, 212, sx - 6, 272, 10), lighten(acc_col, 0.3), stroke_w=sw * 0.68, gloss=True)
        p.shape(rounded_rect_pts(sx - 38, 200, sx - 12, 214, 5), wood, stroke_w=sw * 0.55)
        p.shape(ellipse_pts(sx + 28, 246, 24, 26, 20), (255, 228, 148) if sx < 700 else (249, 188, 208), stroke_w=sw * 0.68, gloss=True)
        p.shape(ellipse_pts(sx + 28, 220, 11, 7, 14), cream, stroke_w=sw * 0.5)

    # 5) Perspective Honey-Wood Dollhouse Ceiling Frame & Recessed Side Walls (Exact floor_1.png silhouette!)
    # Left & right perspective inner wall jambs (x=0..96 and x=1344..1440)
    left_wall = [(0, 0), (96, 76), (96, 616), (0, 646)]
    right_wall = [(W, 0), (W - 96, 76), (W - 96, 616), (W, 646)]
    p.shape(left_wall, darken(wood, 0.08), stroke_w=sw * 1.05, wobble=1.8)
    p.shape(right_wall, darken(wood, 0.08), stroke_w=sw * 1.05, wobble=1.8)

    # Built-in Recessed Side Shelves holding tiny colorful candy jars (matching floor_1.png left & right edges!)
    shelf_jar_cols = [(249, 184, 206), (255, 226, 138), (186, 232, 214), (218, 196, 244)]
    for sy in (310, 418):
        # Left shelf + jars
        p.shape([(0, sy), (64, sy + 10), (64, sy + 26), (0, sy + 22)], wood_l, stroke_w=sw * 0.85, wobble=1.2)
        for ji, jx in enumerate((18, 46)):
            jc = shelf_jar_cols[(fidx + ji + sy) % len(shelf_jar_cols)]
            p.shape(rounded_rect_pts(jx - 11, sy - 38, jx + 11, sy + 6, 7), jc, stroke_w=sw * 0.62, gloss=True)
            p.shape(rounded_rect_pts(jx - 8, sy - 46, jx + 8, sy - 36, 3), wood_d, stroke_w=sw * 0.48)
        # Right shelf + jars
        p.shape([(W, sy), (W - 64, sy + 10), (W - 64, sy + 26), (W, sy + 22)], wood_l, stroke_w=sw * 0.85, wobble=1.2)
        for ji, jx in enumerate((W - 46, W - 18)):
            jc = shelf_jar_cols[(fidx + ji + sy + 2) % len(shelf_jar_cols)]
            p.shape(rounded_rect_pts(jx - 11, sy - 38, jx + 11, sy + 6, 7), jc, stroke_w=sw * 0.62, gloss=True)
            p.shape(rounded_rect_pts(jx - 8, sy - 46, jx + 8, sy - 36, 3), wood_d, stroke_w=sw * 0.48)

    # Left & right vertical structural corner posts framing the striped wallpaper
    p.shape(rounded_rect_pts(80, 62, 114, 624, 6), wood, stroke_w=sw * 1.0, wobble=1.6)
    p.shape(rounded_rect_pts(W - 114, 62, W - 80, 624, 6), wood, stroke_w=sw * 1.0, wobble=1.6)

    # Top mitered wooden ceiling beam (y=0..82)
    ceil_top = [(0, 0), (W, 0), (W - 96, 78), (96, 78)]
    p.shape(ceil_top, wood, stroke_w=sw * 1.1, wobble=1.8)
    for by in (24, 52):
        p.crayon_stroke([(by * 1.1, by), (W - by * 1.1, by)], width=2.8, color=wood_d, alpha=145, closed=False)
    p.shape(rounded_rect_pts(76, 60, W - 76, 86, 8), wood_l, stroke_w=sw * 1.0, wobble=1.4)

    # 6) Hanging Ceiling Storybook Charms (Bell, Candy Cane, Pastel Pennants, Stars, Lanterns!)
    charm_xs = [256, 380, 1060, 1184]
    for ci, hx in enumerate(charm_xs):
        drop = 76 + (ci % 2) * 24
        p.crayon_stroke([(hx, 82), (hx, 82 + drop)], width=3.6, closed=False)
        cy_c = 82 + drop + 18
        kind = (fidx + ci) % 4
        if kind == 0:
            # Golden storybook bell!
            p.shape(arch_pts(hx - 24, cy_c - 22, hx + 24, cy_c + 20, 16), (255, 224, 128), stroke_w=sw * 0.78, gloss=True)
            p.shape(ellipse_pts(hx, cy_c + 22, 10, 8, 12), (236, 178, 72), stroke_w=sw * 0.55)
        elif kind == 1:
            # Pastel star charm!
            p.shape(star_pts(hx, cy_c, 28, 13, 5), (255, 228, 138), stroke_w=sw * 0.78, gloss=True)
        elif kind == 2:
            # Cute candy cane / heart charm!
            p.shape(heart_pts(hx, cy_c, 24), (249, 178, 202), stroke_w=sw * 0.78, gloss=True)
        else:
            # Flower blossom charm!
            p.flower(hx, cy_c, 26, mix_rgb(stripe, (249, 184, 206), 0.5), (255, 228, 138), stroke_w=sw * 0.6)

    # 7) Baseboard & Perspective Wooden Floor Deck strictly aligned at y=632..720 (= y=316..360 at 1x!)
    # Baseboard molding y=608..634
    p.shape([(80, 610), (W - 80, 610), (W - 80, 634), (80, 634)], wood_d, stroke_w=sw * 0.95, wobble=1.2)
    # Perspective planked wooden floor deck y=632..720
    floor_poly = [(0, 632), (W, 632), (W, H), (0, H)]
    p.shape(floor_poly, lighten(wood, 0.08), stroke_w=sw * 1.1, wobble=1.2, shade=0.22, light=0.18)
    # Perspective radiating floorboard seams (just like floor_1.png!)
    num_planks = 12
    for i in range(1, num_planks):
        t = i / num_planks
        tx = 80 + t * (W - 160)
        bx = -40 + t * (W + 80)
        p.crayon_stroke([(tx, 634), (bx, H)], width=3.4, color=wood_d, alpha=165, closed=False)
    # Horizontal subtle board highlight along front edge
    p.crayon_stroke([(0, 633), (W, 633)], width=sw * 1.15, closed=False)
    p.crayon_stroke([(0, 676), (W, 676)], width=2.4, color=wood_d, alpha=85, closed=False)

    # Final crisp Lanczos downsample to 720x360 RGB full-bleed!
    return p.img.convert("RGB").resize((720, 360), Image.Resampling.LANCZOS)


# ==============================================================================
# CATEGORY 6: 60 CANDY FISH (256x256, All 10 Adorable Silhouettes!)
# ==============================================================================
def render_fish(fish: dict[str, Any]) -> Image.Image:
    fid = fish["id"]
    seed = stable_seed("fish_" + fid)
    S = 768  # 3x supersampled for 256x256!
    p = CrayonPainter(S, S, seed=seed)

    col = hex_rgb(fish.get("color_hex", "#BFE8F5"))
    acc = hex_rgb(fish.get("accent_hex", "#FFF5E4"))
    sil = fish.get("silhouette", "minnow")
    rarity = fish.get("rarity", "common")
    pink = (249, 174, 198)
    gold = (255, 226, 138)
    sw = 11.5
    cx, cy = S * 0.48, S * 0.52
    low = fid.lower()

    def draw_fish_face(fx: float, fy: float, sc: float = 1.0) -> None:
        p.soft_blush(fx + 22 * sc, fy + 26 * sc, 26 * sc, 16 * sc, pink, alpha=165)
        p.kawaii_eye(fx, fy, 17 * sc, 20 * sc)
        sm = quad_bezier((fx - 26 * sc, fy + 28 * sc), (fx - 12 * sc, fy + 40 * sc), (fx + 4 * sc, fy + 28 * sc), 10)
        p.crayon_stroke(sm, width=max(4.5, 5.5 * sc), closed=False)

    if sil == "whale":
        # Chubby Cloud Whale facing left with tiny water spout & crown/stars!
        # Tail fluke on right
        tail = [(cx + 178, cy + 28), (cx + 286, cy - 54), (cx + 258, cy + 20), (cx + 286, cy + 88), (cx + 168, cy + 54)]
        p.shape(tail, col, stroke_w=sw, wobble=2.2, gloss=True)
        body = pear_pts(cx - 24, cy + 8, 194, 214, 152)
        p.shape(body, col, stroke_w=sw * 1.05, wobble=2.6, gloss=True)
        # Cream pleated whale belly
        belly = ellipse_pts(cx - 56, cy + 92, 162, 68, 28)
        p.shape(belly, acc, stroke_w=sw * 0.72, wobble=1.8)
        # Flipper
        p.shape(ellipse_pts(cx + 24, cy + 96, 68, 34, 22, rot=0.35), lighten(col, 0.14), stroke_w=sw * 0.82)
        # Cute heart-shaped water spout on top!
        p.crayon_stroke([(cx - 42, cy - 138), (cx - 68, cy - 216)], width=sw * 0.85, color=(184, 232, 250), closed=False)
        p.crayon_stroke([(cx - 42, cy - 138), (cx - 16, cy - 216)], width=sw * 0.85, color=(184, 232, 250), closed=False)
        p.shape(ellipse_pts(cx - 82, cy - 224, 22, 16, 16), (206, 240, 255), stroke_w=sw * 0.55, gloss=True)
        p.shape(ellipse_pts(cx - 2, cy - 224, 22, 16, 16), (206, 240, 255), stroke_w=sw * 0.55, gloss=True)
        draw_fish_face(cx - 118, cy + 12, 1.0)

    elif sil == "dolphin":
        # Playful Arched Pastel Candy Dolphin!
        tail = [(cx + 186, cy + 62), (cx + 286, cy + 18), (cx + 252, cy + 86), (cx + 278, cy + 148), (cx + 174, cy + 92)]
        p.shape(tail, col, stroke_w=sw * 0.95, wobble=2.0)
        # Dorsal fin
        dors = [(cx - 10, cy - 108), (cx + 76, cy - 192), (cx + 88, cy - 82)]
        p.shape(dors, darken(col, 0.08), stroke_w=sw * 0.92, wobble=1.8)
        # Sleek smiling dolphin body + cute snout
        body = ellipse_pts(cx + 8, cy + 12, 212, 122, 36, rot=0.14)
        p.shape(body, col, stroke_w=sw * 1.05, wobble=2.4, gloss=True)
        snout = ellipse_pts(cx - 196, cy + 16, 78, 36, 24, rot=-0.08)
        p.shape(snout, col, stroke_w=sw * 0.95, wobble=1.8, gloss=True)
        p.shape(ellipse_pts(cx - 24, cy + 72, 146, 52, 26, rot=0.14), acc, stroke_w=sw * 0.65)
        p.shape(ellipse_pts(cx - 10, cy + 96, 62, 30, 20, rot=0.5), col, stroke_w=sw * 0.8)
        draw_fish_face(cx - 98, cy - 12, 0.95)

    elif sil == "jelly":
        if "octopus" in low:
            # Cute Pudding Octopus!
            for tx in range(-140, 148, 56):
                tent = quad_bezier((cx + tx * 0.7, cy + 54), (cx + tx * 1.15, cy + 148), (cx + tx * 0.95, cy + 216), 14)
                p.crayon_stroke(tent, width=sw * 3.4, closed=False)
                p.crayon_stroke(tent, width=sw * 2.1, color=col, closed=False)
            p.shape(pear_pts(cx, cy - 36, 154, 178, 146), col, stroke_w=sw * 1.05, wobble=2.4, gloss=True)
            p.shape(cloud_pts(cx, cy - 140, 124, 48, 6, 0.16), acc, stroke_w=sw * 0.8, gloss=True)
            p.kawaii_face(cx, cy - 22, scale=0.88, blush_col=pink, mouth_style="smile")
        else:
            # Dreamy Translucent Starlight Jellyfish with flowing ribbon tentacles!
            for idx, tx in enumerate((-118, -56, 0, 56, 118)):
                t_pts = cubic_bezier(
                    (cx + tx, cy + 36), (cx + tx - 32, cy + 116),
                    (cx + tx + 34, cy + 172), (cx + tx - 14, cy + 244), 18
                )
                p.crayon_stroke(t_pts, width=sw * 1.65, closed=False)
                p.crayon_stroke(t_pts, width=sw * 0.95, color=acc if idx % 2 == 0 else lighten(col, 0.35), closed=False)
            # Scalloped jelly bell dome
            bell = arch_pts(cx - 178, cy - 204, cx + 178, cy + 48, 28)
            p.shape(bell, col, stroke_w=sw * 1.05, wobble=2.6, gloss=True)
            for sx in range(-134, 140, 66):
                p.shape(ellipse_pts(cx + sx, cy + 48, 42, 26, 18), lighten(col, 0.25), stroke_w=sw * 0.72)
            p.kawaii_face(cx, cy - 58, scale=0.88, blush_col=pink, mouth_style="smile")

    elif sil == "puffer":
        if "turtle" in low:
            # Matcha Mochi Sea Turtle!
            for fx, fy, rx, ry, rot in [(-146, 84, 62, 34, -0.4), (134, 84, 58, 32, 0.4), (-166, -12, 86, 70, 0.0)]:
                p.shape(ellipse_pts(cx + fx, cy + fy, rx, ry, 24, rot=rot), acc, stroke_w=sw * 0.92, gloss=True)
            # Domed mochi turtle shell
            shell = arch_pts(cx - 148, cy - 148, cx + 178, cy + 88, 26)
            p.shape(shell, col, stroke_w=sw * 1.05, wobble=2.4, gloss=True)
            p.shape(rounded_rect_pts(cx - 160, cy + 62, cx + 188, cy + 102, 18), lighten(acc, 0.2), stroke_w=sw * 0.85)
            draw_fish_face(cx - 188, cy - 16, 0.78)
        else:
            # Ultra-Round Chubby Pufferfish with cute tiny pastel spikes!
            for i in range(10):
                a = math.tau * i / 10
                sx = cx + math.cos(a) * 196
                sy = cy + math.sin(a) * 184
                p.shape(ellipse_pts(sx, sy, 28, 20, 14, rot=a), acc, stroke_w=sw * 0.72)
            p.shape(ellipse_pts(cx + 196, cy, 62, 54, 22), acc, stroke_w=sw * 0.88)
            p.shape(ellipse_pts(cx, cy, 186, 174, 38), col, stroke_w=sw * 1.08, wobble=2.4, gloss=True)
            p.shape(ellipse_pts(cx - 16, cy + 72, 134, 78, 28), lighten(acc, 0.35), stroke_w=0, alpha=205)
            p.shape(ellipse_pts(cx + 36, cy + 28, 48, 30, 20, rot=0.25), acc, stroke_w=sw * 0.78)
            draw_fish_face(cx - 72, cy - 12, 1.05)

    elif sil == "stingray":
        # Smiling Chubby Round-Winged Pastel Macaron Stingray / Manta!
        t_pts = quad_bezier((cx + 124, cy + 72), (cx + 236, cy + 178), (cx + 286, cy + 108), 16)
        p.crayon_stroke(t_pts, width=sw * 2.2, closed=False)
        p.crayon_stroke(t_pts, width=sw * 1.15, color=col, closed=False)
        # Smooth organic curvy swooping manta wings (zero sharp polygon corners!)
        w_top = cubic_bezier((cx - 216, cy - 10), (cx - 178, cy - 168), (cx - 18, cy - 224), (cx + 114, cy - 72), 20)
        w_right = cubic_bezier((cx + 114, cy - 72), (cx + 216, cy + 18), (cx + 188, cy + 146), (cx + 42, cy + 188), 20)
        w_bot = cubic_bezier((cx + 42, cy + 188), (cx - 98, cy + 214), (cx - 234, cy + 112), (cx - 216, cy - 10), 20)
        p.shape(w_top + w_right + w_bot, col, stroke_w=sw * 1.08, wobble=2.2, gloss=True)
        # Soft pastel spots along curved wings
        for sx, sy, sr in [(-46, -86, 28), (58, -16, 30), (-12, 92, 26), (92, 66, 22)]:
            p.shape(ellipse_pts(cx + sx, cy + sy, sr, sr * 0.85, 18), acc, stroke_w=sw * 0.55)
        p.kawaii_face(cx - 78, cy + 10, scale=0.88, blush_col=pink, mouth_style="smile")

    elif sil == "seahorse":
        # Curly-Tailed Crystal Candy Seahorse!
        # Back fin
        p.shape(ellipse_pts(cx + 102, cy + 8, 66, 52, 22, rot=-0.2), acc, stroke_w=sw * 0.85, gloss=True)
        # Curled spiral tail
        curl = [
            (cx + 14 + math.cos(t) * (92 - t * 14), cy + 144 + math.sin(t) * (92 - t * 14))
            for t in [i * 0.32 for i in range(18)]
        ]
        p.crayon_stroke(curl, width=sw * 4.4, closed=False)
        p.crayon_stroke(curl, width=sw * 2.8, color=col, closed=False)
        # Curved plump seahorse belly & arched head
        p.shape(pear_pts(cx, cy + 28, 92, 118, 126), col, stroke_w=sw * 1.02, wobble=2.4, gloss=True)
        p.shape(ellipse_pts(cx - 16, cy - 122, 98, 86, 30), col, stroke_w=sw * 1.02, wobble=2.2, gloss=True)
        # Cute trumpet snout
        p.shape(rounded_rect_pts(cx - 186, cy - 134, cx - 84, cy - 88, 20), col, stroke_w=sw * 0.92, gloss=True)
        # Head crest scallops
        for sy, sr in [(-196, 28), (-160, 32), (-118, 28)]:
            p.shape(ellipse_pts(cx + 68, cy + sy, sr, sr * 0.8, 16), acc, stroke_w=sw * 0.65)
        draw_fish_face(cx - 42, cy - 128, 0.82)

    elif sil == "ribbon":
        # Graceful S-Curved Aurora Ribbonfish / Loach!
        ribbon_spine = cubic_bezier((cx - 216, cy - 42), (cx - 48, cy - 176), (cx + 64, cy + 176), (cx + 246, cy + 22), 28)
        p.crayon_stroke(ribbon_spine, width=142, closed=False)
        p.crayon_stroke(ribbon_spine, width=116, color=col, closed=False)
        p.crayon_stroke(ribbon_spine, width=48, color=acc, closed=False)
        # Plump cute head & flowing fin crest
        p.shape(ellipse_pts(cx - 186, cy - 36, 98, 84, 28), col, stroke_w=sw * 1.02, gloss=True)
        p.shape(ellipse_pts(cx - 156, cy - 124, 52, 28, 18, rot=-0.4), acc, stroke_w=sw * 0.72)
        draw_fish_face(cx - 208, cy - 42, 0.82)

    elif sil == "angel":
        # Flowing Angel / Butterfly Fish with dramatic top & bottom veil fins!
        top_fin = [(cx - 56, cy - 92), (cx + 126, cy - 236), (cx + 116, cy - 38)]
        bot_fin = [(cx - 56, cy + 92), (cx + 126, cy + 236), (cx + 116, cy + 38)]
        tail = [(cx + 128, cy), (cx + 258, cy - 86), (cx + 224, cy), (cx + 258, cy + 86)]
        p.shape(top_fin, acc, stroke_w=sw * 0.92, wobble=2.2, gloss=True)
        p.shape(bot_fin, acc, stroke_w=sw * 0.92, wobble=2.2, gloss=True)
        p.shape(tail, lighten(col, 0.16), stroke_w=sw * 0.92, wobble=2.0, gloss=True)
        # Plump diamond-round body
        p.shape(ellipse_pts(cx - 12, cy, 168, 146, 36), col, stroke_w=sw * 1.08, wobble=2.4, gloss=True)
        # Vertical pastel candy stripes
        for sx in (-12, 62):
            p.crayon_stroke([(cx + sx, cy - 116), (cx + sx, cy + 116)], width=30, color=acc, alpha=175, closed=False)
        draw_fish_face(cx - 98, cy - 12, 0.95)

    elif sil == "koi":
        # Plump Ornate Pastel Koi / Goldfish with flowing double-veil tail!
        tail1 = [(cx + 138, cy - 12), (cx + 278, cy - 122), (cx + 256, cy - 18), (cx + 154, cy + 16)]
        tail2 = [(cx + 138, cy + 12), (cx + 278, cy + 122), (cx + 256, cy + 18), (cx + 154, cy - 16)]
        p.shape(tail1, acc, stroke_w=sw * 0.92, wobble=2.2, gloss=True)
        p.shape(tail2, lighten(col, 0.22), stroke_w=sw * 0.92, wobble=2.2, gloss=True)
        p.shape(ellipse_pts(cx + 16, cy - 124, 96, 48, 22, rot=-0.2), acc, stroke_w=sw * 0.85, gloss=True)
        p.shape(ellipse_pts(cx - 12, cy + 8, 192, 134, 38), col, stroke_w=sw * 1.08, wobble=2.4, gloss=True)
        # Koi calico accent patches!
        p.watercolor_fill(ellipse_pts(cx + 18, cy - 42, 76, 52, 22, rot=0.2), acc, alpha=210)
        p.watercolor_fill(ellipse_pts(cx + 96, cy + 44, 56, 38, 20), lighten(acc, 0.2), alpha=200)
        p.shape(ellipse_pts(cx + 12, cy + 78, 66, 34, 20, rot=0.35), acc, stroke_w=sw * 0.78)
        draw_fish_face(cx - 114, cy - 4, 0.98)

    else:  # minnow
        # Adorable Chubby Candy Minnow / Clownfish / Tetra!
        tail = [(cx + 138, cy), (cx + 264, cy - 88), (cx + 236, cy), (cx + 264, cy + 88)]
        p.shape(tail, acc, stroke_w=sw * 0.95, wobble=2.0, gloss=True)
        p.shape(ellipse_pts(cx + 8, cy - 108, 74, 42, 20, rot=-0.22), acc, stroke_w=sw * 0.85)
        p.shape(ellipse_pts(cx - 14, cy, 188, 122, 36), col, stroke_w=sw * 1.08, wobble=2.4, gloss=True)
        # Cute stripe / glossy belly
        p.shape(ellipse_pts(cx - 10, cy + 56, 136, 48, 24), lighten(acc, 0.35), stroke_w=0, alpha=190)
        if "clown" in low or "mackerel" in low:
            for sx in (-12, 64):
                p.crayon_stroke([(cx + sx, cy - 96), (cx + sx, cy + 96)], width=28, color=acc, alpha=200, closed=False)
        p.shape(ellipse_pts(cx + 16, cy + 46, 52, 30, 18, rot=0.3), acc, stroke_w=sw * 0.78)
        draw_fish_face(cx - 112, cy - 8, 0.98)

    # Tiny floating water bubbles + rare/legendary crown sparkle!
    for bx, by, br in [(126, 206, 26), (178, 152, 18), (110, 262, 14)]:
        p.shape(ellipse_pts(bx, by, br, br, 18), (222, 246, 255), stroke_w=sw * 0.58, alpha=220, gloss=True)
    if rarity in ("epic", "legendary"):
        p.sparkle(652, 162, 34, gold)
    if rarity == "legendary":
        p.sparkle(160, 610, 28, pink)

    return add_sticker_halo_and_finish(p.img, 256, 256, halo_px_final=6.0, margin_ratio=0.055)


# ==============================================================================
# CATEGORY 7: 30 REMAINING MINI-PET COMPANIONS (256x256, Matching mochi_duckling)
# ==============================================================================
def render_pet(pet: dict[str, Any]) -> Image.Image:
    pid = pet["id"]
    seed = stable_seed("pet_" + pid)
    S = 768  # 3x supersampled for 256x256!
    p = CrayonPainter(S, S, seed=seed)

    col = hex_rgb(pet.get("color_hex", "#FFF4CC"))
    acc = hex_rgb(pet.get("accent_hex", "#FFB36B"))
    motion = pet.get("motion", "ground")
    rarity = pet.get("rarity", "common")
    pink = (249, 174, 198)
    gold = (255, 226, 138)
    cream = (255, 250, 240)
    sw = 12.0
    cx, cy = S * 0.50, S * 0.56
    low = pid.lower()

    # Air pets get adorable translucent flutter wings behind body!
    if motion == "air" and "jellyfish" not in low:
        w_col = lighten(acc, 0.32) if "bee" in low or "butterfly" in low or "moth" in low else acc
        for side in (-1, 1):
            if "butterfly" in low or "moth" in low:
                p.shape(ellipse_pts(cx + side * 168, cy - 72, 128, 96, 28, rot=side * -0.32), col, stroke_w=sw * 0.95, gloss=True)
                p.shape(ellipse_pts(cx + side * 144, cy + 56, 98, 78, 24, rot=side * 0.3), acc, stroke_w=sw * 0.88, gloss=True)
                p.shape(ellipse_pts(cx + side * 176, cy - 72, 42, 34, 18), cream, stroke_w=sw * 0.5)
            else:
                p.shape(ellipse_pts(cx + side * 174, cy - 28, 108, 62, 26, rot=side * -0.35), w_col, stroke_w=sw * 0.92, gloss=True)

    # Species-specific cute ears / horns / antlers / tails!
    if "jellyfish" in low:
        for tx in (-96, -34, 34, 96):
            t_pts = quad_bezier((cx + tx, cy + 68), (cx + tx - 24, cy + 156), (cx + tx + 18, cy + 216), 14)
            p.crayon_stroke(t_pts, width=sw * 1.6, closed=False)
            p.crayon_stroke(t_pts, width=sw * 0.9, color=acc, closed=False)
        p.shape(arch_pts(cx - 178, cy - 176, cx + 178, cy + 84, 28), col, stroke_w=sw * 1.05, wobble=2.4, gloss=True)
        p.kawaii_face(cx, cy - 34, scale=0.88, blush_col=pink, mouth_style="smile")
    elif "butterfly" in low or "moth" in low:
        # Chubby mochi caterpillar-fairy body between big wings!
        for side in (-1, 1):
            p.crayon_stroke([(cx + side * 24, cy - 134), (cx + side * 66, cy - 216)], width=sw * 0.72, closed=False)
            p.shape(ellipse_pts(cx + side * 68, cy - 220, 18, 18, 14), gold, stroke_w=sw * 0.55)
        p.shape(pear_pts(cx, cy + 12, 86, 98, 148), cream if "butterfly" in low else lighten(col, 0.2), stroke_w=sw * 1.0, gloss=True)
        p.kawaii_face(cx, cy - 36, scale=0.72, blush_col=pink, mouth_style="smile")
    else:
        # Fluffy bushy tails behind ground/fantasy pets!
        if any(k in low for k in ("squirrel", "fox", "redpanda", "otter", "dragon", "unicorn", "kitten")):
            t_col = acc if "fox" in low or "unicorn" in low else col
            p.shape(cloud_pts(cx + 168, cy + 44, 96, 118, bumps=7, bump_amp=0.14), t_col, stroke_w=sw * 0.95, wobble=2.2)

        # Species ears / antlers / horns behind or atop chubby mochi blob!
        if any(k in low for k in ("puppy", "corgi", "shiba", "fox", "kitten", "owl", "griffin", "unicorn", "alpaca")):
            is_floppy = "puppy" in low
            for side in (-1, 1):
                if is_floppy:
                    p.shape(ellipse_pts(cx + side * 168, cy - 28, 66, 108, 26, rot=side * -0.28), acc, stroke_w=sw * 0.98, wobble=2.2)
                else:
                    ex, ey = cx + side * 116, cy - 172
                    ear = [(ex - 48, ey + 66), (ex + side * 14, ey - 74), (ex + 54, ey + 56)]
                    p.shape(ear, col, stroke_w=sw * 0.98, wobble=2.0)
                    p.shape([(ex - 24, ey + 44), (ex + side * 8, ey - 32), (ex + 28, ey + 38)], acc, stroke_w=sw * 0.5)
        elif any(k in low for k in ("bear", "hamster", "redpanda", "otter", "piggy")):
            for side in (-1, 1):
                p.shape(ellipse_pts(cx + side * 134, cy - 148, 58, 56, 24), col, stroke_w=sw * 0.95)
                p.shape(ellipse_pts(cx + side * 134, cy - 148, 32, 30, 18), acc, stroke_w=sw * 0.55)
        elif "frog" in low:
            for side in (-1, 1):
                p.shape(ellipse_pts(cx + side * 102, cy - 142, 66, 66, 24), col, stroke_w=sw * 0.98, gloss=True)
        elif "fawn" in low:
            for side in (-1, 1):
                p.crayon_stroke([(cx + side * 66, cy - 154), (cx + side * 112, cy - 248)], width=sw * 0.95, color=(178, 128, 92), closed=False)
                p.crayon_stroke([(cx + side * 92, cy - 208), (cx + side * 132, cy - 224)], width=sw * 0.72, color=(178, 128, 92), closed=False)
                p.shape(ellipse_pts(cx + side * 146, cy - 118, 62, 34, 20, rot=side * -0.4), col, stroke_w=sw * 0.85)
        elif "sheep" in low:
            p.shape(cloud_pts(cx, cy + 12, 224, 198, bumps=10, bump_amp=0.14), col, stroke_w=sw * 1.05, wobble=2.6)
            p.shape(ellipse_pts(cx, cy - 10, 154, 128, 32), (255, 242, 224), stroke_w=sw * 0.85)

        # Signature Ultra-Chubby Mochi Blob Body (just like pet_mochi_duckling.png!)
        if "sheep" not in low:
            body = pear_pts(cx, cy + 14, 174, 212, 186)
            p.shape(body, col, stroke_w=sw * 1.08, wobble=2.8, gloss=True)

        # Turtle shell dome / Bee stripes / Penguin belly / Unicorn rainbow horn!
        if "bee" in low:
            for sy in (42, 108):
                p.crayon_stroke([(cx - 172, cy + sy), (cx + 172, cy + sy)], width=34, color=(112, 76, 60), alpha=215, closed=False)
        elif "penguin" in low or "redpanda" in low or "hamster" in low or "corgi" in low or "shiba" in low or "otter" in low:
            p.watercolor_fill(ellipse_pts(cx, cy + 72, 134, 108, 30), acc, alpha=225)
        elif "turtle" in low:
            p.shape(arch_pts(cx - 168, cy - 148, cx + 168, cy + 28, 24), darken(col, 0.14), stroke_w=sw * 0.88, gloss=True)
        elif "unicorn" in low or "dragon" in low:
            # Golden unicorn horn / tiny cloud dragon horns!
            if "unicorn" in low:
                p.shape([(cx - 34, cy - 152), (cx, cy - 266), (cx + 34, cy - 152)], gold, stroke_w=sw * 0.88, gloss=True)
            else:
                for side in (-1, 1):
                    p.shape([(cx + side * 52, cy - 158), (cx + side * 84, cy - 238), (cx + side * 98, cy - 146)], acc, stroke_w=sw * 0.78)
        elif "phoenix" in low or "lovebird" in low:
            # Cute feather crest!
            for ang in (-0.35, 0.0, 0.35):
                p.leaf(cx + ang * 70, cy - 188, 42, 22, rot=-math.pi / 2 + ang, color=acc, stroke_w=sw * 0.68)

        # Tiny stubby cute feet / side flippers
        for side in (-1, 1):
            p.shape(ellipse_pts(cx + side * 172, cy + 56, 48, 34, 20, rot=side * 0.4), col, stroke_w=sw * 0.82)

        # Adorable Kawaii Face (beak for birds, snout for piggy, bunny_w for mammals!)
        if any(k in low for k in ("chick", "bluebird", "owl", "sparrow", "penguin", "lovebird", "griffin", "phoenix")):
            m_style = "beak"
        elif "piggy" in low:
            m_style = "smile"
            p.shape(ellipse_pts(cx, cy + 10, 44, 30, 22), acc, stroke_w=sw * 0.72, gloss=True)
            p.draw.ellipse([cx - 16, cy + 4, cx - 6, cy + 16], fill=p.ink)
            p.draw.ellipse([cx + 6, cy + 4, cx + 16, cy + 16], fill=p.ink)
        else:
            m_style = "bunny_w"

        p.kawaii_face(cx, cy - 22, scale=0.95, blush_col=pink, eye_sep=68, mouth_style=m_style)

        # Signature cute little pastel bow or leaf hat on top (matches pet_mochi_duckling's cute beret+bow!)
        if seed % 3 == 0:
            p.ribbon_bow(cx + 88, cy - 156, 0.78, pink if col != pink else gold, cream, stroke_w=sw * 0.68)
        elif seed % 3 == 1 and "unicorn" not in low and "fawn" not in low:
            p.flower(cx - 88, cy - 156, 38, acc, gold, stroke_w=sw * 0.6)

    if rarity in ("epic", "legendary"):
        p.sparkle(136, 174, 30, gold)
        p.sparkle(632, 212, 24, pink)

    return add_sticker_halo_and_finish(p.img, 256, 256, halo_px_final=6.5, margin_ratio=0.055)


# ==============================================================================
# CATEGORY 8: 48 WEARABLE COSTUMES (256x256, bunnies/{hats,outfits,hands,faces})
# ==============================================================================
def render_costume(piece: dict[str, Any]) -> Image.Image:
    pid = piece["id"]
    slot = piece.get("slot", "hat")
    seed = stable_seed("costume_" + pid)
    S = 768
    p = CrayonPainter(S, S, seed=seed)

    col = hex_rgb(piece.get("color_hex", "#F9B8CE"))
    acc = hex_rgb(piece.get("accent_hex", "#FFF5E4"))
    cream = (255, 250, 240)
    gold = (255, 226, 138)
    pink = (249, 178, 202)
    wood = hex_rgb(WOOD_MID)
    sw = 12.0
    cx, cy = S * 0.50, S * 0.52
    low = pid.lower()

    if slot == "hat":
        if any(k in low for k in ("star", "pumpkin", "celestial")):
            # Whimsical pointed sugar-witch / astrologer / celestial hat!
            p.shape(ellipse_pts(cx, cy + 124, 264, 72, 34), darken(col, 0.08), stroke_w=sw * 1.05, wobble=2.2)
            cone = [(cx - 178, cy + 114), (cx - 16, cy - 224), (cx + 126, cy - 196), (cx + 178, cy + 114)]
            p.shape(cone, col, stroke_w=sw * 1.05, wobble=2.4, gloss=True)
            p.shape(rounded_rect_pts(cx - 168, cy + 54, cx + 168, cy + 112, 16), acc, stroke_w=sw * 0.85, gloss=True)
            p.shape(star_pts(cx + 124, cy - 196, 56, 26, 5), gold, stroke_w=sw * 0.72, gloss=True)
            if "pumpkin" in low:
                p.ribbon_bow(cx, cy + 82, 1.1, pink, acc, stroke_w=sw * 0.72)
            else:
                p.sparkle(cx - 30, cy - 40, 38, gold)
        elif "baker" in low:
            # Plump pleated pastry chef toque!
            p.shape(cloud_pts(cx, cy - 42, 228, 152, bumps=7, bump_amp=0.14), col, stroke_w=sw * 1.08, wobble=2.4, gloss=True)
            p.shape(rounded_rect_pts(cx - 174, cy + 56, cx + 174, cy + 168, 26), acc, stroke_w=sw * 1.02)
            p.ribbon_bow(cx, cy + 112, 0.9, pink, cream, stroke_w=sw * 0.68)
        elif "macaron" in low:
            # Velvet Princess Mini Crown + Pearls!
            crown = [
                (cx - 196, cy + 132), (cx - 224, cy - 118), (cx - 94, cy + 8),
                (cx, cy - 168), (cx + 94, cy + 8), (cx + 224, cy - 118), (cx + 196, cy + 132),
            ]
            p.shape(crown, col, stroke_w=sw * 1.05, wobble=2.2, gloss=True)
            for gx, gy, gr in [(-224, -124, 24), (0, -174, 30), (224, -124, 24)]:
                p.shape(ellipse_pts(cx + gx, cy + gy, gr, gr, 16), cream, stroke_w=sw * 0.62, gloss=True)
            p.shape(heart_pts(cx, cy + 56, 46), acc, stroke_w=sw * 0.68, gloss=True)
        elif "sakura" in low:
            # Blooming Sakura Blossom Wreath & Silk Ribbon Bow!
            for bx, by, bc in [(-158, 36, col), (-58, -32, acc), (58, -32, col), (158, 36, acc)]:
                p.flower(cx + bx, cy + by, 84, bc, gold, stroke_w=sw * 0.78)
            p.ribbon_bow(cx, cy + 72, 1.25, acc, col, stroke_w=sw * 0.78)
        elif "winter" in low:
            # Fluffy Snow-Pompom Knitted Beanie!
            p.shape(arch_pts(cx - 196, cy - 154, cx + 196, cy + 114, 26), col, stroke_w=sw * 1.05, wobble=2.4, gloss=True)
            p.shape(cloud_pts(cx, cy + 108, 224, 62, bumps=8, bump_amp=0.14), acc, stroke_w=sw * 0.95)
            p.shape(cloud_pts(cx, cy - 178, 66, 62, bumps=7, bump_amp=0.14), acc, stroke_w=sw * 0.88)
            p.sparkle(cx, cy - 36, 44, (255, 255, 255))
        elif "honey" in low:
            # Straw Sunhat with honeycomb ribbon!
            p.shape(ellipse_pts(cx, cy + 88, 286, 86, 36), col, stroke_w=sw * 1.05, wobble=2.2)
            p.shape(arch_pts(cx - 164, cy - 134, cx + 164, cy + 84, 24), lighten(col, 0.14), stroke_w=sw * 1.02, gloss=True)
            p.shape(rounded_rect_pts(cx - 166, cy + 28, cx + 166, cy + 82, 16), acc, stroke_w=sw * 0.82)
            p.flower(cx + 128, cy + 48, 52, cream, gold, stroke_w=sw * 0.68)
        else:
            # Cozy Cafe / Berry / Matcha / Sailor Beret Cap with Bow!
            p.shape(ellipse_pts(cx, cy - 16, 232, 134, 34, rot=-0.08), col, stroke_w=sw * 1.08, wobble=2.4, gloss=True)
            p.shape(rounded_rect_pts(cx - 178, cy + 44, cx + 178, cy + 122, 26), acc, stroke_w=sw * 0.98)
            p.crayon_stroke([(cx - 18, cy - 148), (cx - 38, cy - 196)], width=sw * 1.0, closed=False)
            if "berry" in low:
                p.berry(cx + 124, cy - 52, 54, (238, 114, 138), stroke_w=sw * 0.72)
            elif "matcha" in low:
                p.leaf(cx + 88, cy - 116, 56, 28, rot=0.35, color=darken(col, 0.16), stroke_w=sw * 0.72)
            else:
                p.ribbon_bow(cx + 114, cy + 42, 1.05, darken(acc, 0.12), cream, stroke_w=sw * 0.75)

    elif slot == "outfit":
        if any(k in low for k in ("star", "celestial")):
            # Starry Velvet Cape with golden trim & star clasp!
            cape = [(cx - 142, cy - 148), (cx + 142, cy - 148), (cx + 242, cy + 168), (cx, cy + 206), (cx - 242, cy + 168)]
            p.shape(cape, col, stroke_w=sw * 1.08, wobble=2.6, gloss=True)
            p.crayon_stroke([(cx - 216, cy + 142), (cx, cy + 178), (cx + 216, cy + 142)], width=sw * 1.1, color=acc, closed=False)
            p.shape(star_pts(cx, cy - 122, 52, 24, 5), acc, stroke_w=sw * 0.78, gloss=True)
            p.sparkle(cx - 102, cy + 48, 32, gold)
            p.sparkle(cx + 108, cy + 24, 28, gold)
        elif any(k in low for k in ("berry", "macaron", "pumpkin")):
            # Frilly Layered Pastel Cupcake Dress with Scalloped Lace Hem!
            skirt = [(cx - 146, cy - 154), (cx + 146, cy - 154), (cx + 236, cy + 168), (cx - 236, cy + 168)]
            p.shape(skirt, col, stroke_w=sw * 1.08, wobble=2.4, gloss=True)
            for sx in range(-188, 196, 75):
                p.shape(ellipse_pts(cx + sx, cy + 166, 48, 34, 18), cream, stroke_w=sw * 0.72)
            p.shape(rounded_rect_pts(cx - 158, cy - 72, cx + 158, cy - 16, 16), acc, stroke_w=sw * 0.85)
            p.ribbon_bow(cx, cy - 48, 1.15, acc, cream, stroke_w=sw * 0.75)
        elif any(k in low for k in ("sakura", "matcha")):
            # Crossover Japanese Tea-House Kimono / Haori with Obi Sash!
            p.shape(rounded_rect_pts(cx - 186, cy - 168, cx + 186, cy + 178, 52), col, stroke_w=sw * 1.08, wobble=2.4, gloss=True)
            p.crayon_stroke([(cx - 114, cy - 160), (cx + 82, cy + 8)], width=sw * 1.6, color=acc, closed=False)
            p.crayon_stroke([(cx + 114, cy - 160), (cx - 82, cy + 8)], width=sw * 1.4, color=darken(acc, 0.1), closed=False)
            p.shape(rounded_rect_pts(cx - 188, cy + 4, cx + 188, cy + 92, 18), acc, stroke_w=sw * 0.92)
            p.ribbon_bow(cx, cy + 48, 1.05, pink if "sakura" in low else gold, cream, stroke_w=sw * 0.72)
        elif "winter" in low:
            # Plush Fur-Collar Winter Velvet Coat!
            p.shape(rounded_rect_pts(cx - 196, cy - 134, cx + 196, cy + 186, 62), col, stroke_w=sw * 1.08, gloss=True)
            p.shape(cloud_pts(cx, cy - 122, 214, 72, bumps=8, bump_amp=0.14), acc, stroke_w=sw * 0.92)
            for by in (-22, 62, 134):
                p.shape(ellipse_pts(cx, cy + by, 24, 24, 16), gold, stroke_w=sw * 0.62, gloss=True)
        else:
            # Striped Cafe Apron / Sailor Collar / Gingham Baker Dress!
            p.shape(rounded_rect_pts(cx - 184, cy - 148, cx + 184, cy + 178, 54), col, stroke_w=sw * 1.08, wobble=2.4, gloss=True)
            for sx in (-92, 0, 92):
                p.crayon_stroke([(cx + sx, cy - 138), (cx + sx, cy + 168)], width=24, color=cream, alpha=165, closed=False)
            # Cozy front pocket
            p.shape(rounded_rect_pts(cx - 98, cy + 32, cx + 98, cy + 132, 26), cream, stroke_w=sw * 0.82)
            p.ribbon_bow(cx, cy - 132, 1.15, acc, pink, stroke_w=sw * 0.75)

    elif slot == "hand":
        if any(k in low for k in ("star", "pumpkin", "celestial")):
            # Magic Candy Star Wand / Broomstick!
            p.crayon_stroke([(cx - 138, cy + 206), (cx + 82, cy - 82)], width=sw * 2.1, closed=False)
            p.crayon_stroke([(cx - 138, cy + 206), (cx + 82, cy - 82)], width=sw * 1.1, color=acc, closed=False)
            p.shape(star_pts(cx + 88, cy - 92, 128, 62, 5), col, stroke_w=sw * 1.02, wobble=2.0, gloss=True)
            p.ribbon_bow(cx + 22, cy - 4, 0.95, pink, gold, stroke_w=sw * 0.68)
        elif any(k in low for k in ("cinna", "winter", "matcha")):
            # Pour-Over Kettle / Hot Cocoa Mug / Matcha Bowl!
            p.shape(rounded_rect_pts(cx - 134, cy - 78, cx + 134, cy + 168, 56), col, stroke_w=sw * 1.08, wobble=2.2, gloss=True)
            # Handle
            p.crayon_stroke(quad_bezier((cx + 128, cy - 22), (cx + 236, cy + 36), (cx + 128, cy + 104), 14), width=sw * 2.2, closed=False)
            p.crayon_stroke(quad_bezier((cx + 128, cy - 22), (cx + 236, cy + 36), (cx + 128, cy + 104), 14), width=sw * 1.1, color=acc, closed=False)
            p.shape(cloud_pts(cx, cy - 82, 128, 54, bumps=6, bump_amp=0.16), acc, stroke_w=sw * 0.85, gloss=True)
            p.shape(heart_pts(cx, cy + 52, 44), pink, stroke_w=sw * 0.65)
        elif any(k in low for k in ("berry", "macaron")):
            # Tiered Macaron Dessert Stand!
            p.shape(ellipse_pts(cx, cy + 162, 142, 42, 26), cream, stroke_w=sw * 0.9)
            p.shape(rounded_rect_pts(cx - 24, cy - 52, cx + 24, cy + 152, 10), gold, stroke_w=sw * 0.8)
            p.shape(ellipse_pts(cx, cy + 68, 198, 52, 28), cream, stroke_w=sw * 0.92)
            p.shape(ellipse_pts(cx, cy - 52, 152, 44, 26), cream, stroke_w=sw * 0.9)
            for mx, my, mc in [(-82, 34, col), (82, 34, acc), (0, -86, col)]:
                p.shape(rounded_rect_pts(cx + mx - 54, cy + my - 28, cx + mx + 54, cy + my + 24, 24), mc, stroke_w=sw * 0.78, gloss=True)
        elif "sakura" in low:
            # Tri-color Hanami Dango Skewer!
            p.crayon_stroke([(cx - 118, cy + 204), (cx + 108, cy - 188)], width=sw * 1.4, color=wood, closed=False)
            for idx, (dx, dy, dc) in enumerate([(-48, 84, (176, 218, 156)), (14, -22, cream), (76, -128, col)]):
                p.shape(ellipse_pts(cx + dx, cy + dy, 74, 70, 26), dc, stroke_w=sw * 0.95, gloss=True)
        else:
            # Pastry Whisk / Honey Dipper / Pearl Telescope!
            p.crayon_stroke([(cx - 112, cy + 196), (cx + 68, cy - 92)], width=sw * 2.2, closed=False)
            p.crayon_stroke([(cx - 112, cy + 196), (cx + 68, cy - 92)], width=sw * 1.2, color=acc, closed=False)
            p.shape(ellipse_pts(cx + 88, cy - 118, 96, 118, 28, rot=0.52), col, stroke_w=sw * 1.0, gloss=True)
            p.sparkle(cx - 88, cy - 118, 36, gold)

    else:  # face (Cheek blush stickers / cute glasses / flour whiskers — clean center so eyes shine!)
        # Soft rosy twin cheek aura + bespoke left & right Kawaii face decals!
        for side in (-1, 1):
            fx = cx + side * 172
            fy = cy + 24
            p.soft_blush(fx, fy, 86, 58, col, alpha=175)
            if any(k in low for k in ("star", "celestial", "macaron")):
                p.shape(star_pts(fx, fy - 8, 52, 24, 5), acc, stroke_w=sw * 0.72, gloss=True)
            elif "berry" in low:
                p.berry(fx, fy - 4, 48, acc, stroke_w=sw * 0.7)
            elif "sakura" in low or "honey" in low:
                p.flower(fx, fy - 4, 52, acc, gold, stroke_w=sw * 0.68)
            elif "baker" in low:
                # Cute cocoa round specs + flour dot!
                p.shape(ellipse_pts(cx + side * 124, cy - 42, 92, 88, 28), (255, 252, 244), stroke_w=sw * 1.15, alpha=90)
                p.crayon_stroke([(cx - 32, cy - 42), (cx + 32, cy - 42)], width=sw * 1.0, closed=False)
            else:
                p.shape(heart_pts(fx, fy - 4, 48), acc, stroke_w=sw * 0.72, gloss=True)
            p.sparkle(fx + side * 48, fy - 62, 26, gold)

    # Subtle sticker halo on hat/outfit/hand (gentle thin halo on face so overlays stay airy!)
    return add_sticker_halo_and_finish(
        p.img, 256, 256, halo_px_final=(3.5 if slot == "face" else 6.0), margin_ratio=0.06
    )


# ==============================================================================
# CATEGORY 9: 37 REMAINING MINI-ROOM FURNITURE (assets/art/furniture/<slot>/<id>.png)
# ==============================================================================
def render_furniture(item: dict[str, Any]) -> Image.Image:
    fid = item["id"]
    slot = item.get("slot", "fo")
    seed = stable_seed("furn_" + fid)
    S = 768
    p = CrayonPainter(S, S, seed=seed)

    col = hex_rgb(item.get("color_hex", "#FAD4E2"))
    acc = hex_rgb(item.get("accent_hex", "#DCECE5"))
    cream = (255, 250, 240)
    wood_l = hex_rgb(WOOD_LIGHT)
    wood_m = hex_rgb(WOOD_MID)
    gold = (255, 226, 138)
    pink = (249, 178, 202)
    sw = 11.5
    cx, cy = S * 0.50, S * 0.52
    low = fid.lower()

    if slot == "wp":
        # Scalloped Pastel Wallpaper Swatch Card + Rolled Edge!
        p.shape(rounded_rect_pts(112, 112, 656, 656, 48), col, stroke_w=sw * 1.08, wobble=2.4)
        if "stripe" in low or "wood" in low:
            for sx in range(158, 620, 96):
                p.watercolor_fill(rounded_rect_pts(sx, 128, sx + 48, 640, 8), acc, alpha=190)
        elif "gingham" in low:
            for sx in range(152, 620, 112):
                p.watercolor_fill(rounded_rect_pts(sx, 128, sx + 56, 640, 6), acc, alpha=140)
            for sy in range(152, 620, 112):
                p.watercolor_fill(rounded_rect_pts(128, sy, 640, sy + 56, 6), acc, alpha=140)
        elif "star" in low:
            for sx, sy, sr in [(234, 240, 44), (512, 220, 36), (384, 392, 52), (256, 536, 34), (528, 520, 42)]:
                p.shape(star_pts(sx, sy, sr, sr * 0.45, 5), acc, stroke_w=sw * 0.55, gloss=True)
        else:
            # Polka dots / macaron dots!
            for gx in (224, 384, 544):
                for gy in (224, 384, 544):
                    p.shape(ellipse_pts(gx, gy, 44, 44, 20), acc, stroke_w=sw * 0.55, gloss=True)
        # Re-ink crisp border & add cute rolled corner ribbon!
        p.crayon_stroke(rounded_rect_pts(112, 112, 656, 656, 48), width=sw * 1.08, closed=True)
        p.ribbon_bow(cx, 126, 0.9, pink if col != pink else gold, cream, stroke_w=sw * 0.68)

    elif slot == "fl":
        # Cozy Isometric Diamond Floor Tile / Woven Rug Swatch!
        dia = [(cx, 134), (664, cy), (cx, 664), (104, cy)]
        p.shape(dia, col, stroke_w=sw * 1.1, wobble=2.4, gloss=True)
        if "rug" in low or "velvet" in low:
            p.shape(ellipse_pts(cx, cy, 198, 126, 32), acc, stroke_w=sw * 0.85, gloss=True)
            p.shape(ellipse_pts(cx, cy, 124, 78, 26), lighten(col, 0.35), stroke_w=sw * 0.55)
            p.sparkle(cx, cy, 34, gold)
        else:
            # Cozy checkerboard / planks inside diamond
            for k in (-1, 0, 1):
                p.crayon_stroke([(cx - 170 + k * 74, cy + k * 42 - 90), (cx + 170 + k * 74, cy + k * 42 + 90)], width=sw * 0.65, color=acc, closed=False)
                p.crayon_stroke([(cx + 170 - k * 74, cy + k * 42 - 90), (cx - 170 - k * 74, cy + k * 42 + 90)], width=sw * 0.65, color=acc, closed=False)
        p.crayon_stroke(dia, width=sw * 1.1, closed=True)

    elif slot == "fo":
        # Bespoke Large Hero Room Furniture!
        if "bed" in low or "sofa" in low:
            # Fluffy Cloud Bed / Cinnamoroll Plush Sofa!
            p.shape(cloud_pts(cx, 356, 264, 146, bumps=8, bump_amp=0.14), col, stroke_w=sw * 1.05, wobble=2.4, gloss=True)
            p.shape(rounded_rect_pts(126, 420, 642, 608, 56), acc, stroke_w=sw * 1.05, gloss=True)
            p.shape(ellipse_pts(276, 424, 92, 54, 24), cream, stroke_w=sw * 0.78, gloss=True)
            p.shape(ellipse_pts(492, 424, 92, 54, 24), pink, stroke_w=sw * 0.78, gloss=True)
            for lx in (192, 576):
                p.shape(rounded_rect_pts(lx - 22, 598, lx + 22, 668, 10), wood_m, stroke_w=sw * 0.85)
        elif "table" in low or "kotatsu" in low or "stool" in low:
            # Macaron Tea Table / Kotatsu / Cake Stool!
            p.shape(rounded_rect_pts(136, 368, 632, 616, 48), col, stroke_w=sw * 1.05, gloss=True)
            p.shape(ellipse_pts(cx, 356, 274, 88, 34), acc if "kotatsu" in low else lighten(col, 0.2), stroke_w=sw * 1.0, gloss=True)
            if "stool" in low:
                p.berry(cx, 286, 44, (238, 114, 138), stroke_w=sw * 0.68)
            else:
                p.shape(ellipse_pts(cx, 340, 64, 48, 24), cream, stroke_w=sw * 0.72, gloss=True)
                p.flower(cx + 124, 348, 36, pink, gold, stroke_w=sw * 0.55)
        elif "oven" in low:
            # Caramel Brick Mini Oven with glowing hearth & bread!
            p.shape(arch_pts(148, 168, 620, 634, 26), col, stroke_w=sw * 1.08, gloss=True)
            p.shape(arch_pts(244, 340, 524, 578, 22), (104, 68, 52), stroke_w=sw * 0.88)
            p.soft_glow(cx, 480, 118, 96, acc, alpha=145)
            p.shape(ellipse_pts(cx, 514, 96, 56, 24), (242, 186, 112), stroke_w=sw * 0.72, gloss=True)
        elif "telescope" in low:
            for lx in (264, cx, 504):
                p.crayon_stroke([(cx, 392), (lx, 644)], width=sw * 1.25, color=wood_m, closed=False)
            tube = rounded_rect_pts(180, 260, 588, 368, 24)
            cs, sn = math.cos(-0.42), math.sin(-0.42)
            tube = [(cx + (x - cx) * cs - (y - 314) * sn, 314 + (x - cx) * sn + (y - 314) * cs) for x, y in tube]
            p.shape(tube, col, stroke_w=sw * 1.0, gloss=True)
            p.sparkle(608, 180, 38, gold)
        elif "moon" in low:
            # Crescent Moon Cradle Chair!
            m_pts = ellipse_pts(cx - 24, cy, 224, 236, 36)
            p.shape(m_pts, col, stroke_w=sw * 1.08, gloss=True)
            p.shape(ellipse_pts(cx + 96, cy - 28, 152, 168, 30), (255, 253, 247), stroke_w=sw * 0.92)
            p.shape(ellipse_pts(cx - 20, cy + 124, 108, 62, 24), acc, stroke_w=sw * 0.78, gloss=True)
            p.sparkle(cx + 128, 210, 34, gold)
        elif "bonsai" in low:
            # Mini Indoor Sakura Bonsai Tree!
            p.shape([(244, 512), (524, 512), (484, 644), (284, 644)], (218, 156, 118), stroke_w=sw * 0.98)
            p.crayon_stroke(quad_bezier((cx, 516), (312, 412), (412, 304), 14), width=sw * 3.0, color=acc, closed=False)
            for bx, by, br in [(274, 294, 118), (474, 274, 126), (374, 206, 134)]:
                p.shape(cloud_pts(bx, by, br, br * 0.78, 7, 0.14), col, stroke_w=sw * 0.88, gloss=True)
            p.flower(374, 234, 42, cream, gold, stroke_w=sw * 0.58)
        else:
            # Mint Espresso Cart / Waffle Display Shelf!
            p.shape(rounded_rect_pts(156, 198, 612, 628, 32), col, stroke_w=sw * 1.08, gloss=True)
            for sy in (340, 488):
                p.shape(rounded_rect_pts(178, sy, 590, sy + 28, 8), acc, stroke_w=sw * 0.72)
            for jx, jc in [(272, cream), (384, pink), (496, gold)]:
                p.shape(ellipse_pts(jx, 302, 42, 42, 20), jc, stroke_w=sw * 0.68, gloss=True)

    elif slot == "wo":
        # Bespoke Wall Decor (Clock, Window, Garland, Mirror, Pans, Map, Lights, Windchime, Polaroid Board)!
        if "clock" in low or "mirror" in low:
            p.shape(ellipse_pts(cx, cy, 224, 224, 38), col, stroke_w=sw * 1.1, wobble=2.4, gloss=True)
            p.shape(ellipse_pts(cx, cy, 174, 174, 34), cream if "clock" in low else (228, 244, 252), stroke_w=sw * 0.85, gloss=True)
            if "clock" in low:
                p.crayon_stroke([(cx, cy), (cx, cy - 102)], width=sw * 0.9, closed=False)
                p.crayon_stroke([(cx, cy), (cx + 76, cy + 44)], width=sw * 0.9, closed=False)
                p.shape(ellipse_pts(cx, cy, 18, 18, 14), acc, stroke_w=sw * 0.55)
            else:
                p.ribbon_bow(cx, 152, 1.15, col, cream, stroke_w=sw * 0.72)
        elif "garland" in low or "lights" in low:
            wire = quad_bezier((92, 256), (cx, 440), (676, 256), 20)
            p.crayon_stroke(wire, width=sw * 0.85, closed=False)
            for idx, (gx, gy) in enumerate([(186, 310), (284, 348), (384, 364), (484, 348), (582, 310)]):
                gc = col if idx % 2 == 0 else acc
                if "lights" in low:
                    p.soft_glow(gx, gy + 44, 62, 62, gold, alpha=130)
                    p.shape(star_pts(gx, gy + 44, 52, 24, 5), gc, stroke_w=sw * 0.72, gloss=True)
                else:
                    p.shape([(gx - 42, gy), (gx + 42, gy), (gx, gy + 96)], gc, stroke_w=sw * 0.78)
        elif "windchime" in low:
            p.crayon_stroke([(180, 178), (588, 178)], width=sw * 1.4, color=wood_m, closed=False)
            for wx, wc in [(264, col), (384, acc), (504, pink)]:
                p.shape(arch_pts(wx - 48, 240, wx + 48, 356, 18), wc, stroke_w=sw * 0.85, gloss=True)
                p.shape(rounded_rect_pts(wx - 22, 384, wx + 22, 578, 10), lighten(wc, 0.2), stroke_w=sw * 0.7)
        else:
            # Framed Wall Art / Cafe Menu / Window / Constellation Map / Polaroid Corkboard!
            p.shape(rounded_rect_pts(118, 156, 650, 608, 36), wood_l if "board" in low or "shelf" in low else col, stroke_w=sw * 1.08, gloss=True)
            p.shape(rounded_rect_pts(164, 202, 604, 562, 22), acc if "board" not in low else cream, stroke_w=sw * 0.82)
            p.shape(heart_pts(cx, cy, 84) if "board" in low else star_pts(cx, cy, 96, 46, 5), pink if "board" in low else gold, stroke_w=sw * 0.72, gloss=True)
            p.ribbon_bow(cx, 156, 0.9, pink, cream, stroke_w=sw * 0.65)

    else:  # de (Tabletop Decor: Lamp, Musicbox, Teapot Set, Snowglobe, Sakura Lantern!)
        if "snowglobe" in low:
            p.shape(ellipse_pts(cx, 356, 206, 206, 38), (222, 240, 255), stroke_w=sw * 1.05, gloss=True)
            p.shape(star_pts(cx, 356, 86, 42, 5), acc, stroke_w=sw * 0.75, gloss=True)
            p.shape([(214, 514), (554, 514), (588, 636), (180, 636)], col, stroke_w=sw * 1.02, gloss=True)
        elif "lamp" in low or "lantern" in low:
            p.soft_glow(cx, 340, 236, 212, gold, alpha=130)
            p.shape(rounded_rect_pts(312, 488, 456, 636, 24), acc, stroke_w=sw * 0.95)
            shade = [(204, 496), (268, 198), (500, 198), (564, 496)]
            p.shape(shade, col, stroke_w=sw * 1.08, wobble=2.4, gloss=True)
            p.flower(cx, 356, 56, pink, gold, stroke_w=sw * 0.62)
        elif "teapot" in low:
            p.shape(ellipse_pts(cx, 444, 194, 162, 36), col, stroke_w=sw * 1.08, gloss=True)
            p.shape(ellipse_pts(cx, 286, 84, 34, 22), acc, stroke_w=sw * 0.85)
            p.shape(ellipse_pts(cx, 248, 32, 32, 16), gold, stroke_w=sw * 0.72, gloss=True)
            p.crayon_stroke(quad_bezier((196, 420), (92, 340), (144, 280), 14), width=sw * 2.2, closed=False)
            p.crayon_stroke(quad_bezier((196, 420), (92, 340), (144, 280), 14), width=sw * 1.1, color=col, closed=False)
        else:
            # Strawberry Rotating Music Box!
            p.shape(rounded_rect_pts(180, 392, 588, 634, 34), col, stroke_w=sw * 1.08, gloss=True)
            p.shape(ellipse_pts(cx, 392, 206, 52, 28), cream, stroke_w=sw * 0.88)
            p.berry(cx, 276, 98, col, stroke_w=sw * 0.92)
            p.sparkle(576, 224, 34, gold)

    return add_sticker_halo_and_finish(p.img, 256, 256, halo_px_final=6.0, margin_ratio=0.055)


# ==============================================================================
# CATEGORY 10: 16 COLLECTIBLES (standees/<id>.png & badges/<id>.png, 256x256)
# ==============================================================================
def render_collectible(item: dict[str, Any]) -> Image.Image:
    cid = item["id"]
    kind = item.get("kind", "standee")
    seed = stable_seed("coll_" + cid)
    S = 768
    p = CrayonPainter(S, S, seed=seed)

    col = hex_rgb(item.get("color_hex", "#FFFDF9"))
    acc = hex_rgb(item.get("accent_hex", "#A8DEC9"))
    cream = (255, 250, 240)
    gold = (255, 226, 138)
    pink = (249, 178, 202)
    cocoa = (128, 86, 62)
    mint = (168, 222, 201)
    berry = (238, 108, 134)
    peach = (255, 184, 152)
    matcha = (138, 188, 118)
    violet = (176, 152, 228)
    sw = 11.0
    cx, cy = S * 0.50, S * 0.48
    low = cid.lower()

    if kind == "standee":
        # Scalloped glittery acrylic base plate
        p.shape(ellipse_pts(cx, 656, 232, 62, 34), acc, stroke_w=sw * 1.0, gloss=True)
        p.shape(ellipse_pts(cx, 646, 188, 40, 30), lighten(acc, 0.36), stroke_w=sw * 0.55)
        # Crystal-clear glossy acrylic die-cut arch slab with bespoke pastel backdrop!
        slab = arch_pts(144, 72, 624, 634, 32)
        p.shape(slab, (238, 249, 255), stroke_w=sw * 1.1, wobble=1.8, gloss=True)
        inner_slab = arch_pts(174, 102, 594, 606, 30)
        bg_tint = (68, 56, 104) if "starry" in low else mix_rgb(acc, cream, 0.55)
        p.shape(inner_slab, bg_tint, stroke_w=sw * 0.65)

        # Helper to draw a cute chibi bunny head (upright or floppy ears) at custom coords/scale
        def chibi_bunny(bx: float, by: float, sc: float, fur_c: tuple[int, int, int], floppy: bool = False, happy_arc: bool = False) -> None:
            if floppy:
                for side in (-1, 1):
                    p.shape(ellipse_pts(bx + side * 116 * sc, by + 18 * sc, 56 * sc, 30 * sc, 20, rot=side * 0.38), fur_c, stroke_w=sw * 0.85)
                    p.shape(ellipse_pts(bx + side * 118 * sc, by + 22 * sc, 32 * sc, 15 * sc, 14, rot=side * 0.38), pink, stroke_w=sw * 0.38)
            else:
                for side in (-1, 1):
                    p.shape(ellipse_pts(bx + side * 52 * sc, by - 110 * sc, 30 * sc, 74 * sc, 20, rot=side * 0.16), fur_c, stroke_w=sw * 0.85)
                    p.shape(ellipse_pts(bx + side * 52 * sc, by - 104 * sc, 15 * sc, 44 * sc, 14, rot=side * 0.16), pink, stroke_w=sw * 0.38)
            p.shape(ellipse_pts(bx, by, 108 * sc, 94 * sc, 28), fur_c, stroke_w=sw * 0.92, gloss=True)
            p.kawaii_face(bx, by + 4 * sc, scale=0.64 * sc, blush_col=pink, happy_eyes=happy_arc, mouth_style="bunny_w")

        if "barista" in low:
            # 1. 玉桂兔手冲咖啡立牌: Floppy-eared Cinnamoroll barista + mint apron + gooseneck kettle & steaming mug!
            chibi_bunny(cx - 12, 294, 0.95, cream, floppy=True)
            # Mint barista beret on head
            p.shape(ellipse_pts(cx - 12, 206, 78, 34, 24), mint, stroke_w=sw * 0.82, gloss=True)
            p.ribbon_bow(cx + 38, 198, 0.55, cocoa, gold, stroke_w=sw * 0.5)
            # Apron torso
            p.shape(rounded_rect_pts(cx - 86, 376, cx + 62, 558, 32), mint, stroke_w=sw * 0.88, gloss=True)
            p.shape(rounded_rect_pts(cx - 56, 408, cx + 32, 476, 18), cream, stroke_w=sw * 0.55)
            p.shape(heart_pts(cx - 12, 442, 22), cocoa, stroke_w=sw * 0.45)
            # Steaming coffee mug on right + tiny pour-over kettle spout!
            p.shape(rounded_rect_pts(cx + 38, 434, cx + 148, 554, 24), cream, stroke_w=sw * 0.88, gloss=True)
            p.shape(ellipse_pts(cx + 93, 442, 48, 16, 20), cocoa, stroke_w=sw * 0.6)
            p.crayon_stroke([(cx + 146, 466), (cx + 174, 482), (cx + 174, 514), (cx + 146, 526)], width=sw * 0.8, color=hex_rgb(INK_HEX), closed=False)
            p.crayon_stroke([(cx + 76, 412), (cx + 68, 386), (cx + 82, 362)], width=sw * 0.55, color=(255, 255, 255, 210), closed=False)
            p.crayon_stroke([(cx + 108, 412), (cx + 102, 384), (cx + 116, 358)], width=sw * 0.55, color=(255, 255, 255, 210), closed=False)

        elif "parfait" in low:
            # 2. 奶油芭菲圣代立牌: Bunny peeking out of a tall footed glass parfait sundae with strawberry & wafer!
            # Tall glass pedestal foot & bowl
            p.shape(ellipse_pts(cx, 578, 86, 22, 24), (218, 244, 252), stroke_w=sw * 0.78)
            p.shape(rounded_rect_pts(cx - 24, 516, cx + 24, 578, 10), (218, 244, 252), stroke_w=sw * 0.78)
            glass_pts = [(cx - 128, 336), (cx + 128, 336), (cx + 84, 528), (cx - 84, 528)]
            p.shape(glass_pts, (255, 234, 240), stroke_w=sw * 0.92, gloss=True)
            # Layered parfait stripes (strawberry pink + custard yellow)
            p.shape([(cx - 108, 408), (cx + 108, 408), (cx + 96, 456), (cx - 96, 456)], pink, stroke_w=sw * 0.5)
            p.shape([(cx - 94, 458), (cx + 94, 458), (cx + 84, 504), (cx - 84, 504)], gold, stroke_w=sw * 0.5)
            # Wafer biscuit stick poking out right
            p.shape(rounded_rect_pts(cx + 68, 178, cx + 114, 332, 14), (226, 174, 114), stroke_w=sw * 0.78)
            # Bunny peeking above whipped cream rim!
            chibi_bunny(cx - 12, 286, 0.86, cream, floppy=False, happy_arc=True)
            # Fluffy whipped cream collar + bright red strawberry garnish!
            p.shape(cloud_pts(cx, 344, 138, 40, 7, 0.22), cream, stroke_w=sw * 0.85, gloss=True)
            p.berry(cx + 88, 326, 36, berry, stroke_w=sw * 0.62)
            p.berry(cx - 92, 332, 30, berry, stroke_w=sw * 0.58)

        elif "princess" in low:
            # 3. 草莓奶霜公主立牌: Bunny in frilly pink strawberry lace gown + golden crown + heart wand!
            # Layered ruffled strawberry cake dress
            dress_pts = [(cx - 64, 370), (cx + 64, 370), (cx + 148, 566), (cx - 148, 566)]
            p.shape(dress_pts, pink, stroke_w=sw * 0.92, gloss=True)
            p.shape(cloud_pts(cx, 558, 148, 34, 8, 0.20), cream, stroke_w=sw * 0.75)
            p.ribbon_bow(cx, 412, 0.92, berry, gold, stroke_w=sw * 0.62)
            p.berry(cx - 68, 496, 26, berry, stroke_w=sw * 0.5)
            p.berry(cx + 68, 496, 26, berry, stroke_w=sw * 0.5)
            # Princess bunny head + golden tiara!
            chibi_bunny(cx, 294, 0.90, col, floppy=False, happy_arc=False)
            crown_pts = [(cx - 62, 212), (cx - 48, 152), (cx - 18, 184), (cx, 138), (cx + 18, 184), (cx + 48, 152), (cx + 62, 212)]
            p.shape(crown_pts, gold, stroke_w=sw * 0.8, gloss=True)
            p.shape(heart_pts(cx, 184, 18), berry, stroke_w=sw * 0.45)
            # Heart scepter on right
            p.crayon_stroke([(cx + 132, 336), (cx + 114, 496)], width=sw * 0.75, color=gold, closed=False)
            p.shape(heart_pts(cx + 134, 314, 34), berry, stroke_w=sw * 0.65, gloss=True)

        elif "picnic" in low:
            # 4. 蜜桃野餐篮兔立牌: Cheerful bunny tucked inside woven wicker picnic basket with rosy peaches!
            # Woven basket handle arch behind bunny
            p.crayon_stroke(
                [(cx - 134, 376), (cx - 118, 212), (cx, 156), (cx + 118, 212), (cx + 134, 376)],
                width=sw * 1.45, color=hex_rgb(INK_HEX), closed=False,
            )
            p.crayon_stroke(
                [(cx - 134, 376), (cx - 118, 212), (cx, 156), (cx + 118, 212), (cx + 134, 376)],
                width=sw * 0.9, color=(216, 166, 108), closed=False,
            )
            chibi_bunny(cx, 312, 0.88, col, floppy=False, happy_arc=True)
            # Rosy peaches flanking bunny inside basket
            for px_off in (-104, 104):
                p.shape(ellipse_pts(cx + px_off, 368, 44, 42, 22), peach, stroke_w=sw * 0.78, gloss=True)
                p.leaf(cx + px_off + 14, 326, 26, 14, rot=-0.45, color=matcha, stroke_w=sw * 0.45)
            # Woven wicker basket front + pink gingham napkin edge
            b_pts = [(cx - 144, 384), (cx + 144, 384), (cx + 114, 566), (cx - 114, 566)]
            p.shape(b_pts, (226, 178, 122), stroke_w=sw * 0.95, gloss=True)
            for gy in (428, 474, 520):
                p.crayon_stroke([(cx - 126, gy), (cx + 126, gy)], width=sw * 0.52, color=cocoa, closed=False)
            for gx in (-78, -26, 26, 78):
                p.crayon_stroke([(cx + gx, 392), (cx + gx * 0.82, 558)], width=sw * 0.48, color=cocoa, closed=False)
            # Gingham cloth triangle drape
            p.shape([(cx - 138, 384), (cx + 138, 384), (cx, 446)], (255, 214, 226), stroke_w=sw * 0.72)

        elif "chef" in low:
            # 5. 焦糖布丁主厨立牌: Bunny in tall pleated white chef toque holding glossy caramel pudding plate!
            chibi_bunny(cx, 316, 0.86, col, floppy=False, happy_arc=False)
            # Tall puffy white chef hat!
            p.shape(cloud_pts(cx, 176, 98, 56, 7, 0.20), cream, stroke_w=sw * 0.88, gloss=True)
            p.shape(rounded_rect_pts(cx - 72, 204, cx + 72, 246, 14), cream, stroke_w=sw * 0.78)
            p.crayon_stroke([(cx - 64, 226), (cx + 64, 226)], width=sw * 0.45, color=berry, closed=False)
            # Red chef neckerchief
            p.ribbon_bow(cx, 404, 0.72, berry, gold, stroke_w=sw * 0.58)
            # Dessert plate + glossy wobbling caramel custard pudding in foreground!
            p.shape(ellipse_pts(cx, 546, 152, 44, 28), cream, stroke_w=sw * 0.88, gloss=True)
            pud_pts = [(cx - 88, 536), (cx + 88, 536), (cx + 62, 434), (cx - 62, 434)]
            p.shape(pud_pts, gold, stroke_w=sw * 0.88, gloss=True)
            # Dripping dark caramel sauce cap on pudding
            cap_pts = cloud_pts(cx, 444, 68, 28, 6, 0.22)
            p.shape(cap_pts, (148, 86, 48), stroke_w=sw * 0.72, gloss=True)
            p.berry(cx, 412, 22, berry, stroke_w=sw * 0.5)

        elif "teapot" in low:
            # 6. 抹茶茶壶兔立牌: Chubby matcha bunny popping out of a plump ceramic teapot with spout & handle!
            chibi_bunny(cx, 294, 0.88, col, floppy=False, happy_arc=True)
            # Ceramic teapot spout (left) & loop handle (right)
            spout_pts = [(cx - 110, 444), (cx - 186, 378), (cx - 166, 350), (cx - 94, 404)]
            p.shape(spout_pts, matcha, stroke_w=sw * 0.85, gloss=True)
            p.crayon_stroke([(cx + 114, 404), (cx + 178, 418), (cx + 174, 496), (cx + 108, 514)], width=sw * 1.45, color=hex_rgb(INK_HEX), closed=False)
            p.crayon_stroke([(cx + 114, 404), (cx + 178, 418), (cx + 174, 496), (cx + 108, 514)], width=sw * 0.82, color=matcha, closed=False)
            # Plump ceramic matcha teapot belly
            p.shape(ellipse_pts(cx, 468, 134, 108, 32), matcha, stroke_w=sw * 0.95, gloss=True)
            p.shape(ellipse_pts(cx, 378, 104, 24, 24), lighten(matcha, 0.22), stroke_w=sw * 0.72)
            # Tiny sakura blossom painted on teapot front
            p.flower(cx, 474, 44, pink, gold, stroke_w=sw * 0.55)
            # Teapot lid tilted playfully on bunny's head
            p.shape(ellipse_pts(cx + 38, 198, 44, 18, 20, rot=0.28), matcha, stroke_w=sw * 0.7)
            p.shape(ellipse_pts(cx + 46, 178, 16, 16, 16), gold, stroke_w=sw * 0.55)

        elif "observatory" in low:
            # 7. 星夜观星兔幻彩立牌: Violet starry bunny beside brass observatory telescope & glowing crescent moon!
            # Glowing golden crescent moon & stars in twilight arch
            p.shape(ellipse_pts(cx - 114, 212, 48, 48, 26), gold, stroke_w=sw * 0.72, gloss=True)
            p.shape(ellipse_pts(cx - 94, 204, 38, 40, 22), bg_tint, stroke_w=0.0)
            p.shape(star_pts(cx + 124, 194, 34, 16, 5), gold, stroke_w=sw * 0.55)
            p.shape(star_pts(cx - 134, 308, 22, 10, 4), pink, stroke_w=sw * 0.4)
            # Starry wizard bunny
            chibi_bunny(cx - 32, 340, 0.88, col, floppy=False, happy_arc=False)
            # Pointy starry wizard hat!
            hat_pts = [(cx - 102, 266), (cx - 24, 132), (cx + 46, 266)]
            p.shape(hat_pts, violet, stroke_w=sw * 0.85, gloss=True)
            p.shape(ellipse_pts(cx - 30, 268, 92, 22, 24), violet, stroke_w=sw * 0.78)
            p.shape(star_pts(cx - 26, 208, 22, 10, 5), gold, stroke_w=sw * 0.42)
            # Brass observatory telescope on tripod on right!
            p.crayon_stroke([(cx + 96, 466), (cx + 58, 568)], width=sw * 0.72, color=cocoa, closed=False)
            p.crayon_stroke([(cx + 96, 466), (cx + 136, 568)], width=sw * 0.72, color=cocoa, closed=False)
            tel_pts = [(cx + 28, 476), (cx + 158, 398), (cx + 178, 434), (cx + 48, 508)]
            p.shape(tel_pts, gold, stroke_w=sw * 0.85, gloss=True)
            p.shape(ellipse_pts(cx + 168, 416, 16, 26, 18, rot=-0.52), (186, 232, 255), stroke_w=sw * 0.6)

        else:
            # 8. 金箔星糖皇冠立牌: Royal golden-halo bunny wearing jeweled sugar crown on plush cushion!
            # Radiant golden star halo behind bunny
            p.shape(star_pts(cx, 316, 162, 118, 12), lighten(gold, 0.25), stroke_w=sw * 0.65)
            # Plush royal velvet cushion at base
            p.shape(rounded_rect_pts(cx - 146, 446, cx + 146, 562, 42), berry, stroke_w=sw * 0.92, gloss=True)
            p.crayon_stroke([(cx - 122, 504), (cx + 122, 504)], width=sw * 0.68, color=gold, closed=False)
            p.ribbon_bow(cx, 462, 0.95, gold, cream, stroke_w=sw * 0.62)
            # Royal bunny + ornate jeweled crown!
            chibi_bunny(cx, 322, 0.92, col, floppy=False, happy_arc=False)
            crown_pts = [(cx - 76, 228), (cx - 60, 142), (cx - 22, 186), (cx, 124), (cx + 22, 186), (cx + 60, 142), (cx + 76, 228)]
            p.shape(crown_pts, (248, 198, 72), stroke_w=sw * 0.88, gloss=True)
            p.shape(ellipse_pts(cx, 188, 18, 18, 16), berry, stroke_w=sw * 0.5)
            p.shape(ellipse_pts(cx - 42, 196, 13, 13, 14), mint, stroke_w=sw * 0.45)
            p.shape(ellipse_pts(cx + 42, 196, 13, 13, 14), violet, stroke_w=sw * 0.45)

        # Subtle glossy acrylic corner glint (NEVER obscures centerpiece!)
        p.glossy_highlight(232, 184, 24, 52, rot=0.35, alpha=145)
        p.sparkle(224, 178, 28, gold)
        p.sparkle(544, 252, 26, pink)
    else:
        # Round Glossy Holographic Tin Pin Badge (吧唧) — each of the 8 badges gets its own iconic motif!
        p.shape(ellipse_pts(cx, cy + 16, 274, 274, 44), cream, stroke_w=sw * 1.15, gloss=True)
        p.shape(ellipse_pts(cx, cy + 16, 242, 242, 42), col, stroke_w=sw * 0.85, gloss=True)
        # Scalloped decorative dotted inner lace ring
        for i in range(18):
            a = math.tau * i / 18
            dx, dy = cx + math.cos(a) * 204, cy + 16 + math.sin(a) * 204
            p.draw.ellipse([dx - 11, dy - 11, dx + 11, dy + 11], fill=(255, 252, 245, 225))

        bc = cy + 16
        if "latte" in low:
            # 薄荷拿铁拉花吧唧: Ceramic café cup with bunny-ear latte art foam!
            p.shape(ellipse_pts(cx, bc + 86, 126, 34, 28), cream, stroke_w=sw * 0.82)
            p.shape(rounded_rect_pts(cx - 98, bc - 36, cx + 98, bc + 90, 42), cream, stroke_w=sw * 0.9, gloss=True)
            p.crayon_stroke([(cx + 96, bc - 8), (cx + 132, bc + 12), (cx + 128, bc + 52), (cx + 94, bc + 62)], width=sw * 0.85, color=hex_rgb(INK_HEX), closed=False)
            p.shape(ellipse_pts(cx, bc - 34, 88, 34, 26), (176, 126, 86), stroke_w=sw * 0.72)
            p.shape(ellipse_pts(cx, bc - 32, 44, 24, 22), cream, stroke_w=sw * 0.45)
            p.shape(ellipse_pts(cx - 18, bc - 56, 12, 22, 16, rot=-0.2), cream, stroke_w=sw * 0.42)
            p.shape(ellipse_pts(cx + 18, bc - 56, 12, 22, 16, rot=0.2), cream, stroke_w=sw * 0.42)
        elif "cinnamon" in low:
            # 肉桂糖霜卷吧唧: Swirled glazed cinnamon roll (inspired by user's Starbucks×Cinnamoroll reference!)
            p.shape(ellipse_pts(cx, bc + 14, 134, 108, 32), (218, 164, 106), stroke_w=sw * 0.95, gloss=True)
            p.shape(ellipse_pts(cx, bc + 2, 118, 86, 30), cream, stroke_w=sw * 0.75, gloss=True)
            swirl_pts = []
            for k in range(36):
                ang = k * 0.34
                rad = 10.0 + k * 2.55
                swirl_pts.append((cx + math.cos(ang) * rad, bc + 2 + math.sin(ang) * rad * 0.72))
            p.crayon_stroke(swirl_pts, width=sw * 0.85, color=cocoa, closed=False)
            p.sparkle(cx - 88, bc - 78, 24, gold)
        elif "macaron" in low:
            # 三层马卡龙塔吧唧: 3-tier pastel pink, yellow & mint stacked macaron tower!
            for my, mc in [(74, mint), (4, gold), (-66, pink)]:
                p.shape(rounded_rect_pts(cx - 102, bc + my - 28, cx + 102, bc + my + 28, 26), mc, stroke_w=sw * 0.85, gloss=True)
                p.crayon_stroke([(cx - 86, bc + my), (cx + 86, bc + my)], width=sw * 0.78, color=cream, closed=False)
            p.ribbon_bow(cx, bc - 106, 0.75, berry, gold, stroke_w=sw * 0.58)
        elif "soda" in low:
            # 樱桃气泡水吧唧: Sparkling cherry soda glass with striped straw & twin cherries!
            glass = [(cx - 84, bc - 86), (cx + 84, bc - 86), (cx + 66, bc + 106), (cx - 66, bc + 106)]
            p.shape(glass, (255, 206, 222), stroke_w=sw * 0.9, gloss=True)
            p.shape(cloud_pts(cx, bc - 84, 88, 30, 6, 0.2), cream, stroke_w=sw * 0.75)
            p.crayon_stroke([(cx + 28, bc - 96), (cx + 76, bc - 154)], width=sw * 0.9, color=berry, closed=False)
            p.shape(ellipse_pts(cx - 18, bc - 106, 26, 26, 20), berry, stroke_w=sw * 0.7, gloss=True)
            p.shape(ellipse_pts(cx + 22, bc - 92, 24, 24, 20), berry, stroke_w=sw * 0.7, gloss=True)
            for bx_o, by_o, br_o in [(-32, 16, 12), (24, -18, 10), (14, 48, 14), (-22, 62, 9)]:
                p.shape(ellipse_pts(cx + bx_o, bc + by_o, br_o, br_o, 14), (255, 255, 255), stroke_w=sw * 0.35)
        elif "waffle" in low:
            # 蜂蜜华夫饼吧唧: Crisp golden grid waffle + melting butter pat + honey drip!
            p.shape(ellipse_pts(cx, bc + 8, 126, 126, 36), (236, 184, 98), stroke_w=sw * 0.95, gloss=True)
            for g in (-58, -20, 20, 58):
                p.crayon_stroke([(cx + g, bc - 90), (cx + g, bc + 104)], width=sw * 0.55, color=cocoa, closed=False)
                p.crayon_stroke([(cx - 96, bc + 8 + g), (cx + 96, bc + 8 + g)], width=sw * 0.55, color=cocoa, closed=False)
            p.shape(rounded_rect_pts(cx - 38, bc - 28, cx + 38, bc + 44, 14), (255, 240, 152), stroke_w=sw * 0.72, gloss=True)
            p.shape(cloud_pts(cx, bc + 68, 72, 26, 5, 0.2), (248, 192, 68), stroke_w=sw * 0.55)
        elif "truffle" in low:
            # 黑巧松露礼盒吧唧: Velvet chocolate truffle box tied with gold ribbon!
            p.shape(rounded_rect_pts(cx - 110, bc - 62, cx + 110, bc + 98, 26), (118, 74, 54), stroke_w=sw * 0.92, gloss=True)
            p.shape(rounded_rect_pts(cx - 22, bc - 62, cx + 22, bc + 98, 6), gold, stroke_w=sw * 0.55)
            p.shape(rounded_rect_pts(cx - 110, bc - 4, cx + 110, bc + 38, 6), gold, stroke_w=sw * 0.55)
            p.ribbon_bow(cx, bc - 64, 1.15, gold, pink, stroke_w=sw * 0.72)
        elif "moon" in low:
            # 樱花新月流沙吧唧: Golden crescent moon swing + sakura blossoms!
            p.shape(ellipse_pts(cx, bc + 6, 114, 114, 34), gold, stroke_w=sw * 0.88, gloss=True)
            p.shape(ellipse_pts(cx + 38, bc - 18, 92, 92, 30), col, stroke_w=0.0)
            p.flower(cx - 62, bc + 68, 52, pink, gold, stroke_w=sw * 0.62)
            p.flower(cx + 58, bc + 78, 38, (255, 224, 236), gold, stroke_w=sw * 0.52)
            p.shape(star_pts(cx + 42, bc - 54, 32, 15, 5), cream, stroke_w=sw * 0.52)
        else:
            # 薰衣草星尘镭射吧唧: Prismatic faceted lavender crystal star & sprigs!
            p.shape(star_pts(cx, bc + 6, 134, 66, 6), violet, stroke_w=sw * 0.9, gloss=True)
            p.shape(star_pts(cx, bc + 6, 78, 38, 6), lighten(violet, 0.45), stroke_w=sw * 0.52)
            p.shape(star_pts(cx, bc + 6, 36, 18, 4), gold, stroke_w=sw * 0.45)
            p.sparkle(cx - 92, bc - 86, 26, gold)
            p.sparkle(cx + 96, bc + 86, 24, pink)

        # Subtle curved upper-left dome reflection (cleanly reveals centerpiece!)
        p.glossy_highlight(cx - 96, cy - 118, 68, 28, rot=-0.55, alpha=165)
        p.glossy_highlight(cx + 112, cy + 118, 28, 14, rot=-0.55, alpha=110)
        p.sparkle(560, 210, 32, gold)

    return add_sticker_halo_and_finish(p.img, 256, 256, halo_px_final=6.0, margin_ratio=0.05)


# ==============================================================================
# CATEGORY 11: 5 REMAINING EVENT SPRITES (assets/art/events/<id>.png, 256x256)
# ==============================================================================
def render_event(ev: dict[str, Any]) -> Image.Image:
    eid = ev["id"]
    seed = stable_seed("event_" + eid)
    S = 768
    p = CrayonPainter(S, S, seed=seed)

    col = hex_rgb(ev.get("color_hex", "#FFE28A"))
    cream = (255, 250, 240)
    gold = (255, 226, 138)
    pink = (249, 178, 202)
    sw = 12.0
    cx, cy = S * 0.50, S * 0.52

    if eid == "star_sprite":
        # Glowing Pastel-Lavender Star Fairy Sprite with tiny wings & stardust!
        p.soft_glow(cx, cy, 178, 178, gold, alpha=78)
        for side in (-1, 1):
            p.shape(ellipse_pts(cx + side * 198, cy - 28, 108, 66, 24, rot=side * -0.35), (234, 246, 255), stroke_w=sw * 0.88, gloss=True)
        p.shape(star_pts(cx, cy, 232, 134, 5), col, stroke_w=sw * 1.1, wobble=2.6, gloss=True)
        p.kawaii_face(cx, cy + 8, scale=0.92, blush_col=pink, mouth_style="smile")
        p.sparkle(164, 168, 36, gold)
        p.sparkle(608, 198, 28, pink)
    elif eid == "little_magpie":
        # Plump Sky-Blue & Cream Pastel Magpie carrying a Pink Ribboned Gift Box!
        # Tail & wings
        p.shape([(cx + 124, cy + 16), (cx + 268, cy - 64), (cx + 244, cy + 36), (cx + 114, cy + 68)], darken(col, 0.14), stroke_w=sw * 0.95)
        p.shape(pear_pts(cx, cy + 8, 152, 184, 154), col, stroke_w=sw * 1.08, wobble=2.4, gloss=True)
        p.shape(ellipse_pts(cx - 24, cy + 48, 118, 96, 28), cream, stroke_w=0, alpha=235)
        p.shape(ellipse_pts(cx + 68, cy + 14, 96, 56, 22, rot=-0.25), darken(col, 0.10), stroke_w=sw * 0.88)
        p.kawaii_face(cx - 48, cy - 42, scale=0.82, blush_col=pink, mouth_style="beak")
        # Hanging gift box from beak!
        p.crayon_stroke([(cx - 122, cy - 12), (cx - 148, cy + 88)], width=sw * 0.65, closed=False)
        p.shape(rounded_rect_pts(cx - 214, cy + 88, cx - 82, cy + 206, 22), pink, stroke_w=sw * 0.88, gloss=True)
        p.ribbon_bow(cx - 148, cy + 88, 0.78, gold, cream, stroke_w=sw * 0.6)
    elif eid == "bunny_gift_box":
        # Overflowing Pastel Ribbon Gift Box with Bunny Ears Peeking Out!
        for side in (-1, 1):
            p.shape(ellipse_pts(cx + side * 66, 178, 44, 108, 24, rot=side * 0.18), cream, stroke_w=sw * 0.98)
            p.shape(ellipse_pts(cx + side * 66, 184, 22, 68, 18, rot=side * 0.18), pink, stroke_w=sw * 0.5)
        p.shape(rounded_rect_pts(156, 312, 612, 646, 38), col, stroke_w=sw * 1.1, wobble=2.4, gloss=True)
        p.shape(rounded_rect_pts(134, 260, 634, 344, 28), lighten(col, 0.18), stroke_w=sw * 1.05, gloss=True)
        p.shape(rounded_rect_pts(cx - 38, 260, cx + 38, 646, 8), gold, stroke_w=sw * 0.78)
        p.ribbon_bow(cx, 264, 1.38, gold, cream, stroke_w=sw * 0.82)
        p.sparkle(156, 184, 34, gold)
        p.sparkle(614, 206, 28, pink)
    elif eid == "season_snail":
        # Sweet Pastel Snail with Swirled Blossom-Petal Candy Shell!
        # Soft pastel slug body
        body = ellipse_pts(cx - 20, cy + 128, 248, 84, 34)
        p.shape(body, cream, stroke_w=sw * 1.05, wobble=2.2, gloss=True)
        p.shape(ellipse_pts(cx - 196, cy + 44, 88, 84, 28), cream, stroke_w=sw * 1.0, gloss=True)
        for side in (-1, 1):
            p.crayon_stroke([(cx - 196 + side * 26, cy - 28), (cx - 216 + side * 48, cy - 118)], width=sw * 0.85, closed=False)
            p.shape(ellipse_pts(cx - 216 + side * 48, cy - 122, 22, 22, 14), pink, stroke_w=sw * 0.62)
        # Giant swirled candy shell!
        p.shape(ellipse_pts(cx + 68, cy - 12, 186, 174, 38), col, stroke_w=sw * 1.1, wobble=2.6, gloss=True)
        sp = [(cx + 68 + math.cos(t) * t * 14.5, cy - 12 + math.sin(t) * t * 13.5) for t in [i * 0.32 for i in range(1, 32)]]
        p.crayon_stroke(sp, width=sw * 0.95, color=darken(col, 0.28), closed=False)
        p.flower(cx + 68, cy - 12, 54, pink, gold, stroke_w=sw * 0.65)
        p.kawaii_face(cx - 196, cy + 48, scale=0.66, blush_col=pink, mouth_style="smile")
    else:  # sugar_butterfly
        # Dreamy Frosted-Sugar Butterfly with Heart Watercolor Wings!
        for side in (-1, 1):
            p.shape(ellipse_pts(cx + side * 168, cy - 68, 168, 128, 32, rot=side * -0.35), col, stroke_w=sw * 1.05, wobble=2.4, gloss=True)
            p.shape(ellipse_pts(cx + side * 138, cy + 88, 126, 98, 28, rot=side * 0.35), pink, stroke_w=sw * 1.0, wobble=2.2, gloss=True)
            p.shape(heart_pts(cx + side * 176, cy - 68, 52), cream, stroke_w=sw * 0.6, gloss=True)
            p.crayon_stroke([(cx + side * 24, cy - 124), (cx + side * 78, cy - 224)], width=sw * 0.78, closed=False)
            p.shape(ellipse_pts(cx + side * 80, cy - 228, 20, 20, 14), gold, stroke_w=sw * 0.58)
        p.shape(pear_pts(cx, cy + 14, 72, 82, 148), cream, stroke_w=sw * 1.02, gloss=True)
        p.kawaii_face(cx, cy - 32, scale=0.65, blush_col=pink, mouth_style="smile")
        p.sparkle(cx, cy - 228, 32, gold)

    return add_sticker_halo_and_finish(p.img, 256, 256, halo_px_final=6.0, margin_ratio=0.055)


# ==============================================================================
# CATEGORY 12: 4 KAMIO SCALLOPED PLAID PHOTO FRAMES (480x600 RGBA, Clear Cutout!)
# Directly inspired by docs/style_references/ref_08.jpg!
# ==============================================================================
PHOTO_FRAME_SPECS = [
    ("frame_plaid_pink", "#FAD4E2", "#FFF2C8", "#DCECE5", "#F28FB0", "plaid"),
    ("frame_mint_lace", "#DCECE5", "#FFF7EA", "#FAD4E2", "#8ECDB6", "lace"),
    ("frame_lavender_star", "#DDD0F6", "#FFE8A8", "#F9C6DC", "#A78BD9", "star"),
    ("frame_honey_gingham", "#FBE4BA", "#FFF7EA", "#FAD4E2", "#D6A577", "gingham"),
]


def render_photo_frame(spec: tuple[str, str, str, str, str, str]) -> Image.Image:
    fid, c1_h, c2_h, c3_h, acc_h, style = spec
    seed = stable_seed("pframe_" + fid)
    # 2x supersampled (960x1200 -> 480x600)
    W, H = 960, 1200
    c1 = np.array(hex_rgb(c1_h), dtype=np.float32)
    c2 = np.array(hex_rgb(c2_h), dtype=np.float32)
    c3 = np.array(hex_rgb(c3_h), dtype=np.float32)
    acc = hex_rgb(acc_h)
    cream = (255, 251, 242)
    gold = (255, 226, 138)

    # 1) Full-bleed painterly gingham / plaid / pastel watercolor pattern
    yy, xx = np.mgrid[0:H, 0:W]
    cell = 56 if style != "lace" else 48
    gx = ((xx // cell) % 2 == 1)
    gy = ((yy // cell) % 2 == 1)
    rgb = np.empty((H, W, 3), dtype=np.float32)
    rgb[:] = c1
    if style in ("plaid", "gingham"):
        rgb = np.where(gx[..., None], rgb * 0.42 + c2 * 0.58, rgb)
        rgb = np.where(gy[..., None], rgb * 0.44 + c3 * 0.56, rgb)
        # Fine crisp Kamio plaid stitch lines
        thin_x = ((xx % cell) < 5)
        thin_y = ((yy % cell) < 5)
        rgb = np.where((thin_x | thin_y)[..., None], rgb * 0.65 + np.array([255, 252, 246], dtype=np.float32) * 0.35, rgb)
    elif style == "lace":
        # Soft vertical mint & cream lace stripes
        rgb = np.where(gx[..., None], c2, c1)
    else:
        # Dreamy lavender starry watercolor gradient wash
        t = (yy / H)[..., None]
        rgb = c1 * (1.0 - t) + (c1 * 0.65 + c3 * 0.35) * t

    paper = sample_paper(W, H, seed % 256, (seed // 7) % 256)
    rgb = np.clip(rgb + (paper * 9.0)[..., None], 0, 255).astype(np.uint8)

    p = CrayonPainter(W, H, seed=seed)
    p.img = Image.fromarray(rgb, "RGB").convert("RGBA")
    p.draw = ImageDraw.Draw(p.img, "RGBA")

    # 2) Lush Kamio Scalloped Inner Cutout Window (100% transparent center, seamless lace wave like ref_08.jpg!)
    ix0, iy0, ix1, iy1 = 118, 114, W - 118, H - 216
    scallop_r = 28
    scallop_step = 48

    frill_centers: list[tuple[float, float]] = []
    for sx in range(ix0 + 24, ix1 - 16, scallop_step):
        frill_centers.append((sx, iy0))
        frill_centers.append((sx, iy1))
    for sy in range(iy0 + 24, iy1 - 16, scallop_step):
        frill_centers.append((ix0, sy))
        frill_centers.append((ix1, sy))

    # Build seamless scalloped frame alpha mask (255 = opaque frame + scalloped frills, 0 = transparent window)
    mask_keep = Image.new("L", (W, H), 255)
    md = ImageDraw.Draw(mask_keep)
    md.rounded_rectangle([ix0, iy0, ix1, iy1], radius=24, fill=0)
    for fx, fy in frill_centers:
        md.ellipse([fx - scallop_r, fy - scallop_r, fx + scallop_r, fy + scallop_r], fill=255)

    # Create seamless cream lace inner rim band + warm cocoa border ONLY along the scalloped boundary (zero overlapping beads!)
    m_arr = np.asarray(mask_keep, dtype=np.float32) / 255.0
    m_erode_lace = np.asarray(mask_keep.filter(ImageFilter.MinFilter(25)), dtype=np.float32) / 255.0
    m_erode_ink = np.asarray(mask_keep.filter(ImageFilter.MinFilter(11)), dtype=np.float32) / 255.0
    lace_band = (m_arr > 0.5) & (m_erode_lace < 0.5)
    ink_band = (m_arr > 0.5) & (m_erode_ink < 0.5)

    frame_arr = np.asarray(p.img, dtype=np.uint8).copy()
    frame_arr[lace_band, :3] = np.array([255, 251, 242], dtype=np.uint8)
    frame_arr[ink_band, :3] = np.array([109, 76, 61], dtype=np.uint8)
    frame_arr[..., 3] = np.where(m_arr > 0.5, 255, 0).astype(np.uint8)
    p.img = Image.fromarray(frame_arr, "RGBA")
    p.draw = ImageDraw.Draw(p.img, "RGBA")

    # Outer warm cocoa storybook border
    p.crayon_stroke(rounded_rect_pts(10, 10, W - 10, H - 10, 28), width=12.0, closed=True)

    # 3) Adorable Kamio Corner Bows & Bottom Polaroid Stickers (matching ref_08.jpg charm!)
    p.ribbon_bow(126, 104, 1.18, acc, cream, stroke_w=8.5)
    p.ribbon_bow(W - 126, 104, 1.18, acc, cream, stroke_w=8.5)
    if style == "plaid":
        p.berry(118, H - 112, 48, acc, stroke_w=7.8)
        p.berry(W - 118, H - 112, 48, acc, stroke_w=7.8)
    elif style == "lace":
        p.flower(122, H - 112, 52, (249, 184, 206), gold, stroke_w=7.2)
        p.flower(W - 122, H - 112, 52, (249, 184, 206), gold, stroke_w=7.2)
    elif style == "star":
        p.shape(star_pts(124, H - 112, 54, 25, 5), gold, stroke_w=7.2, gloss=True)
        p.shape(star_pts(W - 124, H - 112, 54, 25, 5), gold, stroke_w=7.2, gloss=True)
        for sx, sy in [(56, 360), (W - 56, 540), (56, 820), (W - 56, 860)]:
            p.sparkle(sx, sy, 24, gold)
    else:
        p.shape(heart_pts(124, H - 112, 48), (249, 178, 202), stroke_w=7.2, gloss=True)
        p.shape(heart_pts(W - 124, H - 112, 48), (249, 178, 202), stroke_w=7.2, gloss=True)

    # Bottom decorative scalloped watermark ribbon plaque space
    p.sparkle(480, 56, 22, gold)
    p.sparkle(480, H - 108, 24, gold)

    return p.img.resize((480, 600), Image.Resampling.LANCZOS)


# ==============================================================================
# CATEGORY 13: 4 HAND-PAINTED 9-SLICE UI SKINS (assets/art/ui/*.png)
# ==============================================================================
UI_SKIN_SPECS = [
    ("panel_cream_frame", 256, 256),
    ("header_wood_ribbon", 384, 96),
    ("pill_mint", 256, 84),
    ("pill_pink", 256, 84),
]


def render_ui_skin(spec: tuple[str, int, int]) -> Image.Image:
    uid, tw, th = spec
    seed = stable_seed("uiskin_" + uid)
    W, H = tw * 3, th * 3
    p = CrayonPainter(W, H, seed=seed)
    sw = 13.0

    if uid == "panel_cream_frame":
        # Warm Storybook Cream 9-Slice Card with Stitched Inner Border & Corner Sparkles!
        # Subtle warm drop-base rim at bottom
        p.shape(rounded_rect_pts(22, 34, W - 22, H - 14, 72), (218, 192, 166), stroke_w=0, wobble=1.5)
        p.shape(rounded_rect_pts(22, 22, W - 22, H - 28, 72), (255, 248, 234), stroke_w=sw * 1.15, wobble=2.0, shade=0.14, light=0.18, grain=0.04)
        # Inner warm cream highlight bevel + delicate dashed stitch border
        inner = rounded_rect_pts(56, 56, W - 56, H - 62, 48)
        p.crayon_stroke(inner, width=5.5, color=(226, 196, 166), alpha=185, closed=True)
        # Tiny corner hearts/dots (stay cleanly inside 9-slice corners!)
        for cx2, cy2 in [(84, 84), (W - 84, 84), (84, H - 90), (W - 84, H - 90)]:
            p.draw.ellipse([cx2 - 9, cy2 - 9, cx2 + 9, cy2 + 9], fill=(249, 184, 206, 220))
    elif uid == "header_wood_ribbon":
        # Cozy Caramel-Wood Notched Ribbon Header Plaque!
        # Ribbon notched ends left & right
        l_end = [(24, 52), (146, 52), (146, H - 36), (24, H - 36), (72, H * 0.5 + 8)]
        r_end = [(W - 24, 52), (W - 146, 52), (W - 146, H - 36), (W - 24, H - 36), (W - 72, H * 0.5 + 8)]
        p.shape(l_end, hex_rgb(WOOD_MID), stroke_w=sw * 0.95, wobble=1.8)
        p.shape(r_end, hex_rgb(WOOD_MID), stroke_w=sw * 0.95, wobble=1.8)
        # Main rounded wood plaque
        p.shape(rounded_rect_pts(108, 22, W - 108, H - 26, 46), hex_rgb(WOOD_LIGHT), stroke_w=sw * 1.1, wobble=2.0, shade=0.22, light=0.20, grain=0.05)
        # Top highlight rim & subtle wood grain streaks
        p.crayon_stroke([(164, 52), (W - 164, 52)], width=8.0, color=(255, 244, 222), alpha=165, closed=False)
        for gx in (156, W - 156):
            p.shape(ellipse_pts(gx, H * 0.5, 16, 16, 14), (255, 228, 142), stroke_w=5.5, gloss=True)
    else:
        # Glossy Watercolor Pastel Pill Button (Mint or Pink)!
        base = (206, 234, 222) if "mint" in uid else (249, 198, 216)
        r = (H - 48) * 0.48
        # Soft 3D squishy bottom edge
        p.shape(rounded_rect_pts(20, 30, W - 20, H - 14, r), darken(base, 0.16), stroke_w=sw * 1.05, wobble=1.6)
        p.shape(rounded_rect_pts(20, 18, W - 20, H - 28, r), base, stroke_w=sw * 1.1, wobble=1.8, shade=0.16, light=0.22, grain=0.04)
        # Glossy milky top reflection pill!
        p.watercolor_fill(rounded_rect_pts(74, 42, W - 74, 88, 20), (255, 254, 250), alpha=155, grain_strength=0.0)
        p.sparkle(76, 76, 18, (255, 255, 255), outline=False)

    return p.img.resize((tw, th), Image.Resampling.LANCZOS)


# ==============================================================================
# DATA-DRIVEN JOB REGISTRY & PARALLEL WORKER EXECUTION
# ==============================================================================
def collect_all_jobs(only: str = "all", filter_id: str | None = None, keep_ai: bool = True) -> tuple[list[dict[str, Any]], list[str]]:
    """Reads live data/*.json catalogs and constructs the complete deterministic asset manifest."""
    jobs: list[dict[str, Any]] = []
    skipped_ai: list[str] = []

    def add(cat: str, item_id: str, rel_path: str, payload: Any) -> None:
        if only != "all" and cat != only:
            return
        if filter_id and item_id != filter_id:
            return
        norm = rel_path.replace("\\", "/")
        if keep_ai and norm in PROTECTED_AI_FILES:
            skipped_ai.append(norm)
            return
        jobs.append({"category": cat, "id": item_id, "rel_path": norm, "payload": payload})

    # 1. Bunnies (50 total - 3 AI = 47)
    bunnies_data = json.loads((DATA_DIR / "bunnies.json").read_text(encoding="utf-8"))
    for b in bunnies_data.get("breeds", []):
        add("bunnies", b["id"], f"bunnies/{b['id']}.png", b)

    # 2. Stations (3 master + 63 ingredient = 66 total - 4 AI = 62)
    stations_data = json.loads((DATA_DIR / "stations.json").read_text(encoding="utf-8"))
    all_stations = stations_data.get("master_stations", []) + stations_data.get("ingredient_stations", [])
    for st in all_stations:
        add("stations", st["id"], f"stations/{st['id']}.png", st)

    # 3. Rest Facilities (59 total - 4 AI = 55)
    rest_data = json.loads((DATA_DIR / "rest_stations.json").read_text(encoding="utf-8"))
    for rs in rest_data.get("rest_stations", []):
        rel = rs.get("art_path") or f"rest/{rs['id']}.png"
        add("rest", rs["id"], rel, rs)

    # 4. Candies (192 dishes inside stations.json!)
    seen_candies: set[str] = set()
    for st in all_stations:
        for c in st.get("candies", []):
            cid = c["id"]
            if cid not in seen_candies:
                seen_candies.add(cid)
                add("candies", cid, f"candies/{cid}.png", c)

    # 5. Floors (18 total - 1 AI floor_1.png = 17)
    for fl in stations_data.get("floors", []):
        fidx = int(fl["floor_index"])
        add("floors", f"floor_{fidx}", f"floors/floor_{fidx}.png", fl)

    # 6. Fish (60 total)
    fish_data = json.loads((DATA_DIR / "fish_aquarium.json").read_text(encoding="utf-8"))
    for fi in fish_data.get("fish", []):
        rel = fi.get("art_path") or f"fish/{fi['id']}.png"
        add("fish", fi["id"], rel, fi)

    # 7. Mini-Pets (32 total - 2 AI = 30)
    pets_data = json.loads((DATA_DIR / "pets_friends.json").read_text(encoding="utf-8"))
    for pt in pets_data.get("pets", []):
        rel = pt.get("art_path") or f"pets/{pt['id']}.png"
        add("pets", pt["id"], rel, pt)

    # 8. Wearable Costumes (48 total)
    costumes_data = json.loads((DATA_DIR / "costumes.json").read_text(encoding="utf-8"))
    slot_dir_map = {"hat": "hats", "outfit": "outfits", "hand": "hands", "face": "faces"}
    for cp in costumes_data.get("pieces", []):
        sdir = slot_dir_map.get(cp.get("slot", "hat"), "hats")
        rel = cp.get("art_path") or f"bunnies/{sdir}/{cp['id']}.png"
        add("costumes", cp["id"], rel, cp)

    # 9. Mini-Room Furniture (38 total - 1 AI arcade_candy_console = 37)
    furn_data = json.loads((DATA_DIR / "furniture.json").read_text(encoding="utf-8"))
    for fu in furn_data.get("items", []):
        fid = fu["id"]
        if keep_ai and f"furniture/{fid}.png" in PROTECTED_AI_FILES:
            if only in ("all", "furniture") and (not filter_id or filter_id == fid):
                skipped_ai.append(f"furniture/{fid}.png")
            continue
        slot = fu.get("slot", "fo")
        add("furniture", fid, f"furniture/{slot}/{fid}.png", fu)

    # 10. Collectibles (16 total: 8 standees + 8 badges)
    coll_data = json.loads((DATA_DIR / "collectibles.json").read_text(encoding="utf-8"))
    for ci in coll_data.get("items", []):
        kind_dir = "standees" if ci.get("kind") == "standee" else "badges"
        add("collectibles", ci["id"], f"collectibles/{kind_dir}/{ci['id']}.png", ci)

    # 11. Timed Events (8 total - 3 AI = 5)
    events_data = json.loads((DATA_DIR / "events.json").read_text(encoding="utf-8"))
    for ev in events_data.get("events", []):
        eid = ev["id"]
        ikey = ev.get("icon_key", f"event_{eid}")
        if keep_ai and (f"events/{eid}.png" in PROTECTED_AI_FILES or f"events/{ikey}.png" in PROTECTED_AI_FILES):
            if only in ("all", "events") and (not filter_id or filter_id == eid):
                skipped_ai.append(f"events/{ikey}.png" if f"events/{ikey}.png" in PROTECTED_AI_FILES else f"events/{eid}.png")
            continue
        add("events", eid, f"events/{eid}.png", ev)

    # 12. Kamio Scalloped Plaid Photo Frames (4 total)
    for pf in PHOTO_FRAME_SPECS:
        add("frames", pf[0], f"photo_frames/{pf[0]}.png", pf)

    # 13. Hand-Painted 9-Slice UI Skins (4 total)
    for ui in UI_SKIN_SPECS:
        add("ui", ui[0], f"ui/{ui[0]}.png", ui)

    return jobs, skipped_ai


def _execute_job(job: dict[str, Any]) -> tuple[str, str, bool, str]:
    cat = job["category"]
    rel = job["rel_path"]
    payload = job["payload"]
    out_path = ART_DIR / rel
    out_path.parent.mkdir(parents=True, exist_ok=True)
    try:
        if cat == "bunnies":
            im = render_bunny(payload)
        elif cat == "stations":
            im = render_station(payload)
        elif cat == "rest":
            im = render_rest_station(payload)
        elif cat == "candies":
            im = render_candy(payload)
        elif cat == "floors":
            im = render_floor(payload)
        elif cat == "fish":
            im = render_fish(payload)
        elif cat == "pets":
            im = render_pet(payload)
        elif cat == "costumes":
            im = render_costume(payload)
        elif cat == "furniture":
            im = render_furniture(payload)
        elif cat == "collectibles":
            im = render_collectible(payload)
        elif cat == "events":
            im = render_event(payload)
        elif cat == "frames":
            im = render_photo_frame(payload)
        elif cat == "ui":
            im = render_ui_skin(payload)
        else:
            return (cat, rel, False, f"Unknown category {cat}")
        im.save(out_path, "PNG", optimize=True)
        return (cat, rel, True, "")
    except Exception as exc:
        return (cat, rel, False, str(exc))


# ==============================================================================
# VISUAL QA CONTACT SHEET GENERATOR (36 Labeled Showcase Tiles Across ALL Cats!)
# ==============================================================================
def build_contact_sheet(out_path: Path) -> Path:
    out_path.parent.mkdir(parents=True, exist_ok=True)
    # 6 columns x 6 rows of 240x240 cells = 1440x1500 crisp showcase board!
    cols, rows = 6, 6
    cw, ch = 240, 240
    header_h = 60
    board = Image.new("RGB", (cols * cw, header_h + rows * ch), (247, 240, 229))
    draw = ImageDraw.Draw(board)

    # Cozy storybook banner header
    draw.rectangle([0, 0, cols * cw, header_h], fill=(220, 236, 229))
    draw.line([(0, header_h - 2), (cols * cw, header_h - 2)], fill=(109, 76, 61), width=3)
    draw.text(
        (20, 20),
        "Candy Bunny Tower — Kawaii Procedural Illustration Factory QA Contact Sheet (36 Samples Across All 13 Categories)",
        fill=(92, 61, 46),
    )

    samples: list[tuple[str, str]] = [
        # 4 Bunnies
        ("bunnies/caramel_pudding.png", "Bunny: caramel_pudding"),
        ("bunnies/starry_violet.png", "Bunny: starry_violet"),
        ("bunnies/matcha_mochi.png", "Bunny: matcha_mochi"),
        ("bunnies/sakura_empress.png", "Bunny: sakura_empress"),
        # 4 Stations
        ("stations/ing_strawberry.png", "Station: ing_strawberry"),
        ("stations/ing_honey.png", "Station: ing_honey"),
        ("stations/ing_matcha.png", "Station: ing_matcha"),
        ("stations/ing_watermelon.png", "Station: ing_watermelon"),
        # 4 Rest Facilities
        ("rest/rest_waffle_hammock.png", "Rest: waffle_hammock"),
        ("rest/rest_macaron_swing.png", "Rest: macaron_swing"),
        ("rest/rest_lollipop_carousel.png", "Rest: lollipop_carousel"),
        ("rest/rest_croissant_nest.png", "Rest: croissant_nest"),
        # 6 Candies (2 hard_candy, 2 gummy, 2 chocolate)
        ("candies/candy_strawberry_hard_candy.png", "Candy(Hard): strawberry"),
        ("candies/candy_starfruit_hard_candy.png", "Candy(Hard): starfruit"),
        ("candies/candy_peach_gummy.png", "Candy(Gummy): peach"),
        ("candies/candy_matcha_gummy.png", "Candy(Gummy): matcha"),
        ("candies/candy_cherry_chocolate.png", "Candy(Choco): cherry"),
        ("candies/candy_caramel_chocolate.png", "Candy(Choco): caramel"),
        # 4 Fish
        ("fish/fish_rose_koi.png", "Fish: rose_koi"),
        ("fish/fish_caramel_whale.png", "Fish: caramel_whale"),
        ("fish/fish_starlight_jelly.png", "Fish: starlight_jelly"),
        ("fish/fish_macaron_stingray.png", "Fish: macaron_stingray"),
        # 4 Pets
        ("pets/pet_cream_puppy.png", "Pet: cream_puppy"),
        ("pets/pet_sakura_fawn.png", "Pet: sakura_fawn"),
        ("pets/pet_starlight_fox.png", "Pet: starlight_fox"),
        ("pets/pet_aurora_unicorn.png", "Pet: aurora_unicorn"),
        # 4 Costumes (1 per slot)
        ("bunnies/hats/costume_star_hat.png", "Hat: star_hat"),
        ("bunnies/outfits/costume_berry_outfit.png", "Outfit: berry_outfit"),
        ("bunnies/hands/costume_sakura_hand.png", "Hand: sakura_hand"),
        ("bunnies/faces/costume_macaron_face.png", "Face: macaron_face"),
        # 2 Furniture + 2 Collectibles
        ("furniture/fo/fo_cinnamoroll_cloud_bed.png", "Furn(fo): cloud_bed"),
        ("furniture/de/de_starlight_snowglobe.png", "Furn(de): snowglobe"),
        ("collectibles/standees/standee_strawberry_princess.png", "Standee: strawberry"),
        ("collectibles/badges/badge_macaron_tower.png", "Badge: macaron_tower"),
        # 2 Floors (2F & 3F) + 1 Photo Frame + 1 UI Skin (wait: 4+4+4+6+4+4+4+2+2 = 34 -> let's fit Floor 2F, Floor 3F in last 2? Wait: 36 slots!)
        # Wait: 4+4+4+6+4+4+4+2+2 = 34 -> let's place Floor 2F & 3F, Photo Frame & UI Skin by keeping 4 candies?
        # No, let's expand to 7 rows (42 slots, clean!) OR 6x6 with 36 exact requested samples!
    ]
    # Let's check exact prompt list:
    # 4 bunnies + 4 stations + 4 rest + 6 candies + 4 fish + 4 pets + 4 costumes + 2 furniture + 2 collectibles + 2 floors + 1 photo frame + 1 UI skin = 38 items!
    # Plus let's add 2 events so we have 40 items in a crisp 8 cols x 5 rows = 1920x1260 showcase grid!
    samples.extend([
        ("events/star_sprite.png", "Event: star_sprite"),
        ("events/bunny_gift_box.png", "Event: bunny_gift_box"),
        ("floors/floor_2.png", "Floor 2F: Caramel Bakery"),
        ("floors/floor_3.png", "Floor 3F: Berry Orchard"),
        ("photo_frames/frame_plaid_pink.png", "Frame: plaid_pink"),
        ("ui/panel_cream_frame.png", "UI: panel_cream_frame"),
    ])

    cols, rows = 8, 5
    cw, ch = 240, 240
    board = Image.new("RGB", (cols * cw, header_h + rows * ch), (242, 234, 222))
    draw = ImageDraw.Draw(board)
    try:
        title_font = ImageFont.truetype(r"C:\Windows\Fonts\segoeuib.ttf", 22)
        label_font = ImageFont.truetype(r"C:\Windows\Fonts\segoeui.ttf", 13)
    except Exception:
        title_font = ImageFont.load_default()
        label_font = ImageFont.load_default()

    draw.rectangle([0, 0, cols * cw, header_h], fill=(220, 236, 229))
    draw.line([(0, header_h - 2), (cols * cw, header_h - 2)], fill=(109, 76, 61), width=3)
    draw.text(
        (20, 17),
        "Candy Bunny Tower - Kawaii Art Factory Visual QA Contact Sheet (40 Samples Across All 13 Categories)",
        fill=(92, 61, 46),
        font=title_font,
    )

    # Checkerboard matte background for alpha transparency verification (especially photo frame cutout!)
    for idx, (rel, label) in enumerate(samples[: cols * rows]):
        col_i = idx % cols
        row_i = idx // cols
        x0 = col_i * cw
        y0 = header_h + row_i * ch
        cell_bg = Image.new("RGBA", (cw, ch), (235, 226, 214, 255))
        cd = ImageDraw.Draw(cell_bg)
        # Subtle warm checkerboard behind transparent sprites
        for gy in range(24, ch, 16):
            for gx in range(0, cw, 16):
                if ((gx // 16) + (gy // 16)) % 2 == 0:
                    cd.rectangle([gx, gy, gx + 15, gy + 15], fill=(244, 237, 228, 255))

        fpath = ART_DIR / rel
        if fpath.exists():
            im = Image.open(fpath).convert("RGBA")
            im.thumbnail((cw - 14, ch - 34), Image.Resampling.LANCZOS)
            ox = (cw - im.width) // 2
            oy = 26 + (ch - 30 - im.height) // 2
            cell_bg.alpha_composite(im, (ox, oy))
        else:
            cd.text((16, ch // 2), "MISSING", fill=(180, 60, 60, 255))

        board.paste(cell_bg.convert("RGB"), (x0, y0))
        draw.rectangle([x0, y0, x0 + cw - 1, y0 + ch - 1], outline=(182, 152, 134), width=1)
        draw.rectangle([x0 + 1, y0 + 1, x0 + cw - 2, y0 + 24], fill=(255, 249, 238))
        draw.text((x0 + 6, y0 + 4), label[:30], fill=(92, 61, 46), font=label_font)

    board.save(out_path, "PNG", optimize=True)
    return out_path


# ==============================================================================
# CLI ENTRYPOINT
# ==============================================================================
def main() -> None:
    parser = argparse.ArgumentParser(description="Candy Bunny Tower — Kawaii Procedural Illustration Factory")
    parser.add_argument(
        "--only",
        default="all",
        choices=[
            "all", "bunnies", "stations", "rest", "candies", "floors", "fish",
            "pets", "costumes", "furniture", "collectibles", "events", "frames", "ui",
        ],
        help="Generate only one category or 'all'",
    )
    parser.add_argument("--id", dest="filter_id", default=None, help="Regenerate a single asset by exact ID")
    parser.add_argument("--keep-ai", action="store_true", default=True, help="Protect the 21 existing AI hero PNGs (default: True)")
    parser.add_argument("--force-overwrite-ai", action="store_true", default=False, help="Explicitly allow overwriting AI hero PNGs")
    parser.add_argument("--contact-sheet", action="store_true", default=True, help="Build Visual QA contact sheet after generation")
    parser.add_argument("--no-contact-sheet", dest="contact_sheet", action="store_false")
    parser.add_argument("--contact-sheet-path", default=str(CONTACT_SHEET_DEFAULT))
    parser.add_argument("--workers", type=int, default=max(1, min(8, (os.cpu_count() or 4))), help="Parallel worker processes")
    args = parser.parse_args()

    keep_ai = not args.force_overwrite_ai
    t0 = time.perf_counter()

    # Record pre-run hashes of protected AI files to prove 0 overwrites!
    protected_hashes_before: dict[str, str] = {}
    for rel in PROTECTED_AI_FILES:
        fp = ART_DIR / rel
        if fp.exists():
            protected_hashes_before[rel] = hashlib.sha256(fp.read_bytes()).hexdigest()

    jobs, skipped_ai = collect_all_jobs(only=args.only, filter_id=args.filter_id, keep_ai=keep_ai)
    print(f"[KawaiiArtFactory] Queued {len(jobs)} assets (protected AI skipped: {len(skipped_ai)}, workers={args.workers})")

    counts: dict[str, int] = {}
    errors: list[str] = []

    if len(jobs) <= 4 or args.workers <= 1:
        for job in jobs:
            cat, rel, ok, err = _execute_job(job)
            if ok:
                counts[cat] = counts.get(cat, 0) + 1
            else:
                errors.append(f"{rel}: {err}")
    else:
        with ProcessPoolExecutor(max_workers=args.workers) as pool:
            futs = [pool.submit(_execute_job, j) for j in jobs]
            done = 0
            for fut in as_completed(futs):
                cat, rel, ok, err = fut.result()
                done += 1
                if ok:
                    counts[cat] = counts.get(cat, 0) + 1
                else:
                    errors.append(f"{rel}: {err}")
                if done % 100 == 0 or done == len(jobs):
                    print(f"  progress: {done}/{len(jobs)} ({time.perf_counter() - t0:.1f}s)")

    # Verify ZERO protected AI files were modified!
    if keep_ai:
        tampered = []
        for rel, h_before in protected_hashes_before.items():
            fp = ART_DIR / rel
            if not fp.exists() or hashlib.sha256(fp.read_bytes()).hexdigest() != h_before:
                tampered.append(rel)
        if tampered:
            print(f"[ERROR] Protected AI files modified: {tampered}", file=sys.stderr)
            sys.exit(2)
        print(f"[SAFE] Verified all {len(protected_hashes_before)}/21 protected AI hero PNGs are 100% untouched (SHA-256 identical)!")

    if args.contact_sheet and args.filter_id is None:
        cs_path = build_contact_sheet(Path(args.contact_sheet_path))
        print(f"[QA] Saved contact sheet -> {cs_path}")

    elapsed = time.perf_counter() - t0
    print(f"\n=== GENERATION SUMMARY ({elapsed:.2f}s) ===")
    for k in sorted(counts):
        print(f"  {k:14s}: {counts[k]}")
    print(f"  TOTAL GENERATED: {sum(counts.values())}")
    if errors:
        print(f"  ERRORS ({len(errors)}):")
        for e in errors[:10]:
            print(f"    - {e}")
        sys.exit(1)

    # Full disk inventory across assets/art/
    folder_counts: dict[str, int] = {}
    total_disk = 0
    for png in sorted(ART_DIR.rglob("*.png")):
        rel = png.relative_to(ART_DIR).as_posix()
        top = rel.split("/")[0]
        folder_counts[top] = folder_counts.get(top, 0) + 1
        total_disk += 1
    print("\n=== ASSETS/ART DISK INVENTORY ===")
    for k in sorted(folder_counts):
        print(f"  assets/art/{k:14s}: {folder_counts[k]} PNGs")
    print(f"  GRAND TOTAL ON DISK      : {total_disk} PNGs")


if __name__ == "__main__":
    main()
