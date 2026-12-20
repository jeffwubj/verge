#!/usr/bin/env python3
"""Deterministic generator for Verge's Phase 2 New York (纽约) original pixel-art pack.

Generates 15 NYC-themed PNGs into Assets/images/city/newyork/ matching exact
dimensions, RGBA mode, frame semantics, and skyline luminance ranges of
Assets/images/. Reuses Canvas, P, IK helpers, and shading primitives from
scripts/generate_art.py so New York looks completely native to Verge.

Usage:
    python3 scripts/generate_city_newyork.py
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
# New York City Palette Accents (foreground sprites & props; skylines stay
# neutral cool-slate so all 7 Theme.swift palettes tint seamlessly).
# =============================================================================
class NY:
    # Wall Street suit runner
    SUIT = (42, 46, 56, 255)
    SUIT_HI = (78, 86, 102, 255)
    SUIT_SHADE = (28, 31, 39, 255)
    SUIT_PIN = (58, 64, 78, 255)
    TIE = (196, 36, 44, 255)
    TIE_HI = (232, 68, 72, 255)
    TIE_DARK = (132, 20, 26, 255)
    SHIRT_STRIPE = (136, 174, 218, 255)
    SHIRT_STRIPE_SH = (102, 134, 174, 255)
    SOCK = (224, 228, 236, 255)
    SOCK_SH = (176, 182, 196, 255)
    HAIR = (34, 26, 24, 255)
    HAIR_HI = (72, 58, 52, 255)
    BAG = (194, 146, 92, 255)
    BAG_HI = (226, 186, 134, 255)
    BAG_DARK = (132, 94, 52, 255)

    # Taxi / Newsbox / MetroCard Yellow
    TAXI = (242, 194, 38, 255)
    TAXI_HI = (255, 228, 96, 255)
    TAXI_SH = (196, 144, 22, 255)
    TAXI_DK = (132, 92, 12, 255)

    # Steam stack orange
    STEAM_OR = (232, 106, 36, 255)
    STEAM_OR_HI = (248, 152, 74, 255)
    STEAM_OR_DK = (164, 66, 20, 255)

    # Fire hydrant / Big Apple / Pepperoni / Soda
    RED = (206, 44, 48, 255)
    RED_HI = (238, 92, 84, 255)
    RED_DK = (136, 22, 28, 255)

    # Subway globe green
    SUB_GREEN = (54, 186, 104, 255)
    SUB_GREEN_HI = (158, 244, 186, 255)
    SUB_GREEN_DK = (28, 104, 58, 255)
    SUB_IRON = (46, 62, 56, 255)

    # Pizza & bagel
    CRUST = (202, 146, 78, 255)
    CRUST_HI = (232, 186, 118, 255)
    CRUST_DK = (138, 92, 42, 255)
    CHEESE = (248, 212, 92, 255)
    CHEESE_HI = (255, 238, 152, 255)
    CHEESE_SH = (218, 168, 54, 255)
    SAUCE = (196, 48, 38, 255)
    PEP = (174, 34, 36, 255)
    PEP_HI = (216, 72, 68, 255)
    BOX = (206, 166, 112, 255)
    BOX_HI = (234, 200, 148, 255)
    BOX_SH = (154, 118, 74, 255)
    BOX_DK = (112, 82, 48, 255)
    SESAME = (248, 242, 222, 255)

    # MetroCard blue
    MTA_BLUE = (36, 94, 184, 255)
    MTA_BLUE_HI = (82, 142, 226, 255)
    MTA_BLUE_DK = (22, 56, 118, 255)

    # Apple leaf
    LEAF = (74, 178, 68, 255)
    LEAF_HI = (132, 224, 108, 255)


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


# =============================================================================
# 1. WALL STREET SUIT RUNNER (1140x30, 38 frames of 30x30 x 5 stages)
#    0: Charcoal double-breasted suit + crimson tie + bagel bag + dress shoes
#    1: Bagel bag & newspaper gone
#    2: Dress shoes gone (running in socks)
#    3: Suit jacket off, striped white/blue shirt + loose crimson tie flying
#    4: White ribbed tank top + barefoot + flying sweat vibe
# =============================================================================

def _draw_ny_runner_frame(c: Canvas, ox: int, frame: int, stage: int) -> None:
    has_bag = (stage == 0)
    has_shoes = (stage <= 1)
    has_socks = (stage == 2)
    has_jacket = (stage <= 2)
    has_shirt = (stage <= 3)

    thigh_l = 6.5
    shin_l = 6.5
    upper_arm_l = 4.6
    forearm_l = 4.5

    def draw_leg_ik(hx: float, hy: float, fx: float, fy: float,
                    is_front: bool, toe_pitch: float = 0.0) -> None:
        kx, ky, afx, afy = _solve_ik(hx, hy, fx, fy, thigh_l, shin_l, bend_dir=-1.0)
        pants = NY.SUIT if is_front else NY.SUIT_SHADE
        c.capsule(ox + hx, hy, ox + kx, ky, 1.55, pants)
        c.capsule(ox + kx, ky, ox + afx, min(28.0, afy), 1.25, pants)
        if is_front:
            c.line(ox + hx + 0.9, hy, ox + kx + 0.9, ky, NY.SUIT_HI)
        fy_cl = min(28.5, afy)
        if has_shoes:
            sc = P.SHOE if is_front else P.VOID
            tx = afx + 2.7
            ty = max(22.0, min(28.5, fy_cl + toe_pitch))
            c.capsule(ox + afx - 0.5, fy_cl, ox + tx, ty, 0.95, sc)
            if is_front:
                c.set(ox + int(round(afx + 1.5)), min(28, int(round(fy_cl - 0.4))), P.SHOE_HI)
                c.set(ox + int(round(tx - 0.2)), min(28, int(round(ty - 0.3))), P.SHOE_HI)
        elif has_socks:
            sock = NY.SOCK if is_front else NY.SOCK_SH
            c.capsule(ox + afx - 0.3, fy_cl, ox + afx + 2.3,
                      min(28.5, fy_cl + toe_pitch * 0.65), 0.9, sock)
            c.set(ox + int(round(afx)), min(27, int(round(fy_cl - 1.1))), sock)
            # Subtle dark ankle band + toe cap so socks read distinctly from barefoot.
            if is_front:
                c.set(ox + int(round(afx)), min(27, int(round(fy_cl - 1.6))), P.MID_DARK)
                c.set(ox + int(round(afx + 2.2)), min(28, int(round(fy_cl + toe_pitch * 0.5))), P.MID_LIGHT)
        else:
            skin_c = P.SKIN if is_front else P.SKIN_SHADE
            c.capsule(ox + afx - 0.3, fy_cl, ox + afx + 2.2,
                      min(28.5, fy_cl + toe_pitch * 0.6), 0.85, skin_c)
            c.set(ox + int(round(afx)), min(27, int(round(fy_cl - 1.0))), skin_c)
            if is_front:
                c.set(ox + int(round(afx + 2.1)), min(28, int(round(fy_cl))), P.SKIN_HI)

    def draw_bag(ax: float, ay: float) -> None:
        # Brown paper bagel bag folded at top, tiny newspaper & sesame bagel peeking out.
        bx = max(ox + 1, min(ox + 21, int(round(ox + ax - 3.0))))
        by = max(3, min(22, int(round(ay + 0.5))))
        # Rolled newspaper corner sticking up from inside the bag.
        c.line(bx + 1, by, bx, by - 2, P.PAPER)
        c.set(bx, by - 2, P.WHITE)
        c.set(bx + 1, by - 1, P.MID_LIGHT)
        # Tiny sesame bagel arc peeking above cuff.
        c.hline(bx + 3, by - 1, 3, NY.CRUST)
        c.set(bx + 4, by - 1, NY.SESAME)
        # Paper bag body with crisp folded top cuff & shading.
        c.rect(bx, by, 7, 7, NY.BAG_DARK)
        c.rect(bx + 1, by + 1, 5, 5, NY.BAG)
        c.hline(bx, by, 7, NY.BAG_HI)
        c.vline(bx + 1, by + 1, 5, NY.BAG_HI)
        c.hline(bx + 1, by + 3, 5, NY.BAG_DARK)
        c.set(bx + 3, by + 4, NY.RED)  # tiny deli stamp dot

    def draw_arm_ik(sx: float, sy: float, hx: float, hy: float,
                    is_front: bool, carry_bag: bool = False) -> None:
        ex, ey, ahx, ahy = _solve_ik(sx, sy, hx, hy, upper_arm_l, forearm_l, bend_dir=1.0)
        if has_jacket:
            sleeve = NY.SUIT if is_front else NY.SUIT_SHADE
            cuff = P.SHIRT if is_front else P.SHIRT_SHADE
        elif has_shirt:
            sleeve = P.SHIRT if is_front else P.SHIRT_SHADE
            cuff = NY.SHIRT_STRIPE if is_front else NY.SHIRT_STRIPE_SH
        else:
            sleeve = P.SKIN if is_front else P.SKIN_SHADE
            cuff = None

        c.capsule(ox + sx, sy, ox + ex, ey, 1.25, sleeve)
        c.capsule(ox + ex, ey, ox + ahx, ahy, 1.05, sleeve)
        if is_front and has_jacket:
            c.line(ox + sx + 0.6, sy, ox + ex + 0.6, ey, NY.SUIT_HI)
        elif is_front and has_shirt:
            c.line(ox + sx + 0.4, sy + 0.3, ox + ex + 0.3, ey + 0.2, NY.SHIRT_STRIPE)
        if cuff is not None:
            c.set(ox + int(round(ahx * 0.78 + ex * 0.22)),
                  int(round(ahy * 0.78 + ey * 0.22)), cuff)
        c.circle(ox + ahx, ahy, 0.9, P.SKIN if is_front else P.SKIN_SHADE)
        if carry_bag:
            draw_bag(ahx, ahy)

    def draw_flying_tie(sx: float, sy: float, wave: float, lift: float) -> None:
        # Loose bold crimson tie whipping behind shoulder in stage 3!
        if stage != 3:
            return
        tail_x = sx - 5.8 - min(2.0, lift * 0.4)
        mid_x = sx - 2.6
        mid_y = sy + 0.8 + math.sin(wave) * 1.1
        tail_y = sy + 0.2 + math.sin(wave + 1.0) * 1.8
        c.capsule(ox + sx + 1.2, sy + 0.6, ox + mid_x, mid_y, 0.75, NY.TIE)
        c.capsule(ox + mid_x, mid_y, ox + tail_x, tail_y, 0.9, NY.TIE)
        c.line(ox + sx + 0.6, sy + 0.3, ox + tail_x + 0.4, tail_y - 0.3, NY.TIE_HI)
        c.set(ox + int(round(tail_x)), int(round(tail_y)), NY.TIE_DARK)

    def draw_suit_tails(hx: float, hy: float, sx: float, sy: float, wave: float, lift: float) -> None:
        # Short tailored double-breasted suit hem flaring slightly at rear hip.
        if not has_jacket:
            return
        drape = min(1.8, max(0.0, lift * 0.32))
        hem_y = min(24.0, hy + 3.2 - drape * 0.4)
        back_x = hx - 3.2 - drape * 0.7 + math.sin(wave) * 0.45
        c.polygon([
            (ox + sx - 1.4, sy + 2.8),
            (ox + hx + 0.4, hy - 0.5),
            (ox + hx + 0.8, hem_y),
            (ox + back_x, hem_y - 0.3),
            (ox + hx - 2.2, hy + 0.8),
        ], NY.SUIT_SHADE)
        c.line(ox + hx - 1.2, hy, ox + back_x, hem_y - 0.3, NY.SUIT_HI)

    def draw_torso(hx: float, hy: float, sx: float, sy: float, wave: float) -> None:
        dx, dy = sx - hx, sy - hy
        nx, ny = -dy, dx
        ln = max(1e-4, math.hypot(nx, ny))
        nx, ny = nx / ln, ny / ln

        if has_jacket:
            body_col = NY.SUIT
        elif has_shirt:
            body_col = P.SHIRT
        else:
            body_col = P.TANK

        poly = [
            (ox + sx + nx * 2.5, sy + ny * 2.5),
            (ox + sx - nx * 2.2, sy - ny * 2.2),
            (ox + hx - nx * 1.9, hy - ny * 1.9),
            (ox + hx + nx * 2.5, hy + ny * 2.5),
        ]
        c.polygon(poly, body_col)
        mid_x = (hx * 0.62 + sx * 0.38) + 1.3
        mid_y = (hy * 0.62 + sy * 0.38)
        c.circle(ox + mid_x, mid_y, 1.85, body_col)

        if has_jacket:
            # Double-breasted Wall Street charcoal suit: sharp back rim, white V-collar,
            # bold crimson tie, and 2x2 buttons!
            c.line(ox + sx - 1.7, sy, ox + hx - 1.7, hy + 0.2, NY.SUIT_HI)
            c.line(ox + sx + 1.0, sy - 0.4, ox + hx + 0.8, hy + 0.2, NY.SUIT_PIN)
            # Crisp white shirt triangle + lapels.
            c.line(ox + sx + 1.8, sy - 0.5, ox + sx + 1.4, sy + 2.4, P.WHITE)
            c.line(ox + sx + 2.2, sy - 0.2, ox + sx + 1.9, sy + 2.1, P.SHIRT_SHADE)
            # Bold crimson power tie.
            c.line(ox + sx + 2.0, sy + 0.2, ox + sx + 1.7, sy + 3.4, NY.TIE)
            c.set(ox + int(round(sx + 2.0)), int(round(sy + 0.4)), NY.TIE_HI)
            # Double-breasted button columns.
            bx = int(round((sx + hx) * 0.5 + 0.6))
            by = int(round((sy + hy) * 0.5 + 0.5))
            c.set(ox + bx, by, P.BUCKLE)
            c.set(ox + bx + 2, by, P.BUCKLE)
            c.set(ox + bx - 1, by + 2, P.MID_LIGHT)
            c.set(ox + bx + 1, by + 2, P.MID_LIGHT)
        elif has_shirt:
            # Crisp striped white/blue dress shirt + belt + untucked tail + red knot!
            c.line(ox + sx - 1.1, sy, ox + hx - 1.2, hy, NY.SHIRT_STRIPE_SH)
            c.line(ox + sx + 0.3, sy, ox + hx + 0.2, hy, NY.SHIRT_STRIPE)
            c.line(ox + sx + 1.7, sy + 0.2, ox + hx + 1.6, hy, NY.SHIRT_STRIPE)
            # Crisp white contrast collar + crimson knot.
            c.hline(ox + int(round(sx - 0.4)), int(round(sy - 0.8)), 4, P.WHITE)
            c.set(ox + int(round(sx + 1.8)), int(round(sy + 0.3)), NY.TIE)
            c.set(ox + int(round(sx + 1.9)), int(round(sy + 0.0)), NY.TIE_HI)
            # Belt + buckle.
            c.hline(ox + int(round(hx - 1.8)), int(round(hy + 1.0)), 5, P.BELT)
            c.set(ox + int(round(hx + 2.0)), int(round(hy + 1.0)), P.BUCKLE)
            # Untucked shirt flap fluttering behind.
            flap = math.sin(wave) * 0.8
            c.line(ox + hx - 1.6, hy + 0.5, ox + hx - 4.0, hy + 1.4 + flap, P.SHIRT)
        else:
            # White ribbed tank top + bare athletic shoulders + belt.
            c.line(ox + sx + 1.1, sy, ox + hx + 1.4, hy, P.TANK_RIB)
            c.line(ox + sx - 0.7, sy + 0.3, ox + hx - 0.5, hy, P.TANK_RIB)
            c.circle(ox + sx + 0.2, sy + 0.6, 1.35, P.SKIN)
            c.hline(ox + int(round(hx - 1.8)), int(round(hy + 1.0)), 5, P.BELT)
            c.set(ox + int(round(hx + 2.2)), int(round(hy + 1.0)), P.BUCKLE)

    def draw_head(hx: float, hy: float, panicked: bool = False) -> None:
        # Sharp Wall Street runner head: warm skin, slicked dark hair, expressive eye & sweat!
        c.circle(ox + hx, hy, 2.75, P.SKIN)
        c.set(ox + int(round(hx + 2.4)), int(round(hy + 0.2)), P.SKIN_HI)
        c.set(ox + int(round(hx + 1.2)), int(round(hy + 2.1)), P.SKIN_SHADE)
        # Slicked-back full dark hairdo (distinct from salaryman's receding hairline).
        c.capsule(ox + hx - 2.3, hy - 1.6, ox + hx + 1.2, hy - 2.2, 1.05, NY.HAIR)
        c.capsule(ox + hx - 2.5, hy - 0.4, ox + hx - 1.6, hy - 1.6, 0.9, NY.HAIR)
        c.set(ox + int(round(hx - 0.4)), int(round(hy - 2.4)), NY.HAIR_HI)
        if stage >= 3:
            # Messy windblown hair tufts streaming behind.
            c.line(ox + hx - 2.4, hy - 1.5, ox + hx - 4.4, hy - 2.6, NY.HAIR)
            c.set(ox + int(round(hx - 3.6)), int(round(hy - 1.1)), NY.HAIR)
        # Crisp dark eye + brow.
        c.set(ox + int(round(hx + 1.4)), int(round(hy - 0.4)), P.VOID)
        c.set(ox + int(round(hx + 1.1)), int(round(hy - 1.1)), NY.HAIR)
        if panicked or stage >= 2:
            c.set(ox + int(round(hx + 1.9)), int(round(hy + 1.2)), P.VOID)
        # Sweat drops — big frantic flying sweat vibe on stage 4!
        if stage >= 4:
            phase = frame % 3
            c.set(ox + int(round(hx - 3.4 - phase * 0.8)), int(round(hy - 2.4 - (phase % 2))), P.SWEAT)
            c.set(ox + int(round(hx - 4.8 - ((phase + 1) % 2))), int(round(hy - 0.5)), P.WHITE)
            c.set(ox + int(round(hx - 2.4)), int(round(hy - 4.0 + (phase % 2))), P.SWEAT)
        elif stage >= 2 and (frame % 4 in (0, 1)):
            c.set(ox + int(round(hx - 3.6)), int(round(hy - 2.0)), P.SWEAT)

    # ---- Slide crouch (frame 28) ----
    if frame == 28:
        hip_x, hip_y = 11.4, 24.0
        sh_x, sh_y = 8.8, 19.2
        draw_flying_tie(sh_x, sh_y, wave=0.4, lift=2.6)
        draw_suit_tails(hip_x, hip_y, sh_x, sh_y, wave=0.4, lift=2.6)
        draw_arm_ik(sh_x, sh_y + 0.4, 4.2, 27.6, is_front=False)
        draw_leg_ik(hip_x, hip_y, 11.8, 28.3, is_front=False)
        draw_torso(hip_x, hip_y, sh_x, sh_y, wave=0.4)
        draw_leg_ik(hip_x + 0.6, hip_y + 0.2, 22.8, 28.1, is_front=True, toe_pitch=-0.6)
        draw_arm_ik(sh_x + 0.8, sh_y + 0.4, 15.8, 20.6, is_front=True, carry_bag=has_bag)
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
        if has_bag:
            fhx_o = fhx_o * 0.45 - 0.4
            fhy_o = 6.2 + abs(math.sin(phase_rad)) * 0.8

        draw_flying_tie(sh_x, sh_y, wave=phase_rad * 2.0, lift=1.8)
        draw_suit_tails(hip_x, hip_y, sh_x, sh_y, wave=phase_rad * 1.5,
                        lift=1.6 + abs(math.sin(phase_rad)) * 1.2)
        draw_arm_ik(sh_x, sh_y + 0.4, sh_x + bhx_o, sh_y + bhy_o, is_front=False)
        draw_leg_ik(hip_x, hip_y, hip_x + bfx_o, hip_y + bfy_o, is_front=False, toe_pitch=b_toe)
        draw_torso(hip_x, hip_y, sh_x, sh_y, wave=phase_rad * 1.5)
        draw_leg_ik(hip_x, hip_y, hip_x + ffx_o, hip_y + ffy_o, is_front=True, toe_pitch=f_toe)
        draw_arm_ik(sh_x + 0.3, sh_y + 0.5, sh_x + fhx_o, sh_y + fhy_o,
                    is_front=True, carry_bag=has_bag)
        draw_head(hd_x, hd_y)
        return

    # ---- Jump launch / ascent (16..19) ----
    if frame <= 19:
        t = (frame - 16) / 3.0
        hip_x, hip_y = 14.0, 16.5 - t * 2.0
        sh_x, sh_y = hip_x + 3.4, hip_y - 6.6
        hd_x, hd_y = sh_x + 1.0, sh_y - 3.6
        draw_flying_tie(sh_x, sh_y, wave=0.8 + t * 2.4, lift=1.5)
        draw_suit_tails(hip_x, hip_y, sh_x, sh_y, wave=0.8 + t * 1.8, lift=0.8 - t * 1.8)
        draw_arm_ik(sh_x, sh_y + 0.3, sh_x - 5.2, sh_y + 3.8, is_front=False)
        draw_leg_ik(hip_x, hip_y, hip_x - 5.8, hip_y + 10.6 - t * 1.4, is_front=False, toe_pitch=1.0)
        draw_torso(hip_x, hip_y, sh_x, sh_y, wave=t * 2.0)
        draw_leg_ik(hip_x, hip_y, hip_x + 5.8, hip_y + 7.2 - t * 1.4, is_front=True, toe_pitch=0.6)
        draw_arm_ik(sh_x + 0.3, sh_y + 0.3, sh_x + 5.8, sh_y - 2.6 - t * 1.8,
                    is_front=True, carry_bag=has_bag)
        draw_head(hd_x, hd_y, panicked=True)
        return

    # ---- Airborne / Fall (20..26) ----
    if frame <= 26:
        t = (frame - 20) / 6.0
        wave = t * math.pi * 2.0
        hip_x, hip_y = 14.0, 15.8 + math.sin(wave) * 0.6
        sh_x, sh_y = hip_x + 1.8, hip_y - 6.5
        hd_x, hd_y = sh_x + 1.0, sh_y - 3.6
        draw_flying_tie(sh_x, sh_y, wave=wave * 2.0, lift=3.8)
        draw_suit_tails(hip_x, hip_y, sh_x, sh_y, wave=wave * 1.8, lift=4.6)
        draw_arm_ik(sh_x, sh_y + 0.3, sh_x - 6.0, sh_y - 2.6 + math.sin(wave) * 1.4, is_front=False)
        draw_leg_ik(hip_x, hip_y, hip_x - 6.2 + math.sin(wave) * 1.2, hip_y + 9.2, is_front=False)
        draw_torso(hip_x, hip_y, sh_x, sh_y, wave=wave * 1.8)
        draw_leg_ik(hip_x, hip_y, hip_x + 5.6 - math.sin(wave) * 1.0, hip_y + 9.6, is_front=True)
        draw_arm_ik(sh_x + 0.3, sh_y + 0.3, sh_x + 6.2, sh_y - 3.2 - math.sin(wave) * 1.2,
                    is_front=True, carry_bag=has_bag)
        draw_head(hd_x, hd_y, panicked=True)
        return

    # ---- Stumble / Scramble (27, 29..37) ----
    st = (frame - 27) / 10.0
    lean = math.sin(st * math.pi) * 3.8 + 3.2
    dip = math.sin(st * math.pi) * 3.6
    hip_x, hip_y = 13.0, 17.2 + dip
    sh_x, sh_y = hip_x + lean, hip_y - 6.0
    hd_x, hd_y = sh_x + 1.2, sh_y - 3.4
    draw_flying_tie(sh_x, sh_y, wave=st * 8.0, lift=2.2)
    draw_suit_tails(hip_x, hip_y, sh_x, sh_y, wave=st * 7.5, lift=1.8)
    draw_arm_ik(sh_x, sh_y + 0.3, sh_x - 5.2, min(27.5, sh_y + 4.4), is_front=False)
    draw_leg_ik(hip_x, hip_y, hip_x - 5.2 + st * 2.2, 28.4, is_front=False)
    draw_torso(hip_x, hip_y, sh_x, sh_y, wave=st * 7.5)
    draw_leg_ik(hip_x, hip_y, hip_x + 5.8, 28.4, is_front=True)
    draw_arm_ik(sh_x + 0.3, sh_y + 0.4, sh_x + 5.4, min(27.8, sh_y + 5.4),
                is_front=True, carry_bag=has_bag)
    draw_head(hd_x, hd_y, panicked=True)


def make_player_stage(stage: int) -> Canvas:
    c = Canvas(1140, 30)
    for f in range(38):
        _draw_ny_runner_frame(c, f * 30, f, stage)
    return c


# =============================================================================
# 2. OBSTACLES (72x18 = 4x18x18) & OBSTACLES2 (36x18 = 2x18x18)
# =============================================================================

def make_obstacles() -> Canvas:
    c = Canvas(72, 18)

    # Frame 0: Iconic orange/white striped NYC street steam stack + puff of steam
    ox = 0
    # Soft pale steam puff curling upward from stack top
    c.circle(ox + 9, 3, 2.2, with_alpha(P.WHITE, 210))
    c.circle(ox + 12, 2, 1.8, with_alpha(P.BRIGHT, 180))
    c.circle(ox + 6, 4, 1.4, with_alpha(P.BRIGHT, 150))
    c.set(ox + 10, 1, with_alpha(P.WHITE, 140))
    # Dark flanged top rim
    c.rect(ox + 4, 6, 10, 2, P.DEEP)
    c.hline(ox + 5, 6, 8, P.MID_LIGHT)
    # Striped orange/white cylinder
    for y in range(8, 16):
        stripe = ((y - 8) // 2) % 2 == 0
        body = NY.STEAM_OR if stripe else P.WHITE
        hi = NY.STEAM_OR_HI if stripe else (255, 255, 255, 255)
        dk = NY.STEAM_OR_DK if stripe else P.PALE
        c.rect(ox + 5, y, 8, 1, body)
        c.set(ox + 6, y, hi)
        c.set(ox + 11, y, dk)
        c.set(ox + 12, y, dk)
        c.set(ox + 4, y, P.VOID)
        c.set(ox + 13, y, P.VOID)
    # Heavy dark street base plate (bottom-aligned y=17)
    c.rect(ox + 2, 16, 14, 2, P.DEEP)
    c.hline(ox + 3, 16, 12, P.MID)
    c.hline(ox + 2, 17, 14, P.VOID)

    # Frame 1: Bright yellow newspaper dispenser box
    ox = 18
    # Legs/base
    c.rect(ox + 3, 16, 12, 2, P.DEEP)
    c.hline(ox + 3, 17, 12, P.VOID)
    # Main yellow boxy cabinet
    c.rect(ox + 3, 3, 12, 13, P.VOID)
    c.rect(ox + 4, 4, 10, 11, NY.TAXI)
    c.hline(ox + 4, 4, 10, NY.TAXI_HI)
    c.vline(ox + 4, 4, 11, NY.TAXI_HI)
    c.vline(ox + 13, 4, 11, NY.TAXI_DK)
    c.hline(ox + 4, 14, 10, NY.TAXI_SH)
    # Black header strip ("TIMES") + coin slot
    c.rect(ox + 4, 4, 10, 2, P.DEEP)
    c.hline(ox + 5, 4, 5, P.WHITE)
    c.set(ox + 12, 5, P.WARN)
    # Angled glass door window with folded newspaper inside
    c.rect(ox + 5, 7, 8, 5, P.DEEP)
    c.rect(ox + 6, 8, 6, 3, P.PAPER)
    c.hline(ox + 6, 8, 5, P.WHITE)
    c.hline(ox + 6, 9, 4, P.MID_DARK)
    c.hline(ox + 6, 10, 5, P.MID_LIGHT)
    # Silver pull handle bar
    c.hline(ox + 6, 13, 6, P.BRIGHT)
    c.set(ox + 5, 13, P.SHADOW)
    c.set(ox + 12, 13, P.SHADOW)
    # Top domed coin mechanism cap
    c.rect(ox + 5, 1, 8, 2, NY.TAXI_DK)
    c.hline(ox + 6, 1, 6, NY.TAXI_HI)

    # Frame 2: Classic red NYC fire hydrant
    ox = 36
    # Bottom flange base
    c.rect(ox + 4, 16, 10, 2, P.VOID)
    c.hline(ox + 5, 16, 8, NY.RED_DK)
    # Main red fluted barrel
    c.rect(ox + 5, 6, 8, 10, P.VOID)
    c.rect(ox + 6, 6, 6, 10, NY.RED)
    c.vline(ox + 6, 6, 10, NY.RED_HI)
    c.vline(ox + 11, 6, 10, NY.RED_DK)
    c.vline(ox + 9, 7, 8, NY.RED_DK)
    # Side hose nozzles (silver/brass caps)
    c.rect(ox + 2, 8, 3, 4, P.VOID)
    c.rect(ox + 3, 9, 2, 2, P.PALE)
    c.set(ox + 3, 9, P.WHITE)
    c.rect(ox + 13, 8, 3, 4, P.VOID)
    c.rect(ox + 13, 9, 2, 2, P.MID_LIGHT)
    # Center front nozzle cap
    c.rect(ox + 7, 9, 4, 3, P.MID_DARK)
    c.rect(ox + 8, 10, 2, 1, P.BRIGHT)
    # Flanged shoulder collar
    c.rect(ox + 4, 5, 10, 2, P.VOID)
    c.hline(ox + 5, 5, 8, NY.RED_HI)
    c.set(ox + 5, 6, P.BRIGHT)
    c.set(ox + 12, 6, P.BRIGHT)
    # Domed bonnet + pentagon operating nut
    c.rect(ox + 6, 3, 6, 2, NY.RED)
    c.hline(ox + 6, 3, 6, NY.RED_HI)
    c.rect(ox + 8, 1, 2, 2, P.MID_LIGHT)
    c.set(ox + 8, 1, P.WHITE)

    # Frame 3: Stacked cardboard pizza boxes + soda cup
    ox = 54
    # Bottom wide pizza box
    c.rect(ox + 1, 13, 13, 5, P.VOID)
    c.rect(ox + 2, 14, 11, 3, NY.BOX)
    c.hline(ox + 2, 14, 11, NY.BOX_HI)
    c.hline(ox + 2, 16, 11, NY.BOX_DK)
    c.hline(ox + 5, 15, 5, NY.RED)  # printed pizzeria stripe
    # Middle offset pizza box
    c.rect(ox + 0, 9, 13, 4, P.VOID)
    c.rect(ox + 1, 10, 11, 2, NY.BOX)
    c.hline(ox + 1, 10, 11, NY.BOX_HI)
    c.hline(ox + 4, 11, 5, NY.RED_DK)
    # Top pizza box
    c.rect(ox + 2, 5, 12, 4, P.VOID)
    c.rect(ox + 3, 6, 10, 2, NY.BOX_HI)
    c.hline(ox + 3, 7, 10, NY.BOX_SH)
    c.set(ox + 7, 6, NY.RED)
    c.set(ox + 8, 6, NY.RED_HI)
    # Tall classic red/white striped NYC soda cup perched on right
    c.rect(ox + 13, 8, 4, 10, P.VOID)
    c.rect(ox + 14, 9, 2, 8, P.WHITE)
    c.set(ox + 14, 10, NY.RED)
    c.set(ox + 14, 12, NY.RED)
    c.set(ox + 14, 14, NY.RED)
    c.set(ox + 15, 11, NY.RED)
    c.set(ox + 15, 13, NY.RED)
    # Dome lid + straw
    c.hline(ox + 13, 8, 4, P.WHITE)
    c.line(ox + 15, 7, ox + 17, 4, NY.RED_HI)
    return c


def make_obstacles2() -> Canvas:
    c = Canvas(36, 18)

    # Frame 0: Steel subway entrance railing post with glowing green globe lamp
    ox = 0
    # Railing bars stretching left
    c.hline(ox + 1, 10, 11, P.VOID)
    c.hline(ox + 1, 11, 11, P.MID_LIGHT)
    c.hline(ox + 1, 16, 15, P.VOID)
    c.hline(ox + 1, 17, 15, P.DARK)
    for bx in (2, 5, 8):
        c.vline(ox + bx, 11, 6, NY.SUB_IRON)
        c.set(ox + bx, 12, P.MID)
    # Thick tall corner stanchion post holding globe lamp
    c.rect(ox + 11, 6, 3, 12, P.VOID)
    c.vline(ox + 12, 6, 11, NY.SUB_IRON)
    c.vline(ox + 12, 7, 4, P.MID_LIGHT)
    c.rect(ox + 10, 16, 5, 2, P.DEEP)
    # Brass collar beneath globe
    c.hline(ox + 10, 6, 5, P.BUCKLE)
    # Glowing emerald green subway globe lamp!
    c.circle(ox + 12.5, 3.5, 3.1, with_alpha(NY.SUB_GREEN, 120))  # subtle soft glow halo
    c.circle(ox + 12.5, 3.5, 2.3, NY.SUB_GREEN)
    c.set(ox + 11, 2, NY.SUB_GREEN_HI)
    c.set(ox + 12, 2, P.WHITE)
    c.set(ox + 13, 5, NY.SUB_GREEN_DK)
    c.set(ox + 14, 4, NY.SUB_GREEN_DK)

    # Frame 1: Classic metal mesh street trash can
    ox = 18
    # Peek of trash bag / paper cup inside top
    c.rect(ox + 5, 3, 5, 2, P.DEEP)
    c.set(ox + 6, 2, P.WHITE)
    c.set(ox + 7, 3, P.WHITE)
    c.set(ox + 10, 3, NY.TAXI)  # tiny discarded cup peeking out
    # Top steel hoop rim
    c.rect(ox + 3, 4, 12, 2, P.VOID)
    c.hline(ox + 4, 4, 10, P.BRIGHT)
    c.hline(ox + 4, 5, 10, P.MID)
    # Flared wire-mesh basket with crisp diamond lattice
    for y in range(6, 16):
        inset = 0 if y < 10 else 1
        x0 = ox + 4 + inset
        x1 = ox + 13 - inset
        c.set(x0, y, P.VOID)
        c.set(x1, y, P.VOID)
        for x in range(x0 + 1, x1):
            if (x + y) % 2 == 0:
                col = P.LIGHT if x < ox + 8 else P.MID
            else:
                col = P.DEEP
            c.set(x, y, col)
    # Solid lower base band + foot ring
    c.rect(ox + 5, 15, 8, 2, P.VOID)
    c.hline(ox + 6, 15, 6, P.MID_LIGHT)
    c.hline(ox + 5, 17, 8, P.DEEP)
    return c


# =============================================================================
# 3. FLIGHT PICKUP (36x12 = 3 frames of 12x12)
#    0: Golden sesame bagel
#    1: Yellow/blue MetroCard swipe card
#    2: Crisp red apple badge with tiny shine
# =============================================================================

def make_flight_pickup() -> Canvas:
    c = Canvas(36, 12)
    pal = {
        # Bagel
        "K": NY.CRUST_DK, "C": NY.CRUST, "H": NY.CRUST_HI, "S": NY.SESAME,
        # MetroCard
        "E": NY.TAXI_DK, "Y": NY.TAXI, "y": NY.TAXI_HI,
        "B": NY.MTA_BLUE, "b": NY.MTA_BLUE_HI, "D": NY.MTA_BLUE_DK,
        "M": P.VOID, "W": P.WHITE,
        # Apple
        "r": NY.RED_DK, "R": NY.RED, "P": NY.RED_HI,
        "T": NY.CRUST_DK, "L": NY.LEAF, "l": NY.LEAF_HI,
    }
    bagel = [
        "............",
        "...KKKKKK...",
        "..KCHSHCHK..",
        ".KCHHHCHHSK.",
        ".KHCH..CHCK.",
        ".KSCH..CCSK.",
        ".KCCCHHCSCK.",
        ".KCSCCCCCSK.",
        "..KCCCCCCK..",
        "...KKKKKK...",
        "............",
        "............",
    ]
    metrocard = [
        "............",
        "............",
        ".EEEEEEEEEE.",
        "EyyyyyyyyyyE",
        "EMMMMMMMMMME",
        "EYYYYYYWYYYE",
        "EYyYYYYYYYYE",
        "EBBBBbBBBBBE",
        "EDDDDDDDDDDE",
        ".EEEEEEEEEE.",
        "............",
        "............",
    ]
    apple = [
        "......T.lL..",
        ".....T.LL...",
        "...rr.rr....",
        "..rPPRRRr...",
        ".rPWPRRRRr..",
        ".rPPRRRRRr..",
        ".rRRRRRRRr..",
        ".rRRRRRRRr..",
        "..rRRRRrr...",
        "...rRrrRr...",
        "....rr.r....",
        "............",
    ]
    _stamp_map(c, 0, 0, bagel, pal)
    _stamp_map(c, 12, 0, metrocard, pal)
    _stamp_map(c, 24, 0, apple, pal)
    return c


# =============================================================================
# 4. FLIGHT GLIDERS (36x22)
#    flight-coat-wing.png: Giant open pizza-box glider (facing right)
#    flight-paper-plane.png: Aerodynamic pepperoni pizza slice wing (facing right)
# =============================================================================

def make_flight_coat_wing() -> Canvas:
    c = Canvas(36, 22)
    pal = {
        "K": NY.BOX_DK, "S": NY.BOX_SH, "B": NY.BOX, "H": NY.BOX_HI,
        "R": NY.RED, "r": NY.RED_HI,
        "C": NY.CHEESE, "c": NY.CHEESE_SH, "G": NY.CHEESE_HI,
        "U": NY.CRUST, "u": NY.CRUST_DK,
        "P": NY.PEP, "p": NY.PEP_HI, "W": P.WHITE,
    }
    rows = [
        "....................................",
        ".......KKKKKKKKKKKK.................",
        ".....KKHHHHHHHHHHHHKK...............",
        "...KKHHHBBBBBBBBBBBBHKK.............",
        "..KHHBBBRRBBBBBBBRRBBBHKK...........",
        "..KHBBRRRRRBBBBBRRRRRBBHHKK.........",
        "...KBBBBBBBBWWWWBBBBBBBBHHHKK.......",
        "...KSBBBBBBBBBBBBBBBBBBBBBHHHKK.....",
        "....KSBBBBBBBBBBBBBBBBBBBBBBHHHK....",
        ".....KSSSSSSSSSSSSSSSSSSSSSSSHHHK...",
        "......KKKKKuuUUUUUUUUUUUUUUUUHHHK...",
        ".......KKSSuUCCCCPPPCCCCCCCCUHHKK...",
        "........KSSSuCCCCPpPCCCCCGGUUHKK....",
        ".........KSSuCCCCCCPPCCCCCUUUKK.....",
        "..........KSuCCCCcCpPCCCCUUUK.......",
        "...........KuCCCcCCCcCCCUUUK........",
        "............KuuCCCCCCCCUUUK.........",
        ".............KKuuCCCCUUUKK..........",
        "...............KKuuuuKKK............",
        ".................KKKK...............",
        "....................................",
        "....................................",
    ]
    _stamp_map(c, 0, 0, rows, pal)
    return c


def make_flight_paper_plane() -> Canvas:
    c = Canvas(36, 22)
    pal = {
        "U": NY.CRUST, "H": NY.CRUST_HI, "D": NY.CRUST_DK,
        "R": NY.SAUCE, "C": NY.CHEESE, "G": NY.CHEESE_HI, "c": NY.CHEESE_SH,
        "P": NY.PEP, "p": NY.PEP_HI, "W": P.WHITE,
    }
    rows = [
        "....................................",
        "....................................",
        "..DDDD..............................",
        ".DHUUUDDD...........................",
        ".DHUUUURRDDD........................",
        ".DHUUUUURCGGDDD.....................",
        ".DDUUUURCCCCGGGDDD..................",
        "..DUUURCCPPCGGGGGGDDD...............",
        "..DUUURCPpPCCGGPPCGGGDDD............",
        "..DUUURCCPPCCGCPpPCGGGGWDDD.........",
        "..DUUURCCCCCCGGPPCGGGGGGWWWD........",
        "..DUUURcCCCCCCCGGGGGGGGCCWWWD.......",
        "..DUUURccCCCCCCCCcCCCPpPCCGWW.......",
        ".DHUUURcCCPPPCCCCCCcCPPPCGGW........",
        ".DHUUURcCCPpPCCCCCCcCCCccW..........",
        ".DHUUURccCPPCCCCCCcccWW.............",
        ".DHUUURcccCCCCCCcWW.................",
        "..DDDDRccccccWW.....................",
        "...DDDDDDWW.........................",
        "....................................",
        "....................................",
        "....................................",
    ]
    _stamp_map(c, 0, 0, rows, pal)
    return c


# =============================================================================
# 5. SEAMLESS MANHATTAN SKYLINES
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


def make_background_skyline() -> Canvas:
    # Seamless 480x48 Manhattan skyline silhouette in neutral mid-grey/slate
    # featuring One WTC, distant Statue of Liberty, Empire State Building, and Chrysler Building.
    w, h = 480, 48
    c = Canvas(w, h)
    rng = random.Random(212)

    # Background filler blocks (wrapping cleanly around 480).
    filler = [
        (0, 22, 22), (20, 18, 28), (38, 18, 19), (86, 20, 25), (105, 16, 17),
        (120, 15, 12), (168, 22, 18), (188, 20, 24), (207, 18, 29), (223, 18, 21),
        (278, 20, 26), (296, 18, 20), (313, 24, 29), (336, 18, 21), (353, 14, 16),
        (394, 22, 27), (414, 20, 21), (432, 24, 24), (454, 18, 19), (470, 16, 22),
    ]
    for tx, bw, bh in filler:
        top = h - bh
        col = shade(BG_SKYLINE_BASE, rng.randint(-6, 8))
        _wrap_rect(c, tx, top, bw, bh, col)
        _wrap_hline(c, tx, top, bw, shade(col, 16))
        _wrap_vline(c, tx, top, bh, shade(col, 8))
        _wrap_vline(c, tx + bw - 1, top, bh, shade(col, -10))
        if bw >= 18 and bh >= 24:
            _wrap_rect(c, tx + 3, top - 3, bw - 6, 3, shade(col, 4))
            _wrap_hline(c, tx + 3, top - 3, bw - 6, shade(col, 16))

    # --- Landmark 1: One World Trade Center (centered x=66) ---
    col_wtc = shade(BG_SKYLINE_BASE, 4)
    _wrap_rect(c, 56, 26, 20, h - 26, col_wtc)
    _wrap_poly(c, [(56, 26), (59, 11), (73, 11), (76, 26)], col_wtc)
    # Chamfered tapering facet highlight
    _wrap_poly(c, [(59, 11), (66, 11), (63, 26), (56, 26)], shade(col_wtc, 12))
    _wrap_poly(c, [(69, 11), (73, 11), (76, 26), (72, 26)], shade(col_wtc, -10))
    _wrap_hline(c, 59, 11, 14, shade(col_wtc, 22))
    # Mast ring & tapering needle spire
    _wrap_rect(c, 63, 9, 6, 2, shade(col_wtc, -6))
    _wrap_vline(c, 65, 2, 7, shade(col_wtc, 16))
    _wrap_vline(c, 66, 0, 9, shade(col_wtc, 22))

    # --- Landmark 2: Distant Statue of Liberty on horizon (centered x=148) ---
    col_lib = shade(BG_SKYLINE_BASE, -6)
    col_lib_hi = shade(BG_SKYLINE_BASE, 12)
    # Island base & pedestal
    _wrap_rect(c, 140, 40, 17, 8, col_lib)
    _wrap_rect(c, 144, 34, 9, 6, shade(col_lib, 2))
    _wrap_hline(c, 144, 34, 9, col_lib_hi)
    # Robed figure silhouette
    _wrap_rect(c, 146, 26, 4, 8, col_lib)
    _wrap_poly(c, [(145, 34), (146, 26), (150, 26), (151, 34)], col_lib)
    # Head & spiked crown hint
    _wrap_rect(c, 147, 23, 2, 3, col_lib_hi)
    c.set(146, 22, col_lib_hi)
    c.set(148, 22, col_lib_hi)
    c.set(150, 22, col_lib_hi)
    # Raised right arm holding torch high!
    _wrap_line(c, 149, 27, 152, 20, col_lib)
    c.set(152, 19, shade(BG_SKYLINE_BASE, 26))
    c.set(152, 18, shade(BG_SKYLINE_BASE, 30))

    # --- Landmark 3: Empire State Building (centered x=256) ---
    col_esb = shade(BG_SKYLINE_BASE, 2)
    _wrap_rect(c, 240, 30, 32, h - 30, col_esb)
    _wrap_hline(c, 240, 30, 32, shade(col_esb, 14))
    # Art-Deco setbacks
    _wrap_rect(c, 244, 22, 24, 8, shade(col_esb, 2))
    _wrap_hline(c, 244, 22, 24, shade(col_esb, 16))
    _wrap_rect(c, 248, 14, 16, 8, shade(col_esb, 4))
    _wrap_hline(c, 248, 14, 16, shade(col_esb, 18))
    _wrap_rect(c, 251, 10, 10, 4, shade(col_esb, 6))
    _wrap_hline(c, 251, 10, 10, shade(col_esb, 20))
    # Vertical side rim shading
    _wrap_vline(c, 248, 14, h - 14, shade(col_esb, 12))
    _wrap_vline(c, 263, 14, h - 14, shade(col_esb, -12))
    # Mooring mast + spire needle
    _wrap_rect(c, 254, 6, 4, 4, shade(col_esb, 10))
    _wrap_vline(c, 255, 2, 4, shade(col_esb, 18))
    _wrap_vline(c, 256, 0, 6, shade(col_esb, 22))

    # --- Landmark 4: Chrysler Building (centered x=376) ---
    col_chr = shade(BG_SKYLINE_BASE, -2)
    _wrap_rect(c, 366, 26, 20, h - 26, col_chr)
    _wrap_rect(c, 369, 20, 14, 6, shade(col_chr, 4))
    _wrap_hline(c, 369, 20, 14, shade(col_chr, 18))
    # Iconic terraced Art-Deco crown arches!
    tiers = [(12, 17, 3), (10, 14, 3), (8, 11, 3), (4, 8, 3)]
    for tw, ty, th in tiers:
        tx0 = 376 - tw // 2
        _wrap_rect(c, tx0, ty, tw, th, shade(col_chr, 8))
        _wrap_hline(c, tx0, ty, tw, shade(col_chr, 24))
        # Tiny dark arched crown slits
        for wx in range(tx0 + 1, tx0 + tw - 1, 2):
            c.set(wx % w, ty + 1, shade(col_chr, -16))
    # Needle spire
    _wrap_vline(c, 376, 1, 7, shade(col_chr, 22))
    _wrap_vline(c, 375, 4, 4, shade(col_chr, 14))

    # Sparse distant atmospheric window glints
    win_hi = with_alpha(P.BRIGHT, 62)
    win_dk = with_alpha(P.DEEP, 44)
    for wy in range(16, h - 10, 4):
        for wx in range(0, w, 3):
            if c.px[wx, wy][3] == 0:
                continue
            roll = hash2d(wx, wy, 212) % 17
            if roll == 0:
                c.set(wx, wy, win_hi)
            elif roll == 1:
                c.set(wx, wy, win_dk)

    _fade_skyline_bottom(c, BG_SKYLINE_BASE, fade_h=8)
    return c


def _draw_water_tower(c: Canvas, tx: int, roof_y: int, col: RGBA) -> None:
    """Classic NYC rooftop wooden water tower on angled stilts."""
    wt_col = shade(col, -6)
    hi_col = shade(col, 14)
    dk_col = shade(col, -16)
    # 4 timber stilts
    _wrap_line(c, tx + 2, roof_y, tx + 3, roof_y - 7, dk_col)
    _wrap_line(c, tx + 10, roof_y, tx + 9, roof_y - 7, dk_col)
    _wrap_vline(c, tx + 5, roof_y - 7, 7, dk_col)
    _wrap_vline(c, tx + 7, roof_y - 7, 7, dk_col)
    # Cross brace
    _wrap_line(c, tx + 2, roof_y - 2, tx + 10, roof_y - 5, wt_col)
    # Wooden barrel with hoop bands
    _wrap_rect(c, tx + 1, roof_y - 17, 11, 10, wt_col)
    _wrap_vline(c, tx + 1, roof_y - 17, 10, hi_col)
    _wrap_vline(c, tx + 11, roof_y - 17, 10, dk_col)
    _wrap_hline(c, tx + 1, roof_y - 15, 11, dk_col)
    _wrap_hline(c, tx + 1, roof_y - 11, 11, dk_col)
    _wrap_hline(c, tx + 1, roof_y - 8, 11, dk_col)
    # Conical shingled roof + tiny finial
    _wrap_poly(c, [(tx, roof_y - 17), (tx + 6, roof_y - 23), (tx + 12, roof_y - 17)], shade(col, 2))
    _wrap_line(c, tx, roof_y - 17, tx + 6, roof_y - 23, hi_col)
    _wrap_vline(c, tx + 6, roof_y - 25, 2, hi_col)


def _draw_fire_escape(c: Canvas, fx: int, y_top: int, y_bot: int, bw: int, col: RGBA) -> None:
    """Zig-zag iron fire escape balconies & diagonal ladders across a brownstone."""
    iron = shade(col, -20)
    rail_hi = shade(col, 8)
    esc_w = min(14, max(8, bw - 8))
    step = 13
    floors = list(range(y_top, y_bot - 6, step))
    for i, fy in enumerate(floors):
        # Balcony floor & railing
        _wrap_hline(c, fx, fy + 4, esc_w, iron)
        _wrap_hline(c, fx, fy, esc_w, iron)
        _wrap_hline(c, fx, fy + 1, esc_w, rail_hi)
        for rx in range(0, esc_w + 1, 3):
            _wrap_vline(c, fx + min(rx, esc_w - 1), fy, 5, iron)
        # Diagonal zig-zag stair down to next landing
        if i + 1 < len(floors):
            if i % 2 == 0:
                _wrap_line(c, fx + 2, fy + 4, fx + esc_w - 2, fy + step, iron)
            else:
                _wrap_line(c, fx + esc_w - 2, fy + 4, fx + 2, fy + step, iron)
        else:
            # Drop ladder hint on bottom landing
            _wrap_vline(c, fx + esc_w - 3, fy + 4, 5, iron)


def _draw_steam_vent(c: Canvas, vx: int, roof_y: int, col: RGBA, seed: int) -> None:
    _wrap_rect(c, vx, roof_y - 5, 3, 5, shade(col, -10))
    _wrap_hline(c, vx - 1, roof_y - 6, 5, shade(col, 14))
    # Subtle soft atmospheric steam wisp (kept within base midground luminance for clean tinting)
    for i in range(4):
        sx = (vx + 1 + i + (seed % 2)) % c.width
        sy = roof_y - 8 - i * 2
        if sy >= 2:
            c.set(sx, sy, with_alpha(P.LIGHT, 95 - i * 18))
            if i < 2:
                c.set((sx + 1) % c.width, sy - 1, with_alpha(P.MID_LIGHT, 65 - i * 14))


def _make_midground_nyc(seed: int, water_tower_indices: set[int],
                        fire_escape_indices: set[int], vent_indices: set[int],
                        window_alpha: int) -> Canvas:
    w, h = 480, 97
    c = Canvas(w, h)
    rng = random.Random(seed)

    # Generate seamless row of brownstone & mid-rise brick buildings summing to exactly 480px.
    x = 0
    buildings: list[Tuple[int, int, int]] = []
    while x < w:
        bw = rng.randint(24, 42)
        if x + bw > w:
            bw = w - x
            if bw < 16 and buildings:
                px, pbw, pbh = buildings.pop()
                buildings.append((px, pbw + bw, pbh))
                break
        bh = rng.randint(42, 74)
        buildings.append((x, bw, bh))
        x += bw

    for idx, (tx, bw, bh) in enumerate(buildings):
        top = h - bh
        # Neutral slate tones matching midground luminance (80..160, mean ~107).
        # Very subtle warm/cool variation so brownstone feel reads even before tinting.
        tint_shift = (idx % 3 - 1) * 3
        base = (
            max(0, min(255, MID_SKYLINE_BASE[0] + rng.randint(-5, 6) + tint_shift)),
            max(0, min(255, MID_SKYLINE_BASE[1] + rng.randint(-5, 6))),
            max(0, min(255, MID_SKYLINE_BASE[2] + rng.randint(-5, 6) - tint_shift)),
            255,
        )
        _wrap_rect(c, tx, top, bw, bh, base)
        # Subtle horizontal brick course texture
        for by in range(top + 6, h - 12, 4):
            _wrap_hline(c, tx + 1, by, bw - 2, shade(base, -4))

        # Edge shading & brownstone top cornice molding
        _wrap_vline(c, tx, top, bh, shade(base, 10))
        _wrap_vline(c, tx + bw - 1, top, bh, shade(base, -12))
        _wrap_hline(c, tx - 1, top, bw + 2, shade(base, 22))
        _wrap_hline(c, tx, top + 1, bw, shade(base, 12))
        _wrap_hline(c, tx, top + 2, bw, shade(base, -14))
        _wrap_hline(c, tx, top + 4, bw, shade(base, 8))

        # Recessed rooftop parapet bulkheads on a few buildings
        if idx in water_tower_indices and bw >= 20:
            _draw_water_tower(c, tx + (bw - 13) // 2, top, base)
        elif idx in vent_indices:
            _draw_steam_vent(c, tx + bw // 3, top, base, seed + idx)
            if bw >= 30:
                _wrap_rect(c, tx + bw - 12, top - 6, 9, 6, shade(base, -8))
                _wrap_hline(c, tx + bw - 12, top - 6, 9, shade(base, 14))
        elif rng.random() < 0.45 and bw >= 22:
            # Small brick stair bulkhead
            _wrap_rect(c, tx + 4, top - 7, 11, 7, shade(base, -5))
            _wrap_hline(c, tx + 4, top - 7, 11, shade(base, 16))
            _wrap_vline(c, tx + bw - 6, top - 14, 14, shade(base, 12))

        # Window grids (lit warm-muted & dark recessed panes)
        win_lit = with_alpha(P.BRIGHT, window_alpha)
        win_warm = with_alpha(P.GLASS_LIT_WARM, int(window_alpha * 0.85))
        win_dk = with_alpha(P.DEEP, int(window_alpha * 0.95))
        for wy in range(top + 8, h - 14, 9):
            for wx in range(tx + 4, tx + bw - 5, 6):
                roll = hash2d(wx, wy, seed) % 10
                if roll in (0, 1):
                    wcol = win_warm if roll == 0 else win_lit
                elif roll in (2, 3, 4, 5):
                    wcol = win_dk
                else:
                    continue
                _wrap_rect(c, wx, wy, 3, 5, wcol)
                # Subtle brownstone window lintel & sill
                _wrap_hline(c, wx, wy - 1, 3, shade(base, -12))
                _wrap_hline(c, wx, wy + 5, 3, shade(base, 14))

        # Iconic zig-zag fire escape mounted over facade
        if idx in fire_escape_indices and bw >= 24:
            _draw_fire_escape(c, tx + (bw - 12) // 2, top + 12, h - 16, bw, base)

    _fade_skyline_bottom(c, MID_SKYLINE_BASE, fade_h=12)
    return c


def make_midground1() -> Canvas:
    return _make_midground_nyc(
        seed=401,
        water_tower_indices={1, 4, 8, 12},
        fire_escape_indices={0, 3, 6, 9, 13},
        vent_indices={2, 5, 10},
        window_alpha=90,
    )


def make_midground2() -> Canvas:
    return _make_midground_nyc(
        seed=719,
        water_tower_indices={0, 5, 9, 11},
        fire_escape_indices={2, 4, 7, 10, 14},
        vent_indices={1, 6, 12},
        window_alpha=105,
    )


# =============================================================================
# 6. BOMB (40x80 = 1x2 vertical grid of 40x40)
#    Top frame: Giant classic yellow NYC taxi cab plummeting nose-down
#    Bottom frame: Crumpled yellow taxi embedded nose-first into the roof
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
        # Angle: +u points nose-down steeply in falling frame, tilted crooked in impact frame.
        if not spent:
            cx, cy = 20.0, oy + 21.0
            ang = 1.24  # ~71 degrees nose-down
            # Falling motion streaks trailing upward behind tail
            c.vline(9, oy + 2, 8, with_alpha(P.WHITE, 190))
            c.vline(16, oy + 0, 6, with_alpha(P.WHITE, 170))
            c.vline(27, oy + 3, 7, with_alpha(P.BRIGHT, 160))
        else:
            cx, cy = 20.0, oy + 25.0
            ang = 0.58  # crumpled tilted wedge embedded into the rooftop!
            # Impact dust/rubble crater cloud at bottom
            c.dither_circle(16, oy + 35, 9.0, with_alpha(P.DEEP, 185), 0.88)
            c.dither_circle(25, oy + 36, 8.0, with_alpha(P.MID_DARK, 175), 0.82)
            c.dither_circle(21, oy + 32, 5.5, with_alpha(P.LIGHT, 130), 0.72)

        # Dark outline hull for crisp readability
        _draw_rotated_rect(c, cx, cy, ang, -14.5, -6.5, 14.5 if not spent else 11.5, 6.5, P.VOID)
        # Main yellow NYC taxi chassis
        _draw_rotated_rect(c, cx, cy, ang, -13.5, -5.5, 13.5 if not spent else 10.0, 5.5, NY.TAXI)
        # Upper lit edge & lower shadow band
        _draw_rotated_rect(c, cx, cy, ang, -13.0, -5.5, 12.5 if not spent else 9.0, -3.5, NY.TAXI_HI)
        _draw_rotated_rect(c, cx, cy, ang, -13.0, 2.5, 12.5 if not spent else 9.0, 5.5, NY.TAXI_SH)
        if spent:
            # Crumpled accordion nose crease + popped trunk lid sticking up behind
            _draw_rotated_rect(c, cx, cy, ang - 0.55, -14.0, -7.8, -7.0, -4.5, NY.TAXI_HI)
            c.line(cx + 5, cy + 1, cx + 10, cy + 8, P.VOID)

        # Raised cabin roofline & windows (glass side)
        _draw_rotated_rect(c, cx, cy, ang, -6.5, -10.5, 5.5, -4.5, P.VOID)
        _draw_rotated_rect(c, cx, cy, ang, -5.5, -9.5, 4.5, -4.5, NY.TAXI)
        win_col = P.SHADOW if spent else P.GLASS_LIGHT
        _draw_rotated_rect(c, cx, cy, ang, -4.5, -8.5, -0.5, -4.8, win_col)
        _draw_rotated_rect(c, cx, cy, ang, 0.5, -8.5, 3.8, -4.8, win_col)
        if not spent:
            _draw_rotated_rect(c, cx, cy, ang, 1.0, -8.2, 2.2, -5.2, P.WHITE)
        else:
            # Cracked windshield sparks!
            c.line(cx - 2, cy - 6, cx + 4, cy - 1, P.EMBER)
            c.line(cx + 3, cy - 7, cx - 1, cy - 1, P.WARN)

        # Classic black/white checkerboard stripe down the yellow taxi door!
        ca, sa = math.cos(ang), math.sin(ang)
        for i in range(9):
            u = -8.5 + i * 2.0
            for j in range(2):
                v = -1.2 + j * 1.6
                col = P.VOID if (i + j) % 2 == 0 else P.WHITE
                px = int(round(cx + u * ca - v * sa))
                py = int(round(cy + u * sa + v * ca))
                c.set(px, py, col)
                c.set(px + 1, py, col)

        # Iconic TAXI roof medallion sign!
        if not spent:
            _draw_rotated_rect(c, cx, cy, ang, -2.5, -13.2, 2.5, -10.2, P.VOID)
            _draw_rotated_rect(c, cx, cy, ang, -1.8, -12.4, 1.8, -10.7, P.WHITE)
            _draw_rotated_rect(c, cx, cy, ang, -1.2, -12.0, 1.2, -11.0, NY.TAXI_HI)
        else:
            # Knocked-askew dangling taxi roof light
            _draw_rotated_rect(c, cx + 4, cy - 2, ang + 0.5, -2.5, -13.0, 2.5, -10.0, P.VOID)
            _draw_rotated_rect(c, cx + 4, cy - 2, ang + 0.5, -1.5, -12.2, 1.5, -10.6, P.WARN)

        # Black tires (rear & front wheels)
        for wu in (-8.0, 7.0 if not spent else 4.5):
            wx = cx + wu * ca - 5.5 * sa
            wy = cy + wu * sa + 5.5 * ca
            c.circle(wx, wy, 3.2, P.VOID)
            c.circle(wx, wy, 1.5, P.MID_LIGHT)
            c.set(int(round(wx)), int(round(wy)), P.BRIGHT)

        # Tail lights (red) and headlights (bright yellow/white)
        rx = cx + (-13.5) * ca - (-1.0) * sa
        ry = cy + (-13.5) * sa + (-1.0) * ca
        c.circle(rx, ry, 1.8, NY.RED_HI)
        if not spent:
            hx = cx + 13.5 * ca - (-1.0) * sa
            hy = cy + 13.5 * sa + (-1.0) * ca
            c.circle(hx, hy, 2.1, P.WHITE)
            c.set(int(round(hx)), int(round(hy + 2)), NY.TAXI_HI)
        else:
            # Crumpled front sparks + loose bouncing hubcap/rubble pixels
            c.set(31, oy + 32, P.EMBER)
            c.set(33, oy + 29, P.WARN)
            c.set(11, oy + 31, P.EMBER)
            c.set(27, oy + 28, P.WHITE)
            c.set(10, oy + 36, P.MID_LIGHT)
            c.set(32, oy + 36, P.LIGHT)

    return c


# =============================================================================
# 7. DARK TOWER (128x128)
#    Tall Art-Deco spire silhouette in muted skyline grey with a playful pixel
#    giant ape clinging near the top waving one arm!
# =============================================================================

def make_dark_tower() -> Canvas:
    c = Canvas(128, 128)

    # Lower Art-Deco base & stepped shoulders
    c.polygon([(36, 128), (40, 56), (88, 56), (92, 128)], P.DEEP)
    # Buttress fins flanking lower tower
    c.polygon([(22, 128), (38, 80), (40, 128)], P.VOID)
    c.polygon([(106, 128), (90, 80), (88, 128)], P.VOID)

    # Stepped Art-Deco setbacks
    c.rect(42, 42, 44, 16, P.DEEP)
    c.rect(46, 30, 36, 14, P.SHADOW)
    c.rect(52, 20, 24, 12, P.DARK)
    c.rect(56, 14, 16, 7, P.MID_DARK)
    c.polygon([(58, 14), (64, 4), (70, 14)], P.MID_DARK)
    # Slender spire mast & beacon light
    c.vline(63, 2, 12, P.MID)
    c.vline(64, 1, 13, P.MID_LIGHT)
    c.circle(64, 2.0, 1.8, P.BEACON)

    # Architectural highlights & shadow rims
    c.vline(40, 56, 72, P.MID_DARK)
    c.vline(87, 56, 72, P.VOID)
    c.hline(42, 42, 44, P.MID_LIGHT)
    c.hline(46, 30, 36, P.MID_LIGHT)
    c.hline(52, 20, 24, P.MID_LIGHT)
    c.hline(56, 14, 16, P.LIGHT)
    # Vertical Art-Deco fluted ribs
    for rx in (49, 58, 69, 78):
        c.vline(rx, 44, 84, P.SHADOW)

    # Recessed window rows (matching muted dark_tower luminance)
    for y in range(60, 124, 7):
        for wx in (44, 52, 62, 72, 80):
            roll = hash2d(wx, y, 1933) % 7
            col = P.GLASS_LIT_WARM if roll == 0 else (P.MID if roll == 1 else P.GLASS_DARK)
            c.rect(wx, y, 3, 4, col)
    for y in range(46, 56, 5):
        for wx in (47, 55, 63, 71, 78):
            c.rect(wx, y, 3, 3, P.GLASS_LIT_WARM if (wx + y) % 5 == 0 else P.GLASS_DARK)
    for wx in (54, 60, 66, 72):
        c.rect(wx, 34, 2, 4, P.GLASS_DARK)

    # --- Playful Giant Ape silhouette clinging to the left upper shoulder & waving! ---
    ape = P.VOID
    ape_mid = P.SHADOW
    ape_rim = P.LIGHT

    # Clinging torso & arched muscular back hugging the Art-Deco setback
    c.circle(47, 34, 6.4, ape)
    c.circle(50, 41, 5.4, ape)
    c.capsule(49, 35, 54, 47, 4.3, ape)
    # Bent legs clutching lower ledge
    c.capsule(48, 44, 44, 49, 2.5, ape)
    c.capsule(44, 49, 49, 53, 2.1, ape)
    c.capsule(52, 44, 57, 49, 2.4, ape)
    # Right arm gripping tower shaft/mast tightly!
    c.capsule(50, 31, 61, 25, 2.2, ape)
    c.circle(62, 25, 2.2, ape_mid)
    # Head in iconic tilted ape silhouette with pronounced brow & snout
    c.circle(42, 25, 4.2, ape)
    c.circle(38, 26, 2.3, ape)
    c.set(41, 24, ape_rim)      # brow glint pixel
    c.set(39, 24, P.BRIGHT)     # tiny expressive eye glint!
    # Left long muscular arm raised high waving playfully against open sky!
    c.capsule(43, 30, 34, 21, 2.6, ape)
    c.capsule(34, 21, 31, 12, 2.2, ape)
    # Waving giant hand with splayed fingers!
    c.circle(31, 10, 2.5, ape)
    c.line(29, 9, 27, 6, ape)
    c.line(31, 8, 30, 5, ape)
    c.line(33, 8, 34, 5, ape)
    c.line(34, 10, 37, 9, ape)
    # Crisp subtle rim-light pixels so ape separates cleanly from tower silhouette
    c.line(41, 29, 42, 39, ape_mid)
    c.line(42, 40, 46, 46, ape_mid)
    c.line(33, 21, 30, 12, ape_rim)
    c.set(28, 7, ape_rim)
    c.set(30, 5, ape_rim)
    c.set(34, 6, ape_rim)
    c.set(40, 21, ape_rim)
    c.set(44, 49, ape_rim)
    c.set(52, 33, ape_mid)      # shoulder edge highlight against darker setback
    c.set(53, 37, ape_mid)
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
    "dark_tower-filled.png": make_dark_tower,
}


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--out",
        type=Path,
        default=Path("Assets/images/city/newyork"),
        help="Output directory for New York city PNG assets",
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
