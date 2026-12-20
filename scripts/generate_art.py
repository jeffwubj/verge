#!/usr/bin/env python3
"""Deterministic generator for Verge's original, self-contained pixel-art pack.

Generates every sprite sheet, tile, prop, and skyline PNG referenced by the app
directly into Assets/images/ with exact pixel dimensions and frame layouts.

Colors stay neutral cool-slate so all 7 themes in Theme.swift tint cleanly while
looking polished and atmospheric in the default classic theme. Skyline bottoms
and structural backing match ParallaxBackground / PropPalette base RGBs so there
are zero visible seams.

Usage:
    python3 scripts/generate_art.py
    python3 scripts/generate_art.py --out Assets/images --preview /tmp/verge-art-preview
"""

from __future__ import annotations

import argparse
import math
import os
import random
from pathlib import Path
from typing import Callable, Iterable, Tuple

from PIL import Image

RGBA = Tuple[int, int, int, int]

# Base colors matched directly to SpriteKit backing nodes for seamless blending.
BG_SKYLINE_BASE = (134, 134, 150, 255)   # ParallaxBackground.backgroundBaseRGB (#868696)
MID_SKYLINE_BASE = (100, 106, 125, 255)  # ParallaxBackground.midgroundBaseRGB (#646A7D)
ROOF_SILHOUETTE = (77, 77, 89, 255)      # PropPalette.roofSilhouette (#4D4D59)
HALL_INTERIOR = (53, 53, 61, 255)        # PropPalette.hallInterior (#35353D)
BILLBOARD_FACE = (134, 134, 150, 255)    # PropPalette.billboardFace (#868696)

# Cohesive cool-slate architectural palette (neutral so themes tint gracefully).
class P:
    TRANS = (0, 0, 0, 0)
    VOID = (19, 21, 27, 255)
    DEEP = (30, 33, 41, 255)
    SHADOW = (44, 48, 58, 255)
    INK = (24, 26, 34, 255)
    DARK = (56, 61, 72, 255)
    MID_DARK = (74, 79, 92, 255)
    MID = (98, 104, 118, 255)
    MID_LIGHT = (126, 132, 146, 255)
    LIGHT = (156, 162, 174, 255)
    PALE = (188, 193, 202, 255)
    BRIGHT = (218, 222, 229, 255)
    WHITE = (240, 243, 247, 255)

    # Subtle architectural materials (still muted so themes keep harmony).
    BRICK_A = (118, 108, 112, 255)
    BRICK_B = (104, 96, 101, 255)
    BRICK_C = (129, 118, 121, 255)
    BRICK_DARK = (86, 80, 86, 255)
    MORTAR = (146, 148, 156, 255)

    GLASS_DEEP = (34, 40, 52, 255)
    GLASS_DARK = (48, 58, 72, 255)
    GLASS_MID = (74, 88, 104, 255)
    GLASS_LIGHT = (118, 136, 154, 255)
    GLASS_SHINE = (176, 192, 206, 255)
    GLASS_SHARD = (186, 208, 222, 220)
    GLASS_SHARD_HI = (232, 242, 248, 245)
    GLASS_LIT = (164, 168, 176, 255)
    GLASS_LIT_WARM = (198, 194, 180, 255)

    # Salaryman hero palette (distinct middle-aged office worker).
    SUIT = (34, 38, 48, 255)          # Charcoal-navy business suit jacket
    SUIT_HI = (68, 76, 94, 255)       # Lit shoulder/lapel edge
    SUIT_BACK = (24, 27, 35, 255)     # Rear arm/leg darker silhouette
    SLACKS = (42, 46, 56, 255)        # Business trousers
    SLACKS_BACK = (28, 31, 40, 255)
    SHIRT = (232, 236, 242, 255)      # Crisp white dress shirt
    SHIRT_SHADE = (182, 190, 202, 255)
    TANK = (242, 244, 248, 255)       # Ribbed white undershirt (背心)
    TANK_RIB = (206, 212, 222, 255)
    TIE = (204, 52, 56, 255)          # Iconic flying red necktie
    TIE_HI = (238, 92, 88, 255)
    SKIN = (232, 198, 174, 255)       # Warm middle-aged skin tone
    SKIN_SHADE = (196, 158, 134, 255)
    SKIN_HI = (246, 224, 206, 255)
    HAIR = (42, 38, 36, 255)          # Thinning/receding dark hair
    GLASSES = (232, 244, 252, 255)    # Bright glint glasses
    SHOE = (26, 22, 20, 255)          # Dark leather dress shoes
    SHOE_HI = (104, 92, 84, 255)      # Polished leather toe highlight
    BRIEF = (92, 60, 38, 255)         # Classic brown leather briefcase
    BRIEF_HI = (138, 96, 62, 255)
    BRIEF_DARK = (58, 36, 22, 255)
    BELT = (28, 24, 22, 255)
    BUCKLE = (212, 180, 96, 255)
    SWEAT = (168, 222, 252, 255)

    # Minimal subtle industrial accents (beacons, hazard tape, sparks, exhaust).
    WARN = (214, 174, 72, 255)
    WARN_DARK = (128, 98, 42, 255)
    RUST = (124, 86, 74, 255)
    RUST_DARK = (86, 60, 52, 255)
    EMBER = (226, 114, 62, 255)
    BEACON = (224, 84, 68, 255)
    WOOD_A = (132, 108, 88, 255)
    WOOD_B = (110, 88, 72, 255)
    WOOD_HI = (158, 134, 112, 255)


BAYER_4X4 = (
    (0, 8, 2, 10),
    (12, 4, 14, 6),
    (3, 11, 1, 9),
    (15, 7, 13, 5),
)


def lerp_color(a: RGBA, b: RGBA, t: float) -> RGBA:
    t = max(0.0, min(1.0, t))
    return (
        int(round(a[0] + (b[0] - a[0]) * t)),
        int(round(a[1] + (b[1] - a[1]) * t)),
        int(round(a[2] + (b[2] - a[2]) * t)),
        int(round(a[3] + (b[3] - a[3]) * t)),
    )


def shade(c: RGBA, delta: int) -> RGBA:
    return (
        max(0, min(255, c[0] + delta)),
        max(0, min(255, c[1] + delta)),
        max(0, min(255, c[2] + delta)),
        c[3],
    )


def with_alpha(c: RGBA, a: int) -> RGBA:
    return (c[0], c[1], c[2], max(0, min(255, a)))


def hash2d(x: int, y: int, seed: int = 0) -> int:
    n = (x * 374761393 + y * 668265263 + seed * 1442695041) & 0xFFFFFFFF
    n = ((n ^ (n >> 13)) * 1274126177) & 0xFFFFFFFF
    return n ^ (n >> 16)


class Canvas:
    """Pixel-exact RGBA buffer with top-left origin and Porter-Duff over blending."""

    def __init__(self, width: int, height: int, fill: RGBA = P.TRANS) -> None:
        self.width = width
        self.height = height
        self.img = Image.new("RGBA", (width, height), fill)
        self.px = self.img.load()

    def set(self, x: int, y: int, c: RGBA) -> None:
        if x < 0 or y < 0 or x >= self.width or y >= self.height or c[3] == 0:
            return
        if c[3] == 255:
            self.px[x, y] = c
            return
        dst = self.px[x, y]
        sa = c[3] / 255.0
        da = dst[3] / 255.0
        oa = sa + da * (1.0 - sa)
        if oa <= 0.0:
            return
        r = int(round((c[0] * sa + dst[0] * da * (1.0 - sa)) / oa))
        g = int(round((c[1] * sa + dst[1] * da * (1.0 - sa)) / oa))
        b = int(round((c[2] * sa + dst[2] * da * (1.0 - sa)) / oa))
        self.px[x, y] = (r, g, b, int(round(oa * 255.0)))

    def replace(self, x: int, y: int, c: RGBA) -> None:
        if 0 <= x < self.width and 0 <= y < self.height:
            self.px[x, y] = c

    def get(self, x: int, y: int) -> RGBA:
        if 0 <= x < self.width and 0 <= y < self.height:
            return self.px[x, y]
        return P.TRANS

    def rect(self, x: int, y: int, w: int, h: int, c: RGBA) -> None:
        for yy in range(y, y + h):
            for xx in range(x, x + w):
                self.set(xx, yy, c)

    def clear_rect(self, x: int, y: int, w: int, h: int) -> None:
        for yy in range(max(0, y), min(self.height, y + h)):
            for xx in range(max(0, x), min(self.width, x + w)):
                self.px[xx, yy] = P.TRANS

    def stroke_rect(self, x: int, y: int, w: int, h: int, c: RGBA) -> None:
        if w <= 0 or h <= 0:
            return
        self.hline(x, y, w, c)
        self.hline(x, y + h - 1, w, c)
        self.vline(x, y, h, c)
        self.vline(x + w - 1, y, h, c)

    def hline(self, x: int, y: int, length: int, c: RGBA) -> None:
        for i in range(length):
            self.set(x + i, y, c)

    def vline(self, x: int, y: int, length: int, c: RGBA) -> None:
        for i in range(length):
            self.set(x, y + i, c)

    def line(self, x0: float, y0: float, x1: float, y1: float, c: RGBA) -> None:
        ix0, iy0, ix1, iy1 = int(round(x0)), int(round(y0)), int(round(x1)), int(round(y1))
        dx = abs(ix1 - ix0)
        dy = -abs(iy1 - iy0)
        sx = 1 if ix0 < ix1 else -1
        sy = 1 if iy0 < iy1 else -1
        err = dx + dy
        while True:
            self.set(ix0, iy0, c)
            if ix0 == ix1 and iy0 == iy1:
                break
            e2 = 2 * err
            if e2 >= dy:
                err += dy
                ix0 += sx
            if e2 <= dx:
                err += dx
                iy0 += sy

    def capsule(self, x0: float, y0: float, x1: float, y1: float, radius: float, c: RGBA) -> None:
        min_x = int(math.floor(min(x0, x1) - radius - 1))
        max_x = int(math.ceil(max(x0, x1) + radius + 1))
        min_y = int(math.floor(min(y0, y1) - radius - 1))
        max_y = int(math.ceil(max(y0, y1) + radius + 1))
        vx, vy = x1 - x0, y1 - y0
        vv = vx * vx + vy * vy
        r2 = radius * radius
        for y in range(min_y, max_y + 1):
            for x in range(min_x, max_x + 1):
                px, py = x + 0.5, y + 0.5
                if vv <= 1e-6:
                    dx, dy = px - x0, py - y0
                else:
                    t = max(0.0, min(1.0, ((px - x0) * vx + (py - y0) * vy) / vv))
                    dx, dy = px - (x0 + t * vx), py - (y0 + t * vy)
                if dx * dx + dy * dy <= r2:
                    self.set(x, y, c)

    def circle(self, cx: float, cy: float, r: float, c: RGBA) -> None:
        min_x = int(math.floor(cx - r - 1))
        max_x = int(math.ceil(cx + r + 1))
        min_y = int(math.floor(cy - r - 1))
        max_y = int(math.ceil(cy + r + 1))
        r2 = r * r
        for y in range(min_y, max_y + 1):
            for x in range(min_x, max_x + 1):
                dx = (x + 0.5) - cx
                dy = (y + 0.5) - cy
                if dx * dx + dy * dy <= r2:
                    self.set(x, y, c)

    def dither_circle(self, cx: float, cy: float, r: float, c: RGBA, density: float = 1.0) -> None:
        min_x = int(math.floor(cx - r - 1))
        max_x = int(math.ceil(cx + r + 1))
        min_y = int(math.floor(cy - r - 1))
        max_y = int(math.ceil(cy + r + 1))
        r2 = r * r
        for y in range(min_y, max_y + 1):
            for x in range(min_x, max_x + 1):
                dx = (x + 0.5) - cx
                dy = (y + 0.5) - cy
                d2 = dx * dx + dy * dy
                if d2 <= r2:
                    falloff = 1.0 - (d2 / max(1e-6, r2))
                    thresh = BAYER_4X4[y & 3][x & 3] / 16.0
                    if falloff * density * 1.45 >= thresh:
                        self.set(x, y, c)

    def polygon(self, pts: Iterable[Tuple[float, float]], c: RGBA) -> None:
        pts_list = list(pts)
        if len(pts_list) < 3:
            return
        min_y = max(0, int(math.floor(min(p[1] for p in pts_list))))
        max_y = min(self.height - 1, int(math.ceil(max(p[1] for p in pts_list))))
        n = len(pts_list)
        for y in range(min_y, max_y + 1):
            sy = y + 0.5
            xs = []
            for i in range(n):
                x1, y1 = pts_list[i]
                x2, y2 = pts_list[(i + 1) % n]
                if (y1 <= sy < y2) or (y2 <= sy < y1):
                    t = (sy - y1) / (y2 - y1)
                    xs.append(x1 + t * (x2 - x1))
            xs.sort()
            for k in range(0, len(xs) - 1, 2):
                x_start = max(0, int(math.ceil(xs[k] - 0.5)))
                x_end = min(self.width - 1, int(math.floor(xs[k + 1] - 0.5)))
                for x in range(x_start, x_end + 1):
                    self.set(x, y, c)

    def add_grain(self, x: int, y: int, w: int, h: int, amount: int, seed: int) -> None:
        for yy in range(max(0, y), min(self.height, y + h)):
            for xx in range(max(0, x), min(self.width, x + w)):
                cur = self.px[xx, yy]
                if cur[3] == 0:
                    continue
                hv = (hash2d(xx, yy, seed) % (amount * 2 + 1)) - amount
                self.px[xx, yy] = shade(cur, hv)

    def vgrad(self, x: int, y: int, w: int, h: int, top: RGBA, bot: RGBA, dither: bool = False) -> None:
        for yy in range(h):
            t = yy / max(1, h - 1)
            for xx in range(w):
                if dither:
                    b = (BAYER_4X4[(y + yy) & 3][(x + xx) & 3] / 16.0 - 0.5) * 0.14
                    c = lerp_color(top, bot, t + b)
                else:
                    c = lerp_color(top, bot, t)
                self.set(x + xx, y + yy, c)

    def save(self, path: Path) -> None:
        path.parent.mkdir(parents=True, exist_ok=True)
        self.img.save(path, format="PNG", optimize=True)


