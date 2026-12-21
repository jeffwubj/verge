#!/usr/bin/env python3
"""Deterministic generator for Verge's Wave 4A London (伦敦) original pixel-art pack.

Generates 15 London-themed PNGs into Assets/images/city/london/ matching exact
dimensions, RGBA mode, frame layouts, and skyline luminance ranges of
Assets/images/. Reuses Canvas, P, IK helpers, and skyline base constants from
scripts/generate_art.py so London blends seamlessly with all themes.

Usage:
    python3 scripts/generate_city_london.py
    python3 scripts/generate_city_london.py --out Assets/images/city/london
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
# London Palette Accents (foreground sprites & props; skylines stay neutral
# cool-slate matching BG_SKYLINE_BASE / MID_SKYLINE_BASE for clean theme tinting)
# =============================================================================
class LDN:
    # City of London umbrella gentleman
    COAT = (196, 170, 128, 255)         # Classic British camel trench coat
    COAT_HI = (226, 204, 166, 255)
    COAT_SH = (148, 124, 88, 255)
    COAT_DK = (102, 82, 56, 255)

    WAISTCOAT = (58, 66, 82, 255)       # Savile Row slate waistcoat
    WAISTCOAT_HI = (92, 102, 122, 255)
    WAISTCOAT_DK = (36, 42, 54, 255)
    BOW = (176, 38, 46, 255)            # Crooked burgundy bow tie
    BOW_HI = (218, 68, 72, 255)
    BOW_DK = (112, 22, 28, 255)

    UMB_BLK = (26, 28, 34, 255)         # Black classic umbrella canopy & shaft
    UMB_MID = (52, 56, 66, 255)
    UMB_HI = (108, 116, 132, 255)
    UMB_RIM = (164, 174, 190, 255)
    UMB_WOOD = (128, 82, 46, 255)       # Curved wooden J-handle
    UMB_WOOD_HI = (176, 124, 78, 255)
    UMB_WOOD_DK = (76, 46, 24, 255)

    BOWLER = (28, 30, 36, 255)          # Bowler hat
    BOWLER_HI = (78, 84, 96, 255)
    HAT_BAND = (156, 42, 48, 255)

    NEWS = (226, 222, 210, 255)         # Folded broadsheet newspaper
    NEWS_SH = (178, 174, 162, 255)
    NEWS_INK = (72, 74, 80, 255)

    OXFORD = (34, 24, 20, 255)          # Polished oxblood/dark leather oxfords
    OXFORD_HI = (116, 86, 72, 255)

    # Royal Mail red / K6 phone booth / Double-decker bus ticket
    RED = (196, 34, 38, 255)
    RED_HI = (234, 82, 78, 255)
    RED_SH = (146, 22, 26, 255)
    RED_DK = (96, 14, 18, 255)

    # Pub barrel oak & wrought iron
    OAK = (148, 102, 62, 255)
    OAK_HI = (188, 138, 92, 255)
    OAK_SH = (108, 70, 40, 255)
    OAK_DK = (68, 42, 24, 255)
    IRON = (40, 44, 52, 255)
    IRON_HI = (94, 102, 118, 255)
    IRON_DK = (20, 22, 28, 255)

    # Umbrella stand extras
    UMB_NAVY = (42, 72, 128, 255)
    UMB_NAVY_HI = (78, 116, 178, 255)
    UMB_GREEN = (42, 116, 82, 255)
    UMB_GREEN_HI = (78, 162, 118, 255)

    # Brass / Gold (clock gears, pocket watch, cipher badge, rivets)
    BRASS = (214, 168, 62, 255)
    BRASS_HI = (250, 218, 118, 255)
    BRASS_SH = (158, 114, 34, 255)
    BRASS_DK = (102, 70, 18, 255)
    DIAL = (244, 236, 212, 255)
    DIAL_SH = (202, 192, 164, 255)

    # Teacup porcelain & amber tea
    PORC = (238, 240, 244, 255)
    PORC_SH = (186, 194, 208, 255)
    PORC_BLUE = (64, 104, 168, 255)
    TEA = (168, 92, 36, 255)
    TEA_HI = (218, 146, 68, 255)
    STEAM = (232, 236, 244, 215)

    # Chalkboard pub A-frame sign
    CHALK_BG = (36, 40, 44, 255)
    CHALK = (228, 232, 230, 255)
    CHALK_DIM = (164, 172, 168, 255)
    FOAM = (248, 244, 224, 255)
    ALE = (214, 154, 48, 255)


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


def _wrap_ring(c: Canvas, cx: float, cy: float, r_outer: float, r_inner: float, col: RGBA) -> None:
    cw = c.width
    ro2 = r_outer * r_outer
    ri2 = r_inner * r_inner
    min_y = max(0, int(math.floor(cy - r_outer - 1)))
    max_y = min(c.height - 1, int(math.ceil(cy + r_outer + 1)))
    min_x = int(math.floor(cx - r_outer - 1))
    max_x = int(math.ceil(cx + r_outer + 1))
    for y in range(min_y, max_y + 1):
        dy = (y + 0.5) - cy
        for x in range(min_x, max_x + 1):
            dx = (x + 0.5) - cx
            d2 = dx * dx + dy * dy
            if ri2 <= d2 <= ro2:
                c.set(x % cw, y, col)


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
# 1. LONDON UMBRELLA GENTLEMAN (1140x30 RGBA, 38 frames of 30x30 x 5 stages)
#    Stage 0 (player.png):        Camel trench coat + black long-handle umbrella
#                                 + brown briefcase + folded newspaper + oxfords
#    Stage 1 (player-stage1.png): Briefcase & newspaper gone (keeps umbrella!)
#    Stage 2 (player-stage2.png): Oxfords gone (barefoot, keeps umbrella & coat)
#    Stage 3 (player-stage3.png): Trench coat off; waistcoat/shirt + crooked bow tie
#    Stage 4 (player-stage4.png): White tank top/rolled undershirt + barefoot (dashing!)
#    Indices: 0..15 run, 16..19 jump, 20..26 fall, 27..37 stumble (28 = slide!)
# =============================================================================

def _draw_london_frame(c: Canvas, ox: int, frame: int, stage: int) -> None:
    has_briefcase = (stage == 0)
    has_newspaper = (stage == 0)
    has_umbrella = True  # Signature London gentleman prop kept through the dash!
    has_shoes = (stage <= 1)
    has_coat = (stage <= 2)
    has_waistcoat = (stage == 3)
    has_bowler = (stage <= 2)

    thigh_l = 6.5
    shin_l = 6.5
    upper_arm_l = 4.6
    forearm_l = 4.5

    def _safe_set(x: float, y: float, col: RGBA) -> None:
        ix, iy = int(round(x)), int(round(y))
        if ox <= ix < ox + 30 and 0 <= iy < 30:
            c.set(ix, iy, col)

    def _draw_umbrella(gx: float, gy: float, angle: float, length: float = 11.5) -> None:
        """Draw a crisp rolled black long-handle gentleman's umbrella held in hand."""
        # Clamp shaft tip cleanly inside the 30x30 frame bounds.
        ux, uy = math.cos(angle), math.sin(angle)
        tip_x = max(1.0, min(28.0, gx + ux * length))
        tip_y = max(1.5, min(27.5, gy + uy * length))
        # Curved wooden J-handle behind grip
        hx = max(1.0, min(28.0, gx - ux * 2.2))
        hy = max(1.5, min(27.5, gy - uy * 2.2))
        c.line(ox + gx, gy, ox + hx, hy, LDN.UMB_WOOD)
        _safe_set(ox + hx - uy * 1.1, hy + ux * 1.1, LDN.UMB_WOOD_HI)
        _safe_set(ox + hx - ux * 0.6 - uy * 1.2, hy - uy * 0.6 + ux * 1.2, LDN.UMB_WOOD_DK)
        # Rolled black silk body tapering from collar near hand to brass ferrule tip
        c.capsule(ox + gx + ux * 0.6, gy + uy * 0.6,
                  ox + tip_x - ux * 1.2, tip_y - uy * 1.2, 0.92, LDN.UMB_BLK)
        # Cool specular fold highlight along upper edge of rolled canopy
        nx, ny = -uy, ux
        if ny > 0:
            nx, ny = -nx, -ny
        c.line(ox + gx + ux * 1.6 + nx * 0.6, gy + uy * 1.6 + ny * 0.6,
               ox + tip_x - ux * 2.0 + nx * 0.4, tip_y - uy * 2.0 + ny * 0.4, LDN.UMB_HI)
        # Small brass strap ring near grip & gleaming ferrule point
        _safe_set(ox + gx + ux * 1.4, gy + uy * 1.4, LDN.BRASS)
        c.line(ox + tip_x - ux * 1.2, tip_y - uy * 1.2, ox + tip_x, tip_y, P.PALE)

    def draw_leg_ik(hx: float, hy: float, fx: float, fy: float, is_front: bool, toe_pitch: float = 0.0) -> None:
        kx, ky, afx, afy = _solve_ik(hx, hy, fx, fy, thigh_l, shin_l, bend_dir=-1.0)
        pants = P.SLACKS if is_front else P.SLACKS_BACK
        c.capsule(ox + hx, hy, ox + kx, ky, 1.5, pants)
        c.capsule(ox + kx, ky, ox + afx, min(28.0, afy), 1.2, pants)
        if is_front:
            c.line(ox + hx + 0.85, hy, ox + kx + 0.85, ky, P.SUIT_HI)
        if has_shoes:
            sc = LDN.OXFORD if is_front else P.VOID
            fy_cl = min(28.5, afy)
            tx = afx + 2.8
            ty = max(22.0, min(28.5, fy_cl + toe_pitch))
            c.capsule(ox + afx - 0.5, fy_cl, ox + tx, ty, 0.92, sc)
            if is_front:
                _safe_set(ox + afx + 1.4, min(28.0, fy_cl - 0.4), LDN.OXFORD_HI)
                _safe_set(ox + tx - 0.3, min(28.0, ty - 0.3), LDN.OXFORD_HI)
        else:
            skin_c = P.SKIN if is_front else P.SKIN_SHADE
            fy_cl = min(28.5, afy)
            c.capsule(ox + afx - 0.3, fy_cl, ox + afx + 2.2, min(28.5, fy_cl + toe_pitch * 0.6), 0.82, skin_c)
            _safe_set(ox + afx, min(27.0, fy_cl - 1.0), skin_c)
            if is_front:
                _safe_set(ox + afx + 2.1, min(28.0, fy_cl), P.SKIN_HI)

    def draw_arm_ik(sx: float, sy: float, hx: float, hy: float, is_front: bool,
                    carry_briefcase: bool = False, carry_umbrella: bool = False,
                    umb_angle: float = -0.35) -> None:
        ex, ey, ahx, ahy = _solve_ik(sx, sy, hx, hy, upper_arm_l, forearm_l, bend_dir=1.0)
        if has_coat:
            sleeve = LDN.COAT if is_front else LDN.COAT_SH
            cuff = LDN.COAT_HI if is_front else LDN.COAT_DK
        elif has_waistcoat:
            # Rolled crisp white shirt sleeves below slate waistcoat
            sleeve = P.SHIRT if is_front else P.SHIRT_SHADE
            cuff = P.SHIRT_SHADE
        else:
            sleeve = P.SKIN if is_front else P.SKIN_SHADE
            cuff = None

        c.capsule(ox + sx, sy, ox + ex, ey, 1.2, sleeve)
        c.capsule(ox + ex, ey, ox + ahx, ahy, 1.0, sleeve)
        if is_front and has_coat:
            c.line(ox + sx + 0.6, sy, ox + ex + 0.6, ey, LDN.COAT_HI)
        if cuff is not None:
            _safe_set(ox + ahx * 0.78 + ex * 0.22, ahy * 0.78 + ey * 0.22, cuff)

        if carry_umbrella:
            _draw_umbrella(ahx, ahy, umb_angle, length=10.5 if frame != 28 else 9.0)

        c.circle(ox + ahx, ahy, 0.88, P.SKIN if is_front else P.SKIN_SHADE)

        if carry_briefcase:
            bx = max(ox + 1, min(ox + 21, int(round(ox + ahx - 3.4))))
            by = max(2, min(23, int(round(ahy + 1.1))))
            c.hline(bx + 2, by - 1, 4, P.BRIEF_DARK)
            c.rect(bx, by, 8, 6, P.BRIEF_DARK)
            c.rect(bx + 1, by + 1, 6, 4, P.BRIEF)
            c.hline(bx + 1, by + 1, 6, P.BRIEF_HI)
            c.set(bx + 2, by + 2, LDN.BRASS)
            c.set(bx + 5, by + 2, LDN.BRASS)
            if has_newspaper:
                # Crisp folded broadsheet newspaper tucked along top of briefcase!
                c.rect(bx - 1, by - 2, 5, 3, LDN.NEWS)
                c.hline(bx - 1, by, 5, LDN.NEWS_SH)
                c.hline(bx, by - 1, 3, LDN.NEWS_INK)

    def draw_coat_tail(hx: float, hy: float, sx: float, sy: float, wave: float, lift: float) -> None:
        if not has_coat:
            return
        drape = min(2.4, max(0.0, lift * 0.45))
        hem_y = min(26.5, hy + 6.5 - drape * 0.55)
        back_x = hx - 4.4 - drape * 0.9 + math.sin(wave) * 0.75
        front_x = hx + 1.2
        c.polygon([
            (ox + hx - 1.2, hy - 1.5),
            (ox + hx + 1.0, hy + 0.5),
            (ox + hx + 0.2, hem_y - 0.5),
            (ox + back_x - 0.5, hem_y),
            (ox + hx - 2.6, hy + 2.4),
        ], LDN.COAT_SH)
        c.polygon([
            (ox + sx - 1.4, sy + 2.6),
            (ox + hx + 0.4, hy - 0.6),
            (ox + front_x, hy + 2.2),
            (ox + hx - 0.8, hem_y - 0.4),
            (ox + back_x, hem_y - 0.8),
            (ox + hx - 2.4, hy + 2.0),
        ], LDN.COAT)
        c.line(ox + hx - 1.4, hy + 0.2, ox + back_x, hem_y - 0.8, LDN.COAT_HI)
        c.hline(ox + int(round(back_x)), int(round(hem_y - 0.6)),
                max(2, int(round(hx - 0.6 - back_x))), LDN.COAT_DK)

    def draw_torso(hx: float, hy: float, sx: float, sy: float, coat_wave: float) -> None:
        dx, dy = sx - hx, sy - hy
        nx, ny = -dy, dx
        ln = max(1e-4, math.hypot(nx, ny))
        nx, ny = nx / ln, ny / ln

        if has_coat:
            body_col = LDN.COAT
        elif has_waistcoat:
            body_col = LDN.WAISTCOAT
        else:
            body_col = P.TANK

        poly = [
            (ox + sx + nx * 2.3, sy + ny * 2.3),
            (ox + sx - nx * 2.0, sy - ny * 2.0),
            (ox + hx - nx * 1.8, hy - ny * 1.8),
            (ox + hx + nx * 2.4, hy + ny * 2.4),
        ]
        c.polygon(poly, body_col)
        mid_x = (hx * 0.66 + sx * 0.34) + 1.4
        mid_y = (hy * 0.66 + sy * 0.34)
        c.circle(ox + mid_x, mid_y, 1.9, body_col)

        if has_coat:
            # Classic trench lapel, white shirt collar, burgundy tie accent, belt & brass buckle
            c.line(ox + sx + 1.6, sy - 0.3, ox + hx + 1.6, hy - 0.2, LDN.WAISTCOAT)
            c.line(ox + sx + 2.0, sy - 0.3, ox + sx + 1.5, sy + 2.4, P.SHIRT)
            _safe_set(ox + sx + 2.1, sy + 0.5, LDN.BOW)
            _safe_set(ox + sx + 2.2, sy + 1.4, LDN.BOW_HI)
            c.line(ox + sx - 1.5, sy, ox + hx - 1.7, hy + 0.2, LDN.COAT_HI)
            c.hline(ox + int(round(sx - 1.3)), int(round(sy - 0.5)), 4, LDN.COAT_HI)
            belt_x = int(round(hx * 0.8 + sx * 0.2 - 1.8))
            belt_y = int(round(hy * 0.8 + sy * 0.2))
            c.hline(ox + belt_x, belt_y, 5, LDN.COAT_DK)
            c.set(ox + belt_x + 3, belt_y, LDN.BRASS)
            if has_newspaper:
                # Subtle extra corner of rolled newspaper peeking behind coat back edge
                _safe_set(ox + hx - 2.3, hy - 1.0, LDN.NEWS)
        elif has_waistcoat:
            # Crisp white dress shirt V-front beneath tailored slate waistcoat + crooked bow tie!
            c.line(ox + sx + 1.7, sy - 0.4, ox + sx + 1.4, sy + 2.6, P.SHIRT)
            c.line(ox + sx + 2.2, sy - 0.1, ox + sx + 1.9, sy + 2.0, P.SHIRT)
            c.line(ox + sx - 1.4, sy, ox + hx - 1.4, hy, LDN.WAISTCOAT_HI)
            c.line(ox + sx + 1.2, sy + 2.8, ox + hx + 1.2, hy - 0.2, LDN.WAISTCOAT_DK)
            # Small brass waistcoat buttons
            _safe_set(ox + hx * 0.45 + sx * 0.55 + 1.0, hy * 0.45 + sy * 0.55 + 0.5, LDN.BRASS)
            _safe_set(ox + hx * 0.72 + sx * 0.28 + 1.1, hy * 0.72 + sy * 0.28 + 0.3, LDN.BRASS)
            # Crooked jaunty burgundy bow tie fluttering slightly askew!
            tilt = math.sin(coat_wave) * 0.55
            _safe_set(ox + sx + 2.5, sy - 0.1 + tilt, LDN.BOW_HI)
            _safe_set(ox + sx + 1.7, sy + 0.6 - tilt, LDN.BOW)
            _safe_set(ox + sx + 2.8, sy + 1.1 + tilt, LDN.BOW_DK)
            # Belt + tiny tail of shirt fluttering out back
            c.hline(ox + int(round(hx - 1.8)), int(round(hy + 1.0)), 5, P.BELT)
            c.set(ox + int(round(hx + 2.0)), int(round(hy + 1.0)), LDN.BRASS)
            flap = math.sin(coat_wave) * 0.7
            c.line(ox + hx - 1.5, hy + 0.5, ox + hx - 3.6, hy + 1.3 + flap, P.SHIRT)
        else:
            # Stage 4: White ribbed undershirt/tank top rolled up + bare shoulders + belt
            c.line(ox + sx + 1.0, sy, ox + hx + 1.4, hy, P.TANK_RIB)
            c.line(ox + sx - 0.8, sy + 0.4, ox + hx - 0.6, hy, P.TANK_RIB)
            c.circle(ox + sx + 0.2, sy + 0.6, 1.3, P.SKIN)
            c.hline(ox + int(round(hx - 1.8)), int(round(hy + 1.0)), 5, P.BELT)
            c.set(ox + int(round(hx + 2.1)), int(round(hy + 1.0)), LDN.BRASS)
            # Rolled hem highlight above belt
            c.hline(ox + int(round(hx - 1.6)), int(round(hy - 0.1)), 4, P.WHITE)

    def draw_head(hx: float, hy: float, panicked: bool = False) -> None:
        c.circle(ox + hx, hy, 2.65, P.SKIN)
        _safe_set(ox + hx + 2.2, hy + 0.2, P.SKIN_HI)
        _safe_set(ox + hx + 1.1, hy + 2.0, P.SKIN_SHADE)
        # Gentleman's dark moustache hint
        _safe_set(ox + hx + 1.6, hy + 0.9, P.HAIR)
        _safe_set(ox + hx + 2.2, hy + 0.9, P.HAIR)
        # Side hair
        c.capsule(ox + hx - 2.3, hy - 0.5, ox + hx - 0.8, hy - 1.9, 0.9, P.HAIR)
        _safe_set(ox + hx - 2.0, hy + 0.5, P.HAIR)
        if has_bowler:
            # Classic City of London bowler hat sitting neatly inside the frame!
            brim_y = max(2.8, hy - 2.0)
            c.hline(ox + int(round(hx - 3.2)), int(round(brim_y)), 7, LDN.BOWLER)
            c.rect(ox + int(round(hx - 2.0)), max(0, int(round(brim_y - 2.6))), 4, 3, LDN.BOWLER)
            c.hline(ox + int(round(hx - 1.0)), max(0, int(round(brim_y - 3.0))), 2, LDN.BOWLER)
            _safe_set(ox + hx - 0.8, max(0.0, brim_y - 2.3), LDN.BOWLER_HI)
            c.hline(ox + int(round(hx - 2.0)), max(0, int(round(brim_y - 0.7))), 4, LDN.HAT_BAND)
        else:
            # Windblown gentleman hair (lost bowler hat!)
            c.line(ox + hx - 2.2, hy - 1.2, ox + hx - 4.0, hy - 2.3, P.HAIR)
            c.line(ox + hx - 1.2, hy - 2.2, ox + hx - 2.8, hy - 3.2, P.HAIR)
            _safe_set(ox + hx + 0.4, hy - 2.2, P.SKIN_HI)
        # Eye & glasses glint
        _safe_set(ox + hx + 0.8, hy - 0.5, P.GLASSES)
        _safe_set(ox + hx + 1.5, hy - 0.5, P.GLASSES)
        _safe_set(ox + hx + 0.0, hy - 0.6, P.VOID)
        if panicked or stage >= 2:
            _safe_set(ox + hx + 1.8, hy + 1.4, P.VOID)
        if stage >= 2 and (frame % 4 in (0, 1)):
            _safe_set(ox + hx - 3.6, hy - 1.8, P.SWEAT)

    # ---- Slide crouch (frame 28) ----
    if frame == 28:
        hip_x, hip_y = 11.4, 24.0
        sh_x, sh_y = 8.8, 19.2
        draw_coat_tail(hip_x, hip_y, sh_x, sh_y, wave=0.4, lift=2.6)
        draw_arm_ik(sh_x, sh_y + 0.4, 4.4, 27.2, is_front=False)
        draw_leg_ik(hip_x, hip_y, 11.8, 28.3, is_front=False)
        draw_torso(hip_x, hip_y, sh_x, sh_y, coat_wave=0.4)
        draw_leg_ik(hip_x + 0.6, hip_y + 0.2, 22.8, 28.1, is_front=True, toe_pitch=-0.6)
        draw_arm_ik(sh_x + 0.8, sh_y + 0.4, 15.8, 20.6, is_front=True,
                    carry_briefcase=has_briefcase,
                    carry_umbrella=(not has_briefcase) and has_umbrella, umb_angle=-0.22)
        draw_head(9.6, 15.8, panicked=True)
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

        hip_x = 13.4
        hip_y = 17.0 + bob
        sh_x = hip_x + lean
        sh_y = hip_y - 6.4
        hd_x = sh_x + 0.8
        hd_y = sh_y - 3.3
        c.circle(ox + sh_x + 0.4, sh_y - 1.1, 1.25, P.SKIN)

        ffx_o, ffy_o = _lerp_loop(_RUN_FOOT_OFFSETS, u)
        bfx_o, bfy_o = _lerp_loop(_RUN_FOOT_OFFSETS, u + 0.5)
        f_toe = -1.2 if ffx_o < -3.0 else (0.5 if ffx_o > 4.0 else 0.0)
        b_toe = -1.2 if bfx_o < -3.0 else (0.5 if bfx_o > 4.0 else 0.0)

        fhx_o, fhy_o = _lerp_loop(_RUN_HAND_OFFSETS, u + 0.5)
        bhx_o, bhy_o = _lerp_loop(_RUN_HAND_OFFSETS, u)
        if has_briefcase:
            # Front arm holds briefcase low; back arm carries umbrella forward/angled!
            fhx_o = fhx_o * 0.45 - 0.6
            fhy_o = 6.7 + abs(math.sin(phase_rad)) * 0.8
            front_umb, back_umb = False, has_umbrella
            umb_ang = -0.35 + math.sin(phase_rad) * 0.08
        else:
            # Front arm proudly brandishes the rolled umbrella forward while sprinting!
            front_umb, back_umb = has_umbrella, False
            umb_ang = -0.28 + math.sin(phase_rad) * 0.12

        draw_coat_tail(hip_x, hip_y, sh_x, sh_y, wave=phase_rad * 1.5, lift=1.6 + abs(math.sin(phase_rad)) * 1.2)
        draw_arm_ik(sh_x, sh_y + 0.4, sh_x + bhx_o, sh_y + bhy_o, is_front=False,
                    carry_umbrella=back_umb, umb_angle=umb_ang)
        draw_leg_ik(hip_x, hip_y, hip_x + bfx_o, hip_y + bfy_o, is_front=False, toe_pitch=b_toe)
        draw_torso(hip_x, hip_y, sh_x, sh_y, coat_wave=phase_rad * 1.5)
        draw_leg_ik(hip_x, hip_y, hip_x + ffx_o, hip_y + ffy_o, is_front=True, toe_pitch=f_toe)
        draw_arm_ik(sh_x + 0.3, sh_y + 0.5, sh_x + fhx_o, sh_y + fhy_o, is_front=True,
                    carry_briefcase=has_briefcase, carry_umbrella=front_umb, umb_angle=umb_ang)
        draw_head(hd_x, hd_y)
        return

    # ---- Jump launch / ascent (16..19) ----
    if frame <= 19:
        t = (frame - 16) / 3.0
        hip_x, hip_y = 13.6, 16.8 - t * 1.8
        sh_x, sh_y = hip_x + 3.2, hip_y - 6.4
        hd_x, hd_y = sh_x + 0.9, sh_y - 3.4
        draw_coat_tail(hip_x, hip_y, sh_x, sh_y, wave=0.8 + t * 1.8, lift=0.8 - t * 1.8)
        draw_arm_ik(sh_x, sh_y + 0.3, sh_x - 5.0, sh_y + 3.8, is_front=False,
                    carry_umbrella=has_briefcase and has_umbrella, umb_angle=-0.55)
        draw_leg_ik(hip_x, hip_y, hip_x - 5.8, hip_y + 10.4 - t * 1.4, is_front=False, toe_pitch=1.0)
        draw_torso(hip_x, hip_y, sh_x, sh_y, coat_wave=t * 2.0)
        draw_leg_ik(hip_x, hip_y, hip_x + 5.6, hip_y + 7.2 - t * 1.4, is_front=True, toe_pitch=0.6)
        draw_arm_ik(sh_x + 0.3, sh_y + 0.3, sh_x + 5.6, sh_y - 2.4 - t * 1.6, is_front=True,
                    carry_briefcase=has_briefcase,
                    carry_umbrella=(not has_briefcase) and has_umbrella, umb_angle=-0.45)
        draw_head(hd_x, hd_y, panicked=True)
        return

    # ---- Airborne / Fall (20..26) ----
    if frame <= 26:
        t = (frame - 20) / 6.0
        wave = t * math.pi * 2.0
        hip_x, hip_y = 13.6, 16.0 + math.sin(wave) * 0.6
        sh_x, sh_y = hip_x + 1.8, hip_y - 6.3
        hd_x, hd_y = sh_x + 0.9, sh_y - 3.4
        draw_coat_tail(hip_x, hip_y, sh_x, sh_y, wave=wave * 1.8, lift=4.6)
        draw_arm_ik(sh_x, sh_y + 0.3, sh_x - 5.8, sh_y - 2.4 + math.sin(wave) * 1.3, is_front=False,
                    carry_umbrella=has_briefcase and has_umbrella, umb_angle=-0.85)
        draw_leg_ik(hip_x, hip_y, hip_x - 6.0 + math.sin(wave) * 1.2, hip_y + 9.2, is_front=False)
        draw_torso(hip_x, hip_y, sh_x, sh_y, coat_wave=wave * 1.8)
        draw_leg_ik(hip_x, hip_y, hip_x + 5.6 - math.sin(wave) * 1.0, hip_y + 9.6, is_front=True)
        draw_arm_ik(sh_x + 0.3, sh_y + 0.3, sh_x + 6.0, sh_y - 2.8 - math.sin(wave) * 1.2, is_front=True,
                    carry_briefcase=has_briefcase,
                    carry_umbrella=(not has_briefcase) and has_umbrella, umb_angle=-0.58)
        draw_head(hd_x, hd_y, panicked=True)
        return

    # ---- Stumble / Scramble (27, 29..37) ----
    st = (frame - 27) / 10.0
    lean = math.sin(st * math.pi) * 3.6 + 3.0
    dip = math.sin(st * math.pi) * 3.4
    hip_x, hip_y = 12.8, 17.4 + dip
    sh_x, sh_y = hip_x + lean, hip_y - 5.8
    hd_x, hd_y = sh_x + 1.1, sh_y - 3.3
    draw_coat_tail(hip_x, hip_y, sh_x, sh_y, wave=st * 7.5, lift=1.8)
    draw_arm_ik(sh_x, sh_y + 0.3, sh_x - 5.0, min(27.5, sh_y + 4.4), is_front=False,
                carry_umbrella=has_briefcase and has_umbrella, umb_angle=-0.20)
    draw_leg_ik(hip_x, hip_y, hip_x - 5.0 + st * 2.0, 28.4, is_front=False)
    draw_torso(hip_x, hip_y, sh_x, sh_y, coat_wave=st * 7.5)
    draw_leg_ik(hip_x, hip_y, hip_x + 5.6, 28.4, is_front=True)
    draw_arm_ik(sh_x + 0.3, sh_y + 0.4, sh_x + 5.2, min(27.8, sh_y + 5.2), is_front=True,
                carry_briefcase=has_briefcase,
                carry_umbrella=(not has_briefcase) and has_umbrella, umb_angle=0.12)
    draw_head(hd_x, hd_y, panicked=True)


