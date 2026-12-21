#!/usr/bin/env python3
"""Deterministic generator for Verge's Wave 5A Tokyo (东京) original pixel-art pack.

Generates 15 original Tokyo-themed PNGs into Assets/images/city/tokyo/ matching
exact dimensions, RGBA mode, frame layouts, bottom alignment, seamless horizontal
tiling, and skyline luminance profiles of Assets/images/.

Reuses Canvas, P, _solve_ik, _lerp_loop, _stamp_map, run-cycle keyframes, and
base skyline RGBs directly from scripts/generate_art.py so Tokyo integrates
seamlessly into Verge and tints cleanly across themes.

Usage:
    python3 scripts/generate_city_tokyo.py
    python3 scripts/generate_city_tokyo.py --out Assets/images/city/tokyo
    python3 scripts/generate_city_tokyo.py --preview /tmp/verge-tokyo-preview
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
# TOKYO PALETTE
# Vibrant foreground hero/prop/pickup accents + neutral tint-friendly skylines.
# =============================================================================
class TY:
    # Classic Tokyo salaryman suit (crisp dark navy blazer + slacks)
    NAVY = (34, 46, 74, 255)
    NAVY_HI = (64, 82, 122, 255)
    NAVY_SH = (22, 30, 50, 255)
    NAVY_BACK = (18, 24, 40, 255)
    BUTTON = (196, 206, 224, 255)

    # White dress shirt & ribbed tank top
    SHIRT = (238, 242, 248, 255)
    SHIRT_HI = (250, 252, 255, 255)
    SHIRT_SH = (188, 196, 212, 255)
    TANK = (244, 246, 250, 255)
    TANK_RIB = (202, 210, 224, 255)

    # Blue / diagonal-striped tie
    TIE = (46, 98, 178, 255)
    TIE_HI = (84, 144, 222, 255)
    TIE_DK = (28, 60, 116, 255)
    TIE_STRIPE = (204, 228, 250, 255)

    # Commuter pass lanyard (IC-green strap + white/green pass holder)
    LANYARD = (48, 174, 96, 255)
    LANYARD_HI = (118, 222, 152, 255)
    PASS_CARD = (236, 248, 240, 255)
    PASS_BAND = (42, 158, 86, 255)

    # White konbini plastic bag (classic convenience store tricolor band)
    BAG = (244, 246, 250, 255)
    BAG_SH = (200, 208, 222, 255)
    BAG_DK = (158, 168, 184, 255)
    BAG_GREEN = (44, 164, 92, 255)
    BAG_ORANGE = (236, 128, 48, 255)
    BAG_BLUE = (48, 128, 204, 255)

    # Dress shoes & white socks
    SHOE = (24, 24, 28, 255)
    SHOE_HI = (104, 110, 124, 255)
    SHOE_BACK = (14, 14, 18, 255)
    SOCK = (238, 242, 248, 255)
    SOCK_SH = (190, 198, 212, 255)
    SOCK_BAND = (62, 74, 102, 255)

    # Skin, hair, glasses, sweat
    SKIN = (234, 198, 174, 255)
    SKIN_HI = (248, 224, 204, 255)
    SKIN_SH = (196, 158, 132, 255)
    HAIR = (26, 26, 32, 255)
    HAIR_HI = (64, 68, 84, 255)
    GLASSES = (228, 244, 254, 255)
    FRAME = (38, 42, 52, 255)
    SWEAT = (158, 222, 255, 255)
    SWEAT_HI = (226, 248, 255, 255)

    # Drink vending machine (自贩机)
    VEND_RED = (206, 46, 48, 255)
    VEND_RED_HI = (238, 92, 86, 255)
    VEND_RED_DK = (132, 24, 28, 255)
    VEND_WHITE = (240, 242, 246, 255)
    VEND_SH = (188, 196, 210, 255)
    VEND_GLOW = (222, 246, 255, 255)
    VEND_GLOW_DIM = (152, 194, 216, 255)
    VEND_SLOT = (28, 30, 38, 255)
    CAN_BLUE = (58, 152, 228, 255)
    CAN_GRN = (64, 186, 98, 255)
    CAN_YLW = (244, 196, 56, 255)
    CAN_PNK = (236, 108, 146, 255)

    # Wooden ramen lantern stand
    WOOD = (146, 98, 62, 255)
    WOOD_HI = (188, 138, 94, 255)
    WOOD_DK = (92, 58, 34, 255)
    NOREN = (186, 48, 44, 255)
    NOREN_DK = (122, 26, 26, 255)
    LANTERN = (238, 72, 46, 255)
    LANTERN_GLOW = (255, 192, 88, 255)
    LANTERN_CORE = (255, 238, 178, 255)
    LANTERN_RIB = (132, 28, 24, 255)

    # Orange/white traffic bollard
    BOLL_ORG = (236, 112, 34, 255)
    BOLL_ORG_HI = (252, 162, 86, 255)
    BOLL_ORG_DK = (164, 68, 16, 255)
    BOLL_WHT = (242, 244, 248, 255)
    BOLL_WHT_SH = (188, 194, 206, 255)
    RUBBER = (36, 38, 44, 255)
    RUBBER_HI = (68, 72, 82, 255)

    # Clear-umbrella rack
    METAL = (136, 144, 158, 255)
    METAL_HI = (202, 210, 222, 255)
    METAL_DK = (70, 76, 88, 255)
    UMB_VINYL = (202, 228, 244, 190)
    UMB_HI = (244, 250, 255, 235)
    UMB_EDGE = (134, 168, 194, 220)
    UMB_HANDLE = (232, 236, 242, 255)

    # Delivery bike rack & station gate
    BIKE_MINT = (82, 182, 158, 255)
    BIKE_MINT_HI = (142, 222, 202, 255)
    BIKE_MINT_DK = (44, 116, 98, 255)
    TIRE = (28, 30, 36, 255)
    GATE_BODY = (174, 182, 196, 255)
    GATE_HI = (224, 230, 240, 255)
    GATE_DK = (96, 104, 118, 255)
    GATE_FLAP = (224, 62, 62, 255)
    GATE_FLAP_HI = (252, 116, 112, 255)
    GATE_LED_GRN = (68, 226, 124, 255)
    GATE_LED_BLU = (82, 196, 252, 255)
    IC_PAD = (58, 158, 216, 255)
    IC_PAD_HI = (162, 228, 255, 255)

    # Pickups: onigiri, IC transit card, sakura badge
    RICE = (246, 246, 242, 255)
    RICE_SH = (208, 210, 214, 255)
    RICE_EDGE = (168, 174, 184, 255)
    NORI = (32, 42, 34, 255)
    NORI_HI = (56, 72, 58, 255)

    IC_SILVER = (204, 214, 224, 255)
    IC_SILVER_HI = (244, 248, 252, 255)
    IC_SILVER_DK = (128, 138, 152, 255)
    IC_GREEN = (56, 178, 78, 255)
    IC_GREEN_HI = (124, 224, 132, 255)
    IC_GREEN_DK = (30, 112, 48, 255)
    IC_GOLD = (232, 194, 88, 255)

    SAKURA = (248, 168, 194, 255)
    SAKURA_HI = (255, 220, 234, 255)
    SAKURA_MID = (236, 124, 162, 255)
    SAKURA_DK = (186, 76, 116, 255)
    SAKURA_CORE = (252, 218, 98, 255)

    # Origami paper crane glider wings (crisp white + sakura pink)
    CRANE_WHT = (246, 246, 250, 255)
    CRANE_HI = (255, 255, 255, 255)
    CRANE_SH = (204, 208, 224, 255)
    CRANE_DK = (158, 164, 184, 255)
    CRANE_PINK = (242, 138, 172, 255)
    CRANE_PINK_HI = (255, 196, 216, 255)
    CRANE_PINK_DK = (196, 86, 124, 255)

    # Bomb ("残業" red stamp block & glowing vending machine)
    STAMP_RED = (204, 38, 42, 255)
    STAMP_HI = (244, 88, 84, 255)
    STAMP_DK = (124, 20, 24, 255)
    SPARK = (255, 198, 72, 255)
    SPARK_HOT = (255, 242, 180, 255)

    # Restrained Tokyo skyline landmark tints (stay close to neutral base luminance)
    TOWER_RED = (164, 118, 120, 255)
    TOWER_WHT = (176, 178, 188, 255)
    FUJI_SNOW = (186, 190, 202, 255)
    FUJI_BODY = (122, 126, 144, 255)


# =============================================================================
# 1. TOKYO CLASSIC SALARYMAN (1140x30 RGBA, 38 frames of 30x30)
#    Stage 0: Navy blazer + white shirt + blue striped tie + lanyard + konbini bag
#             + loose memo papers + black dress shoes
#    Stage 1: Konbini bag & loose papers gone
#    Stage 2: Dress shoes gone (running in white crew socks)
#    Stage 3: Blazer off, crisp white shirt + flapping striped tie + lanyard
#    Stage 4: White ribbed tank top + barefoot + flying sweat
#    Frame layout: 0..15 run, 16..19 jump, 20..26 fall, 27..37 stumble (28 slide)
# =============================================================================

def _draw_tokyo_salaryman_frame(c: Canvas, ox: int, frame: int, stage: int) -> None:
    has_bag = (stage == 0)
    has_shoes = (stage <= 1)
    has_blazer = (stage <= 2)
    has_shirt = (stage <= 3)
    has_lanyard = (stage <= 3)

    thigh_l = 6.5
    shin_l = 6.5
    upper_arm_l = 4.6
    forearm_l = 4.5

    def draw_leg_ik(hx: float, hy: float, fx: float, fy: float,
                    is_front: bool, toe_pitch: float = 0.0) -> None:
        kx, ky, afx, afy = _solve_ik(hx, hy, fx, fy, thigh_l, shin_l, bend_dir=-1.0)
        pants = TY.NAVY if is_front else TY.NAVY_BACK
        c.capsule(ox + hx, hy, ox + kx, ky, 1.55, pants)
        c.capsule(ox + kx, ky, ox + afx, min(28.0, afy), 1.25, pants)
        if is_front:
            c.line(ox + hx + 0.9, hy, ox + kx + 0.9, ky, TY.NAVY_HI)
        fy_cl = min(28.5, afy)
        if has_shoes:
            sc = TY.SHOE if is_front else TY.SHOE_BACK
            tx = afx + 2.7
            ty = max(22.0, min(28.5, fy_cl + toe_pitch))
            c.capsule(ox + afx - 0.5, fy_cl, ox + tx, ty, 0.95, sc)
            if is_front:
                c.set(ox + int(round(afx + 1.4)), min(28, int(round(fy_cl - 0.4))), TY.SHOE_HI)
                c.set(ox + int(round(tx - 0.2)), min(28, int(round(ty - 0.3))), TY.SHOE_HI)
        elif stage <= 3:
            # Running in white crew socks!
            sock_c = TY.SOCK if is_front else TY.SOCK_SH
            c.capsule(ox + afx - 0.3, fy_cl, ox + afx + 2.3,
                      max(22.0, min(28.5, fy_cl + toe_pitch * 0.7)), 0.88, sock_c)
            c.set(ox + int(round(afx)), min(27, int(round(fy_cl - 1.1))), sock_c)
            if is_front:
                c.set(ox + int(round(afx - 0.2)), min(27, int(round(fy_cl - 1.5))), TY.SOCK_BAND)
        else:
            # Stage 4: barefoot!
            skin_c = TY.SKIN if is_front else TY.SKIN_SH
            c.capsule(ox + afx - 0.3, fy_cl, ox + afx + 2.2,
                      max(22.0, min(28.5, fy_cl + toe_pitch * 0.6)), 0.85, skin_c)
            c.set(ox + int(round(afx)), min(27, int(round(fy_cl - 1.0))), skin_c)
            if is_front:
                c.set(ox + int(round(afx + 2.1)), min(28, int(round(fy_cl))), TY.SKIN_HI)

    def draw_konbini_bag(hx: float, hy: float, sway: float) -> None:
        """Crisp white plastic konbini bag with tricolor stripe & handles."""
        bx = max(ox + 1, min(ox + 22, int(round(ox + hx - 3.0 + sway * 0.4))))
        by = max(2, min(21, int(round(hy + 1.0))))
        # Handles arching up to hand
        c.vline(bx + 1, by - 1, 2, TY.BAG_SH)
        c.vline(bx + 5, by - 1, 2, TY.BAG_SH)
        c.hline(bx + 2, by - 2, 3, TY.BAG)
        # Bag body with slight crinkly bulge
        c.rect(bx, by, 7, 7, TY.BAG_SH)
        c.rect(bx + 1, by + 1, 5, 5, TY.BAG)
        c.hline(bx + 1, by, 5, TY.BAG)
        c.vline(bx, by + 2, 4, TY.BAG)
        # Classic konbini tricolor horizontal stripe
        c.hline(bx + 1, by + 3, 5, TY.BAG_BLUE)
        c.hline(bx + 1, by + 4, 5, TY.BAG_GREEN)
        c.hline(bx + 1, by + 5, 5, TY.BAG_ORANGE)
        # Soft corner highlights
        c.set(bx + 1, by + 1, P.WHITE)
        c.set(bx + 5, by + 6, TY.BAG_DK)
        # Tiny loose white receipt / memo sheet fluttering behind bag on alternating frames
        if frame <= 15 or (20 <= frame <= 26):
            px = max(ox, bx - 3 - (frame % 2))
            py = max(2, by + (1 if frame % 3 == 0 else -1))
            c.set(px, py, P.WHITE)
            c.set(px + 1, py, TY.BAG)
            c.set(px + 1, py + 1, TY.BAG_SH)
            if frame % 2 == 0 and px - 1 >= ox:
                c.set(px - 1, py + 2, with_alpha(P.WHITE, 210))

    def draw_arm_ik(sx: float, sy: float, hx: float, hy: float,
                    is_front: bool, carry_bag: bool = False) -> None:
        ex, ey, ahx, ahy = _solve_ik(sx, sy, hx, hy, upper_arm_l, forearm_l, bend_dir=1.0)
        if has_blazer:
            sleeve = TY.NAVY if is_front else TY.NAVY_BACK
            cuff = TY.SHIRT if is_front else TY.SHIRT_SH
        elif has_shirt:
            sleeve = TY.SHIRT if is_front else TY.SHIRT_SH
            cuff = TY.SHIRT_SH
        else:
            sleeve = TY.SKIN if is_front else TY.SKIN_SH
            cuff = None

        c.capsule(ox + sx, sy, ox + ex, ey, 1.2, sleeve)
        c.capsule(ox + ex, ey, ox + ahx, ahy, 1.0, sleeve)
        if is_front and has_blazer:
            c.line(ox + sx + 0.6, sy, ox + ex + 0.6, ey, TY.NAVY_HI)
        if cuff is not None:
            c.set(ox + int(round(ahx * 0.78 + ex * 0.22)),
                  int(round(ahy * 0.78 + ey * 0.22)), cuff)
        c.circle(ox + ahx, ahy, 0.9, TY.SKIN if is_front else TY.SKIN_SH)
        if carry_bag:
            draw_konbini_bag(ahx, ahy, math.sin(frame * 0.65))

    def draw_blazer_hem(hx: float, hy: float, sx: float, sy: float,
                        wave: float, lift: float) -> None:
        """Crisp tailored navy blazer hem flowing snugly behind the waist."""
        if not has_blazer:
            return
        drape = min(1.2, max(0.0, lift * 0.25))
        hem_y = min(22.2, hy + 2.4 - drape * 0.35)
        back_x = hx - 2.1 - drape * 0.55 + math.sin(wave) * 0.35
        c.polygon([
            (ox + sx - 0.8, sy + 2.8),
            (ox + hx + 1.0, hy - 0.5),
            (ox + hx + 0.8, hem_y),
            (ox + back_x, hem_y - 0.2),
            (ox + hx - 1.5, hy + 0.6),
        ], TY.NAVY_SH)
        c.line(ox + hx - 0.9, hy + 0.2, ox + back_x, hem_y - 0.2, TY.NAVY_HI)

    def draw_tie_and_lanyard(hx: float, hy: float, sx: float, sy: float,
                             wave: float, flapping: bool) -> None:
        # Blue striped tie
        if flapping:
            # Stage 3: dynamic tie whipping back past neck/shoulder!
            flap = math.sin(wave) * 1.4
            c.line(ox + sx + 1.4, sy - 0.2, ox + sx + 0.2, sy + 1.4, TY.TIE)
            c.line(ox + sx + 0.2, sy + 1.4, ox + sx - 4.4, sy + 0.8 + flap, TY.TIE)
            c.line(ox + sx - 4.4, sy + 0.8 + flap, ox + sx - 6.6, sy + 2.0 + flap * 1.2, TY.TIE_DK)
            c.set(ox + int(round(sx - 2.2)), int(round(sy + 1.0 + flap * 0.5)), TY.TIE_STRIPE)
            c.set(ox + int(round(sx - 4.6)), int(round(sy + 1.2 + flap * 0.8)), TY.TIE_STRIPE)
            c.set(ox + int(round(sx - 1.0)), int(round(sy + 0.8 + flap * 0.3)), TY.TIE_HI)
        else:
            c.line(ox + sx + 1.8, sy + 0.1, ox + sx + 1.5, sy + 3.6, TY.TIE)
            c.set(ox + int(round(sx + 1.7)), int(round(sy + 1.2)), TY.TIE_STRIPE)
            c.set(ox + int(round(sx + 1.5)), int(round(sy + 2.6)), TY.TIE_STRIPE)

        # Green commuter pass lanyard & badge peeking over chest
        if has_lanyard:
            c.line(ox + sx - 0.6, sy - 0.6, ox + sx + 0.6, sy + 2.2, TY.LANYARD)
            c.line(ox + sx + 2.2, sy - 0.4, ox + sx + 0.8, sy + 2.2, TY.LANYARD_HI)
            px = ox + int(round(sx + 0.4))
            py = int(round(sy + 2.4))
            c.rect(px, py, 2, 2, TY.PASS_CARD)
            c.set(px, py, TY.PASS_BAND)

    def draw_torso(hx: float, hy: float, sx: float, sy: float, wave: float) -> None:
        dx, dy = sx - hx, sy - hy
        nx, ny = -dy, dx
        ln = max(1e-4, math.hypot(nx, ny))
        nx, ny = nx / ln, ny / ln

        if has_blazer:
            body_col = TY.NAVY
        elif has_shirt:
            body_col = TY.SHIRT
        else:
            body_col = TY.TANK

        c.polygon([
            (ox + sx + nx * 2.3, sy + ny * 2.3),
            (ox + sx - nx * 2.1, sy - ny * 2.1),
            (ox + hx - nx * 1.8, hy - ny * 1.8),
            (ox + hx + nx * 2.2, hy + ny * 2.2),
        ], body_col)
        c.circle(ox + (hx * 0.62 + sx * 0.38) + 1.2, (hy * 0.62 + sy * 0.38), 1.8, body_col)

        if has_blazer:
            # Crisp white shirt V-front & navy lapels + silver suit button
            c.line(ox + sx - 1.6, sy, ox + hx - 1.6, hy + 0.1, TY.NAVY_HI)
            c.polygon([
                (ox + sx + 0.9, sy - 0.5),
                (ox + sx + 2.4, sy - 0.4),
                (ox + sx + 1.5, sy + 3.6),
            ], TY.SHIRT)
            c.set(ox + int(round(hx + 1.4)), int(round(hy - 1.4)), TY.BUTTON)
            c.hline(ox + int(round(hx - 1.6)), int(round(hy + 0.6)), 4, P.BELT)
            c.set(ox + int(round(hx + 1.6)), int(round(hy + 0.6)), P.BUCKLE)
            draw_tie_and_lanyard(hx, hy, sx, sy, wave, flapping=False)
        elif has_shirt:
            # Stage 3: blazer off, crisp white shirt + flapping tie + untucked hem
            c.line(ox + sx - 1.2, sy, ox + hx - 1.2, hy, TY.SHIRT_SH)
            c.line(ox + sx + 1.6, sy - 0.3, ox + sx + 1.2, sy + 1.2, TY.SHIRT_HI)
            c.hline(ox + int(round(hx - 1.7)), int(round(hy + 0.9)), 5, P.BELT)
            c.set(ox + int(round(hx + 1.8)), int(round(hy + 0.9)), P.BUCKLE)
            flap = math.sin(wave) * 0.8
            c.line(ox + hx - 1.6, hy + 0.5, ox + hx - 4.0, hy + 1.3 + flap, TY.SHIRT)
            draw_tie_and_lanyard(hx, hy, sx, sy, wave, flapping=True)
        else:
            # Stage 4: white ribbed tank top + bare shoulders
            c.line(ox + sx + 1.0, sy, ox + hx + 1.2, hy, TY.TANK_RIB)
            c.line(ox + sx - 0.8, sy + 0.3, ox + hx - 0.6, hy, TY.TANK_RIB)
            c.circle(ox + sx + 0.2, sy + 0.6, 1.35, TY.SKIN)
            c.hline(ox + int(round(hx - 1.7)), int(round(hy + 0.9)), 5, P.BELT)
            c.set(ox + int(round(hx + 1.9)), int(round(hy + 0.9)), P.BUCKLE)

    def draw_head(hx: float, hy: float, panicked: bool = False) -> None:
        c.circle(ox + hx, hy, 2.75, TY.SKIN)
        c.set(ox + int(round(hx + 2.3)), int(round(hy + 0.2)), TY.SKIN_HI)
        c.set(ox + int(round(hx + 1.2)), int(round(hy + 2.0)), TY.SKIN_SH)
        # Neat Tokyo salaryman dark hair (side-parted, slightly wind-tousled at stage >= 3)
        c.capsule(ox + hx - 2.2, hy - 1.2, ox + hx + 1.2, hy - 2.2, 1.15, TY.HAIR)
        c.capsule(ox + hx - 2.5, hy - 0.4, ox + hx - 1.6, hy + 0.7, 0.85, TY.HAIR)
        c.set(ox + int(round(hx - 0.4)), int(round(hy - 2.5)), TY.HAIR_HI)
        if stage >= 3:
            c.line(ox + hx - 2.4, hy - 1.4, ox + hx - 4.4, hy - 2.4, TY.HAIR)
            c.set(ox + int(round(hx - 3.8)), int(round(hy - 0.6)), TY.HAIR)
        # Glinting rimmed glasses
        c.rect(ox + int(round(hx + 0.4)), int(round(hy - 0.9)), 2, 2, TY.GLASSES)
        c.set(ox + int(round(hx - 0.3)), int(round(hy - 0.8)), TY.FRAME)
        if panicked or stage >= 2:
            c.set(ox + int(round(hx + 1.8)), int(round(hy + 1.2)), P.VOID)
        # Flying sweat drops (prominent in Stage 4!)
        if stage >= 4:
            off = frame % 3
            sx0 = max(ox, ox + int(round(hx - 4.2 - off * 0.9)))
            sy0 = max(0, int(round(hy - 2.2 + (off % 2))))
            c.set(sx0, sy0, TY.SWEAT)
            c.set(sx0 + 1, sy0 - 1 if sy0 > 0 else sy0, TY.SWEAT_HI)
            sx1 = max(ox, ox + int(round(hx - 6.0 - ((frame + 1) % 3) * 0.6)))
            sy1 = max(0, int(round(hy + 0.2 + (frame % 2))))
            c.set(sx1, sy1, TY.SWEAT)
            if frame % 2 == 0:
                c.set(max(ox, ox + int(round(hx - 2.8))), max(0, int(round(hy - 3.8))), TY.SWEAT_HI)
        elif stage >= 2 and (frame % 4 in (0, 1)):
            c.set(max(ox, ox + int(round(hx - 3.6))), max(0, int(round(hy - 2.0))), TY.SWEAT)

    # ---- Slide crouch (frame 28) ----
    if frame == 28:
        hip_x, hip_y = 11.4, 24.0
        sh_x, sh_y = 8.8, 19.2
        draw_blazer_hem(hip_x, hip_y, sh_x, sh_y, wave=0.4, lift=2.2)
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
        c.circle(ox + sh_x + 0.4, sh_y - 1.2, 1.3, TY.SKIN)

        ffx_o, ffy_o = _lerp_loop(_RUN_FOOT_OFFSETS, u)
        bfx_o, bfy_o = _lerp_loop(_RUN_FOOT_OFFSETS, u + 0.5)
        f_toe = -1.2 if ffx_o < -3.0 else (0.5 if ffx_o > 4.0 else 0.0)
        b_toe = -1.2 if bfx_o < -3.0 else (0.5 if bfx_o > 4.0 else 0.0)

        fhx_o, fhy_o = _lerp_loop(_RUN_HAND_OFFSETS, u + 0.5)
        bhx_o, bhy_o = _lerp_loop(_RUN_HAND_OFFSETS, u)
        if has_bag:
            fhx_o = fhx_o * 0.45 - 0.4
            fhy_o = 6.2 + abs(math.sin(phase_rad)) * 0.7

        draw_blazer_hem(hip_x, hip_y, sh_x, sh_y, wave=phase_rad * 1.5,
                        lift=1.4 + abs(math.sin(phase_rad)))
        draw_arm_ik(sh_x, sh_y + 0.4, sh_x + bhx_o, sh_y + bhy_o, is_front=False)
        draw_leg_ik(hip_x, hip_y, hip_x + bfx_o, hip_y + bfy_o, is_front=False, toe_pitch=b_toe)
        draw_torso(hip_x, hip_y, sh_x, sh_y, wave=phase_rad * 1.5)
        draw_leg_ik(hip_x, hip_y, hip_x + ffx_o, hip_y + ffy_o, is_front=True, toe_pitch=f_toe)
        draw_arm_ik(sh_x + 0.3, sh_y + 0.5, sh_x + fhx_o, sh_y + fhy_o, is_front=True, carry_bag=has_bag)
        draw_head(hd_x, hd_y)
        return

    # ---- Jump launch (16..19) ----
    if frame <= 19:
        t = (frame - 16) / 3.0
        hip_x, hip_y = 14.0, 16.5 - t * 2.0
        sh_x, sh_y = hip_x + 3.4, hip_y - 6.6
        hd_x, hd_y = sh_x + 1.0, sh_y - 3.6
        draw_blazer_hem(hip_x, hip_y, sh_x, sh_y, wave=0.8 + t * 1.8, lift=0.8)
        draw_arm_ik(sh_x, sh_y + 0.3, sh_x - 5.2, sh_y + 3.8, is_front=False)
        draw_leg_ik(hip_x, hip_y, hip_x - 5.8, hip_y + 10.6 - t * 1.4, is_front=False, toe_pitch=1.0)
        draw_torso(hip_x, hip_y, sh_x, sh_y, wave=t * 2.2)
        draw_leg_ik(hip_x, hip_y, hip_x + 5.8, hip_y + 7.2 - t * 1.4, is_front=True, toe_pitch=0.6)
        draw_arm_ik(sh_x + 0.3, sh_y + 0.3, sh_x + 5.8, sh_y - 2.6 - t * 1.8, is_front=True, carry_bag=has_bag)
        draw_head(hd_x, hd_y, panicked=True)
        return

    # ---- Airborne / Fall (20..26) ----
    if frame <= 26:
        t = (frame - 20) / 6.0
        wave = t * math.pi * 2.0
        hip_x, hip_y = 14.0, 15.8 + math.sin(wave) * 0.6
        sh_x, sh_y = hip_x + 1.8, hip_y - 6.5
        hd_x, hd_y = sh_x + 1.0, sh_y - 3.6
        draw_blazer_hem(hip_x, hip_y, sh_x, sh_y, wave=wave * 1.8, lift=3.8)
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
    draw_blazer_hem(hip_x, hip_y, sh_x, sh_y, wave=st * 7.5, lift=1.6)
    draw_arm_ik(sh_x, sh_y + 0.3, sh_x - 5.2, min(27.5, sh_y + 4.4), is_front=False)
    draw_leg_ik(hip_x, hip_y, hip_x - 5.2 + st * 2.2, 28.4, is_front=False)
    draw_torso(hip_x, hip_y, sh_x, sh_y, wave=st * 7.5)
    draw_leg_ik(hip_x, hip_y, hip_x + 5.8, 28.4, is_front=True)
    draw_arm_ik(sh_x + 0.3, sh_y + 0.4, sh_x + 5.4, min(27.8, sh_y + 5.4),
                is_front=True, carry_bag=has_bag)
    draw_head(hd_x, hd_y, panicked=True)


def make_player_stage_tokyo(stage: int) -> Canvas:
    c = Canvas(1140, 30)
    for f in range(38):
        _draw_tokyo_salaryman_frame(c, f * 30, f, stage)
    return c


# =============================================================================
# 2. OBSTACLES (72x18 RGBA, 4 frames of 18x18, bottom-aligned at y=17)
#    0: Glowing red/white drink vending machine (自贩机)
#    1: Wooden ramen lantern stand
#    2: Orange/white traffic bollard
#    3: Clear-umbrella rack
# =============================================================================

def make_obstacles_tokyo() -> Canvas:
    c = Canvas(72, 18)

    # Frame 0 (x=0..17): Glowing red/white drink vending machine (自贩机)
    c.rect(3, 1, 12, 17, TY.VEND_RED_DK)
    c.rect(4, 1, 10, 16, TY.VEND_RED)
    c.hline(4, 1, 10, TY.VEND_RED_HI)
    c.vline(4, 2, 14, TY.VEND_RED_HI)
    # Crisp white front surround
    c.rect(4, 3, 9, 7, TY.VEND_WHITE)
    # Glowing drink showcase window
    c.rect(5, 4, 7, 5, TY.VEND_GLOW)
    c.hline(5, 6, 7, TY.VEND_GLOW_DIM)
    # Tiny drink cans (top & bottom rows)
    row1 = (TY.VEND_RED, TY.CAN_BLUE, TY.CAN_GRN, TY.CAN_YLW)
    row2 = (TY.CAN_BLUE, TY.CAN_PNK, TY.VEND_RED, TY.CAN_GRN)
    for i, col in enumerate(row1):
        c.set(5 + i * 2, 4, col)
        c.set(5 + i * 2, 5, shade(col, -25))
    for i, col in enumerate(row2):
        c.set(5 + i * 2, 7, col)
        c.set(5 + i * 2, 8, shade(col, -25))
    # Coin slot / glowing green select button strip
    c.rect(5, 10, 7, 1, TY.VEND_SH)
    c.set(11, 10, TY.GATE_LED_GRN)
    c.set(6, 11, TY.VEND_WHITE)
    c.set(7, 11, TY.VEND_WHITE)
    # Recessed dark dispensing chute
    c.rect(5, 13, 8, 3, TY.VEND_SLOT)
    c.hline(5, 13, 8, TY.VEND_RED_DK)
    # Rubber leveling feet grounded at y=17
    c.hline(4, 17, 2, TY.RUBBER)
    c.hline(12, 17, 2, TY.RUBBER)

    # Frame 1 (x=18..35): Wooden ramen lantern stand
    ox = 18
    # Small timber awning roof overhang
    c.hline(ox + 2, 3, 14, TY.WOOD_HI)
    c.hline(ox + 1, 4, 16, TY.WOOD)
    c.hline(ox + 1, 5, 16, TY.WOOD_DK)
    # Side wooden posts grounded at y=17
    c.vline(ox + 3, 5, 13, TY.WOOD)
    c.vline(ox + 4, 5, 13, TY.WOOD_DK)
    c.vline(ox + 13, 5, 13, TY.WOOD)
    c.vline(ox + 14, 5, 13, TY.WOOD_DK)
    # Lower wooden signboard base
    c.rect(ox + 3, 13, 11, 4, TY.WOOD)
    c.hline(ox + 3, 13, 11, TY.WOOD_HI)
    c.hline(ox + 3, 16, 11, TY.WOOD_DK)
    c.rect(ox + 5, 14, 7, 2, TY.VEND_WHITE)
    c.hline(ox + 6, 14, 5, TY.LANTERN_RIB)
    # Short red noren curtain flaps under roof
    for nx in (ox + 5, ox + 8, ox + 11):
        c.rect(nx, 6, 2, 2, TY.NOREN)
    # Hanging glowing red-orange chochin paper lantern (提灯)
    c.set(ox + 9, 5, TY.WOOD_DK)
    c.hline(ox + 8, 6, 3, TY.RUBBER)
    c.rect(ox + 7, 7, 5, 5, TY.LANTERN)
    c.rect(ox + 8, 8, 3, 3, TY.LANTERN_GLOW)
    c.set(ox + 9, 9, TY.LANTERN_CORE)
    c.hline(ox + 7, 9, 5, TY.LANTERN_RIB)
    c.set(ox + 9, 9, TY.LANTERN_CORE)  # preserve warm glowing center
    c.hline(ox + 8, 12, 3, TY.RUBBER)
    # Base feet at y=17
    c.hline(ox + 2, 17, 3, TY.WOOD_DK)
    c.hline(ox + 13, 17, 3, TY.WOOD_DK)

    # Frame 2 (x=36..53): Orange/white traffic bollard
    ox = 36
    # Heavy rubber base flange
    c.hline(ox + 5, 15, 8, TY.RUBBER_HI)
    c.rect(ox + 4, 16, 10, 2, TY.RUBBER)
    # Cylindrical bollard shaft with alternating orange & reflective white bands
    for y in range(4, 15):
        band_white = y in (6, 7, 11, 12)
        hi = TY.BOLL_WHT if band_white else TY.BOLL_ORG_HI
        mid = TY.BOLL_WHT if band_white else TY.BOLL_ORG
        dk = TY.BOLL_WHT_SH if band_white else TY.BOLL_ORG_DK
        c.set(ox + 6, y, hi)
        c.hline(ox + 7, y, 3, mid)
        c.set(ox + 10, y, dk)
        c.set(ox + 11, y, shade(dk, -18))
    # Rounded dome cap
    c.hline(ox + 7, 2, 4, TY.BOLL_ORG_HI)
    c.hline(ox + 6, 3, 6, TY.BOLL_ORG)
    c.set(ox + 11, 3, TY.BOLL_ORG_DK)
    # Crisp vertical specular glint down left edge
    c.vline(ox + 7, 3, 11, with_alpha(P.WHITE, 120))

    # Frame 3 (x=54..71): Clear-umbrella rack
    ox = 54
    # Brushed steel rectangular stand & drip pan grounded at y=17
    c.hline(ox + 2, 16, 14, TY.METAL_HI)
    c.rect(ox + 2, 17, 14, 1, TY.METAL_DK)
    c.vline(ox + 3, 8, 9, TY.METAL)
    c.vline(ox + 14, 8, 9, TY.METAL_DK)
    c.hline(ox + 3, 8, 12, TY.METAL_HI)
    c.hline(ox + 3, 9, 12, TY.METAL_DK)
    # 3 classic Japanese clear vinyl umbrellas (ビニール傘) leaning inside
    for ux, tilt, tip_y in ((ox + 5, 0, 14), (ox + 9, 1, 15), (ox + 12, -1, 14)):
        # Curved J-handle at top
        c.hline(ux - 1, 2, 2, TY.UMB_HANDLE)
        c.set(ux - 2, 3, TY.METAL)
        c.set(ux, 3, TY.UMB_HANDLE)
        # Central shaft
        c.line(ux, 4, ux + tilt, tip_y, TY.METAL_HI)
        # Translucent pale vinyl folds + crisp edge sheen
        for y in range(6, tip_y):
            t = (y - 6) / max(1, tip_y - 6)
            cx_u = int(round(ux + tilt * t))
            c.set(cx_u - 1, y, TY.UMB_VINYL)
            c.set(cx_u + 1, y, TY.UMB_EDGE)
            if y % 2 == 0:
                c.set(cx_u, y, TY.UMB_HI)
        # Bottom ferrule tip resting inside drip pan
        c.set(ux + tilt, tip_y + 1, TY.METAL_DK)
    # Front crossbar keeping umbrellas tidy
    c.hline(ox + 3, 12, 12, TY.METAL_HI)

    return c


# =============================================================================
# 3. OBSTACLES 2 (36x18 RGBA, 2 frames of 18x18, bottom-aligned at y=17)
#    0: Folded delivery bicycle rack
#    1: Station ticket barrier gate (自動改札機)
# =============================================================================

def make_obstacles2_tokyo() -> Canvas:
    c = Canvas(36, 18)

    # Frame 0 (x=0..17): Folded delivery bicycle rack
    # Steel floor rail & upright U-loop
    c.hline(2, 17, 14, TY.METAL_DK)
    c.hline(3, 16, 12, TY.METAL)
    c.vline(2, 9, 8, TY.METAL_HI)
    c.vline(15, 9, 8, TY.METAL_DK)
    c.hline(2, 9, 14, TY.METAL_HI)
    # Folded mint delivery bike wheels & compact frame
    c.circle(5.5, 13.5, 3.0, TY.TIRE)
    c.circle(5.5, 13.5, 1.8, P.TRANS)
    c.set(5, 13, TY.METAL_HI)
    c.circle(12.5, 13.5, 3.0, TY.TIRE)
    c.circle(12.5, 13.5, 1.8, P.TRANS)
    c.set(12, 13, TY.METAL_HI)
    # Clean hollow wheel centers (restore transparency)
    for cx, cy in ((5, 13), (12, 13)):
        c.set(cx, cy, TY.METAL_HI)
        c.set(cx + 1, cy, TY.METAL)
    # Mint folded frame tube + seat post + handlebars
    c.line(5, 13, 9, 9, TY.BIKE_MINT)
    c.line(9, 9, 12, 13, TY.BIKE_MINT_DK)
    c.line(7, 11, 11, 11, TY.BIKE_MINT_HI)
    # Folded delivery basket / box hint above rear wheel
    c.rect(10, 5, 5, 4, TY.VEND_RED_DK)
    c.rect(11, 5, 4, 3, TY.VEND_RED)
    c.hline(11, 5, 4, TY.VEND_RED_HI)
    # Saddle & handlebars
    c.hline(6, 6, 3, TY.RUBBER)
    c.vline(8, 7, 3, TY.METAL_HI)
    c.hline(3, 4, 3, TY.RUBBER)
    c.line(4, 5, 6, 9, TY.METAL_HI)

    # Frame 1 (x=18..35): Station ticket barrier gate (自動改札機)
    ox = 18
    # Main brushed silver housing grounded at y=17
    c.rect(ox + 2, 4, 9, 14, TY.GATE_DK)
    c.rect(ox + 3, 4, 7, 13, TY.GATE_BODY)
    c.hline(ox + 3, 4, 7, TY.GATE_HI)
    c.vline(ox + 3, 4, 13, TY.GATE_HI)
    # Angled glowing blue IC card reader touch pad on top
    c.polygon([(ox + 3, 2), (ox + 10, 2), (ox + 11, 4), (ox + 2, 4)], TY.IC_PAD)
    c.hline(ox + 4, 2, 5, TY.IC_PAD_HI)
    # Glowing green/blue entry arrow LED panel on front
    c.rect(ox + 4, 6, 5, 4, TY.VEND_SLOT)
    c.set(ox + 6, 7, TY.GATE_LED_GRN)
    c.hline(ox + 5, 8, 3, TY.GATE_LED_GRN)
    c.set(ox + 6, 9, TY.GATE_LED_BLU)
    # Ticket slot accent
    c.hline(ox + 4, 12, 5, TY.VEND_SLOT)
    c.set(ox + 8, 12, TY.CAN_YLW)
    # Red closed barrier flapper wing extending right
    c.rect(ox + 11, 8, 6, 6, TY.GATE_FLAP)
    c.hline(ox + 11, 8, 6, TY.GATE_FLAP_HI)
    c.hline(ox + 11, 13, 6, TY.VEND_RED_DK)
    c.vline(ox + 14, 9, 4, TY.VEND_WHITE)
    # Rubber base skirt grounded at y=17
    c.hline(ox + 2, 17, 10, TY.RUBBER)

    return c


# =============================================================================
# 4. FLIGHT PICKUP (36x12 RGBA, 3 frames of 12x12)
#    0: White triangular onigiri (rice ball with nori wrap)
#    1: Green/silver IC transit card
#    2: Pink cherry blossom badge
# =============================================================================

def make_flight_pickup_tokyo() -> Canvas:
    c = Canvas(36, 12)

    # Frame 0 (x=0..11): White triangular onigiri with crisp nori wrap
    oni_pal = {
        "e": TY.RICE_EDGE, "w": TY.RICE, "h": P.WHITE, "s": TY.RICE_SH,
        "n": TY.NORI, "g": TY.NORI_HI,
    }
    oni_rows = [
        "....eeee....",
        "...ehhhhe...",
        "...ewwwws...",
        "..ehwwwwwe..",
        "..ewwwwwws..",
        ".ewwwggwwwe.",
        ".ewwgnngwws.",
        "ewwwgnngwwwe",
        "ewwggnnggwws",
        "eswgnnnngwse",
        ".esgnnnngse.",
        "..eeeeeeee..",
    ]
    _stamp_map(c, 0, 0, oni_rows, oni_pal)

    # Frame 1 (x=12..23): Green/silver IC transit card
    ic_pal = {
        "d": TY.IC_SILVER_DK, "m": TY.IC_SILVER, "h": TY.IC_SILVER_HI,
        "G": TY.IC_GREEN, "L": TY.IC_GREEN_HI, "K": TY.IC_GREEN_DK,
        "Y": TY.IC_GOLD, "W": P.WHITE,
    }
    ic_rows = [
        "............",
        "............",
        ".LLLLGGGGGK.",
        "LGGGGGGGGGGK",
        "dhhWWmmmmmmK",
        "dhYYmmmmmmmd",
        "dhYYmmGGmmmd",
        "dmmmmGGGGmmd",
        "dmmmmmmmmmmK",
        ".KKKKKKKKKK.",
        "............",
        "............",
    ]
    _stamp_map(c, 12, 0, ic_rows, ic_pal)

    # Frame 2 (x=24..35): Pink cherry blossom (sakura) badge
    sak_pal = {
        "d": TY.SAKURA_DK, "m": TY.SAKURA_MID, "p": TY.SAKURA,
        "h": TY.SAKURA_HI, "y": TY.SAKURA_CORE, "w": P.WHITE,
    }
    sak_rows = [
        "....h..h....",
        "...hphhph...",
        "...hpmmph...",
        ".hh.pmmp.hh.",
        "hphppmmppphh",
        "hpmmywwympph",
        ".dpmmyymmpd.",
        "..ddpmmpdd..",
        "..hpp..pph..",
        ".hph....hph.",
        "..dd....dd..",
        "............",
    ]
    _stamp_map(c, 24, 0, sak_rows, sak_pal)

    return c


# =============================================================================
# 5. FLIGHT GLIDERS (36x22 RGBA)
#    Crisp white/pink origami paper crane glider wings!
# =============================================================================

def make_flight_coat_wing_tokyo() -> Canvas:
    """Crisp white & sakura-pink origami paper crane glider, facing right."""
    c = Canvas(36, 22)
    pal = {
        "H": TY.CRANE_HI, "W": TY.CRANE_WHT, "S": TY.CRANE_SH, "D": TY.CRANE_DK,
        "P": TY.CRANE_PINK, "p": TY.CRANE_PINK_HI, "R": TY.CRANE_PINK_DK,
    }
    rows = [
        "....................................",
        "............pp......................",
        "...........pPPp.....................",
        "..........pPPWWp....................",
        "..........pPWWWWS...................",
        ".........pPWWWWWWS.............pp...",
        ".........DWWWWWWWWS...........pPPp..",
        "........DWWWWWWWWWWS.........pPPWHH.",
        "p......pPWWWWWWWWWWWS.......pPWWWWHH",
        "PP....pPWWWWWWWWWWWWWS.....pWWWWSDD.",
        "PPP..pWWWWWWSSWWWWWWWWSSSSpWWWWD....",
        ".PPWWWWWWWWSDDWWWWWWWWWWWWWWWWSD....",
        "..SDWWWWWWSD..SDWWWWWWWWWWWWWSD.....",
        "...SDWWWWSD....SDWWWWWPPPPWWSD......",
        "....SDWWSD......SDWWPPRRRRWSD.......",
        ".....SDD.........SDWPPppWSDD........",
        "..................SDPPpSDD..........",
        "...................SDWSD............",
        "....................SDD.............",
        "....................................",
        "....................................",
        "....................................",
    ]
    _stamp_map(c, 0, 0, rows, pal)
    return c


def make_flight_paper_plane_tokyo() -> Canvas:
    """Sleek dart-folded origami paper crane glider variant (white/pink)."""
    c = Canvas(36, 22)
    pal = {
        "H": TY.CRANE_HI, "W": TY.CRANE_WHT, "S": TY.CRANE_SH, "D": TY.CRANE_DK,
        "P": TY.CRANE_PINK, "p": TY.CRANE_PINK_HI, "R": TY.CRANE_PINK_DK,
    }
    rows = [
        "....................................",
        "....................................",
        ".............pp.....................",
        "............pPPp....................",
        "...........pPWWWS...................",
        "..........pPWWWWWS..................",
        ".........pPWWWWWWWS.................",
        "........pPWWWWWWWWWS..........pp....",
        "pp.....pPWWWWWWWWWWWS........pPWH...",
        "PPP...pPWWWWWSSWWWWWWSSSS...pPWWWHH.",
        ".PPWWpWWWWWWSDDWWWWWWWWWWSSpWWWWWHHH",
        "..SDWWWWWWWSD..SDWWWWWWWWWWWWWWSSDD.",
        "...DDSSWWWSD....SDWWWWPPPPWWWSDD....",
        "......DDSSD......DDWPPPRRRRWSD......",
        "...................SDPPppWSD........",
        "....................SDpSDD..........",
        ".....................SDD............",
        "....................................",
        "....................................",
        "....................................",
        "....................................",
        "....................................",
    ]
    _stamp_map(c, 0, 0, rows, pal)
    return c


# =============================================================================
# Seamless Horizontal Wrap Helpers (for 480px parallax layers)
# =============================================================================

def _wrap_set(c: Canvas, x: int, y: int, col: RGBA) -> None:
    if 0 <= y < c.height:
        c.set(x % c.width, y, col)


def _wrap_hline(c: Canvas, x: int, y: int, length: int, col: RGBA) -> None:
    if 0 <= y < c.height:
        w = c.width
        for i in range(length):
            c.set((x + i) % w, y, col)


def _wrap_vline(c: Canvas, x: int, y: int, length: int, col: RGBA) -> None:
    wx = x % c.width
    for i in range(length):
        yy = y + i
        if 0 <= yy < c.height:
            c.set(wx, yy, col)


def _wrap_rect(c: Canvas, x: int, y: int, rw: int, rh: int, col: RGBA) -> None:
    w = c.width
    for yy in range(max(0, y), min(c.height, y + rh)):
        for xx in range(x, x + rw):
            c.set(xx % w, yy, col)


def _wrap_line(c: Canvas, x0: float, y0: float, x1: float, y1: float, col: RGBA) -> None:
    steps = int(max(abs(x1 - x0), abs(y1 - y0))) + 1
    for i in range(steps + 1):
        t = i / max(1, steps)
        _wrap_set(c, int(round(x0 + (x1 - x0) * t)), int(round(y0 + (y1 - y0) * t)), col)


def _wrap_poly(c: Canvas, pts: Iterable[Tuple[float, float]], col: RGBA) -> None:
    pts_list = list(pts)
    if len(pts_list) < 3:
        return
    min_y = max(0, int(math.floor(min(p[1] for p in pts_list))))
    max_y = min(c.height - 1, int(math.ceil(max(p[1] for p in pts_list))))
    n = len(pts_list)
    w = c.width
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
                c.set(x % w, y, col)


# =============================================================================
# 6. BACKGROUND SKYLINE (480x48 RGBA, seamless, lum ~136-139)
#    Tokyo Tower red/white lattice spire, Tokyo Skytree needle, distant Mt. Fuji
#    snow-capped cone silhouette, sleek Shinjuku towers in neutral mid-grey/slate
# =============================================================================

def _draw_mt_fuji(c: Canvas, cx: int, h: int, base: RGBA) -> None:
    """Soft distant Mt. Fuji cone with scalloped snow cap."""
    top_y = h - 38
    body = lerp_color(base, TY.FUJI_BODY, 0.45)
    snow = lerp_color(base, TY.FUJI_SNOW, 0.72)
    snow_hi = shade(snow, 14)
    for y in range(top_y, h):
        t = (y - top_y) / max(1, h - top_y)  # 0 summit -> 1 base
        # Classic concave volcanic slope curve
        half_w = 5.0 + 36.0 * (t ** 1.32)
        x0 = int(round(cx - half_w))
        x1 = int(round(cx + half_w))
        snow_edge = 0.34 + 0.06 * math.sin((cx - x0) * 0.5)
        for x in range(x0, x1 + 1):
            scallop = 0.04 * math.sin((x - cx) * 0.9)
            if t < snow_edge + scallop:
                col = snow_hi if x < cx + 1 else snow
            else:
                col = shade(body, 6) if x < cx else shade(body, -4)
            _wrap_set(c, x, y, col)
    # Soft flat crater rim
    _wrap_hline(c, cx - 5, top_y, 11, snow_hi)


def _draw_tokyo_tower_bg(c: Canvas, cx: int, h: int, base: RGBA) -> None:
    """Restrained red/white lattice Tokyo Tower silhouette."""
    top_y = 2
    red_c = lerp_color(base, TY.TOWER_RED, 0.70)
    wht_c = lerp_color(base, TY.TOWER_WHT, 0.72)
    dk_c = shade(red_c, -18)
    for y in range(top_y, h):
        t = (y - top_y) / max(1, h - top_y)
        # Alternating horizontal painted lattice bands
        band = (y // 5) % 2
        col = red_c if band == 0 else wht_c
        if y < 12:
            # Slender top antenna needle
            _wrap_set(c, cx, y, col)
            if y >= 9:
                _wrap_set(c, cx + 1, y, dk_c)
        else:
            nt = (y - 12) / max(1, h - 12)
            half_w = 1.2 + 9.2 * (nt ** 1.65)
            xl = int(round(cx - half_w))
            xr = int(round(cx + half_w))
            _wrap_set(c, xl, y, col)
            _wrap_set(c, xr, y, shade(col, -12))
            if y > h - 12:
                # Iconic wide bottom arch legs
                arch_hw = max(0, int(round((y - (h - 12)) * 0.42)))
                _wrap_set(c, cx - arch_hw - 1, y, col)
                _wrap_set(c, cx + arch_hw + 1, y, shade(col, -10))
            elif (y % 3 == 0) and (xr - xl > 2):
                _wrap_hline(c, xl + 1, y, xr - xl - 1, col)
            elif (y % 2 == 0) and (xr - xl > 2):
                mid_x = int(round(cx + ((y % 4) - 2) * 0.4 * (half_w / 3.0)))
                _wrap_set(c, mid_x, y, shade(col, -8))
    # Main & upper observation decks
    _wrap_rect(c, cx - 4, h - 22, 9, 3, wht_c)
    _wrap_hline(c, cx - 4, h - 20, 9, dk_c)
    _wrap_rect(c, cx - 2, 16, 5, 2, wht_c)
    # Subtle red aviation beacon at very apex
    _wrap_set(c, cx, top_y, (198, 124, 128, 255))


def _draw_skytree_bg(c: Canvas, cx: int, h: int, base: RGBA) -> None:
    """Tokyo Skytree slender tapering needle & twin saucer decks."""
    body = shade(base, 12)
    hi = shade(base, 28)
    dk = shade(base, -12)
    top_y = 0
    for y in range(top_y, h):
        if y < 12:
            _wrap_set(c, cx, y, hi)
        else:
            nt = (y - 12) / max(1, h - 12)
            hw = 0.8 + 4.4 * (nt ** 1.35)
            xl = int(round(cx - hw))
            xr = int(round(cx + hw))
            _wrap_hline(c, xl, y, xr - xl + 1, body)
            _wrap_set(c, xl, y, hi)
            _wrap_set(c, xr, y, dk)
            if y % 4 == 0 and xr - xl >= 3:
                _wrap_set(c, cx, y, shade(body, -10))
    # Tembo Deck (lower saucer) & Tembo Galleria (upper ring)
    _wrap_rect(c, cx - 4, 21, 9, 3, hi)
    _wrap_hline(c, cx - 3, 24, 7, dk)
    _wrap_rect(c, cx - 3, 14, 7, 2, hi)
    _wrap_hline(c, cx - 2, 16, 5, dk)


def _draw_shinjuku_cluster(c: Canvas, ox: int, h: int, base: RGBA) -> None:
    """Sleek neutral mid-grey/slate Shinjuku towers (twin-tower + cocoon)."""
    hi = shade(base, 16)
    dk = shade(base, -14)
    # 1. Twin-tower Metropolitan Government Building silhouette
    b_col = shade(base, -2)
    _wrap_rect(c, ox, h - 24, 16, 24, b_col)
    _wrap_rect(c, ox, h - 38, 6, 15, b_col)
    _wrap_rect(c, ox + 10, h - 38, 6, 15, b_col)
    _wrap_hline(c, ox, h - 38, 6, hi)
    _wrap_hline(c, ox + 10, h - 38, 6, hi)
    _wrap_vline(c, ox + 5, h - 38, 15, dk)
    _wrap_vline(c, ox + 15, h - 38, 15, dk)
    for wy in range(h - 34, h - 10, 4):
        _wrap_set(c, ox + 2, wy, shade(base, 22))
        _wrap_set(c, ox + 12, wy, shade(base, 22))

    # 2. Tapered glass skyscraper
    c2 = shade(base, 5)
    _wrap_rect(c, ox + 20, h - 32, 11, 32, c2)
    _wrap_poly(c, [(ox + 20, h - 32), (ox + 25, h - 37), (ox + 30, h - 32)], hi)
    _wrap_vline(c, ox + 20, h - 32, 32, hi)
    _wrap_vline(c, ox + 30, h - 32, 32, dk)

    # 3. Sleek oval cocoon-inspired tower
    c3 = shade(base, 2)
    for y in range(h - 30, h):
        t = (y - (h - 30)) / 30.0
        hw = 2.6 + 2.8 * math.sin(t * math.pi * 0.85)
        xl = int(round(ox + 39 - hw))
        xr = int(round(ox + 39 + hw))
        _wrap_hline(c, xl, y, xr - xl + 1, c3)
        _wrap_set(c, xl, y, hi)
        _wrap_set(c, xr, y, dk)
        if y % 4 == 0:
            _wrap_hline(c, xl + 1, y, max(1, xr - xl - 1), shade(c3, 12))


def make_background_tokyo() -> Canvas:
    w, h = 480, 48
    base = BG_SKYLINE_BASE  # (134, 134, 150, 255)
    c = Canvas(w, h)
    rng = random.Random(5051)

    # Low neutral city skyline belt with a scenic open corridor for Mt. Fuji!
    x = 0
    while x < w:
        bw = rng.randint(12, 22)
        in_fuji_view = (130 <= x <= 214)
        bh = rng.randint(9, 13) if in_fuji_view else rng.randint(11, 24)
        body = shade(base, rng.randint(-7, 7))
        top = h - bh
        _wrap_rect(c, x, top, bw, bh, body)
        _wrap_hline(c, x, top, bw, shade(body, 14))
        _wrap_vline(c, x, top, bh, shade(body, 6))
        _wrap_vline(c, x + bw - 1, top, bh, shade(body, -10))
        if bw >= 16 and not in_fuji_view and rng.random() < 0.5:
            _wrap_rect(c, x + 3, top - 3, bw - 6, 3, shade(body, 4))
            _wrap_hline(c, x + 3, top - 3, bw - 6, shade(body, 15))
        x += bw + (0 if rng.random() < 0.78 else rng.randint(1, 2))

    # Draw Mt. Fuji behind/rising cleanly above the low corridor so its snow cone & slopes shine!
    fuji_layer = Canvas(w, h)
    _draw_mt_fuji(fuji_layer, 174, h, base)
    for yy in range(h):
        for xx in range(w):
            fp = fuji_layer.px[xx, yy]
            if fp[3] > 0 and c.px[xx, yy][3] == 0:
                c.px[xx, yy] = fp

    # Sparse distant atmospheric window glints
    win_hi = with_alpha(P.BRIGHT, 76)
    win_dk = with_alpha(P.DEEP, 44)
    for yy in range(h - 24, h - 8, 4):
        for xx in range(0, w, 4):
            if c.px[xx, yy][3] > 0:
                roll = hash2d(xx, yy, 5051) % 14
                if roll == 0:
                    c.set(xx, yy, win_hi)
                elif roll == 1:
                    c.set(xx, yy, win_dk)

    # Signature landmarks evenly spaced across 480px seamless loop
    _draw_shinjuku_cluster(c, 22, h, base)
    _draw_tokyo_tower_bg(c, 108, h, base)
    _draw_skytree_bg(c, 248, h, base)
    _draw_shinjuku_cluster(c, 312, h, base)
    _draw_tokyo_tower_bg(c, 412, h, base)

    # Seamless bottom fade directly into BG_SKYLINE_BASE (exact bottom-row match)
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
# 7. MIDGROUND SKYLINES (480x97 RGBA, seamless, lum ~104-109)
#    Dense Tokyo mid-rise zakkyo blocks, glowing vertical signage strips,
#    rooftop fences, elevated rail bridge edge, tiny glowing apartment grids.
# =============================================================================

def _draw_rooftop_fence(c: Canvas, x: int, y: int, rw: int, rail_c: RGBA) -> None:
    """Thin rooftop safety wire fence & posts."""
    if rw < 10:
        return
    _wrap_hline(c, x + 1, y - 3, rw - 2, rail_c)
    _wrap_hline(c, x + 1, y - 1, rw - 2, with_alpha(rail_c, 165))
    for px in range(x + 1, x + rw - 1, 4):
        _wrap_vline(c, px, y - 3, 3, rail_c)


def _draw_vertical_sign(c: Canvas, x: int, top: int, length: int,
                        col: RGBA, glow: RGBA, seed: int) -> None:
    """Slim vertical glowing Tokyo signboard protruding from a mid-rise facade."""
    _wrap_rect(c, x, top, 3, length, shade(col, -28))
    _wrap_vline(c, x + 1, top + 1, max(1, length - 2), col)
    # Tiny glowing kanji-like ticks down the strip
    for yy in range(top + 2, top + length - 2, 3):
        if hash2d(x, yy, seed) % 3 != 0:
            _wrap_set(c, x + 1, yy, glow)


def _draw_elevated_rail_bridge(c: Canvas, y_deck: int, h: int, base: RGBA,
                               span_step: int = 40) -> None:
    """Elevated Yamanote/Shinkansen concrete viaduct edge across the horizon."""
    deck = shade(base, -8)
    parapet = shade(base, 14)
    shadow = shade(base, -22)
    # Continuous concrete deck beam (seamless wrap!)
    _wrap_hline(c, 0, y_deck, c.width, parapet)
    _wrap_rect(c, 0, y_deck + 1, c.width, 4, deck)
    _wrap_hline(c, 0, y_deck + 5, c.width, shadow)
    # Subtle catenary power poles along viaduct
    for px in range(18, c.width, span_step):
        _wrap_vline(c, px, y_deck - 10, 10, shade(base, 10))
        _wrap_hline(c, px - 2, y_deck - 9, 5, shade(base, 16))
        # Tiny overhead wire segment
        _wrap_hline(c, px, y_deck - 8, span_step, with_alpha(shade(base, 24), 100))
        # Viaduct concrete support pier
        _wrap_rect(c, px - 2, y_deck + 6, 5, max(1, h - y_deck - 6), shade(base, -12))
        _wrap_vline(c, px - 2, y_deck + 6, max(1, h - y_deck - 6), shade(base, 2))
    # Subtle commuter train silhouette gliding on one span
    for tx in (64, 310):
        _wrap_rect(c, tx, y_deck - 4, 46, 4, shade(base, 18))
        _wrap_hline(c, tx, y_deck - 2, 46, (108, 148, 114, 255))  # muted Yamanote green stripe!
        for wx in range(tx + 3, tx + 44, 5):
            _wrap_rect(c, wx, y_deck - 3, 3, 2, shade(base, 48))


def _make_tokyo_midground(seed: int, rail_y: int, tall_bias: int) -> Canvas:
    w, h = 480, 97
    base = MID_SKYLINE_BASE  # (100, 106, 125, 255)
    c = Canvas(w, h)
    rng = random.Random(seed)

    sign_palettes = [
        ((178, 106, 122, 255), (232, 178, 188, 255)),  # muted neon rose
        ((106, 152, 176, 255), (178, 218, 232, 255)),  # muted neon cyan
        ((182, 166, 122, 255), (232, 222, 176, 255)),  # warm cream/amber
        ((134, 164, 128, 255), (192, 218, 186, 255)),  # konbini sage green
    ]

    x = 0
    while x < w:
        bw = rng.randint(14, 26)
        bh = rng.randint(36 + tall_bias, 76 + tall_bias // 2)
        bh = min(84, bh)
        top = h - bh
        body = shade(base, rng.randint(-12, 12))
        hi = shade(body, 18)
        dk = shade(body, -16)

        _wrap_rect(c, x, top, bw, bh, body)
        _wrap_hline(c, x, top, bw, hi)
        _wrap_vline(c, x, top, bh, shade(body, 8))
        _wrap_vline(c, x + bw - 1, top, bh, dk)

        # Rooftop parapet, AC unit, or safety fence
        roof_roll = rng.random()
        if roof_roll < 0.45:
            _draw_rooftop_fence(c, x, top, bw, shade(base, 24))
        elif roof_roll < 0.72 and bw >= 16:
            _wrap_rect(c, x + 3, top - 4, 6, 4, shade(body, 6))
            _wrap_hline(c, x + 3, top - 4, 6, hi)
        elif bw >= 18:
            # Tiny rooftop elevator bulkhead + blinking aviation beacon
            _wrap_rect(c, x + bw // 2 - 4, top - 6, 8, 6, shade(body, -4))
            _wrap_hline(c, x + bw // 2 - 4, top - 6, 8, hi)
            _wrap_vline(c, x + bw // 2, top - 11, 5, shade(base, 22))
            if rng.random() < 0.55:
                _wrap_set(c, x + bw // 2, top - 12, (206, 112, 108, 255))

        # Horizontal floor ledges for authentic Tokyo concrete mid-rise rhythm
        for ly in range(top + 7, h - 18, 9):
            _wrap_hline(c, x + 1, ly, bw - 2, shade(body, -6))

        # Tiny glowing apartment window grids (warm amber + cool office blue)
        win_warm = (182, 174, 152, 255)
        win_cool = (146, 160, 178, 255)
        win_dim = shade(body, -16)
        step_x = 4 if bw <= 18 else 5
        for wy in range(top + 4, h - 16, 6):
            for wx in range(x + 2, x + bw - 3, step_x):
                r = hash2d(wx, wy, seed) % 10
                if r == 0:
                    _wrap_rect(c, wx, wy, 2, 3, win_warm)
                elif r == 1:
                    _wrap_rect(c, wx, wy, 2, 3, win_cool)
                elif r in (2, 3, 4):
                    _wrap_rect(c, wx, wy, 2, 3, win_dim)

        # Glowing vertical signage strips along dense zakkyo edges
        if rng.random() < 0.42:
            scol, sglow = sign_palettes[rng.randrange(len(sign_palettes))]
            sy = top + rng.randint(4, 14)
            slen = min(rng.randint(12, 26), max(8, h - 22 - sy))
            sx = x - 1 if rng.random() < 0.5 else x + bw - 2
            _draw_vertical_sign(c, sx, sy, slen, scol, sglow, seed)

        x += bw + (0 if rng.random() < 0.80 else rng.randint(1, 3))

    # Elevated rail bridge edge running seamlessly across the skyline
    _draw_elevated_rail_bridge(c, rail_y, h, base, span_step=48 if tall_bias > 0 else 40)

    # Bottom gradient blend straight into MID_SKYLINE_BASE -> zero visible seam!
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


def make_midground1_tokyo() -> Canvas:
    return _make_tokyo_midground(seed=5101, rail_y=70, tall_bias=6)


def make_midground2_tokyo() -> Canvas:
    return _make_tokyo_midground(seed=5207, rail_y=64, tall_bias=0)


# =============================================================================
# 8. BOMB (40x80 RGBA, 1x2 vertical 40x40)
#    Giant falling glowing vending machine / "残業" red stamp block
#    Top cell (0..39): plunging downward with speed lines & glowing drink case
#    Bottom cell (40..79): cracked & smashed with amber sparks & scorch puff
# =============================================================================

def _stamp_zangyo_block(c: Canvas, ox: int, oy: int, cracked: bool) -> None:
    """Bold crimson hanko-style '残業' stamp badge on the vending machine front."""
    if not cracked:
        c.rect(ox, oy, 20, 9, TY.STAMP_DK)
        c.rect(ox + 1, oy + 1, 18, 7, TY.STAMP_RED)
        c.stroke_rect(ox + 1, oy + 1, 18, 7, TY.STAMP_HI)
        g_col = P.WHITE
    else:
        c.rect(ox, oy, 20, 9, shade(TY.STAMP_DK, -12))
        c.rect(ox + 1, oy + 1, 18, 7, shade(TY.STAMP_RED, -36))
        c.stroke_rect(ox + 1, oy + 1, 18, 7, shade(TY.STAMP_HI, -48))
        g_col = shade(TY.VEND_SH, -18)
    # 残 (crisp open-stroke 7x5 glyph)
    glyph_zan = [
        "1110101",
        "0101111",
        "1110100",
        "0101111",
        "1010101",
    ]
    # 業 (crisp open-stroke 7x5 glyph)
    glyph_gyo = [
        "0101010",
        "1111111",
        "0011100",
        "1111111",
        "1001001",
    ]
    for gy, row in enumerate(glyph_zan):
        for gx, ch in enumerate(row):
            if ch == "1":
                c.set(ox + 2 + gx, oy + 2 + gy, g_col)
    for gy, row in enumerate(glyph_gyo):
        for gx, ch in enumerate(row):
            if ch == "1":
                c.set(ox + 11 + gx, oy + 2 + gy, g_col)


def make_bomb_tokyo() -> Canvas:
    c = Canvas(40, 80)
    for spent in (False, True):
        oy = 40 if spent else 0
        body_y = oy + (10 if spent else 7)
        body_h = 24 if spent else 29
        # Main red vending machine cabinet
        c.rect(8, body_y, 24, body_h, TY.VEND_RED_DK if not spent else shade(TY.VEND_RED_DK, -14))
        c.rect(9, body_y + 1, 22, body_h - 2, TY.VEND_RED if not spent else shade(TY.VEND_RED, -42))
        c.hline(9, body_y + 1, 22, TY.VEND_RED_HI if not spent else TY.VEND_RED_DK)
        c.vline(9, body_y + 1, body_h - 2, TY.VEND_RED_HI if not spent else shade(TY.VEND_RED, -24))

        # Top white fascia + glowing drink display window
        c.rect(11, body_y + 3, 18, 9, TY.VEND_WHITE if not spent else TY.VEND_SH)
        win_col = TY.VEND_GLOW if not spent else P.SHADOW
        c.rect(12, body_y + 4, 16, 7, win_col)
        if not spent:
            # Tiny brightly lit drink cans
            c.hline(12, body_y + 7, 16, TY.VEND_GLOW_DIM)
            cans = (TY.VEND_RED, TY.CAN_BLUE, TY.CAN_GRN, TY.CAN_YLW, TY.CAN_PNK)
            for idx in range(5):
                c.rect(13 + idx * 3, body_y + 5, 2, 2, cans[idx])
                c.rect(13 + idx * 3, body_y + 8, 2, 2, cans[(idx + 2) % 5])
            # Falling white speed streaks
            c.vline(6, oy + 2, 7, with_alpha(P.WHITE, 195))
            c.vline(13, oy + 1, 5, with_alpha(P.WHITE, 175))
            c.vline(27, oy + 1, 5, with_alpha(P.WHITE, 175))
            c.vline(34, oy + 3, 7, with_alpha(P.WHITE, 190))
            # Soft bottom glow flare
            c.hline(10, body_y + body_h, 20, with_alpha(TY.VEND_GLOW, 110))
        else:
            # Dark shattered glass cracks + amber electrical sparks
            c.line(13, body_y + 4, 24, body_y + 11, TY.SPARK)
            c.line(26, body_y + 5, 14, body_y + 10, TY.VEND_RED_HI)
            c.set(18, body_y + 7, TY.SPARK_HOT)
            c.set(25, body_y + 9, TY.SPARK_HOT)
            # Flying shards & scorch puff below impact
            c.set(5, oy + 28, TY.VEND_GLOW_DIM)
            c.set(35, oy + 26, TY.VEND_RED_HI)
            c.set(34, oy + 20, TY.SPARK)
            c.set(7, oy + 16, TY.SPARK_HOT)
            c.dither_circle(20, oy + 35, 10.0, with_alpha(P.DEEP, 165), 0.78)

        # Bold crimson "残業" red stamp block across center front
        _stamp_zangyo_block(c, 10, body_y + 13, cracked=spent)

        # Recessed dark dispensing slot near bottom
        slot_y = body_y + body_h - 6
        c.rect(12, slot_y, 16, 4, TY.VEND_SLOT)
        if not spent:
            c.hline(12, slot_y, 16, TY.VEND_RED_DK)
        else:
            c.line(11, slot_y + 1, 29, body_y + 12, P.VOID)

    return c


# =============================================================================
# 9. DARK TOWER (128x128 RGBA)
#    Tall Tokyo Tower lattice silhouette with a playful distant giant lizard/kaiju
#    silhouette peeking beside it in muted skyline grey.
# =============================================================================

def make_dark_tower_tokyo() -> Canvas:
    c = Canvas(128, 128)
    tw_dark = (40, 44, 54, 255)
    tw_mid = (54, 58, 70, 255)
    tw_hi = (76, 82, 96, 255)
    tw_deck = (64, 68, 82, 255)
    kaiju = (46, 50, 62, 255)
    kaiju_hi = (68, 74, 88, 255)
    kaiju_eye = (158, 164, 178, 255)

    cx = 54
    # Tall slender Tokyo Tower antenna spire
    c.rect(cx - 1, 2, 3, 24, tw_mid)
    c.vline(cx, 0, 26, tw_hi)
    c.set(cx, 0, (124, 96, 98, 255))  # muted distant beacon

    # Upper observation deck (250m)
    c.rect(cx - 7, 26, 15, 6, tw_deck)
    c.hline(cx - 7, 26, 15, tw_hi)
    c.hline(cx - 6, 32, 13, tw_dark)

    # Tapered steel lattice legs with crisp transparent X-bracing cutouts!
    def half_width(y: int) -> float:
        t = max(0.0, (y - 32) / 96.0)
        return 4.5 + 26.5 * (t ** 1.48)

    for y in range(32, 128):
        hw = half_width(y)
        xl = int(round(cx - hw))
        xr = int(round(cx + hw))
        leg_t = 3 if y < 86 else 5
        c.rect(xl, y, leg_t, 1, tw_dark)
        c.rect(xr - leg_t + 1, y, leg_t, 1, tw_dark)
        c.set(xl, y, tw_hi)
        c.set(xr, y, tw_mid)

    # Diagonal lattice cross-bracing bays
    bays = [(32, 46), (46, 62), (62, 74), (74, 92), (92, 108)]
    for y0, y1 in bays:
        l0, r0 = cx - half_width(y0) + 2, cx + half_width(y0) - 2
        l1, r1 = cx - half_width(y1) + 2, cx + half_width(y1) - 2
        c.hline(int(round(l0)), y0, int(round(r0 - l0)) + 1, tw_mid)
        c.line(l0, y0, r1, y1, tw_mid)
        c.line(r0, y0, l1, y1, tw_dark)
        c.line(l0 + 1, y0, r1 + 1, y1, tw_dark)

    # Main observation deck (150m)
    c.rect(cx - 16, 68, 33, 9, tw_deck)
    c.hline(cx - 16, 68, 33, tw_hi)
    c.hline(cx - 15, 76, 31, tw_dark)
    # Subtle muted deck window strip
    for wx in range(cx - 13, cx + 14, 4):
        c.rect(wx, 71, 2, 2, tw_hi)

    # Lower arched ground opening strut silhouette
    c.polygon([
        (cx - 17, 128), (cx - 14, 110), (cx, 104), (cx + 14, 110), (cx + 17, 128),
        (cx + 12, 128), (cx + 10, 114), (cx, 109), (cx - 10, 114), (cx - 12, 128),
    ], tw_dark)
    # Horizontal tie bar above arch
    c.rect(cx - 21, 104, 43, 3, tw_mid)
    c.hline(cx - 21, 104, 43, tw_hi)

    # Playful distant giant lizard / kaiju silhouette peeking beside the tower!
    # Head & snout facing left toward Tokyo Tower
    kaiju_body = [
        (78, 68), (82, 62), (91, 60), (96, 64), (99, 72),
        (104, 84), (109, 102), (116, 114), (124, 122), (124, 128),
        (79, 128), (82, 114), (80, 98), (84, 86), (82, 76), (76, 73),
    ]
    c.polygon(kaiju_body, kaiju)
    # Upper rim highlight on head & back
    c.line(78, 68, 82, 62, kaiju_hi)
    c.line(82, 62, 91, 60, kaiju_hi)
    c.line(91, 60, 96, 64, kaiju_hi)
    # Playful cheeky tucked jaw + tiny claw arm peeking toward tower
    c.polygon([(76, 73), (84, 73), (82, 77), (78, 76)], tw_dark)
    c.polygon([(76, 90), (83, 88), (84, 93), (77, 94)], kaiju)
    c.set(75, 91, kaiju_hi)
    c.set(75, 93, kaiju_hi)
    # Signature jagged dorsal fins marching down back & tail!
    fins = [
        ((95, 65), (101, 62), (99, 70)),
        ((99, 72), (106, 71), (102, 79)),
        ((103, 81), (111, 80), (106, 89)),
        ((107, 91), (115, 92), (109, 100)),
        ((111, 102), (119, 104), (113, 110)),
        ((116, 112), (123, 114), (119, 119)),
    ]
    for p1, p2, p3 in fins:
        c.polygon([p1, p2, p3], kaiju_hi)
    # Tiny distant glowing eye glint peeking cheerfully at Tokyo Tower
    c.set(84, 66, kaiju_eye)
    c.set(85, 66, kaiju_hi)

    return c


# =============================================================================
# Catalog, optional preview contact sheets, and CLI
# =============================================================================

def build_catalog() -> dict[str, Callable[[], Canvas]]:
    return {
        "player": lambda: make_player_stage_tokyo(0),
        "player-stage1": lambda: make_player_stage_tokyo(1),
        "player-stage2": lambda: make_player_stage_tokyo(2),
        "player-stage3": lambda: make_player_stage_tokyo(3),
        "player-stage4": lambda: make_player_stage_tokyo(4),
        "obstacles": make_obstacles_tokyo,
        "obstacles2": make_obstacles2_tokyo,
        "flight-pickup": make_flight_pickup_tokyo,
        "flight-coat-wing": make_flight_coat_wing_tokyo,
        "flight-paper-plane": make_flight_paper_plane_tokyo,
        "background-trimmed": make_background_tokyo,
        "midground1-trimmed": make_midground1_tokyo,
        "midground2-trimmed": make_midground2_tokyo,
        "bomb": make_bomb_tokyo,
        "dark_tower-filled": make_dark_tower_tokyo,
    }


def write_preview_sheets(out_dir: Path, preview_dir: Path) -> None:
    """Write enlarged contact sheets for visual QA (outside git repo)."""
    preview_dir.mkdir(parents=True, exist_ok=True)
    bg = (198, 204, 212, 255)

    # 1. Tokyo salaryman 5-stage contact sheet
    indices = [0, 3, 6, 10, 14, 17, 22, 28, 32]
    cell = 96
    sheet = Image.new("RGBA", (len(indices) * cell, 5 * cell), bg)
    for st in range(5):
        fname = "player.png" if st == 0 else f"player-stage{st}.png"
        pimg = Image.open(out_dir / fname).convert("RGBA")
        for col, idx in enumerate(indices):
            crop = pimg.crop((idx * 30, 0, (idx + 1) * 30, 30)).resize((cell - 6, cell - 6), Image.NEAREST)
            sheet.alpha_composite(crop, (col * cell + 3, st * cell + 3))
    sheet.save(preview_dir / "tokyo_runner.png")

    # 2. Props, flight cranes, bomb & dark tower contact sheet
    props = Image.new("RGBA", (960, 360), (74, 80, 96, 255))

    def paste_scaled(name: str, x: int, y: int, scale: int,
                     crop: Tuple[int, int, int, int] | None = None) -> None:
        im = Image.open(out_dir / f"{name}.png").convert("RGBA")
        if crop:
            im = im.crop(crop)
        im = im.resize((im.width * scale, im.height * scale), Image.NEAREST)
        props.alpha_composite(im, (x, y))

    paste_scaled("obstacles", 16, 20, 4)
    paste_scaled("obstacles2", 340, 20, 4)
    paste_scaled("flight-pickup", 520, 32, 4)
    paste_scaled("flight-coat-wing", 16, 130, 4)
    paste_scaled("flight-paper-plane", 190, 130, 4)
    paste_scaled("bomb", 380, 118, 3, crop=(0, 0, 40, 40))
    paste_scaled("bomb", 520, 118, 3, crop=(0, 40, 40, 80))
    paste_scaled("dark_tower-filled", 688, 60, 2)
    props.save(preview_dir / "tokyo_props.png")

    # 3. Seamless skyline tiling preview (2x horizontal tile to inspect seams)
    sky = Image.new("RGBA", (960, 260), (168, 174, 188, 255))
    bg_s = Image.open(out_dir / "background-trimmed.png").convert("RGBA")
    m1 = Image.open(out_dir / "midground1-trimmed.png").convert("RGBA")
    m2 = Image.open(out_dir / "midground2-trimmed.png").convert("RGBA")
    sky.alpha_composite(bg_s, (0, 22))
    sky.alpha_composite(bg_s, (480, 22))
    sky.alpha_composite(m1, (0, 62))
    sky.alpha_composite(m1, (480, 62))
    sky.alpha_composite(m2, (0, 159))
    sky.alpha_composite(m2, (480, 159))
    sky.save(preview_dir / "tokyo_skylines.png")


def main() -> None:
    parser = argparse.ArgumentParser(description="Generate original Verge Tokyo pixel-art pack.")
    parser.add_argument("--out", default="Assets/images/city/tokyo", help="Output directory for PNGs")
    parser.add_argument("--preview", default="", help="Optional directory for preview contact sheets")
    args = parser.parse_args()

    out_dir = Path(args.out)
    out_dir.mkdir(parents=True, exist_ok=True)
    cat = build_catalog()
    for name, fn in sorted(cat.items()):
        canvas = fn()
        canvas.save(out_dir / f"{name}.png")
    print(f"Generated {len(cat)} original Tokyo PNGs in {out_dir}")

    if args.preview:
        pdir = Path(args.preview)
        write_preview_sheets(out_dir, pdir)
        print(f"Wrote preview sheets to {pdir}")


if __name__ == "__main__":
    main()