# =============================================================================
# 1. SALARYMAN RUNNER SPRITE SHEETS (1140x30, 38 frames of 30x30 x 5 stages)
#    Original middle-aged office worker scrambling frantically (连滚带爬),
#    progressively losing briefcase -> dress shoes (barefoot!) -> suit jacket
#    -> dress shirt & tie (ribbed white undershirt 背心).
#    Indices: 0..15 run, 16..19 jump, 20..26 fall, 27..37 stumble (28 = slide!)
# =============================================================================

def _draw_salaryman_frame(c: Canvas, ox: int, frame: int, stage: int) -> None:
    has_briefcase = (stage == 0)
    has_shoes = (stage <= 1)
    has_jacket = (stage <= 2)
    has_shirt = (stage <= 3)

    def draw_leg(ax: float, ay: float, kx: float, ky: float, fx: float, fy: float,
                 is_front: bool) -> None:
        pants = P.SLACKS if is_front else P.SLACKS_BACK
        c.capsule(ox + ax, ay, ox + kx, ky, 1.55, pants)
        c.capsule(ox + kx, ky, ox + fx, min(27.8, fy), 1.25, pants)
        if is_front:
            c.line(ox + ax + 1.0, ay, ox + kx + 1.0, ky, P.SUIT_HI)
        if has_shoes:
            sc = P.SHOE if is_front else P.VOID
            c.capsule(ox + fx - 0.4, min(28.5, fy), ox + fx + 2.8, min(28.5, fy), 1.05, sc)
            if is_front:
                c.set(ox + int(round(fx + 1.6)), min(28, int(round(fy - 0.5))), P.SHOE_HI)
                c.set(ox + int(round(fx + 2.6)), min(28, int(round(fy - 0.2))), P.SHOE_HI)
        else:
            # Barefoot! Pale ankle + foot + subtle toe notch so it's unmistakably barefoot.
            skin_c = P.SKIN if is_front else P.SKIN_SHADE
            c.capsule(ox + fx - 0.3, min(28.5, fy), ox + fx + 2.2, min(28.5, fy), 0.9, skin_c)
            c.set(ox + int(round(fx)), min(27, int(round(fy - 1.0))), skin_c)
            if is_front:
                c.set(ox + int(round(fx + 2.2)), min(28, int(round(fy))), P.SKIN_HI)

    def draw_arm(sx: float, sy: float, ex: float, ey: float, hx: float, hy: float,
                 is_front: bool, carry_briefcase: bool = False) -> None:
        if has_jacket:
            sleeve = P.SUIT if is_front else P.SUIT_BACK
            cuff = P.SHIRT if is_front else P.SHIRT_SHADE
        elif has_shirt:
            sleeve = P.SHIRT if is_front else P.SHIRT_SHADE
            cuff = P.SHIRT_SHADE
        else:
            # Bare arms in white undershirt (背心)!
            sleeve = P.SKIN if is_front else P.SKIN_SHADE
            cuff = None

        c.capsule(ox + sx, sy, ox + ex, ey, 1.2, sleeve)
        c.capsule(ox + ex, ey, ox + hx, hy, 1.0, sleeve)
        if cuff is not None:
            c.set(ox + int(round(hx * 0.78 + ex * 0.22)), int(round(hy * 0.78 + ey * 0.22)), cuff)
        # Bare hand.
        c.circle(ox + hx, hy, 0.95, P.SKIN if is_front else P.SKIN_SHADE)

        if carry_briefcase:
            # Classic brown leather briefcase swinging from his fist, clamped inside this 30x30 cell.
            bx = max(ox + 1, min(ox + 21, int(round(ox + hx - 3.0))))
            by = max(1, min(23, int(round(hy + 1.5))))
            # Handle.
            c.hline(bx + 2, by - 1, 4, P.BRIEF_DARK)
            c.rect(bx, by, 8, 6, P.BRIEF_DARK)
            c.rect(bx + 1, by + 1, 6, 4, P.BRIEF)
            c.hline(bx + 1, by + 1, 6, P.BRIEF_HI)
            c.set(bx + 2, by + 2, P.BUCKLE)
            c.set(bx + 5, by + 2, P.BUCKLE)

    def draw_tie(nx: float, ny: float, wave: float, lift: float, loose: bool = False) -> None:
        if not has_shirt:
            return
        # Iconic red necktie whipping backward frantically!
        length = 9.0 if loose else 7.5
        steps = 8
        pts = []
        for i in range(steps):
            t = i / (steps - 1)
            tx = nx - t * length + (0.8 if not loose else 0.0)
            ty = ny + math.sin(wave - t * 3.4) * (0.6 + t * 1.1) - t * lift + t * (1.2 if not loose else 0.2)
            pts.append((ox + tx, ty))
        for i in range(len(pts) - 1):
            col = P.TIE_HI if i == len(pts) - 2 else P.TIE
            thick = 0.75 if i < 4 else 1.05
            c.capsule(pts[i][0], pts[i][1], pts[i + 1][0], pts[i + 1][1], thick, col)

    def draw_torso(hx: float, hy: float, sx: float, sy: float, tie_wave: float,
                   tie_lift: float, frame_idx: int) -> None:
        # Slightly stocky middle-aged belly curve so silhouette screams salaryman!
        dx, dy = sx - hx, sy - hy
        nx, ny = -dy, dx
        ln = max(1e-4, math.hypot(nx, ny))
        nx, ny = nx / ln, ny / ln

        if has_jacket:
            body_col = P.SUIT
        elif has_shirt:
            body_col = P.SHIRT
        else:
            body_col = P.TANK

        poly = [
            (ox + sx + nx * 2.3, sy + ny * 2.3),
            (ox + sx - nx * 2.1, sy - ny * 2.1),
            (ox + hx - nx * 1.9, hy - ny * 1.9),
            (ox + hx + nx * 2.6, hy + ny * 2.6),  # subtle middle-aged dad-bod curve!
        ]
        c.polygon(poly, body_col)
        # Round belly bump facing forward.
        mid_x = (hx * 0.68 + sx * 0.32) + 1.8
        mid_y = (hy * 0.68 + sy * 0.32)
        c.circle(ox + mid_x, mid_y, 2.0, body_col)

        if has_jacket:
            # Open suit lapels + white shirt triangle + flying red tie + flapping coat tail!
            c.line(ox + sx + 1.6, sy, ox + hx + 1.4, hy, P.SHIRT)
            c.line(ox + sx + 2.2, sy + 0.5, ox + hx + 2.0, hy - 0.5, P.SHIRT)
            c.line(ox + sx - 1.5, sy, ox + hx - 1.6, hy + 0.4, P.SUIT_HI)
            # Flapping suit coattail behind hip.
            flap = math.sin(frame_idx * 0.9) * 1.1
            c.polygon([
                (ox + hx - 1.5, hy - 1.0),
                (ox + hx + 0.5, hy + 0.5),
                (ox + hx - 4.8, hy + 2.2 + flap),
            ], P.SUIT_BACK)
            c.hline(ox + int(round(hx - 1.5)), int(round(hy + 1.0)), 4, P.BELT)
            c.set(ox + int(round(hx + 2.0)), int(round(hy + 1.0)), P.BUCKLE)
            draw_tie(sx + 1.4, sy + 0.4, tie_wave, tie_lift, loose=False)
        elif has_shirt:
            # Rumpled white dress shirt with belt & flying loose tie.
            c.line(ox + sx - 1.2, sy, ox + hx - 1.2, hy, P.SHIRT_SHADE)
            c.line(ox + hx - 1.6, hy + 1.0, ox + hx + 2.6, hy + 1.0, P.BELT)
            c.set(ox + int(round(hx + 2.0)), int(round(hy + 1.0)), P.BUCKLE)
            draw_tie(sx + 1.2, sy + 0.2, tie_wave, tie_lift, loose=True)
            # Untucked shirt hem fluttering behind!
            flap = math.sin(frame_idx * 1.1) * 1.2
            c.line(ox + hx - 1.5, hy + 0.4, ox + hx - 4.6, hy + 1.5 + flap, P.SHIRT)
        else:
            # Sleeveless white ribbed undershirt (背心) showing bare shoulders & belt!
            c.line(ox + sx + 1.0, sy, ox + hx + 1.5, hy, P.TANK_RIB)
            c.line(ox + sx - 0.8, sy + 0.4, ox + hx - 0.6, hy, P.TANK_RIB)
            c.circle(ox + sx + 0.2, sy + 0.6, 1.3, P.SKIN)  # bare shoulder cap
            c.hline(ox + int(round(hx - 1.8)), int(round(hy + 1.0)), 5, P.BELT)
            c.set(ox + int(round(hx + 2.2)), int(round(hy + 1.0)), P.BUCKLE)

    def draw_head(hx: float, hy: float, panicked: bool = False) -> None:
        # Middle-aged salaryman head: warm skin, receding hairline, dark side hair, glinting glasses!
        c.circle(ox + hx, hy, 2.85, P.SKIN)
        c.set(ox + int(round(hx + 2.5)), int(round(hy + 0.2)), P.SKIN_HI)  # nose
        # Subtle chin shade.
        c.set(ox + int(round(hx + 1.2)), int(round(hy + 2.2)), P.SKIN_SHADE)
        # Hair on back/side (receding forehead = classic middle-aged look!).
        c.capsule(ox + hx - 2.6, hy - 0.6, ox + hx - 0.6, hy - 2.4, 1.05, P.HAIR)
        c.set(ox + int(round(hx - 2.2)), int(round(hy + 0.6)), P.HAIR)
        c.set(ox + int(round(hx + 0.2)), int(round(hy - 2.5)), P.SKIN_HI)  # slight receding shine!
        if stage >= 3:
            # Messy hair strands flying back at high desperation stages.
            c.line(ox + hx - 2.6, hy - 1.4, ox + hx - 4.4, hy - 2.6, P.HAIR)
        # Iconic glinting spectacles!
        c.rect(ox + int(round(hx + 0.4)), int(round(hy - 1.0)), 2, 2, P.GLASSES)
        c.set(ox + int(round(hx - 0.3)), int(round(hy - 0.7)), P.VOID)
        # Small open panicked mouth when tumbling/falling/high-stage.
        if panicked or stage >= 2:
            c.set(ox + int(round(hx + 1.8)), int(round(hy + 1.3)), P.VOID)
        # Flying sweat drop on desperate stages!
        if stage >= 2 and (frame % 4 in (0, 1)):
            c.set(ox + int(round(hx - 3.6)), int(round(hy - 2.2)), P.SWEAT)

    # ---- Slide crouch (frame 28): chaotic frantic low scramble slide ----
    if frame == 28:
        draw_arm(9.0, 19.6, 5.4, 24.0, 4.0, 28.0, is_front=False, carry_briefcase=False)
        draw_leg(11.0, 23.6, 7.0, 26.2, 12.2, 28.4, is_front=False)
        draw_torso(11.6, 23.4, 8.8, 19.0, tie_wave=0.6, tie_lift=3.8, frame_idx=frame)
        draw_leg(12.2, 23.8, 18.4, 25.4, 23.4, 28.0, is_front=True)
        draw_arm(9.8, 19.4, 14.4, 21.0, 17.6, 19.6, is_front=True, carry_briefcase=has_briefcase)
        draw_head(9.5, 15.6, panicked=True)
        return

    # ---- Run cycle (0..15): frantic hunched-forward scramble ----
    if frame <= 15:
        phase = (frame / 16.0) * math.pi * 2.0
        bob = math.cos(phase * 2.0) * 1.25
        hip_x = 13.5
        hip_y = 16.8 + bob
        sh_x = 17.2 + math.sin(phase * 2.0) * 0.55  # frantic forward hunch!
        sh_y = 10.6 + bob
        hd_x = sh_x + 1.8
        hd_y = sh_y - 3.5

        def leg_pos(p: float) -> Tuple[float, float, float, float]:
            s = math.sin(p)
            c_p = math.cos(p)
            if s >= 0:
                lift = max(0.0, c_p)
                fx = hip_x + s * 6.5 + (1.0 - lift) * 0.8
                fy = 28.5 - lift * 6.0 - (s ** 2) * 1.2
                kx = hip_x + s * 4.5 + lift * 2.8 + 1.2
                ky = hip_y + 4.2 - lift * 2.4 - s * 0.6
            else:
                tuck = max(0.0, -c_p)
                fx = hip_x + s * 6.2 - tuck * 2.0
                fy = 28.5 - tuck * 7.4
                kx = hip_x + s * 3.5 + (1.0 - tuck) * 0.5
                ky = hip_y + 4.8 - tuck * 0.6
            return kx, ky, fx, min(28.5, fy)

        def arm_pos(p: float, holding_case: bool) -> Tuple[float, float, float, float]:
            s = math.sin(p)
            if holding_case:
                # Heavier trailing swing holding the briefcase!
                ex = sh_x + s * 2.4 - 1.2
                ey = sh_y + 5.0
                hx = ex + s * 1.8 + 1.2
                hy = ey + 2.8 - abs(s) * 0.6
                return ex, ey, hx, hy
            ex = sh_x + s * 4.2 - 1.0
            ey = sh_y + 3.8 - abs(s) * 1.2
            hx = ex + s * 3.6 + 2.8
            hy = ey - (2.8 if s > 0 else 0.0)
            return ex, ey, hx, hy

        bkx, bky, bfx, bfy = leg_pos(phase + math.pi)
        fkx, fky, ffx, ffy = leg_pos(phase)
        bex, bey, bhx, bhy = arm_pos(phase, holding_case=False)
        fex, fey, fhx, fhy = arm_pos(phase + math.pi, holding_case=has_briefcase)

        draw_arm(sh_x, sh_y + 0.4, bex, bey, bhx, bhy, is_front=False)
        draw_leg(hip_x, hip_y, bkx, bky, bfx, bfy, is_front=False)
        draw_torso(hip_x, hip_y, sh_x, sh_y, tie_wave=phase * 1.7, tie_lift=1.8 + abs(math.sin(phase)) * 1.4, frame_idx=frame)
        draw_leg(hip_x, hip_y, fkx, fky, ffx, ffy, is_front=True)
        draw_arm(sh_x + 0.3, sh_y + 0.5, fex, fey, fhx, fhy, is_front=True, carry_briefcase=has_briefcase)
        draw_head(hd_x, hd_y)
        return

    # ---- Jump launch / ascent (16..19): desperate lunge ----
    if frame <= 19:
        t = (frame - 16) / 3.0
        hip_x = 13.8
        hip_y = 16.8 - t * 2.0
        sh_x = 16.8 + t * 0.6
        sh_y = 10.0 - t * 2.0
        hd_x = sh_x + 1.6
        hd_y = sh_y - 3.6

        draw_arm(sh_x, sh_y, sh_x - 4.8, sh_y + 2.8, sh_x - 7.0, sh_y + 5.2, is_front=False)
        draw_leg(hip_x, hip_y, hip_x - 3.2, hip_y + 4.8, hip_x - 6.0, hip_y + 9.8 - t * 1.2, is_front=False)
        draw_torso(hip_x, hip_y, sh_x, sh_y, tie_wave=0.8 + t * 2.4, tie_lift=-1.2, frame_idx=frame)
        draw_leg(hip_x, hip_y, hip_x + 5.5, hip_y + 2.0 - t * 0.8, hip_x + 4.0, hip_y + 7.6 - t * 1.2, is_front=True)
        draw_arm(sh_x + 0.4, sh_y, sh_x + 4.6, sh_y - 0.6 - t * 2.0, sh_x + 6.4, sh_y - 3.8 - t * 1.2, is_front=True, carry_briefcase=has_briefcase)
        draw_head(hd_x, hd_y, panicked=True)
        return

    # ---- Airborne / Fall (20..26): panicked windmill arms! ----
    if frame <= 26:
        t = (frame - 20) / 6.0
        wave = t * math.pi * 2.0
        hip_x = 14.0
        hip_y = 16.0 + math.sin(wave) * 0.7
        sh_x = 15.2 - t * 0.6
        sh_y = 9.4 + t * 0.5
        hd_x = sh_x + 1.5
        hd_y = sh_y - 3.6

        draw_arm(sh_x, sh_y, sh_x - 5.2, sh_y - 1.5 + math.sin(wave) * 1.6, sh_x - 8.2, sh_y - 4.0 - math.cos(wave) * 1.4, is_front=False)
        draw_leg(hip_x, hip_y, hip_x - 4.0, hip_y + 4.2, hip_x - 6.8 + math.sin(wave) * 1.5, hip_y + 8.6, is_front=False)
        draw_torso(hip_x, hip_y, sh_x, sh_y, tie_wave=wave * 2.0, tie_lift=5.2, frame_idx=frame)
        draw_leg(hip_x, hip_y, hip_x + 4.6, hip_y + 4.0, hip_x + 5.8 - math.sin(wave) * 1.2, hip_y + 9.2, is_front=True)
        draw_arm(sh_x + 0.4, sh_y, sh_x + 4.6, sh_y - 1.5 - math.sin(wave) * 1.2, sh_x + 7.2, sh_y - 4.2 + math.sin(wave) * 1.2, is_front=True, carry_briefcase=has_briefcase)
        draw_head(hd_x, hd_y, panicked=True)
        return

    # ---- Stumble / Scramble (27, 29..37): true 连滚带爬! ----
    st = (frame - 27) / 10.0
    lean = math.sin(st * math.pi) * 4.4
    dip = math.sin(st * math.pi) * 4.6
    hip_x = 13.0
    hip_y = 17.4 + dip
    sh_x = 16.4 + lean
    sh_y = 11.4 + dip * 1.2
    hd_x = sh_x + 1.8
    hd_y = sh_y - 3.3

    draw_arm(sh_x, sh_y, sh_x - 3.8, sh_y + 3.2, sh_x - 6.5, min(28.0, sh_y + 5.2), is_front=False)
    draw_leg(hip_x, hip_y, hip_x - 3.5, hip_y + 5.0, hip_x - 6.2 + st * 2.5, 28.5, is_front=False)
    draw_torso(hip_x, hip_y, sh_x, sh_y, tie_wave=st * 9.0, tie_lift=1.8, frame_idx=frame)
    draw_leg(hip_x, hip_y, hip_x + 4.8 + lean * 0.4, hip_y + 4.2, hip_x + 6.4 + lean * 0.5, 28.5, is_front=True)
    draw_arm(sh_x + 0.4, sh_y, sh_x + 4.6, sh_y + 3.4, sh_x + 6.5, min(28.2, sh_y + 6.4), is_front=True, carry_briefcase=has_briefcase)
    draw_head(hd_x, hd_y, panicked=True)


