#!/usr/bin/env python3
"""Deterministic generator for Verge's Wave 4A Shanghai (上海) original pixel-art pack.

Generates 15 Shanghai-themed PNGs into Assets/images/city/shanghai/ matching exact
dimensions, RGBA mode, frame semantics, seamless horizontal tiling, and skyline
luminance ranges of Assets/images/. Reuses Canvas, P, IK helpers, and shading
primitives from scripts/generate_art.py so Shanghai looks completely native to Verge.

Usage:
    python3 scripts/generate_city_shanghai.py
    python3 scripts/generate_city_shanghai.py --out Assets/images/city/shanghai --preview /tmp/verge-shanghai-preview
"""

from __future__ import annotations

import argparse
import math
import random
import sys
from pathlib import Path
from typing import Callable, Iterable, Tuple

from PIL import Image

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
# Shanghai Palette Accents (foreground sprites & props; skylines stay neutral
# cool-slate so all Theme.swift palettes tint seamlessly).
# =============================================================================
class SH:
    # Polished commuter: camel/beige trench coat, black tote, silk scarf, loafers
    TRENCH = (206, 182, 146, 255)
    TRENCH_HI = (232, 214, 184, 255)
    TRENCH_SH = (158, 134, 102, 255)
    TRENCH_DK = (112, 92, 68, 255)
    BUTTON = (62, 46, 34, 255)

    SLACKS = (38, 42, 52, 255)
    SLACKS_BACK = (25, 28, 36, 255)
    SLACKS_HI = (72, 80, 96, 255)

    TOTE = (26, 28, 34, 255)
    TOTE_MID = (48, 52, 62, 255)
    TOTE_HI = (84, 90, 104, 255)
    GOLD = (218, 184, 98, 255)
    GOLD_HI = (246, 224, 144, 255)

    # Silk scarf / loose tie (deep crimson-burgundy & soft blush highlight)
    SCARF = (176, 46, 68, 255)
    SCARF_HI = (224, 92, 114, 255)
    SCARF_DK = (116, 26, 44, 255)

    LOAFER = (42, 28, 24, 255)
    LOAFER_HI = (108, 78, 66, 255)
    LOAFER_BACK = (24, 18, 16, 255)

    HAIR = (30, 26, 30, 255)
    HAIR_HI = (68, 60, 68, 255)

    # Iced americano cup
    CUP_CLEAR = (214, 232, 242, 230)
    CUP_HI = (244, 250, 255, 245)
    COFFEE = (86, 48, 28, 255)
    COFFEE_LT = (138, 86, 50, 255)
    COFFEE_DK = (48, 26, 16, 255)
    STRAW = (42, 126, 92, 255)

    # Vintage Shanghai green street mailbox (老上海绿色邮筒)
    MAIL_GRN = (38, 118, 74, 255)
    MAIL_HI = (78, 162, 108, 255)
    MAIL_SH = (24, 78, 48, 255)
    MAIL_DK = (16, 52, 32, 255)
    MAIL_CREAM = (232, 222, 192, 255)

    # Café patio bistro set
    MARBLE = (234, 232, 226, 255)
    MARBLE_SH = (188, 190, 196, 255)
    IRON = (44, 48, 56, 255)
    IRON_HI = (92, 98, 112, 255)
    RATTAN = (176, 132, 82, 255)
    RATTAN_HI = (216, 174, 118, 255)
    RATTAN_DK = (118, 82, 46, 255)

    # Folded e-scooter & shopping bags
    SCOOT = (52, 58, 68, 255)
    SCOOT_HI = (118, 128, 144, 255)
    SCOOT_DK = (28, 32, 38, 255)
    BAG_CREAM = (234, 222, 198, 255)
    BAG_CREAM_SH = (188, 174, 148, 255)
    BAG_RED = (178, 48, 58, 255)
    BAG_RED_HI = (224, 88, 96, 255)
    BAG_RED_DK = (118, 26, 34, 255)
    BAG_TEAL = (58, 148, 146, 255)
    BAG_TEAL_HI = (114, 198, 194, 255)
    BAG_TEAL_DK = (34, 96, 96, 255)

    # Red/green street bollard & coffee stand
    BOLL_RED = (206, 52, 52, 255)
    BOLL_RED_HI = (242, 102, 96, 255)
    BOLL_RED_DK = (132, 26, 28, 255)
    BOLL_GRN = (42, 162, 96, 255)
    BOLL_GRN_HI = (104, 214, 146, 255)
    BOLL_GRN_DK = (24, 102, 58, 255)
    AWNING_SAGE = (76, 128, 106, 255)
    AWNING_SAGE_DK = (48, 86, 70, 255)
    WOOD = (146, 102, 68, 255)
    WOOD_HI = (186, 142, 102, 255)
    WOOD_DK = (96, 64, 42, 255)

    # Bund ferry ticket & White Magnolia (白玉兰)
    TICKET_BG = (244, 232, 198, 255)
    TICKET_EDGE = (182, 146, 86, 255)
    TICKET_TEAL = (44, 134, 142, 255)
    TICKET_TEAL_HI = (98, 186, 192, 255)
    MAG_WHITE = (248, 248, 242, 255)
    MAG_CREAM = (224, 222, 208, 255)
    MAG_SH = (184, 192, 188, 255)
    MAG_JADE = (74, 152, 106, 255)

    # Lujiazui Neon Cyan / Magenta (flight gear, bomb panel, sky banner)
    NEON_CYAN = (76, 232, 246, 255)
    NEON_CYAN_HI = (196, 250, 255, 255)
    NEON_CYAN_DK = (34, 134, 162, 255)
    NEON_MAG = (242, 86, 192, 255)
    NEON_MAG_HI = (255, 182, 234, 255)
    NEON_MAG_DK = (138, 38, 114, 255)
    NEON_AMB = (250, 192, 76, 255)
    NEON_AMB_DK = (146, 98, 32, 255)
    GLASS_TINT = (164, 218, 238, 180)
    GLASS_TINT_HI = (222, 246, 255, 215)
    GLASS_DARK = (32, 42, 58, 255)
    FRAME = (46, 54, 70, 255)
    FRAME_HI = (118, 134, 156, 255)


# =============================================================================
# Wrap-safe drawing helpers for horizontally seamless 480px skyline tiles
# =============================================================================
def _wrap_set(c: Canvas, x: int, y: int, col: RGBA) -> None:
    if 0 <= y < c.height:
        c.set(x % c.width, y, col)


def _wrap_rect(c: Canvas, x: int, y: int, w: int, h: int, col: RGBA) -> None:
    cw = c.width
    for yy in range(max(0, y), min(c.height, y + h)):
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
        yy = y + i
        if 0 <= yy < c.height:
            c.set(wx, yy, col)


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


def _wrap_circle(c: Canvas, cx: float, cy: float, r: float, col: RGBA) -> None:
    cw = c.width
    min_x = int(math.floor(cx - r - 1))
    max_x = int(math.ceil(cx + r + 1))
    min_y = max(0, int(math.floor(cy - r - 1)))
    max_y = min(c.height - 1, int(math.ceil(cy + r + 1)))
    r2 = r * r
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


def _wrap_dither_crown(c: Canvas, cx: float, cy: float, rx: float, ry: float, col: RGBA, seed: int) -> None:
    """Organic wutong plane-tree canopy cluster with subtle pixel edge texture."""
    cw = c.width
    min_x = int(math.floor(cx - rx - 1))
    max_x = int(math.ceil(cx + rx + 1))
    min_y = max(0, int(math.floor(cy - ry - 1)))
    max_y = min(c.height - 1, int(math.ceil(cy + ry + 1)))
    for y in range(min_y, max_y + 1):
        ny = ((y + 0.5) - cy) / max(0.1, ry)
        for x in range(min_x, max_x + 1):
            nx = ((x + 0.5) - cx) / max(0.1, rx)
            d = nx * nx + ny * ny
            jitter = ((hash2d(x, y, seed) % 100) / 100.0 - 0.5) * 0.24
            if d + jitter <= 0.96:
                c.set(x % cw, y, col)


# =============================================================================
# 1. SHANGHAI POLISHED COMMUTER (1140x30 RGBA, 38 frames of 30x30 x 5 stages)
#    0: Beige/camel trench coat + black tote bag + iced americano + loafers
#    1: Tote bag & iced americano gone
#    2: Loafers gone (barefoot!)
#    3: Trench coat off, crisp white shirt + loose silk scarf/tie
#    4: White tank top + barefoot + flying sweat
#    Indices: 0..15 run, 16..19 jump, 20..26 fall, 27..37 stumble (28 = slide)
# =============================================================================

