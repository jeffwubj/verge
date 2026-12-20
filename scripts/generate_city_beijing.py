#!/usr/bin/env python3
"""Deterministic generator for Verge's original Beijing (北京) pixel-art pack.

Generates 100% original procedural pixel art sprites, props, and seamless
parallax skylines into Assets/images/city/beijing/ with exact dimensions,
frame layouts, RGBA mode, and luminance profiles matching Assets/images/.

Reuses drawing primitives, IK kinematics, and base skyline colors directly from
scripts/generate_art.py so the Beijing pack blends seamlessly into the game.

Usage:
    python3 scripts/generate_city_beijing.py
    python3 scripts/generate_city_beijing.py --out Assets/images/city/beijing
    python3 scripts/generate_city_beijing.py --preview /tmp/verge-beijing-preview
"""

from __future__ import annotations

import argparse
import math
import random
import sys
from pathlib import Path
from typing import Callable, Tuple

from PIL import Image

# Ensure sibling scripts/generate_art.py is importable from any working dir.
_SCRIPT_DIR = Path(__file__).resolve().parent
if str(_SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(_SCRIPT_DIR))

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
# BEIJING PALETTE (vibrant hero/prop accents + neutral tint-friendly skylines)
# =============================================================================

class BJ:
    # Commuter windbreaker (dark navy / slate)
    JACKET = (44, 62, 88, 255)
    JACKET_HI = (78, 102, 134, 255)
    JACKET_SHADE = (30, 42, 62, 255)
    JACKET_DARK = (22, 30, 44, 255)
    ZIP_REFLECT = (196, 214, 232, 255)

    # Commuter trousers (charcoal jeans / chinos)
    PANTS = (54, 60, 74, 255)
    PANTS_BACK = (34, 38, 48, 255)
    PANTS_HI = (82, 92, 110, 255)

    # Stage 3 crisp light plaid shirt
    PLAID_BASE = (218, 228, 240, 255)
    PLAID_SHADE = (176, 190, 208, 255)
    PLAID_LINE = (98, 132, 166, 255)
    PLAID_DARK = (64, 88, 122, 255)

    # Canvas tote bag (off-white canvas + navy/red accent)
    TOTE = (228, 216, 192, 255)
    TOTE_HI = (246, 238, 220, 255)
    TOTE_SHADE = (182, 168, 144, 255)
    TOTE_STRAP = (46, 62, 86, 255)
    TOTE_PRINT = (196, 64, 58, 255)

    # Red lanyard work badge
    LANYARD = (212, 48, 52, 255)
    LANYARD_HI = (240, 86, 82, 255)
    BADGE = (244, 246, 250, 255)
    BADGE_BAR = (56, 118, 192, 255)

    # Sneakers & white socks
    SNEAKER = (232, 236, 244, 255)
    SNEAKER_TRIM = (46, 78, 138, 255)
    SNEAKER_SOLE = (248, 248, 250, 255)
    SNEAKER_BACK = (158, 166, 180, 255)
    SOCK = (238, 240, 244, 255)
    SOCK_SHADE = (192, 198, 208, 255)

    # Skin & hair
    SKIN = (234, 200, 174, 255)
    SKIN_HI = (248, 224, 204, 255)
    SKIN_SHADE = (196, 158, 132, 255)
    HAIR = (30, 28, 34, 255)
    HAIR_HI = (68, 66, 78, 255)

    # Props: carved granite stone bollard
    STONE_DARK = (74, 78, 86, 255)
    STONE_MID = (118, 122, 130, 255)
    STONE_LIGHT = (158, 162, 170, 255)
    STONE_HI = (196, 200, 208, 255)

    # Props: shared bike (Meituan yellow + navy/blue commuter accents)
    BIKE_YELLOW = (246, 198, 42, 255)
    BIKE_YELLOW_HI = (255, 228, 108, 255)
    BIKE_YELLOW_DARK = (192, 136, 20, 255)
    BIKE_BLUE = (46, 124, 204, 255)
    BIKE_BLUE_HI = (98, 172, 236, 255)
    TIRE = (30, 32, 38, 255)
    SPOKE = (142, 148, 160, 255)

    # Props: courier cardboard & red plastic stool
    BOX_MAIN = (176, 136, 92, 255)
    BOX_HI = (206, 170, 126, 255)
    BOX_DARK = (128, 94, 58, 255)
    TAPE = (224, 208, 172, 255)

    STOOL_RED = (214, 48, 50, 255)
    STOOL_HI = (246, 94, 88, 255)
    STOOL_DARK = (142, 26, 30, 255)

    # Props: tanghulu stand & skewer
    STRAW = (196, 166, 98, 255)
    STRAW_HI = (226, 202, 136, 255)
    STRAW_DARK = (140, 114, 62, 255)
    HAW_RED = (216, 36, 44, 255)
    HAW_HI = (252, 116, 102, 255)
    HAW_GLOW = (252, 182, 72, 255)
    HAW_DARK = (138, 20, 28, 255)
    BAMBOO = (218, 192, 130, 255)

    # Props: jianbing cart
    CART_BODY = (214, 218, 224, 255)
    CART_SHADE = (154, 160, 170, 255)
    GRIDDLE = (42, 42, 48, 255)
    CREPE = (232, 196, 104, 255)
    SCALLION = (92, 168, 72, 255)
    AWNING_RED = (206, 48, 48, 255)
    AWNING_WHITE = (244, 240, 234, 255)

    # Pickups: soy milk & subway pass
    SOY_MILK = (244, 234, 206, 255)
    SOY_SLEEVE = (198, 146, 86, 255)
    SOY_CUP = (222, 214, 196, 255)
    SOY_CUP_DK = (170, 158, 138, 255)
    STRAW_RED = (218, 56, 56, 255)
    CARD_BLUE = (42, 102, 186, 255)
    CARD_BLUE_LT = (94, 162, 232, 255)
    CARD_BLUE_DK = (24, 62, 126, 255)
    CARD_GOLD = (244, 198, 68, 255)
    CARD_GOLD_HI = (255, 234, 148, 255)

    # Shayan swallow kite (沙燕纸鸢)
    KITE_OUT = (26, 28, 36, 255)
    KITE_PAPER = (246, 240, 224, 255)
    KITE_PAPER_SH = (212, 200, 178, 255)
    KITE_BLUE = (48, 114, 194, 255)
    KITE_BLUE_HI = (96, 168, 238, 255)
    KITE_BLUE_DK = (28, 64, 124, 255)
    KITE_RED = (212, 52, 52, 255)
    KITE_RED_HI = (244, 98, 88, 255)
    KITE_GOLD = (242, 192, 62, 255)
    KITE_GOLD_HI = (255, 230, 132, 255)
    KITE_SPAR = (128, 92, 52, 255)

    # Beijing pigeon (北京鸽子)
    PIGEON_BODY = (232, 236, 242, 255)
    PIGEON_WING = (196, 204, 216, 255)
    PIGEON_BAR = (96, 104, 118, 255)
    PIGEON_TAIL = (76, 82, 94, 255)
    WHISTLE = (156, 104, 60, 255)

    # Crimson overtime rubber stamp (加班红章)
    STAMP_WOOD = (146, 88, 52, 255)
    STAMP_WOOD_HI = (192, 132, 82, 255)
    STAMP_WOOD_DK = (88, 48, 26, 255)
    STAMP_BRASS = (218, 178, 78, 255)
    STAMP_RED = (196, 36, 40, 255)
    STAMP_RED_HI = (238, 76, 74, 255)
    STAMP_RED_DK = (122, 18, 22, 255)
    STAMP_INK = (224, 42, 46, 220)


# =============================================================================
# 1. BEIJING COMMUTER RUNNER (1140x30 RGBA, 38 frames x 5 stages)
#    Stage 0: dark navy windbreaker + canvas tote bag + red lanyard + sneakers
#    Stage 1: tote bag shed
#    Stage 2: shoes shed (white socks / barefoot)
#    Stage 3: windbreaker shed (light plaid shirt + dangling red lanyard)
#    Stage 4: white ribbed tank top + barefoot + flying sweat vibe
#    Indices: 0..15 run, 16..19 jump, 20..26 fall, 27 stumble, 28 slide, 29..37 stumble
# =============================================================================