def make_player_stage(stage: int) -> Canvas:
    c = Canvas(1140, 30)
    for f in range(38):
        _draw_london_frame(c, f * 30, f, stage)
    return c


# =============================================================================
# 2. OBSTACLES (72x18 = 4x 18x18 bottom-aligned) & OBSTACLES2 (36x18 = 2x 18x18)
# =============================================================================

def make_obstacles() -> Canvas:
    c = Canvas(72, 18)

    # Frame 0 (x=0..17): Royal Mail Red Pillar Post Box
    ox = 0
    # Black cast-iron cylindrical plinth base
    c.rect(ox + 4, 15, 10, 3, LDN.IRON_DK)
    c.hline(ox + 4, 15, 10, LDN.IRON_HI)
    # Main crimson cylindrical pillar body
    c.rect(ox + 5, 4, 8, 11, LDN.RED)
    c.vline(ox + 5, 4, 11, LDN.RED_HI)
    c.vline(ox + 6, 4, 11, LDN.RED_HI)
    c.vline(ox + 11, 4, 11, LDN.RED_SH)
    c.vline(ox + 12, 4, 11, LDN.RED_DK)
    # Domed top cap overhanging slightly
    c.rect(ox + 4, 2, 10, 2, LDN.RED)
    c.hline(ox + 5, 1, 8, LDN.RED_HI)
    c.hline(ox + 6, 0, 6, LDN.RED_SH)
    c.hline(ox + 4, 4, 10, LDN.RED_DK)
    # Posting letter slot & small white collection plate
    c.hline(ox + 7, 6, 4, LDN.IRON_DK)
    c.hline(ox + 7, 5, 4, LDN.RED_DK)
    c.rect(ox + 7, 9, 4, 3, P.WHITE)
    c.hline(ox + 8, 10, 2, LDN.IRON)
    # Subtle royal gold crown cipher dot
    c.set(ox + 8, 7, LDN.BRASS_HI)
    c.set(ox + 9, 7, LDN.BRASS)
    c.hline(ox + 4, 17, 10, P.VOID)

    # Frame 1 (x=18..35): Mini K6 Red Phone Booth Top
    ox = 18
    # Red lower plinth & base
    c.rect(ox + 3, 15, 12, 3, LDN.RED_SH)
    c.hline(ox + 3, 17, 12, P.VOID)
    # Main kiosk frame
    c.rect(ox + 3, 3, 12, 12, LDN.RED)
    c.vline(ox + 3, 3, 12, LDN.RED_HI)
    c.vline(ox + 14, 3, 12, LDN.RED_DK)
    # Iconic arched domed roof cap
    c.rect(ox + 2, 2, 14, 2, LDN.RED)
    c.hline(ox + 3, 1, 12, LDN.RED_HI)
    c.hline(ox + 5, 0, 8, LDN.RED_SH)
    # Illuminated TELEPHONE fascia panel + tiny gold crown
    c.rect(ox + 5, 3, 8, 2, P.WHITE)
    c.hline(ox + 6, 4, 6, LDN.IRON)
    c.set(ox + 8, 2, LDN.BRASS_HI)
    c.set(ox + 9, 2, LDN.BRASS)
    # Multi-pane mullioned window grid with faint warm lamp glow
    c.rect(ox + 5, 6, 8, 8, P.GLASS_DARK)
    c.rect(ox + 6, 7, 2, 2, P.GLASS_LIT_WARM)
    c.rect(ox + 10, 7, 2, 2, P.GLASS_LIGHT)
    c.rect(ox + 6, 10, 2, 2, P.GLASS_LIGHT)
    c.rect(ox + 10, 10, 2, 2, P.GLASS_MID)
    # Crisp red window mullions
    c.vline(ox + 8, 6, 8, LDN.RED)
    c.vline(ox + 9, 6, 8, LDN.RED_HI)
    c.hline(ox + 5, 9, 8, LDN.RED)
    c.hline(ox + 5, 12, 8, LDN.RED_DK)

    # Frame 2 (x=36..53): Wooden Pub Barrel
    ox = 36
    # Barrel silhouette bulging in the middle
    for yy in range(4, 18):
        t = abs(yy - 10.5) / 7.0
        half_w = int(round(6.6 - t * t * 1.9))
        left = ox + 9 - half_w
        width = half_w * 2
        c.hline(left, yy, width, LDN.OAK)
        # Curved oak stave lines
        c.set(left, yy, LDN.OAK_DK)
        c.set(left + 1, yy, LDN.OAK_HI)
        c.set(left + width - 1, yy, LDN.OAK_DK)
        c.set(left + width - 2, yy, LDN.OAK_SH)
        if yy % 1 == 0:
            for sx in (ox + 6, ox + 9, ox + 12):
                if left < sx < left + width - 1:
                    c.set(sx, yy, LDN.OAK_SH)
    # Top oval lid
    c.hline(ox + 5, 3, 8, LDN.OAK_DK)
    c.hline(ox + 5, 4, 8, LDN.OAK_HI)
    # Iron binding hoops with rivets
    for hy in (6, 10, 14):
        hw = 6 if hy == 10 else 5
        c.hline(ox + 9 - hw, hy, hw * 2, LDN.IRON)
        c.hline(ox + 9 - hw, hy + 1, hw * 2, LDN.IRON_DK)
        c.set(ox + 9 - hw + 1, hy, LDN.IRON_HI)
        c.set(ox + 9 + hw - 2, hy, LDN.IRON_HI)
    # Brass ale tap spigot on lower front
    c.rect(ox + 8, 12, 2, 2, LDN.BRASS)
    c.set(ox + 9, 12, LDN.BRASS_HI)
    c.set(ox + 8, 14, LDN.BRASS_DK)
    c.hline(ox + 5, 17, 8, P.VOID)

    # Frame 3 (x=54..71): Victorian Umbrella Stand with Rolled Umbrellas
    ox = 54
    # Rolled umbrellas sticking up inside stand (black, navy, racing green!)
    # Left navy umbrella
    c.line(ox + 6, 15, ox + 5, 4, LDN.UMB_NAVY)
    c.line(ox + 7, 15, ox + 6, 4, LDN.UMB_NAVY_HI)
    c.line(ox + 5, 4, ox + 4, 2, LDN.UMB_WOOD)
    c.set(ox + 3, 3, LDN.UMB_WOOD_HI)
    # Center classic black umbrella
    c.line(ox + 9, 15, ox + 9, 2, LDN.UMB_BLK)
    c.line(ox + 10, 15, ox + 10, 3, LDN.UMB_HI)
    c.hline(ox + 9, 1, 3, LDN.UMB_WOOD_HI)
    c.set(ox + 12, 2, LDN.UMB_WOOD_DK)
    # Right racing-green umbrella
    c.line(ox + 12, 15, ox + 13, 5, LDN.UMB_GREEN)
    c.line(ox + 11, 15, ox + 12, 5, LDN.UMB_GREEN_HI)
    c.line(ox + 13, 5, ox + 14, 3, LDN.UMB_WOOD)
    c.set(ox + 15, 4, LDN.UMB_WOOD_HI)
    # Cast-iron & brass stand frame + drip tray base
    c.vline(ox + 4, 9, 8, LDN.IRON)
    c.vline(ox + 13, 9, 8, LDN.IRON)
    c.vline(ox + 4, 9, 7, LDN.IRON_HI)
    c.hline(ox + 3, 9, 12, LDN.BRASS)
    c.hline(ox + 4, 10, 10, LDN.BRASS_DK)
    c.hline(ox + 4, 13, 10, LDN.IRON)
    c.rect(ox + 3, 15, 12, 2, LDN.IRON_DK)
    c.hline(ox + 4, 15, 10, LDN.BRASS_SH)
    c.hline(ox + 3, 17, 12, P.VOID)

    return c