def _draw_shanghai_runner_frame(c: Canvas, ox: int, frame: int, stage: int) -> None:
    has_props = (stage == 0)
    has_loafers = (stage <= 1)
    has_coat = (stage <= 2)
    has_shirt = (stage <= 3)

    thigh_l = 6.5
    shin_l = 6.5
    upper_arm_l = 4.6
    forearm_l = 4.5

    def draw_leg_ik(hx: float, hy: float, fx: float, fy: float,
                    is_front: bool, toe_pitch: float = 0.0) -> None:
        kx, ky, afx, afy = _solve_ik(hx, hy, fx, fy, thigh_l, shin_l, bend_dir=-1.0)
        pants = SH.SLACKS if is_front else SH.SLACKS_BACK
        c.capsule(ox + hx, hy, ox + kx, ky, 1.5, pants)
        c.capsule(ox + kx, ky, ox + afx, min(28.0, afy), 1.2, pants)
        if is_front:
            c.line(ox + hx + 0.85, hy, ox + kx + 0.85, ky, SH.SLACKS_HI)
        fy_cl = min(28.5, afy)
        if has_loafers:
            sc = SH.LOAFER if is_front else SH.LOAFER_BACK
            tx = afx + 2.6
            ty = max(22.0, min(28.5, fy_cl + toe_pitch))
            c.capsule(ox + afx - 0.5, fy_cl, ox + tx, ty, 0.9, sc)
            if is_front:
                c.set(ox + int(round(afx + 1.1)), min(28, int(round(fy_cl - 0.4))), SH.GOLD)  # loafer bit
                c.set(ox + int(round(tx - 0.3)), min(28, int(round(ty - 0.2))), SH.LOAFER_HI)
        else:
            # Barefoot! Warm skin ankle, foot & toe highlight.
            skin_c = P.SKIN if is_front else P.SKIN_SHADE
            c.capsule(ox + afx - 0.3, fy_cl, ox + afx + 2.2,
                      min(28.5, fy_cl + toe_pitch * 0.6), 0.85, skin_c)
            c.set(ox + int(round(afx)), min(27, int(round(fy_cl - 1.0))), skin_c)
            if is_front:
                c.set(ox + int(round(afx + 2.1)), min(28, int(round(fy_cl))), P.SKIN_HI)

    def draw_tote_bag(grip_x: float, grip_y: float) -> None:
        # Structured black leather Shanghai tote with double straps & gold clasp.
        bx = max(ox + 1, min(ox + 22, int(round(ox + grip_x - 3.0))))
        by = max(4, min(22, int(round(grip_y + 1.6))))
        # Tote straps reaching hand
        c.vline(bx + 1, max(2, by - 2), 3, SH.TOTE)
        c.vline(bx + 4, max(2, by - 2), 3, SH.TOTE)
        # Body
        c.rect(bx, by, 6, 7, SH.TOTE)
        c.rect(bx + 1, by + 1, 4, 5, SH.TOTE_MID)
        c.vline(bx + 1, by + 1, 5, SH.TOTE_HI)
        c.hline(bx + 1, by + 1, 4, SH.TOTE_HI)
        c.set(bx + 3, by + 2, SH.GOLD_HI)  # subtle gold badge clasp

    def draw_iced_coffee(grip_x: float, grip_y: float) -> None:
        # Compact iced americano held in hand (clear cup, espresso, lid, green straw).
        cx = max(ox + 1, min(ox + 26, int(round(ox + grip_x - 0.5))))
        cy = max(2, min(23, int(round(grip_y - 2.6))))
        c.set(cx + 1, cy - 1, SH.STRAW)
        c.hline(cx, cy, 3, SH.CUP_HI)      # flat lid
        c.rect(cx, cy + 1, 3, 2, SH.CUP_CLEAR)
        c.set(cx + 1, cy + 1, SH.CUP_HI)   # ice cube glint
        c.rect(cx, cy + 3, 3, 1, SH.COFFEE)
        c.set(cx, cy + 3, SH.COFFEE_LT)

    def draw_arm_ik(sx: float, sy: float, hx: float, hy: float, is_front: bool,
                    carry_tote: bool = False, carry_coffee: bool = False) -> None:
        ex, ey, ahx, ahy = _solve_ik(sx, sy, hx, hy, upper_arm_l, forearm_l, bend_dir=1.0)
        if has_coat:
            sleeve = SH.TRENCH if is_front else SH.TRENCH_SH
            cuff = SH.TRENCH_HI if is_front else SH.TRENCH_DK
        elif has_shirt:
            sleeve = P.SHIRT if is_front else P.SHIRT_SHADE
            cuff = P.SHIRT_SHADE
        else:
            sleeve = P.SKIN if is_front else P.SKIN_SHADE
            cuff = None

        c.capsule(ox + sx, sy, ox + ex, ey, 1.2, sleeve)
        c.capsule(ox + ex, ey, ox + ahx, ahy, 1.0, sleeve)
        if is_front and has_coat:
            c.line(ox + sx + 0.6, sy, ox + ex + 0.6, ey, SH.TRENCH_HI)
        if cuff is not None:
            c.set(ox + int(round(ahx * 0.78 + ex * 0.22)),
                  int(round(ahy * 0.78 + ey * 0.22)), cuff)
        c.circle(ox + ahx, ahy, 0.85, P.SKIN if is_front else P.SKIN_SHADE)

        if carry_tote:
            draw_tote_bag(ahx, ahy)
        if carry_coffee:
            draw_iced_coffee(ahx, ahy)

    def draw_coat_tail(hx: float, hy: float, sx: float, sy: float, wave: float, lift: float) -> None:
        if not has_coat:
            return
        drape = min(2.6, max(0.0, lift * 0.48))
        hem_y = min(26.8, hy + 7.2 - drape * 0.55)
        back_x = hx - 4.8 - drape * 0.9 + math.sin(wave) * 0.8
        front_x = hx + 1.3
        c.polygon([
            (ox + hx - 1.3, hy - 1.4),
            (ox + hx + 1.1, hy + 0.5),
            (ox + hx + 0.2, hem_y - 0.5),
            (ox + back_x - 0.6, hem_y),
            (ox + hx - 2.8, hy + 2.4),
        ], SH.TRENCH_SH)
        c.polygon([
            (ox + sx - 1.4, sy + 2.5),
            (ox + hx + 0.4, hy - 0.5),
            (ox + front_x, hy + 2.2),
            (ox + hx - 0.8, hem_y - 0.4),
            (ox + back_x, hem_y - 0.8),
            (ox + hx - 2.5, hy + 2.0),
        ], SH.TRENCH)
        c.line(ox + hx - 1.4, hy + 0.2, ox + back_x, hem_y - 0.8, SH.TRENCH_HI)
        c.hline(ox + int(round(back_x)), int(round(hem_y - 0.6)),
                max(2, int(round(hx - 0.6 - back_x))), SH.TRENCH_DK)

    def draw_loose_scarf(sx: float, sy: float, wave: float, lift: float) -> None:
        """Flowing crimson silk scarf/tie fluttering behind neck (prominent at stage 3)."""
        if has_coat:
            # Tucked neat silk scarf peak under trench collar.
            c.line(ox + sx + 1.9, sy - 0.2, ox + sx + 1.4, sy + 2.4, SH.SCARF)
            c.set(ox + int(round(sx + 2.0)), int(round(sy + 0.4)), SH.SCARF_HI)
            return
        if not has_shirt:
            return
        # Stage 3: loose silk scarf streaming energetically behind collar!
        tail_len = 5.4 + lift * 0.45
        mid_x = sx - 2.8
        mid_y = sy + 0.2 + math.sin(wave) * 0.9 - lift * 0.25
        end_x = sx - tail_len
        end_y = sy + 1.3 + math.sin(wave + 1.1) * 1.4 - lift * 0.35
        c.capsule(ox + sx + 1.0, sy + 0.1, ox + mid_x, mid_y, 0.75, SH.SCARF)
        c.capsule(ox + mid_x, mid_y, ox + end_x, end_y, 0.65, SH.SCARF_HI)
        c.line(ox + sx + 1.6, sy + 0.2, ox + sx + 1.2, sy + 3.2, SH.SCARF)
        c.set(ox + int(round(sx + 1.5)), int(round(sy + 1.0)), SH.SCARF_HI)
        c.set(ox + int(round(end_x)), int(round(end_y)), SH.SCARF_DK)

    def draw_torso(hx: float, hy: float, sx: float, sy: float, coat_wave: float, coat_lift: float) -> None:
        dx, dy = sx - hx, sy - hy
        nx, ny = -dy, dx
        ln = max(1e-4, math.hypot(nx, ny))
        nx, ny = nx / ln, ny / ln

        if has_coat:
            body_col = SH.TRENCH
        elif has_shirt:
            body_col = P.SHIRT
        else:
            body_col = P.TANK

        poly = [
            (ox + sx + nx * 2.2, sy + ny * 2.2),
            (ox + sx - nx * 2.0, sy - ny * 2.0),
            (ox + hx - nx * 1.8, hy - ny * 1.8),
            (ox + hx + nx * 2.3, hy + ny * 2.3),  # tailored sleek commuter silhouette
        ]
        c.polygon(poly, body_col)
        mid_x = (hx * 0.65 + sx * 0.35) + 1.3
        mid_y = (hy * 0.65 + sy * 0.35)
        c.circle(ox + mid_x, mid_y, 1.75, body_col)

        if has_coat:
            # Double-breasted camel trench lapel, dark horn buttons, tied waist belt.
            c.line(ox + sx + 1.8, sy - 0.5, ox + sx + 1.4, sy + 2.5, P.SHIRT)
            c.line(ox + sx - 1.5, sy, ox + hx - 1.6, hy + 0.2, SH.TRENCH_HI)
            c.hline(ox + int(round(sx - 1.4)), int(round(sy - 0.7)), 4, SH.TRENCH_HI)
            # Double-breasted buttons
            by0 = int(round(sy + 1.6))
            c.set(ox + int(round(sx + 0.4)), by0, SH.BUTTON)
            c.set(ox + int(round(sx + 0.2)), by0 + 2, SH.BUTTON)
            # Tied belt
            belt_x = int(round(hx * 0.78 + sx * 0.22 - 1.8))
            belt_y = int(round(hy * 0.78 + sy * 0.22))
            c.hline(ox + belt_x, belt_y, 5, SH.TRENCH_DK)
            c.set(ox + belt_x + 3, belt_y, SH.GOLD)
            draw_loose_scarf(sx, sy, coat_wave, coat_lift)
        elif has_shirt:
            # Crisp white tailored shirt with slight trailing hem & waist belt.
            c.line(ox + sx - 1.1, sy, ox + hx - 1.1, hy, P.SHIRT_SHADE)
            c.hline(ox + int(round(hx - 1.7)), int(round(hy + 1.0)), 5, P.BELT)
            c.set(ox + int(round(hx + 2.0)), int(round(hy + 1.0)), SH.GOLD)
            flap = math.sin(coat_wave) * 0.7
            c.line(ox + hx - 1.5, hy + 0.5, ox + hx - 3.6, hy + 1.3 + flap, P.SHIRT)
            draw_loose_scarf(sx, sy, coat_wave, coat_lift)
        else:
            # White ribbed tank top + bare shoulders + dark belt.
            c.line(ox + sx + 0.9, sy, ox + hx + 1.3, hy, P.TANK_RIB)
            c.line(ox + sx - 0.7, sy + 0.4, ox + hx - 0.5, hy, P.TANK_RIB)
            c.circle(ox + sx + 0.2, sy + 0.6, 1.3, P.SKIN)
            c.hline(ox + int(round(hx - 1.7)), int(round(hy + 1.0)), 5, P.BELT)
            c.set(ox + int(round(hx + 2.1)), int(round(hy + 1.0)), SH.GOLD)

    def draw_head(hx: float, hy: float, panicked: bool = False) -> None:
        # Warm skin oval with sleek modern Shanghai commuter hair & crisp highlights.
        c.circle(ox + hx, hy, 2.65, P.SKIN)
        c.set(ox + int(round(hx + 2.2)), int(round(hy + 0.2)), P.SKIN_HI)
        c.set(ox + int(round(hx + 1.0)), int(round(hy + 2.0)), P.SKIN_SHADE)
        # Sleek swept hair crown
        c.capsule(ox + hx - 2.3, hy - 1.1, ox + hx + 1.6, hy - 2.1, 1.15, SH.HAIR)
        c.capsule(ox + hx - 2.5, hy - 0.2, ox + hx - 1.4, hy + 0.8, 0.9, SH.HAIR)
        c.line(ox + hx - 0.6, hy - 2.6, ox + hx + 1.4, hy - 2.3, SH.HAIR_HI)
        if stage >= 3:
            # Wind-swept disheveled hair locks!
            c.line(ox + hx - 2.6, hy - 1.3, ox + hx - 4.4, hy - 2.3, SH.HAIR)
            c.line(ox + hx - 2.4, hy - 0.3, ox + hx - 4.0, hy - 0.6, SH.HAIR)
        # Sharp dark eye & subtle brow
        c.set(ox + int(round(hx + 1.3)), int(round(hy - 0.4)), P.VOID)
        c.set(ox + int(round(hx + 1.2)), int(round(hy - 1.1)), SH.HAIR)
        if panicked or stage >= 2:
            c.set(ox + int(round(hx + 1.7)), int(round(hy + 1.1)), P.VOID)
        # Flying sweat droplets! (Subtle at stage 2-3, energetic spray at stage 4)
        if stage == 4:
            phase = frame % 3
            c.set(ox + int(round(hx - 3.6 - phase * 0.6)), int(round(hy - 2.4)), P.SWEAT)
            c.set(ox + int(round(hx - 4.6)), int(round(hy - 0.6 + phase * 0.5)), P.SWEAT)
            c.set(ox + int(round(hx - 2.2)), int(round(hy - 3.6)), P.WHITE)
        elif stage >= 2 and (frame % 4 in (0, 1)):
            c.set(ox + int(round(hx - 3.5)), int(round(hy - 2.1)), P.SWEAT)

    # ---- Slide crouch (frame 28) ----
    if frame == 28:
        hip_x, hip_y = 11.4, 24.0
        sh_x, sh_y = 8.8, 19.2
        draw_coat_tail(hip_x, hip_y, sh_x, sh_y, wave=0.4, lift=2.6)
        draw_arm_ik(sh_x, sh_y + 0.4, 4.2, 27.2, is_front=False)
        draw_leg_ik(hip_x, hip_y, 11.8, 28.3, is_front=False)
        draw_torso(hip_x, hip_y, sh_x, sh_y, coat_wave=0.4, coat_lift=2.6)
        draw_leg_ik(hip_x + 0.6, hip_y + 0.2, 22.8, 28.1, is_front=True, toe_pitch=-0.6)
        draw_arm_ik(sh_x + 0.8, sh_y + 0.4, 15.8, 20.6, is_front=True, carry_tote=has_props)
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
        c.circle(ox + sh_x + 0.4, sh_y - 1.2, 1.25, P.SKIN)

        ffx_o, ffy_o = _lerp_loop(_RUN_FOOT_OFFSETS, u)
        bfx_o, bfy_o = _lerp_loop(_RUN_FOOT_OFFSETS, u + 0.5)
        f_toe = -1.2 if ffx_o < -3.0 else (0.5 if ffx_o > 4.0 else 0.0)
        b_toe = -1.2 if bfx_o < -3.0 else (0.5 if bfx_o > 4.0 else 0.0)

        fhx_o, fhy_o = _lerp_loop(_RUN_HAND_OFFSETS, u + 0.5)
        bhx_o, bhy_o = _lerp_loop(_RUN_HAND_OFFSETS, u)
        if has_props:
            # Tote hangs lower on front arm; iced americano held steady forward on back/lead arm.
            fhx_o = fhx_o * 0.45 - 0.6
            fhy_o = 6.2 + abs(math.sin(phase_rad)) * 0.7
            bhx_o = 5.4 + math.sin(phase_rad) * 0.8
            bhy_o = 1.6 + math.cos(phase_rad) * 0.5

        draw_coat_tail(hip_x, hip_y, sh_x, sh_y, wave=phase_rad * 1.5,
                       lift=1.6 + abs(math.sin(phase_rad)) * 1.2)
        draw_arm_ik(sh_x, sh_y + 0.4, sh_x + bhx_o, sh_y + bhy_o,
                    is_front=False, carry_coffee=has_props)
        draw_leg_ik(hip_x, hip_y, hip_x + bfx_o, hip_y + bfy_o,
                    is_front=False, toe_pitch=b_toe)
        draw_torso(hip_x, hip_y, sh_x, sh_y, coat_wave=phase_rad * 1.5, coat_lift=1.6)
        draw_leg_ik(hip_x, hip_y, hip_x + ffx_o, hip_y + ffy_o,
                    is_front=True, toe_pitch=f_toe)
        draw_arm_ik(sh_x + 0.3, sh_y + 0.5, sh_x + fhx_o, sh_y + fhy_o,
                    is_front=True, carry_tote=has_props)
        draw_head(hd_x, hd_y)
        return

    # ---- Jump launch / ascent (16..19) ----
    if frame <= 19:
        t = (frame - 16) / 3.0
        hip_x, hip_y = 14.0, 16.5 - t * 2.0
        sh_x, sh_y = hip_x + 3.4, hip_y - 6.6
        hd_x, hd_y = sh_x + 1.0, sh_y - 3.6
        draw_coat_tail(hip_x, hip_y, sh_x, sh_y, wave=0.8 + t * 1.8, lift=0.8 - t * 1.8)
        draw_arm_ik(sh_x, sh_y + 0.3, sh_x - 5.2, sh_y + 3.8, is_front=False, carry_coffee=has_props)
        draw_leg_ik(hip_x, hip_y, hip_x - 5.8, hip_y + 10.6 - t * 1.4, is_front=False, toe_pitch=1.0)
        draw_torso(hip_x, hip_y, sh_x, sh_y, coat_wave=t * 2.0, coat_lift=0.2)
        draw_leg_ik(hip_x, hip_y, hip_x + 5.8, hip_y + 7.2 - t * 1.4, is_front=True, toe_pitch=0.6)
        draw_arm_ik(sh_x + 0.3, sh_y + 0.3, sh_x + 5.8, sh_y - 2.6 - t * 1.8,
                    is_front=True, carry_tote=has_props)
        draw_head(hd_x, hd_y, panicked=True)
        return

    # ---- Airborne / Fall (20..26) ----
    if frame <= 26:
        t = (frame - 20) / 6.0
        wave = t * math.pi * 2.0
        hip_x, hip_y = 14.0, 15.8 + math.sin(wave) * 0.6
        sh_x, sh_y = hip_x + 1.8, hip_y - 6.5
        hd_x, hd_y = sh_x + 1.0, sh_y - 3.6
        draw_coat_tail(hip_x, hip_y, sh_x, sh_y, wave=wave * 1.8, lift=4.6)
        draw_arm_ik(sh_x, sh_y + 0.3, sh_x - 6.0, sh_y - 2.6 + math.sin(wave) * 1.4,
                    is_front=False, carry_coffee=has_props)
        draw_leg_ik(hip_x, hip_y, hip_x - 6.2 + math.sin(wave) * 1.2, hip_y + 9.2, is_front=False)
        draw_torso(hip_x, hip_y, sh_x, sh_y, coat_wave=wave * 1.8, coat_lift=4.6)
        draw_leg_ik(hip_x, hip_y, hip_x + 5.6 - math.sin(wave) * 1.0, hip_y + 9.6, is_front=True)
        draw_arm_ik(sh_x + 0.3, sh_y + 0.3, sh_x + 6.2, sh_y - 3.2 - math.sin(wave) * 1.2,
                    is_front=True, carry_tote=has_props)
        draw_head(hd_x, hd_y, panicked=True)
        return

    # ---- Stumble / Scramble (27, 29..37) ----
    st = (frame - 27) / 10.0
    lean = math.sin(st * math.pi) * 3.8 + 3.2
    dip = math.sin(st * math.pi) * 3.6
    hip_x, hip_y = 13.0, 17.2 + dip
    sh_x, sh_y = hip_x + lean, hip_y - 6.0
    hd_x, hd_y = sh_x + 1.2, sh_y - 3.4
    draw_coat_tail(hip_x, hip_y, sh_x, sh_y, wave=st * 7.5, lift=1.8)
    draw_arm_ik(sh_x, sh_y + 0.3, sh_x - 5.2, min(27.5, sh_y + 4.4),
                is_front=False, carry_coffee=has_props)
    draw_leg_ik(hip_x, hip_y, hip_x - 5.2 + st * 2.2, 28.4, is_front=False)
    draw_torso(hip_x, hip_y, sh_x, sh_y, coat_wave=st * 7.5, coat_lift=1.8)
    draw_leg_ik(hip_x, hip_y, hip_x + 5.8, 28.4, is_front=True)
    draw_arm_ik(sh_x + 0.3, sh_y + 0.4, sh_x + 5.4, min(27.8, sh_y + 5.4),
                is_front=True, carry_tote=has_props)
    draw_head(hd_x, hd_y, panicked=True)


