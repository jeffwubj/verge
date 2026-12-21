#!/usr/bin/env python3
"""Deterministic generator for Verge's Wave 4A San Francisco (旧金山) pixel-art pack.

Generates 15 SF-themed PNGs into Assets/images/city/sanfrancisco/ matching exact
dimensions, RGBA mode, frame semantics, and skyline luminance ranges of
Assets/images/. Reuses Canvas, P, IK helpers, and shading primitives from
scripts/generate_art.py so San Francisco looks completely native to Verge.

Usage:
    python3 scripts/generate_city_sanfrancisco.py
"""

from __future__ import annotations

import argparse
import math
import random
import sys
from pathlib import Path
from typing import Iterable, Tuple

SCRIPT_DIR = Path(__file__).resolve().parent
if str(SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPT_DIR))

from generate_art import (  # noqa: E402
    BAYER_4X4,
    BG_SKYLINE_BASE,
    MID_SKYLINE_BASE,
    Canvas,
    P,
    RGBA,
    _RUN_BOB,
    _RUN_FOOT_OFFSETS,
    _RUN_HAND_OFFSETS,
    _RUN_LEAN,
    _lerp_loop,
    _solve_ik,
    _stamp_map,
    hash2d,
    lerp_color,
    shade,
    with_alpha,
)


# =============================================================================
# San Francisco Palette Accents (foreground sprites & props; skylines stay
# neutral cool-slate so all Theme.swift palettes tint seamlessly).
# =============================================================================
class SF:
    # Silicon Valley engineer runner
    HOODIE = (56, 78, 108, 255)          # deep slate-blue fleece hoodie
    HOODIE_HI = (88, 116, 152, 255)      # lit fleece shoulder / hood rim
    HOODIE_SH = (38, 54, 78, 255)        # back sleeve / fold shadow
    HOODIE_DK = (26, 36, 54, 255)        # ribbed hem / pocket seam
    HOODIE_DRAW = (224, 232, 240, 255)   # pale hoodie drawstring

    JEANS = (48, 58, 74, 255)            # dark indigo tech denim
    JEANS_HI = (78, 92, 114, 255)
    JEANS_SH = (32, 39, 52, 255)

    TECH_TEAL = (44, 168, 174, 255)      # teal tech tee / lanyard / LED accent
    TECH_TEAL_HI = (108, 218, 222, 255)
    TECH_TEAL_DK = (26, 108, 116, 255)

    CYAN_GLOW = (118, 232, 248, 255)     # EV charger ring / drone LED glow
    CYAN_DK = (36, 128, 152, 255)

    PACK = (46, 52, 62, 255)             # matte charcoal laptop backpack
    PACK_HI = (84, 92, 106, 255)
    PACK_DK = (26, 30, 38, 255)

    BADGE = (242, 246, 250, 255)         # white lanyard badge card
    HAIR = (42, 32, 28, 255)             # dark espresso tousled hair
    HAIR_HI = (84, 66, 58, 255)

    SNEAKER = (218, 224, 232, 255)       # crisp white/teal tech sneakers
    SNEAKER_SH = (158, 168, 182, 255)
    SOCK = (228, 234, 242, 255)          # tech crew socks (stage 2)
    SOCK_SH = (176, 186, 200, 255)

    # Golden Gate International Orange (props, pickup icon, bomb drum)
    GG_RED = (204, 68, 44, 255)
    GG_RED_HI = (238, 108, 76, 255)
    GG_RED_DK = (134, 38, 24, 255)

    # Cable car maroon & brass
    MAROON = (142, 42, 46, 255)
    MAROON_HI = (188, 70, 72, 255)
    MAROON_DK = (88, 24, 28, 255)
    BRASS = (218, 178, 74, 255)
    BRASS_HI = (250, 224, 128, 255)
    BRASS_DK = (140, 106, 36, 255)

    # Coffee / sourdough / oak cart
    WOOD = (156, 108, 66, 255)
    WOOD_HI = (196, 146, 98, 255)
    WOOD_DK = (102, 68, 40, 255)
    CRUST = (198, 144, 78, 255)
    CRUST_HI = (232, 188, 122, 255)
    CRUST_DK = (134, 88, 42, 255)
    FLOUR = (242, 234, 214, 255)
    LATTE = (216, 186, 148, 255)
    LATTE_FOAM = (248, 242, 232, 255)
    SLEEVE = (178, 134, 92, 255)

    # Sticker coral & amber
    CORAL = (236, 102, 92, 255)
    AMBER = (242, 194, 58, 255)
    AMBER_HI = (255, 228, 122, 255)
    AMBER_DK = (154, 114, 24, 255)

    # Bay fog & silver blimp
    FOG = (204, 212, 224, 255)
    FOG_MID = (164, 172, 186, 255)
    FOG_DK = (124, 132, 148, 255)
    WATER = (74, 118, 152, 255)

    # Carbon drone body
    CARBON = (44, 48, 56, 255)
    CARBON_HI = (82, 88, 102, 255)
    CARBON_DK = (24, 26, 32, 255)
    BODY_WHT = (226, 232, 240, 255)
    BODY_SH = (162, 172, 186, 255)

    # Silver airship / blimp
    BLIMP_HI = (224, 230, 238, 255)
    BLIMP_MID = (156, 164, 178, 255)
    BLIMP_SH = (98, 106, 122, 255)
    BLIMP_DK = (54, 60, 74, 255)


# =============================================================================
# Wrap-safe drawing helpers for horizontally seamless skyline tiles
# =============================================================================
def _wrap_rect(c: Canvas, x: int, y: int, w: int, h: int, col: RGBA) -> None:
    cw = c.width
    for yy in range(y, y + h):
        if 0 <= yy < c.height:
            for xx in range(x, x + w):
                c.set(xx % cw, yy, col)


def _wrap_hline(c: Canvas, x: int, y: int, length: int, col: RGBA) -> None:
    if 0 <= y < c.height:
        cw = c.width
        for i in range(length):
            c.set((x + i) % cw, y, col)


def _wrap_vline(c: Canvas, x: int, y: int, length: int, col: RGBA) -> None:
    wx = x % c.width
    for i in range(length):
        c.set(wx, y + i, col)


def _wrap_line(c: Canvas, x0: float, y0: float, x1: float, y1: float, col: RGBA) -> None:
    cw = c.width
    ix0, iy0, ix1, iy1 = int(round(x0)), int(round(y0)), int(round(x1)), int(round(y1))
    dx = abs(ix1 - ix0)
    dy = -abs(iy1 - iy0)
    sx = 1 if ix0 < ix1 else -1
    sy = 1 if iy0 < iy1 else -1
    err = dx + dy
    while True:
        if 0 <= iy0 < c.height:
            c.set(ix0 % cw, iy0, col)
        if ix0 == ix1 and iy0 == iy1:
            break
        e2 = 2 * err
        if e2 >= dy:
            err += dy
            ix0 += sx
        if e2 <= dx:
            err += dx
            iy0 += sy


def _wrap_poly(c: Canvas, pts: Iterable[Tuple[float, float]], col: RGBA) -> None:
    pts_list = list(pts)
    if len(pts_list) < 3:
        return
    cw = c.width
    min_y = max(0, int(math.floor(min(p[1] for p in pts_list))))
    max_y = min(c.height - 1, int(math.ceil(max(p[1] for p in pts_list))))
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
            x_start = int(math.ceil(xs[k] - 0.5))
            x_end = int(math.floor(xs[k + 1] - 0.5))
            for x in range(x_start, x_end + 1):
                c.set(x % cw, y, col)


def _wrap_dither_band(c: Canvas, y_center: float, thickness: float,
                      col: RGBA, seed: int, phase: float = 0.0,
                      amp: float = 2.0, freq: int = 2) -> None:
    """Wrap-safe dithered horizontal fog wisp bank spanning full tile width."""
    cw = c.width
    for x in range(cw):
        ang = (x / cw) * math.tau * freq + phase
        yc = y_center + math.sin(ang) * amp + math.cos(ang * 2.0 + seed) * (amp * 0.35)
        y0 = max(0, int(math.floor(yc - thickness)))
        y1 = min(c.height - 1, int(math.ceil(yc + thickness)))
        for y in range(y0, y1 + 1):
            dist = abs((y + 0.5) - yc) / max(0.5, thickness)
            if dist >= 1.0:
                continue
            density = (1.0 - dist * dist)
            thresh = BAYER_4X4[y & 3][x & 3] / 16.0
            if density * 0.92 >= thresh:
                c.set(x, y, col)


# =============================================================================
# 1. SILICON VALLEY ENGINEER RUNNER (1140x30, 38 frames of 30x30 x 5 stages)
#    Stage 0: deep slate-blue fleece hoodie + laptop backpack + lanyard badge + sneakers
#    Stage 1: backpack gone (bright tech sticker/laptop energy on hoodie!)
#    Stage 2: sneakers gone (white/teal tech crew socks)
#    Stage 3: hoodie off, teal/white tech tee + lanyard badge (barefoot)
#    Stage 4: white tank top + barefoot + flying sweat
# =============================================================================