def make_obstacles2() -> Canvas:
    c = Canvas(36, 18)

    # Frame 0 (x=0..17): Black Wrought-Iron Victorian Bollard
    ox = 0
    # Stepped cast-iron plinth base
    c.rect(ox + 4, 15, 10, 3, LDN.IRON_DK)
    c.hline(ox + 4, 15, 10, LDN.IRON_HI)
    c.rect(ox + 5, 13, 8, 2, LDN.IRON)
    # Fluted tapering column shaft
    c.rect(ox + 6, 4, 6, 9, LDN.IRON)
    c.vline(ox + 6, 4, 9, LDN.IRON_HI)
    c.vline(ox + 7, 4, 9, LDN.UMB_MID)
    c.vline(ox + 11, 4, 9, LDN.IRON_DK)
    # Ornate ringed collars & classic gold City band
    c.hline(ox + 5, 5, 8, LDN.IRON_HI)
    c.hline(ox + 5, 6, 8, LDN.IRON_DK)
    c.hline(ox + 6, 7, 6, LDN.BRASS)
    c.set(ox + 7, 7, LDN.BRASS_HI)
    c.hline(ox + 5, 11, 8, LDN.IRON_HI)
    c.hline(ox + 5, 12, 8, LDN.IRON_DK)
    # Domed ball finial top
    c.rect(ox + 6, 2, 6, 2, LDN.IRON)
    c.hline(ox + 7, 1, 4, LDN.IRON_HI)
    c.set(ox + 8, 0, P.MID_LIGHT)
    c.set(ox + 9, 0, LDN.IRON)
    c.hline(ox + 4, 17, 10, P.VOID)

    # Frame 1 (x=18..35): Pub Chalk A-Frame Sign
    ox = 18
    # Back angled wooden leg giving crisp A-frame depth
    c.line(ox + 11, 3, ox + 15, 17, LDN.OAK_DK)
    c.line(ox + 12, 4, ox + 16, 17, LDN.OAK_SH)
    # Chain strut connecting legs near bottom
    c.hline(ox + 10, 14, 5, LDN.IRON_HI)
    # Front chalkboard panel slightly leaning right->top
    c.polygon([(ox + 2, 16), (ox + 5, 2), (ox + 13, 2), (ox + 11, 16)], LDN.OAK)
    c.polygon([(ox + 3, 14), (ox + 6, 3), (ox + 12, 3), (ox + 10, 14)], LDN.CHALK_BG)
    # Wooden frame highlight along left/top edge
    c.line(ox + 2, 16, ox + 5, 2, LDN.OAK_HI)
    c.hline(ox + 5, 2, 8, LDN.OAK_HI)
    # Bottom legs grounded cleanly at y=17
    c.vline(ox + 2, 15, 3, LDN.OAK_DK)
    c.vline(ox + 11, 15, 3, LDN.OAK_DK)
    c.set(ox + 15, 17, P.VOID)
    c.set(ox + 16, 17, P.VOID)
    # Chalk lettering strokes & tiny ale pint glass doodle!
    c.hline(ox + 6, 5, 5, LDN.CHALK)
    c.hline(ox + 5, 7, 4, LDN.CHALK_DIM)
    c.hline(ox + 5, 9, 5, LDN.CHALK_DIM)
    # Cute chalk pint doodle
    c.rect(ox + 6, 11, 3, 2, LDN.ALE)
    c.hline(ox + 6, 10, 3, LDN.FOAM)
    c.set(ox + 9, 11, LDN.CHALK)
    return c