def make_player_stage_shanghai(stage: int) -> Canvas:
    c = Canvas(1140, 30)
    for f in range(38):
        _draw_shanghai_runner_frame(c, f * 30, f, stage)
    return c


# =============================================================================
# 2. OBSTACLES (72x18 = 4x18x18) & OBSTACLES2 (36x18 = 2x18x18), bottom-aligned
# =============================================================================

def make_obstacles_shanghai() -> Canvas:
    c = Canvas(72, 18)

    # 0: Vintage green Shanghai street mailbox (老上海绿色邮筒)
    ox = 0
    # Heavy stone/iron pedestal base
    c.rect(ox + 4, 15, 10, 3, SH.MAIL_DK)
    c.hline(ox + 4, 15, 10, SH.MAIL_SH)
    # Cylindrical green body
    c.rect(ox + 5, 5, 8, 10, SH.MAIL_GRN)
    c.vline(ox + 6, 5, 10, SH.MAIL_HI)
    c.vline(ox + 11, 5, 10, SH.MAIL_SH)
    c.vline(ox + 12, 5, 10, SH.MAIL_DK)
    # Classic cream postal band & dark mail slot
    c.hline(ox + 5, 8, 8, SH.MAIL_CREAM)
    c.rect(ox + 6, 7, 6, 1, SH.MAIL_DK)
    c.hline(ox + 7, 7, 4, P.VOID)
    # Small postal crest dot & collection plaque
    c.rect(ox + 7, 11, 4, 2, SH.MAIL_CREAM)
    c.hline(ox + 8, 12, 2, SH.MAIL_GRN)
    # Domed cylindrical cap
    c.rect(ox + 4, 4, 10, 1, SH.MAIL_HI)
    c.rect(ox + 5, 2, 8, 2, SH.MAIL_GRN)
    c.hline(ox + 6, 2, 5, SH.MAIL_HI)
    c.hline(ox + 7, 1, 4, SH.MAIL_HI)
    c.vline(ox + 12, 2, 2, SH.MAIL_DK)

    # 1: Café patio chair & marble bistro table (梧桐区咖啡桌椅)
    ox = 18
    # Left bistro chair (wrought iron legs + rattan seat/back)
    c.vline(ox + 2, 12, 6, SH.IRON)
    c.vline(ox + 6, 12, 6, SH.IRON)
    c.rect(ox + 1, 11, 6, 2, SH.RATTAN)
    c.hline(ox + 1, 11, 6, SH.RATTAN_HI)
    c.hline(ox + 1, 12, 6, SH.RATTAN_DK)
    c.vline(ox + 1, 5, 7, SH.IRON)
    c.rect(ox + 2, 5, 2, 4, SH.RATTAN)
    c.vline(ox + 2, 5, 4, SH.RATTAN_HI)
    # Right round marble café table on iron pedestal
    c.hline(ox + 9, 17, 7, SH.IRON)
    c.vline(ox + 12, 9, 8, SH.IRON)
    c.vline(ox + 13, 9, 8, SH.IRON_HI)
    c.line(ox + 12, 15, ox + 9, 17, SH.IRON)
    c.line(ox + 13, 15, ox + 15, 17, SH.IRON)
    # Marble tabletop slab
    c.rect(ox + 7, 7, 10, 2, SH.MARBLE)
    c.hline(ox + 8, 7, 8, P.WHITE)
    c.hline(ox + 7, 9, 10, SH.MARBLE_SH)
    # Tiny espresso cup & saucer on table
    c.hline(ox + 11, 6, 4, SH.MARBLE_SH)
    c.rect(ox + 12, 4, 2, 2, P.WHITE)
    c.set(ox + 13, 5, SH.COFFEE_LT)

    # 2: Folded commuter e-scooter (折叠电滑板车)
    ox = 36
    # Twin compact rubber wheels touching row 17
    c.circle(ox + 3.5, 15.5, 2.2, P.VOID)
    c.set(ox + 3, 15, SH.SCOOT_HI)
    c.circle(ox + 14.5, 15.5, 2.2, P.VOID)
    c.set(ox + 14, 15, SH.SCOOT_HI)
    # Deck platform with glowing cyan charge strip & taillight
    c.rect(ox + 3, 13, 12, 2, SH.SCOOT)
    c.hline(ox + 4, 13, 10, SH.SCOOT_HI)
    c.hline(ox + 6, 14, 5, SH.NEON_CYAN)
    c.set(ox + 2, 13, SH.BOLL_RED_HI)  # red rear brake light
    # Folded handlebar stem & grip angling cleanly low across deck
    c.line(ox + 14, 13, ox + 5, 8, SH.SCOOT_HI)
    c.line(ox + 14, 14, ox + 5, 9, SH.SCOOT)
    c.hline(ox + 3, 7, 5, SH.SCOOT_DK)
    c.set(ox + 4, 7, SH.NEON_CYAN_HI)  # display dot
    c.set(ox + 13, 12, SH.GOLD)        # fold latch collar

    # 3: Stacked luxury shopping bags (南京路购物袋)
    ox = 54
    # Bottom wide cream department-store bag
    c.rect(ox + 2, 10, 12, 8, SH.BAG_CREAM)
    c.vline(ox + 2, 10, 8, P.WHITE)
    c.vline(ox + 12, 10, 8, SH.BAG_CREAM_SH)
    c.vline(ox + 13, 10, 8, SH.TRENCH_DK)
    c.hline(ox + 2, 17, 12, SH.TRENCH_DK)
    c.hline(ox + 5, 13, 6, SH.GOLD)      # subtle brand foil stripe
    # Middle crimson-burgundy boutique bag
    c.rect(ox + 4, 5, 9, 6, SH.BAG_RED)
    c.vline(ox + 4, 5, 6, SH.BAG_RED_HI)
    c.vline(ox + 12, 5, 6, SH.BAG_RED_DK)
    c.hline(ox + 4, 10, 9, SH.BAG_RED_DK)
    c.set(ox + 8, 7, SH.GOLD_HI)
    # Rope loop handles peeking behind top bag
    c.hline(ox + 6, 4, 2, SH.GOLD)
    c.hline(ox + 10, 4, 2, SH.GOLD)
    # Small teal gift bag perched slightly askew at right
    c.rect(ox + 10, 7, 7, 11, SH.BAG_TEAL)
    c.vline(ox + 10, 7, 11, SH.BAG_TEAL_HI)
    c.vline(ox + 16, 7, 11, SH.BAG_TEAL_DK)
    c.hline(ox + 10, 17, 7, SH.BAG_TEAL_DK)
    c.line(ox + 12, 7, ox + 12, 5, P.WHITE)
    c.line(ox + 14, 7, ox + 14, 5, P.WHITE)
    c.hline(ox + 12, 5, 3, P.WHITE)

    return c