def _draw_beijing_commuter_frame(c: Canvas, ox: int, frame: int, stage: int) -> None:
    has_tote = (stage == 0)
    has_shoes = (stage <= 1)
    has_jacket = (stage <= 2)
    has_shirt = (stage <= 3)

    thigh_l = 6.5
    shin_l = 6.5
    upper_arm_l = 4.6
    forearm_l = 4.5

    def draw_leg_ik(hx: float, hy: float, fx: float, fy: float, is_front: bool, toe_pitch: float = 0.0) -> None:
        kx, ky, afx, afy = _solve_ik(hx, hy, fx, fy, thigh_l, shin_l, bend_dir=-1.0)
        pants = BJ.PANTS if is_front else BJ.PANTS_BACK
        c.capsule(ox + hx, hy, ox + kx, ky, 1.55, pants)
        c.capsule(ox + kx, ky, ox + afx, min(28.0, afy), 1.25, pants)
        if is_front:
            c.line(ox + hx + 0.9, hy, ox + kx + 0.9, ky, BJ.PANTS_HI)
        fy_cl = min(28.5, afy)
        if has_shoes:
            # Crisp commuter sneakers with navy trim and bright white sole.
            body_c = BJ.SNEAKER if is_front else BJ.SNEAKER_BACK
            trim_c = BJ.SNEAKER_TRIM if is_front else P.SHADOW
            tx = afx + 2.7
            ty = max(22.0, min(28.5, fy_cl + toe_pitch))
            c.capsule(ox + afx - 0.5, fy_cl, ox + tx, ty, 0.95, body_c)
            c.set(ox + int(round(afx + 0.8)), min(28, int(round(fy_cl - 0.3))), trim_c)
            if is_front:
                c.set(ox + int(round(tx - 0.1)), min(28, int(round(ty))), BJ.SNEAKER_SOLE)
                c.set(ox + int(round(afx - 0.2)), min(28, int(round(fy_cl + 0.5))), P.VOID)
        elif stage == 2:
            # White commuter socks (shoes gone!).
            sock_c = BJ.SOCK if is_front else BJ.SOCK_SHADE
            c.capsule(ox + afx - 0.3, fy_cl, ox + afx + 2.2, min(28.5, fy_cl + toe_pitch * 0.6), 0.85, sock_c)
            c.set(ox + int(round(afx)), min(27, int(round(fy_cl - 1.0))), sock_c)
            if is_front:
                c.set(ox + int(round(afx + 2.1)), min(28, int(round(fy_cl))), P.WHITE)
        else:
            # Barefoot (stages 3 & 4).
            skin_c = BJ.SKIN if is_front else BJ.SKIN_SHADE
            c.capsule(ox + afx - 0.3, fy_cl, ox + afx + 2.2, min(28.5, fy_cl + toe_pitch * 0.6), 0.85, skin_c)
            c.set(ox + int(round(afx)), min(27, int(round(fy_cl - 1.0))), skin_c)
            if is_front:
                c.set(ox + int(round(afx + 2.1)), min(28, int(round(fy_cl))), BJ.SKIN_HI)

    def draw_arm_ik(sx: float, sy: float, hx: float, hy: float, is_front: bool,
                    carry_tote: bool = False) -> None:
        ex, ey, ahx, ahy = _solve_ik(sx, sy, hx, hy, upper_arm_l, forearm_l, bend_dir=1.0)
        if has_jacket:
            sleeve = BJ.JACKET if is_front else BJ.JACKET_SHADE
            cuff = BJ.JACKET_HI if is_front else BJ.JACKET_DARK
        elif has_shirt:
            sleeve = BJ.PLAID_BASE if is_front else BJ.PLAID_SHADE
            cuff = BJ.PLAID_LINE
        else:
            sleeve = BJ.SKIN if is_front else BJ.SKIN_SHADE
            cuff = None

        c.capsule(ox + sx, sy, ox + ex, ey, 1.25, sleeve)
        c.capsule(ox + ex, ey, ox + ahx, ahy, 1.05, sleeve)
        if is_front and has_jacket:
            c.line(ox + sx + 0.6, sy, ox + ex + 0.6, ey, BJ.JACKET_HI)
        elif is_front and has_shirt:
            c.set(ox + int(round((sx + ex) * 0.5)), int(round((sy + ey) * 0.5)), BJ.PLAID_LINE)
        if cuff is not None:
            c.set(ox + int(round(ahx * 0.78 + ex * 0.22)), int(round(ahy * 0.78 + ey * 0.22)), cuff)
        c.circle(ox + ahx, ahy, 0.9, BJ.SKIN if is_front else BJ.SKIN_SHADE)

        if carry_tote:
            # Cream canvas tote bag with navy strap & red stripe swinging from hand.
            tx = max(ox + 1, min(ox + 21, int(round(ox + ahx - 3.0))))
            ty = max(4, min(22, int(round(ahy + 1.6))))
            # Tote handles curving up to hand grip.
            c.vline(tx + 2, ty - 2, 2, BJ.TOTE_STRAP)
            c.vline(tx + 5, ty - 2, 2, BJ.TOTE_STRAP)
            c.hline(tx + 2, ty - 2, 4, BJ.TOTE_STRAP)
            # Soft rectangular canvas pouch.
            c.rect(tx, ty, 7, 7, BJ.TOTE_SHADE)
            c.rect(tx + 1, ty, 5, 6, BJ.TOTE)
            c.hline(tx + 1, ty, 5, BJ.TOTE_HI)
            c.hline(tx + 1, ty + 3, 5, BJ.TOTE_PRINT)
            c.set(tx + 2, ty + 2, BJ.TOTE_STRAP)
            c.hline(tx + 1, ty + 6, 5, BJ.TOTE_SHADE)

    def draw_windbreaker_tail(hx: float, hy: float, sx: float, sy: float, wave: float, lift: float) -> None:
        if not has_jacket:
            return
        drape = min(2.2, max(0.0, lift * 0.4))
        hem_y = min(24.0, hy + 4.4 - drape * 0.5)
        back_x = hx - 4.0 - drape * 0.85 + math.sin(wave) * 0.7
        c.polygon([
            (ox + sx - 1.5, sy + 2.8),
            (ox + hx + 0.2, hy - 0.5),
            (ox + hx + 0.6, hy + 1.8),
            (ox + hx - 0.8, hem_y - 0.2),
            (ox + back_x, hem_y - 0.6),
            (ox + hx - 2.4, hy + 1.6),
        ], BJ.JACKET_SHADE)
        c.line(ox + hx - 1.4, hy + 0.4, ox + back_x, hem_y - 0.6, BJ.JACKET_HI)
        c.hline(ox + int(round(back_x)), int(round(hem_y - 0.4)), max(2, int(round(hx - 0.4 - back_x))), BJ.JACKET_DARK)

    def draw_lanyard(sx: float, sy: float, wave: float, dangling: bool) -> None:
        # Iconic Beijing commuter red lanyard & white work ID badge!
        if dangling:
            sway = math.sin(wave) * 1.4 - 1.2
            lx1 = sx + 1.6 + sway * 0.6
            ly1 = sy + 4.6
            c.line(ox + sx + 0.6, sy + 0.2, ox + lx1, ly1, BJ.LANYARD)
            c.line(ox + sx + 1.5, sy + 0.1, ox + lx1 + 0.6, ly1 - 0.2, BJ.LANYARD_HI)
            bx = int(round(ox + lx1 - 0.5))
            by = int(round(ly1))
            c.rect(bx, by, 3, 3, BJ.BADGE)
            c.hline(bx, by, 3, BJ.BADGE_BAR)
        else:
            c.line(ox + sx + 1.2, sy + 0.0, ox + sx + 1.6, sy + 3.0, BJ.LANYARD)
            c.line(ox + sx + 2.1, sy + 0.0, ox + sx + 1.9, sy + 2.8, BJ.LANYARD_HI)
            c.rect(ox + int(round(sx + 0.8)), int(round(sy + 2.8)), 2, 2, BJ.BADGE)
            c.set(ox + int(round(sx + 0.8)), int(round(sy + 2.8)), BJ.BADGE_BAR)

    def draw_torso(hx: float, hy: float, sx: float, sy: float, wave: float) -> None:
        dx, dy = sx - hx, sy - hy
        nx, ny = -dy, dx
        ln = max(1e-4, math.hypot(nx, ny))
        nx, ny = nx / ln, ny / ln

        if has_jacket:
            body_col = BJ.JACKET
        elif has_shirt:
            body_col = BJ.PLAID_BASE
        else:
            body_col = P.TANK

        poly = [
            (ox + sx + nx * 2.4, sy + ny * 2.4),
            (ox + sx - nx * 2.1, sy - ny * 2.1),
            (ox + hx - nx * 1.9, hy - ny * 1.9),
            (ox + hx + nx * 2.3, hy + ny * 2.3),
        ]
        c.polygon(poly, body_col)
        mid_x = (hx * 0.64 + sx * 0.36) + 1.3
        mid_y = (hy * 0.64 + sy * 0.36)
        c.circle(ox + mid_x, mid_y, 1.85, body_col)

        if has_jacket:
            # High zip collar, reflective seam & windbreaker hood bump.
            c.line(ox + sx + 1.8, sy - 0.3, ox + hx + 1.6, hy - 0.2, BJ.JACKET_DARK)
            c.line(ox + sx + 2.0, sy + 0.3, ox + hx + 1.8, hy - 0.8, BJ.ZIP_REFLECT)
            c.line(ox + sx - 1.6, sy, ox + hx - 1.7, hy + 0.2, BJ.JACKET_HI)
            # Small bunched hood on back of collar.
            c.circle(ox + sx - 1.8, sy - 0.3, 1.3, BJ.JACKET_SHADE)
            c.set(ox + int(round(sx - 2.3)), int(round(sy - 1.0)), BJ.JACKET_HI)
            # Red lanyard peeks over windbreaker chest.
            draw_lanyard(sx, sy, wave, dangling=False)
        elif has_shirt:
            # Light crisp plaid/checkered shirt with vertical/horizontal checks!
            ix_min = int(round(min(sx, hx) - 2))
            ix_max = int(round(max(sx, hx) + 2))
            iy_min = int(round(min(sy, hy) - 1))
            iy_max = int(round(max(sy, hy) + 1))
            for yy in range(iy_min, iy_max + 1):
                for xx in range(ix_min, ix_max + 1):
                    px_x = ox + xx
                    cur = c.get(px_x, yy)
                    if cur == BJ.PLAID_BASE:
                        if (xx % 2 == 0) and (yy % 2 == 0):
                            c.set(px_x, yy, BJ.PLAID_DARK)
                        elif (xx % 2 == 0) or (yy % 2 == 0):
                            c.set(px_x, yy, BJ.PLAID_LINE)
            c.hline(ox + int(round(hx - 1.8)), int(round(hy + 1.0)), 5, P.BELT)
            c.set(ox + int(round(hx + 2.0)), int(round(hy + 1.0)), P.BUCKLE)
            flap = math.sin(wave) * 0.9
            c.line(ox + hx - 1.6, hy + 0.5, ox + hx - 4.0, hy + 1.5 + flap, BJ.PLAID_SHADE)
            # Prominent dangling red lanyard & badge swinging loose!
            draw_lanyard(sx, sy, wave, dangling=True)
        else:
            # White ribbed tank top (背心) + bare shoulders + dark belt.
            c.line(ox + sx + 1.0, sy, ox + hx + 1.3, hy, P.TANK_RIB)
            c.line(ox + sx - 0.8, sy + 0.4, ox + hx - 0.6, hy, P.TANK_RIB)
            c.circle(ox + sx + 0.2, sy + 0.6, 1.35, BJ.SKIN)
            c.hline(ox + int(round(hx - 1.8)), int(round(hy + 1.0)), 5, P.BELT)
            c.set(ox + int(round(hx + 2.2)), int(round(hy + 1.0)), P.BUCKLE)

    def draw_head(hx: float, hy: float, panicked: bool = False) -> None:
        c.circle(ox + hx, hy, 2.75, BJ.SKIN)
        c.set(ox + int(round(hx + 2.4)), int(round(hy + 0.2)), BJ.SKIN_HI)
        c.set(ox + int(round(hx + 1.2)), int(round(hy + 2.1)), BJ.SKIN_SHADE)
        # Full windswept dark commuter hair (distinct silhouette from receding salaryman!).
        c.capsule(ox + hx - 2.4, hy - 0.6, ox + hx + 0.9, hy - 2.3, 1.15, BJ.HAIR)
        c.capsule(ox + hx - 2.6, hy - 1.2, ox + hx - 1.6, hy + 0.8, 0.95, BJ.HAIR)
        c.set(ox + int(round(hx - 0.4)), int(round(hy - 2.6)), BJ.HAIR_HI)
        # Swept fringe spike + windblown hair tuft on higher stress stages.
        c.set(ox + int(round(hx + 2.0)), int(round(hy - 1.8)), BJ.HAIR)
        if stage >= 3:
            c.line(ox + hx - 2.5, hy - 1.6, ox + hx - 4.4, hy - 2.8, BJ.HAIR)
            c.line(ox + hx - 2.1, hy - 2.2, ox + hx - 3.6, hy - 3.6, BJ.HAIR_HI)
        # Crisp rectangular black-frame glasses with bright lens glint.
        c.rect(ox + int(round(hx + 0.3)), int(round(hy - 0.9)), 2, 2, P.GLASSES)
        c.set(ox + int(round(hx - 0.4)), int(round(hy - 0.8)), P.VOID)
        if panicked or stage >= 2:
            c.set(ox + int(round(hx + 1.8)), int(round(hy + 1.2)), P.VOID)
        # Flying sweat drops: occasional at stage 2..3, lively stream at stage 4!
        if stage == 4:
            phase = frame % 4
            c.set(ox + int(round(hx - 3.5 - phase * 0.5)), int(round(hy - 2.0 + (phase % 2))), P.SWEAT)
            c.set(ox + int(round(hx - 5.0 - (phase % 2))), int(round(hy - 0.4 - phase * 0.3)), P.SWEAT)
            if phase in (0, 2):
                c.set(ox + int(round(hx - 2.8)), int(round(hy - 3.6)), P.WHITE)
        elif stage >= 2 and (frame % 4 in (0, 1)):
            c.set(ox + int(round(hx - 3.6)), int(round(hy - 2.0)), P.SWEAT)

    # ---- Slide crouch (frame 28) ----
    if frame == 28:
        hip_x, hip_y = 11.4, 24.0
        sh_x, sh_y = 8.8, 19.2
        draw_windbreaker_tail(hip_x, hip_y, sh_x, sh_y, wave=0.4, lift=2.6)
        draw_arm_ik(sh_x, sh_y + 0.4, 4.2, 27.6, is_front=False)
        draw_leg_ik(hip_x, hip_y, 11.8, 28.3, is_front=False)
        draw_torso(hip_x, hip_y, sh_x, sh_y, wave=0.4)
        draw_leg_ik(hip_x + 0.6, hip_y + 0.2, 22.8, 28.1, is_front=True, toe_pitch=-0.6)
        draw_arm_ik(sh_x + 0.8, sh_y + 0.4, 15.8, 20.6, is_front=True, carry_tote=has_tote)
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
        c.circle(ox + sh_x + 0.4, sh_y - 1.2, 1.3, BJ.SKIN)

        ffx_o, ffy_o = _lerp_loop(_RUN_FOOT_OFFSETS, u)
        bfx_o, bfy_o = _lerp_loop(_RUN_FOOT_OFFSETS, u + 0.5)
        f_toe = -1.2 if ffx_o < -3.0 else (0.5 if ffx_o > 4.0 else 0.0)
        b_toe = -1.2 if bfx_o < -3.0 else (0.5 if bfx_o > 4.0 else 0.0)

        fhx_o, fhy_o = _lerp_loop(_RUN_HAND_OFFSETS, u + 0.5)
        bhx_o, bhy_o = _lerp_loop(_RUN_HAND_OFFSETS, u)
        if has_tote:
            fhx_o = fhx_o * 0.48 - 0.6
            fhy_o = 6.2 + abs(math.sin(phase_rad)) * 0.9

        draw_windbreaker_tail(hip_x, hip_y, sh_x, sh_y, wave=phase_rad * 1.5, lift=1.6 + abs(math.sin(phase_rad)) * 1.2)
        draw_arm_ik(sh_x, sh_y + 0.4, sh_x + bhx_o, sh_y + bhy_o, is_front=False)
        draw_leg_ik(hip_x, hip_y, hip_x + bfx_o, hip_y + bfy_o, is_front=False, toe_pitch=b_toe)
        draw_torso(hip_x, hip_y, sh_x, sh_y, wave=phase_rad * 1.5)
        draw_leg_ik(hip_x, hip_y, hip_x + ffx_o, hip_y + ffy_o, is_front=True, toe_pitch=f_toe)
        draw_arm_ik(sh_x + 0.3, sh_y + 0.5, sh_x + fhx_o, sh_y + fhy_o, is_front=True, carry_tote=has_tote)
        draw_head(hd_x, hd_y)
        return

    # ---- Jump launch / ascent (16..19) ----
    if frame <= 19:
        t = (frame - 16) / 3.0
        hip_x, hip_y = 14.0, 16.5 - t * 2.0
        sh_x, sh_y = hip_x + 3.4, hip_y - 6.6
        hd_x, hd_y = sh_x + 1.0, sh_y - 3.6
        draw_windbreaker_tail(hip_x, hip_y, sh_x, sh_y, wave=0.8 + t * 1.8, lift=0.8 - t * 1.8)
        draw_arm_ik(sh_x, sh_y + 0.3, sh_x - 5.2, sh_y + 3.8, is_front=False)
        draw_leg_ik(hip_x, hip_y, hip_x - 5.8, hip_y + 10.6 - t * 1.4, is_front=False, toe_pitch=1.0)
        draw_torso(hip_x, hip_y, sh_x, sh_y, wave=t * 2.0)
        draw_leg_ik(hip_x, hip_y, hip_x + 5.8, hip_y + 7.2 - t * 1.4, is_front=True, toe_pitch=0.6)
        draw_arm_ik(sh_x + 0.3, sh_y + 0.3, sh_x + 5.8, sh_y - 2.6 - t * 1.8, is_front=True, carry_tote=has_tote)
        draw_head(hd_x, hd_y, panicked=True)
        return

    # ---- Airborne / Fall (20..26) ----
    if frame <= 26:
        t = (frame - 20) / 6.0
        wave = t * math.pi * 2.0
        hip_x, hip_y = 14.0, 15.8 + math.sin(wave) * 0.6
        sh_x, sh_y = hip_x + 1.8, hip_y - 6.5
        hd_x, hd_y = sh_x + 1.0, sh_y - 3.6
        draw_windbreaker_tail(hip_x, hip_y, sh_x, sh_y, wave=wave * 1.8, lift=4.6)
        draw_arm_ik(sh_x, sh_y + 0.3, sh_x - 6.0, sh_y - 2.6 + math.sin(wave) * 1.4, is_front=False)
        draw_leg_ik(hip_x, hip_y, hip_x - 6.2 + math.sin(wave) * 1.2, hip_y + 9.2, is_front=False)
        draw_torso(hip_x, hip_y, sh_x, sh_y, wave=wave * 1.8)
        draw_leg_ik(hip_x, hip_y, hip_x + 5.6 - math.sin(wave) * 1.0, hip_y + 9.6, is_front=True)
        draw_arm_ik(sh_x + 0.3, sh_y + 0.3, sh_x + 6.2, sh_y - 3.2 - math.sin(wave) * 1.2, is_front=True, carry_tote=has_tote)
        draw_head(hd_x, hd_y, panicked=True)
        return

    # ---- Stumble / Recover (27, 29..37) ----
    st = (frame - 27) / 10.0
    lean = math.sin(st * math.pi) * 3.8 + 3.2
    dip = math.sin(st * math.pi) * 3.6
    hip_x, hip_y = 13.0, 17.2 + dip
    sh_x, sh_y = hip_x + lean, hip_y - 6.0
    hd_x, hd_y = sh_x + 1.2, sh_y - 3.4
    draw_windbreaker_tail(hip_x, hip_y, sh_x, sh_y, wave=st * 7.5, lift=1.8)
    draw_arm_ik(sh_x, sh_y + 0.3, sh_x - 5.2, min(27.5, sh_y + 4.4), is_front=False)
    draw_leg_ik(hip_x, hip_y, hip_x - 5.2 + st * 2.2, 28.4, is_front=False)
    draw_torso(hip_x, hip_y, sh_x, sh_y, wave=st * 7.5)
    draw_leg_ik(hip_x, hip_y, hip_x + 5.8, 28.4, is_front=True)
    draw_arm_ik(sh_x + 0.3, sh_y + 0.4, sh_x + 5.4, min(27.8, sh_y + 5.4), is_front=True, carry_tote=has_tote)
    draw_head(hd_x, hd_y, panicked=True)