def make_player_stage(stage: int) -> Canvas:
    c = Canvas(1140, 30)
    for f in range(38):
        _draw_salaryman_frame(c, f * 30, f, stage)
    return c


def make_player() -> Canvas:
    return make_player_stage(0)


# Shed item props spawned tumbling through the air when the salaryman drops them!
def make_shed_briefcase() -> Canvas:
    c = Canvas(12, 10)
    c.hline(4, 1, 4, P.BRIEF_DARK)
    c.vline(3, 1, 2, P.BRIEF_DARK)
    c.vline(8, 1, 2, P.BRIEF_DARK)
    c.rect(1, 3, 10, 7, P.BRIEF_DARK)
    c.rect(2, 4, 8, 5, P.BRIEF)
    c.hline(2, 4, 8, P.BRIEF_HI)
    c.set(3, 5, P.BUCKLE)
    c.set(8, 5, P.BUCKLE)
    return c


def make_shed_paper() -> Canvas:
    c = Canvas(8, 6)
    c.polygon([(1, 1), (7, 0), (6, 5), (0, 4)], P.WHITE)
    c.hline(2, 2, 4, P.MID_LIGHT)
    c.hline(1, 3, 4, P.MID_LIGHT)
    return c


def make_shed_shoe() -> Canvas:
    c = Canvas(8, 5)
    c.polygon([(1, 1), (4, 1), (7, 3), (7, 4), (0, 4), (0, 2)], P.SHOE)
    c.hline(2, 2, 3, P.SHOE_HI)
    c.hline(0, 4, 8, P.VOID)
    return c


def make_shed_jacket() -> Canvas:
    c = Canvas(14, 12)
    c.polygon([(2, 2), (5, 0), (9, 0), (12, 2), (13, 8), (10, 11), (4, 11), (1, 8)], P.SUIT)
    c.polygon([(5, 1), (9, 1), (7, 6)], P.SHIRT_SHADE)
    c.line(2, 2, 5, 0, P.SUIT_HI)
    c.line(9, 0, 12, 2, P.SUIT_HI)
    return c


def make_shed_shirt() -> Canvas:
    c = Canvas(14, 12)
    c.polygon([(2, 2), (5, 0), (9, 0), (12, 2), (13, 7), (9, 11), (5, 11), (1, 7)], P.SHIRT)
    c.line(2, 2, 5, 0, P.WHITE)
    c.line(6, 2, 7, 10, P.TIE)
    c.line(7, 2, 8, 9, P.TIE_HI)
    return c


# =============================================================================
# 2. OBSTACLES, DOORS, DOVE, GLASS, SMOKE, BOMB, WALKER, GIBS
# =============================================================================

def make_obstacles() -> Canvas:
    c = Canvas(72, 18)
    # 0: Office desk (办公桌) with monitor, stacked folders & keyboard.
    ox = 0
    # Steel legs.
    c.rect(ox + 1, 10, 2, 8, P.DARK)
    c.rect(ox + 15, 10, 2, 8, P.DARK)
    # Side drawer pedestal.
    c.rect(ox + 11, 10, 5, 7, P.MID_DARK)
    c.hline(ox + 12, 12, 3, P.PALE)
    c.hline(ox + 12, 15, 3, P.PALE)
    # Desktop slab.
    c.rect(ox + 0, 8, 18, 2, P.WOOD_A)
    c.hline(ox + 0, 8, 18, P.WOOD_HI)
    c.hline(ox + 0, 10, 18, P.VOID)
    # Monitor on desk.
    c.rect(ox + 2, 2, 7, 5, P.DEEP)
    c.rect(ox + 3, 3, 5, 3, P.GLASS_LIGHT)
    c.line(ox + 3, 5, ox + 6, 3, P.WHITE)
    c.rect(ox + 5, 7, 2, 1, P.DARK)
    # Stacked white paper folders + coffee mug.
    c.rect(ox + 11, 6, 5, 2, P.WHITE)
    c.hline(ox + 11, 7, 5, P.MID_LIGHT)
    c.rect(ox + 14, 4, 2, 2, P.WARN)

    # 1: Office computer & tower (电脑) on stand with glowing spreadsheet screen.
    ox = 18
    # Small low cart/stand.
    c.rect(ox + 1, 13, 16, 2, P.MID_DARK)
    c.hline(ox + 1, 13, 16, P.LIGHT)
    c.rect(ox + 2, 15, 2, 3, P.DEEP)
    c.rect(ox + 14, 15, 2, 3, P.DEEP)
    # PC Tower.
    c.rect(ox + 12, 4, 5, 9, P.DEEP)
    c.rect(ox + 13, 5, 3, 7, P.DARK)
    c.hline(ox + 13, 6, 3, P.MID_LIGHT)
    c.set(ox + 15, 10, P.GLASS_SHINE)
    c.set(ox + 15, 11, P.WARN)
    # Monitor screen glowing with faint UI bars.
    c.rect(ox + 1, 3, 10, 8, P.DEEP)
    c.rect(ox + 2, 4, 8, 6, P.GLASS_MID)
    c.hline(ox + 3, 5, 5, P.WHITE)
    c.hline(ox + 3, 7, 6, P.GLASS_SHINE)
    c.hline(ox + 3, 8, 3, P.GLASS_LIGHT)
    c.rect(ox + 5, 11, 2, 2, P.SHADOW)
    c.hline(ox + 3, 12, 6, P.MID_LIGHT)

    # 2: Rolling whiteboard (白板) with red trend graph & sticky note.
    ox = 36
    # Wheeled aluminum legs.
    c.vline(ox + 2, 12, 5, P.MID_LIGHT)
    c.vline(ox + 15, 12, 5, P.MID_LIGHT)
    c.rect(ox + 1, 16, 3, 2, P.VOID)
    c.rect(ox + 14, 16, 3, 2, P.VOID)
    # Aluminum frame + bright whiteboard panel.
    c.rect(ox + 1, 1, 16, 12, P.MID_DARK)
    c.rect(ox + 2, 2, 14, 9, P.WHITE)
    c.hline(ox + 1, 1, 16, P.PALE)
    # Drawn red line chart & bars!
    c.line(ox + 3, 9, ox + 6, 6, P.TIE)
    c.line(ox + 6, 6, ox + 9, 7, P.TIE)
    c.line(ox + 9, 7, ox + 12, 3, P.TIE_HI)
    c.hline(ox + 3, 4, 4, P.MID_LIGHT)
    c.rect(ox + 12, 7, 3, 3, P.WARN)  # yellow sticky note
    # Marker tray.
    c.hline(ox + 1, 12, 16, P.LIGHT)
    c.hline(ox + 5, 11, 3, P.TIE)
    c.hline(ox + 9, 11, 3, P.GLASS_DARK)

    # 3: Office swivel chair (办公椅) facing left/right.
    ox = 54
    # Caster base.
    c.rect(ox + 5, 15, 8, 2, P.DEEP)
    c.set(ox + 4, 17, P.VOID)
    c.set(ox + 9, 17, P.VOID)
    c.set(ox + 13, 17, P.VOID)
    c.vline(ox + 8, 11, 5, P.MID_LIGHT)
    c.vline(ox + 9, 11, 5, P.SHADOW)
    # Seat cushion & armrests.
    c.rect(ox + 4, 9, 10, 3, P.DEEP)
    c.hline(ox + 4, 9, 10, P.SUIT_HI)
    c.vline(ox + 12, 6, 4, P.MID_LIGHT)
    c.hline(ox + 10, 6, 4, P.DARK)
    # Tall ergonomic backrest.
    c.rect(ox + 3, 2, 3, 9, P.DEEP)
    c.vline(ox + 4, 3, 7, P.SUIT_HI)
    c.vline(ox + 3, 2, 8, P.MID_LIGHT)
    return c


def make_obstacles2() -> Canvas:
    c = Canvas(36, 18)
    # 0: Metal filing cabinet (文件柜) with overflowing folders.
    c.rect(ox := 2, 3, 14, 15, P.MID_DARK)
    c.hline(ox, 3, 14, P.BRIGHT)
    c.stroke_rect(ox, 3, 14, 15, P.VOID)
    for dy in (5, 9, 13):
        c.rect(ox + 2, dy, 10, 3, P.MID)
        c.hline(ox + 2, dy, 10, P.LIGHT)
        c.hline(ox + 5, dy + 1, 4, P.WHITE)  # handle + label
    # Folder tabs sticking out top!
    c.rect(ox + 3, 1, 4, 2, P.WHITE)
    c.rect(ox + 8, 1, 4, 2, P.WARN)

    # 1: Office water cooler (饮水机) with translucent blue jug.
    ox = 18
    # White dispenser body.
    c.rect(ox + 5, 7, 8, 11, P.BRIGHT)
    c.vline(ox + 5, 7, 11, P.WHITE)
    c.vline(ox + 12, 7, 11, P.MID_LIGHT)
    c.stroke_rect(ox + 5, 7, 8, 11, P.DARK)
    # Tap recess & red/blue spigots.
    c.rect(ox + 6, 9, 6, 3, P.DEEP)
    c.set(ox + 7, 10, P.TIE)
    c.set(ox + 10, 10, P.GLASS_SHINE)
    # Translucent 5-gallon water jug!
    c.rect(ox + 5, 1, 8, 6, P.GLASS_LIGHT)
    c.rect(ox + 6, 2, 6, 4, (148, 204, 232, 235))
    c.vline(ox + 6, 2, 4, P.WHITE)
    c.hline(ox + 6, 1, 6, P.GLASS_SHINE)
    c.hline(ox + 7, 6, 4, P.DARK)
    return c