def make_obstacles2_shanghai() -> Canvas:
    c = Canvas(36, 18)

    # 0: Red/green striped street bollard (红绿路桩)
    ox = 0
    # Heavy cast-iron base plate
    c.rect(ox + 4, 16, 10, 2, P.DEEP)
    c.hline(ox + 5, 15, 8, SH.IRON_HI)
    # Vertical cylindrical bollard alternating crimson red & signal green
    c.rect(ox + 6, 3, 6, 13, SH.BOLL_RED)
    c.rect(ox + 6, 5, 6, 3, SH.BOLL_GRN)
    c.rect(ox + 6, 11, 6, 3, SH.BOLL_GRN)
    # Reflective white safety bands
    c.hline(ox + 6, 4, 6, P.WHITE)
    c.hline(ox + 6, 8, 6, P.WHITE)
    # Cylindrical specular highlight & shadow edge
    c.vline(ox + 7, 3, 13, with_alpha(P.WHITE, 95))
    c.vline(ox + 11, 3, 13, with_alpha(P.VOID, 110))
    # Rounded reflector dome cap
    c.hline(ox + 7, 2, 4, SH.BOLL_GRN_HI)
    c.hline(ox + 8, 1, 2, P.WHITE)

    # 1: Boutique coffee takeout stand (咖啡外带亭)
    ox = 18
    # Wooden counter body
    c.rect(ox + 2, 9, 14, 9, SH.WOOD)
    c.vline(ox + 2, 9, 9, SH.WOOD_HI)
    c.vline(ox + 15, 9, 9, SH.WOOD_DK)
    c.hline(ox + 1, 9, 16, P.WHITE)       # bright marble serving ledge
    c.hline(ox + 2, 17, 14, SH.WOOD_DK)
    # Chalkboard front panel with crisp menu bars
    c.rect(ox + 4, 11, 10, 5, P.VOID)
    c.hline(ox + 5, 12, 6, SH.BAG_CREAM)
    c.hline(ox + 5, 14, 4, SH.NEON_AMB)
    c.set(ox + 11, 14, SH.CUP_HI)
    # Support posts
    c.vline(ox + 2, 4, 5, SH.IRON)
    c.vline(ox + 15, 4, 5, SH.IRON)
    # Espresso machine & stacked takeout cups on counter
    c.rect(ox + 4, 6, 4, 3, SH.SCOOT_HI)
    c.vline(ox + 4, 6, 3, P.WHITE)
    c.set(ox + 6, 7, SH.BOLL_RED_HI)
    c.rect(ox + 11, 7, 2, 2, P.WHITE)
    c.set(ox + 11, 6, SH.COFFEE_LT)
    # Striped cream & sage café awning
    for x in range(1, 17):
        col = SH.AWNING_SAGE if ((x // 2) % 2 == 0) else SH.BAG_CREAM
        c.vline(ox + x, 2, 3, col)
    c.hline(ox + 1, 2, 16, P.WHITE)
    c.hline(ox + 1, 5, 16, SH.AWNING_SAGE_DK)
    return c


# =============================================================================
# 3. FLIGHT PICKUPS (36x12 = 3x12x12) & NEON UMBRELLA/GLIDER WINGS (36x22)
# =============================================================================

def make_flight_pickup_shanghai() -> Canvas:
    # 0: Iced americano cup, 1: Bund ferry ticket, 2: White magnolia blossom badge
    c = Canvas(36, 12)
    pal = {
        # Iced americano
        "s": SH.STRAW, "L": SH.CUP_HI, "g": SH.CUP_CLEAR,
        "I": P.WHITE, "C": SH.COFFEE, "c": SH.COFFEE_LT, "d": SH.COFFEE_DK,
        # Bund ferry ticket
        "E": SH.TICKET_EDGE, "T": SH.TICKET_BG, "B": SH.TICKET_TEAL,
        "b": SH.TICKET_TEAL_HI, "R": SH.SCARF, "G": SH.GOLD_HI,
        # White magnolia badge
        "W": SH.MAG_WHITE, "M": SH.MAG_CREAM, "m": SH.MAG_SH,
        "J": SH.MAG_JADE, "Y": SH.GOLD, "y": SH.GOLD_HI,
    }
    americano = [
        ".......s....",
        "......s.....",
        "...LLLLLL...",
        "..LIIIIII...",
        "..gIgIIgIg..",
        "..gcCCCCcg..",
        "..gCCCCCCg..",
        "...CCCCCC...",
        "...cCCCCd...",
        "...CCCCCC...",
        "....dddd....",
        "............",
    ]
    ticket = [
        "............",
        ".EEEEEEEEEE.",
        "EBBBBBBBBbBE",
        "EBBBBGGBBBBE",
        ".TTTTTTTTTT.",
        "ETTTTbTTTRTE",
        ".TTbTTTbTTTE",
        "ETTTTTTTTTTE",
        "EGGGGGGGGGGE",
        ".EEEEEEEEEE.",
        "............",
        "............",
    ]
    magnolia = [
        ".....yY.....",
        "...Y.WW.Y...",
        "..yWWWWWMy..",
        ".Y.WWWWWW.Y.",
        ".YWWMWWMWWY.",
        ".yMWWWWWWMm.",
        "..YMWWWWMm..",
        "...yJJJJy...",
        "....YJJY....",
        ".....yY.....",
        "............",
        "............",
    ]
    _stamp_map(c, 0, 0, americano, pal)
    _stamp_map(c, 12, 0, ticket, pal)
    _stamp_map(c, 24, 0, magnolia, pal)
    return c


def make_flight_coat_wing_shanghai() -> Canvas:
    """36x22 sleek translucent neon-trimmed umbrella/glider wing facing right."""
    c = Canvas(36, 22)
    pal = {
        "C": SH.NEON_CYAN,
        "c": SH.NEON_CYAN_HI,
        "M": SH.NEON_MAG,
        "m": SH.NEON_MAG_HI,
        "G": SH.GLASS_TINT,
        "H": SH.GLASS_TINT_HI,
        "F": SH.FRAME,
        "f": SH.FRAME_HI,
        "K": SH.TOTE,
        "g": SH.GOLD_HI,
    }
    rows = [
        "....................................",
        "...............cCCCCC...............",
        "...........ccCCGGGGGGCCcc...........",
        "........ccCGHHHGGGGGHHHGGCCc........",
        "......cCGHHGGGGGGFGGGGGGHHGCCc......",
        "....cCGHGGGGGGGFGGGFGGGGGGGHGCCc....",
        "...CGHGGGGGGGGFGGGGGFGGGGGGGGHGCc...",
        "..CGGGGGGGGGGFGGGGGGGFGGGGGGGGGGCC..",
        ".CGGGGGGGGGGFGGGGGGGGGFGGGGGGGGGGGC.",
        ".CGFGGGGGGGFGGGGGGGGGGGFGGGGGGGGFGC.",
        ".MFGGGGGGGFGGGGGGGGGGGGGFGGGGGGGFMC.",
        ".mmMMMFFFFFFFFFFfFFFFFFFFFFFFMMMm...",
        "...mMMM........KfK..........MMmm....",
        "...............KfK..................",
        "...............KfK..................",
        "...............KfK..................",
        "...............KgK..................",
        "..............KK.KK.................",
        "..............K...K.................",
        "...............KKK..................",
        "....................................",
        "....................................",
    ]
    _stamp_map(c, 0, 0, rows, pal)
    # Soft translucent cyan inner glow sheen across canopy center
    c.hline(8, 5, 12, with_alpha(SH.NEON_CYAN_HI, 110))
    c.hline(6, 7, 16, with_alpha(SH.NEON_CYAN_HI, 70))
    return c


def make_flight_paper_plane_shanghai() -> Canvas:
    """36x22 sleek translucent neon-trimmed delta glider dart facing right."""
    c = Canvas(36, 22)
    pal = {
        "C": SH.NEON_CYAN,
        "c": SH.NEON_CYAN_HI,
        "M": SH.NEON_MAG,
        "m": SH.NEON_MAG_HI,
        "G": SH.GLASS_TINT,
        "H": SH.GLASS_TINT_HI,
        "D": with_alpha(SH.GLASS_DARK, 225),
        "f": SH.FRAME_HI,
    }
    rows = [
        "....................................",
        "....................................",
        "...............................cC...",
        "............................ccCGC...",
        ".........................ccCGGHGC...",
        "......................ccCGGHHGGGC...",
        "...................ccCGGHHGGGGGGC...",
        "................ccCGGHHGGGGGGGGGC...",
        ".............ccCGGHHGGGGmMMGGGGGC...",
        "..........ccCGGHHGGGGmMMMmGGGGGGC...",
        ".......ccCGGHHGGGGGGGGGGGGGGGGGGC...",
        "....ccCGGHHGGGGGGGGGGGGGGGGGGGGGC...",
        ".ccCGGGGGGGGGGGGGGGGGGGGGGGGGGGGC...",
        ".cCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCC...",
        "..DffGGGGGGGGGGGGGGGGGGGGGGGGGGGC...",
        "...DDffGGGGGGGGGGGGGGGGGGGGGGCCC....",
        ".....DDffGGGGGGGGGGGGGGGGGGCCc......",
        ".......DDffGGGGGGGGGGGGGGCCc........",
        ".........DDffGGGGGGGGGGCCc..........",
        "...........DDffGGGGGGCCc............",
        ".............DDCCCCcc...............",
        "....................................",
    ]
    _stamp_map(c, 0, 0, rows, pal)
    return c


# =============================================================================
# 4. BACKGROUND SKYLINE: LUJIAZUI (480x48 RGBA, seamless, lum ~136-138)
#    Oriental Pearl twin-sphere tower, Shanghai Tower twist, Jin Mao tiered
#    spire, SWFC bottle-opener cutout! Matches BG_SKYLINE_BASE = (134,134,150)
# =============================================================================

def _draw_oriental_pearl(c: Canvas, cx: int, h: int, body: RGBA, hi: RGBA, dk: RGBA) -> None:
    """Iconic Oriental Pearl Tower (东方明珠) with twin spheres & tripod legs."""
    # Tripod slanted support legs
    _wrap_line(c, cx - 10, h - 4, cx - 2, h - 18, body)
    _wrap_line(c, cx + 10, h - 4, cx + 2, h - 18, dk)
    _wrap_line(c, cx - 9, h - 4, cx - 1, h - 18, hi)
    _wrap_line(c, cx + 9, h - 4, cx + 1, h - 18, body)
    # Central vertical shafts connecting lower & upper spheres
    _wrap_vline(c, cx - 2, h - 30, 26, hi)
    _wrap_vline(c, cx, h - 30, 26, body)
    _wrap_vline(c, cx + 2, h - 30, 26, dk)
    # Lower large pearl sphere
    _wrap_circle(c, cx + 0.5, h - 17.5, 4.6, body)
    _wrap_circle(c, cx - 0.8, h - 18.8, 2.2, hi)
    _wrap_set(c, cx - 1, h - 19, shade(hi, 14))
    # Upper pearl sphere
    _wrap_circle(c, cx + 0.5, h - 31.5, 3.2, body)
    _wrap_circle(c, cx - 0.5, h - 32.5, 1.5, hi)
    _wrap_set(c, cx, h - 33, shade(hi, 14))
    # Space capsule pod & needle spire
    _wrap_circle(c, cx + 0.5, h - 39.0, 1.3, hi)
    _wrap_vline(c, cx, h - 46, 13, hi)
    _wrap_set(c, cx, h - 47, shade(hi, 18))


def _draw_shanghai_tower(c: Canvas, cx: int, h: int, body: RGBA, hi: RGBA, dk: RGBA) -> None:
    """Shanghai Tower (上海中心大厦): tallest gently tapering helical twist."""
    top_y = 2
    for y in range(top_y, h):
        t = (y - top_y) / max(1, h - top_y)  # 0 at crown, 1 at base
        half_w = 3.2 + 5.8 * math.pow(t, 0.72)
        twist = math.sin(t * math.pi * 1.45) * 1.35
        x0 = int(round(cx - half_w + twist))
        x1 = int(round(cx + half_w + twist))
        _wrap_hline(c, x0, y, x1 - x0 + 1, body)
        _wrap_set(c, x0, y, hi)
        _wrap_set(c, x1, y, dk)
        # Signature helical glass seam wrapping up the facade
        seam_x = int(round(cx + math.sin(t * 4.5 + 0.6) * (half_w - 0.6) + twist))
        _wrap_set(c, seam_x, y, hi)
        # Subtle lit horizon dots
        if y % 6 == 0 and y < h - 10:
            _wrap_set(c, cx + ((y // 6) % 3) - 1, y, shade(hi, 16))
    # Angled recessed crown notch
    _wrap_line(c, cx - 3, top_y + 1, cx + 3, top_y - 1, hi)
    _wrap_vline(c, cx + 1, top_y + 1, 2, dk)


def _draw_swfc(c: Canvas, cx: int, h: int, body: RGBA, hi: RGBA, dk: RGBA) -> None:
    """SWFC 'Bottle Opener' (上海环球金融中心) with crisp transparent sky cutout!"""
    top_y = 6
    pts = [
        (cx - 8, h),
        (cx + 8, h),
        (cx + 5, top_y),
        (cx - 5, top_y),
    ]
    _wrap_poly(c, pts, body)
    # Tapered crisp highlights & shaded bevel
    _wrap_line(c, cx - 8, h - 1, cx - 5, top_y, hi)
    _wrap_line(c, cx + 8, h - 1, cx + 5, top_y, dk)
    _wrap_line(c, cx - 4, h - 1, cx + 2, top_y + 14, shade(body, 6))
    _wrap_hline(c, cx - 5, top_y, 11, hi)
    # Iconic hollow trapezoidal "bottle-opener" sky cutout window!
    _wrap_clear_rect(c, cx - 3, top_y + 3, 6, 5)
    # Crisp thin rim framing cutout
    _wrap_hline(c, cx - 3, top_y + 2, 6, hi)
    _wrap_hline(c, cx - 3, top_y + 8, 6, dk)
    _wrap_vline(c, cx - 4, top_y + 3, 5, hi)
    _wrap_vline(c, cx + 3, top_y + 3, 5, dk)


def _draw_jin_mao(c: Canvas, cx: int, h: int, body: RGBA, hi: RGBA, dk: RGBA) -> None:
    """Jin Mao Tower (金茂大厦): rhythmic pagoda-tiered setback tower + spire."""
    tiers = [
        (13, 14),
        (11, 8),
        (9, 6),
        (7, 5),
        (5, 4),
        (3, 3),
    ]
    y = h
    for tw, th in tiers:
        y -= th
        x0 = cx - tw // 2
        _wrap_rect(c, x0, y, tw, th, body)
        _wrap_hline(c, x0, y, tw, hi)
        _wrap_vline(c, x0, y, th, hi)
        _wrap_vline(c, x0 + tw - 1, y, th, dk)
    # Sharp pagoda spire
    _wrap_vline(c, cx, max(0, y - 6), 6, hi)


def make_background_shanghai() -> Canvas:
    w, h = 480, 48
    base = BG_SKYLINE_BASE  # (134, 134, 150, 255)
    c = Canvas(w, h)
    rng = random.Random(4007)

    # Neutral cool-slate background towers (filling horizon seamlessly)
    x = 0
    while x < w:
        bw = rng.randint(12, 24)
        bh = rng.randint(10, 24)
        body = shade(base, rng.randint(-6, 8))
        top = h - bh
        _wrap_rect(c, x, top, bw, bh, body)
        _wrap_hline(c, x, top, bw, shade(body, 14))
        _wrap_vline(c, x, top, bh, shade(body, 7))
        _wrap_vline(c, x + bw - 1, top, bh, shade(body, -10))
        # Subtle glass setbacks
        if bw >= 16 and rng.random() < 0.55:
            cw = bw - 6
            _wrap_rect(c, x + 3, top - 4, cw, 4, shade(body, 4))
            _wrap_hline(c, x + 3, top - 4, cw, shade(body, 16))
        x += bw + (0 if rng.random() < 0.72 else rng.randint(1, 3))

    # Sparse distant atmospheric window glints
    win_hi = with_alpha(P.BRIGHT, 82)
    win_dk = with_alpha(P.DEEP, 46)
    for yy in range(h - 28, h - 9, 4):
        for xx in range(0, w, 4):
            if c.px[xx, yy][3] > 0:
                roll = hash2d(xx, yy, 4007) % 13
                if roll == 0:
                    c.set(xx, yy, win_hi)
                elif roll == 1:
                    c.set(xx, yy, win_dk)

    # Place TWO iconic Lujiazui landmark clusters across the 480px seamless loop
    # so the Oriental Pearl, Shanghai Tower, SWFC, and Jin Mao stay visible often!
    clusters = [95, 335]
    for idx, ox in enumerate(clusters):
        body = shade(base, 0 if idx == 0 else -3)
        hi = shade(base, 22)
        dk = shade(base, -14)
        _draw_oriental_pearl(c, ox - 36, h, shade(body, -2), hi, dk)
        _draw_jin_mao(c, ox + 12, h, shade(body, 3), hi, dk)
        _draw_shanghai_tower(c, ox + 36, h, shade(body, 1), hi, dk)
        _draw_swfc(c, ox + 64, h, shade(body, -1), hi, dk)

    # Subtle distant Bund clocktower dome near loop seam for architectural balance
    for ox in (215, 455):
        body = shade(base, -4)
        hi = shade(base, 16)
        _wrap_rect(c, ox - 6, h - 22, 12, 22, body)
        _wrap_rect(c, ox - 4, h - 30, 8, 8, shade(body, 2))
        _wrap_hline(c, ox - 4, h - 30, 8, hi)
        _wrap_poly(c, [(ox - 4, h - 30), (ox, h - 36), (ox + 4, h - 30)], hi)
        _wrap_set(c, ox, h - 27, shade(hi, 12))  # lit clock face glint

    # Bottom gradient blend straight into BG_SKYLINE_BASE -> zero seam!
    fade_h = 8
    for yy in range(fade_h):
        t = yy / max(1, fade_h - 1)
        y = h - fade_h + yy
        for xx in range(w):
            cur = c.px[xx, y]
            if cur[3] > 0:
                c.px[xx, y] = lerp_color(cur, base, t * t)
            elif yy >= fade_h - 2:
                c.px[xx, y] = base
    for xx in range(w):
        c.px[xx, h - 1] = base
    return c


# =============================================================================
# 5. MIDGROUND SKYLINES (480x97 RGBA, seamless, lum ~105-108)
#    Shikumen brick gables, wutong tree crowns, Bund art-deco roof silhouettes,
#    and lit neon window grids matching MID_SKYLINE_BASE = (100,106,125)
# =============================================================================

def _draw_shikumen_block(c: Canvas, x: int, bw: int, top: int, h: int,
                         body: RGBA, hi: RGBA, dk: RGBA, seed: int) -> None:
    """Shikumen (石库门) lane-house facade with stepped horse-head gables & stone arch."""
    _wrap_rect(c, x, top, bw, h - top, body)
    # Subtle horizontal brick courses
    for by in range(top + 4, h - 12, 4):
        _wrap_hline(c, x, by, bw, shade(body, -4))
    # Stepped horse-head gable (马头墙) parapet cap
    _wrap_hline(c, x - 1, top, bw + 2, dk)
    _wrap_hline(c, x, top - 1, bw, hi)
    step_w = max(4, bw // 3)
    _wrap_rect(c, x + (bw - step_w) // 2, top - 5, step_w, 5, shade(body, 3))
    _wrap_hline(c, x + (bw - step_w) // 2 - 1, top - 5, step_w + 2, hi)
    _wrap_hline(c, x + (bw - step_w) // 2, top - 6, step_w, shade(hi, 8))
    # Side step shoulders
    if bw >= 16:
        _wrap_rect(c, x + 1, top - 3, 4, 3, shade(body, 2))
        _wrap_hline(c, x, top - 3, 5, hi)
        _wrap_rect(c, x + bw - 5, top - 3, 4, 3, shade(body, 2))
        _wrap_hline(c, x + bw - 5, top - 3, 5, hi)
    # Arched stone doorway lintel silhouette
    arch_x = x + bw // 2 - 3
    arch_y = h - 22
    if arch_y > top + 8:
        _wrap_rect(c, arch_x, arch_y, 6, 8, shade(body, -12))
        _wrap_hline(c, arch_x - 1, arch_y - 1, 8, hi)
        _wrap_hline(c, arch_x, arch_y - 2, 6, shade(hi, 6))
    # Lit upper lane-house windows
    win_lit = shade(body, 42)
    win_dim = shade(body, -14)
    for wy in range(top + 6, h - 24, 7):
        for wx in range(x + 3, x + bw - 4, 5):
            r = hash2d(wx, wy, seed) % 7
            if r in (0, 1):
                _wrap_rect(c, wx, wy, 2, 3, win_lit)
            elif r in (2, 3):
                _wrap_rect(c, wx, wy, 2, 3, win_dim)


def _draw_art_deco_bund(c: Canvas, x: int, bw: int, top: int, h: int,
                        body: RGBA, hi: RGBA, dk: RGBA, seed: int) -> None:
    """Bund Art-Deco building with ziggurat setbacks, dome or spire & vertical piers."""
    _wrap_rect(c, x, top, bw, h - top, body)
    _wrap_hline(c, x, top, bw, hi)
    _wrap_vline(c, x, top, h - top, shade(body, 9))
    _wrap_vline(c, x + bw - 1, top, h - top, dk)
    # Strong vertical Art-Deco piers
    for px in range(x + 4, x + bw - 3, 6):
        _wrap_vline(c, px, top + 1, h - top - 12, shade(body, 6))

    style = seed % 3
    if style == 0 and bw >= 20:
        # Peace Hotel style stepped pyramidal green-slate roof cap
        cw = bw - 8
        cx = x + 4
        _wrap_rect(c, cx, top - 6, cw, 6, shade(body, 3))
        _wrap_hline(c, cx, top - 6, cw, hi)
        _wrap_poly(c, [(cx, top - 6), (cx + cw // 2, top - 18), (cx + cw, top - 6)], shade(body, 8))
        _wrap_line(c, cx, top - 6, cx + cw // 2, top - 18, hi)
        _wrap_vline(c, cx + cw // 2, top - 23, 5, hi)
    elif style == 1 and bw >= 20:
        # Classical domed cupola
        cx = x + bw // 2
        _wrap_rect(c, cx - 7, top - 6, 14, 6, shade(body, 4))
        _wrap_circle(c, cx + 0.5, top - 6.5, 6.2, shade(body, 7))
        _wrap_circle(c, cx - 1.5, top - 8.5, 2.6, hi)
        _wrap_vline(c, cx, top - 18, 6, hi)
    else:
        # Stepped ziggurat crown with glowing clock face
        cw = max(10, bw - 10)
        cx = x + (bw - cw) // 2
        _wrap_rect(c, cx, top - 10, cw, 10, shade(body, 3))
        _wrap_hline(c, cx, top - 10, cw, hi)
        _wrap_circle(c, cx + cw // 2 + 0.5, top - 5.5, 2.6, shade(hi, 14))
        _wrap_rect(c, cx + 2, top - 14, max(6, cw - 4), 4, shade(body, 6))
        _wrap_vline(c, cx + cw // 2, top - 20, 6, hi)

    # Lit Art-Deco horizontal window bands & neon trim grid
    win_lit = shade(body, 40)
    win_mid = shade(body, 22)
    win_dim = shade(body, -14)
    for wy in range(top + 5, h - 14, 6):
        row_roll = hash2d(x, wy, seed + 13) % 4
        for wx in range(x + 2, x + bw - 3, 4):
            r = hash2d(wx, wy, seed) % 9
            if r == 0 or (row_roll == 0 and r < 3):
                _wrap_rect(c, wx, wy, 2, 2, win_lit)
            elif r == 1:
                _wrap_rect(c, wx, wy, 2, 2, win_mid)
            elif r in (2, 3):
                _wrap_rect(c, wx, wy, 2, 2, win_dim)


def _draw_neon_grid_tower(c: Canvas, x: int, bw: int, top: int, h: int,
                          body: RGBA, hi: RGBA, dk: RGBA, seed: int) -> None:
    """Modern commercial tower with crisp vertical/horizontal lit neon grid ribbons."""
    _wrap_rect(c, x, top, bw, h - top, body)
    _wrap_hline(c, x, top, bw, hi)
    _wrap_vline(c, x, top, h - top, shade(body, 10))
    _wrap_vline(c, x + bw - 1, top, h - top, dk)
    # Slanted glass crown
    _wrap_poly(c, [(x, top + 1), (x + bw - 1, top + 1), (x + bw - 1, top - 8)], shade(body, 6))
    _wrap_line(c, x, top, x + bw - 1, top - 8, hi)
    # Lit neon vertical signage ribbon
    ribbon_col = shade(body, 48)
    _wrap_vline(c, x + bw - 4, top + 4, min(28, h - top - 16), ribbon_col)
    # Crisp window grid
    win_lit = shade(body, 36)
    win_dim = shade(body, -13)
    for wy in range(top + 4, h - 14, 4):
        for wx in range(x + 2, x + bw - 5, 3):
            r = hash2d(wx, wy, seed) % 10
            if r in (0, 1):
                _wrap_hline(c, wx, wy, 2, win_lit)
            elif r in (2, 3, 4):
                _wrap_hline(c, wx, wy, 2, win_dim)


def _make_midground_shanghai(seed: int, dense_shikumen: bool) -> Canvas:
    w, h = 480, 97
    base = MID_SKYLINE_BASE  # (100, 106, 125, 255)
    c = Canvas(w, h)
    rng = random.Random(seed)

    # First pass: taller background Art-Deco & modern neon-grid towers
    x = 0
    idx = 0
    while x < w:
        bw = rng.randint(20, 36)
        if x + bw > w:
            bw = w - x
        top = rng.randint(24, 50) if dense_shikumen else rng.randint(18, 44)
        body = shade(base, rng.randint(-6, 7))
        hi = shade(body, 22)
        dk = shade(body, -13)
        if idx % 2 == 0:
            _draw_art_deco_bund(c, x, bw, top, h, body, hi, dk, seed + idx * 17)
        else:
            _draw_neon_grid_tower(c, x, bw, top, h, body, hi, dk, seed + idx * 23)
        x += bw + (0 if rng.random() < 0.72 else rng.randint(1, 3))
        idx += 1

    # Second pass: lower Shikumen brick lane-house gables layered in front
    x = rng.randint(0, 12)
    sidx = 0
    while x < w:
        bw = rng.randint(18, 28) if dense_shikumen else rng.randint(16, 26)
        top = rng.randint(52, 66) if dense_shikumen else rng.randint(58, 72)
        body = shade(base, rng.randint(-8, 4))
        hi = shade(body, 18)
        dk = shade(body, -14)
        if dense_shikumen or rng.random() < 0.72:
            _draw_shikumen_block(c, x, bw, top, h, body, hi, dk, seed + 200 + sidx * 11)
        x += bw + (rng.randint(0, 4) if dense_shikumen else rng.randint(8, 22))
        sidx += 1

    # Third pass: Wutong (梧桐) plane-tree crowns lining the lane silhouettes!
    tree_step = 42 if dense_shikumen else 58
    for tx in range(16, w, tree_step):
        cx = (tx + rng.randint(-10, 10)) % w
        cy = rng.randint(60, 74) if dense_shikumen else rng.randint(62, 76)
        rx = rng.randint(9, 14)
        ry = rng.randint(6, 9)
        foliage_dk = shade(base, -12)
        foliage_mid = shade(base, -5)
        foliage_hi = shade(base, 12)
        # Subtle trunk anchor
        _wrap_vline(c, cx, cy + 4, h - cy - 12, shade(base, -16))
        _wrap_dither_crown(c, cx, cy + 1, rx, ry, foliage_dk, seed + tx)
        _wrap_dither_crown(c, cx - 2, cy - 1, rx * 0.85, ry * 0.8, foliage_mid, seed + tx + 3)
        _wrap_dither_crown(c, cx - 3, cy - 3, rx * 0.52, ry * 0.45, foliage_hi, seed + tx + 7)

    # Bottom gradient blend straight into exact MID_SKYLINE_BASE -> zero seam!
    fade_h = 12
    for yy in range(fade_h):
        t = yy / max(1, fade_h - 1)
        y = h - fade_h + yy
        for xx in range(w):
            cur = c.px[xx, y]
            if cur[3] > 0:
                c.px[xx, y] = lerp_color(cur, base, t * t)
            elif yy >= fade_h - 2:
                c.px[xx, y] = base
    for xx in range(w):
        c.px[xx, h - 1] = base
    return c


def make_midground1_shanghai() -> Canvas:
    return _make_midground_shanghai(seed=4101, dense_shikumen=False)


def make_midground2_shanghai() -> Canvas:
    return _make_midground_shanghai(seed=4209, dense_shikumen=True)


# =============================================================================
# 6. BOMB: FALLING GLOWING GLASS/NEON BILLBOARD PANEL (40x80 = 2x40x40)
#    Top (0..39):    falling illuminated glass billboard with skyline chevrons
#    Bottom (40..79): cracked shattered panel with dead zone & neon sparks
# =============================================================================

def make_bomb_shanghai() -> Canvas:
    c = Canvas(40, 80)

    # ---- Top frame (0..39): Falling glowing glass/neon billboard ----
    # Trailing snapped cables & falling wind streaks
    c.vline(9, 1, 6, with_alpha(SH.NEON_CYAN_HI, 190))
    c.vline(30, 0, 7, with_alpha(P.WHITE, 175))
    c.line(14, 1, 12, 8, SH.FRAME_HI)
    c.line(25, 1, 24, 9, SH.FRAME_HI)
    # Sleek tilted aluminum glass billboard bezel
    c.polygon([(6, 7), (33, 10), (30, 31), (3, 28)], SH.FRAME)
    c.line(6, 7, 33, 10, SH.FRAME_HI)
    c.line(6, 7, 3, 28, SH.FRAME_HI)
    # Dark glass LED backing
    c.polygon([(8, 9), (31, 12), (28, 29), (6, 26)], SH.GLASS_DARK)
    # Soft translucent neon bloom halos inside glass
    c.dither_circle(16, 17, 9.0, with_alpha(SH.NEON_CYAN, 74), 0.72)
    c.dither_circle(23, 21, 7.5, with_alpha(SH.NEON_MAG, 66), 0.65)
    # Glowing neon border strips (cyan top/left, magenta bottom/right)
    c.line(8, 9, 31, 12, SH.NEON_CYAN)
    c.line(8, 9, 6, 26, SH.NEON_CYAN_HI)
    c.line(31, 12, 28, 29, SH.NEON_MAG)
    c.line(6, 26, 28, 29, SH.NEON_MAG_HI)
    # Stylized glowing Shanghai skyline chevron & pulse bar graphics
    c.line(10, 21, 14, 14, SH.NEON_CYAN_HI)
    c.line(14, 14, 17, 19, SH.NEON_CYAN)
    c.line(17, 19, 21, 13, P.WHITE)
    c.line(21, 13, 25, 22, SH.NEON_MAG_HI)
    c.line(11, 23, 26, 25, SH.NEON_CYAN)
    c.set(14, 13, P.WHITE)
    c.set(21, 12, SH.NEON_CYAN_HI)
    # Corner LED mounting nodes & falling sparks
    for bx, by in ((7, 8), (32, 11), (29, 30), (5, 27)):
        c.set(bx, by, P.BRIGHT)
    c.set(34, 17, SH.NEON_MAG_HI)
    c.set(2, 19, SH.NEON_CYAN_HI)
    c.set(17, 34, SH.NEON_CYAN)

    # ---- Bottom frame (40..79): Cracked shattered billboard on impact ----
    oy = 40
    # Tilted wedged frame lower toward ground
    c.polygon([(5, oy + 12), (34, oy + 14), (32, oy + 34), (3, oy + 32)], SH.FRAME)
    c.line(5, oy + 12, 34, oy + 14, SH.FRAME_HI)
    # Dark dead cracked glass interior
    c.polygon([(7, oy + 14), (32, oy + 16), (30, oy + 32), (5, oy + 30)], P.VOID)
    # Half-dead flickering neon rim remnants
    c.line(7, oy + 14, 18, oy + 15, SH.NEON_CYAN_DK)
    c.line(25, oy + 15, 32, oy + 16, SH.NEON_CYAN)
    c.line(32, oy + 16, 30, oy + 25, SH.NEON_MAG_DK)
    c.line(5, oy + 30, 19, oy + 31, SH.NEON_MAG)
    # Prominent branching glass fracture spiderweb
    c.line(18, oy + 22, 10, oy + 15, P.WHITE)
    c.line(18, oy + 22, 29, oy + 17, SH.NEON_CYAN_HI)
    c.line(18, oy + 22, 26, oy + 31, SH.NEON_CYAN)
    c.line(18, oy + 22, 8, oy + 28, P.LIGHT)
    c.line(14, oy + 18, 12, oy + 24, P.GLASS_SHARD_HI)
    c.line(23, oy + 19, 25, oy + 25, SH.NEON_MAG_HI)
    # Flying glass shards & amber/magenta electrical sparks
    c.polygon([(1, oy + 20), (4, oy + 18), (3, oy + 23)], P.GLASS_SHARD)
    c.polygon([(35, oy + 19), (38, oy + 22), (34, oy + 24)], P.GLASS_SHARD_HI)
    c.set(15, oy + 9, SH.NEON_AMB)
    c.set(27, oy + 10, SH.NEON_MAG_HI)
    c.set(35, oy + 27, SH.NEON_AMB)
    # Soft dithered impact dust/scorch puff along bottom
    c.dither_circle(20, oy + 34, 9.5, with_alpha(P.DEEP, 150), 0.72)
    return c


# =============================================================================
# 7. MOTHERSHIP: SLEEK HOLOGRAPHIC SKY BANNER (240x40 RGBA)
# =============================================================================

def make_mothership_shanghai() -> Canvas:
    """240x40 sleek hovering holographic sky banner with scanlines & neon rails."""
    c = Canvas(240, 40)

    # Subtle downward volumetric projection cones from 3 micro-drone anchor pods
    for px in (54, 120, 186):
        t = (px - 20) / 199.0
        bot_rail_y = int(round(19 + math.sin(t * math.pi) * 5))
        pod_y = bot_rail_y + 3
        # Faint vertical holographic tether linking emitter pod to curved banner rail
        c.vline(px, bot_rail_y + 1, pod_y - bot_rail_y - 1, with_alpha(SH.NEON_CYAN_HI, 150))
        c.polygon([(px - 2, pod_y + 2), (px + 2, pod_y + 2), (px + 9, min(39, pod_y + 11)), (px - 9, min(39, pod_y + 11))],
                  with_alpha(SH.NEON_CYAN, 28))
        # Tiny hovering drone projector emitter pod
        c.rect(px - 4, pod_y, 8, 2, SH.FRAME)
        c.hline(px - 3, pod_y, 6, SH.NEON_CYAN_HI)

    # Outer soft holographic atmospheric halo
    for x in range(18, 222, 4):
        wave = math.sin((x - 18) / 204.0 * math.pi)
        half_h = int(round(5 + wave * 6))
        cy = 15
        for yy in range(cy - half_h - 3, cy + half_h + 4):
            if 0 <= yy < 40 and ((x + yy) % 2 == 0):
                dist = abs(yy - cy) / max(1, half_h + 3)
                a = int(max(0, (1.0 - dist) * 34))
                if a > 4:
                    c.set(x, yy, with_alpha(SH.NEON_CYAN, a))

    # Main sweeping curved holographic banner body with crisp CRT/holo scanlines
    for x in range(20, 220):
        t = (x - 20) / 199.0
        arch = math.sin(t * math.pi)
        top_y = int(round(11 - arch * 5))
        bot_y = int(round(19 + arch * 5))
        edge_fade = min(1.0, min(t * 7.0, (1.0 - t) * 7.0))
        fill_a = int(112 * edge_fade)
        for y in range(top_y + 1, bot_y):
            scan = 1.18 if (y % 2 == 0) else 0.72
            col = lerp_color(SH.NEON_CYAN, SH.NEON_MAG, t)
            c.set(x, y, with_alpha(col, int(min(155, fill_a * scan))))
        # Crisp glowing top & bottom neon horizon rails
        rail_top = lerp_color(SH.NEON_CYAN_HI, SH.NEON_MAG_HI, t * 0.65)
        rail_bot = lerp_color(SH.NEON_MAG_HI, SH.NEON_CYAN_HI, t * 0.65)
        rail_a = int(242 * edge_fade)
        c.set(x, top_y, with_alpha(rail_top, rail_a))
        c.set(x, bot_y, with_alpha(rail_bot, rail_a))

    # Sleek tapered wingtip endcaps
    for ex, dx in ((20, -1), (219, 1)):
        c.vline(ex, 11, 9, SH.NEON_CYAN_HI)
        c.vline(ex + dx * 2, 13, 5, with_alpha(SH.NEON_CYAN, 190))
        c.set(ex + dx * 4, 15, with_alpha(P.WHITE, 210))

    # Center minimalist magnolia diamond emblem inside banner
    cx, cy = 120, 15
    c.line(cx, cy - 6, cx + 6, cy, P.WHITE)
    c.line(cx + 6, cy, cx, cy + 6, P.WHITE)
    c.line(cx, cy + 6, cx - 6, cy, P.WHITE)
    c.line(cx - 6, cy, cx, cy - 6, P.WHITE)
    c.circle(cx, cy, 2.0, SH.NEON_CYAN_HI)
    c.set(cx, cy, P.WHITE)

    # Stylized abstract dot-matrix sky wave bars flanking center emblem
    for offset_dir in (-1, 1):
        for i in range(6):
            bx = cx + offset_dir * (16 + i * 11)
            bh = 2 + ((i * 3) % 5)
            bar_col = with_alpha(P.WHITE if i % 2 == 0 else SH.NEON_CYAN_HI, 215 - i * 14)
            c.rect(bx - 2, cy - bh // 2, 5, bh, bar_col)
            # Subtle telemetry tick dot
            c.set(bx, cy - bh // 2 - 2, with_alpha(SH.NEON_MAG_HI, 190))

    return c


# =============================================================================
# Catalog, preview QA sheets, and CLI
# =============================================================================

def build_catalog() -> dict[str, Callable[[], Canvas]]:
    return {
        "player": lambda: make_player_stage_shanghai(0),
        "player-stage1": lambda: make_player_stage_shanghai(1),
        "player-stage2": lambda: make_player_stage_shanghai(2),
        "player-stage3": lambda: make_player_stage_shanghai(3),
        "player-stage4": lambda: make_player_stage_shanghai(4),
        "obstacles": make_obstacles_shanghai,
        "obstacles2": make_obstacles2_shanghai,
        "flight-pickup": make_flight_pickup_shanghai,
        "flight-coat-wing": make_flight_coat_wing_shanghai,
        "flight-paper-plane": make_flight_paper_plane_shanghai,
        "background-trimmed": make_background_shanghai,
        "midground1-trimmed": make_midground1_shanghai,
        "midground2-trimmed": make_midground2_shanghai,
        "bomb": make_bomb_shanghai,
        "mothership-filled": make_mothership_shanghai,
    }


def write_preview_sheets(out_dir: Path, preview_dir: Path) -> None:
    """Write enlarged contact sheets for visual QA (outside git repo)."""
    preview_dir.mkdir(parents=True, exist_ok=True)
    bg = (198, 204, 212, 255)

    # 1. Shanghai runner 5-stage contact sheet
    indices = [0, 3, 6, 10, 14, 17, 22, 28, 32]
    cell = 96
    sheet = Image.new("RGBA", (len(indices) * cell, 5 * cell), bg)
    for st in range(5):
        fname = "player.png" if st == 0 else f"player-stage{st}.png"
        pimg = Image.open(out_dir / fname).convert("RGBA")
        for col, idx in enumerate(indices):
            crop = pimg.crop((idx * 30, 0, (idx + 1) * 30, 30)).resize((cell - 6, cell - 6), Image.NEAREST)
            sheet.alpha_composite(crop, (col * cell + 3, st * cell + 3))
    sheet.save(preview_dir / "shanghai_runner.png")

    # 2. Props, flight, bomb & sky banner contact sheet
    props = Image.new("RGBA", (780, 340), (74, 80, 96, 255))

    def paste_scaled(name: str, x: int, y: int, scale: int, crop: Tuple[int, int, int, int] | None = None) -> None:
        im = Image.open(out_dir / f"{name}.png").convert("RGBA")
        if crop:
            im = im.crop(crop)
        im = im.resize((im.width * scale, im.height * scale), Image.NEAREST)
        props.alpha_composite(im, (x, y))

    paste_scaled("obstacles", 16, 20, 4)
    paste_scaled("obstacles2", 340, 20, 4)
    paste_scaled("flight-pickup", 520, 32, 4)
    paste_scaled("flight-coat-wing", 16, 120, 4)
    paste_scaled("flight-paper-plane", 190, 120, 4)
    paste_scaled("bomb", 380, 110, 3, crop=(0, 0, 40, 40))
    paste_scaled("bomb", 520, 110, 3, crop=(0, 40, 40, 80))
    paste_scaled("mothership-filled", 16, 245, 2)
    props.save(preview_dir / "shanghai_props.png")

    # 3. Seamless skyline tiling preview (2x horizontal tile to inspect seams!)
    sky = Image.new("RGBA", (960, 290), (48, 52, 68, 255))
    bg_s = Image.open(out_dir / "background-trimmed.png").convert("RGBA")
    m1 = Image.open(out_dir / "midground1-trimmed.png").convert("RGBA")
    m2 = Image.open(out_dir / "midground2-trimmed.png").convert("RGBA")
    ms = Image.open(out_dir / "mothership-filled.png").convert("RGBA")
    sky.alpha_composite(ms, (120, 10))
    sky.alpha_composite(ms, (560, 16))
    sky.alpha_composite(bg_s, (0, 62))
    sky.alpha_composite(bg_s, (480, 62))
    sky.alpha_composite(m1, (0, 82))
    sky.alpha_composite(m1, (480, 82))
    sky.alpha_composite(m2, (0, 188))
    sky.alpha_composite(m2, (480, 188))
    sky.save(preview_dir / "shanghai_skylines.png")


def main() -> None:
    parser = argparse.ArgumentParser(description="Generate original Verge Shanghai pixel-art pack.")
    parser.add_argument("--out", default="Assets/images/city/shanghai", help="Output directory for PNGs")
    parser.add_argument("--preview", default="", help="Optional directory for preview contact sheets")
    args = parser.parse_args()

    out_dir = Path(args.out)
    out_dir.mkdir(parents=True, exist_ok=True)
    cat = build_catalog()
    for name, fn in sorted(cat.items()):
        canvas = fn()
        canvas.save(out_dir / f"{name}.png")
    print(f"Generated {len(cat)} original Shanghai PNGs in {out_dir}")

    if args.preview:
        pdir = Path(args.preview)
        write_preview_sheets(out_dir, pdir)
        print(f"Wrote preview sheets to {pdir}")


if __name__ == "__main__":
    main()