def _draw_sf_runner_frame(c: Canvas, ox: int, frame: int, stage: int) -> None:
    has_pack = (stage == 0)
    has_sneakers = (stage <= 1)
    has_socks = (stage == 2)
    has_hoodie = (stage <= 2)
    has_tee = (stage == 3)
    has_lanyard = (stage <= 3)

    thigh_l = 6.5
    shin_l = 6.5
    upper_arm_l = 4.6
    forearm_l = 4.5

    def draw_leg_ik(hx: float, hy: float, fx: float, fy: float,
                    is_front: bool, toe_pitch: float = 0.0) -> None:
        kx, ky, afx, afy = _solve_ik(hx, hy, fx, fy, thigh_l, shin_l, bend_dir=-1.0)
        pants = SF.JEANS if is_front else SF.JEANS_SH
        c.capsule(ox + hx, hy, ox + kx, ky, 1.55, pants)
        c.capsule(ox + kx, ky, ox + afx, min(28.0, afy), 1.25, pants)
        if is_front:
            c.line(ox + hx + 0.9, hy, ox + kx + 0.9, ky, SF.JEANS_HI)
        fy_cl = min(28.5, afy)
        if has_sneakers:
            shoe_col = SF.SNEAKER if is_front else SF.SNEAKER_SH
            tx = afx + 2.8
            ty = max(22.0, min(28.5, fy_cl + toe_pitch))
            c.capsule(ox + afx - 0.5, fy_cl, ox + tx, ty, 0.95, shoe_col)
            # Crisp dark outsole & teal tech swoosh stripe
            c.line(ox + afx - 0.3, min(28.0, fy_cl + 0.3), ox + tx, min(28.0, ty + 0.3), P.DEEP)
            if is_front:
                c.set(ox + int(round(afx + 1.0)), min(27, int(round(fy_cl - 0.4))), SF.TECH_TEAL)
                c.set(ox + int(round(afx + 1.9)), min(27, int(round(fy_cl - 0.3))), SF.TECH_TEAL_HI)
        elif has_socks:
            sock = SF.SOCK if is_front else SF.SOCK_SH
            c.capsule(ox + afx - 0.3, fy_cl, ox + afx + 2.3,
                      min(28.5, fy_cl + toe_pitch * 0.65), 0.9, sock)
            c.set(ox + int(round(afx)), min(27, int(round(fy_cl - 1.1))), sock)
            if is_front:
                # Teal sporty crew-sock ring band at ankle
                c.set(ox + int(round(afx)), min(27, int(round(fy_cl - 1.6))), SF.TECH_TEAL)
                c.set(ox + int(round(afx + 2.1)), min(28, int(round(fy_cl + toe_pitch * 0.5))), P.MID_LIGHT)
        else:
            skin_c = P.SKIN if is_front else P.SKIN_SHADE
            c.capsule(ox + afx - 0.3, fy_cl, ox + afx + 2.2,
                      min(28.5, fy_cl + toe_pitch * 0.6), 0.85, skin_c)
            c.set(ox + int(round(afx)), min(27, int(round(fy_cl - 1.0))), skin_c)
            if is_front:
                c.set(ox + int(round(afx + 2.1)), min(28, int(round(fy_cl))), P.SKIN_HI)

    def draw_backpack(sx: float, sy: float, hx: float, hy: float) -> None:
        # Chunky charcoal laptop backpack slung over back shoulder (stage 0 only)
        bx = max(ox + 1, int(round(ox + (sx + hx) * 0.5 - 6.6)))
        by = max(2, min(20, int(round((sy + hy) * 0.5 - 3.8))))
        c.rect(bx, by, 6, 9, SF.PACK_DK)
        c.rect(bx + 1, by + 1, 4, 7, SF.PACK)
        c.hline(bx + 1, by, 4, SF.PACK_HI)
        c.vline(bx + 1, by + 1, 6, SF.PACK_HI)
        # Front laptop zip pocket
        c.rect(bx, by + 4, 3, 4, SF.PACK_DK)
        c.set(bx + 1, by + 5, SF.TECH_TEAL_HI)  # startup sticker dot
        c.set(bx + 1, by + 6, SF.CORAL)         # second tiny sticker dot
        # Top haul loop & shoulder strap crossing chest
        c.set(bx + 3, by - 1, SF.PACK_HI)
        c.line(ox + sx - 0.8, sy + 0.2, ox + hx - 1.2, hy - 0.8, SF.PACK_DK)

    def draw_hood_bunch(sx: float, sy: float, wave: float, lift: float) -> None:
        # Bunched fleece hoodie hood tucked right behind the neck
        if not has_hoodie:
            return
        hx0 = ox + sx - 2.3
        hy0 = sy - 0.6 - min(0.8, lift * 0.15)
        c.circle(hx0, hy0, 1.9, SF.HOODIE_SH)
        c.circle(hx0 - 0.3, hy0 - 0.3, 1.3, SF.HOODIE)
        c.set(int(round(hx0 - 0.6)), int(round(hy0 - 1.2)), SF.HOODIE_HI)
        # Trailing hoodie drawstring tip when airborne
        if lift > 1.4:
            dy = math.sin(wave) * 0.8
            c.line(ox + sx + 1.4, sy + 0.2, ox + sx + 2.6, sy + 2.6 + dy, SF.HOODIE_DRAW)

    def draw_lanyard(sx: float, sy: float, wave: float, lift: float) -> None:
        if not has_lanyard:
            return
        # Diagonal teal lanyard strap from neck + swinging white ID badge card
        swing = math.sin(wave) * (0.9 + min(1.5, lift * 0.35))
        bx = ox + sx + 2.3 - min(1.2, lift * 0.2) + swing * 0.45
        by = sy + 2.8 + abs(swing) * 0.2
        c.line(ox + sx + 0.6, sy - 0.6, bx, by, SF.TECH_TEAL)
        c.set(int(round(ox + sx + 0.9)), int(round(sy + 0.4)), SF.TECH_TEAL_HI)
        ix, iy = int(round(bx)), int(round(by))
        c.rect(ix - 1, iy, 3, 3, P.DEEP)
        c.rect(ix, iy, 2, 2, SF.BADGE)
        c.set(ix, iy, SF.TECH_TEAL_HI)

    def draw_arm_ik(sx: float, sy: float, hx: float, hy: float, is_front: bool) -> None:
        ex, ey, ahx, ahy = _solve_ik(sx, sy, hx, hy, upper_arm_l, forearm_l, bend_dir=1.0)
        if has_hoodie:
            sleeve = SF.HOODIE if is_front else SF.HOODIE_SH
            cuff = SF.HOODIE_DK if is_front else P.VOID
        elif has_tee:
            # Short teal/white sleeve ending near elbow, bare forearm below
            c.capsule(ox + sx, sy, ox + ex, ey, 1.3, SF.TECH_TEAL if is_front else SF.TECH_TEAL_DK)
            c.capsule(ox + ex, ey, ox + ahx, ahy, 1.0, P.SKIN if is_front else P.SKIN_SHADE)
            if is_front:
                c.line(ox + sx + 0.5, sy - 0.2, ox + ex + 0.4, ey - 0.2, P.WHITE)
            c.circle(ox + ahx, ahy, 0.9, P.SKIN if is_front else P.SKIN_SHADE)
            return
        else:
            sleeve = P.SKIN if is_front else P.SKIN_SHADE
            cuff = None

        c.capsule(ox + sx, sy, ox + ex, ey, 1.28, sleeve)
        c.capsule(ox + ex, ey, ox + ahx, ahy, 1.08, sleeve)
        if is_front and has_hoodie:
            c.line(ox + sx + 0.5, sy - 0.2, ox + ex + 0.5, ey - 0.2, SF.HOODIE_HI)
        if cuff is not None:
            c.set(ox + int(round(ahx * 0.78 + ex * 0.22)),
                  int(round(ahy * 0.78 + ey * 0.22)), cuff)
        c.circle(ox + ahx, ahy, 0.9, P.SKIN if is_front else P.SKIN_SHADE)

    def draw_torso(hx: float, hy: float, sx: float, sy: float, wave: float) -> None:
        dx, dy = sx - hx, sy - hy
        nx, ny = -dy, dx
        ln = max(1e-4, math.hypot(nx, ny))
        nx, ny = nx / ln, ny / ln

        if has_hoodie:
            body_col = SF.HOODIE
        elif has_tee:
            body_col = SF.TECH_TEAL
        else:
            body_col = P.TANK

        poly = [
            (ox + sx + nx * 2.55, sy + ny * 2.55),
            (ox + sx - nx * 2.25, sy - ny * 2.25),
            (ox + hx - nx * 1.95, hy - ny * 1.95),
            (ox + hx + nx * 2.55, hy + ny * 2.55),
        ]
        c.polygon(poly, body_col)
        mid_x = (hx * 0.60 + sx * 0.40) + 1.25
        mid_y = (hy * 0.60 + sy * 0.40)
        c.circle(ox + mid_x, mid_y, 1.85, body_col)

        if has_hoodie:
            # Cozy fleece hoodie: lit shoulder rim, zipper track, kangaroo pocket seam
            c.line(ox + sx - 1.6, sy, ox + hx - 1.6, hy + 0.3, SF.HOODIE_HI)
            c.line(ox + sx + 1.4, sy - 0.1, ox + hx + 1.3, hy + 0.6, SF.HOODIE_DK)
            # Soft drawstring highlights
            c.set(ox + int(round(sx + 1.2)), int(round(sy + 0.4)), SF.HOODIE_DRAW)
            c.set(ox + int(round(sx + 1.6)), int(round(sy + 1.2)), SF.HOODIE_DRAW)
            # Ribbed waistband hem
            c.hline(ox + int(round(hx - 2.0)), int(round(hy + 1.1)), 5, SF.HOODIE_DK)
            # Stage 1: backpack is gone — pop a bright laptop/sticker energy emblem + sparkle!
            if stage == 1:
                cx_e = ox + int(round((sx + hx) * 0.5 + 0.3))
                cy_e = int(round((sy + hy) * 0.5 + 0.2))
                c.set(cx_e, cy_e, SF.TECH_TEAL_HI)
                c.set(cx_e + 1, cy_e, SF.AMBER_HI)
                c.set(cx_e - 1, cy_e + 1, SF.CORAL)
                # Tiny energetic floating laptop sticker spark behind shoulder
                if frame % 3 != 2:
                    c.set(ox + int(round(sx - 3.2)), int(round(sy + 0.6 + (frame % 2))), SF.CYAN_GLOW)
        elif has_tee:
            # Crisp teal/white color-block tech tee with geometric logo bar
            c.hline(ox + int(round(sx - 0.8)), int(round(sy - 0.7)), 4, P.WHITE)
            c.line(ox + sx + 0.8, sy + 0.2, ox + hx + 1.0, hy - 0.3, P.WHITE)
            c.set(ox + int(round((sx + hx) * 0.5 + 0.8)), int(round((sy + hy) * 0.5)), SF.CYAN_GLOW)
            c.line(ox + sx - 1.5, sy + 0.4, ox + hx - 1.4, hy + 0.2, SF.TECH_TEAL_HI)
            c.hline(ox + int(round(hx - 1.8)), int(round(hy + 1.0)), 5, P.BELT)
            # Subtle flapping tee hem
            flap = math.sin(wave) * 0.7
            c.line(ox + hx - 1.4, hy + 0.6, ox + hx - 3.4, hy + 1.2 + flap, SF.TECH_TEAL)
        else:
            # White ribbed tank top + bare shoulders + dark waist
            c.line(ox + sx + 1.1, sy, ox + hx + 1.4, hy, P.TANK_RIB)
            c.line(ox + sx - 0.7, sy + 0.3, ox + hx - 0.5, hy, P.TANK_RIB)
            c.circle(ox + sx + 0.2, sy + 0.6, 1.35, P.SKIN)
            c.hline(ox + int(round(hx - 1.8)), int(round(hy + 1.0)), 5, P.BELT)

    def draw_head(hx: float, hy: float, panicked: bool = False) -> None:
        c.circle(ox + hx, hy, 2.75, P.SKIN)
        c.set(ox + int(round(hx + 2.4)), int(round(hy + 0.2)), P.SKIN_HI)
        c.set(ox + int(round(hx + 1.2)), int(round(hy + 2.1)), P.SKIN_SHADE)
        # Tousled Silicon Valley engineer hairdo
        c.capsule(ox + hx - 2.3, hy - 1.6, ox + hx + 1.0, hy - 2.3, 1.1, SF.HAIR)
        c.capsule(ox + hx - 2.6, hy - 0.2, ox + hx - 1.5, hy - 1.6, 0.95, SF.HAIR)
        c.set(ox + int(round(hx - 0.3)), int(round(hy - 2.6)), SF.HAIR_HI)
        c.set(ox + int(round(hx + 1.2)), int(round(hy - 2.4)), SF.HAIR)
        if stage >= 3:
            # Wild windblown tufts streaming behind
            c.line(ox + hx - 2.4, hy - 1.6, ox + hx - 4.5, hy - 2.7, SF.HAIR)
            c.set(ox + int(round(hx - 3.6)), int(round(hy - 1.0)), SF.HAIR)
        # Stylish thin-rim glasses glint + dark eye
        c.set(ox + int(round(hx + 1.3)), int(round(hy - 0.4)), P.VOID)
        c.set(ox + int(round(hx + 2.1)), int(round(hy - 0.5)), SF.CYAN_GLOW)
        c.set(ox + int(round(hx + 0.5)), int(round(hy - 0.6)), P.DARK)
        if panicked or stage >= 2:
            c.set(ox + int(round(hx + 1.9)), int(round(hy + 1.2)), P.VOID)
        # Flying sweat droplets — big dramatic spray on stage 4!
        if stage >= 4:
            phase = frame % 3
            c.set(ox + int(round(hx - 3.3 - phase * 0.9)), int(round(hy - 2.5 - (phase % 2))), P.SWEAT)
            c.set(ox + int(round(hx - 4.8 - ((phase + 1) % 2))), int(round(hy - 0.4)), P.WHITE)
            c.set(ox + int(round(hx - 2.5)), int(round(hy - 4.1 + (phase % 2))), P.SWEAT)
            c.set(ox + int(round(hx - 5.2)), int(round(hy - 2.0 + (phase % 2))), SF.CYAN_GLOW)
        elif stage >= 2 and (frame % 4 in (0, 1)):
            c.set(ox + int(round(hx - 3.5)), int(round(hy - 2.0)), P.SWEAT)

    # ---- Slide crouch (frame 28) ----
    if frame == 28:
        hip_x, hip_y = 11.4, 24.0
        sh_x, sh_y = 8.8, 19.2
        if has_pack:
            draw_backpack(sh_x, sh_y, hip_x, hip_y)
        draw_hood_bunch(sh_x, sh_y, wave=0.4, lift=2.4)
        draw_arm_ik(sh_x, sh_y + 0.4, 4.2, 27.6, is_front=False)
        draw_leg_ik(hip_x, hip_y, 11.8, 28.3, is_front=False)
        draw_torso(hip_x, hip_y, sh_x, sh_y, wave=0.4)
        draw_lanyard(sh_x, sh_y, wave=0.4, lift=2.4)
        draw_leg_ik(hip_x + 0.6, hip_y + 0.2, 22.8, 28.1, is_front=True, toe_pitch=-0.6)
        draw_arm_ik(sh_x + 0.8, sh_y + 0.4, 15.8, 20.6, is_front=True)
        draw_head(9.6, 15.6, panicked=True)
        return

    # ---- Run cycle (0..15) ----
    if frame <= 15:
        u = frame / 16.0
        phase_rad = u * math.pi * 2.0
        bob_idx = (u * len(_RUN_BOB)) % len(_RUN_BOB)
        bi0 = int(math.floor(bob_idx))
        bi1 = (bi0 + 1) % len(_RUN_BOB)
        bf = 0.5 - 0.5 * math.cos((bob_idx - bi0) * math.pi)
        bob = _RUN_BOB[bi0] + (_RUN_BOB[bi1] - _RUN_BOB[bi0]) * bf
        lean = _RUN_LEAN[bi0] + (_RUN_LEAN[bi1] - _RUN_LEAN[bi0]) * bf

        hip_x = 13.8
        hip_y = 16.8 + bob
        sh_x = hip_x + lean
        sh_y = hip_y - 6.6
        hd_x = sh_x + 0.9
        hd_y = sh_y - 3.4
        c.circle(ox + sh_x + 0.4, sh_y - 1.2, 1.3, P.SKIN)

        ffx_o, ffy_o = _lerp_loop(_RUN_FOOT_OFFSETS, u)
        bfx_o, bfy_o = _lerp_loop(_RUN_FOOT_OFFSETS, u + 0.5)
        f_toe = -1.2 if ffx_o < -3.0 else (0.5 if ffx_o > 4.0 else 0.0)
        b_toe = -1.2 if bfx_o < -3.0 else (0.5 if bfx_o > 4.0 else 0.0)

        fhx_o, fhy_o = _lerp_loop(_RUN_HAND_OFFSETS, u + 0.5)
        bhx_o, bhy_o = _lerp_loop(_RUN_HAND_OFFSETS, u)

        if has_pack:
            draw_backpack(sh_x, sh_y, hip_x, hip_y)
        draw_hood_bunch(sh_x, sh_y, wave=phase_rad * 2.0, lift=1.6 + abs(math.sin(phase_rad)))
        draw_arm_ik(sh_x, sh_y + 0.4, sh_x + bhx_o, sh_y + bhy_o, is_front=False)
        draw_leg_ik(hip_x, hip_y, hip_x + bfx_o, hip_y + bfy_o, is_front=False, toe_pitch=b_toe)
        draw_torso(hip_x, hip_y, sh_x, sh_y, wave=phase_rad * 1.5)
        draw_lanyard(sh_x, sh_y, wave=phase_rad * 2.0, lift=1.6)
        draw_leg_ik(hip_x, hip_y, hip_x + ffx_o, hip_y + ffy_o, is_front=True, toe_pitch=f_toe)
        draw_arm_ik(sh_x + 0.3, sh_y + 0.5, sh_x + fhx_o, sh_y + fhy_o, is_front=True)
        draw_head(hd_x, hd_y)
        return

    # ---- Jump launch / ascent (16..19) ----
    if frame <= 19:
        t = (frame - 16) / 3.0
        hip_x, hip_y = 14.0, 16.5 - t * 2.0
        sh_x, sh_y = hip_x + 3.4, hip_y - 6.6
        hd_x, hd_y = sh_x + 1.0, sh_y - 3.6
        if has_pack:
            draw_backpack(sh_x, sh_y, hip_x, hip_y)
        draw_hood_bunch(sh_x, sh_y, wave=0.8 + t * 2.4, lift=1.8)
        draw_arm_ik(sh_x, sh_y + 0.3, sh_x - 5.2, sh_y + 3.8, is_front=False)
        draw_leg_ik(hip_x, hip_y, hip_x - 5.8, hip_y + 10.6 - t * 1.4, is_front=False, toe_pitch=1.0)
        draw_torso(hip_x, hip_y, sh_x, sh_y, wave=t * 2.0)
        draw_lanyard(sh_x, sh_y, wave=0.8 + t * 2.4, lift=2.2)
        draw_leg_ik(hip_x, hip_y, hip_x + 5.8, hip_y + 7.2 - t * 1.4, is_front=True, toe_pitch=0.6)
        draw_arm_ik(sh_x + 0.3, sh_y + 0.3, sh_x + 5.8, sh_y - 2.6 - t * 1.8, is_front=True)
        draw_head(hd_x, hd_y, panicked=True)
        return

    # ---- Airborne / Fall (20..26) ----
    if frame <= 26:
        t = (frame - 20) / 6.0
        wave = t * math.pi * 2.0
        hip_x, hip_y = 14.0, 15.8 + math.sin(wave) * 0.6
        sh_x, sh_y = hip_x + 1.8, hip_y - 6.5
        hd_x, hd_y = sh_x + 1.0, sh_y - 3.6
        if has_pack:
            draw_backpack(sh_x, sh_y, hip_x, hip_y)
        draw_hood_bunch(sh_x, sh_y, wave=wave * 2.0, lift=3.6)
        draw_arm_ik(sh_x, sh_y + 0.3, sh_x - 6.0, sh_y - 2.6 + math.sin(wave) * 1.4, is_front=False)
        draw_leg_ik(hip_x, hip_y, hip_x - 6.2 + math.sin(wave) * 1.2, hip_y + 9.2, is_front=False)
        draw_torso(hip_x, hip_y, sh_x, sh_y, wave=wave * 1.8)
        draw_lanyard(sh_x, sh_y, wave=wave * 2.0, lift=3.6)
        draw_leg_ik(hip_x, hip_y, hip_x + 5.6 - math.sin(wave) * 1.0, hip_y + 9.6, is_front=True)
        draw_arm_ik(sh_x + 0.3, sh_y + 0.3, sh_x + 6.2, sh_y - 3.2 - math.sin(wave) * 1.2, is_front=True)
        draw_head(hd_x, hd_y, panicked=True)
        return

    # ---- Stumble / Scramble (27, 29..37) ----
    st = (frame - 27) / 10.0
    lean = math.sin(st * math.pi) * 3.8 + 3.2
    dip = math.sin(st * math.pi) * 3.6
    hip_x, hip_y = 13.0, 17.2 + dip
    sh_x, sh_y = hip_x + lean, hip_y - 6.0
    hd_x, hd_y = sh_x + 1.2, sh_y - 3.4
    if has_pack:
        draw_backpack(sh_x, sh_y, hip_x, hip_y)
    draw_hood_bunch(sh_x, sh_y, wave=st * 8.0, lift=2.2)
    draw_arm_ik(sh_x, sh_y + 0.3, sh_x - 5.2, min(27.5, sh_y + 4.4), is_front=False)
    draw_leg_ik(hip_x, hip_y, hip_x - 5.2 + st * 2.2, 28.4, is_front=False)
    draw_torso(hip_x, hip_y, sh_x, sh_y, wave=st * 7.5)
    draw_lanyard(sh_x, sh_y, wave=st * 8.0, lift=2.2)
    draw_leg_ik(hip_x, hip_y, hip_x + 5.8, 28.4, is_front=True)
    draw_arm_ik(sh_x + 0.3, sh_y + 0.4, sh_x + 5.4, min(27.8, sh_y + 5.4), is_front=True)
    draw_head(hd_x, hd_y, panicked=True)