def make_dove() -> Canvas:
    c = Canvas(40, 10)
    # 0: wings high
    c.capsule(3.5, 5.8, 7.2, 5.8, 1.1, P.WHITE)
    c.set(8, 5, P.BRIGHT)
    c.set(9, 5, P.DARK)
    c.line(4, 5, 2, 1, P.WHITE)
    c.line(5, 5, 4, 1, P.PALE)
    c.line(6, 5, 7, 2, P.LIGHT)
    # 1: wings mid
    ox = 10
    c.capsule(ox + 3.5, 5.5, ox + 7.2, 5.5, 1.1, P.WHITE)
    c.set(ox + 8, 5, P.BRIGHT)
    c.set(ox + 9, 5, P.DARK)
    c.line(ox + 4, 5, ox + 1, 4, P.PALE)
    c.line(ox + 5, 5, ox + 2, 6, P.LIGHT)
    # 2: wings low
    ox = 20
    c.capsule(ox + 3.5, 4.8, ox + 7.2, 4.8, 1.1, P.WHITE)
    c.set(ox + 8, 4, P.BRIGHT)
    c.set(ox + 9, 4, P.DARK)
    c.line(ox + 4, 5, ox + 2, 8, P.PALE)
    c.line(ox + 6, 5, ox + 5, 9, P.LIGHT)
    # 3: perched
    ox = 30
    c.capsule(ox + 3.0, 6.2, ox + 6.5, 6.2, 1.35, P.WHITE)
    c.line(ox + 1, 4, ox + 3, 6, P.PALE)
    c.circle(ox + 7.2, 4.8, 1.25, P.WHITE)
    c.set(ox + 8, 4, P.BRIGHT)
    c.set(ox + 9, 5, P.DARK)
    c.set(ox + 4, 8, P.SHADOW)
    c.set(ox + 6, 8, P.SHADOW)
    c.set(ox + 4, 9, P.SHADOW)
    c.set(ox + 6, 9, P.SHADOW)
    return c


def make_doors() -> Canvas:
    c = Canvas(60, 24)
    for i in range(4):
        ox = i * 15
        # Recessed architectural steel doorway frame.
        c.rect(ox + 0, 0, 15, 24, P.SHADOW)
        c.rect(ox + 1, 1, 13, 23, P.DARK)
        c.hline(ox + 1, 1, 13, P.MID_LIGHT)
        c.vline(ox + 1, 1, 23, P.MID)
        c.rect(ox + 2, 2, 11, 22, P.MID_DARK if i != 2 else P.DARK)
        # Kickplate at floor.
        c.rect(ox + 2, 21, 11, 3, P.SHADOW)
        if i == 0:
            # Transom glass + solid paneled door.
            c.rect(ox + 3, 3, 9, 4, P.GLASS_MID)
            c.line(ox + 4, 6, ox + 7, 3, P.GLASS_SHINE)
            c.stroke_rect(ox + 4, 9, 7, 10, P.SHADOW)
            c.set(ox + 10, 14, P.WARN)
        elif i == 1:
            # Double-leaf service door.
            c.vline(ox + 7, 2, 22, P.VOID)
            c.rect(ox + 4, 6, 2, 5, P.GLASS_DARK)
            c.rect(ox + 9, 6, 2, 5, P.GLASS_DARK)
            c.set(ox + 6, 13, P.PALE)
            c.set(ox + 8, 13, P.PALE)
        elif i == 2:
            # Half-glazed office door.
            c.rect(ox + 4, 4, 7, 9, P.GLASS_LIGHT)
            c.line(ox + 5, 11, ox + 9, 5, P.GLASS_SHINE)
            c.rect(ox + 4, 15, 7, 5, P.SHADOW)
            c.set(ox + 11, 14, P.WARN)
        else:
            # Emergency fire door with push bar & exit sign.
            c.rect(ox + 4, 0, 7, 2, P.BRIGHT)
            c.rect(ox + 4, 5, 7, 6, P.GLASS_DARK)
            c.hline(ox + 3, 13, 9, P.PALE)
            c.hline(ox + 3, 14, 9, P.SHADOW)
            c.set(ox + 10, 14, P.WARN)
    return c


def make_glass() -> Canvas:
    c = Canvas(384, 8)
    rng = random.Random(107)
    for i in range(48):
        ox = i * 8
        kind = i % 6
        if kind == 0:
            c.polygon([(ox + 1, 6), (ox + 6, 1), (ox + 4, 6)], P.GLASS_SHARD)
            c.line(ox + 1, 6, ox + 6, 1, P.GLASS_SHARD_HI)
        elif kind == 1:
            c.polygon([(ox + 1, 2), (ox + 6, 3), (ox + 5, 6), (ox + 2, 5)], P.GLASS_SHARD)
            c.line(ox + 1, 2, ox + 6, 3, P.GLASS_SHARD_HI)
        elif kind == 2:
            c.polygon([(ox + 2, 1), (ox + 5, 2), (ox + 4, 7)], P.GLASS_SHARD)
            c.set(ox + 3, 2, P.GLASS_SHARD_HI)
        elif kind == 3:
            c.line(ox + 0, 4, ox + 7, 3, P.GLASS_SHARD_HI)
            c.line(ox + 1, 5, ox + 6, 4, P.GLASS_SHARD)
        elif kind == 4:
            c.polygon([(ox + 1, 1), (ox + 4, 1), (ox + 6, 6), (ox + 2, 4)], P.GLASS_SHARD)
            c.set(ox + 2, 2, P.WHITE)
        else:
            for _ in range(3):
                c.set(ox + rng.randint(1, 6), rng.randint(1, 6), P.GLASS_SHARD_HI)
            c.set(ox + rng.randint(2, 5), rng.randint(2, 5), P.GLASS_SHARD)
    return c


def make_smoke() -> Canvas:
    c = Canvas(128, 32)
    for f in range(4):
        ox = f * 32
        r = 5.5 + f * 2.2
        dens = 1.05 - f * 0.16
        # Lower shadow lobe + mid cloud + sunlit crown.
        c.dither_circle(ox + 16, 20 - f * 1.1, r, with_alpha(P.MID_DARK, 185), dens)
        c.dither_circle(ox + 12, 17 - f * 1.3, r * 0.82, with_alpha(P.MID, 195), dens)
        c.dither_circle(ox + 20, 16 - f * 1.0, r * 0.78, with_alpha(P.MID, 180), dens)
        c.dither_circle(ox + 16, 13 - f * 1.4, r * 0.68, with_alpha(P.LIGHT, 170), dens * 0.92)
        c.dither_circle(ox + 15, 11 - f * 1.2, r * 0.42, with_alpha(P.BRIGHT, 145), dens * 0.85)
    return c


def make_bomb() -> Canvas:
    # 1x2 vertical grid of 40x40 (row 0 armed falling, row 1 impacted/spent).
    c = Canvas(40, 80)
    for spent in (False, True):
        oy = 40 if spent else 0
        body = P.DARK if spent else P.MID
        hi = P.MID if spent else P.BRIGHT
        # Aerodynamic tail fins.
        c.polygon([(12, oy + 4), (16, oy + 14), (10, oy + 12)], P.SHADOW)
        c.polygon([(28, oy + 4), (24, oy + 14), (30, oy + 12)], P.SHADOW)
        c.rect(19, oy + 2, 2, 9, P.DEEP)
        # Tapered hull.
        c.polygon([(14, oy + 9), (26, oy + 9), (28, oy + 24), (24, oy + 35), (16, oy + 35), (12, oy + 24)], body)
        c.polygon([(15, oy + 10), (19, oy + 10), (18, oy + 33), (15, oy + 24)], hi)
        c.polygon([(22, oy + 10), (26, oy + 10), (27, oy + 24), (23, oy + 33)], P.SHADOW)
        # Rib rings.
        c.hline(13, oy + 15, 14, P.DEEP)
        c.hline(13, oy + 24, 14, P.DEEP)
        if not spent:
            c.hline(14, oy + 19, 12, P.WARN)
            c.circle(20, oy + 28, 2.2, P.EMBER)
            c.set(20, oy + 28, P.WHITE)
        else:
            # Scorched crack marks.
            c.line(15, oy + 16, 23, oy + 27, P.VOID)
            c.line(24, oy + 15, 17, oy + 29, P.EMBER)
            c.dither_circle(20, oy + 34, 8.0, with_alpha(P.DEEP, 150), 0.7)
    return c


def make_walker() -> Canvas:
    # 12 frames x 120x80: 0..5 walk, 6..11 firing.
    c = Canvas(1440, 80)
    for f in range(12):
        ox = f * 120
        firing = f >= 6
        step = 0 if firing else f
        stride = [0, 5, 9, 5, 0, -5][step]
        bob = [0, -1, -2, -1, 0, 1][step]
        recoil = -3 if (firing and f in (6, 8, 10)) else 0

        hy = 34 + bob
        # Back leg (darker).
        hip_bx, hip_by = ox + 55, hy + 13
        knee_bx, knee_by = hip_bx - stride * 0.4 - 4, hip_by + 16
        foot_bx, foot_by = hip_bx - stride - 10, 77
        c.capsule(hip_bx, hip_by, knee_bx, knee_by, 2.4, P.DEEP)
        c.capsule(knee_bx, knee_by, foot_bx, foot_by, 2.0, P.DEEP)
        c.polygon([(foot_bx - 8, 79), (foot_bx + 8, 79), (foot_bx + 5, 74), (foot_bx - 4, 74)], P.VOID)

        # Front leg (lit armor with mechanical knee housing & hydraulic strut).
        hip_fx, hip_fy = ox + 66, hy + 13
        knee_fx, knee_fy = hip_fx + stride * 0.5 + 3, hip_fy + 16
        foot_fx, foot_fy = hip_fx + stride + 9, 77
        c.capsule(hip_fx, hip_fy, knee_fx, knee_fy, 3.2, P.SHADOW)
        c.line(hip_fx - 3, hip_fy + 3, knee_fx - 3, knee_fy, P.DEEP)  # rear piston
        c.capsule(knee_fx, knee_fy, foot_fx, foot_fy, 2.5, P.MID_DARK)
        c.line(hip_fx + 1, hip_fy, knee_fx + 1, knee_fy, P.MID_LIGHT)
        c.circle(knee_fx, knee_fy, 3.8, P.DARK)
        c.circle(knee_fx, knee_fy, 1.8, P.MID_LIGHT)
        c.polygon([(foot_fx - 9, 79), (foot_fx + 9, 79), (foot_fx + 5, 74), (foot_fx - 5, 74)], P.DEEP)
        c.hline(foot_fx - 5, 75, 10, P.MID_LIGHT)

        # Heavy armored hull & sloping cockpit.
        cx = ox + 42 + recoil
        c.polygon([
            (cx, hy), (cx + 38, hy - 4), (cx + 46, hy + 6),
            (cx + 42, hy + 16), (cx + 4, hy + 16), (cx - 4, hy + 8)
        ], P.MID_DARK)
        c.polygon([(cx + 2, hy + 1), (cx + 37, hy - 3), (cx + 42, hy + 3), (cx + 4, hy + 6)], P.MID)
        c.hline(cx + 2, hy + 1, 34, P.LIGHT)
        # Turret cupola & radar mast.
        c.polygon([(cx + 10, hy - 12), (cx + 30, hy - 12), (cx + 36, hy - 3), (cx + 6, hy - 2)], P.DARK)
        c.hline(cx + 11, hy - 12, 19, P.MID_LIGHT)
        c.vline(cx + 16, hy - 21, 9, P.LIGHT)
        c.hline(cx + 12, hy - 19, 8, P.PALE)
        # Glowing cockpit visor slit.
        c.rect(cx + 28, hy + 1, 9, 3, P.VOID)
        c.hline(cx + 29, hy + 2, 7, P.WARN if firing else P.GLASS_SHINE)

        # Cannon barrel & muzzle flash.
        bar_x = cx + 43
        c.rect(bar_x, hy + 4, 24, 4, P.DEEP)
        c.hline(bar_x, hy + 4, 24, P.MID_LIGHT)
        c.rect(bar_x + 19, hy + 3, 5, 6, P.SHADOW)
        if firing and f in (6, 8, 10):
            fx0 = bar_x + 25
            c.dither_circle(fx0 + 7, hy + 6, 8.0, with_alpha(P.EMBER, 220), 1.0)
            c.circle(fx0 + 4, hy + 6, 4.0, P.WARN)
            c.circle(fx0 + 3, hy + 6, 2.0, P.WHITE)
            c.line(fx0 + 2, hy + 6, fx0 + 18, hy + 6, P.WHITE)
    return c