def make_player_stage(stage: int) -> Canvas:
    c = Canvas(1140, 30)
    for f in range(38):
        _draw_beijing_commuter_frame(c, f * 30, f, stage)
    return c


# =============================================================================
# 2. OBSTACLES (72x18 & 36x18 RGBA, 18x18 frames, bottom-aligned at y=17)
# =============================================================================

def make_obstacles() -> Canvas:
    c = Canvas(72, 18)

    # Frame 0: Grey carved stone bollard (胡同石墩子)
    ox = 0
    # Stepped granite plinth base (y=14..17)
    c.rect(ox + 2, 15, 14, 3, BJ.STONE_DARK)
    c.rect(ox + 3, 14, 12, 3, BJ.STONE_MID)
    c.hline(ox + 3, 14, 12, BJ.STONE_LIGHT)
    c.hline(ox + 2, 17, 14, P.VOID)
    # Cylindrical carved drum/bollard body (y=4..14)
    c.rect(ox + 4, 5, 10, 9, BJ.STONE_MID)
    c.rect(ox + 5, 4, 8, 10, BJ.STONE_LIGHT)
    c.vline(ox + 4, 5, 9, BJ.STONE_DARK)
    c.vline(ox + 13, 5, 9, BJ.STONE_DARK)
    c.hline(ox + 5, 4, 8, BJ.STONE_HI)
    # Rounded dome crown (y=2..4)
    c.rect(ox + 6, 3, 6, 2, BJ.STONE_LIGHT)
    c.hline(ox + 7, 2, 4, BJ.STONE_HI)
    c.set(ox + 6, 2, P.VOID)
    c.set(ox + 11, 2, P.VOID)
    # Subtle carved ring & hutong relief motif
    c.hline(ox + 4, 7, 10, BJ.STONE_DARK)
    c.hline(ox + 5, 8, 8, BJ.STONE_HI)
    c.rect(ox + 7, 10, 4, 2, BJ.STONE_DARK)
    c.set(ox + 8, 10, BJ.STONE_HI)
    c.set(ox + 9, 11, BJ.STONE_HI)
    # Side outline accents & gentle granite grain
    c.vline(ox + 3, 6, 8, P.VOID)
    c.vline(ox + 14, 6, 8, P.VOID)
    c.add_grain(ox + 4, 4, 10, 11, 8, seed=101)

    # Frame 1: Bright yellow/blue shared commuter bike (共享单车)
    ox = 18
    # Front & rear wheels resting cleanly at y=17
    for wcx in (ox + 4, ox + 13):
        c.circle(wcx + 0.5, 14.0, 3.2, BJ.TIRE)
        c.circle(wcx + 0.5, 14.0, 2.0, BJ.SPOKE)
        c.circle(wcx + 0.5, 14.0, 1.1, BJ.BIKE_BLUE)
        c.set(wcx, 14, P.WHITE)
    # Touch ground firmly at row 17
    c.hline(ox + 3, 17, 3, P.VOID)
    c.hline(ox + 12, 17, 3, P.VOID)
    # Diamond tubular frame in bright shared-bike yellow
    c.line(ox + 4, 14, ox + 9, 14, BJ.BIKE_YELLOW_DARK)
    c.line(ox + 4, 14, ox + 7, 9, BJ.BIKE_YELLOW)
    c.line(ox + 7, 9, ox + 12, 9, BJ.BIKE_YELLOW)
    c.line(ox + 7, 9, ox + 9, 14, BJ.BIKE_YELLOW)
    c.line(ox + 9, 14, ox + 12, 9, BJ.BIKE_YELLOW_HI)
    c.line(ox + 12, 9, ox + 13, 14, BJ.BIKE_YELLOW)
    # Seat post + dark saddle
    c.line(ox + 7, 9, ox + 6, 7, BJ.SPOKE)
    c.hline(ox + 4, 6, 4, P.VOID)
    c.hline(ox + 5, 6, 2, P.MID_DARK)
    # Handlebar stem + curved grip + blue front basket!
    c.line(ox + 12, 9, ox + 11, 5, BJ.SPOKE)
    c.hline(ox + 10, 4, 3, P.VOID)
    c.set(ox + 10, 4, BJ.BIKE_BLUE_HI)
    # Blue commuter front wire basket
    c.rect(ox + 13, 6, 4, 4, BJ.BIKE_BLUE)
    c.hline(ox + 13, 6, 4, BJ.BIKE_BLUE_HI)
    c.set(ox + 14, 8, BJ.BIKE_YELLOW_HI)
    c.set(ox + 16, 8, P.VOID)
    # Rear tiny mudguard / red reflector
    c.set(ox + 2, 11, BJ.AWNING_RED)
    c.set(ox + 3, 10, BJ.BIKE_YELLOW_HI)

    # Frame 2: Stacked courier cardboard boxes + small red plastic stool
    ox = 36
    # Bottom large courier box (x=1..10, y=9..17)
    c.rect(ox + 1, 9, 10, 9, BJ.BOX_DARK)
    c.rect(ox + 2, 10, 8, 7, BJ.BOX_MAIN)
    c.hline(ox + 1, 9, 10, BJ.BOX_HI)
    c.vline(ox + 5, 9, 3, BJ.TAPE)  # packing tape flap
    c.hline(ox + 1, 17, 10, P.VOID)
    # White shipping label on lower box
    c.rect(ox + 7, 12, 3, 3, P.WHITE)
    c.hline(ox + 7, 13, 2, P.DARK)
    # Top smaller parcel slightly offset (x=2..9, y=3..9)
    c.rect(ox + 2, 3, 8, 6, BJ.BOX_DARK)
    c.rect(ox + 3, 4, 6, 4, BJ.BOX_MAIN)
    c.hline(ox + 2, 3, 8, BJ.BOX_HI)
    c.hline(ox + 4, 3, 4, BJ.TAPE)
    c.set(ox + 4, 5, P.WHITE)
    c.set(ox + 5, 5, P.DARK)
    # Small red Beijing plastic stool tucked right beside (x=11..16, y=10..17)
    c.rect(ox + 11, 10, 6, 2, BJ.STOOL_RED)
    c.hline(ox + 11, 10, 6, BJ.STOOL_HI)
    c.set(ox + 13, 10, P.VOID)  # finger carry slot
    c.vline(ox + 11, 12, 6, BJ.STOOL_DARK)
    c.vline(ox + 12, 12, 5, BJ.STOOL_RED)
    c.vline(ox + 15, 12, 5, BJ.STOOL_RED)
    c.vline(ox + 16, 12, 6, BJ.STOOL_DARK)
    c.hline(ox + 12, 14, 4, BJ.STOOL_DARK)  # rung
    c.set(ox + 11, 17, P.VOID)
    c.set(ox + 16, 17, P.VOID)

    # Frame 3: Miniature tanghulu (糖葫芦) wooden stand
    ox = 54
    # Wooden trestle base resting on y=17
    c.hline(ox + 4, 17, 10, P.VOID)
    c.rect(ox + 5, 15, 8, 2, BJ.STAMP_WOOD_DK)
    c.hline(ox + 5, 15, 8, BJ.STAMP_WOOD)
    c.rect(ox + 8, 10, 2, 6, BJ.STAMP_WOOD)
    c.vline(ox + 9, 10, 6, BJ.STAMP_WOOD_DK)
    # Straw-bundle barrel (草靶子) holding skewers
    c.rect(ox + 6, 7, 6, 4, BJ.STRAW)
    c.hline(ox + 6, 7, 6, BJ.STRAW_HI)
    c.hline(ox + 6, 10, 6, BJ.STRAW_DARK)
    c.vline(ox + 5, 8, 2, BJ.STRAW_DARK)
    c.vline(ox + 12, 8, 2, BJ.STRAW_DARK)
    # 4 fanned bamboo skewers with distinct round glossy candied hawthorn beads!
    skewers = [
        ((ox + 6, 8), (ox + 2, 1)),
        ((ox + 8, 7), (ox + 6, 1)),
        ((ox + 10, 7), (ox + 12, 1)),
        ((ox + 12, 8), (ox + 16, 2)),
    ]
    for (x0, y0), (x1, y1) in skewers:
        c.line(x0, y0, x1, y1, BJ.BAMBOO)
        for t in (0.34, 0.66, 0.96):
            bx = int(round(x0 + (x1 - x0) * t))
            by = int(round(y0 + (y1 - y0) * t))
            c.set(bx, by + 1, BJ.HAW_DARK)
            c.set(bx, by, BJ.HAW_RED)
            c.set(bx - 1, by, BJ.HAW_RED)
            c.set(bx + 1, by, BJ.HAW_DARK)
            c.set(bx, by - 1, BJ.HAW_RED)
            c.set(bx - 1, by - 1, BJ.HAW_HI)
    return c