def make_player_stage(stage: int) -> Canvas:
    c = Canvas(1140, 30)
    for f in range(38):
        _draw_sf_runner_frame(c, f * 30, f, stage)
    return c


# =============================================================================
# 2. OBSTACLES (72x18 = 4x18x18) & OBSTACLES2 (36x18 = 2x18x18)
# =============================================================================

def make_obstacles() -> Canvas:
    c = Canvas(72, 18)

    # Frame 0: Cable-car bell post (maroon/brass stop sign + mounted brass bell)
    ox = 0
    # Heavy cast-iron base plate (bottom-aligned y=17)
    c.rect(ox + 4, 16, 10, 2, P.VOID)
    c.hline(ox + 5, 16, 8, SF.MAROON_DK)
    c.hline(ox + 6, 15, 6, P.MID_DARK)
    # Fluted maroon pole
    c.rect(ox + 7, 3, 4, 13, P.VOID)
    c.rect(ox + 8, 3, 2, 13, SF.MAROON)
    c.vline(ox + 8, 3, 13, SF.MAROON_HI)
    # Brass collar bands
    c.hline(ox + 7, 12, 4, SF.BRASS)
    c.hline(ox + 7, 6, 4, SF.BRASS)
    # Side cable-car stop sign plate
    c.rect(ox + 1, 5, 6, 5, P.VOID)
    c.rect(ox + 2, 6, 4, 3, SF.MAROON)
    c.hline(ox + 2, 6, 4, P.WHITE)
    c.set(ox + 3, 7, SF.AMBER_HI)
    c.set(ox + 4, 7, SF.BRASS)
    # Right brass bracket & gleaming hanging cable-car bell
    c.hline(ox + 11, 6, 5, SF.BRASS_DK)
    c.hline(ox + 11, 5, 4, SF.BRASS_HI)
    c.rect(ox + 12, 7, 4, 3, SF.BRASS)
    c.hline(ox + 11, 10, 6, SF.BRASS_HI)
    c.hline(ox + 12, 10, 4, SF.BRASS_DK)
    c.set(ox + 13, 8, SF.BRASS_HI)
    c.set(ox + 14, 11, P.VOID)  # bell clapper
    # Ornate finial ball atop pole
    c.circle(ox + 9.0, 2.0, 1.8, SF.BRASS)
    c.set(ox + 8, 1, SF.BRASS_HI)

    # Frame 1: Sleek EV charger pillar with glowing cyan ring & coiled cable
    ox = 18
    # Dark steel curb pedestal (y=17)
    c.rect(ox + 3, 16, 12, 2, P.VOID)
    c.hline(ox + 4, 16, 10, P.MID)
    # Sleek matte-white/slate rounded pillar
    c.rect(ox + 4, 2, 9, 14, P.VOID)
    c.rect(ox + 5, 3, 7, 13, SF.BODY_WHT)
    c.vline(ox + 5, 3, 13, P.WHITE)
    c.vline(ox + 11, 3, 13, SF.BODY_SH)
    c.hline(ox + 5, 2, 7, P.MID_LIGHT)
    # Dark touchscreen display
    c.rect(ox + 6, 5, 5, 4, P.DEEP)
    c.hline(ox + 7, 6, 3, SF.CYAN_GLOW)
    c.set(ox + 7, 7, SF.TECH_TEAL)
    # Glowing cyan status light strip / ring
    c.hline(ox + 6, 10, 5, SF.CYAN_DK)
    c.hline(ox + 7, 10, 3, SF.CYAN_GLOW)
    c.set(ox + 8, 10, P.WHITE)
    # Lower bolt accent
    c.rect(ox + 7, 12, 3, 2, SF.CARBON)
    c.set(ox + 8, 12, SF.CYAN_GLOW)
    # Coiled charging cable & nozzle holster on right side
    c.vline(ox + 13, 6, 7, P.VOID)
    c.vline(ox + 14, 7, 5, SF.CARBON)
    c.set(ox + 15, 8, SF.CARBON_HI)
    c.set(ox + 15, 11, SF.CARBON_HI)
    c.hline(ox + 13, 13, 3, SF.CARBON_DK)
    c.rect(ox + 13, 4, 3, 3, SF.CARBON_HI)
    c.set(ox + 14, 4, SF.CYAN_GLOW)

    # Frame 2: Mini coffee trike (wooden espresso cart, teal/cream awning, spoked wheels)
    ox = 36
    # Striped teal & cream awning canopy
    c.rect(ox + 1, 2, 16, 4, P.VOID)
    for ax in range(2, 16):
        stripe = ((ax - 2) // 2) % 2 == 0
        col = SF.TECH_TEAL if stripe else P.WHITE
        c.vline(ox + ax, 3, 2, col)
        c.set(ox + ax, 2, SF.TECH_TEAL_HI if stripe else P.BRIGHT)
    # Thin dark awning poles
    c.vline(ox + 2, 5, 5, P.DEEP)
    c.vline(ox + 15, 5, 5, P.DEEP)
    # Tiny brass espresso machine & oat latte cup on counter
    c.rect(ox + 4, 6, 4, 4, P.DARK)
    c.hline(ox + 4, 6, 4, SF.BRASS_HI)
    c.set(ox + 6, 8, SF.BRASS)
    c.rect(ox + 10, 7, 3, 3, SF.LATTE_FOAM)
    c.hline(ox + 10, 8, 3, SF.SLEEVE)
    # Wooden cart body
    c.rect(ox + 2, 9, 13, 6, P.VOID)
    c.rect(ox + 3, 10, 11, 4, SF.WOOD)
    c.hline(ox + 3, 10, 11, SF.WOOD_HI)
    c.hline(ox + 3, 13, 11, SF.WOOD_DK)
    c.hline(ox + 6, 11, 5, P.WHITE)  # small chalk menu badge
    # Push handlebar on right
    c.line(ox + 15, 11, ox + 17, 9, P.DEEP)
    c.set(ox + 17, 9, SF.BRASS_HI)
    # Front & rear spoked bicycle wheels (bottom at y=17)
    for wx in (4.5, 13.5):
        c.circle(ox + wx, 15.0, 2.7, P.VOID)
        c.circle(ox + wx, 15.0, 1.5, P.MID_LIGHT)
        c.set(ox + int(round(wx)), 15, P.WHITE)

    # Frame 3: Folded electric scooter (compact charcoal/teal A-frame silhouette)
    ox = 54
    # Horizontal deck rail resting near ground
    c.rect(ox + 3, 13, 12, 3, P.VOID)
    c.hline(ox + 4, 13, 10, SF.CARBON_HI)
    c.hline(ox + 4, 14, 10, SF.TECH_TEAL)
    c.hline(ox + 5, 14, 3, SF.CYAN_GLOW)
    # Folded angled stem leaning back across deck
    c.line(ox + 14, 13, ox + 6, 5, P.VOID)
    c.line(ox + 13, 12, ox + 6, 5, SF.CARBON_HI)
    c.line(ox + 12, 12, ox + 6, 6, SF.CARBON)
    # T-bar handlebar grips & bright LED headlight pixel
    c.rect(ox + 3, 3, 5, 2, P.VOID)
    c.hline(ox + 4, 3, 3, SF.TECH_TEAL_HI)
    c.set(ox + 7, 4, SF.CYAN_GLOW)
    # Small kickstand near middle
    c.line(ox + 9, 15, ox + 8, 17, P.DARK)
    # Compact solid rubber wheels (bottom y=17)
    for wx in (4.0, 14.0):
        c.circle(ox + wx, 15.5, 2.2, P.VOID)
        c.circle(ox + wx, 15.5, 1.0, P.MID_LIGHT)
        c.set(ox + int(round(wx)), 15, P.WHITE)
    return c


def make_obstacles2() -> Canvas:
    c = Canvas(36, 18)

    # Frame 0: Bay-fog warning sign (diamond amber sign with swirling fog waves)
    ox = 0
    # Steel post & bolted street plate (y=17)
    c.rect(ox + 5, 16, 8, 2, P.VOID)
    c.hline(ox + 6, 16, 6, P.MID)
    c.rect(ox + 8, 10, 2, 7, P.VOID)
    c.vline(ox + 8, 10, 7, P.MID_LIGHT)
    # Diamond hazard sign outline & amber face
    cx, cy = ox + 9, 6
    diamond_outer = [(cx, cy - 6), (cx + 6, cy), (cx, cy + 6), (cx - 6, cy)]
    diamond_inner = [(cx, cy - 5), (cx + 5, cy), (cx, cy + 5), (cx - 5, cy)]
    c.polygon(diamond_outer, P.VOID)
    c.polygon(diamond_inner, SF.AMBER)
    c.line(cx, cy - 5, cx - 5, cy, SF.AMBER_HI)
    c.line(cx, cy - 5, cx + 4, cy - 1, SF.AMBER_HI)
    c.line(cx, cy + 5, cx + 5, cy, SF.AMBER_DK)
    # Stylized dark/slate horizontal bay-fog bands inside diamond
    c.hline(cx - 2, cy - 2, 4, P.DEEP)
    c.hline(cx - 3, cy, 6, P.VOID)
    c.hline(cx - 2, cy + 1, 5, SF.FOG_DK)
    c.hline(cx - 1, cy + 3, 3, P.DEEP)
    # Tiny crisp white highlight wisp
    c.set(cx - 1, cy - 1, P.WHITE)
    c.set(cx + 1, cy - 1, P.WHITE)

    # Frame 1: Slatted wooden sourdough bakery crate with crusty loaves
    ox = 18
    # Two scored golden sourdough boules peeking over the crate rim
    c.circle(ox + 6.5, 6.0, 3.6, SF.CRUST_DK)
    c.circle(ox + 6.5, 5.7, 2.8, SF.CRUST)
    c.set(ox + 5, 4, SF.CRUST_HI)
    c.set(ox + 6, 4, SF.FLOUR)
    c.set(ox + 7, 5, SF.FLOUR)
    c.circle(ox + 12.0, 6.8, 3.3, SF.CRUST_DK)
    c.circle(ox + 12.0, 6.5, 2.5, SF.CRUST)
    c.set(ox + 11, 5, SF.CRUST_HI)
    c.set(ox + 12, 5, SF.FLOUR)
    c.set(ox + 13, 6, SF.CRUST_DK)
    # Heavy wooden crate box (bottom-aligned y=17)
    c.rect(ox + 1, 8, 16, 10, P.VOID)
    c.rect(ox + 2, 9, 14, 8, SF.WOOD)
    c.hline(ox + 2, 9, 14, SF.WOOD_HI)
    c.hline(ox + 2, 16, 14, SF.WOOD_DK)
    # Horizontal slat gaps
    c.hline(ox + 2, 11, 14, SF.WOOD_DK)
    c.hline(ox + 2, 14, 14, SF.WOOD_DK)
    # Vertical corner braces
    c.vline(ox + 3, 9, 8, SF.WOOD_HI)
    c.vline(ox + 14, 9, 8, SF.WOOD_DK)
    # Stenciled red/cream SF bakery stripe on center slat
    c.hline(ox + 5, 12, 8, P.WHITE)
    c.hline(ox + 6, 12, 6, SF.GG_RED)
    c.set(ox + 8, 13, SF.WOOD_DK)
    c.set(ox + 10, 13, SF.WOOD_DK)
    return c


# =============================================================================
# 3. FLIGHT PICKUP (36x12 = 3 frames of 12x12)
#    0: Oat latte cup
#    1: Hexagonal laptop sticker badge
#    2: Tiny Golden Gate red arch icon
# =============================================================================

def make_flight_pickup() -> Canvas:
    c = Canvas(36, 12)
    pal = {
        # Oat latte cup
        "K": P.DEEP, "F": SF.LATTE_FOAM, "L": SF.LATTE, "W": P.WHITE,
        "S": SF.SLEEVE, "s": SF.WOOD_DK, "E": SF.WOOD_HI,
        # Laptop sticker badge
        "D": SF.CARBON_DK, "T": SF.TECH_TEAL, "t": SF.TECH_TEAL_HI,
        "C": SF.CORAL, "A": SF.AMBER_HI, "B": SF.CYAN_GLOW,
        # Golden Gate icon
        "R": SF.GG_RED, "r": SF.GG_RED_HI, "d": SF.GG_RED_DK,
        "U": SF.WATER, "u": SF.CYAN_GLOW, "G": SF.FOG,
    }
    latte = [
        "....FFFF....",
        "..KFFLLFFK..",
        "..KWWWWWWK..",
        "...KWWWWK...",
        "...KEEEsK...",
        "...KSSSsK...",
        "...KSSWsK...",
        "...KSSSsK...",
        "...KWWWWK...",
        "....KWWK....",
        "....KKKK....",
        "............",
    ]
    sticker = [
        "....WWWW....",
        "..WWDDDDWW..",
        ".WDTTTTTTDW.",
        ".WDTtBBtTDW.",
        ".WDtWTTWtDW.",
        ".WDWTTTTWDW.",
        ".WDtWAAWtDW.",
        ".WDTCttCTDW.",
        ".WDCCCCCCDW.",
        "..WWDDDDWW..",
        "....WWWW....",
        "............",
    ]
    golden_gate = [
        "............",
        "..rR....rR..",
        "..rR....rR..",
        ".rrR....rrR.",
        "r.rR.GG.rR.r",
        "R.rRrRRrrR.R",
        "RdrRrRRrrRdR",
        "rrrrrrrrrrrr",
        "dRRdRRRRdRRd",
        "..rR....rR..",
        "uUUUUUUUUUUU",
        "UUUUUUUUUUUU",
    ]
    _stamp_map(c, 0, 0, latte, pal)
    _stamp_map(c, 12, 0, sticker, pal)
    _stamp_map(c, 24, 0, golden_gate, pal)
    return c


# =============================================================================
# 4. FLIGHT GLIDERS (36x22)
#    Sleek quad-rotor delivery drone glider wings (facing right)
# =============================================================================

def make_flight_coat_wing() -> Canvas:
    """Primary sleek quad-rotor delivery drone glider wing (white/carbon/cyan)."""
    c = Canvas(36, 22)
    pal = {
        "K": SF.CARBON_DK, "D": SF.CARBON, "H": SF.CARBON_HI,
        "W": SF.BODY_WHT, "S": SF.BODY_SH, "P": P.WHITE,
        "C": SF.CYAN_GLOW, "T": SF.TECH_TEAL, "t": SF.CYAN_DK,
        "R": SF.GG_RED, "r": SF.GG_RED_HI,
    }
    rows = [
        "....................................",
        "....KKKKKKK........KKKKKKK..........",
        "..KKCCCCCCCKK.KK.KKCCCCCCCKK........",
        "..KHHHHHHHHKKKKKKKHHHHHHHHKK........",
        "....KKKKKKHWWWWWWWWWHKKKKKK.........",
        "........KKHWPWWWWWWWWHKK............",
        "......KKDDHWWPPPPPPPPWHDDKK.........",
        ".....KDDHWWWWTTTTTTTTTWWWHDDK.......",
        "....KDDHWWWWTTCCCCCCCTTWWWHHHDK.....",
        "...KDDHWWWWWWWWPPPPPPPPPWWWWWHDKK...",
        "..KDDHWWWWWWWWWWWWWWWWWWWWWCCWWDK...",
        "...KDDHSSSSSSSSSSSSSSSSSSSSSTSSDK...",
        "....KKKKDDDDDrrRRRRrrDDDDDDKKKKK....",
        ".......KHHHHHrrrrrrrrHHHHHK.........",
        "....KKKDDHHKKKDDDDDDKKKHHDDKKK......",
        "..KKCCCCCCCCKK..KK..KKCCCCCCCCKK....",
        "..KHHHHHHHHHKK......KKHHHHHHHHHK....",
        "....KKKKKKKK..........KKKKKKKK......",
        "....................................",
        "....................................",
        "....................................",
        "....................................",
    ]
    _stamp_map(c, 0, 0, rows, pal)
    return c


def make_flight_paper_plane() -> Canvas:
    """Express swept-wing quad-rotor delivery drone glider (carbon/teal/orange fin)."""
    c = Canvas(36, 22)
    pal = {
        "K": SF.CARBON_DK, "D": SF.CARBON, "H": SF.CARBON_HI,
        "W": SF.BODY_WHT, "S": SF.BODY_SH, "P": P.WHITE,
        "C": SF.CYAN_GLOW, "T": SF.TECH_TEAL, "t": SF.TECH_TEAL_HI,
        "R": SF.GG_RED, "r": SF.GG_RED_HI,
    }
    rows = [
        "....................................",
        "...KKK..............................",
        "..KrrRK.............................",
        "..KrrRKKKK..........................",
        "..KDDHHHHHKK..KKKKKK................",
        "..KDDHWWWWKKKCCCCCCCKK..............",
        "...KDDHWWWWWWHHHHHHHHKK.............",
        "....KDDHWWWWWWWWWWWWDDKKK...........",
        ".....KDDHWWPPPPTTTTTWWWDKKK.........",
        "......KDDHWWPPTTtttttTWWWDDKKK......",
        "......KDDHWWWWWWPPPPPPWWWWWCWDKK....",
        "......KDDHWWWWWWWWWWWWWWWWCCCWDK....",
        ".....KDDHSSSTTTTTTTTTTTSSSSSTDK.....",
        "....KDDHHSSSSSSSSSSSSSSSSSSDDKK.....",
        "...KDDHHHHKKKKDDDDDDDDKKKKKKK.......",
        "..KHHHHHKK..KKCCCCCCCCKK............",
        "..KDDDDK....KHHHHHHHHHKK............",
        "...KKKK.......KKKKKKKK..............",
        "....................................",
        "....................................",
        "....................................",
        "....................................",
    ]
    _stamp_map(c, 0, 0, rows, pal)
    return c


# =============================================================================
# 5. SEAMLESS SAN FRANCISCO SKYLINES
#    background-trimmed.png (480x48, BG_SKYLINE_BASE = #868696)
#    midground1-trimmed.png & midground2-trimmed.png (480x97, MID_SKYLINE_BASE = #646A7D)
# =============================================================================

def _fade_skyline_bottom(c: Canvas, base_rgba: RGBA, fade_h: int) -> None:
    h = c.height
    for yy in range(fade_h):
        t = yy / max(1, fade_h - 1)
        y = h - fade_h + yy
        for xx in range(c.width):
            cur = c.px[xx, y]
            if cur[3] > 0:
                c.px[xx, y] = lerp_color(cur, base_rgba, t * t)
            elif yy >= fade_h - 2:
                c.px[xx, y] = base_rgba
    for xx in range(c.width):
        c.px[xx, h - 1] = base_rgba


def _draw_gg_tower(c: Canvas, cx: int, deck_y: int, top_y: int, col: RGBA) -> None:
    """Art-Deco stepped suspension tower of the Golden Gate Bridge."""
    hi = shade(col, 16)
    dk = shade(col, -16)
    # Concrete base pier fading into bay fog
    _wrap_rect(c, cx - 7, deck_y + 1, 15, c.height - deck_y - 1, shade(col, -6))
    # Stepped vertical steel twin legs rising from deck to top_y
    leg_offsets = (-4, 3)
    for lx in leg_offsets:
        _wrap_rect(c, cx + lx, top_y, 2, deck_y - top_y + 1, col)
        _wrap_vline(c, cx + lx, top_y, deck_y - top_y + 1, hi)
        _wrap_vline(c, cx + lx + 1, top_y, deck_y - top_y + 1, dk)
    # Art-Deco outer setback shoulders (wider near deck, tapering near top)
    for tier_y, spread in ((deck_y - 10, 5), (deck_y - 4, 6)):
        if tier_y > top_y + 4:
            _wrap_vline(c, cx - spread, tier_y, deck_y - tier_y + 1, dk)
            _wrap_vline(c, cx + spread, tier_y, deck_y - tier_y + 1, col)
    # Four iconic horizontal Art-Deco portal cross-braces
    span_h = deck_y - top_y
    for frac in (0.14, 0.36, 0.58, 0.78):
        by = int(round(top_y + span_h * frac))
        _wrap_rect(c, cx - 3, by, 7, 2, col)
        _wrap_hline(c, cx - 3, by, 7, hi)
    # Decorative saddle caps on top of each tower leg
    _wrap_rect(c, cx - 5, top_y - 1, 3, 2, hi)
    _wrap_rect(c, cx + 3, top_y - 1, 3, 2, hi)
    _wrap_set_y = max(0, top_y - 2)
    c.set((cx - 4) % c.width, _wrap_set_y, shade(col, 24))
    c.set((cx + 4) % c.width, _wrap_set_y, shade(col, 24))


def _draw_catenary_cable(c: Canvas, x0: int, y0: int, x1: int, y1: int,
                         sag_y: float, deck_y: int, col: RGBA, suspender_step: int = 8) -> None:
    """Draw a parabolic suspension cable between two towers plus vertical suspenders."""
    span = x1 - x0
    if span <= 0:
        return
    hi = shade(col, 14)
    sus_col = with_alpha(shade(col, -6), 165)
    prev_y = None
    for i in range(span + 1):
        t = i / span
        x = (x0 + i) % c.width
        # Parabola hitting y0/y1 at ends and dipping smoothly to sag_y at t=0.5
        base_y = y0 + (y1 - y0) * t
        drop = 4.0 * t * (1.0 - t) * (sag_y - (y0 + y1) * 0.5)
        y = int(round(base_y + drop))
        if prev_y is not None:
            _wrap_line(c, x0 + i - 1, prev_y, x0 + i, y, col)
        else:
            c.set(x, y, col)
        c.set(x, max(0, y - 1), hi)
        if 4 <= i <= span - 4 and i % suspender_step == 0 and y < deck_y:
            _wrap_vline(c, x, y + 1, deck_y - y - 1, sus_col)
        prev_y = y


def make_background_skyline() -> Canvas:
    """Seamless 480x48 SF skyline: Golden Gate Bridge + Transamerica Pyramid + fog banks."""
    w, h = 480, 48
    c = Canvas(w, h)
    rng = random.Random(415)

    # Distant muted hills / Marin Headlands silhouette wrapping smoothly
    for x in range(w):
        ang = (x / w) * math.tau
        hill = (
            math.sin(ang * 2.0 + 0.5) * 4.5
            + math.cos(ang * 3.0 - 0.8) * 2.5
            + math.sin(ang * 5.0 + 1.2) * 1.2
        )
        top = int(round(36 + hill))
        col = shade(BG_SKYLINE_BASE, -6)
        _wrap_vline(c, x, top, h - top, col)
        c.set(x, top, shade(col, 10))

    # Distant downtown skyline cluster around Transamerica Pyramid (x=280..445)
    downtown_blocks = [
        (282, 18, 22), (298, 22, 30), (318, 16, 25),
        (366, 20, 26), (384, 18, 32), (400, 22, 24), (420, 18, 19),
    ]
    for tx, bw, bh in downtown_blocks:
        top = h - bh
        col = shade(BG_SKYLINE_BASE, rng.randint(-6, 6))
        _wrap_rect(c, tx, top, bw, bh, col)
        _wrap_hline(c, tx, top, bw, shade(col, 14))
        _wrap_vline(c, tx, top, bh, shade(col, 8))
        _wrap_vline(c, tx + bw - 1, top, bh, shade(col, -10))

    # Rounded SF high-rise accent (subtle Salesforce-inspired dome at x=393)
    dome_col = shade(BG_SKYLINE_BASE, 4)
    _wrap_rect(c, 386, 14, 14, h - 14, dome_col)
    _wrap_poly(c, [(386, 14), (389, 8), (393, 6), (397, 8), (400, 14)], dome_col)
    _wrap_line(c, 386, 14, 393, 6, shade(dome_col, 18))
    _wrap_vline(c, 399, 14, h - 14, shade(dome_col, -12))

    # --- Landmark 1: Transamerica Pyramid (centered x=348) ---
    pyr_col = shade(BG_SKYLINE_BASE, 5)
    _wrap_poly(c, [(334, h), (347, 4), (349, 4), (362, h)], pyr_col)
    # Crisp lit left facet & shaded right facet
    _wrap_poly(c, [(334, h), (347, 4), (348, 4), (348, h)], shade(pyr_col, 12))
    _wrap_poly(c, [(349, 4), (362, h), (355, h)], shade(pyr_col, -10))
    # Signature twin side elevator wings!
    _wrap_rect(c, 336, 16, 4, 22, shade(pyr_col, -4))
    _wrap_hline(c, 336, 16, 4, shade(pyr_col, 16))
    _wrap_rect(c, 356, 16, 4, 22, shade(pyr_col, -12))
    _wrap_hline(c, 356, 16, 4, shade(pyr_col, 10))
    # Luminous glass crown & needle spire
    _wrap_poly(c, [(346, 9), (348, 3), (350, 9)], shade(BG_SKYLINE_BASE, 22))
    _wrap_vline(c, 348, 0, 5, shade(BG_SKYLINE_BASE, 26))
    # Horizontal window bands down the pyramid
    for wy in range(13, h - 10, 4):
        half_w = max(2, int(round((wy - 4) * 0.28)))
        _wrap_hline(c, 348 - half_w + 1, wy, half_w * 2 - 1, shade(pyr_col, -8))

    # Distant Coit Tower silhouette on Telegraph Hill (centered x=456)
    coit_col = shade(BG_SKYLINE_BASE, -2)
    _wrap_rect(c, 452, 22, 9, h - 22, coit_col)
    _wrap_rect(c, 454, 18, 5, 4, shade(coit_col, 6))
    _wrap_hline(c, 452, 22, 9, shade(coit_col, 16))
    _wrap_vline(c, 452, 22, h - 22, shade(coit_col, 10))

    # --- Landmark 2: Iconic Golden Gate Bridge (spanning x=10..274) ---
    deck_y = 33
    tower1_x = 76
    tower2_x = 204
    tower_top_y = 5
    bridge_col = shade(BG_SKYLINE_BASE, -8)

    # Sweeping main suspension cables: left anchorage -> tower1 -> main center span -> tower2 -> right anchorage
    _draw_catenary_cable(c, 10, deck_y, tower1_x - 3, tower_top_y, 26.0, deck_y, bridge_col, suspender_step=9)
    _draw_catenary_cable(c, tower1_x + 4, tower_top_y, tower2_x - 3, tower_top_y, 31.0, deck_y, bridge_col, suspender_step=8)
    _draw_catenary_cable(c, tower2_x + 4, tower_top_y, 272, deck_y, 26.0, deck_y, bridge_col, suspender_step=9)

    # Horizontal roadway truss deck (ending cleanly at left/right concrete anchorages)
    _wrap_rect(c, 10, deck_y, 266, 3, shade(bridge_col, -6))
    _wrap_hline(c, 10, deck_y, 266, shade(BG_SKYLINE_BASE, 16))
    _wrap_hline(c, 10, deck_y + 2, 266, shade(bridge_col, -12))
    # Concrete cable anchorages flanking the bridge span
    _wrap_rect(c, 6, deck_y - 1, 7, h - deck_y + 1, shade(bridge_col, -4))
    _wrap_hline(c, 6, deck_y - 1, 7, shade(BG_SKYLINE_BASE, 16))
    _wrap_rect(c, 268, deck_y - 1, 7, h - deck_y + 1, shade(bridge_col, -4))
    _wrap_hline(c, 268, deck_y - 1, 7, shade(BG_SKYLINE_BASE, 16))

    # Twin stepped Art-Deco suspension towers
    _draw_gg_tower(c, tower1_x, deck_y, tower_top_y, bridge_col)
    _draw_gg_tower(c, tower2_x, deck_y, tower_top_y, bridge_col)

    # Sparse distant atmospheric window glints on downtown blocks
    win_hi = with_alpha(P.BRIGHT, 56)
    win_dk = with_alpha(P.DEEP, 40)
    for wy in range(18, h - 10, 4):
        for wx in range(282, 444, 3):
            if c.px[wx, wy][3] == 0:
                continue
            roll = hash2d(wx, wy, 415) % 15
            if roll == 0:
                c.set(wx, wy, win_hi)
            elif roll == 1:
                c.set(wx, wy, win_dk)

    # Signature drifting San Francisco fog bank contours hugging lower skyline & piers
    fog_hi = with_alpha(shade(BG_SKYLINE_BASE, 22), 165)
    fog_mid = with_alpha(shade(BG_SKYLINE_BASE, 12), 145)
    _wrap_dither_band(c, y_center=39.5, thickness=4.8, col=fog_mid, seed=11, phase=0.4, amp=2.2, freq=2)
    _wrap_dither_band(c, y_center=42.5, thickness=3.6, col=fog_hi, seed=29, phase=1.9, amp=1.8, freq=3)

    _fade_skyline_bottom(c, BG_SKYLINE_BASE, fade_h=8)
    return c


def _draw_bay_window(c: Canvas, bx: int, by: int, bw: int, bh: int,
                     base: RGBA, window_alpha: int, seed: int) -> None:
    """Three-sided protruding Victorian bay window with lit/shaded facets."""
    face_hi = shade(base, 14)
    face_mid = shade(base, 5)
    face_sh = shade(base, -12)
    win_lit = with_alpha(P.BRIGHT, window_alpha)
    win_warm = with_alpha(P.GLASS_LIT_WARM, int(window_alpha * 0.85))
    win_dk = with_alpha(P.DEEP, int(window_alpha * 0.95))

    # Top cornice cap & lower sill apron
    _wrap_hline(c, bx - 1, by, bw + 2, shade(base, 24))
    _wrap_hline(c, bx, by + 1, bw, shade(base, -14))
    _wrap_rect(c, bx, by + 2, bw, bh - 2, face_mid)
    _wrap_vline(c, bx, by + 2, bh - 2, face_hi)
    _wrap_vline(c, bx + bw - 1, by + 2, bh - 2, face_sh)
    _wrap_hline(c, bx, by + bh, bw, shade(base, 18))

    # Three crisp vertical sash panes across the bay
    pane_w = max(2, (bw - 4) // 3)
    for i in range(3):
        px = bx + 1 + i * (pane_w + 1)
        if px + pane_w > bx + bw - 1:
            break
        roll = hash2d(px, by, seed) % 9
        if roll == 0:
            wcol = win_warm
        elif roll in (1, 2):
            wcol = win_lit
        else:
            wcol = win_dk
        _wrap_rect(c, px, by + 3, pane_w, max(3, bh - 5), wcol)
        # Mid-sash horizontal divider bar
        _wrap_hline(c, px, by + 3 + max(1, (bh - 5) // 2), pane_w, shade(base, -14))


def _draw_victorian_house(c: Canvas, tx: int, bw: int, top: int, h: int,
                          base: RGBA, roof_style: int, seed: int, window_alpha: int) -> None:
    """One Painted Lady Victorian townhouse with gable/turret/parapet & bay windows."""
    bh = h - top
    # Main clapboard facade body
    _wrap_rect(c, tx, top, bw, bh, base)
    # Subtle horizontal clapboard siding grooves
    for sy in range(top + 4, h - 12, 3):
        _wrap_hline(c, tx + 1, sy, bw - 2, shade(base, -4))

    # Corner vertical trim pilasters
    _wrap_vline(c, tx, top, bh, shade(base, 12))
    _wrap_vline(c, tx + bw - 1, top, bh, shade(base, -14))

    # --- Stepped Roofline Styles ---
    cornice_hi = shade(base, 24)
    cornice_dk = shade(base, -16)
    mid_x = tx + bw // 2

    if roof_style == 0:
        # Classic peaked Queen Anne hillside gable + finial spire
        peak_h = min(14, max(8, bw // 2))
        _wrap_poly(c, [(tx - 1, top), (mid_x, top - peak_h), (tx + bw, top)], shade(base, 4))
        _wrap_line(c, tx - 1, top, mid_x, top - peak_h, cornice_hi)
        _wrap_line(c, mid_x, top - peak_h, tx + bw, top, cornice_dk)
        _wrap_vline(c, mid_x, top - peak_h - 4, 4, cornice_hi)
        # Tiny round attic gable vent / window
        _wrap_rect(c, mid_x - 1, top - peak_h // 2, 3, 3, shade(base, -18))
        c.set(mid_x % c.width, top - peak_h // 2 + 1, with_alpha(P.BRIGHT, window_alpha))
    elif roof_style == 1:
        # Ornate bracketed Italianate flat parapet + stepped crest
        _wrap_rect(c, tx - 1, top - 3, bw + 2, 3, shade(base, -4))
        _wrap_hline(c, tx - 1, top - 3, bw + 2, cornice_hi)
        _wrap_hline(c, tx, top, bw, cornice_dk)
        # Decorative cornice brackets
        for bx in range(tx + 2, tx + bw - 2, 4):
            _wrap_vline(c, bx, top + 1, 2, cornice_hi)
        # Center stepped crest pediment
        cw_ped = max(8, bw // 2)
        _wrap_rect(c, mid_x - cw_ped // 2, top - 7, cw_ped, 4, shade(base, 2))
        _wrap_hline(c, mid_x - cw_ped // 2, top - 7, cw_ped, cornice_hi)
        _wrap_rect(c, mid_x - 2, top - 10, 4, 3, shade(base, 8))
    else:
        # Iconic Queen Anne corner witch-hat turret + side parapet!
        _wrap_rect(c, tx, top - 2, bw, 2, shade(base, -6))
        _wrap_hline(c, tx, top - 2, bw, cornice_hi)
        tw = min(12, max(8, bw // 2))
        turret_x = tx + (0 if seed % 2 == 0 else bw - tw)
        _wrap_rect(c, turret_x, top - 4, tw, 12, shade(base, 6))
        _wrap_vline(c, turret_x, top - 4, 12, cornice_hi)
        _wrap_vline(c, turret_x + tw - 1, top - 4, 12, cornice_dk)
        t_mid = turret_x + tw // 2
        cone_h = 11
        _wrap_poly(c, [(turret_x - 1, top - 4), (t_mid, top - 4 - cone_h), (turret_x + tw, top - 4)],
                   shade(base, -8))
        _wrap_line(c, turret_x - 1, top - 4, t_mid, top - 4 - cone_h, cornice_hi)
        _wrap_vline(c, t_mid, top - 4 - cone_h - 3, 3, cornice_hi)

    # Small side chimney on selected houses
    if seed % 3 == 0 and bw >= 20:
        ch_x = tx + (bw - 5 if roof_style == 2 and seed % 2 == 0 else 2)
        _wrap_rect(c, ch_x, top - 8, 4, 8, shade(base, -10))
        _wrap_hline(c, ch_x - 1, top - 8, 6, cornice_hi)

    # --- Stacked Projecting Bay Windows ---
    bay_w = min(14, max(9, bw - 8))
    bay_x = tx + (bw - bay_w) // 2
    for row_i, wy in enumerate(range(top + 7, h - 22, 16)):
        _draw_bay_window(c, bay_x, wy, bay_w, 11, base, window_alpha, seed + row_i * 13)

    # Lower Victorian stoop stairs hint at base
    if h - 18 > top + 20:
        _wrap_rect(c, tx + 2, h - 18, 6, 8, shade(base, -16))
        _wrap_hline(c, tx + 2, h - 18, 6, shade(base, 14))
        for sy in range(h - 15, h - 10, 2):
            _wrap_hline(c, tx + 2, sy, 6, shade(base, 8))


def _make_midground_sf(seed: int, window_alpha: int, hill_phase: float,
                       hill_amp: float) -> Canvas:
    w, h = 480, 97
    c = Canvas(w, h)
    rng = random.Random(seed)

    # Generate narrow Painted Ladies Victorian row summing to exactly 480px.
    x = 0
    houses: list[Tuple[int, int]] = []
    while x < w:
        bw = rng.randint(18, 28)
        if x + bw > w:
            bw = w - x
            if bw < 15 and houses:
                px, pbw = houses.pop()
                houses.append((px, pbw + bw))
                break
        houses.append((x, bw))
        x += bw

    for idx, (tx, bw) in enumerate(houses):
        cx = tx + bw * 0.5
        # Iconic rolling San Francisco hillside contour stepping rooftops rhythmically!
        ang = (cx / w) * math.tau * 2.0 + hill_phase
        slope = math.sin(ang) * hill_amp + math.cos(ang * 0.5 + 0.6) * (hill_amp * 0.45)
        jitter = rng.randint(-3, 4)
        top = int(round(max(18, min(52, 34 + slope + jitter))))

        # Neutral cool-slate tones strictly matching base midground luminance (80..160, mean ~107).
        # Very subtle ±3 RGB shifts differentiate neighboring Painted Ladies gracefully.
        hue_shift = ((idx % 4) - 1.5) * 2.0
        base = (
            max(0, min(255, MID_SKYLINE_BASE[0] + rng.randint(-6, 7) + int(round(hue_shift)))),
            max(0, min(255, MID_SKYLINE_BASE[1] + rng.randint(-6, 7))),
            max(0, min(255, MID_SKYLINE_BASE[2] + rng.randint(-6, 7) - int(round(hue_shift)))),
            255,
        )
        roof_style = (idx + seed) % 3
        _draw_victorian_house(c, tx, bw, top, h, base, roof_style, seed + idx * 7, window_alpha)

    # Subtle hillside fog wisps drifting softly behind the lower base
    fog_soft = with_alpha(shade(MID_SKYLINE_BASE, 16), 72)
    _wrap_dither_band(c, y_center=h - 14.0, thickness=5.5, col=fog_soft, seed=seed + 3,
                      phase=hill_phase, amp=2.6, freq=2)

    _fade_skyline_bottom(c, MID_SKYLINE_BASE, fade_h=12)
    return c


def make_midground1() -> Canvas:
    return _make_midground_sf(seed=307, window_alpha=88, hill_phase=0.3, hill_amp=10.0)


def make_midground2() -> Canvas:
    return _make_midground_sf(seed=823, window_alpha=102, hill_phase=2.1, hill_amp=11.5)


# =============================================================================
# 6. BOMB (40x80 = 1x2 vertical grid of 40x40)
#    Giant red/grey Golden Gate bridge rivet buoy / cable drum!
#    Top frame (0..39):    plummeting angled riveted red/grey cable drum
#    Bottom frame (40..79): slammed into rooftop with unraveling cables & sparks
# =============================================================================

def _draw_rotated_rect(c: Canvas, cx: float, cy: float, angle: float,
                       u0: float, v0: float, u1: float, v1: float, col: RGBA) -> None:
    ca, sa = math.cos(angle), math.sin(angle)
    corners = [(u0, v0), (u1, v0), (u1, v1), (u0, v1)]
    pts = [(cx + u * ca - v * sa, cy + u * sa + v * ca) for u, v in corners]
    c.polygon(pts, col)


def make_bomb() -> Canvas:
    c = Canvas(40, 80)

    for spent in (False, True):
        oy = 40 if spent else 0
        if not spent:
            cx, cy = 20.0, oy + 22.0
            ang = 0.42  # plunging tilted steel drum
            # Vertical falling motion streaks above
            c.vline(9, oy + 2, 9, with_alpha(P.WHITE, 190))
            c.vline(20, oy + 0, 7, with_alpha(P.WHITE, 180))
            c.vline(30, oy + 3, 8, with_alpha(P.BRIGHT, 165))
        else:
            cx, cy = 20.0, oy + 25.0
            ang = -0.34  # crumpled tilted drum embedded into rooftop
            # Impact dust & rubble cloud
            c.dither_circle(15, oy + 35, 9.5, with_alpha(P.DEEP, 190), 0.88)
            c.dither_circle(25, oy + 36, 8.5, with_alpha(P.MID_DARK, 180), 0.84)
            c.dither_circle(20, oy + 32, 6.0, with_alpha(P.LIGHT, 135), 0.72)

        ca, sa = math.cos(ang), math.sin(ang)

        # Heavy top steel lifting shackle / buoy eye ring (when falling)
        if not spent:
            rx = cx + 0.0 * ca - (-13.0) * sa
            ry = cy + 0.0 * sa + (-13.0) * ca
            c.circle(rx, ry, 4.2, P.VOID)
            c.circle(rx, ry, 2.5, P.MID_LIGHT)
            for dy in (-1, 0, 1):
                for dx in (-1, 0, 1):
                    if dx * dx + dy * dy <= 1:
                        c.replace(int(round(rx)) + dx, int(round(ry)) + dy, P.TRANS)

        # Outer dark silhouette of wide steel drum core + wound grey cables
        _draw_rotated_rect(c, cx, cy, ang, -10.5, -10.5, 10.5, 10.5, P.VOID)
        _draw_rotated_rect(c, cx, cy, ang, -9.5, -9.5, 9.5, 9.5, P.MID_DARK)
        # Coiled steel suspension cable ribs across drum barrel
        for ru in (-7.0, -4.2, -1.4, 1.4, 4.2, 7.0):
            _draw_rotated_rect(c, cx, cy, ang, ru - 0.8, -9.2, ru + 0.8, 9.2, P.LIGHT if ru < 0 else P.MID)
            _draw_rotated_rect(c, cx, cy, ang, ru + 0.6, -9.2, ru + 1.1, 9.2, P.DEEP)

        # Bold International-Orange riveted flange rims on both ends!
        for fu0, fu1 in ((-14.0, -8.5), (8.5, 14.0)):
            _draw_rotated_rect(c, cx, cy, ang, fu0 - 0.8, -13.0, fu1 + 0.8, 13.0, P.VOID)
            _draw_rotated_rect(c, cx, cy, ang, fu0, -12.0, fu1, 12.0, SF.GG_RED)
            _draw_rotated_rect(c, cx, cy, ang, fu0 + 0.6, -12.0, fu1 - 0.6, -5.0, SF.GG_RED_HI)
            _draw_rotated_rect(c, cx, cy, ang, fu0 + 0.6, 6.0, fu1 - 0.6, 12.0, SF.GG_RED_DK)
            # Crisp raised grey steel rivets lining both flanges
            fu_mid = (fu0 + fu1) * 0.5
            for rv in (-9.2, -4.6, 0.0, 4.6, 9.2):
                px = int(round(cx + fu_mid * ca - rv * sa))
                py = int(round(cy + fu_mid * sa + rv * ca))
                c.circle(px, py, 1.1, P.VOID)
                c.set(px, py, P.BRIGHT)

        # Center grey steel hazard stripe & warning rivet boss
        _draw_rotated_rect(c, cx, cy, ang, -4.0, -4.0, 4.0, 4.0, P.VOID)
        _draw_rotated_rect(c, cx, cy, ang, -3.0, -3.0, 3.0, 3.0, SF.GG_RED_HI if not spent else P.MID_LIGHT)
        c.set(int(round(cx - 1)), int(round(cy - 1)), P.WHITE)

        if spent:
            # Snapped unraveling bridge cable coils + sparks + popped rivets!
            c.line(cx + 8, cy + 2, 34, oy + 30, P.MID_LIGHT)
            c.line(34, oy + 30, 37, oy + 35, P.DEEP)
            c.line(cx - 10, cy + 3, 6, oy + 31, P.MID)
            c.line(6, oy + 31, 3, oy + 35, P.MID_LIGHT)
            c.set(32, oy + 26, P.EMBER)
            c.set(35, oy + 29, P.WARN)
            c.set(9, oy + 27, P.EMBER)
            c.set(27, oy + 24, P.WHITE)
            c.set(11, oy + 36, P.BRIGHT)
            c.set(29, oy + 36, SF.GG_RED_HI)

    return c


# =============================================================================
# 7. MOTHERSHIP (240x40 RGBA)
#    Sleek drifting silver blimp / airship silhouette cruising above the bay!
# =============================================================================

def make_mothership() -> Canvas:
    c = Canvas(240, 40)
    cx, cy = 122.0, 18.0
    rx, ry = 92.0, 12.2

    # Swept tail stabilizer fins at rear left (x=14..48)
    upper_fin = [(22, 6), (48, 8), (54, 15), (26, 15)]
    lower_fin = [(22, 30), (48, 28), (54, 21), (26, 21)]
    c.polygon(upper_fin, SF.BLIMP_DK)
    c.polygon(lower_fin, SF.BLIMP_DK)
    c.line(23, 6, 48, 8, SF.BLIMP_HI)
    c.line(23, 30, 48, 28, SF.BLIMP_SH)
    # Subtle teal/orange wingtip beacons on rear stabilizers
    c.set(22, 6, SF.GG_RED_HI)
    c.set(22, 30, SF.CYAN_GLOW)
    # Horizontal rear stabilizer fin projecting sideways
    c.polygon([(14, 17), (52, 16), (52, 20), (14, 19)], SF.BLIMP_MID)
    c.hline(16, 17, 34, SF.BLIMP_HI)

    # Streamlined ellipsoid rigid airship hull
    min_x = int(math.floor(cx - rx))
    max_x = int(math.ceil(cx + rx))
    min_y = int(math.floor(cy - ry))
    max_y = int(math.ceil(cy + ry))
    for y in range(min_y, max_y + 1):
        for x in range(min_x, max_x + 1):
            nx = (x + 0.5 - cx) / rx
            ny = (y + 0.5 - cy) / ry
            # Slightly fuller nose on the right, sleeker taper toward left tail
            taper = 1.0 - 0.14 * max(0.0, -nx)
            eff_ny = ny / max(0.35, taper)
            d2 = nx * nx + eff_ny * eff_ny
            if d2 <= 1.0:
                if eff_ny < -0.58:
                    col = SF.BLIMP_HI
                elif eff_ny < -0.22:
                    col = lerp_color(SF.BLIMP_HI, SF.BLIMP_MID, (eff_ny + 0.58) / 0.36)
                elif eff_ny < 0.25:
                    col = SF.BLIMP_MID
                elif eff_ny < 0.65:
                    col = SF.BLIMP_SH
                else:
                    col = SF.BLIMP_DK
                # Outer crisp edge rim
                if d2 > 0.94:
                    col = SF.BLIMP_DK if eff_ny > 0 else SF.BLIMP_HI
                c.set(x, y, col)

    # Subtle curved geodesic hull rib lines & panel seams
    for sx in (68, 92, 118, 144, 170, 194):
        nx = (sx - cx) / rx
        taper = 1.0 - 0.14 * max(0.0, -nx)
        half_h = int(round(ry * taper * math.sqrt(max(0.0, 1.0 - nx * nx))))
        if half_h > 2:
            c.vline(sx, int(round(cy - half_h + 1)), half_h * 2 - 1,
                    with_alpha(SF.BLIMP_DK, 80))
    # Horizontal metallic sheen band along upper mid-hull
    c.hline(64, 12, 118, with_alpha(P.WHITE, 130))
    c.hline(78, 11, 92, with_alpha(P.WHITE, 165))
    # Subtle retro red/slate equator stripe for unmistakable SF airship flair
    c.hline(52, 18, 142, with_alpha(SF.GG_RED, 155))
    c.hline(58, 17, 130, with_alpha(SF.BLIMP_DK, 95))

    # Nose mooring cone & tiny blinking navigation light on bow (right)
    c.polygon([(212, 16), (221, 18), (212, 20)], SF.BLIMP_DK)
    c.set(222, 18, P.WHITE)
    c.set(223, 18, SF.CYAN_GLOW)

    # Sleek underbelly control gondola cabin
    c.polygon([(112, 29), (144, 29), (150, 34), (144, 36), (112, 36), (108, 33)], SF.BLIMP_DK)
    c.hline(112, 30, 32, SF.BLIMP_SH)
    # Glowing gondola cockpit & passenger window slits
    for wx in (116, 122, 128, 134, 140):
        c.rect(wx, 31, 3, 2, SF.CYAN_GLOW if wx == 140 else P.BRIGHT)
    c.set(142, 31, P.WHITE)

    # Faint trailing mist / slipstream dashes behind the tail
    for tx, ty, ln in ((4, 14, 6), (8, 22, 5), (12, 11, 4)):
        c.hline(tx, ty, ln, with_alpha(P.WHITE, 95))

    return c


# =============================================================================
# CLI & ENTRYPOINT
# =============================================================================

GENERATORS = {
    "player.png": lambda: make_player_stage(0),
    "player-stage1.png": lambda: make_player_stage(1),
    "player-stage2.png": lambda: make_player_stage(2),
    "player-stage3.png": lambda: make_player_stage(3),
    "player-stage4.png": lambda: make_player_stage(4),
    "obstacles.png": make_obstacles,
    "obstacles2.png": make_obstacles2,
    "flight-pickup.png": make_flight_pickup,
    "flight-coat-wing.png": make_flight_coat_wing,
    "flight-paper-plane.png": make_flight_paper_plane,
    "background-trimmed.png": make_background_skyline,
    "midground1-trimmed.png": make_midground1,
    "midground2-trimmed.png": make_midground2,
    "bomb.png": make_bomb,
    "mothership-filled.png": make_mothership,
}


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--out",
        type=Path,
        default=Path("Assets/images/city/sanfrancisco"),
        help="Output directory for San Francisco city PNG assets",
    )
    args = parser.parse_args()
    out_dir: Path = args.out
    out_dir.mkdir(parents=True, exist_ok=True)
    for filename, fn in GENERATORS.items():
        canvas = fn()
        dest = out_dir / filename
        canvas.save(dest)
        print(f"wrote {dest} ({canvas.width}x{canvas.height} RGBA)")


if __name__ == "__main__":
    main()