def make_demo_gibs() -> Canvas:
    c = Canvas(120, 20)
    # 0: flying white office paper stack
    c.polygon([(3, 6), (14, 4), (17, 14), (6, 16)], P.WHITE)
    c.hline(5, 8, 8, P.MID_LIGHT)
    c.hline(6, 11, 7, P.MID_LIGHT)
    # 1: cracked keyboard
    ox = 20
    c.polygon([(ox + 2, 12), (ox + 17, 7), (ox + 18, 12), (ox + 3, 16)], P.DARK)
    for k in range(4, 15, 3):
        c.set(ox + k, 12 - k // 6, P.PALE)
    # 2: broken desk plank
    ox = 40
    c.polygon([(ox + 5, 3), (ox + 12, 4), (ox + 11, 17), (ox + 4, 16)], P.WOOD_A)
    c.line(ox + 5, 3, ox + 5, 16, P.WOOD_HI)
    c.line(ox + 11, 4, ox + 11, 17, P.WOOD_B)
    # 3: cracked monitor bezel shard
    ox = 60
    c.polygon([(ox + 3, 5), (ox + 16, 6), (ox + 15, 15), (ox + 4, 14)], P.DEEP)
    c.polygon([(ox + 5, 7), (ox + 13, 8), (ox + 12, 13), (ox + 6, 12)], P.GLASS_MID)
    c.line(ox + 6, 12, ox + 12, 8, P.GLASS_SHINE)
    # 4: yellow folder / binder
    ox = 80
    c.rect(ox + 4, 4, 12, 13, P.WARN)
    c.rect(ox + 4, 4, 6, 2, shade(P.WARN, 28))
    c.hline(ox + 6, 9, 8, P.WARN_DARK)
    # 5: whiteboard shard with red marker stroke
    ox = 100
    c.polygon([(ox + 2, 6), (ox + 17, 5), (ox + 16, 15), (ox + 3, 15)], P.WHITE)
    c.stroke_rect(ox + 3, 6, 13, 8, P.MID_LIGHT)
    c.line(ox + 5, 12, ox + 14, 8, P.TIE)
    return c


# =============================================================================
# 3. ARCHITECTURE TILES (16x16 base, 128x16 cracked, 64x16 window strips)
# =============================================================================

def _draw_crack_overlay(c: Canvas, ox: int, seed: int, heavy: bool = False) -> None:
    rng = random.Random(seed)
    x = ox + rng.randint(2, 13)
    y = rng.randint(0, 4)
    steps = rng.randint(5, 8) if heavy else rng.randint(4, 6)
    for _ in range(steps):
        nx = max(ox, min(ox + 15, x + rng.randint(-3, 3)))
        ny = max(0, min(15, y + rng.randint(1, 3)))
        c.line(x, y, nx, ny, P.VOID)
        # Subtle pale chipped edge next to dark crack fissure.
        if nx + 1 < ox + 16:
            c.set(nx + 1, ny, P.LIGHT)
        x, y = nx, ny
    # Secondary branch fracture.
    if rng.random() < 0.8:
        bx = ox + rng.randint(4, 12)
        by = rng.randint(5, 10)
        c.line(bx, by, min(ox + 15, bx + rng.randint(-5, 5)), min(15, by + rng.randint(2, 5)), P.DEEP)


def _draw_wall(c: Canvas, ox: int, idx: int, part: str, crack: int = 0) -> None:
    if idx == 1:
        # Cast architectural concrete panels with subtle formwork tie dots.
        c.rect(ox, 0, 16, 16, P.MID_LIGHT)
        c.hline(ox, 0, 16, shade(P.MID_LIGHT, 12))
        c.hline(ox, 7, 16, P.MID)
        c.hline(ox, 8, 16, shade(P.MID_LIGHT, 8))
        c.vline(ox + 8, 0, 8, P.MID)
        c.vline(ox + 0, 8, 8, P.MID)
        for tx, ty in ((3, 3), (12, 3), (4, 12), (13, 12)):
            c.set(ox + tx, ty, P.MID_DARK)
        c.add_grain(ox, 0, 16, 16, 6, 11 + idx)
    elif idx == 2:
        # Running-bond weathered masonry brick.
        c.rect(ox, 0, 16, 16, P.MORTAR)
        bricks = (P.BRICK_A, P.BRICK_B, P.BRICK_C, P.BRICK_DARK)
        for row in range(4):
            by = row * 4
            shift = 0 if (row % 2 == 0) else 4
            for col in range(-1, 3):
                bx = col * 8 + shift
                col_choice = bricks[hash2d(col + 10, row, 22) % len(bricks)]
                if hash2d(col + 5, row, 99) % 5 == 0:
                    col_choice = P.BRICK_B
                x0 = max(0, bx)
                x1 = min(15, bx + 6)
                if x1 >= x0:
                    c.rect(ox + x0, by + 1, x1 - x0 + 1, 3, col_choice)
                    c.hline(ox + x0, by + 1, x1 - x0 + 1, shade(col_choice, 12))
        c.add_grain(ox, 0, 16, 16, 4, 21)
    elif idx == 3:
        # Industrial ribbed steel cladding panels with lap rivets.
        c.rect(ox, 0, 16, 16, P.MID_DARK)
        for x in range(0, 16, 4):
            c.vline(ox + x, 0, 16, P.DARK)
            c.vline(ox + x + 1, 0, 16, P.MID_LIGHT)
            c.vline(ox + x + 2, 0, 16, P.MID)
        c.hline(ox, 0, 16, P.LIGHT)
        c.hline(ox, 15, 16, P.SHADOW)
        for x in (2, 6, 10, 14):
            c.set(ox + x, 2, P.PALE)
            c.set(ox + x, 13, P.DEEP)
        c.add_grain(ox, 0, 16, 16, 3, 31)
    else:
        # Precast brutalist stone ashlar courses with deep shadow reveals.
        c.rect(ox, 0, 16, 16, P.DARK)
        for row in range(2):
            ry = row * 8
            c.rect(ox, ry, 16, 7, P.MID)
            c.hline(ox, ry, 16, P.MID_LIGHT)
            c.hline(ox, ry + 6, 16, P.MID_DARK)
            joint = 5 if row == 0 else 12
            c.vline(ox + joint, ry, 7, P.SHADOW)
        c.add_grain(ox, 0, 16, 16, 6, 41)

    if part == "left":
        c.vline(ox, 0, 16, P.BRIGHT)
        c.vline(ox + 1, 0, 16, P.PALE)
        c.vline(ox + 2, 0, 16, shade(c.get(ox + 2, 8), -18))
    elif part == "right":
        c.vline(ox + 15, 0, 16, P.VOID)
        c.vline(ox + 14, 0, 16, P.DEEP)

    if crack > 0:
        _draw_crack_overlay(c, ox, 300 + idx * 31 + crack * 7 + (1 if part == "left" else 2), heavy=(crack >= 4))


def _draw_roof(c: Canvas, ox: int, idx: int, part: str, crack: int = 0) -> None:
    # Strong bright walkable edge at y=0..2 with overhang shadow below for instant readability!
    base = [P.MID_DARK, P.MID, P.DARK, P.MID_DARK, P.MID, P.DARK][idx - 1]
    c.rect(ox, 0, 16, 16, base)
    c.hline(ox, 0, 16, P.WHITE)
    c.hline(ox, 1, 16, P.BRIGHT)
    c.hline(ox, 2, 16, P.LIGHT)
    c.hline(ox, 3, 16, P.SHADOW)
    c.hline(ox, 4, 16, P.DEEP)

    if idx == 1:
        # Stone coping slabs with drip reveal.
        c.rect(ox, 5, 16, 9, P.MID_LIGHT)
        c.vline(ox + 7, 5, 9, P.MID)
        c.vline(ox + 15, 5, 9, P.MID)
    elif idx == 2:
        # Ribbed cornice fascia.
        for x in range(0, 16, 4):
            c.rect(ox + x, 5, 2, 9, P.MID_LIGHT)
            c.rect(ox + x + 2, 5, 2, 9, P.SHADOW)
    elif idx == 3:
        # Recessed industrial scupper pockets.
        c.rect(ox, 5, 16, 10, P.MID_DARK)
        c.rect(ox + 3, 7, 10, 6, P.DEEP)
        c.hline(ox + 3, 7, 10, P.SHADOW)
        c.hline(ox + 3, 12, 10, P.LIGHT)
    elif idx == 4:
        # Weathered copper/rust flashing parapet.
        c.rect(ox, 5, 16, 3, P.RUST)
        c.hline(ox, 5, 16, shade(P.RUST, 24))
        c.rect(ox, 8, 16, 7, P.MID)
        c.vline(ox + 8, 8, 7, P.MID_DARK)
    elif idx == 5:
        # Dentil stone cornice.
        c.rect(ox, 5, 16, 10, P.MID)
        for x in range(1, 16, 4):
            c.rect(ox + x, 6, 2, 4, P.PALE)
            c.hline(ox + x, 10, 2, P.DEEP)
    else:
        # Steel riveted roof parapet.
        c.rect(ox, 5, 16, 10, P.MID_DARK)
        c.stroke_rect(ox + 1, 6, 14, 7, P.MID_LIGHT)
        for rx in (3, 12):
            c.set(ox + rx, 8, P.BRIGHT)
            c.set(ox + rx, 11, P.DEEP)

    c.hline(ox, 15, 16, P.SHADOW)
    c.add_grain(ox, 4, 16, 11, 5, 60 + idx)

    if part == "left":
        c.vline(ox, 0, 16, P.WHITE)
        c.vline(ox + 1, 1, 15, P.LIGHT)
    elif part == "right":
        c.vline(ox + 15, 0, 16, P.VOID)
        c.vline(ox + 14, 2, 14, P.DEEP)

    if crack > 0:
        _draw_crack_overlay(c, ox, 600 + idx * 17 + crack * 11, heavy=(crack >= 4))


def _draw_floor(c: Canvas, idx: int, part: str | None) -> None:
    # Hallway interior floor deck.
    if idx == 1:
        c.rect(0, 0, 16, 16, P.MID_DARK)
        c.hline(0, 0, 16, P.WHITE)
        c.hline(0, 1, 16, P.LIGHT)
        c.hline(0, 2, 16, P.SHADOW)
        c.rect(0, 3, 16, 5, P.MID)
        c.hline(0, 8, 16, P.DEEP)
        c.add_grain(0, 3, 16, 12, 4, 81)
    else:
        c.rect(0, 0, 16, 16, P.DARK)
        c.hline(0, 0, 16, P.BRIGHT)
        c.hline(0, 1, 16, P.MID_LIGHT)
        # Subtle industrial yellow deck stripe.
        c.rect(0, 4, 16, 3, P.WARN_DARK)
        for x in range(0, 16, 4):
            c.hline(x, 4, 2, P.WARN)
            c.hline(x, 5, 2, P.WARN)
        for x in range(0, 16, 3):
            c.vline(x, 9, 6, P.MID_DARK)
    if part == "left":
        c.vline(0, 0, 16, P.WHITE)
    elif part == "right":
        c.vline(15, 0, 16, P.VOID)


def make_window_strip(idx: int) -> Canvas:
    """64x16 strip (4 distinct bays) that harmonizes with wall1..4."""
    c = Canvas(64, 16)
    wall_bases = {1: P.MID_LIGHT, 2: P.BRICK_A, 3: P.MID_DARK, 4: P.MID}
    wall_bg = wall_bases[idx]
    c.rect(0, 0, 64, 16, wall_bg)

    if idx == 1:
        # Classic skyscraper office bays with recessed frames, blinds, and glints.
        for b in range(4):
            ox = b * 16
            # Subtle wall pilasters matching concrete.
            c.vline(ox + 0, 0, 16, shade(wall_bg, -12))
            c.rect(ox + 2, 1, 12, 14, P.SHADOW)       # Outer reveal
            c.hline(ox + 2, 1, 12, P.DEEP)            # Lintel shadow
            c.rect(ox + 3, 2, 10, 11, P.GLASS_DEEP)
            # Varied interior mood per bay.
            if b == 1:
                c.rect(ox + 3, 2, 10, 5, P.GLASS_DARK)
                c.rect(ox + 3, 8, 10, 5, P.GLASS_MID)
            elif b == 2:
                c.rect(ox + 3, 2, 10, 11, P.GLASS_DARK)
                c.rect(ox + 4, 4, 3, 3, P.GLASS_LIT)
                c.rect(ox + 9, 9, 3, 2, P.GLASS_LIT)
            else:
                c.rect(ox + 3, 2, 10, 11, P.GLASS_DARK)
            # Crisp diagonal sky sheen & vertical mullion.
            c.line(ox + 4, 11, ox + 10, 3, P.GLASS_LIGHT)
            c.line(ox + 6, 12, ox + 12, 4, P.GLASS_MID)
            c.vline(ox + 8, 2, 11, P.SHADOW)
            # Pale projecting stone sill.
            c.hline(ox + 1, 14, 14, P.PALE)
            c.hline(ox + 1, 15, 14, P.DARK)
    elif idx == 2:
        # Tall narrow industrial loft multi-pane casements.
        for b in range(4):
            ox = b * 16
            for wx in (ox + 2, ox + 9):
                c.rect(wx - 1, 1, 7, 14, P.BRICK_DARK)
                c.rect(wx, 2, 5, 12, P.GLASS_DEEP)
                c.rect(wx, 2, 5, 5, P.GLASS_DARK)
                if (b + wx) % 5 == 0:
                    c.rect(wx + 1, 8, 3, 4, P.GLASS_LIT_WARM)
                else:
                    c.line(wx + 1, 11, wx + 4, 3, P.GLASS_LIGHT)
                # Horizontal steel muntin bars.
                c.hline(wx, 6, 5, P.MID_DARK)
                c.hline(wx, 10, 5, P.MID_DARK)
                c.hline(wx - 1, 14, 7, shade(P.MORTAR, -18))
    elif idx == 3:
        # Brutalist continuous ribbon glazing with steel fins.
        c.hline(0, 0, 64, P.LIGHT)
        c.hline(0, 1, 64, P.DEEP)
        c.rect(0, 2, 64, 12, P.GLASS_DEEP)
        c.rect(0, 3, 64, 4, P.GLASS_DARK)
        # Subtle interior floor slabs and office strips.
        for b in range(4):
            ox = b * 16
            c.line(ox + 2, 12, ox + 9, 3, P.GLASS_LIGHT)
            if b in (0, 2):
                c.rect(ox + 4, 8, 6, 4, P.GLASS_MID)
            if b == 2:
                c.rect(ox + 5, 9, 4, 2, P.GLASS_LIT)
            # Structural vertical fin.
            c.rect(ox + 0, 1, 2, 14, P.MID_DARK)
            c.vline(ox + 0, 2, 12, P.MID_LIGHT)
            c.vline(ox + 15, 2, 12, P.VOID)
        c.hline(0, 14, 64, P.MID_LIGHT)
        c.hline(0, 15, 64, P.SHADOW)
    else:
        # Recessed mechanical louver/arcade shafts.
        for b in range(4):
            ox = b * 16
            c.rect(ox + 2, 2, 12, 12, P.DEEP)
            for y in range(3, 13, 2):
                c.hline(ox + 3, y, 10, P.MID_LIGHT if (b != 1 or y > 6) else P.MID)
                c.hline(ox + 3, y + 1, 10, P.VOID)
            c.vline(ox + 2, 2, 12, P.VOID)
            c.vline(ox + 13, 2, 12, P.MID_LIGHT)
            c.hline(ox + 2, 1, 12, P.SHADOW)
            c.hline(ox + 2, 14, 12, P.PALE)

    c.add_grain(0, 0, 64, 16, 4, 120 + idx)
    return c


def make_hall_trim(upper: bool) -> Canvas:
    c = Canvas(48, 16)
    if not upper:
        # Lower hallway wainscoting & vertical pilasters matching HALL_INTERIOR.
        c.rect(0, 0, 48, 16, HALL_INTERIOR)
        c.hline(0, 0, 48, P.MID_DARK)
        c.hline(0, 1, 48, P.MID)
        c.hline(0, 13, 48, P.DEEP)
        c.hline(0, 14, 48, P.VOID)
        for x in (0, 16, 32):
            c.rect(x, 0, 3, 16, P.MID_DARK)
            c.vline(x, 0, 16, P.MID_LIGHT)
            c.vline(x + 2, 0, 16, P.VOID)
        for x in (5, 21, 37):
            c.stroke_rect(x, 4, 9, 8, P.SHADOW)
    else:
        # Upper clerestory strip with interior beams.
        c.rect(0, 0, 48, 16, P.DEEP)
        c.hline(0, 0, 48, P.SHADOW)
        c.hline(0, 14, 48, P.MID_DARK)
        c.hline(0, 15, 48, P.MID)
        for x in (0, 16, 32):
            c.rect(x, 0, 3, 16, P.SHADOW)
            c.vline(x, 0, 16, P.MID)
        for x in (5, 21, 37):
            c.rect(x, 4, 9, 7, P.GLASS_DARK)
            c.line(x + 1, 9, x + 6, 4, P.GLASS_LIGHT)
    return c


def make_fire_escape() -> Canvas:
    c = Canvas(16, 32)
    # Balcony landings + ladder + diagonal railing.
    c.vline(1, 0, 32, P.PALE)
    c.vline(2, 0, 32, P.MID_DARK)
    c.vline(13, 0, 32, P.MID)
    c.vline(14, 0, 32, P.SHADOW)
    # Ladder rungs.
    for y in range(2, 32, 5):
        c.hline(2, y, 12, P.LIGHT)
        c.hline(2, y + 1, 12, P.DARK)
    # Landing shelf with safety diagonal brace.
    c.rect(0, 15, 16, 3, P.MID_DARK)
    c.hline(0, 15, 16, P.BRIGHT)
    c.line(1, 18, 13, 30, P.SHADOW)
    c.line(2, 18, 14, 30, P.MID)
    return c


# =============================================================================
# 4. ROOFTOP PROPS
# =============================================================================

def make_ac() -> Canvas:
    c = Canvas(19, 20)
    c.rect(2, 17, 3, 3, P.DEEP)
    c.rect(14, 17, 3, 3, P.DEEP)
    c.rect(1, 3, 17, 15, P.MID)
    c.rect(2, 4, 15, 13, P.MID_LIGHT)
    c.hline(1, 3, 17, P.BRIGHT)
    c.rect(3, 5, 9, 10, P.DEEP)
    c.circle(7.5, 10.0, 4.0, P.SHADOW)
    c.line(5, 8, 10, 12, P.MID)
    c.line(10, 8, 5, 12, P.MID)
    c.circle(7.5, 10.0, 1.3, P.LIGHT)
    for y in range(6, 15, 2):
        c.hline(13, y, 3, P.SHADOW)
    c.stroke_rect(1, 3, 17, 15, P.VOID)
    c.rect(3, 1, 13, 2, P.DARK)
    return c


def make_pipe_elbow(left: bool) -> Canvas:
    w = 13 if left else 12
    c = Canvas(w, 20)
    if left:
        c.rect(3, 8, w - 3, 6, P.MID)
        c.hline(3, 8, w - 3, P.BRIGHT)
        c.hline(3, 13, w - 3, P.SHADOW)
        c.rect(2, 9, 5, 11, P.MID_DARK)
        c.vline(2, 9, 11, P.LIGHT)
        c.vline(6, 9, 11, P.VOID)
        c.rect(1, 13, 7, 2, P.PALE)  # flange collar
    else:
        c.rect(0, 8, w - 3, 6, P.MID)
        c.hline(0, 8, w - 3, P.BRIGHT)
        c.hline(0, 13, w - 3, P.SHADOW)
        c.rect(w - 7, 9, 5, 11, P.MID_DARK)
        c.vline(w - 7, 9, 11, P.LIGHT)
        c.vline(w - 3, 9, 11, P.VOID)
        c.rect(w - 8, 13, 7, 2, P.PALE)
    return c


def make_arch_pipe(side: int) -> Canvas:
    w = 15 if side < 0 else 12
    c = Canvas(w, 35)
    x = 3 if side < 0 else 3
    c.rect(x, 6, 6, 29, P.MID_DARK)
    c.vline(x, 6, 29, P.LIGHT)
    c.vline(x + 1, 6, 29, P.MID)
    c.vline(x + 5, 6, 29, P.VOID)
    if side < 0:
        c.rect(x, 6, w - x, 6, P.MID)
        c.hline(x, 6, w - x, P.BRIGHT)
        c.hline(x, 11, w - x, P.SHADOW)
    else:
        c.rect(0, 6, x + 6, 6, P.MID)
        c.hline(0, 6, x + 6, P.BRIGHT)
        c.hline(0, 11, x + 6, P.SHADOW)
    for y in (16, 27):
        c.rect(x - 1, y, 8, 2, P.PALE)
    return c


def make_arch_crown() -> Canvas:
    c = Canvas(10, 11)
    c.rect(0, 3, 10, 6, P.MID)
    c.hline(0, 3, 10, P.BRIGHT)
    c.hline(0, 8, 10, P.SHADOW)
    c.rect(2, 1, 6, 2, P.DARK)
    c.hline(2, 1, 6, P.LIGHT)
    return c


def make_mast(style: int) -> Canvas:
    specs = {
        0: (18, 160),
        1: (17, 160),
        2: (19, 160),
        3: (31, 120),
        4: (16, 120),
        5: (29, 156),
    }
    w, h = specs[style]
    c = Canvas(w, h)
    cx = w // 2
    # Central mast pole with subtle light/shadow side.
    c.vline(cx, 6, h - 6, P.LIGHT)
    c.vline(cx + 1, 6, h - 6, P.DARK)
    c.rect(cx - 3, h - 5, 7, 5, P.SHADOW)
    c.hline(cx - 3, h - 5, 7, P.MID_LIGHT)

    if style == 0:
        for y in range(28, h - 10, 16):
            span = int(2 + (y / h) * 6)
            c.hline(cx - span, y, span * 2 + 1, P.MID)
            c.line(cx - span, y, cx + span, y + 14, P.SHADOW)
            c.line(cx + span, y, cx - span, y + 14, P.MID_LIGHT)
        c.set(cx, 5, P.BEACON)
    elif style == 1:
        for y in range(16, h - 16, 14):
            c.hline(cx - 5, y, 11, P.MID_LIGHT)
            c.set(cx - 5, y - 1, P.BRIGHT)
            c.set(cx + 5, y - 1, P.BRIGHT)
        c.circle(cx, 6, 1.4, P.BEACON)
    elif style == 2:
        c.line(cx, 12, 2, h - 6, P.MID_DARK)
        c.line(cx, 12, w - 3, h - 6, P.MID)
        for y in range(30, h - 12, 20):
            t = (y - 12) / max(1, h - 18)
            hw = max(2, int(t * (w // 2 - 2)))
            c.hline(cx - hw, y, hw * 2 + 1, P.MID_LIGHT)
        c.circle(cx, 8, 2.0, P.BEACON)
        c.set(cx, 8, P.WHITE)
    elif style == 3:
        # Cellular sector panel array.
        for dx in (-10, 0, 10):
            c.rect(cx + dx - 1, 14, 3, 14, P.PALE)
            c.vline(cx + dx + 1, 14, 14, P.SHADOW)
        c.hline(cx - 12, 21, 25, P.MID)
        c.hline(cx - 8, 42, 17, P.MID)
        c.line(cx - 8, 42, cx, 10, P.SHADOW)
        c.line(cx + 8, 42, cx, 10, P.SHADOW)
        c.set(cx, 5, P.BEACON)
    elif style == 4:
        c.rect(cx - 1, 3, 3, 9, P.BRIGHT)
        c.set(cx, 2, P.BEACON)
        for y in range(20, h - 14, 22):
            c.hline(cx - 3, y, 7, P.MID_LIGHT)
    else:
        # Tapered lattice radio tower.
        for y in range(18, h - 8, 14):
            t = (y - 18) / max(1, h - 26)
            hw = int(2 + t * (w // 2 - 3))
            c.hline(cx - hw, y, hw * 2 + 1, P.MID_LIGHT)
            next_hw = int(2 + min(1.0, (y - 4) / max(1, h - 26)) * (w // 2 - 3))
            c.line(cx - hw, y, cx - next_hw, min(h - 1, y + 14), P.LIGHT)
            c.line(cx + hw, y, cx + next_hw, min(h - 1, y + 14), P.DARK)
            c.line(cx - hw, y, cx + next_hw, min(h - 1, y + 14), P.SHADOW)
        c.circle(cx, 8, 2.0, P.BEACON)
        c.set(cx, 8, P.WARN)
    return c


def make_antenna_foot() -> Canvas:
    c = Canvas(22, 19)
    c.rect(2, 13, 18, 6, P.SHADOW)
    c.hline(2, 13, 18, P.LIGHT)
    c.polygon([(7, 13), (9, 3), (13, 3), (15, 13)], P.MID)
    c.vline(9, 3, 10, P.BRIGHT)
    c.stroke_rect(2, 13, 18, 6, P.VOID)
    return c


def make_dishes() -> Canvas:
    c = Canvas(39, 160)
    c.rect(14, 152, 10, 8, P.SHADOW)
    c.vline(18, 30, 122, P.LIGHT)
    c.vline(19, 30, 122, P.MID_DARK)
    # Upper large parabolic dish.
    c.circle(21, 30, 13, P.MID_LIGHT)
    c.circle(23, 31, 10, P.SHADOW)
    c.circle(24, 30, 8, P.DEEP)
    c.line(21, 30, 32, 20, P.BRIGHT)
    c.set(32, 20, P.WHITE)
    # Mid secondary dish pointing left.
    c.circle(13, 74, 9, P.MID_LIGHT)
    c.circle(11, 75, 6.5, P.SHADOW)
    c.line(13, 74, 4, 68, P.BRIGHT)
    # Lower strut braces.
    c.line(19, 52, 26, 40, P.MID)
    c.line(18, 92, 10, 82, P.MID)
    return c


def make_skylight() -> Canvas:
    c = Canvas(80, 20)
    c.rect(0, 12, 80, 8, P.SHADOW)
    c.hline(0, 12, 80, P.MID_LIGHT)
    # Peaked glass atrium.
    c.polygon([(2, 12), (8, 3), (72, 3), (78, 12)], P.GLASS_DARK)
    c.polygon([(5, 11), (10, 4), (70, 4), (75, 11)], P.GLASS_MID)
    for x in range(12, 72, 10):
        c.line(x, 4, x - 3, 12, P.MID_LIGHT)
        c.line(x + 2, 11, x + 7, 4, P.GLASS_SHINE)
    c.hline(8, 3, 64, P.WHITE)
    c.hline(2, 12, 76, P.BRIGHT)
    c.hline(0, 19, 80, P.VOID)
    return c


def make_access() -> Canvas:
    c = Canvas(60, 30)
    # Rooftop stairwell bulkhead penthouse.
    c.rect(4, 7, 52, 23, P.MID_DARK)
    c.rect(5, 8, 50, 21, P.MID)
    c.hline(4, 7, 52, P.SHADOW)
    c.rect(2, 2, 56, 5, P.DARK)
    c.hline(2, 2, 56, P.WHITE)
    c.hline(2, 3, 56, P.LIGHT)
    # Recessed steel door + vent + light.
    c.rect(22, 11, 16, 19, P.DEEP)
    c.rect(23, 12, 14, 18, P.SHADOW)
    c.rect(25, 14, 10, 6, P.GLASS_DARK)
    c.set(35, 22, P.WARN)
    c.rect(9, 13, 8, 7, P.SHADOW)
    for y in (14, 16, 18):
        c.hline(10, y, 6, P.LIGHT)
    c.set(42, 12, P.BEACON)
    c.add_grain(5, 8, 50, 21, 5, 150)
    return c


def make_reservoir() -> Canvas:
    c = Canvas(76, 120)
    # Steel cross-braced stilts.
    legs = ((20, 74, 15, 119), (32, 74, 30, 119), (44, 74, 46, 119), (56, 74, 61, 119))
    for x0, y0, x1, y1 in legs:
        c.capsule(x0, y0, x1, y1, 1.8, P.DARK)
        c.line(x0, y0, x1, y1, P.MID_LIGHT)
    # Cross braces.
    for y0, y1 in ((78, 98), (98, 118)):
        c.line(18, y0, 58, y1, P.SHADOW)
        c.line(58, y0, 18, y1, P.SHADOW)
        c.hline(16, y1, 44, P.MID_DARK)
    # Cylindrical wooden tank with iron hoops & conical cap.
    c.rect(14, 30, 48, 46, P.WOOD_B)
    for x in range(15, 61, 4):
        shade_v = 12 if x < 30 else (-10 if x > 48 else 0)
        c.rect(x, 30, 3, 46, shade(P.WOOD_A, shade_v))
    for hy in (38, 50, 62, 72):
        c.hline(13, hy, 50, P.VOID)
        c.hline(14, hy - 1, 48, P.MID)
    # Conical roof cap + lightning finial.
    c.polygon([(10, 30), (38, 12), (66, 30)], P.DARK)
    c.polygon([(13, 30), (38, 14), (38, 30)], P.MID)
    c.line(10, 30, 38, 12, P.LIGHT)
    c.vline(38, 4, 10, P.PALE)
    # Catwalk + ladder.
    c.rect(10, 74, 56, 3, P.SHADOW)
    c.hline(10, 74, 56, P.LIGHT)
    c.vline(59, 32, 86, P.MID_LIGHT)
    c.vline(63, 32, 86, P.MID_LIGHT)
    for y in range(36, 116, 6):
        c.hline(59, y, 5, P.LIGHT)
    return c


def make_fence() -> Canvas:
    c = Canvas(32, 19)
    # Semi-transparent chain-link diamond mesh.
    c.hline(0, 1, 32, P.BRIGHT)
    c.hline(0, 2, 32, P.MID_DARK)
    c.hline(0, 17, 32, P.MID)
    for x in range(-16, 40, 6):
        c.line(x, 2, x + 15, 17, with_alpha(P.LIGHT, 165))
        c.line(x + 15, 2, x, 17, with_alpha(P.MID, 140))
    for px in (0, 31):
        c.vline(px, 0, 19, P.BRIGHT)
        c.vline(px + (1 if px == 0 else -1), 1, 18, P.SHADOW)
    return c


# =============================================================================
# 5. CRANE & BILLBOARD
# =============================================================================

def make_crane_beam() -> Canvas:
    c = Canvas(96, 32)
    c.hline(0, 1, 96, P.WARN)
    c.hline(0, 2, 96, P.BRIGHT)
    c.hline(0, 3, 96, P.SHADOW)
    c.hline(0, 29, 96, P.LIGHT)
    c.hline(0, 30, 96, P.VOID)
    for x in range(0, 96, 16):
        c.vline(x, 2, 28, P.MID_LIGHT)
        c.vline(x + 1, 2, 28, P.SHADOW)
        c.line(x, 3, x + 16, 29, P.MID)
        c.line(x + 16, 3, x, 29, P.MID_DARK)
    return c


def make_crane_post() -> Canvas:
    c = Canvas(32, 32)
    c.rect(2, 0, 4, 32, P.MID_DARK)
    c.vline(2, 0, 32, P.BRIGHT)
    c.rect(26, 0, 4, 32, P.DARK)
    c.vline(29, 0, 32, P.VOID)
    c.hline(2, 0, 28, P.LIGHT)
    c.hline(2, 16, 28, P.MID)
    c.line(5, 0, 27, 31, P.MID_LIGHT)
    c.line(27, 0, 5, 31, P.SHADOW)
    return c


def make_crane_weight() -> Canvas:
    c = Canvas(64, 48)
    c.rect(26, 0, 12, 10, P.MID_DARK)
    c.rect(5, 9, 54, 35, P.MID_DARK)
    c.rect(7, 11, 50, 31, P.MID)
    c.hline(5, 9, 54, P.BRIGHT)
    for x in (17, 31, 45):
        c.vline(x, 11, 31, P.SHADOW)
    c.rect(7, 19, 50, 5, P.WARN)
    for x in range(8, 56, 8):
        c.line(x, 19, x + 4, 23, P.VOID)
        c.line(x + 1, 19, x + 5, 23, P.VOID)
    c.stroke_rect(5, 9, 54, 35, P.VOID)
    c.add_grain(7, 11, 50, 31, 5, 190)
    return c


def make_crane_cabin() -> Canvas:
    c = Canvas(48, 48)
    c.rect(4, 38, 40, 7, P.SHADOW)
    c.hline(4, 38, 40, P.LIGHT)
    c.rect(6, 9, 32, 29, P.MID)
    c.hline(6, 9, 32, P.BRIGHT)
    c.rect(10, 13, 18, 13, P.GLASS_DARK)
    c.line(12, 24, 22, 14, P.GLASS_SHINE)
    c.vline(19, 13, 13, P.SHADOW)
    c.stroke_rect(10, 13, 18, 13, P.PALE)
    c.rect(38, 20, 8, 5, P.DARK)
    c.set(10, 7, P.BEACON)
    c.stroke_rect(6, 9, 32, 29, P.VOID)
    return c


def make_crane_hook() -> Canvas:
    c = Canvas(32, 64)
    c.vline(13, 0, 34, P.LIGHT)
    c.vline(18, 0, 34, P.LIGHT)
    c.rect(8, 32, 16, 10, P.WARN)
    for x in range(9, 23, 4):
        c.line(x, 33, x + 2, 41, P.VOID)
    c.stroke_rect(8, 32, 16, 10, P.VOID)
    c.capsule(16, 42, 16, 51, 1.5, P.MID_LIGHT)
    c.capsule(16, 51, 21, 55, 1.4, P.LIGHT)
    c.capsule(21, 55, 22, 49, 1.2, P.BRIGHT)
    return c


def make_billboard_post2() -> Canvas:
    c = Canvas(32, 16)
    c.rect(0, 3, 32, 8, P.MID_DARK)
    c.hline(0, 3, 32, P.LIGHT)
    c.rect(11, 0, 10, 16, P.SHADOW)
    for x in (4, 27):
        c.set(x, 6, P.BRIGHT)
    return c


def make_billboard_corner(top: bool, left: bool) -> Canvas:
    c = Canvas(31, 32)
    c.rect(0, 0, 31, 32, BILLBOARD_FACE)
    # Beveled metallic outer frame bezel.
    y_frame = 0 if top else 22
    c.rect(0, y_frame, 31, 10, P.SHADOW)
    c.hline(0, 0 if top else 31, 31, P.BRIGHT if top else P.VOID)
    c.hline(0, 2 if top else 29, 31, P.MID_LIGHT)
    x_edge = 0 if left else 21
    c.rect(x_edge, 0, 10, 32, P.SHADOW)
    c.vline(0 if left else 30, 0, 32, P.BRIGHT if left else P.VOID)
    c.set(4 if left else 26, 5 if top else 26, P.PALE)
    return c


def make_billboard_rail(top: bool) -> Canvas:
    c = Canvas(32, 32)
    c.rect(0, 0, 32, 32, BILLBOARD_FACE)
    y_frame = 0 if top else 22
    c.rect(0, y_frame, 32, 10, P.SHADOW)
    c.hline(0, 0 if top else 31, 32, P.BRIGHT if top else P.VOID)
    c.hline(0, 2 if top else 29, 32, P.MID_LIGHT)
    if top:
        # Subtle floodlight fixture silhouette.
        c.rect(13, 0, 6, 4, P.DEEP)
        c.hline(13, 4, 6, P.WHITE)
    else:
        for x in (4, 16, 28):
            c.set(x, 26, P.PALE)
    return c


def make_billboard_side(left: bool) -> Canvas:
    c = Canvas(32, 32)
    c.rect(0, 0, 32, 32, BILLBOARD_FACE)
    x_edge = 0 if left else 22
    c.rect(x_edge, 0, 10, 32, P.SHADOW)
    c.vline(0 if left else 31, 0, 32, P.BRIGHT if left else P.VOID)
    for y in (6, 18, 30):
        c.set(4 if left else 27, y, P.PALE)
    return c


def make_billboard_damage(style: int) -> Canvas:
    c = Canvas(64, 64)
    rng = random.Random(400 + style * 19)
    if style == 0:
        # Peeling poster strip + faint rain streak.
        c.polygon([(12, 8), (44, 12), (40, 28), (18, 22)], with_alpha(P.PALE, 130))
        c.line(12, 8, 18, 22, P.BRIGHT)
        c.line(18, 22, 40, 28, P.SHADOW)
        for _ in range(8):
            rx = rng.randint(8, 56)
            c.vline(rx, rng.randint(6, 20), rng.randint(14, 34), with_alpha(P.SHADOW, 85))
    elif style == 1:
        # Faint weathered water stain & bolt seam.
        c.dither_circle(32, 30, 14.0, with_alpha(P.SHADOW, 120), 0.72)
        c.hline(6, 32, 52, with_alpha(P.DARK, 120))
    else:
        # Diagonal rust scuff / missing poster corner.
        c.polygon([(18, 18), (50, 14), (44, 42), (24, 36)], with_alpha(P.RUST_DARK, 130))
        c.line(18, 18, 44, 42, with_alpha(P.VOID, 150))
    return c


def make_catwalk_end(left: bool) -> Canvas:
    c = Canvas(16, 16)
    c.rect(0, 0, 16, 8, P.MID_DARK)
    c.hline(0, 0, 16, P.WHITE)
    c.hline(0, 1, 16, P.LIGHT)
    c.hline(0, 7, 16, P.VOID)
    bx = 1 if left else 12
    c.rect(bx, 8, 3, 8, P.SHADOW)
    c.line(bx + 1, 14, 12 if left else 4, 8, P.MID)
    return c


def make_catwalk_middle() -> Canvas:
    c = Canvas(16, 13)
    c.rect(0, 0, 16, 8, P.MID_DARK)
    c.hline(0, 0, 16, P.WHITE)
    c.hline(0, 1, 16, P.LIGHT)
    for x in range(1, 16, 3):
        c.vline(x, 3, 4, P.DEEP)
    c.hline(0, 7, 16, P.VOID)
    return c


# =============================================================================
# 6. SEAMLESS PARALLAX SKYLINES & SET PIECES
# =============================================================================

def _make_skyline(width: int, height: int, seed: int, base_rgba: RGBA,
                  tall: bool, window_alpha: int) -> Canvas:
    c = Canvas(width, height)
    rng = random.Random(seed)
    x = 0
    # Generate towers with seamless horizontal wrapping around `width`.
    towers = []
    while x < width:
        bw = rng.randint(14, 38) if tall else rng.randint(12, 26)
        if x + bw > width:
            bw = width - x
        bh = rng.randint(int(height * 0.28), int(height * 0.86)) if tall else rng.randint(int(height * 0.22), int(height * 0.82))
        style = rng.randint(0, 4)
        towers.append((x, bw, bh, style))
        x += bw + (0 if rng.random() < 0.6 else rng.randint(1, 3))

    for tx, bw, bh, style in towers:
        top = height - bh
        body_col = shade(base_rgba, rng.randint(-8, 10))
        c.rect(tx, top, bw, bh, body_col)
        # Subtle top edge atmospheric highlight & shadowed side.
        c.hline(tx, top, bw, shade(body_col, 18))
        c.vline(tx, top, bh, shade(body_col, 10))
        c.vline(tx + bw - 1, top, bh, shade(body_col, -12))

        if style == 1 and bw >= 16 and top > 8:
            # Art-deco stepped crown.
            cw = max(8, bw - 8)
            cx = tx + (bw - cw) // 2
            c.rect(cx, top - 6, cw, 6, shade(body_col, 4))
            c.hline(cx, top - 6, cw, shade(body_col, 20))
            if cw >= 10 and top > 14:
                c.vline(cx + cw // 2, top - 13, 7, shade(body_col, 16))
        elif style == 2 and bw >= 14 and top > 8:
            # Sloped glass-tower crown (overlaps top edge by 1px to eliminate gaps).
            c.polygon([(tx, top + 1), (tx + bw - 1, top + 1), (tx + bw - 1, top - 9)], shade(body_col, 6))
            c.line(tx, top, tx + bw - 1, top - 9, shade(body_col, 18))
        elif style == 3 and bw >= 18 and top > 6:
            # Rooftop penthouse + mast.
            c.rect(tx + 3, top - 5, bw // 2, 5, shade(body_col, -6))
            c.vline(tx + bw - 5, top - 12, 12, shade(body_col, 14))
        elif style == 4 and tall and bw >= 22 and top > 14:
            # Distant water tank silhouette.
            wx = tx + bw // 2 - 4
            c.rect(wx, top - 9, 8, 6, shade(body_col, -8))
            c.vline(wx + 1, top - 3, 3, shade(body_col, -10))
            c.vline(wx + 6, top - 3, 3, shade(body_col, -10))

        # Sparse atmospheric window clusters.
        if window_alpha > 0 and bw >= 12:
            win_col = with_alpha(P.BRIGHT, window_alpha)
            dim_col = with_alpha(P.DEEP, int(window_alpha * 0.7))
            for wy in range(top + 4, height - 10, 5):
                if rng.random() < 0.35:
                    continue
                for wx in range(tx + 2, tx + bw - 3, 3):
                    roll = hash2d(wx, wy, seed) % 11
                    if roll == 0:
                        c.set(wx, wy, win_col)
                        c.set(wx, wy + 1, win_col)
                    elif roll in (1, 2):
                        c.set(wx, wy, dim_col)

    # Bottom gradient blend straight into the exact skirt base RGB -> zero seam!
    fade_h = 12 if tall else 8
    for yy in range(fade_h):
        t = yy / max(1, fade_h - 1)
        y = height - fade_h + yy
        for xx in range(width):
            cur = c.px[xx, y]
            if cur[3] > 0:
                c.px[xx, y] = lerp_color(cur, base_rgba, t * t)
            elif yy >= fade_h - 2:
                c.px[xx, y] = base_rgba
    # Guarantee bottom row is 100% solid matching base_rgba.
    for xx in range(width):
        c.px[xx, height - 1] = base_rgba
    return c


def make_mothership() -> Canvas:
    c = Canvas(240, 40)
    # Swept dystopian aerial carrier silhouette.
    c.polygon([(12, 24), (48, 16), (192, 16), (228, 24), (206, 30), (34, 30)], P.SHADOW)
    c.polygon([(58, 16), (82, 8), (158, 8), (182, 16)], P.DARK)
    c.polygon([(104, 8), (110, 2), (132, 2), (138, 8)], P.MID_DARK)
    c.hline(48, 16, 144, P.MID_LIGHT)
    c.hline(82, 8, 76, P.LIGHT)
    c.hline(34, 30, 172, P.VOID)
    # Ventral bay lights & bridge antenna masts.
    for x in range(44, 198, 14):
        c.rect(x, 24, 4, 2, P.GLASS_SHINE)
    c.vline(114, 0, 3, P.LIGHT)
    c.vline(128, 0, 3, P.LIGHT)
    c.hline(84, 31, 72, with_alpha(P.GLASS_SHINE, 130))
    # Wingtip spikes.
    c.line(12, 24, 2, 29, P.MID)
    c.line(228, 24, 238, 29, P.MID)
    return c


def make_dark_tower() -> Canvas:
    c = Canvas(128, 128)
    # Monumental brutalist citadel monolith.
    c.polygon([(40, 128), (44, 24), (84, 24), (88, 128)], P.DEEP)
    c.rect(34, 32, 60, 14, P.SHADOW)
    c.rect(48, 10, 32, 16, P.DARK)
    c.polygon([(56, 10), (64, 0), (72, 10)], P.MID_DARK)
    c.hline(34, 32, 60, P.MID_LIGHT)
    c.vline(44, 24, 104, P.MID_DARK)
    c.vline(83, 24, 104, P.VOID)
    # Buttress fins.
    c.polygon([(26, 128), (42, 74), (44, 128)], P.VOID)
    c.polygon([(102, 128), (86, 74), (84, 128)], P.VOID)
    # Vertical slit windows.
    for y in range(48, 120, 10):
        c.rect(55, y, 4, 5, P.GLASS_DARK)
        c.rect(69, y, 4, 5, P.GLASS_DARK)
        if y in (58, 88):
            c.set(56, y + 1, P.GLASS_LIT)
            c.set(70, y + 2, P.GLASS_LIT)
    # Crown signal.
    c.circle(64, 16, 2.2, P.BEACON)
    return c


def make_jet() -> Canvas:
    c = Canvas(256, 128)
    # Sleek delta interceptor pointing LEFT.
    c.polygon([(20, 64), (70, 56), (192, 54), (210, 62), (196, 71), (68, 70)], P.DARK)
    c.polygon([(20, 64), (72, 56), (190, 55), (190, 60), (68, 63)], P.MID_LIGHT)
    # Canopy.
    c.polygon([(74, 57), (96, 51), (118, 55), (116, 58), (74, 58)], P.GLASS_MID)
    c.line(82, 56, 102, 52, P.GLASS_SHINE)
    # Swept tail fin & delta wings.
    c.polygon([(156, 55), (186, 30), (202, 30), (192, 56)], P.SHADOW)
    c.line(156, 55, 186, 30, P.BRIGHT)
    c.polygon([(88, 64), (154, 96), (174, 96), (144, 68)], P.DEEP)
    # Afterburner plume.
    c.polygon([(202, 58), (242, 62), (202, 68)], with_alpha(P.EMBER, 220))
    c.polygon([(202, 60), (226, 63), (202, 66)], P.WARN)
    c.line(202, 63, 214, 63, P.WHITE)
    return c


def make_giant_leg(foot: bool) -> Canvas:
    c = Canvas(128, 512)
    # Colossal armored mech leg segment with hydraulic pistons.
    c.rect(36, 0, 56, 512, P.SHADOW)
    c.rect(44, 0, 40, 512, P.MID_DARK)
    c.vline(44, 0, 512, P.LIGHT)
    c.vline(83, 0, 512, P.VOID)
    # Twin side hydraulic pistons.
    for px in (24, 96):
        c.rect(px, 16, 8, 460, P.DEEP)
        c.vline(px + 2, 16, 460, P.MID_LIGHT)
    for y in range(20, 480, 38):
        c.rect(32, y, 64, 6, P.DARK)
        c.hline(32, y, 64, P.LIGHT)
        c.hline(32, y + 5, 64, P.VOID)
        c.rect(20, y + 12, 16, 12, P.MID)
        c.rect(92, y + 12, 16, 12, P.MID)
    if foot:
        c.polygon([(12, 511), (116, 511), (108, 470), (20, 470)], P.DEEP)
        c.polygon([(22, 470), (106, 470), (96, 452), (32, 452)], P.MID_DARK)
        c.hline(14, 496, 100, P.WARN)
        for x in range(18, 110, 10):
            c.line(x, 496, x + 4, 502, P.VOID)
        c.hline(20, 470, 88, P.BRIGHT)
    else:
        c.rect(26, 0, 76, 30, P.DARK)
        c.hline(26, 0, 76, P.WARN)
        c.hline(26, 29, 76, P.LIGHT)
    return c


# =============================================================================
# CATALOG & PREVIEW SHEET
# =============================================================================

def build_catalog() -> dict[str, Callable[[], Canvas]]:
    cat: dict[str, Callable[[], Canvas]] = {
        "player": make_player,
        "player-stage1": lambda: make_player_stage(1),
        "player-stage2": lambda: make_player_stage(2),
        "player-stage3": lambda: make_player_stage(3),
        "player-stage4": lambda: make_player_stage(4),
        "shed-briefcase": make_shed_briefcase,
        "shed-paper": make_shed_paper,
        "shed-shoe": make_shed_shoe,
        "shed-jacket": make_shed_jacket,
        "shed-shirt": make_shed_shirt,
        "obstacles": make_obstacles,
        "obstacles2": make_obstacles2,
        "dove": make_dove,
        "doors": make_doors,
        "glass": make_glass,
        "smoke": make_smoke,
        "bomb": make_bomb,
        "walker": make_walker,
        "demo_gibs": make_demo_gibs,
        "hall1": lambda: make_hall_trim(False),
        "hall2": lambda: make_hall_trim(True),
        "escape-trimmed-filled": make_fire_escape,
        "ac-trimmed": make_ac,
        "pipe1-left": lambda: make_pipe_elbow(True),
        "pipe1-right": lambda: make_pipe_elbow(False),
        "pipe2-left": lambda: make_arch_pipe(-1),
        "pipe2-middle": make_arch_crown,
        "pipe2-right": lambda: make_arch_pipe(1),
        "antenna-left": lambda: make_mast(0),
        "antenna-right": make_antenna_foot,
        "antenna2-trimmed": lambda: make_mast(1),
        "antenna3-trimmed": lambda: make_mast(2),
        "antenna4-trimmed": lambda: make_mast(3),
        "antenna5-trimmed": lambda: make_mast(4),
        "antenna6-trimmed": lambda: make_mast(5),
        "dishes-trimmed": make_dishes,
        "skylight": make_skylight,
        "access": make_access,
        "reservoir-trimmed": make_reservoir,
        "fence-trimmed": make_fence,
        "crane1": make_crane_beam,
        "crane2-filled": make_crane_post,
        "crane3": make_crane_weight,
        "crane4": make_crane_cabin,
        "crane5": make_crane_hook,
        "billboard_post2": make_billboard_post2,
        "billboard_bottom-left": lambda: make_billboard_corner(False, True),
        "billboard_bottom-middle": lambda: make_billboard_rail(False),
        "billboard_bottom-right": lambda: make_billboard_corner(False, False),
        "billboard_middle-left": lambda: make_billboard_side(True),
        "billboard_middle-right": lambda: make_billboard_side(False),
        "billboard_top-left": lambda: make_billboard_corner(True, True),
        "billboard_top-middle": lambda: make_billboard_rail(True),
        "billboard_top-right": lambda: make_billboard_corner(True, False),
        "billboard_dmg1-filled": lambda: make_billboard_damage(0),
        "billboard_dmg2-filled": lambda: make_billboard_damage(1),
        "billboard_dmg3-filled": lambda: make_billboard_damage(2),
        "billboard_catwalk-left": lambda: make_catwalk_end(True),
        "billboard_catwalk-middle": make_catwalk_middle,
        "billboard_catwalk-right": lambda: make_catwalk_end(False),
        "background-trimmed": lambda: _make_skyline(480, 48, 17, BG_SKYLINE_BASE, tall=False, window_alpha=65),
        "midground1-trimmed": lambda: _make_skyline(480, 97, 31, MID_SKYLINE_BASE, tall=True, window_alpha=80),
        "midground2-trimmed": lambda: _make_skyline(480, 97, 53, MID_SKYLINE_BASE, tall=True, window_alpha=105),
        "mothership": make_mothership,
        "mothership-filled": make_mothership,
        "dark_tower": make_dark_tower,
        "dark_tower-filled": make_dark_tower,
        "jet": make_jet,
        "giant_leg_bottom": lambda: make_giant_leg(True),
        "giant_leg_top": lambda: make_giant_leg(False),
    }

    for idx in range(1, 5):
        for part in ("left", "middle", "right"):
            cat[f"wall{idx}-{part}"] = (lambda i=idx, p=part: _make_single_wall(i, p, False))
            cat[f"wall{idx}-{part}-cracked"] = (lambda i=idx, p=part: _make_single_wall(i, p, True))
        cat[f"window{idx}"] = (lambda i=idx: make_window_strip(i))

    for idx in range(1, 7):
        for part in ("left", "middle", "right"):
            cat[f"roof{idx}-{part}"] = (lambda i=idx, p=part: _make_single_roof(i, p, False))
            cat[f"roof{idx}-{part}-cracked"] = (lambda i=idx, p=part: _make_single_roof(i, p, True))

    for idx in range(1, 3):
        for part in ("left", "middle", "right"):
            cat[f"floor{idx}-{part}"] = (lambda i=idx, p=part: _make_single_floor(i, p))

    return cat


def _make_single_wall(idx: int, part: str, cracked: bool) -> Canvas:
    if cracked:
        c = Canvas(128, 16)
        for f in range(8):
            _draw_wall(c, f * 16, idx, part, crack=f + 1)
        return c
    c = Canvas(16, 16)
    _draw_wall(c, 0, idx, part, crack=0)
    return c


def _make_single_roof(idx: int, part: str, cracked: bool) -> Canvas:
    if cracked:
        c = Canvas(128, 16)
        for f in range(8):
            _draw_roof(c, f * 16, idx, part, crack=f + 1)
        return c
    c = Canvas(16, 16)
    _draw_roof(c, 0, idx, part, crack=0)
    return c


def _make_single_floor(idx: int, part: str) -> Canvas:
    c = Canvas(16, 16)
    _draw_floor(c, idx, part)
    return c


def write_preview_sheets(out_dir: Path, preview_dir: Path) -> None:
    preview_dir.mkdir(parents=True, exist_ok=True)
    bg = (198, 204, 212, 255)

    # 1. Salaryman 5-stage contact sheet (rows = stage 0..4)
    indices = [0, 3, 6, 10, 14, 17, 22, 28, 32]
    cell = 96
    sheet = Image.new("RGBA", (len(indices) * cell, 5 * cell), bg)
    for st in range(5):
        fname = "player.png" if st == 0 else f"player-stage{st}.png"
        pimg = Image.open(out_dir / fname).convert("RGBA")
        for col, idx in enumerate(indices):
            crop = pimg.crop((idx * 30, 0, (idx + 1) * 30, 30)).resize((cell - 6, cell - 6), Image.NEAREST)
            sheet.alpha_composite(crop, (col * cell + 3, st * cell + 3))
    sheet.save(preview_dir / "runner.png")

    # 2. Facade mockups (4 styles side-by-side)
    facades = Image.new("RGBA", (4 * 256 + 60, 220), (170, 175, 182, 255))
    for i in range(1, 5):
        wl = Image.open(out_dir / f"wall{i}-left.png").convert("RGBA")
        wm = Image.open(out_dir / f"wall{i}-middle.png").convert("RGBA")
        wr = Image.open(out_dir / f"wall{i}-right.png").convert("RGBA")
        rl = Image.open(out_dir / f"roof{i}-left.png").convert("RGBA")
        rm = Image.open(out_dir / f"roof{i}-middle.png").convert("RGBA")
        rr = Image.open(out_dir / f"roof{i}-right.png").convert("RGBA")
        win = Image.open(out_dir / f"window{i}.png").convert("RGBA")
        b = Image.new("RGBA", (128, 96), P.TRANS)
        b.paste(rl, (0, 0))
        for tx in range(16, 112, 16):
            b.paste(rm, (tx, 0))
        b.paste(rr, (112, 0))
        for r in range(1, 6):
            y = r * 16
            b.paste(wl, (0, y))
            b.paste(wr, (112, y))
            if r % 2 == 1:
                for tx in range(16, 112, 16):
                    b.paste(wm, (tx, y))
            else:
                b.paste(win, (16, y))
                b.paste(win.crop((0, 0, 32, 16)), (80, y))
        big = b.resize((256, 192), Image.NEAREST)
        facades.alpha_composite(big, ((i - 1) * 268 + 8, 14))
    facades.save(preview_dir / "facades.png")

    # 3. Props & entities contact sheet
    props_img = Image.new("RGBA", (960, 360), bg)
    def paste_scaled(name: str, x: int, y: int, scale: int, crop: Tuple[int, int, int, int] | None = None) -> None:
        im = Image.open(out_dir / f"{name}.png").convert("RGBA")
        if crop:
            im = im.crop(crop)
        im = im.resize((im.width * scale, im.height * scale), Image.NEAREST)
        props_img.alpha_composite(im, (x, y))

    paste_scaled("obstacles", 16, 20, 4)
    paste_scaled("obstacles2", 340, 20, 4)
    paste_scaled("doors", 520, 12, 3)
    paste_scaled("dove", 740, 28, 4)
    paste_scaled("ac-trimmed", 16, 116, 3)
    paste_scaled("access", 90, 100, 2)
    paste_scaled("skylight", 230, 116, 2)
    paste_scaled("fence-trimmed", 410, 116, 2)
    paste_scaled("walker", 490, 100, 2, crop=(0, 0, 120, 80))
    paste_scaled("walker", 720, 100, 2, crop=(720, 0, 840, 80))
    paste_scaled("smoke", 16, 200, 2)
    paste_scaled("bomb", 300, 190, 2, crop=(0, 0, 40, 40))
    paste_scaled("bomb", 390, 190, 2, crop=(0, 40, 40, 80))
    paste_scaled("jet", 480, 200, 1)
    paste_scaled("mothership", 16, 290, 1)
    paste_scaled("dark_tower", 300, 240, 1)
    props_img.save(preview_dir / "props.png")

    # 4. Skylines preview
    sky = Image.new("RGBA", (960, 260), (204, 209, 216, 255))
    bg_s = Image.open(out_dir / "background-trimmed.png").convert("RGBA").resize((960, 96), Image.NEAREST)
    m1 = Image.open(out_dir / "midground1-trimmed.png").convert("RGBA").resize((960, 194), Image.NEAREST)
    sky.alpha_composite(bg_s, (0, 60))
    sky.alpha_composite(m1, (0, 66))
    sky.save(preview_dir / "skylines.png")


def main() -> None:
    parser = argparse.ArgumentParser(description="Generate original Verge pixel-art assets.")
    parser.add_argument("--out", default="Assets/images", help="Output directory for PNGs")
    parser.add_argument("--preview", default="", help="Optional directory for contact-sheet previews")
    args = parser.parse_args()

    out_dir = Path(args.out)
    out_dir.mkdir(parents=True, exist_ok=True)
    cat = build_catalog()
    for name, fn in sorted(cat.items()):
        canvas = fn()
        canvas.save(out_dir / f"{name}.png")
    print(f"Generated {len(cat)} original Verge PNGs in {out_dir}")

    if args.preview:
        pdir = Path(args.preview)
        write_preview_sheets(out_dir, pdir)
        print(f"Wrote preview sheets to {pdir}")


if __name__ == "__main__":
    main()