def make_obstacles2() -> Canvas:
    c = Canvas(36, 18)

    # Frame 0: Compact jianbing (煎饼) cart with griddle & red-striped awning
    ox = 0
    # Two small dark wheels touching y=17
    for wx in (ox + 4, ox + 13):
        c.circle(wx + 0.5, 16.0, 1.5, P.VOID)
        c.set(wx, 16, P.MID_LIGHT)
        c.set(wx, 17, P.VOID)
        c.set(wx + 1, 17, P.VOID)
    # Steel cart body (y=9..15)
    c.rect(ox + 2, 9, 14, 6, BJ.CART_BODY)
    c.vline(ox + 2, 9, 6, P.VOID)
    c.vline(ox + 15, 9, 6, P.VOID)
    c.hline(ox + 2, 15, 14, P.VOID)
    c.rect(ox + 3, 10, 12, 2, BJ.AWNING_RED)  # classic banner stripe
    c.hline(ox + 4, 10, 3, BJ.CARD_GOLD)
    c.hline(ox + 9, 10, 4, BJ.AWNING_WHITE)
    c.rect(ox + 3, 12, 12, 3, BJ.CART_SHADE)
    c.hline(ox + 4, 13, 10, BJ.CART_BODY)
    # Cast-iron round griddle (铛) + golden jianbing crepe + scallion dots!
    c.rect(ox + 4, 7, 10, 2, BJ.GRIDDLE)
    c.hline(ox + 5, 7, 7, BJ.CREPE)
    c.set(ox + 7, 7, BJ.SCALLION)
    c.set(ox + 10, 7, BJ.SCALLION)
    c.set(ox + 13, 8, BJ.STAMP_WOOD)
    # Thin awning support poles
    c.vline(ox + 3, 3, 6, P.MID_DARK)
    c.vline(ox + 14, 3, 6, P.MID_DARK)
    # Red-and-white striped street awning (y=1..4)
    for ax in range(1, 17):
        col = BJ.AWNING_RED if ((ax - 1) // 2) % 2 == 0 else BJ.AWNING_WHITE
        c.vline(ox + ax, 1, 3, col)
    c.hline(ox + 2, 0, 14, P.VOID)
    c.hline(ox + 1, 3, 16, P.VOID)
    c.hline(ox + 1, 1, 16, BJ.AWNING_WHITE)  # soft rim catchlight
    for ax in range(1, 17):
        if ((ax - 1) // 2) % 2 == 0:
            c.set(ox + ax, 1, BJ.STOOL_HI)

    # Frame 1: Stacked red plastic stools (北京街边红塑料凳)
    ox = 18
    # Tall stack of 4 nested bright red molded stools!
    # Bottom exposed legs (y=10..17)
    c.rect(ox + 4, 11, 2, 7, BJ.STOOL_DARK)
    c.rect(ox + 12, 11, 2, 7, BJ.STOOL_DARK)
    c.vline(ox + 5, 11, 6, BJ.STOOL_RED)
    c.vline(ox + 12, 11, 6, BJ.STOOL_RED)
    c.hline(ox + 6, 14, 6, BJ.STOOL_DARK)
    c.hline(ox + 6, 13, 6, BJ.STOOL_RED)
    c.set(ox + 4, 17, P.VOID)
    c.set(ox + 5, 17, P.VOID)
    c.set(ox + 12, 17, P.VOID)
    c.set(ox + 13, 17, P.VOID)
    # 4 nested seat rims rising to y=1
    for i in range(4):
        sy = 9 - i * 2 - (1 if i == 3 else 0)
        sx = 4 + (0 if i < 2 else 0)
        c.rect(ox + sx, sy, 10, 2, BJ.STOOL_RED)
        c.hline(ox + sx, sy, 10, BJ.STOOL_HI)
        c.hline(ox + sx, sy + 1, 10, BJ.STOOL_DARK)
        c.set(ox + sx - 1, sy, P.VOID)
        c.set(ox + sx + 10, sy, P.VOID)
    # Top stool surface + oval finger carry hole
    c.hline(ox + 5, 1, 8, BJ.STOOL_HI)
    c.hline(ox + 7, 2, 4, P.VOID)
    return c


# =============================================================================
# 3. FLIGHT PICKUPS (36x12 RGBA, 3 frames of 12x12)
#    0: warm soy milk cup with straw
#    1: Beijing transit / subway one-day pass card (blue/gold accent)
#    2: mini candied tanghulu skewer (red/amber glow)
# =============================================================================

def make_flight_pickup() -> Canvas:
    c = Canvas(36, 12)
    pal = {
        "W": P.WHITE,
        "M": BJ.SOY_MILK,
        "U": BJ.SOY_CUP,
        "u": BJ.SOY_CUP_DK,
        "S": BJ.SOY_SLEEVE,
        "R": BJ.STRAW_RED,
        "B": BJ.CARD_BLUE,
        "b": BJ.CARD_BLUE_LT,
        "D": BJ.CARD_BLUE_DK,
        "G": BJ.CARD_GOLD,
        "g": BJ.CARD_GOLD_HI,
        "H": BJ.HAW_RED,
        "h": BJ.HAW_HI,
        "A": BJ.HAW_GLOW,
        "d": BJ.HAW_DARK,
        "K": BJ.BAMBOO,
        "k": BJ.STAMP_WOOD_DK,
    }
    soy_milk = [
        ".......RW...",
        "....W.WR....",
        "......RW.W..",
        "..WWWWWWWW..",
        "..WMMMMMMW..",
        "..UUUUUUUU..",
        "..USSSSSSU..",
        "..USMMMMSU..",
        "..uSSSSSSu..",
        "...UUUUUU...",
        "...uUUUUu...",
        "....uuuu....",
    ]
    subway_pass = [
        "............",
        ".DDDDDDDDDD.",
        "DbbGGGGGGbbD",
        "DBBBBBBBBBBD",
        "DBgG.WW.bBBD",
        "DBGGWWWWBBBD",
        "DBBB.bb.BBBD",
        "DBBBBBBBBggD",
        "DGGGGGGGGGGD",
        ".DDDDDDDDDD.",
        "............",
        "............",
    ]
    tanghulu = [
        "........A.K.",
        ".......hHHk.",
        "......AWHH..",
        ".....hHHdA..",
        "....AWHH.k..",
        "...hHHd.....",
        "..AWHH......",
        ".k.HHd......",
        "..k.A.......",
        ".k..........",
        "k...........",
        "............",
    ]
    _stamp_map(c, 0, 0, soy_milk, pal)
    _stamp_map(c, 12, 0, subway_pass, pal)
    _stamp_map(c, 24, 0, tanghulu, pal)
    return c


# =============================================================================
# 4. BEIJING SWALLOW KITE WINGS (36x22 RGBA each, facing right)
#    flight-coat-wing.png: Broad classic blue/red/gold Shayan swallow kite
#    flight-paper-plane.png: Sleek swept crimson/blue/gold swallow dart kite
# =============================================================================

def make_flight_coat_wing() -> Canvas:
    c = Canvas(36, 22)
    pal = {
        "O": BJ.KITE_OUT,
        "P": BJ.KITE_PAPER,
        "p": BJ.KITE_PAPER_SH,
        "B": BJ.KITE_BLUE,
        "b": BJ.KITE_BLUE_HI,
        "d": BJ.KITE_BLUE_DK,
        "R": BJ.KITE_RED,
        "r": BJ.KITE_RED_HI,
        "G": BJ.KITE_GOLD,
        "g": BJ.KITE_GOLD_HI,
        "S": BJ.KITE_SPAR,
    }
    rows = [
        "....................................",
        "........OOOOO.......................",
        "......OObbBBBOO.....................",
        "....OOBBRRRBBbBO....................",
        "...OBBrrGGGrrBBbO...................",
        "..OBBBRPPPPPPRBBbO..................",
        ".OBBddPPPPPPPRRBBbO...OOOOO.........",
        ".OBdPPPPPPPPPPPRBBbOOObbBBBOO.......",
        "..OOdpPGGGPPPPRRBBBBBRRRrBBbOO......",
        "....OOppGGPPPPRRSSSSRRRGGrrBBbOO....",
        "......OOSPPPPPPSSSSSSSRPPPRRBBbO....",
        ".......OOSPPPPPSSSSSRRRPPPPrrBBbO...",
        "......OBBSSPPPPRRRGGRRPPPPPPBBBBO...",
        ".....OBBBRRSPPPRRGgRRPPPPPPBBOOO....",
        "....OBBBdRRSBPPPRRRRBBBBBBBOO.......",
        "...OBBBd..OOBBBOOBBBdOOOOOO.........",
        "..OBBdO.....OOO...OBBdO.............",
        "..OOO..............OObO.............",
        "....................OOO.............",
        "....................................",
        "....................................",
        "....................................",
    ]
    _stamp_map(c, 0, 0, rows, pal)
    return c


def make_flight_paper_plane() -> Canvas:
    c = Canvas(36, 22)
    pal = {
        "O": BJ.KITE_OUT,
        "P": BJ.KITE_PAPER,
        "p": BJ.KITE_PAPER_SH,
        "B": BJ.KITE_BLUE,
        "b": BJ.KITE_BLUE_HI,
        "d": BJ.KITE_BLUE_DK,
        "R": BJ.KITE_RED,
        "r": BJ.KITE_RED_HI,
        "G": BJ.KITE_GOLD,
        "g": BJ.KITE_GOLD_HI,
        "S": BJ.KITE_SPAR,
    }
    rows = [
        "....................................",
        "....................................",
        ".............................OO.....",
        "...........................OObOO....",
        ".........................OOBBRrO....",
        ".......................OOBBRRGrO....",
        ".....................OOBBRRRGPrO....",
        "...................OOBBRRRPPPrO.....",
        "................OOOBBRRRPPPPPrO.....",
        ".............OOBBBRRRRPPPPPPPrO.....",
        ".........OOOBBBRRRGGPPPPPSSSPPO.....",
        "......OOOBBBbRRRGgGGPPPPSSSSPPO.....",
        "..OOOOBBBBBbRRRRGGPPPPPPPPPPPO......",
        ".ObbBBRRRRRPPPPPPPPPBBBBBBbOO.......",
        "..OOBBBRRRRSSSSSSBBBBdOOOOO.........",
        "....OOdBBBRRBBBBBdOOO...............",
        "......OOBBBBddOOOO..................",
        ".....OObBBdOO.......................",
        "....OOBdOO..........................",
        "....OOO.............................",
        "....................................",
        "....................................",
    ]
    _stamp_map(c, 0, 0, rows, pal)
    return c


# =============================================================================
# 5. SEAMLESS PARALLAX SKYLINES (neutral mid-grey/slate for theme tinting!)
#    background-trimmed.png: 480x48 RGBA (Western Hills + Guomao CBD landmarks)
#    midground1-trimmed.png: 480x97 RGBA (Hutong roofs, paifang, solar heaters)
#    midground2-trimmed.png: 480x97 RGBA (Denser siheyuan eaves, AC units, grids)
# =============================================================================

def _draw_wrapped_rect(c: Canvas, x: int, y: int, w: int, h: int, col: RGBA) -> None:
    width = c.width
    for yy in range(max(0, y), min(c.height, y + h)):
        for dx in range(w):
            c.set((x + dx) % width, yy, col)


def _draw_wrapped_hline(c: Canvas, x: int, y: int, length: int, col: RGBA) -> None:
    width = c.width
    if 0 <= y < c.height:
        for dx in range(length):
            c.set((x + dx) % width, y, col)


def _draw_wrapped_vline(c: Canvas, x: int, y: int, length: int, col: RGBA) -> None:
    xx = x % c.width
    c.vline(xx, y, length, col)


def _draw_citic_zun(c: Canvas, cx: int, base_y: int, h: int, col: RGBA) -> None:
    """CITIC Tower (中国尊): iconic curved-waist hourglass supertall silhouette."""
    width = c.width
    hi = shade(col, 18)
    sh = shade(col, -14)
    for dy in range(h):
        t = dy / max(1, h - 1)  # 0 at top, 1 at base
        # Narrow waist near t=0.42, wider flare at base (t=1) and top (t=0).
        waist = (t - 0.42) ** 2
        half_w = 4.2 + waist * 10.5
        if t < 0.08:
            half_w -= (0.08 - t) * 14.0
        hw = max(3, int(round(half_w)))
        yy = base_y - h + dy
        for dx in range(-hw, hw + 1):
            xx = (cx + dx) % width
            if dx == -hw:
                c.set(xx, yy, hi)
            elif dx == hw:
                c.set(xx, yy, sh)
            else:
                c.set(xx, yy, col)
        # Subtle curved curtain-wall ribs
        if dy % 4 == 0 and hw >= 4:
            for dx in range(-hw + 2, hw - 1, 3):
                c.set((cx + dx) % width, yy, with_alpha(P.BRIGHT, 48))
    _draw_wrapped_hline(c, cx - 5, base_y - h, 11, shade(col, 24))


def _draw_cctv_tower(c: Canvas, cx: int, base_y: int, col: RGBA) -> None:
    """CCTV Headquarters (央视大楼): cantilevered architectural loop silhouette."""
    width = c.width
    hi = shade(col, 16)
    sh = shade(col, -14)
    h = 28
    # Two slanted legs leaning toward each other + overhanging top bridge & podium
    for dy in range(h):
        yy = base_y - dy
        t = dy / max(1, h - 1)
        # Left leaning leg
        lx0 = int(round(-13 + t * 5))
        lx1 = int(round(-6 + t * 4))
        # Right leaning leg
        rx0 = int(round(4 - t * 2))
        rx1 = int(round(12 - t * 3))
        if dy >= 21:
            # Solid overhanging top horizontal link bridge
            for dx in range(-9, 10):
                xx = (cx + dx) % width
                c.set(xx, yy, hi if dy == h - 1 else col)
            c.set((cx - 9) % width, yy, hi)
            c.set((cx + 9) % width, yy, sh)
        elif dy <= 4:
            # Solid lower podium linking base
            for dx in range(-13, 13):
                c.set((cx + dx) % width, yy, col)
        else:
            for dx in range(lx0, lx1 + 1):
                xx = (cx + dx) % width
                c.set(xx, yy, hi if dx == lx0 else (sh if dx == lx1 else col))
            for dx in range(rx0, rx1 + 1):
                xx = (cx + dx) % width
                c.set(xx, yy, hi if dx == rx0 else (sh if dx == rx1 else col))
        # Subtle diagrid glint lines
        if dy % 3 == 0:
            c.set((cx + lx0 + 2) % width, yy, with_alpha(P.BRIGHT, 46))
            c.set((cx + rx0 + 2) % width, yy, with_alpha(P.BRIGHT, 46))


def _draw_central_tv_tower(c: Canvas, cx: int, base_y: int, col: RGBA) -> None:
    """Central Radio & TV Tower (中央电视塔): slim tapered spire + pod + needle."""
    hi = shade(col, 18)
    # Tapered shaft
    for dy in range(28):
        hw = 3 if dy < 6 else (2 if dy < 16 else 1)
        _draw_wrapped_rect(c, cx - hw, base_y - dy, hw * 2 + 1, 1, col)
        c.set((cx - hw) % c.width, base_y - dy, hi)
    # Observation saucer pod
    _draw_wrapped_rect(c, cx - 4, base_y - 29, 9, 3, shade(col, 8))
    _draw_wrapped_hline(c, cx - 3, base_y - 30, 7, hi)
    _draw_wrapped_hline(c, cx - 5, base_y - 28, 11, shade(col, -12))
    # Upper lantern & antenna needle
    _draw_wrapped_rect(c, cx - 1, base_y - 34, 3, 4, col)
    _draw_wrapped_vline(c, cx, base_y - 43, 9, shade(col, 20))


def make_beijing_background() -> Canvas:
    width, height = 480, 48
    c = Canvas(width, height)
    rng = random.Random(202601)

    # 1. Subtle distant Western Hills (西山) contour — fully periodic across 480px!
    hill_col = shade(BG_SKYLINE_BASE, 10)
    hill_edge = shade(BG_SKYLINE_BASE, 20)
    for x in range(width):
        a = (x / width) * math.pi * 2.0
        ridge = (
            12.0
            + math.sin(a * 1.0 + 0.4) * 5.2
            + math.sin(a * 3.0 + 1.8) * 2.6
            + math.sin(a * 7.0 + 0.7) * 1.2
        )
        top = int(round(height - 10 - ridge))
        for y in range(max(0, top), height):
            c.set(x, y, hill_edge if y == top else hill_col)

    # 2. Supporting distant CBD blocks wrapped seamlessly modulo width
    x = 0
    while x < width:
        bw = rng.randint(12, 24)
        bh = rng.randint(12, 28)
        top = height - bh
        body_col = shade(BG_SKYLINE_BASE, rng.randint(-10, 6))
        _draw_wrapped_rect(c, x, top, bw, bh, body_col)
        _draw_wrapped_hline(c, x, top, bw, shade(body_col, 16))
        _draw_wrapped_vline(c, x, top, bh, shade(body_col, 8))
        _draw_wrapped_vline(c, x + bw - 1, top, bh, shade(body_col, -12))
        # Sparse subtle windows
        for wy in range(top + 3, height - 8, 4):
            for wx in range(x + 2, x + bw - 2, 3):
                if hash2d(wx, wy, 41) % 7 == 0:
                    c.set(wx % width, wy, with_alpha(P.BRIGHT, 56))
        x += bw + (0 if rng.random() < 0.45 else rng.randint(2, 6))

    # 3. Iconic Beijing landmarks spaced harmoniously across the 480px panorama!
    # Left-mid: Central TV Tower
    _draw_central_tv_tower(c, 84, height - 1, shade(BG_SKYLINE_BASE, -6))
    # Center: Guomao CBD supertalls — CITIC Tower "Zun" + CCTV Loop
    _draw_citic_zun(c, 224, height - 1, 41, shade(BG_SKYLINE_BASE, -8))
    _draw_cctv_tower(c, 266, height - 1, shade(BG_SKYLINE_BASE, -10))
    # Secondary China World-style stepped spire flanking Zun
    _draw_wrapped_rect(c, 198, height - 32, 14, 32, shade(BG_SKYLINE_BASE, -3))
    _draw_wrapped_hline(c, 198, height - 32, 14, shade(BG_SKYLINE_BASE, 16))
    _draw_wrapped_rect(c, 201, height - 36, 8, 4, shade(BG_SKYLINE_BASE, 4))
    _draw_wrapped_vline(c, 205, height - 41, 5, shade(BG_SKYLINE_BASE, 18))
    # Right side echo silhouette so tile repeats feel balanced without cloning
    _draw_citic_zun(c, 398, height - 1, 35, shade(BG_SKYLINE_BASE, -4))
    _draw_wrapped_rect(c, 424, height - 26, 16, 26, shade(BG_SKYLINE_BASE, -7))
    _draw_wrapped_hline(c, 424, height - 26, 16, shade(BG_SKYLINE_BASE, 14))

    # Bottom gradient blend straight into exact BG_SKYLINE_BASE -> zero seam!
    fade_h = 8
    for yy in range(fade_h):
        t = yy / max(1, fade_h - 1)
        y = height - fade_h + yy
        for xx in range(width):
            cur = c.px[xx, y]
            if cur[3] > 0:
                c.px[xx, y] = lerp_color(cur, BG_SKYLINE_BASE, t * t)
            elif yy >= fade_h - 2:
                c.px[xx, y] = BG_SKYLINE_BASE
    for xx in range(width):
        c.px[xx, height - 1] = BG_SKYLINE_BASE
    return c


def _draw_hutong_roof(c: Canvas, x: int, top_y: int, w: int, h: int, body_col: RGBA,
                      upturned: bool = True, ridge_bright: int = 16) -> None:
    """Siheyuan / hutong pitched grey-tile roof with upturned eaves (飞檐)."""
    width = c.width
    roof_h = max(6, min(11, h // 4))
    roof_col = shade(body_col, -12)
    tile_hi = shade(body_col, 8)
    edge_hi = shade(body_col, ridge_bright)

    # Courtyard wall body
    _draw_wrapped_rect(c, x, top_y + roof_h, w, h - roof_h, body_col)
    _draw_wrapped_vline(c, x, top_y + roof_h, h - roof_h, shade(body_col, 8))
    _draw_wrapped_vline(c, x + w - 1, top_y + roof_h, h - roof_h, shade(body_col, -12))
    # Subtle grey brick horizontal courses on courtyard wall
    for wy in range(top_y + roof_h + 5, c.height - 12, 6):
        _draw_wrapped_hline(c, x + 1, wy, max(1, w - 2), shade(body_col, -6))

    # Pitched sloping tile roof
    for ry in range(roof_h):
        t = ry / max(1, roof_h - 1)
        inset = int(round((1.0 - t) * min(8, w * 0.24)))
        row_w = max(2, w - inset * 2)
        yy = top_y + ry
        _draw_wrapped_hline(c, x + inset, yy, row_w, roof_col)
        # Vertical corrugated roof tile lines
        for rx in range(x + inset + 1, x + inset + row_w - 1, 3):
            c.set(rx % width, yy, tile_hi)
    # Main top ridge beam (正脊)
    inset_top = int(round(min(8, w * 0.24)))
    _draw_wrapped_hline(c, x + inset_top, top_y, max(2, w - inset_top * 2), edge_hi)
    # Ridge ornament finials
    c.set((x + inset_top) % width, top_y - 1, edge_hi)
    c.set((x + w - inset_top - 1) % width, top_y - 1, edge_hi)

    if upturned:
        # Classic curved flying eaves (飞檐) flicking upward at both corners!
        _draw_wrapped_hline(c, x - 3, top_y + roof_h - 1, 4, edge_hi)
        c.set((x - 4) % width, top_y + roof_h - 2, edge_hi)
        c.set((x - 5) % width, top_y + roof_h - 3, shade(body_col, 20))
        _draw_wrapped_hline(c, x + w - 1, top_y + roof_h - 1, 4, edge_hi)
        c.set((x + w + 3) % width, top_y + roof_h - 2, edge_hi)
        c.set((x + w + 4) % width, top_y + roof_h - 3, shade(body_col, 20))
    else:
        _draw_wrapped_hline(c, x - 1, top_y + roof_h - 1, w + 2, shade(body_col, 10))


def _draw_paifang_roof(c: Canvas, cx: int, base_y: int, col: RGBA) -> None:
    """Traditional Beijing archway (牌楼) multi-tier upturned roofline silhouette."""
    hi = shade(col, 20)
    dark = shade(col, -16)
    # Two outer pillars + two inner pillars
    for px in (-18, -8, 8, 18):
        _draw_wrapped_rect(c, cx + px - 1, base_y - 42, 3, 42, dark)
        _draw_wrapped_vline(c, cx + px - 1, base_y - 42, 42, shade(col, -4))
    # Crossbeam lintel
    _draw_wrapped_rect(c, cx - 22, base_y - 36, 45, 5, col)
    _draw_wrapped_hline(c, cx - 22, base_y - 36, 45, hi)
    # Side lower wing roofs
    for side_x in (cx - 24, cx + 10):
        _draw_wrapped_rect(c, side_x, base_y - 44, 15, 4, dark)
        _draw_wrapped_hline(c, side_x - 2, base_y - 41, 19, hi)
        c.set((side_x - 3) % c.width, base_y - 42, hi)
        c.set((side_x + 17) % c.width, base_y - 42, hi)
    # Tall central tiered roof with sharp upturned flying eaves!
    _draw_wrapped_rect(c, cx - 13, base_y - 54, 27, 6, dark)
    _draw_wrapped_hline(c, cx - 10, base_y - 55, 21, hi)
    _draw_wrapped_hline(c, cx - 16, base_y - 49, 33, hi)
    c.set((cx - 17) % c.width, base_y - 50, hi)
    c.set((cx - 18) % c.width, base_y - 51, hi)
    c.set((cx + 17) % c.width, base_y - 50, hi)
    c.set((cx + 18) % c.width, base_y - 51, hi)
    # Tiny central plaque
    _draw_wrapped_rect(c, cx - 5, base_y - 48, 11, 5, shade(col, 6))
    _draw_wrapped_hline(c, cx - 4, base_y - 46, 9, with_alpha(P.BRIGHT, 90))


def _draw_solar_heater(c: Canvas, x: int, roof_y: int, col: RGBA) -> None:
    """Iconic Beijing rooftop solar water heater (太阳能热水器)."""
    # Horizontal insulated water tank
    _draw_wrapped_rect(c, x + 2, roof_y - 9, 8, 3, shade(col, 24))
    _draw_wrapped_hline(c, x + 2, roof_y - 9, 8, shade(col, 34))
    # Angled dark vacuum-tube collector frame + struts
    for i in range(6):
        c.set((x + 1 + i) % c.width, roof_y - 6 + (i // 2), shade(col, -20))
        c.set((x + 2 + i) % c.width, roof_y - 6 + (i // 2), shade(col, -8))
    _draw_wrapped_vline(c, x + 8, roof_y - 6, 6, shade(col, -12))
    _draw_wrapped_vline(c, x + 2, roof_y - 3, 3, shade(col, -12))


def _draw_ac_unit(c: Canvas, x: int, roof_y: int, col: RGBA) -> None:
    _draw_wrapped_rect(c, x, roof_y - 5, 6, 5, shade(col, 12))
    _draw_wrapped_hline(c, x, roof_y - 5, 6, shade(col, 24))
    c.set((x + 2) % c.width, roof_y - 3, shade(col, -18))
    c.set((x + 3) % c.width, roof_y - 3, shade(col, -18))
    c.set((x + 2) % c.width, roof_y - 2, shade(col, -18))


def make_beijing_midground(seed: int, paifang_xs: tuple[int, ...], window_alpha: int) -> Canvas:
    width, height = 480, 97
    c = Canvas(width, height)
    rng = random.Random(seed)

    # Back taller residential/modern blocks wrapped seamlessly across x=0/x=479!
    # Start offset negative so one block cleanly spans the periodic wrap boundary.
    x = -12
    while x < width - 12:
        bw = rng.randint(26, 46)
        if x + bw > width - 12:
            bw = (width - 12) - x
        if bw < 16:
            break
        bh = rng.randint(44, 78)
        top = height - bh
        body_col = shade(MID_SKYLINE_BASE, rng.randint(-10, 10))
        _draw_wrapped_rect(c, x, top, bw, bh, body_col)
        _draw_wrapped_hline(c, x, top, bw, shade(body_col, 16))
        _draw_wrapped_vline(c, x, top, bh, shade(body_col, 8))
        _draw_wrapped_vline(c, x + bw - 1, top, bh, shade(body_col, -12))
        # Subtle parapet ledge (same width as body so no stray edge pixels at wrap)
        _draw_wrapped_hline(c, x, top + 1, bw, shade(body_col, 6))

        # Rooftop solar water heaters & AC boxes peeking above flat Beijing roofs!
        if bw >= 26 and top > 12 and rng.random() < 0.72:
            _draw_solar_heater(c, x + 4, top, body_col)
        if bw >= 30 and top > 8 and rng.random() < 0.78:
            _draw_ac_unit(c, x + bw - 10, top, body_col)
        if bw >= 38 and top > 10 and rng.random() < 0.5:
            _draw_solar_heater(c, x + bw // 2 - 4, top, body_col)

        # Neutral small window grids (cool slate/pale alpha so all 7 themes tint cleanly!)
        win_lit = with_alpha(P.BRIGHT, window_alpha)
        win_dim = with_alpha(P.DEEP, int(window_alpha * 0.78))
        for wy in range(top + 6, height - 16, 6):
            if rng.random() < 0.25:
                continue
            for wx in range(x + 3, x + bw - 4, 4):
                roll = hash2d(wx, wy, seed) % 10
                if roll == 0:
                    _draw_wrapped_rect(c, wx, wy, 2, 3, win_lit)
                elif roll in (1, 2):
                    _draw_wrapped_rect(c, wx, wy, 2, 2, win_dim)
        x += bw + rng.randint(0, 3)

    # Traditional Paifang archway (牌楼) silhouettes integrated mid-layer
    for pfx in paifang_xs:
        _draw_paifang_roof(c, pfx, height - 1, shade(MID_SKYLINE_BASE, -6))

    # Front continuous band of hutong pitched tiled roofs spanning the wrap seam!
    hx = -10
    while hx < width - 10:
        hw = rng.randint(24, 44)
        if hx + hw > width - 10:
            hw = (width - 10) - hx
        if hw < 18:
            break
        hh = rng.randint(24, 44)
        htop = height - hh
        hcol = shade(MID_SKYLINE_BASE, rng.randint(-12, 4))
        _draw_hutong_roof(c, hx, htop, hw, hh, hcol, upturned=(rng.random() < 0.75))
        # Subtle courtyard moon-gate or recessed dark doorway / small lit lattice windows
        if hw >= 26 and hh >= 28:
            door_x = hx + hw // 2 - 3
            door_y = height - 18
            _draw_wrapped_rect(c, door_x, door_y, 6, 8, shade(hcol, -18))
            _draw_wrapped_hline(c, door_x - 1, door_y, 8, shade(hcol, 14))
            # Small glowing window lattice flanking gate
            if hash2d(hx, seed, 9) % 2 == 0:
                _draw_wrapped_rect(c, door_x - 6, door_y + 2, 3, 3, with_alpha(P.BRIGHT, window_alpha))
            if hash2d(hx, seed, 19) % 2 == 0:
                _draw_wrapped_rect(c, door_x + 9, door_y + 2, 3, 3, with_alpha(P.BRIGHT, window_alpha))
        hx += hw + rng.randint(0, 2)

    # Bottom gradient blend straight into exact MID_SKYLINE_BASE -> zero seam!
    fade_h = 12
    for yy in range(fade_h):
        t = yy / max(1, fade_h - 1)
        y = height - fade_h + yy
        for xx in range(width):
            cur = c.px[xx, y]
            if cur[3] > 0:
                c.px[xx, y] = lerp_color(cur, MID_SKYLINE_BASE, t * t)
            elif yy >= fade_h - 2:
                c.px[xx, y] = MID_SKYLINE_BASE
    for xx in range(width):
        c.px[xx, height - 1] = MID_SKYLINE_BASE
    return c


# =============================================================================
# 6. BEIJING PIGEON WITH TAIL WHISTLE (dove.png, 40x10 RGBA, 4 frames of 10x10)
#    0..2: flying (wings high / mid / low)    3: perched idle
# =============================================================================

def make_dove() -> Canvas:
    c = Canvas(40, 10)
    # 0: wings high
    c.capsule(3.5, 5.8, 7.2, 5.8, 1.15, BJ.PIGEON_BODY)
    c.set(2, 5, BJ.PIGEON_TAIL)
    c.set(1, 5, BJ.WHISTLE)  # tiny tail whistle (鸽哨)!
    c.set(8, 5, P.WHITE)
    c.set(9, 5, P.DARK)
    c.line(4, 5, 2, 1, BJ.PIGEON_BODY)
    c.line(5, 5, 4, 1, BJ.PIGEON_WING)
    c.line(6, 5, 7, 2, BJ.PIGEON_BAR)
    c.set(3, 3, BJ.PIGEON_BAR)
    # 1: wings mid
    ox = 10
    c.capsule(ox + 3.5, 5.5, ox + 7.2, 5.5, 1.15, BJ.PIGEON_BODY)
    c.set(ox + 2, 5, BJ.PIGEON_TAIL)
    c.set(ox + 1, 4, BJ.WHISTLE)
    c.set(ox + 8, 5, P.WHITE)
    c.set(ox + 9, 5, P.DARK)
    c.line(ox + 4, 5, ox + 1, 5, BJ.PIGEON_WING)
    c.line(ox + 5, 5, ox + 2, 6, BJ.PIGEON_BAR)
    # 2: wings low
    ox = 20
    c.capsule(ox + 3.5, 4.8, ox + 7.2, 4.8, 1.15, BJ.PIGEON_BODY)
    c.set(ox + 2, 5, BJ.PIGEON_TAIL)
    c.set(ox + 1, 4, BJ.WHISTLE)
    c.set(ox + 8, 4, P.WHITE)
    c.set(ox + 9, 4, P.DARK)
    c.line(ox + 4, 5, ox + 2, 8, BJ.PIGEON_WING)
    c.line(ox + 6, 5, ox + 5, 9, BJ.PIGEON_BAR)
    # 3: perched idle (feet at row 9)
    ox = 30
    c.capsule(ox + 3.2, 6.2, ox + 6.6, 6.2, 1.35, BJ.PIGEON_BODY)
    c.line(ox + 1, 4, ox + 3, 6, BJ.PIGEON_TAIL)
    c.set(ox + 1, 3, BJ.WHISTLE)  # tiny tail whistle sitting on tail
    c.set(ox + 4, 6, BJ.PIGEON_BAR)
    c.set(ox + 5, 6, BJ.PIGEON_WING)
    c.circle(ox + 7.2, 4.8, 1.25, BJ.PIGEON_BODY)
    c.set(ox + 8, 4, P.WHITE)
    c.set(ox + 9, 5, P.DARK)
    c.set(ox + 4, 8, P.SHADOW)
    c.set(ox + 6, 8, P.SHADOW)
    c.set(ox + 4, 9, P.SHADOW)
    c.set(ox + 6, 9, P.SHADOW)
    return c


# =============================================================================
# 7. GIANT CRIMSON "加班" OFFICE RUBBER STAMP (bomb.png, 40x80 RGBA)
#    Top cell (0..39): falling wooden-handled red chop block with speed lines
#    Bottom cell (40..79): slammed, cracked stamp bursting crimson ink & dust
# =============================================================================

def _draw_chop_block(c: Canvas, oy: int, y_shift: int, cracked: bool) -> None:
    """Draw a giant heavy Beijing office rubber stamp chop block."""
    # Turned wooden knob handle on top
    c.circle(20.0, oy + 7 + y_shift, 4.6, BJ.STAMP_WOOD_DK)
    c.circle(19.5, oy + 6.5 + y_shift, 3.6, BJ.STAMP_WOOD)
    c.circle(18.5, oy + 5.5 + y_shift, 1.8, BJ.STAMP_WOOD_HI)
    # Tapered handle neck + brass collar band
    c.polygon([
        (16, oy + 10 + y_shift), (24, oy + 10 + y_shift),
        (23, oy + 15 + y_shift), (17, oy + 15 + y_shift),
    ], BJ.STAMP_WOOD_DK)
    c.rect(17, oy + 10 + y_shift, 5, 5, BJ.STAMP_WOOD)
    c.vline(17, oy + 10 + y_shift, 5, BJ.STAMP_WOOD_HI)
    c.hline(16, oy + 14 + y_shift, 8, BJ.STAMP_BRASS)

    # Heavy beveled wooden shoulder base
    c.polygon([
        (10, oy + 15 + y_shift), (30, oy + 15 + y_shift),
        (34, oy + 20 + y_shift), (6, oy + 20 + y_shift),
    ], BJ.STAMP_WOOD_DK)
    c.polygon([
        (11, oy + 16 + y_shift), (29, oy + 16 + y_shift),
        (32, oy + 19 + y_shift), (8, oy + 19 + y_shift),
    ], BJ.STAMP_WOOD)
    c.hline(11, oy + 16 + y_shift, 18, BJ.STAMP_WOOD_HI)

    # Massive carved crimson rubber chop body!
    c.rect(6, oy + 20 + y_shift, 28, 10, BJ.STAMP_RED_DK)
    c.rect(7, oy + 21 + y_shift, 26, 7, BJ.STAMP_RED)
    c.hline(7, oy + 21 + y_shift, 26, BJ.STAMP_RED_HI)
    c.hline(6, oy + 29 + y_shift, 28, P.VOID)

    # Stylized crisp seal glyph marks for "加班" on the front face!
    # Left glyph ("加": 力 + 口)
    gx = 10
    gy = oy + 22 + y_shift
    c.hline(gx, gy + 1, 3, P.WHITE)
    c.vline(gx + 1, gy, 5, P.WHITE)
    c.vline(gx + 3, gy + 1, 4, P.WHITE)
    c.stroke_rect(gx + 5, gy + 1, 3, 4, P.WHITE)
    # Right glyph ("班": 王 + 丨 + 王) with 1px breathing room
    gx2 = 20
    c.hline(gx2, gy, 3, P.WHITE)
    c.hline(gx2, gy + 2, 3, P.WHITE)
    c.hline(gx2, gy + 4, 3, P.WHITE)
    c.vline(gx2 + 1, gy, 5, P.WHITE)
    c.vline(gx2 + 4, gy, 5, P.WHITE)
    c.hline(gx2 + 6, gy, 3, P.WHITE)
    c.hline(gx2 + 6, gy + 2, 3, P.WHITE)
    c.hline(gx2 + 6, gy + 4, 3, P.WHITE)
    c.vline(gx2 + 7, gy, 5, P.WHITE)

    # Thick dripping crimson ink pad rim peeking from bottom face
    c.hline(6, oy + 28 + y_shift, 28, BJ.STAMP_RED_HI)

    if cracked:
        # Jagged crack splitting the crimson chop & wood collar!
        c.line(18, oy + 11 + y_shift, 21, oy + 17 + y_shift, P.VOID)
        c.line(21, oy + 17 + y_shift, 17, oy + 23 + y_shift, P.VOID)
        c.line(17, oy + 23 + y_shift, 22, oy + 28 + y_shift, P.VOID)
        c.line(21, oy + 17 + y_shift, 26, oy + 21 + y_shift, P.WARN)
        c.set(18, oy + 22 + y_shift, P.EMBER)
        c.set(20, oy + 25 + y_shift, P.WARN)


def make_bomb() -> Canvas:
    c = Canvas(40, 80)

    # Row 0 (y=0..39): falling stamp with crisp vertical speed streaks
    c.vline(8, 2, 8, with_alpha(P.WHITE, 190))
    c.vline(12, 4, 7, with_alpha(P.WHITE, 150))
    c.vline(28, 3, 8, with_alpha(P.WHITE, 150))
    c.vline(32, 1, 9, with_alpha(P.WHITE, 190))
    _draw_chop_block(c, oy=0, y_shift=1, cracked=False)

    # Row 1 (y=40..79): slammed, cracked stamp sitting in crimson ink splatter & dust!
    c.dither_circle(20, 74, 14.0, with_alpha(P.DEEP, 150), 0.72)
    c.rect(4, 75, 32, 5, BJ.STAMP_INK)
    c.hline(3, 78, 34, BJ.STAMP_RED_DK)
    c.hline(6, 79, 28, P.VOID)
    # Flying crimson ink droplets
    for sx, sy in ((5, 68), (8, 63), (33, 66), (35, 71), (3, 73)):
        c.circle(sx, sy, 1.1, BJ.STAMP_RED_HI)
    _draw_chop_block(c, oy=40, y_shift=7, cracked=True)
    return c


# =============================================================================
# CATALOG, PREVIEW & CLI
# =============================================================================

def build_catalog() -> dict[str, Callable[[], Canvas]]:
    return {
        "player": lambda: make_player_stage(0),
        "player-stage1": lambda: make_player_stage(1),
        "player-stage2": lambda: make_player_stage(2),
        "player-stage3": lambda: make_player_stage(3),
        "player-stage4": lambda: make_player_stage(4),
        "obstacles": make_obstacles,
        "obstacles2": make_obstacles2,
        "flight-pickup": make_flight_pickup,
        "flight-coat-wing": make_flight_coat_wing,
        "flight-paper-plane": make_flight_paper_plane,
        "background-trimmed": make_beijing_background,
        "midground1-trimmed": lambda: make_beijing_midground(seed=202611, paifang_xs=(116, 356), window_alpha=82),
        "midground2-trimmed": lambda: make_beijing_midground(seed=202629, paifang_xs=(238,), window_alpha=106),
        "dove": make_dove,
        "bomb": make_bomb,
    }


def write_preview_sheets(out_dir: Path, preview_dir: Path) -> None:
    preview_dir.mkdir(parents=True, exist_ok=True)
    bg = (198, 204, 212, 255)

    # 1. Beijing commuter 5-stage contact sheet
    indices = [0, 3, 6, 10, 14, 17, 22, 28, 32]
    cell = 96
    sheet = Image.new("RGBA", (len(indices) * cell, 5 * cell), bg)
    for st in range(5):
        fname = "player.png" if st == 0 else f"player-stage{st}.png"
        pimg = Image.open(out_dir / fname).convert("RGBA")
        for col, idx in enumerate(indices):
            crop = pimg.crop((idx * 30, 0, (idx + 1) * 30, 30)).resize((cell - 6, cell - 6), Image.NEAREST)
            sheet.alpha_composite(crop, (col * cell + 3, st * cell + 3))
    sheet.save(preview_dir / "runner_beijing.png")

    # 2. Props, flight kites, pickups, pigeon & giant stamp
    props = Image.new("RGBA", (780, 300), bg)

    def paste_scaled(name: str, x: int, y: int, scale: int, crop: Tuple[int, int, int, int] | None = None) -> None:
        im = Image.open(out_dir / f"{name}.png").convert("RGBA")
        if crop:
            im = im.crop(crop)
        im = im.resize((im.width * scale, im.height * scale), Image.NEAREST)
        props.alpha_composite(im, (x, y))

    paste_scaled("obstacles", 16, 20, 4)
    paste_scaled("obstacles2", 340, 20, 4)
    paste_scaled("dove", 520, 32, 4)
    paste_scaled("flight-pickup", 16, 120, 4)
    paste_scaled("flight-coat-wing", 200, 110, 4)
    paste_scaled("flight-paper-plane", 380, 110, 4)
    paste_scaled("bomb", 560, 100, 2, crop=(0, 0, 40, 40))
    paste_scaled("bomb", 656, 100, 2, crop=(0, 40, 40, 80))
    props.save(preview_dir / "props_beijing.png")

    # 3. Seamless skyline tiled preview (2x horizontal repeat)
    sky = Image.new("RGBA", (960, 260), (204, 209, 216, 255))
    bg_s = Image.open(out_dir / "background-trimmed.png").convert("RGBA")
    m1 = Image.open(out_dir / "midground1-trimmed.png").convert("RGBA")
    m2 = Image.open(out_dir / "midground2-trimmed.png").convert("RGBA")
    sky.alpha_composite(bg_s, (0, 28))
    sky.alpha_composite(bg_s, (480, 28))
    sky.alpha_composite(m1, (0, 74))
    sky.alpha_composite(m1, (480, 74))
    sky.alpha_composite(m2, (0, 160))
    sky.alpha_composite(m2, (480, 160))
    sky.save(preview_dir / "skylines_beijing.png")


def main() -> None:
    parser = argparse.ArgumentParser(description="Generate original Beijing pixel-art pack for Verge.")
    parser.add_argument("--out", default="Assets/images/city/beijing", help="Output directory for PNGs")
    parser.add_argument("--preview", default="", help="Optional directory for contact-sheet previews")
    args = parser.parse_args()

    out_dir = Path(args.out)
    out_dir.mkdir(parents=True, exist_ok=True)
    cat = build_catalog()
    for name, fn in sorted(cat.items()):
        canvas = fn()
        canvas.save(out_dir / f"{name}.png")
    print(f"Generated {len(cat)} original Beijing PNGs in {out_dir}")

    if args.preview:
        pdir = Path(args.preview)
        write_preview_sheets(out_dir, pdir)
        print(f"Wrote preview sheets to {pdir}")


if __name__ == "__main__":
    main()