# =============================================================================
# 3. FLIGHT PICKUPS (36x12 RGBA, 3 frames of 12x12)
#    0: Teacup with steam
#    1: Red double-decker bus ticket
#    2: Gold pocket watch
# =============================================================================

def make_flight_pickup() -> Canvas:
    c = Canvas(36, 12)
    pal = {
        "S": LDN.STEAM, "s": with_alpha(P.WHITE, 160),
        "W": LDN.PORC, "w": LDN.PORC_SH, "B": LDN.PORC_BLUE,
        "T": LDN.TEA, "t": LDN.TEA_HI,
        "R": LDN.RED, "r": LDN.RED_HI, "d": LDN.RED_DK,
        "C": LDN.DIAL, "c": LDN.DIAL_SH, "K": LDN.IRON_DK,
        "G": LDN.BRASS, "H": LDN.BRASS_HI, "D": LDN.BRASS_DK, "A": LDN.BRASS_SH,
    }
    teacup = [
        "...S...s....",
        "....S.S.....",
        "...s...S....",
        "..WWWWWW....",
        ".WTttTTtWW..",
        ".Wwwwwww..W.",
        ".WBBBBBBWW..",
        "..WWwwwwW...",
        "...wwWWw....",
        ".wWWWWWWWWw.",
        "..BBBBBBBB..",
        "...wwwwww...",
    ]
    bus_ticket = [
        "............",
        ".dRRRRRRRRd.",
        "dRCCCCCCCCRd",
        "dRCrRRRRrCRd",
        "dRCRWWRWRCRd",
        "dRCRRRRRRCRd",
        "dRCRWWRWRCRd",
        "dRCrKRRKrCRd",
        "dRCCCCCCCCRd",
        ".dRRRRRRRRd.",
        "..dddddddd..",
        "............",
    ]
    pocket_watch = [
        "....HHH.....",
        "...D...D....",
        "...DGHGD....",
        "..DDHHHHD...",
        ".DHCCCCCCAD.",
        ".DHCCKCCCAD.",
        ".DGCcKCCCAD.",
        ".DGCcKKCCAD.",
        ".DACCccCCAD.",
        "..DACCCCAD..",
        "...DDAAAD...",
        ".....DD.....",
    ]
    _stamp_map(c, 0, 0, teacup, pal)
    _stamp_map(c, 12, 0, bus_ticket, pal)
    _stamp_map(c, 24, 0, pocket_watch, pal)
    return c


