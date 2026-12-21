#!/usr/bin/env python3
"""Deterministic generator for Verge's Wave 4B New Delhi (新德里) original pixel-art pack.

Generates 15 New Delhi-themed RGBA PNGs directly into Assets/images/city/newdelhi/
matching exact dimensions, frame layouts, and tint-friendly skyline luminance of
Assets/images/. Reuses Canvas, P, IK helpers, _stamp_map, and skyline base constants
from scripts/generate_art.py without modifying any existing repository files.

Usage:
    python3 scripts/generate_city_newdelhi.py
    python3 scripts/generate_city_newdelhi.py --out Assets/images/city/newdelhi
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
# New Delhi Palette (Foreground sprites & street props)
# Skylines stay strictly neutral cool-slate around BG_SKYLINE_BASE / MID_SKYLINE_BASE
# so Theme.swift tints all themes cleanly with zero visible seams.
# =============================================================================
class DEL:
    # Hero: New Delhi tech-park commuter
    SKIN = (204, 146, 102, 255)
    SKIN_HI = (232, 178, 132, 255)
    SKIN_SH = (158, 104, 68, 255)
    HAIR = (28, 24, 26, 255)
    HAIR_HI = (68, 58, 62, 255)
    GLASSES = (232, 244, 252, 255)

    # Tailored Nehru-style vest/jacket (stages 0..2)
    VEST = (42, 68, 114, 255)
    VEST_HI = (82, 118, 174, 255)
    VEST_SH = (28, 46, 80, 255)
    VEST_DK = (18, 28, 52, 255)
    BUTTON = (240, 196, 82, 255)

    # Patterned saffron-crimson-teal commuter scarf (stages 0..2)
    SCARF = (236, 118, 38, 255)
    SCARF_HI = (254, 192, 76, 255)
    SCARF_DK = (168, 58, 26, 255)
    SCARF_TEAL = (44, 158, 152, 255)

    # Shoulder leather satchel (stage 0)
    BAG = (152, 92, 48, 255)
    BAG_HI = (198, 136, 82, 255)
    BAG_DK = (92, 52, 24, 255)
    STRAP = (108, 64, 34, 255)

    # Crisp white shirt (under vest & hero in stage 3)
    SHIRT = (240, 242, 246, 255)
    SHIRT_SH = (188, 196, 210, 255)

    # Ribbed white tank top (stage 4)
    TANK = (244, 246, 250, 255)
    TANK_RIB = (204, 212, 224, 255)

    # Trousers & loafers
    PANTS = (54, 56, 68, 255)
    PANTS_HI = (94, 98, 116, 255)
    PANTS_BACK = (32, 34, 42, 255)
    SHOE = (62, 38, 26, 255)
    SHOE_HI = (132, 88, 58, 255)
    SHOE_SOLE = (26, 20, 18, 255)
    BELT = (34, 26, 22, 255)
    BUCKLE = (232, 188, 84, 255)

    # Flying sweat droplets (stage 4!)
    SWEAT = (138, 214, 252, 255)
    SWEAT_HI = (224, 246, 255, 255)

    # Street props: wood, cane, auto-rickshaw, spices, chai, brass
    WOOD = (148, 102, 58, 255)
    WOOD_HI = (194, 144, 92, 255)
    WOOD_SH = (106, 68, 38, 255)
    WOOD_DK = (66, 40, 22, 255)

    CANE = (192, 152, 88, 255)
    CANE_HI = (228, 192, 126, 255)
    CANE_SH = (138, 102, 52, 255)
    CANE_DK = (86, 62, 30, 255)

    # Spices & festive colors
    TURMERIC = (246, 194, 42, 255)
    TURMERIC_HI = (255, 228, 118, 255)
    CHILI = (214, 44, 42, 255)
    CHILI_HI = (248, 96, 78, 255)
    CHILI_DK = (138, 24, 24, 255)
    SAFFRON = (238, 122, 32, 255)
    SAFFRON_HI = (254, 178, 76, 255)
    CORIANDER = (62, 152, 68, 255)
    CORIANDER_HI = (118, 202, 108, 255)
    MAGENTA = (204, 48, 124, 255)
    MAGENTA_HI = (244, 108, 172, 255)
    MAGENTA_DK = (128, 24, 76, 255)
    MARIGOLD = (250, 168, 36, 255)
    MARIGOLD_HI = (255, 218, 98, 255)

    # Iconic Delhi green/yellow auto-rickshaw
    AUTO_GREEN = (32, 134, 68, 255)
    AUTO_GREEN_HI = (78, 184, 108, 255)
    AUTO_GREEN_DK = (18, 82, 42, 255)
    AUTO_YELLOW = (248, 206, 42, 255)
    AUTO_YELLOW_HI = (255, 238, 128, 255)
    AUTO_YELLOW_SH = (196, 152, 24, 255)

    # Terracotta masala chai cup (kulhad) & diya
    CLAY = (188, 98, 56, 255)
    CLAY_HI = (224, 136, 88, 255)
    CLAY_SH = (136, 64, 34, 255)
    CLAY_DK = (88, 38, 20, 255)
    CHAI = (208, 146, 88, 255)
    CHAI_FOAM = (248, 234, 208, 255)
    STEAM = (238, 242, 248, 215)

    # Peacock feather jewel tones
    PEACOCK_TEAL = (24, 146, 138, 255)
    PEACOCK_EMERALD = (44, 188, 118, 255)
    PEACOCK_BLUE = (36, 86, 198, 255)
    PEACOCK_EYE = (18, 36, 112, 255)

    # Brass / gold & glowing oil lamp flame
    BRASS = (218, 170, 56, 255)
    BRASS_HI = (254, 224, 122, 255)
    BRASS_SH = (162, 116, 32, 255)
    BRASS_DK = (104, 70, 18, 255)
    FLAME_CORE = (255, 252, 214, 255)
    FLAME_MID = (254, 194, 54, 255)
    FLAME_OUT = (238, 102, 34, 255)

    # Iron & painted wood drum/bell accents
    IRON = (42, 46, 56, 255)
    IRON_HI = (102, 110, 128, 255)
    IRON_DK = (20, 22, 28, 255)
    CREAM = (244, 234, 208, 255)
    CREAM_SH = (204, 190, 158, 255)

    # Turquoise kite / sky bird accent
    TURQ = (36, 174, 188, 255)
    TURQ_HI = (108, 224, 232, 255)
    TURQ_DK = (20, 108, 124, 255)
    ROYAL = (48, 86, 192, 255)
    ROYAL_HI = (104, 146, 236, 255)
    BAMBOO = (92, 62, 34, 255)
    BAMBOO_HI = (154, 112, 64, 255)


# =============================================================================
# Wrap-safe helpers for horizontally seamless skyline tiles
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
        if 0 <= y + i < c.height:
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


def _wrap_circle(c: Canvas, cx: float, cy: float, r: float, col: RGBA) -> None:
    cw = c.width
    r2 = r * r
    min_y = max(0, int(math.floor(cy - r - 1)))
    max_y = min(c.height - 1, int(math.ceil(cy + r + 1)))
    min_x = int(math.floor(cx - r - 1))
    max_x = int(math.ceil(cx + r + 1))
    for y in range(min_y, max_y + 1):
        dy = (y + 0.5) - cy
        for x in range(min_x, max_x + 1):
            dx = (x + 0.5) - cx
            if dx * dx + dy * dy <= r2:
                c.set(x % cw, y, col)


def _wrap_clear_rect(c: Canvas, x: int, y: int, w: int, h: int) -> None:
    cw = c.width
    for yy in range(max(0, y), min(c.height, y + h)):
        for xx in range(x, x + w):
            c.px[xx % cw, yy] = P.TRANS


def _wrap_onion_dome(c: Canvas, cx: float, base_y: float, rx: float, h: float,
                     col: RGBA, hi: RGBA, dk: RGBA) -> None:
    """Draw a graceful Mughal onion dome silhouette centered on cx rising from base_y."""
    cw = c.width
    top_y = base_y - h
    for yy in range(max(0, int(math.floor(top_y))), min(c.height, int(math.ceil(base_y)) + 1)):
        t = (base_y - (yy + 0.5)) / max(1e-4, h)  # 0 at base, 1 at tip
        if t < 0.0 or t > 1.0:
            continue
        # Bulbous onion curve: pinches slightly at neck, swells around t=0.35, tapers to ogee tip.
        if t < 0.14:
            width = rx * (0.78 + 0.22 * (t / 0.14))
        elif t < 0.42:
            s = (t - 0.14) / 0.28
            width = rx * (1.0 + 0.10 * math.sin(s * math.pi))
        else:
            s = max(0.0, min(1.0, (t - 0.42) / 0.58))
            width = rx * ((1.0 - s) ** 0.78) * (1.0 + 0.12 * (1.0 - s) * s)
        hw = max(0, int(round(width)))
        x0 = int(round(cx)) - hw
        x1 = int(round(cx)) + hw
        for xx in range(x0, x1 + 1):
            if xx == x0:
                c.set(xx % cw, yy, hi)
            elif xx == x1:
                c.set(xx % cw, yy, dk)
            elif xx < cx - rx * 0.25 and t > 0.25:
                c.set(xx % cw, yy, shade(col, 6))
            else:
                c.set(xx % cw, yy, col)
    # Lotus spire finial
    fx = int(round(cx))
    fy = int(round(top_y))
    _wrap_vline(c, fx, max(0, fy - 4), 4, hi)
    c.set(fx % cw, max(0, fy - 1), col)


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


# =============================================================================
# 1. NEW DELHI TECH-PARK COMMUTER (1140x30 RGBA, 38 frames of 30x30 x 5 stages)
#    Stage 0 (player.png):        Tailored vest/jacket + patterned scarf + shoulder satchel + shoes
#    Stage 1 (player-stage1.png): Satchel gone (vest + scarf + shoes remain)
#    Stage 2 (player-stage2.png): Shoes gone (barefoot running; vest + scarf remain)
#    Stage 3 (player-stage3.png): Vest/scarf off, crisp white shirt (barefoot)
#    Stage 4 (player-stage4.png): White tank top + barefoot + flying sweat
#    Indices: 0..15 run, 16..19 jump, 20..26 fall, 27..37 stumble (28 = slide)
# =============================================================================

def _draw_delhi_commuter_frame(c: Canvas, ox: int, frame: int, stage: int) -> None:
    has_satchel = (stage == 0)
    has_shoes = (stage <= 1)
    has_vest_scarf = (stage <= 2)
    has_shirt = (stage <= 3)
    heavy_sweat = (stage >= 4)

    thigh_l = 6.5
    shin_l = 6.5
    upper_arm_l = 4.6
    forearm_l = 4.5

    def draw_leg_ik(hx: float, hy: float, fx: float, fy: float, is_front: bool, toe_pitch: float = 0.0) -> None:
        kx, ky, afx, afy = _solve_ik(hx, hy, fx, fy, thigh_l, shin_l, bend_dir=-1.0)
        pants = DEL.PANTS if is_front else DEL.PANTS_BACK
        c.capsule(ox + hx, hy, ox + kx, ky, 1.5, pants)
        c.capsule(ox + kx, ky, ox + afx, min(28.0, afy), 1.2, pants)
        if is_front:
            c.line(ox + hx + 0.85, hy, ox + kx + 0.85, ky, DEL.PANTS_HI)
        if has_shoes:
            sc = DEL.SHOE if is_front else DEL.SHOE_SOLE
            fy_cl = min(28.5, afy)
            tx = afx + 2.6
            ty = max(22.0, min(28.5, fy_cl + toe_pitch))
            c.capsule(ox + afx - 0.5, fy_cl, ox + tx, ty, 0.92, sc)
            if is_front:
                c.set(ox + int(round(afx + 1.4)), min(28, int(round(fy_cl - 0.3))), DEL.SHOE_HI)
                c.set(ox + int(round(tx - 0.2)), min(28, int(round(ty - 0.2))), DEL.SHOE_HI)
        else:
            skin_c = DEL.SKIN if is_front else DEL.SKIN_SH
            fy_cl = min(28.5, afy)
            c.capsule(ox + afx - 0.3, fy_cl, ox + afx + 2.1, min(28.5, fy_cl + toe_pitch * 0.6), 0.82, skin_c)
            c.set(ox + int(round(afx)), min(27, int(round(fy_cl - 1.0))), skin_c)
            if is_front:
                c.set(ox + int(round(afx + 1.9)), min(28, int(round(fy_cl))), DEL.SKIN_HI)

    def draw_arm_ik(sx: float, sy: float, hx: float, hy: float, is_front: bool) -> None:
        ex, ey, ahx, ahy = _solve_ik(sx, sy, hx, hy, upper_arm_l, forearm_l, bend_dir=1.0)
        if has_vest_scarf or has_shirt:
            # Crisp white shirt sleeves underneath the sleeveless Nehru vest (stages 0..2) or solo (stage 3)
            sleeve = DEL.SHIRT if is_front else DEL.SHIRT_SH
            cuff = DEL.SHIRT_SH if is_front else DEL.VEST_SH
        else:
            sleeve = DEL.SKIN if is_front else DEL.SKIN_SH
            cuff = None

        c.capsule(ox + sx, sy, ox + ex, ey, 1.2, sleeve)
        c.capsule(ox + ex, ey, ox + ahx, ahy, 1.0, sleeve)
        if is_front and has_vest_scarf:
            # Tailored vest shoulder cap accent
            c.circle(ox + sx + 0.2, sy + 0.2, 1.45, DEL.VEST)
            c.set(ox + int(round(sx - 0.5)), int(round(sy - 0.6)), DEL.VEST_HI)
        if cuff is not None:
            c.set(ox + int(round(ahx * 0.78 + ex * 0.22)), int(round(ahy * 0.78 + ey * 0.22)), cuff)
        c.circle(ox + ahx, ahy, 0.88, DEL.SKIN if is_front else DEL.SKIN_SH)

    def draw_scarf_tail(sx: float, sy: float, wave: float, lift: float) -> None:
        """Vibrant patterned commuter scarf tail whipping dynamically behind shoulders."""
        if not has_vest_scarf:
            return
        pts = []
        for i in range(6):
            t = i / 5.0
            px = sx - 1.5 - t * (5.6 + lift * 0.35)
            py = sy + 0.3 + math.sin(wave - t * 3.1) * (1.2 + t * 0.9) - t * lift * 0.45
            pts.append((ox + px, max(2.0, min(26.5, py))))
        for i in range(len(pts) - 1):
            x0, y0 = pts[i]
            x1, y1 = pts[i + 1]
            c.capsule(x0, y0, x1, y1, 0.95 - i * 0.06, DEL.SCARF_DK if i == 4 else DEL.SCARF)
        # Woven geometric saffron/gold/teal pattern ticks along scarf tail
        c.set(int(round(pts[1][0])), int(round(pts[1][1])), DEL.SCARF_HI)
        c.set(int(round(pts[2][0])), int(round(pts[2][1])), DEL.SCARF_TEAL)
        c.set(int(round(pts[3][0])), int(round(pts[3][1])), DEL.SCARF_HI)
        c.set(int(round(pts[4][0])), int(round(pts[4][1])), DEL.SCARF_TEAL)
        # Tiny fringe dot at tip
        c.set(int(round(pts[5][0] - 0.8)), int(round(pts[5][1])), DEL.SCARF_HI)

    def draw_satchel(hx: float, hy: float, sx: float, sy: float, bounce: float) -> None:
        """Leather messenger/laptop satchel hanging at rear hip with diagonal strap."""
        if not has_satchel:
            return
        # Satchel body perched smoothly at lower back/hip inside 30x30 cell
        bx = max(ox + 1, min(ox + 20, int(round(ox + hx - 7.0))))
        by = max(3, min(22, int(round(hy - 2.5 + bounce))))
        c.rect(bx, by, 7, 5, DEL.BAG_DK)
        c.rect(bx + 1, by + 1, 5, 3, DEL.BAG)
        c.hline(bx + 1, by + 1, 5, DEL.BAG_HI)
        c.hline(bx, by + 2, 7, DEL.BAG_DK)
        c.set(bx + 3, by + 2, DEL.BUCKLE)
        # Diagonal crossbody strap running from front shoulder to satchel (drawn over torso later or here)

    def draw_satchel_strap(hx: float, hy: float, sx: float, sy: float) -> None:
        if not has_satchel:
            return
        c.line(ox + sx + 1.1, sy - 0.3, ox + hx - 2.2, hy + 0.6, DEL.STRAP)
        c.set(ox + int(round((sx + hx) * 0.5 - 0.2)), int(round((sy + hy) * 0.5)), DEL.BUCKLE)

    def draw_torso(hx: float, hy: float, sx: float, sy: float, wave: float) -> None:
        dx, dy = sx - hx, sy - hy
        nx, ny = -dy, dx
        ln = max(1e-4, math.hypot(nx, ny))
        nx, ny = nx / ln, ny / ln

        if has_vest_scarf:
            body_col = DEL.VEST
        elif has_shirt:
            body_col = DEL.SHIRT
        else:
            body_col = DEL.TANK

        poly = [
            (ox + sx + nx * 2.3, sy + ny * 2.3),
            (ox + sx - nx * 2.0, sy - ny * 2.0),
            (ox + hx - nx * 1.9, hy - ny * 1.9),
            (ox + hx + nx * 2.4, hy + ny * 2.4),
        ]
        c.polygon(poly, body_col)
        mid_x = (hx * 0.62 + sx * 0.38) + 1.2
        mid_y = (hy * 0.62 + sy * 0.38)
        c.circle(ox + mid_x, mid_y, 1.85, body_col)

        if has_vest_scarf:
            # Tailored Nehru jacket/vest front edge, mandarin collar & brass buttons
            c.line(ox + sx - 1.5, sy, ox + hx - 1.6, hy, DEL.VEST_HI)
            c.line(ox + sx + 1.8, sy - 0.3, ox + hx + 1.8, hy, DEL.VEST_DK)
            c.set(ox + int(round(sx + 1.5)), int(round(sy + 0.5)), DEL.BUTTON)
            c.set(ox + int(round((sx + hx) * 0.5 + 1.5)), int(round((sy + hy) * 0.5)), DEL.BUTTON)
            c.set(ox + int(round(hx + 1.5)), int(round(hy - 0.8)), DEL.BUTTON)
            # Subtle pocket square / tech ID badge glint on chest
            c.set(ox + int(round(sx + 0.2)), int(round(sy + 2.2)), DEL.SHIRT)
            # Coiled scarf collar draped around neck
            c.capsule(ox + sx - 1.6, sy - 0.4, ox + sx + 2.0, sy - 0.1, 1.0, DEL.SCARF)
            c.set(ox + int(round(sx - 0.4)), int(round(sy - 0.5)), DEL.SCARF_HI)
            c.set(ox + int(round(sx + 0.9)), int(round(sy - 0.2)), DEL.SCARF_TEAL)
            c.set(ox + int(round(sx + 1.6)), int(round(sy + 1.0)), DEL.SCARF_HI)
            # Subtle trouser belt below vest hem
            c.hline(ox + int(round(hx - 1.6)), int(round(hy + 1.1)), 4, DEL.BELT)
            c.set(ox + int(round(hx + 1.8)), int(round(hy + 1.1)), DEL.BUCKLE)
            draw_satchel_strap(hx, hy, sx, sy)
        elif has_shirt:
            # Crisp white office shirt with subtle shade fold & fluttering shirttail
            c.line(ox + sx - 1.2, sy, ox + hx - 1.2, hy, DEL.SHIRT_SH)
            c.line(ox + sx + 1.7, sy, ox + hx + 1.6, hy, DEL.SHIRT_SH)
            c.set(ox + int(round(sx + 1.3)), int(round(sy + 0.4)), P.MID_LIGHT)
            c.hline(ox + int(round(hx - 1.7)), int(round(hy + 1.0)), 5, DEL.BELT)
            c.set(ox + int(round(hx + 1.9)), int(round(hy + 1.0)), DEL.BUCKLE)
            flap = math.sin(wave) * 0.7
            c.line(ox + hx - 1.6, hy + 0.5, ox + hx - 3.9, hy + 1.3 + flap, DEL.SHIRT)
        else:
            # Sleeveless white ribbed tank top + bare warm shoulder + belt
            c.line(ox + sx + 0.9, sy, ox + hx + 1.2, hy, DEL.TANK_RIB)
            c.line(ox + sx - 0.8, sy + 0.4, ox + hx - 0.6, hy, DEL.TANK_RIB)
            c.circle(ox + sx + 0.2, sy + 0.5, 1.3, DEL.SKIN)
            c.hline(ox + int(round(hx - 1.7)), int(round(hy + 1.0)), 5, DEL.BELT)
            c.set(ox + int(round(hx + 2.0)), int(round(hy + 1.0)), DEL.BUCKLE)

    def draw_sweat(hx: float, hy: float) -> None:
        if heavy_sweat:
            # Energetic flying sweat drops streaming off brow & head!
            ph = frame % 4
            drops = [
                (hx - 3.8 - (ph % 2) * 1.4, hy - 2.3 + (ph // 2) * 0.8),
                (hx - 5.8 - ph * 0.6, hy - 0.6 + (ph % 2) * 0.7),
                (hx - 3.2 - (ph % 3) * 0.8, hy + 0.9 + (ph % 2) * 0.6),
                (hx - 6.8 + (ph % 2) * 0.6, hy - 2.0 + (ph % 2) * 0.8),
                (hx + 1.8 + (ph % 2) * 0.8, hy - 3.6 - (ph % 2) * 0.5),
            ]
            for idx, (dx, dy) in enumerate(drops):
                ix = max(ox + 1, min(ox + 28, int(round(ox + dx))))
                iy = max(1, min(28, int(round(dy))))
                c.set(ix, iy, DEL.SWEAT)
                if idx < 3:
                    c.set(min(ox + 28, ix + 1), iy, DEL.SWEAT_HI)
        elif stage >= 3 and (frame % 4 in (0, 1)):
            c.set(max(ox + 1, int(round(ox + hx - 3.6))), max(1, int(round(hy - 1.9))), DEL.SWEAT)

    def draw_head(hx: float, hy: float, panicked: bool = False) -> None:
        c.circle(ox + hx, hy, 2.7, DEL.SKIN)
        c.set(ox + int(round(hx + 2.2)), int(round(hy + 0.2)), DEL.SKIN_HI)
        c.set(ox + int(round(hx + 1.0)), int(round(hy + 2.0)), DEL.SKIN_SH)
        # Full dark swept hair crown
        c.capsule(ox + hx - 2.4, hy - 1.1, ox + hx + 1.0, hy - 2.3, 1.05, DEL.HAIR)
        c.capsule(ox + hx - 2.3, hy + 0.5, ox + hx - 1.5, hy - 1.4, 0.9, DEL.HAIR)
        c.set(ox + int(round(hx - 0.5)), int(round(hy - 2.5)), DEL.HAIR_HI)
        if stage >= 3:
            c.line(ox + hx - 2.4, hy - 1.5, ox + hx - 4.0, hy - 2.6, DEL.HAIR)
        # Crisp glasses glint & dark temple frame (keeps face edge sharp!)
        c.hline(ox + int(round(hx - 0.6)), int(round(hy - 0.7)), 3, P.VOID)
        c.set(ox + int(round(hx + 0.6)), int(round(hy - 0.7)), DEL.GLASSES)
        c.set(ox + int(round(hx + 1.4)), int(round(hy - 0.7)), DEL.GLASSES)
        c.set(ox + int(round(hx + 1.4)), int(round(hy)), DEL.GLASSES)
        if panicked or stage >= 3:
            c.set(ox + int(round(hx + 1.6)), int(round(hy + 1.2)), P.VOID)
        draw_sweat(hx, hy)

    # ---- Slide crouch (frame 28) ----
    if frame == 28:
        hip_x, hip_y = 11.4, 24.0
        sh_x, sh_y = 8.9, 19.3
        draw_scarf_tail(sh_x, sh_y, wave=0.5, lift=2.2)
        draw_satchel(hip_x, hip_y, sh_x, sh_y, bounce=-0.5)
        draw_arm_ik(sh_x, sh_y + 0.4, 4.4, 27.6, is_front=False)
        draw_leg_ik(hip_x, hip_y, 11.8, 28.3, is_front=False)
        draw_torso(hip_x, hip_y, sh_x, sh_y, wave=0.5)
        draw_leg_ik(hip_x + 0.6, hip_y + 0.2, 22.8, 28.1, is_front=True, toe_pitch=-0.6)
        draw_arm_ik(sh_x + 0.8, sh_y + 0.4, 15.8, 20.6, is_front=True)
        draw_head(9.7, 15.7, panicked=True)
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
        c.circle(ox + sh_x + 0.4, sh_y - 1.2, 1.3, DEL.SKIN)

        ffx_o, ffy_o = _lerp_loop(_RUN_FOOT_OFFSETS, u)
        bfx_o, bfy_o = _lerp_loop(_RUN_FOOT_OFFSETS, u + 0.5)
        f_toe = -1.2 if ffx_o < -3.0 else (0.5 if ffx_o > 4.0 else 0.0)
        b_toe = -1.2 if bfx_o < -3.0 else (0.5 if bfx_o > 4.0 else 0.0)
        fhx_o, fhy_o = _lerp_loop(_RUN_HAND_OFFSETS, u + 0.5)
        bhx_o, bhy_o = _lerp_loop(_RUN_HAND_OFFSETS, u)

        draw_scarf_tail(sh_x, sh_y, wave=phase_rad * 2.0, lift=1.0 + abs(math.sin(phase_rad)) * 1.1)
        draw_satchel(hip_x, hip_y, sh_x, sh_y, bounce=math.sin(phase_rad * 2.0) * 0.9)
        draw_arm_ik(sh_x, sh_y + 0.4, sh_x + bhx_o, sh_y + bhy_o, is_front=False)
        draw_leg_ik(hip_x, hip_y, hip_x + bfx_o, hip_y + bfy_o, is_front=False, toe_pitch=b_toe)
        draw_torso(hip_x, hip_y, sh_x, sh_y, wave=phase_rad * 1.5)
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
        draw_scarf_tail(sh_x, sh_y, wave=0.9 + t * 2.0, lift=0.2 - t * 1.6)
        draw_satchel(hip_x, hip_y, sh_x, sh_y, bounce=t * 0.8)
        draw_arm_ik(sh_x, sh_y + 0.3, sh_x - 5.2, sh_y + 3.8, is_front=False)
        draw_leg_ik(hip_x, hip_y, hip_x - 5.8, hip_y + 10.6 - t * 1.4, is_front=False, toe_pitch=1.0)
        draw_torso(hip_x, hip_y, sh_x, sh_y, wave=t * 2.0)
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
        draw_scarf_tail(sh_x, sh_y, wave=wave * 2.0, lift=3.4)
        draw_satchel(hip_x, hip_y, sh_x, sh_y, bounce=-0.8 + math.sin(wave) * 0.6)
        draw_arm_ik(sh_x, sh_y + 0.3, sh_x - 6.0, sh_y - 2.6 + math.sin(wave) * 1.4, is_front=False)
        draw_leg_ik(hip_x, hip_y, hip_x - 6.2 + math.sin(wave) * 1.2, hip_y + 9.2, is_front=False)
        draw_torso(hip_x, hip_y, sh_x, sh_y, wave=wave * 1.8)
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
    draw_scarf_tail(sh_x, sh_y, wave=st * 7.2, lift=1.6)
    draw_satchel(hip_x, hip_y, sh_x, sh_y, bounce=0.4)
    draw_arm_ik(sh_x, sh_y + 0.3, sh_x - 5.2, min(27.5, sh_y + 4.4), is_front=False)
    draw_leg_ik(hip_x, hip_y, hip_x - 5.2 + st * 2.2, 28.4, is_front=False)
    draw_torso(hip_x, hip_y, sh_x, sh_y, wave=st * 7.5)
    draw_leg_ik(hip_x, hip_y, hip_x + 5.8, 28.4, is_front=True)
    draw_arm_ik(sh_x + 0.3, sh_y + 0.4, sh_x + 5.4, min(27.8, sh_y + 5.4), is_front=True)
    draw_head(hd_x, hd_y, panicked=True)


def make_player_stage(stage: int) -> Canvas:
    c = Canvas(1140, 30)
    for f in range(38):
        _draw_delhi_commuter_frame(c, f * 30, f, stage)
    return c


# =============================================================================
# 2. OBSTACLES (72x18 RGBA, 4 frames of 18x18, bottom-aligned at y=17)
#    0: Spice pushcart
#    1: Painted wooden crates
#    2: Green/yellow auto-rickshaw canopy rack
#    3: Chai tea table
# =============================================================================

def make_obstacles() -> Canvas:
    c = Canvas(72, 18)

    # --- Frame 0 (ox=0): Spice pushcart ---
    ox = 0
    # Push handle on left
    c.line(ox + 1, 8, ox + 3, 10, DEL.WOOD_DK)
    c.line(ox + 1, 7, ox + 3, 9, DEL.WOOD_HI)
    # Conical vibrant spice mounds heaped inside cart bed (turmeric, chili, coriander, saffron)
    c.polygon([(ox + 3, 10), (ox + 5, 5), (ox + 8, 10)], DEL.TURMERIC)
    c.set(ox + 5, 6, DEL.TURMERIC_HI)
    c.polygon([(ox + 6, 10), (ox + 9, 4), (ox + 12, 10)], DEL.CHILI)
    c.set(ox + 9, 5, DEL.CHILI_HI)
    c.set(ox + 10, 7, DEL.CHILI_DK)
    c.polygon([(ox + 10, 10), (ox + 12, 6), (ox + 14, 10)], DEL.SAFFRON)
    c.set(ox + 12, 7, DEL.SAFFRON_HI)
    c.polygon([(ox + 13, 10), (ox + 15, 7), (ox + 17, 10)], DEL.CORIANDER)
    c.set(ox + 15, 8, DEL.CORIANDER_HI)
    # Wooden cart tray & colorful painted apron
    c.rect(ox + 3, 10, 14, 4, DEL.WOOD)
    c.hline(ox + 3, 10, 14, DEL.WOOD_HI)
    c.hline(ox + 3, 13, 14, DEL.WOOD_DK)
    c.hline(ox + 4, 11, 12, DEL.MAGENTA)
    for px in range(5, 15, 3):
        c.set(ox + px, 11, DEL.TURMERIC_HI)
    # Spoked large wooden cart wheel (bottom y=17) & front support legs
    c.circle(ox + 7, 14.5, 3.0, DEL.WOOD_DK)
    c.circle(ox + 7, 14.5, 1.8, DEL.WOOD)
    c.set(ox + 7, 14, DEL.BRASS_HI)
    c.vline(ox + 14, 14, 4, DEL.WOOD_DK)
    c.vline(ox + 15, 14, 4, DEL.WOOD_SH)
    c.set(ox + 14, 17, P.VOID)
    c.set(ox + 15, 17, P.VOID)

    # --- Frame 1 (ox=18): Painted wooden crates ---
    ox = 18
    # Bottom wide crate (teal & marigold painted bazaar trim)
    c.rect(ox + 1, 10, 11, 8, DEL.WOOD_DK)
    c.rect(ox + 2, 11, 9, 6, DEL.WOOD)
    c.hline(ox + 2, 11, 9, DEL.WOOD_HI)
    c.hline(ox + 2, 14, 9, DEL.PEACOCK_TEAL)
    c.set(ox + 4, 13, DEL.MARIGOLD)
    c.set(ox + 6, 13, DEL.MARIGOLD_HI)
    c.set(ox + 8, 13, DEL.MARIGOLD)
    c.hline(ox + 1, 17, 11, DEL.WOOD_DK)
    # Side crate tucked right (magenta painted motif)
    c.rect(ox + 11, 11, 6, 7, DEL.WOOD_DK)
    c.rect(ox + 12, 12, 4, 5, DEL.WOOD_SH)
    c.hline(ox + 12, 12, 4, DEL.WOOD_HI)
    c.rect(ox + 13, 13, 2, 2, DEL.MAGENTA)
    c.set(ox + 13, 13, DEL.MAGENTA_HI)
    # Top tilted smaller crate stacked cleanly
    c.rect(ox + 4, 3, 9, 7, DEL.WOOD_DK)
    c.rect(ox + 5, 4, 7, 5, DEL.WOOD)
    c.hline(ox + 5, 4, 7, DEL.WOOD_HI)
    c.line(ox + 5, 4, ox + 11, 8, DEL.WOOD_SH)
    c.hline(ox + 5, 6, 7, DEL.SAFFRON)
    c.set(ox + 8, 6, DEL.MARIGOLD_HI)

    # --- Frame 2 (ox=36): Green/yellow auto-rickshaw canopy rack ---
    ox = 36
    # Iconic Delhi yellow curved ribbed canopy top
    c.polygon([(ox + 3, 7), (ox + 5, 3), (ox + 13, 3), (ox + 15, 7)], DEL.AUTO_YELLOW)
    c.hline(ox + 5, 3, 8, DEL.AUTO_YELLOW_HI)
    c.hline(ox + 4, 6, 10, DEL.AUTO_YELLOW_SH)
    # Ribbed canopy seam lines
    for rx in (7, 10, 13):
        c.vline(ox + rx, 4, 3, DEL.AUTO_YELLOW_SH)
    # Black steel support struts framing open cab
    c.vline(ox + 3, 7, 4, DEL.IRON)
    c.vline(ox + 14, 7, 4, DEL.IRON)
    c.vline(ox + 8, 7, 4, DEL.IRON_DK)
    # Bright green lower chassis body
    c.rect(ox + 2, 11, 14, 4, DEL.AUTO_GREEN_DK)
    c.rect(ox + 3, 11, 12, 3, DEL.AUTO_GREEN)
    c.hline(ox + 3, 11, 12, DEL.AUTO_GREEN_HI)
    # Yellow stripe accent & round front headlight
    c.hline(ox + 3, 13, 12, DEL.AUTO_YELLOW)
    c.rect(ox + 15, 11, 2, 2, DEL.BRASS_HI)
    c.set(ox + 16, 12, DEL.FLAME_CORE)
    # Dark front & rear rubber wheels grounded at y=17
    c.circle(ox + 5, 16, 2.0, DEL.IRON_DK)
    c.set(ox + 5, 16, DEL.IRON_HI)
    c.circle(ox + 13, 16, 2.0, DEL.IRON_DK)
    c.set(ox + 13, 16, DEL.IRON_HI)
    c.hline(ox + 4, 17, 3, P.VOID)
    c.hline(ox + 12, 17, 3, P.VOID)

    # --- Frame 3 (ox=54): Chai tea table ---
    ox = 54
    # Rising steam wisps above brass kettle
    c.set(ox + 6, 1, DEL.STEAM)
    c.set(ox + 7, 2, DEL.STEAM)
    c.set(ox + 5, 3, with_alpha(P.WHITE, 180))
    # Brass masala chai kettle on left side of table
    c.rect(ox + 4, 5, 5, 4, DEL.BRASS_SH)
    c.rect(ox + 5, 5, 3, 3, DEL.BRASS)
    c.hline(ox + 5, 4, 3, DEL.BRASS_HI)
    c.set(ox + 6, 3, DEL.BRASS_DK)  # lid knob
    c.line(ox + 9, 6, ox + 10, 5, DEL.BRASS_HI)  # spout
    c.vline(ox + 3, 6, 2, DEL.IRON)  # handle
    # Two tiny terracotta kulhad chai cups on right
    c.rect(ox + 11, 6, 2, 3, DEL.CLAY)
    c.set(ox + 11, 6, DEL.CLAY_HI)
    c.rect(ox + 14, 7, 2, 2, DEL.CLAY_SH)
    c.set(ox + 14, 7, DEL.CHAI_FOAM)
    # Wooden table top & saffron festive runner cloth
    c.rect(ox + 1, 9, 16, 2, DEL.WOOD_DK)
    c.hline(ox + 1, 9, 16, DEL.WOOD_HI)
    c.rect(ox + 3, 10, 12, 2, DEL.SAFFRON)
    c.hline(ox + 3, 11, 12, DEL.MARIGOLD_HI)
    c.set(ox + 5, 11, DEL.CHILI)
    c.set(ox + 9, 11, DEL.CHILI)
    c.set(ox + 12, 11, DEL.CHILI)
    # Sturdy wooden legs grounded at y=17
    c.vline(ox + 2, 11, 7, DEL.WOOD_DK)
    c.vline(ox + 3, 11, 7, DEL.WOOD_SH)
    c.vline(ox + 14, 11, 7, DEL.WOOD_SH)
    c.vline(ox + 15, 11, 7, DEL.WOOD_DK)
    c.hline(ox + 3, 14, 12, DEL.WOOD_SH)  # stretcher bar
    c.set(ox + 2, 17, P.VOID)
    c.set(ox + 15, 17, P.VOID)

    return c


# =============================================================================
# 2b. OBSTACLES2 (36x18 RGBA, 2 frames of 18x18, bottom-aligned at y=17)
#     0: Market basket stack
#     1: Brass lantern post
# =============================================================================

def make_obstacles2() -> Canvas:
    c = Canvas(36, 18)

    # --- Frame 0 (ox=0): Market basket stack ---
    ox = 0
    # Bottom wide woven bamboo basket (y=12..17)
    c.polygon([(ox + 2, 12), (ox + 16, 12), (ox + 14, 17), (ox + 4, 17)], DEL.CANE)
    c.hline(ox + 2, 12, 14, DEL.CANE_HI)
    c.hline(ox + 3, 14, 12, DEL.CANE_SH)
    c.hline(ox + 4, 17, 10, DEL.CANE_DK)
    for bx in range(4, 14, 2):
        c.set(ox + bx, 13, DEL.CANE_SH)
        c.set(ox + bx + 1, 15, DEL.CANE_DK)
    # Middle basket (y=7..11) with peeking chili/marigold garlands
    c.polygon([(ox + 3, 7), (ox + 15, 7), (ox + 13, 11), (ox + 5, 11)], DEL.CANE)
    c.hline(ox + 3, 7, 12, DEL.CANE_HI)
    c.hline(ox + 4, 9, 10, DEL.CANE_SH)
    c.hline(ox + 5, 11, 8, DEL.CANE_DK)
    c.set(ox + 4, 6, DEL.MARIGOLD)
    c.set(ox + 13, 6, DEL.CHILI)
    # Top heaped basket filled with bright marigolds & produce (y=2..6)
    c.circle(ox + 9, 3.5, 2.2, DEL.MARIGOLD)
    c.set(ox + 8, 2, DEL.MARIGOLD_HI)
    c.set(ox + 11, 3, DEL.CHILI)
    c.set(ox + 6, 3, DEL.SAFFRON_HI)
    c.polygon([(ox + 4, 3), (ox + 14, 3), (ox + 12, 6), (ox + 6, 6)], DEL.CANE)
    c.hline(ox + 4, 3, 10, DEL.CANE_HI)
    c.hline(ox + 6, 6, 6, DEL.CANE_DK)

    # --- Frame 1 (ox=18): Brass lantern post ---
    ox = 18
    # Stepped ornamental brass/iron base grounded at y=17
    c.hline(ox + 5, 17, 6, DEL.BRASS_DK)
    c.hline(ox + 6, 16, 4, DEL.BRASS_SH)
    c.hline(ox + 7, 15, 2, DEL.BRASS)
    # Tall slender fluted brass pole
    c.vline(ox + 7, 2, 13, DEL.BRASS_SH)
    c.vline(ox + 8, 2, 13, DEL.BRASS)
    c.set(ox + 7, 1, DEL.BRASS_HI)  # top finial spear
    c.set(ox + 8, 1, DEL.BRASS_DK)
    c.hline(ox + 6, 9, 4, DEL.BRASS_HI)  # decorative mid ring
    # Curved top bracket arm reaching right
    c.hline(ox + 8, 3, 6, DEL.BRASS_HI)
    c.line(ox + 8, 5, ox + 11, 3, DEL.BRASS)
    # Hanging ornate hexagonal brass lantern glowing warm inside
    c.vline(ox + 13, 4, 2, DEL.IRON)
    c.hline(ox + 11, 6, 5, DEL.BRASS_DK)
    c.rect(ox + 11, 7, 5, 4, DEL.BRASS_SH)
    c.rect(ox + 12, 7, 3, 3, DEL.FLAME_MID)
    c.set(ox + 13, 8, DEL.FLAME_CORE)
    c.set(ox + 13, 7, DEL.FLAME_OUT)
    c.hline(ox + 12, 11, 3, DEL.BRASS_DK)
    c.set(ox + 13, 12, DEL.BRASS_HI)  # bottom drop finial
    # Subtle soft warm halo around lantern glass
    c.set(ox + 10, 8, with_alpha(DEL.FLAME_MID, 95))
    c.set(ox + 16, 8, with_alpha(DEL.FLAME_MID, 95))
    c.set(ox + 13, 13, with_alpha(DEL.FLAME_MID, 70))

    return c


# =============================================================================
# 3. FLIGHT PICKUPS (36x12 RGBA, 3 frames of 12x12)
#    0: Terracotta masala chai cup (kulhad)
#    1: Peacock feather badge
#    2: Tiny glowing oil lamp (diya)
# =============================================================================

def make_flight_pickup() -> Canvas:
    c = Canvas(36, 12)
    pal = {
        "S": DEL.STEAM, "s": with_alpha(P.WHITE, 145),
        "C": DEL.CLAY, "h": DEL.CLAY_HI, "d": DEL.CLAY_SH, "k": DEL.CLAY_DK,
        "M": DEL.CHAI, "F": DEL.CHAI_FOAM,
        "T": DEL.PEACOCK_TEAL, "E": DEL.PEACOCK_EMERALD, "B": DEL.PEACOCK_BLUE,
        "N": DEL.PEACOCK_EYE, "G": DEL.BRASS, "H": DEL.BRASS_HI, "D": DEL.BRASS_DK,
        "W": DEL.FLAME_CORE, "Y": DEL.FLAME_MID, "O": DEL.FLAME_OUT,
        "g": with_alpha(DEL.FLAME_MID, 110),
    }
    kulhad = [
        "...S...s....",
        "....S.S.....",
        "...s...S....",
        "..hCCCCCCd..",
        "..hFMFFMFd..",
        "..hCCCCCCd..",
        "..hkCCCCdk..",
        "...hCCCdd...",
        "...hCCddk...",
        "...hCCdk....",
        "....hddk....",
        "....kkkk....",
    ]
    peacock = [
        "....HHHH....",
        "..DHEEEEHD..",
        ".DHTTEETTHD.",
        ".DEETBBTEED.",
        ".DETBNNBTED.",
        ".DETBNNBTED.",
        ".DEETBBTEED.",
        ".DHTTEETTHD.",
        "..DHTGGEHD..",
        "...DDGGDD...",
        "....DGGD....",
        ".....DD.....",
    ]
    diya = [
        ".....g......",
        "....gWg.....",
        "....gYWg....",
        "....OYWOg...",
        "....gOOG....",
        "..g..OO..g..",
        ".kCChYYhCCk.",
        ".kCCChhCCCk.",
        "..kCCCCCCk..",
        "...kddddk...",
        "....kkkk....",
        "............",
    ]
    _stamp_map(c, 0, 0, kulhad, pal)
    _stamp_map(c, 12, 0, peacock, pal)
    _stamp_map(c, 24, 0, diya, pal)
    return c


# =============================================================================
# 4. FLIGHT GLIDERS (36x22 RGBA)
#    Vibrant diamond paper kite (patang) wing gliders!
#    flight-coat-wing.png: magenta/gold/turquoise broad diamond patang + ribbon tail
#    flight-paper-plane.png: saffron/royal-blue racing diamond patang glider
# =============================================================================

def make_flight_coat_wing() -> Canvas:
    c = Canvas(36, 22)
    pal = {
        "M": DEL.MAGENTA, "m": DEL.MAGENTA_HI, "d": DEL.MAGENTA_DK,
        "G": DEL.MARIGOLD, "g": DEL.MARIGOLD_HI,
        "T": DEL.TURQ, "t": DEL.TURQ_HI,
        "B": DEL.BAMBOO, "b": DEL.BAMBOO_HI,
        "W": DEL.CREAM,
    }
    rows = [
        "....................................",
        "......................BB............",
        "....................BBmmBB..........",
        "..................BBmmMMmmBB........",
        "................BBmmMMMMMMmmBB......",
        "..............BBmmMMMMBBMMMMmmBB....",
        "............BBmmMMMMMMBBMMMMMMmmBB..",
        "..........BBTTttMMMMMMBBMMMMggGGggB.",
        "........BBTTTTttMMMMMMBBMMMMggGGggB.",
        "......BBTTTTTTttBBBBBBBBBBBBggGGggB.",
        "....WWBBTTTTTTttBBBBBBBBBBBBggGGggB.",
        "..WW..BBttttTTTTMMMMMMBBMMMMGGggGGB.",
        ".W......BBttttTTMMMMMMBBMMMMGGggBB..",
        "...G......BBttttMMMMMMBBMMMMggBB....",
        "....G.......BBttMMMMMMBBMMmmBB......",
        ".....W........BBMMMMMMBBmmBB........",
        "................BBMMMMmmBB..........",
        "..................BBmmBB............",
        "....................BB..............",
        "....................................",
        "....................................",
        "....................................",
    ]
    _stamp_map(c, 0, 0, rows, pal)
    # Crisp little decorative bow streamer connected cleanly to left tail corner
    c.polygon([(1, 12), (5, 10), (5, 13)], DEL.MARIGOLD)
    c.set(3, 12, DEL.MARIGOLD_HI)
    c.set(5, 11, DEL.BAMBOO)
    return c


def make_flight_paper_plane() -> Canvas:
    # Sleek forward-tilted racing diamond patang glider in saffron, royal blue & gold
    c = Canvas(36, 22)
    pal = {
        "S": DEL.SAFFRON, "s": DEL.SAFFRON_HI, "d": DEL.CLAY_SH,
        "R": DEL.ROYAL, "r": DEL.ROYAL_HI,
        "G": DEL.TURMERIC, "g": DEL.TURMERIC_HI,
        "B": DEL.BAMBOO, "W": DEL.CREAM,
    }
    rows = [
        "....................................",
        ".........................BB.........",
        ".......................BBssBB.......",
        ".....................BBssSSssBB.....",
        "...................BBssSSSSSSssBB...",
        ".................BBssSSBBSSSSSSssBB.",
        "...............BBrrRRrrBBGGGGGGggBB.",
        ".............BBrrRRRRrrBBggggGGggBB.",
        "...........BBrrRRRRRRrrBBGGGGGGggBB.",
        ".........BBrrBBBBBBBBBBBBBBBBBBggB..",
        ".......WWBBRRRRRRRRRRRRBBGGGGggBB...",
        ".....WW..BBrrRRRRRRRRRRBBGGggBB.....",
        "...WW......BBrrRRRRRRRRBBggBB.......",
        "..G..........BBrrRRRRSSBBssB........",
        ".G.............BBrrSSSSBBsB.........",
        ".................BBssSSBB...........",
        "...................BBsBB............",
        ".....................BB.............",
        "....................................",
        "....................................",
        "....................................",
        "....................................",
    ]
    _stamp_map(c, 0, 0, rows, pal)
    # Small darting saffron-gold kite tail wedge & trailing string glint
    c.polygon([(4, 10), (8, 8), (8, 12)], DEL.TURMERIC)
    c.set(5, 10, DEL.TURMERIC_HI)
    c.set(1, 15, DEL.CREAM)
    return c


# =============================================================================
# 5. SEAMLESS NEW DELHI SKYLINES
#    background-trimmed.png (480x48, BG_SKYLINE_BASE = #868696)
#    midground1-trimmed.png & midground2-trimmed.png (480x97, MID_SKYLINE_BASE = #646A7D)
# =============================================================================

def make_background_skyline() -> Canvas:
    """Seamless 480x48 New Delhi skyline in neutral cool-slate matching BG_SKYLINE_BASE:
       India Gate arch + sandstone fortress domes & slender minarets + modern glass office block.
    """
    w, h = 480, 48
    c = Canvas(w, h)
    rng = random.Random(110001)

    # Low distant Lutyens / Connaught Place filler rooflines connecting major landmarks
    filler = [
        (0, 22, 18), (22, 22, 21), (108, 22, 19), (130, 22, 22), (150, 18, 17),
        (280, 22, 20), (302, 20, 17), (320, 18, 22), (424, 22, 19), (446, 18, 23),
        (462, 20, 18),
    ]
    for tx, bw, bh in filler:
        top = h - bh
        col = shade(BG_SKYLINE_BASE, rng.randint(-6, 6))
        _wrap_rect(c, tx, top, bw, bh, col)
        _wrap_hline(c, tx, top, bw, shade(col, 14))
        _wrap_vline(c, tx, top, bh, shade(col, 8))
        _wrap_vline(c, tx + bw - 1, top, bh, shade(col, -9))

    # --- Landmark 1: India Gate Triumphal Arch (x=48..104) ---
    ig = shade(BG_SKYLINE_BASE, 2)
    ig_hi = shade(BG_SKYLINE_BASE, 16)
    ig_dk = shade(BG_SKYLINE_BASE, -11)
    # Main wide masonry monument block
    _wrap_rect(c, 54, 15, 44, h - 15, ig)
    _wrap_vline(c, 54, 15, h - 15, ig_hi)
    _wrap_vline(c, 97, 15, h - 15, ig_dk)
    # Flared classical cornice & stepped attic crown
    _wrap_rect(c, 50, 12, 52, 4, shade(ig, 4))
    _wrap_hline(c, 50, 12, 52, ig_hi)
    _wrap_hline(c, 50, 15, 52, ig_dk)
    _wrap_rect(c, 56, 7, 40, 5, shade(ig, 2))
    _wrap_hline(c, 56, 7, 40, ig_hi)
    _wrap_rect(c, 62, 4, 28, 3, shade(ig, 4))
    _wrap_hline(c, 62, 4, 28, ig_hi)
    # Deep central triumphal arch cutout (slightly transparent sky show-through)
    _wrap_clear_rect(c, 69, 25, 14, h - 25)
    _wrap_circle(c, 76, 25, 7.0, P.TRANS)
    # Manually carve smooth semicircular vault opening
    for yy in range(18, 27):
        for xx in range(69, 83):
            dx = (xx + 0.5) - 76.0
            dy = (yy + 0.5) - 25.0
            if dx * dx + dy * dy <= 49.0:
                c.px[xx % w, yy] = P.TRANS
    # Subtle side niche recesses & recessed plinth cornice
    _wrap_rect(c, 59, 28, 5, 10, shade(ig, -9))
    _wrap_rect(c, 88, 28, 5, 10, shade(ig, -9))
    _wrap_hline(c, 54, 24, 15, ig_hi)
    _wrap_hline(c, 83, 24, 15, ig_hi)

    # --- Landmark 2: Sandstone Fortress Domes & Slender Minarets (x=166..278) ---
    ft = shade(BG_SKYLINE_BASE, -2)
    ft_hi = shade(BG_SKYLINE_BASE, 14)
    ft_dk = shade(BG_SKYLINE_BASE, -12)
    # Fortified main wall mass & scalloped merlon battlements
    _wrap_rect(c, 180, 26, 84, h - 26, ft)
    _wrap_hline(c, 180, 26, 84, ft_hi)
    for mx in range(180, 264, 4):
        _wrap_rect(c, mx, 24, 2, 2, shade(ft, 4))
        c.set(mx % w, 24, ft_hi)
    # Central arched gateway portal
    _wrap_rect(c, 212, 31, 20, 17, shade(ft, -8))
    _wrap_hline(c, 210, 29, 24, ft_hi)
    # Three bulbous Mughal onion domes (grand center + flanking pair)
    _wrap_onion_dome(c, 222.0, 26.0, 11.5, 18.0, shade(ft, 5), ft_hi, ft_dk)
    _wrap_onion_dome(c, 196.0, 26.0, 6.8, 12.0, shade(ft, 3), ft_hi, ft_dk)
    _wrap_onion_dome(c, 248.0, 26.0, 6.8, 12.0, shade(ft, 3), ft_hi, ft_dk)
    # Paired slender minarets with balcony rings & tiny chhatri cupolas
    for mx in (170, 268):
        _wrap_rect(c, mx, 8, 6, h - 8, ft)
        _wrap_vline(c, mx, 8, h - 8, ft_hi)
        _wrap_vline(c, mx + 5, 8, h - 8, ft_dk)
        for by in (16, 25, 34):
            _wrap_hline(c, mx - 1, by, 8, ft_hi)
        _wrap_onion_dome(c, mx + 3.0, 8.0, 3.2, 5.5, shade(ft, 6), ft_hi, ft_dk)

    # --- Landmark 3: Modern Glass Office Block Cluster (x=338..424) ---
    gl = shade(BG_SKYLINE_BASE, 1)
    gl_hi = shade(BG_SKYLINE_BASE, 18)
    gl_dk = shade(BG_SKYLINE_BASE, -10)
    # Left stepped mid-rise office block
    _wrap_rect(c, 340, 22, 24, h - 22, shade(gl, -4))
    _wrap_hline(c, 340, 22, 24, gl_hi)
    _wrap_vline(c, 340, 22, h - 22, gl_hi)
    for gy in range(26, h - 10, 4):
        _wrap_hline(c, 342, gy, 20, shade(gl, 8))
    # Tall flagship glass tower with chamfered slanted crown
    _wrap_poly(c, [(366, h), (366, 9), (388, 3), (394, 9), (394, h)], gl)
    _wrap_vline(c, 366, 9, h - 9, gl_hi)
    _wrap_vline(c, 393, 9, h - 9, gl_dk)
    _wrap_line(c, 366, 9, 388, 3, shade(gl, 24))
    _wrap_vline(c, 388, 0, 4, gl_hi)
    # Subtle glass curtain-wall mullion bands
    for gy in range(12, h - 8, 4):
        _wrap_hline(c, 368, gy, 24, shade(gl, 9))
    for gx in (372, 378, 384, 390):
        _wrap_vline(c, gx, 9, h - 17, shade(gl, -6))
    # Right wing office block connected by sleek skybridge
    _wrap_rect(c, 400, 18, 22, h - 18, shade(gl, -3))
    _wrap_hline(c, 400, 18, 22, gl_hi)
    _wrap_vline(c, 400, 18, h - 18, gl_hi)
    _wrap_vline(c, 421, 18, h - 18, gl_dk)
    _wrap_rect(c, 394, 24, 6, 4, shade(gl, 10))  # elevated skybridge
    for gy in range(22, h - 10, 4):
        _wrap_hline(c, 402, gy, 18, shade(gl, 7))

    # Seamless bottom fade directly into exact BG_SKYLINE_BASE
    _fade_skyline_bottom(c, BG_SKYLINE_BASE, fade_h=12)
    return c


def _draw_cusped_arch(c: Canvas, cx: int, y_top: int, arch_w: int, arch_h: int,
                      fill_col: RGBA, frame_col: RGBA) -> None:
    """Draw a decorative Mughal/Rajput pointed arch recess centered at cx."""
    cw = c.width
    hw = arch_w // 2
    base_y = y_top + arch_h
    # Lower rectangular sides
    rect_top = y_top + max(2, arch_h // 2)
    for yy in range(rect_top, base_y):
        for xx in range(cx - hw, cx + hw + 1):
            c.set(xx % cw, yy, fill_col)
    # Pointed ogee/cusped arch curve above
    for yy in range(y_top, rect_top):
        t = (yy - y_top) / max(1, rect_top - y_top)  # 0 at tip, 1 at springing
        span = int(round(hw * (t ** 0.62)))
        for xx in range(cx - span, cx + span + 1):
            c.set(xx % cw, yy, fill_col)
        c.set((cx - span) % cw, yy, frame_col)
        c.set((cx + span) % cw, yy, frame_col)
    _wrap_hline(c, cx - hw, y_top - 1, arch_w + 1, frame_col)


def _draw_pennant_string(c: Canvas, x0: int, y0: int, x1: int, y1: int, sag: float,
                         cord_col: RGBA, flag_a: RGBA, flag_b: RGBA) -> None:
    """Draw a catenary festive pennant string spanning across rooftops (wrapping cleanly)."""
    cw = c.width
    steps = max(4, abs(x1 - x0))
    for i in range(steps + 1):
        t = i / steps
        xx = int(round(x0 + (x1 - x0) * t)) % cw
        yy = int(round(y0 + (y1 - y0) * t + math.sin(t * math.pi) * sag))
        if 0 <= yy < c.height:
            c.set(xx, yy, cord_col)
        # Triangular pennant flags hanging every 5px
        if i % 5 == 2 and i < steps - 1:
            fc = flag_a if ((i // 5) % 2 == 0) else flag_b
            for fy in range(1, 4):
                half = max(0, 2 - (fy - 1))
                for dx in range(-half, half + 1):
                    c.set((xx + dx) % cw, yy + fy, fc)


def _make_midground_delhi(seed: int, dome_indices: set[int], step_indices: set[int],
                          pennant_pairs: list[Tuple[int, int]], window_alpha: int) -> Canvas:
    """Seamless 480x97 Old Delhi sandstone roofline layer matching MID_SKYLINE_BASE luminance:
       stepped sandstone rooftops, decorative arches, small chhatri domes & festive pennant strings.
    """
    w, h = 480, 97
    c = Canvas(w, h)
    rng = random.Random(seed)

    # Seamless 480px partition into 16 haveli / bazaar blocks
    widths = [32, 28, 30, 34, 26, 32, 28, 30, 34, 28, 30, 26, 32, 30, 28, 32]
    assert sum(widths) == w

    blocks: list[Tuple[int, int, int]] = []  # (x, bw, top)
    x = 0
    for idx, bw in enumerate(widths):
        bh = rng.randint(44, 62)
        top = h - bh
        blocks.append((x, bw, top))
        base_col = shade(MID_SKYLINE_BASE, rng.randint(-5, 6))
        hi = shade(base_col, 14)
        sh = shade(base_col, -10)
        dk = shade(base_col, -18)

        # Main sandstone facade
        _wrap_rect(c, x, top, bw, bh, base_col)
        _wrap_vline(c, x, top, bh, hi)
        _wrap_vline(c, x + bw - 1, top, bh, sh)

        # Projecting carved cornice ledge (chhajja overhang)
        _wrap_hline(c, x, top, bw, hi)
        _wrap_hline(c, x, top + 2, bw, dk)

        # Stepped sandstone parapet roof silhouette
        if idx in step_indices:
            _wrap_rect(c, x + 3, top - 4, bw - 6, 4, shade(base_col, 2))
            _wrap_hline(c, x + 3, top - 4, bw - 6, hi)
            _wrap_rect(c, x + 7, top - 8, bw - 14, 4, shade(base_col, 3))
            _wrap_hline(c, x + 7, top - 8, bw - 14, hi)
        else:
            # Scalloped parapet merlons along roof edge
            for mx in range(x + 1, x + bw - 2, 4):
                _wrap_rect(c, mx, top - 2, 2, 2, shade(base_col, 3))
                c.set(mx % w, top - 2, hi)

        # Small rooftop chhatri dome pavilion
        if idx in dome_indices:
            dcx = x + bw // 2
            roof_y = top - 8 if idx in step_indices else top - 2
            # Open 4-pillar pavilion base
            _wrap_vline(c, dcx - 5, roof_y - 6, 6, hi)
            _wrap_vline(c, dcx + 5, roof_y - 6, 6, sh)
            _wrap_vline(c, dcx - 2, roof_y - 6, 6, base_col)
            _wrap_vline(c, dcx + 2, roof_y - 6, 6, base_col)
            _wrap_hline(c, dcx - 6, roof_y - 6, 13, hi)
            _wrap_onion_dome(c, float(dcx), float(roof_y - 6), 5.6, 8.8,
                             shade(base_col, 4), hi, dk)

        # Decorative recessed Mughal arches & softly glowing jharokha windows
        arch_fill = with_alpha(P.GLASS_DARK, 195)
        lit_fill = with_alpha(P.GLASS_LIT_WARM, window_alpha)
        for wy in range(top + 8, h - 22, 14):
            count = max(2, (bw - 8) // 9)
            step = (bw - 6) // count
            for k in range(count):
                acx = x + 3 + k * step + step // 2
                is_lit = (hash2d(acx, wy, seed + idx) % 6 == 0)
                _draw_cusped_arch(c, acx, wy, 5, 8, lit_fill if is_lit else arch_fill, hi)

        x += bw

    # Festive pennant strings draped clearly above rooftops in neutral slate hues
    cord_col = shade(MID_SKYLINE_BASE, -22)
    flag_a = shade(MID_SKYLINE_BASE, 26)
    flag_b = shade(MID_SKYLINE_BASE, 10)
    for i0, i1 in pennant_pairs:
        x0, bw0, top0 = blocks[i0]
        x1, bw1, top1 = blocks[i1]
        p0x = x0 + 5
        p1x = x1 + bw1 - 5
        if p1x < p0x:
            p1x += w
        # Slender bamboo support posts rising cleanly above stepped roofs
        y0_top = max(3, top0 - 15)
        y1_top = max(3, top1 - 15)
        _wrap_vline(c, p0x, y0_top, top0 - y0_top, cord_col)
        _wrap_vline(c, p1x, y1_top, top1 - y1_top, cord_col)
        _draw_pennant_string(c, p0x, y0_top + 1, p1x, y1_top + 1,
                             sag=4.5, cord_col=cord_col, flag_a=flag_a, flag_b=flag_b)

    _fade_skyline_bottom(c, MID_SKYLINE_BASE, fade_h=18)
    return c


def make_midground1() -> Canvas:
    return _make_midground_delhi(
        seed=2011,
        dome_indices={1, 5, 9, 13},
        step_indices={0, 3, 7, 10, 14},
        pennant_pairs=[(0, 1), (4, 5), (8, 9), (12, 13), (15, 0)],
        window_alpha=120,
    )


def make_midground2() -> Canvas:
    return _make_midground_delhi(
        seed=2024,
        dome_indices={2, 6, 11, 15},
        step_indices={1, 4, 8, 12, 15},
        pennant_pairs=[(2, 3), (6, 7), (10, 11), (14, 15)],
        window_alpha=102,
    )


# =============================================================================
# 6. BOMB (40x80 RGBA, 1x2 vertical grid of 40x40)
#    Top frame: Falling giant painted wooden festival drum (dhol) + brass bell rim
#    Bottom frame: Impacted tilted cracked drum buried in dust cloud with sparks
# =============================================================================

def _draw_festival_drum(c: Canvas, cx: float, cy: float, angle: float, cracked: bool = False) -> None:
    """Draw a rich painted wooden barrel drum (dhol) with zigzag laced ropes & brass hoops."""
    ca, sa = math.cos(angle), math.sin(angle)

    def xform(lx: float, ly: float) -> Tuple[float, float]:
        return (cx + lx * ca - ly * sa, cy + lx * sa + ly * ca)

    # Painted crimson/marigold wooden barrel body built from horizontal slices
    half_len = 11.5
    for step in range(-11, 12):
        lx = step
        bulge = 1.0 - (lx / 13.5) ** 2 * 0.24
        ry = 8.4 * bulge
        p0 = xform(lx, -ry)
        p1 = xform(lx, ry)
        if abs(lx) >= 9:
            col = DEL.BRASS_HI if lx < 0 else DEL.BRASS
        elif -2 <= lx <= 2:
            col = DEL.MARIGOLD
        elif lx < -2:
            col = DEL.CHILI
        else:
            col = DEL.CHILI_DK
        c.capsule(p0[0], p0[1], p1[0], p1[1], 1.15, col)

    # Brass rim outline highlights at top/bottom curve
    for step in range(-10, 11, 2):
        bulge = 1.0 - (step / 13.5) ** 2 * 0.24
        p_top = xform(step, -8.4 * bulge)
        p_bot = xform(step, 8.4 * bulge)
        c.set(int(round(p_top[0])), int(round(p_top[1])), DEL.BRASS_HI)
        c.set(int(round(p_bot[0])), int(round(p_bot[1])), DEL.BRASS_DK)

    # Parchment cream drumheads at left & right ends
    for side, col in ((-half_len, DEL.CREAM), (half_len, DEL.CREAM_SH)):
        p_top = xform(side, -6.2)
        p_bot = xform(side, 6.2)
        c.capsule(p_top[0], p_top[1], p_bot[0], p_bot[1], 2.0, col)
        # Decorative inner dark ring on drumhead
        p_c = xform(side, 0)
        c.circle(p_c[0], p_c[1], 2.1, DEL.WOOD_DK if side > 0 else DEL.CHILI_DK)

    # Crisp diamond zigzag tension lacing cords across painted barrel
    for k in range(-2, 3):
        a = xform(-9.5, k * 2.9)
        b = xform(0.0, k * 2.9 + (1.8 if k < 2 else -1.6))
        d = xform(9.5, k * 2.9)
        c.line(a[0], a[1], b[0], b[1], DEL.CREAM)
        if not (cracked and k == 0):
            c.line(b[0], b[1], d[0], d[1], DEL.CREAM)

    # Small swinging brass festival bell hanging below drum center
    bx, by = xform(0.0, 9.8)
    c.circle(bx, by, 2.2, DEL.BRASS_DK)
    c.circle(bx, by - 0.3, 1.4, DEL.BRASS_HI)

    # Crack line across wood on impact frame
    if cracked:
        q0 = xform(-4.5, -5.0)
        q1 = xform(0.5, 0.2)
        q2 = xform(4.0, 5.5)
        c.line(q0[0], q0[1], q1[0], q1[1], P.VOID)
        c.line(q1[0], q1[1], q2[0], q2[1], P.VOID)


def make_bomb() -> Canvas:
    c = Canvas(40, 80)

    # --- Top frame (y=0..39): Falling giant painted wooden drum ---
    oy = 0
    # Crisp rushing vertical wind streaks above plummeting drum
    c.vline(7, oy + 1, 9, with_alpha(P.WHITE, 195))
    c.vline(20, oy + 0, 6, with_alpha(P.WHITE, 185))
    c.vline(33, oy + 2, 8, with_alpha(P.BRIGHT, 170))
    # Trailing crimson tassel ribbons whipping upward
    c.line(11, oy + 15, 9, oy + 6, DEL.MAGENTA)
    c.line(29, oy + 14, 31, oy + 5, DEL.MARIGOLD)
    c.set(9, oy + 5, DEL.MARIGOLD_HI)
    c.set(31, oy + 4, DEL.MAGENTA_HI)
    # Main tilted falling painted wooden drum
    _draw_festival_drum(c, 20.0, oy + 21.0, angle=-0.24, cracked=False)

    # --- Bottom frame (y=40..79): Embedded cracked drum + dust/sparks ---
    oy = 40
    # Snapped wooden drumstick bouncing upward from impact
    c.line(28, oy + 22, 34, oy + 9, DEL.WOOD_HI)
    c.circle(34, oy + 9, 1.5, DEL.CREAM)
    # Tilted cracked festival drum buried into rooftop dust cloud
    _draw_festival_drum(c, 19.5, oy + 27.0, angle=0.32, cracked=True)
    c.clear_rect(0, oy + 37, 40, 3)
    c.dither_circle(12, oy + 36, 7.6, with_alpha(P.DEEP, 155), 0.80)
    c.dither_circle(27, oy + 36, 7.4, with_alpha(P.MID_DARK, 145), 0.78)
    c.dither_circle(20, oy + 35, 4.8, with_alpha(P.LIGHT, 115), 0.65)
    # Marigold & ember impact sparks
    c.set(7, oy + 20, DEL.MARIGOLD_HI)
    c.set(9, oy + 17, DEL.FLAME_OUT)
    c.set(31, oy + 23, DEL.MARIGOLD)
    c.set(34, oy + 20, P.WHITE)
    c.rect(7, oy + 33, 2, 2, DEL.BRASS_HI)
    c.rect(31, oy + 34, 2, 2, DEL.CHILI_HI)

    return c


# =============================================================================
# 7. DOVE / SKY BIRDS (40x10 RGBA, 4 frames of 10x10)
#    Colorful small sky birds/kites fluttering right (emerald/turquoise/saffron/crimson)
# =============================================================================

def make_dove() -> Canvas:
    c = Canvas(40, 10)
    pal = {
        "E": DEL.PEACOCK_EMERALD,
        "T": DEL.TURQ,
        "t": DEL.TURQ_HI,
        "G": DEL.MARIGOLD,
        "g": DEL.MARIGOLD_HI,
        "R": DEL.CHILI_HI,
        "r": DEL.MAGENTA,
        "W": P.WHITE,
        "K": P.VOID,
    }
    frames = [
        # Frame 0: Wings high up
        [
            "..tT......",
            "..tET.....",
            "...TET..g.",
            "...tEETGG.",
            "Rr..TEGGKW",
            ".RGGEEGG..",
            "..TTTTt...",
            "..........",
            "..........",
            "..........",
        ],
        # Frame 1: Mid level glide forward
        [
            "..........",
            "..........",
            "..........",
            "..tTTT..g.",
            "RrTEETGGKW",
            ".RGGEEGG..",
            "..tTTt....",
            "..........",
            "..........",
            "..........",
        ],
        # Frame 2: Wings swept low down
        [
            "..........",
            "..........",
            "..........",
            "........g.",
            "RrGGEEGGKW",
            ".R.GTEEG..",
            "...TEET...",
            "...tET....",
            "..tT......",
            "..........",
        ],
        # Frame 3: Mid-recovery upward flick
        [
            "..........",
            "..........",
            "........g.",
            "..T.....GG",
            "RrETEEGGKW",
            ".RGTEGG...",
            "..tTTTt...",
            "...tT.....",
            "..........",
            "..........",
        ],
    ]
    for idx, rows in enumerate(frames):
        _stamp_map(c, idx * 10, 0, rows, pal)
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
    "dove.png": make_dove,
}


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--out",
        type=Path,
        default=Path("Assets/images/city/newdelhi"),
        help="Output directory for New Delhi city PNG assets",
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