# =============================================================================
# 4. FLIGHT GLIDERS (36x22 RGBA)
#    Open classic black canopy umbrella glider!
#    flight-coat-wing.png: wide soaring classic black canopy umbrella
#    flight-paper-plane.png: sleek wind-gliding open black umbrella variant
# =============================================================================

def make_flight_coat_wing() -> Canvas:
    c = Canvas(36, 22)
    pal = {
        "K": LDN.UMB_BLK, "M": LDN.UMB_MID, "H": LDN.UMB_HI, "R": LDN.UMB_RIM,
        "W": LDN.UMB_WOOD, "h": LDN.UMB_WOOD_HI, "d": LDN.UMB_WOOD_DK,
        "G": LDN.BRASS, "g": LDN.BRASS_HI,
    }
    rows = [
        ".................gG.................",
        ".................GK.................",
        ".............KKHHMMHHKK.............",
        "..........KKHHMMMMMMMMHHKK..........",
        "........KHHMMKKMMMMMMKKMMHHK........",
        "......KHMMMKKMMMRRRMMMKKMMMHHK......",
        "....KHMMMKKMMMMMMMMMMMMMMKKMMHHK....",
        "...KHMMKKMMMMMMHHHHHHMMMMMMKKMMHK...",
        "..KMMKKMMMMMMKKKKKKKKKKMMMMMMKKMMK..",
        ".KMKMMKKKKMMKMMMMMMMMMMKMMKKKKMMKMK.",
        ".KK.KK...KK..KKKKKKKKKK..KK...KK.KK.",
        ".................KK.................",
        ".................KM.................",
        ".................KK.................",
        ".................KK.................",
        ".................KK.................",
        ".................G..................",
        ".................W..................",
        ".................Wh.................",
        "................dWh.................",
        "...............dW.d.................",
        "................dd..................",
    ]
    _stamp_map(c, 0, 0, rows, pal)
    return c


def make_flight_paper_plane() -> Canvas:
    # Slightly forward-tilted open classic black canopy umbrella gliding right!
    c = Canvas(36, 22)
    pal = {
        "K": LDN.UMB_BLK, "M": LDN.UMB_MID, "H": LDN.UMB_HI, "R": LDN.UMB_RIM,
        "S": P.WHITE, "W": LDN.UMB_WOOD, "h": LDN.UMB_WOOD_HI, "d": LDN.UMB_WOOD_DK,
        "G": LDN.BRASS, "g": LDN.BRASS_HI,
    }
    rows = [
        "....................................",
        ".......................gG...........",
        "..................KKHHMMK...........",
        "...............KKHHMMMMMHHK.........",
        "............KKHHMMKMMMMMMHHK........",
        "..........KHHMMMKKMMRRRRMMHHK.......",
        "........KHMMMKKMMMMMMHHMMMMHHK......",
        "..S...KHMMMKKMMMMMMMMMMMMMMKMMK.....",
        ".....KMMKKMMMMMMMMKKKKKKKKMMKMMK....",
        ".S..KMMKMMMMKKKKKKMMMMMMMMKKKMMK....",
        "...KK..KK..KK..KKK..KKKKK...KK.K....",
        "................KK..KK..............",
        "...............KK...................",
        "..............KK....................",
        ".............KK.....................",
        "............KW......................",
        "...........GW.......................",
        "..........dWh.......................",
        ".........dWh........................",
        "..........d.........................",
        "....................................",
        "....................................",
    ]
    _stamp_map(c, 0, 0, rows, pal)
    return c


# =============================================================================
# 5. SEAMLESS LONDON SKYLINES
#    background-trimmed.png (480x48, BG_SKYLINE_BASE = #868696)
#    midground1-trimmed.png & midground2-trimmed.png (480x97, MID_SKYLINE_BASE = #646A7D)
# =============================================================================

def make_background_skyline() -> Canvas:
    """Seamless 480x48 London skyline in neutral mid-grey/slate featuring:
       Big Ben (Elizabeth Tower), London Eye, The Shard, and Tower Bridge.
    """
    w, h = 480, 48
    c = Canvas(w, h)
    rng = random.Random(4420)

    # Low distant Thames embankment & City filler silhouettes (wrapping cleanly).
    filler = [
        (0, 22, 20), (20, 18, 25), (37, 20, 18), (94, 20, 22), (112, 18, 17),
        (129, 16, 20), (192, 20, 18), (210, 18, 23), (226, 18, 17), (274, 20, 24),
        (292, 22, 19), (312, 18, 22), (328, 16, 17), (416, 22, 24), (436, 20, 19),
        (454, 18, 21), (470, 14, 20),
    ]
    for tx, bw, bh in filler:
        top = h - bh
        col = shade(BG_SKYLINE_BASE, rng.randint(-6, 7))
        _wrap_rect(c, tx, top, bw, bh, col)
        _wrap_hline(c, tx, top, bw, shade(col, 14))
        _wrap_vline(c, tx, top, bh, shade(col, 8))
        _wrap_vline(c, tx + bw - 1, top, bh, shade(col, -9))

    # --- Landmark 1: Big Ben (Elizabeth Tower) & Palace of Westminster (x=54..96) ---
    col_bb = shade(BG_SKYLINE_BASE, 2)
    col_bb_hi = shade(BG_SKYLINE_BASE, 16)
    col_bb_dk = shade(BG_SKYLINE_BASE, -10)
    # Westminster low wing & pitched roof beside tower
    _wrap_rect(c, 50, 32, 24, 16, shade(col_bb, -4))
    _wrap_poly(c, [(50, 32), (62, 28), (74, 32)], shade(col_bb, 4))
    _wrap_hline(c, 50, 32, 24, col_bb_hi)
    # Elizabeth Tower main shaft
    _wrap_rect(c, 74, 18, 14, 30, col_bb)
    _wrap_vline(c, 74, 18, 30, col_bb_hi)
    _wrap_vline(c, 87, 18, 30, col_bb_dk)
    # Clock stage overhang + corner pinnacles
    _wrap_rect(c, 72, 16, 18, 9, shade(col_bb, 3))
    _wrap_hline(c, 72, 16, 18, col_bb_hi)
    _wrap_vline(c, 72, 13, 4, col_bb_hi)
    _wrap_vline(c, 89, 13, 4, col_bb_dk)
    # Bright circular clock face silhouette
    _wrap_circle(c, 81, 20.5, 2.8, shade(BG_SKYLINE_BASE, 32))
    c.set(81, 20, col_bb_dk)
    c.set(80, 20, col_bb_dk)
    # Steep Gothic spire & needle finial
    _wrap_poly(c, [(74, 16), (81, 4), (88, 16)], shade(col_bb, -2))
    _wrap_rect(c, 79, 8, 4, 3, shade(col_bb, 8))
    _wrap_vline(c, 81, 0, 5, col_bb_hi)

    # --- Landmark 2: London Eye Giant Observation Wheel (centered x=162, y=24) ---
    eye_col = shade(BG_SKYLINE_BASE, -6)
    eye_hi = shade(BG_SKYLINE_BASE, 16)
    cx, cy, r = 162.0, 23.0, 17.0
    # A-frame angled steel support struts
    _wrap_line(c, cx - 1, cy, cx - 9, h - 1, eye_col)
    _wrap_line(c, cx + 1, cy, cx + 9, h - 1, eye_col)
    _wrap_line(c, cx, cy, cx - 8, h - 1, eye_hi)
    # Delicate spoked wheel cables
    for i in range(12):
        ang = (i / 12.0) * math.pi * 2.0
        _wrap_line(c, cx, cy, cx + math.cos(ang) * (r - 1.5), cy + math.sin(ang) * (r - 1.5),
                   shade(BG_SKYLINE_BASE, 10))
    # Outer rim & capsule pods
    _wrap_ring(c, cx, cy, r + 0.6, r - 1.1, eye_col)
    _wrap_ring(c, cx, cy, r - 0.1, r - 0.9, eye_hi)
    for i in range(16):
        ang = (i / 16.0) * math.pi * 2.0
        px = cx + math.cos(ang) * (r + 1.0)
        py = cy + math.sin(ang) * (r + 1.0)
        _wrap_circle(c, px, py, 0.9, eye_hi)
    _wrap_circle(c, cx, cy, 2.0, eye_col)

    # --- Landmark 3: The Shard Tapering Glass Spire (centered x=256) ---
    sh_mid = shade(BG_SKYLINE_BASE, 2)
    sh_hi = shade(BG_SKYLINE_BASE, 20)
    sh_dk = shade(BG_SKYLINE_BASE, -11)
    # Tall faceted glass triangle with jagged asymmetrical peak
    _wrap_poly(c, [(244, h), (255, 2), (258, 0), (268, h)], sh_mid)
    _wrap_poly(c, [(244, h), (255, 2), (256, 2), (252, h)], sh_hi)
    _wrap_poly(c, [(257, 1), (258, 0), (268, h), (261, h)], sh_dk)
    # Subtle glass facet step lines catching daylight
    _wrap_line(c, 250, 26, 257, 1, shade(BG_SKYLINE_BASE, 26))
    _wrap_line(c, 255, 16, 263, 38, shade(BG_SKYLINE_BASE, 14))
    _wrap_vline(c, 256, 0, 5, sh_hi)

    # --- Landmark 4: Tower Bridge (x=344..416) ---
    tb = shade(BG_SKYLINE_BASE, -3)
    tb_hi = shade(BG_SKYLINE_BASE, 14)
    tb_dk = shade(BG_SKYLINE_BASE, -12)
    # Left & right river embankment piers
    _wrap_rect(c, 344, 34, 14, 14, tb)
    _wrap_rect(c, 402, 34, 14, 14, tb)
    # Bascule bridge roadway deck
    _wrap_rect(c, 344, 31, 72, 3, tb)
    _wrap_hline(c, 344, 31, 72, tb_hi)
    # Twin high pedestrian walkways linking the two Gothic towers
    _wrap_rect(c, 366, 17, 28, 3, tb)
    _wrap_hline(c, 366, 17, 28, tb_hi)
    # Twin neo-Gothic towers with peaked turrets
    for tx in (358, 392):
        _wrap_rect(c, tx, 15, 10, h - 15, tb)
        _wrap_vline(c, tx, 15, h - 15, tb_hi)
        _wrap_vline(c, tx + 9, 15, h - 15, tb_dk)
        # Turret peaks & central steep roof
        _wrap_poly(c, [(tx, 15), (tx + 5, 6), (tx + 10, 15)], shade(tb, 4))
        _wrap_vline(c, tx, 12, 3, tb_hi)
        _wrap_vline(c, tx + 9, 12, 3, tb_dk)
        _wrap_vline(c, tx + 5, 4, 3, tb_hi)
    # Suspension chain arcs descending from towers to outer piers
    for i in range(15):
        t = i / 14.0
        yl = 17 + (1.0 - (1.0 - t) * (1.0 - t)) * 14
        c.set(int(round(358 - t * 14)), int(round(yl)), tb_hi)
        c.set(int(round(402 + t * 14)), int(round(yl)), tb_hi)

    # Bottom fade into exact BG_SKYLINE_BASE for zero horizontal seam
    _fade_skyline_bottom(c, BG_SKYLINE_BASE, fade_h=12)
    return c


def _make_midground_london(seed: int, gable_indices: set[int], mansard_indices: set[int],
                           chimney_indices: set[int], window_alpha: int) -> Canvas:
    """Seamless 480x97 Victorian London roofline & façade layer in MID_SKYLINE_BASE tones:
       Victorian gables, brick chimney pot forests, mansard roofs & Georgian sash windows.
    """
    w, h = 480, 97
    c = Canvas(w, h)
    rng = random.Random(seed)

    # Seamless 480px partition into 16 Victorian terraced townhouses / mansion blocks (30px avg)
    widths = [30, 26, 34, 28, 32, 26, 30, 34, 28, 32, 26, 30, 34, 28, 30, 32]
    assert sum(widths) == w
    x = 0
    for idx, bw in enumerate(widths):
        bh = rng.randint(46, 66)
        top = h - bh
        base_col = shade(MID_SKYLINE_BASE, rng.randint(-6, 7))
        hi = shade(base_col, 15)
        sh = shade(base_col, -11)
        dk = shade(base_col, -20)

        # Brick chimney pot forest behind/above roofline
        if idx in chimney_indices:
            stacks = rng.randint(1, 2)
            for s in range(stacks):
                sw = rng.randint(7, 10)
                sx = x + 3 + s * (bw - sw - 6)
                stack_h = rng.randint(10, 15)
                sy = max(4, top - stack_h - (4 if idx in mansard_indices else 0))
                _wrap_rect(c, sx, sy, sw, top - sy + 4, sh)
                _wrap_hline(c, sx - 1, sy, sw + 2, hi)
                # Row of slender terracotta-slate chimney pots silhouetted against the sky!
                for px in range(sx + 1, sx + sw - 1, 2):
                    pot_h = rng.randint(3, 5)
                    _wrap_vline(c, px, max(1, sy - pot_h), pot_h, dk)
                    c.set(px % w, max(0, sy - pot_h), hi)

        # Main building façade
        _wrap_rect(c, x, top, bw, bh, base_col)
        _wrap_vline(c, x, top, bh, hi)
        _wrap_vline(c, x + bw - 1, top, bh, sh)

        # Subtle cornice band & string courses
        _wrap_hline(c, x, top, bw, hi)
        _wrap_hline(c, x, top + 2, bw, dk)

        # Roof style: Victorian triangular/stepped gable vs slate Mansard roof with dormers
        if idx in gable_indices:
            gh = rng.randint(11, 16)
            mid = x + bw // 2
            _wrap_poly(c, [(x, top), (mid, top - gh), (x + bw, top)], shade(base_col, -4))
            _wrap_line(c, x, top, mid, top - gh, hi)
            _wrap_line(c, mid, top - gh, x + bw, top, dk)
            # Little gable finial & attic roundel window
            _wrap_vline(c, mid, max(0, top - gh - 3), 3, hi)
            _wrap_circle(c, mid, top - gh // 2 + 1, 2.0, with_alpha(P.GLASS_LIT_WARM, window_alpha // 2))
            _wrap_ring(c, mid, top - gh // 2 + 1, 2.6, 1.8, dk)
        elif idx in mansard_indices:
            mh = 9
            inset = 4
            _wrap_poly(c, [(x, top), (x + inset, top - mh), (x + bw - inset, top - mh), (x + bw, top)],
                       shade(base_col, -9))
            _wrap_hline(c, x + inset, top - mh, bw - inset * 2, hi)
            # Slate dormer windows popping out of mansard slope
            for dx in range(x + inset + 3, x + bw - inset - 5, 8):
                _wrap_rect(c, dx, top - mh + 2, 4, 6, dk)
                _wrap_rect(c, dx + 1, top - mh + 3, 2, 4, with_alpha(P.GLASS_LIT_WARM, window_alpha // 2))
                _wrap_hline(c, dx - 1, top - mh + 1, 6, hi)
        else:
            # Classic London parapet roof with subtle stone coping & small vent stack
            _wrap_rect(c, x, top - 3, bw, 3, shade(base_col, -3))
            _wrap_hline(c, x, top - 3, bw, hi)

        # Tall vertical Georgian/Victorian sash windows with central meeting rail!
        win_col = with_alpha(P.GLASS_DARK, 210)
        lit_col = with_alpha(P.GLASS_LIT_WARM, window_alpha)
        pad = 4
        win_w = 4
        win_h = 7
        for wy in range(top + 7, h - 18, 12):
            for wx in range(x + pad, x + bw - pad - win_w + 1, 8):
                is_lit = (hash2d(wx, wy, seed + idx) % 6 == 0)
                _wrap_rect(c, wx, wy, win_w, win_h, lit_col if is_lit else win_col)
                # Stone window sill & lintel
                _wrap_hline(c, wx - 1, wy - 1, win_w + 2, hi)
                _wrap_hline(c, wx - 1, wy + win_h, win_w + 2, shade(base_col, 8))
                # Classic horizontal sash meeting bar
                _wrap_hline(c, wx, wy + 3, win_w, dk)

        x += bw

    _fade_skyline_bottom(c, MID_SKYLINE_BASE, fade_h=18)
    return c


def make_midground1() -> Canvas:
    return _make_midground_london(
        seed=1859,
        gable_indices={1, 4, 8, 12, 15},
        mansard_indices={2, 6, 10, 14},
        chimney_indices={0, 1, 3, 5, 7, 9, 11, 13},
        window_alpha=125,
    )


def make_midground2() -> Canvas:
    return _make_midground_london(
        seed=1902,
        gable_indices={0, 5, 9, 13},
        mansard_indices={1, 4, 8, 11, 15},
        chimney_indices={2, 3, 6, 7, 10, 12, 14},
        window_alpha=105,
    )


# =============================================================================
# 6. BOMB (40x80 RGBA, 1x2 vertical grid of 40x40)
#    Top frame: Falling giant brass clock-tower gear & swinging pendulum!
#    Bottom frame: Embedded cracked gear half-buried in rooftop with sparks & soot
# =============================================================================

def _draw_brass_gear(c: Canvas, cx: float, cy: float, r_outer: float, r_inner: float,
                     teeth: int, rot: float, cracked: bool = False) -> None:
    # Draw toothed brass cogwheel ring
    for i in range(teeth):
        ang = rot + (i / teeth) * math.pi * 2.0
        if cracked and i in (3, 4, 11):
            continue  # Broken teeth missing on impact!
        tx = cx + math.cos(ang) * r_outer
        ty = cy + math.sin(ang) * r_outer
        c.capsule(cx + math.cos(ang) * (r_inner - 1.5), cy + math.sin(ang) * (r_inner - 1.5),
                  tx, ty, 1.9, LDN.BRASS_DK)
        c.capsule(cx + math.cos(ang) * (r_inner - 1.0), cy + math.sin(ang) * (r_inner - 1.0),
                  tx, ty, 1.2, LDN.BRASS_HI if math.sin(ang) < 0 else LDN.BRASS)

    # Outer rim outline & bright brass face
    c.circle(cx, cy, r_inner + 0.9, LDN.BRASS_DK)
    c.circle(cx, cy, r_inner, LDN.BRASS)
    c.circle(cx, cy, r_inner - 1.2, LDN.BRASS_HI)
    c.circle(cx, cy, r_inner - 2.6, LDN.BRASS_SH)
    # Recessed dark interior void
    c.circle(cx, cy, r_inner - 3.6, LDN.IRON_DK)

    # 6 radiating ornate spokes
    for i in range(6):
        ang = rot + (i / 6.0) * math.pi * 2.0
        sx = cx + math.cos(ang) * (r_inner - 3.2)
        sy = cy + math.sin(ang) * (r_inner - 3.2)
        c.capsule(cx, cy, sx, sy, 1.25, LDN.BRASS_DK)
        c.line(cx, cy, sx, sy, LDN.BRASS_HI if math.sin(ang) < 0 else LDN.BRASS)

    # Central axle hub
    c.circle(cx, cy, 3.0, LDN.BRASS_DK)
    c.circle(cx, cy, 2.0, LDN.BRASS_HI)
    c.set(int(round(cx)), int(round(cy)), LDN.IRON_DK)


def make_bomb() -> Canvas:
    c = Canvas(40, 80)

    # --- Top frame (y=0..39): Falling giant brass gear + trailing pendulum ---
    oy = 0
    # Crisp vertical wind-streak lines above plummeting gear
    c.vline(8, oy + 1, 8, with_alpha(P.WHITE, 190))
    c.vline(19, oy + 0, 5, with_alpha(P.WHITE, 175))
    c.vline(31, oy + 2, 7, with_alpha(P.BRIGHT, 165))
    # Trailing brass pendulum rod & teardrop weight whipping behind
    c.line(20, oy + 21, 14, oy + 6, LDN.BRASS_DK)
    c.line(21, oy + 21, 15, oy + 6, LDN.BRASS_HI)
    c.circle(14, oy + 7, 3.8, LDN.BRASS_DK)
    c.circle(14, oy + 7, 2.6, LDN.BRASS_HI)
    # Main plummeting giant brass clock-tower cogwheel
    _draw_brass_gear(c, 20.5, oy + 24.0, r_outer=12.8, r_inner=9.8, teeth=12, rot=0.22, cracked=False)

    # --- Bottom frame (y=40..79): Embedded cracked brass gear + impact dust ---
    oy = 40
    # Bent pendulum rod jutting up diagonally out of wreckage
    c.line(18, oy + 28, 30, oy + 10, LDN.BRASS_DK)
    c.line(19, oy + 28, 31, oy + 10, LDN.BRASS)
    c.circle(31, oy + 10, 3.8, LDN.BRASS_DK)
    c.circle(31, oy + 10, 2.6, LDN.BRASS_HI)
    c.set(30, oy + 9, P.WHITE)
    # Half-buried cracked brass gear embedded into rooftop
    _draw_brass_gear(c, 19.5, oy + 31.0, r_outer=12.5, r_inner=9.6, teeth=12, rot=0.55, cracked=True)
    # Mask bottom wedge into soot/crater cloud so it sits firmly embedded
    c.clear_rect(0, oy + 37, 40, 3)
    c.dither_circle(13, oy + 35, 8.5, with_alpha(P.DEEP, 195), 0.90)
    c.dither_circle(26, oy + 36, 8.0, with_alpha(P.MID_DARK, 180), 0.85)
    c.dither_circle(20, oy + 33, 5.5, with_alpha(P.LIGHT, 130), 0.72)
    # Flying sparks & broken brass tooth shard!
    c.set(8, oy + 22, P.EMBER)
    c.set(10, oy + 19, P.WARN)
    c.set(31, oy + 25, P.EMBER)
    c.set(34, oy + 22, P.WHITE)
    c.rect(7, oy + 33, 2, 2, LDN.BRASS_HI)
    c.rect(31, oy + 34, 2, 2, LDN.BRASS)

    return c


# =============================================================================
# 7. DARK TOWER (128x128 RGBA)
#    Tall Gothic clock tower close-up silhouette (Big Ben / Elizabeth Tower)
#    in muted skyline grey matching Assets/images/dark_tower-filled.png luminance.
# =============================================================================

def make_dark_tower() -> Canvas:
    c = Canvas(128, 128)

    # Low stepped Palace of Westminster Gothic wings flanking tower base
    # (architectural buttressed roofline instead of diagonal rocket fins!)
    c.rect(14, 100, 28, 28, P.DEEP)
    c.rect(86, 100, 28, 28, P.DEEP)
    c.hline(14, 100, 28, P.MID_LIGHT)
    c.hline(86, 100, 28, P.MID_LIGHT)
    c.vline(14, 100, 28, P.MID_DARK)
    c.vline(113, 100, 28, P.VOID)
    # Pitched Westminster hall roof ridges & Gothic crenellated pinnacles
    c.polygon([(14, 100), (27, 92), (42, 100)], P.SHADOW)
    c.polygon([(86, 100), (101, 92), (114, 100)], P.SHADOW)
    c.line(14, 100, 27, 92, P.MID_LIGHT)
    c.line(101, 92, 114, 100, P.VOID)
    for px in (15, 27, 37, 89, 100, 111):
        c.rect(px, 95, 2, 5, P.DARK)
        c.set(px, 94, P.MID_LIGHT)
    # Wing Gothic lancet windows
    for y in (106, 116):
        for wx in (20, 28, 35, 92, 99, 106):
            roll = hash2d(wx, y, 1859) % 5
            col = P.GLASS_LIT_WARM if roll == 0 else P.GLASS_DARK
            c.rect(wx, y, 3, 6, col)
            c.set(wx + 1, y - 1, col)

    # Tall slender Gothic main shaft (authentic Elizabeth Tower proportions!)
    c.rect(42, 50, 44, 78, P.DEEP)
    c.vline(42, 50, 78, P.MID_DARK)
    c.vline(85, 50, 78, P.VOID)
    # Vertical Gothic limestone pilaster ribs
    for rx in (49, 59, 69, 78):
        c.vline(rx, 50, 78, P.SHADOW)

    # Flared ornate clock stage overhanging shaft
    c.rect(38, 31, 52, 20, P.SHADOW)
    c.hline(38, 31, 52, P.MID_LIGHT)
    c.hline(38, 50, 52, P.VOID)
    c.vline(38, 31, 20, P.MID_DARK)
    c.vline(89, 31, 20, P.VOID)
    # Pointed Gothic corner pinnacles framing clock stage
    for px in (38, 86):
        c.rect(px, 23, 4, 8, P.DARK)
        c.polygon([(px, 23), (px + 2, 14), (px + 4, 23)], P.MID_DARK)
        c.set(px + 2, 14, P.LIGHT)

    # Narrow ornate belfry lantern stage + steeply pitched Gothic spire
    c.rect(46, 20, 36, 11, P.DARK)
    c.hline(46, 20, 36, P.MID_LIGHT)
    for bx in (51, 58, 65, 72):
        c.rect(bx, 22, 3, 7, P.VOID)  # slender Gothic belfry louvres
    c.polygon([(47, 20), (64, 4), (81, 20)], P.MID_DARK)
    c.line(47, 20, 64, 4, P.LIGHT)
    c.line(64, 4, 81, 20, P.VOID)
    # Subtle dormer vents on steeply sloped slate roof + slender spire needle
    c.rect(55, 13, 2, 3, P.VOID)
    c.rect(71, 13, 2, 3, P.VOID)
    c.vline(64, 0, 5, P.MID_LIGHT)
    c.circle(64, 2.0, 1.6, P.BEACON)

    # Iconic giant circular Gothic clock face (muted warm cream-grey glow)
    c.rect(51, 33, 26, 16, P.VOID)
    c.circle(64, 41, 9.6, P.MID_LIGHT)
    c.circle(64, 41, 8.0, P.PALE)
    c.circle(64, 41, 6.7, P.BRIGHT)
    # Tiny Roman hour tick marks around dial rim
    for i in range(12):
        ang = (i / 12.0) * math.pi * 2.0
        tx = int(round(64 + math.cos(ang) * 5.9))
        ty = int(round(41 + math.sin(ang) * 5.9))
        c.set(tx, ty, P.DARK)
    # Crisp dark clock hands (~9:55 PM / late London rush!)
    c.line(64, 41, 59, 40, P.VOID)
    c.line(64, 41, 62, 34, P.VOID)
    c.set(64, 41, P.DARK)

    # Gothic lancet window rows descending shaft (sparse subtle warm glow)
    for y in range(57, 124, 9):
        for wx in (45, 53, 62, 71, 79):
            roll = hash2d(wx, y, 1859) % 8
            col = P.GLASS_LIT_WARM if roll == 0 else (P.MID if roll == 1 else P.GLASS_DARK)
            c.rect(wx, y, 3, 5, col)
            c.set(wx + 1, y - 1, col)  # pointed Gothic arch top!
    # Ornamental gallery band halfway down
    c.hline(42, 76, 44, P.MID_LIGHT)
    c.hline(42, 78, 44, P.VOID)
    for gx in range(44, 84, 4):
        c.set(gx, 77, P.MID)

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
        default=Path("Assets/images/city/london"),
        help="Output directory for London city PNG assets",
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
