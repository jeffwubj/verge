#!/usr/bin/env python3
"""Deterministic generator for Verge's original Bangkok (曼谷) city pixel-art pack.

Generates 15 RGBA PNGs directly into Assets/images/city/bangkok/ matching the exact
dimensions, frame layouts, and tint-friendly skyline luminance of Assets/images/.

Reuses Canvas, P, IK helpers, and shading utilities from scripts/generate_art.py
without modifying any existing repository files.

Usage:
    python3 scripts/generate_city_bangkok.py
    python3 scripts/generate_city_bangkok.py --out Assets/images/city/bangkok
    python3 scripts/generate_city_bangkok.py --preview /tmp/verge-bangkok-preview
"""

from __future__ import annotations

import argparse
import math
import random
import sys
from pathlib import Path
from typing import Callable, Tuple

from PIL import Image

SCRIPT_DIR = Path(__file__).resolve().parent
if str(SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPT_DIR))

from generate_art import (  # noqa: E402
    BG_SKYLINE_BASE,
    MID_SKYLINE_BASE,
    RGBA,
    Canvas,
    P,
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
# BANGKOK PALETTE (Hero, Street Props, Flight, Neon Signboard)
# Skylines stay neutral cool-slate so Theme.swift tints all 7 themes cleanly.
# =============================================================================

class BP:
    # Hero skin & hair (warm Southeast Asian tone, wind-swept commuter hair)
    SKIN = (224, 178, 138, 255)
    SKIN_SHADE = (182, 138, 102, 255)
    SKIN_HI = (244, 210, 176, 255)
    HAIR = (32, 28, 30, 255)
    HAIR_HI = (68, 58, 62, 255)
    GLASSES = (232, 244, 252, 255)

    # Outer light windbreaker / sun-shirt (stages 0..2)
    WIND = (206, 218, 208, 255)
    WIND_HI = (236, 244, 236, 255)
    WIND_SHADE = (154, 170, 160, 255)
    WIND_DARK = (112, 128, 118, 255)

    # Teal & coral tropical print shirt (visible under windbreaker & hero in stage 3)
    TROP_TEAL = (44, 158, 152, 255)
    TROP_TEAL_HI = (92, 198, 188, 255)
    TROP_TEAL_DK = (26, 108, 108, 255)
    TROP_CORAL = (238, 104, 86, 255)
    TROP_GOLD = (248, 206, 98, 255)

    # Ribbed white tank top (stage 4)
    TANK = (242, 244, 248, 255)
    TANK_RIB = (204, 212, 224, 255)

    # Cropped dark commuter shorts / trousers
    SHORT = (52, 58, 72, 255)
    SHORT_HI = (86, 96, 116, 255)
    SHORT_BACK = (34, 38, 48, 255)

    # Crossbody canvas bag & strap (stage 0)
    BAG = (176, 156, 118, 255)
    BAG_HI = (212, 192, 152, 255)
    BAG_DK = (116, 96, 66, 255)
    STRAP = (92, 74, 52, 255)

    # Sandals (stages 0..1)
    SANDAL = (112, 74, 48, 255)
    SANDAL_HI = (162, 114, 78, 255)
    SANDAL_SOLE = (42, 34, 30, 255)

    # Thai iced tea (Cha Yen)
    TEA = (236, 122, 42, 255)
    TEA_DK = (182, 78, 24, 255)
    TEA_MILK = (250, 242, 228, 255)
    TEA_ICE = (218, 242, 248, 255)
    STRAW = (52, 178, 124, 255)

    # Street props: coconuts, bamboo, market stools, tuk-tuk, cooler
    COCO = (96, 154, 72, 255)
    COCO_HI = (146, 198, 98, 255)
    COCO_DK = (58, 102, 46, 255)
    COCO_SHELL = (138, 104, 72, 255)
    BAMBOO = (176, 140, 86, 255)
    BAMBOO_HI = (214, 182, 118, 255)
    BAMBOO_DK = (116, 86, 48, 255)

    TUK_BLUE = (48, 112, 192, 255)
    TUK_BLUE_HI = (94, 162, 232, 255)
    TUK_GOLD = (242, 194, 54, 255)
    TUK_GOLD_HI = (255, 228, 124, 255)
    TUK_RED = (212, 68, 64, 255)

    STOOL_CYAN = (46, 148, 206, 255)
    STOOL_HI = (102, 192, 236, 255)
    STOOL_DK = (28, 96, 144, 255)
    BUCKET_RED = (214, 54, 56, 255)
    BUCKET_HI = (246, 104, 96, 255)
    BUCKET_DK = (142, 32, 36, 255)

    COOLER = (64, 154, 168, 255)
    COOLER_HI = (122, 204, 214, 255)
    COOLER_DK = (38, 102, 116, 255)

    # BTS Skytrain green
    BTS_GREEN = (44, 152, 92, 255)
    BTS_GREEN_HI = (104, 204, 138, 255)
    BTS_GREEN_DK = (28, 102, 62, 255)

    # Golden lotus & Yi Peng lantern glow
    GOLD = (244, 186, 56, 255)
    GOLD_HI = (255, 226, 120, 255)
    GOLD_DK = (176, 116, 30, 255)
    CORE = (255, 250, 218, 255)
    AMBER = (242, 142, 48, 255)
    AMBER_DK = (168, 82, 28, 255)
    SILK_CORAL = (232, 98, 68, 255)
    SILK_CORAL_DK = (158, 54, 40, 255)

    # Neon signboard (bomb)
    NEON_MAG = (244, 72, 178, 255)
    NEON_MAG_HI = (255, 198, 236, 255)
    NEON_MAG_DK = (152, 32, 108, 255)
    NEON_AMB = (252, 186, 62, 255)
    NEON_AMB_HI = (255, 240, 178, 255)
    NEON_AMB_DK = (168, 104, 26, 255)
    STEEL = (68, 74, 88, 255)
    STEEL_HI = (128, 136, 152, 255)
    STEEL_DARK = (32, 36, 46, 255)


# =============================================================================
# 1. BANGKOK RUNNER SPRITE SHEETS (1140x30, 38 frames of 30x30 x 5 stages)
#    Stage 0 (player.png):     Light windbreaker over teal/coral tropical shirt
#                              + canvas crossbody bag + orange Thai iced tea + sandals
#    Stage 1 (player-stage1):  Crossbody bag & tea cup gone
#    Stage 2 (player-stage2):  Sandals gone (barefoot)
#    Stage 3 (player-stage3):  Windbreaker off, tropical shirt billowing behind
#    Stage 4 (player-stage4):  Crisp white ribbed tank top + barefoot + flying sweat
#    Frame layout: 0..15 run, 16..19 jump, 20..26 fall, 27..37 stumble (28 = slide)
# =============================================================================

def _draw_thai_tea_cup(c: Canvas, cx: float, cy: float, ox: int, tilt: float = 0.0) -> None:
    """Tiny iconic orange Thai iced tea cup with milk swirl & green straw."""
    # ---- Bangkok runner polish: cleaner tea straw clamp & windbreaker edge contrast ----
    bx = max(ox + 1, min(ox + 25, int(round(ox + cx - 2.0))))
    by = max(4, min(22, int(round(cy - 1.5))))
    # Straw sticking out top
    sx = bx + 2 + (1 if tilt > 0.2 else 0)
    c.set(sx, by - 2, BP.STRAW)
    c.set(sx, by - 1, BP.STRAW)
    # Milk cap & rim
    c.hline(bx, by, 4, BP.TEA_MILK)
    c.set(bx, by, BP.TEA_ICE)
    # Tapered orange tea cup
    c.rect(bx, by + 1, 4, 2, BP.TEA)
    c.set(bx + 3, by + 1, BP.TEA_DK)
    c.set(bx + 1, by + 1, BP.TEA_MILK)  # milk swirl highlight
    c.hline(bx, by + 3, 4, BP.TEA_DK)
    c.hline(bx + 1, by + 4, 2, BP.TEA_DK)


def _draw_bangkok_runner_frame(c: Canvas, ox: int, frame: int, stage: int) -> None:
    has_bag = (stage == 0)
    has_tea = (stage == 0)
    has_sandals = (stage <= 1)
    has_windbreaker = (stage <= 2)
    has_tropical = (stage <= 3)

    thigh_l = 6.5
    shin_l = 6.5
    upper_arm_l = 4.6
    forearm_l = 4.5

    def draw_leg_ik(hx: float, hy: float, fx: float, fy: float, is_front: bool, toe_pitch: float = 0.0) -> None:
        kx, ky, afx, afy = _solve_ik(hx, hy, fx, fy, thigh_l, shin_l, bend_dir=-1.0)
        shorts_c = BP.SHORT if is_front else BP.SHORT_BACK
        skin_c = BP.SKIN if is_front else BP.SKIN_SHADE
        fy_cl = min(28.0, afy)

        # Thigh in cropped dark commuter shorts, knee & calf in warm skin
        c.capsule(ox + hx, hy, ox + kx, ky, 1.55, shorts_c)
        if is_front:
            c.line(ox + hx + 0.8, hy, ox + kx + 0.8, ky, BP.SHORT_HI)
        # Hem accent just above knee
        mx = hx * 0.18 + kx * 0.82
        my = hy * 0.18 + ky * 0.82
        c.capsule(ox + mx, my, ox + kx, ky, 1.35, skin_c)
        c.capsule(ox + kx, ky, ox + afx, fy_cl, 1.15, skin_c)
        if is_front:
            c.set(ox + int(round(kx + 0.7)), int(round(ky - 0.3)), BP.SKIN_HI)

        foot_y = min(28.5, afy)
        toe_x = afx + 2.6
        toe_y = max(22.0, min(28.5, foot_y + toe_pitch))
        if has_sandals:
            # Thin dark sole + warm skin foot + tan leather strap across arch
            c.capsule(ox + afx - 0.5, foot_y + 0.3, ox + toe_x, toe_y + 0.3, 0.75, BP.SANDAL_SOLE)
            c.capsule(ox + afx - 0.2, foot_y - 0.2, ox + toe_x - 0.3, toe_y - 0.2, 0.65, skin_c)
            strap_x = afx * 0.45 + toe_x * 0.55
            strap_y = foot_y * 0.45 + toe_y * 0.55 - 0.3
            c.set(ox + int(round(strap_x)), min(28, int(round(strap_y))), BP.SANDAL_HI if is_front else BP.SANDAL)
            c.set(ox + int(round(afx - 0.2)), min(28, int(round(foot_y - 0.4))), BP.SANDAL)
        else:
            # Barefoot! Clean warm ankle + toes with bright toe glint
            c.capsule(ox + afx - 0.3, foot_y, ox + afx + 2.2, min(28.5, foot_y + toe_pitch * 0.6), 0.8, skin_c)
            c.set(ox + int(round(afx)), min(27, int(round(foot_y - 1.0))), skin_c)
            if is_front:
                c.set(ox + int(round(afx + 2.1)), min(28, int(round(foot_y))), BP.SKIN_HI)

    def draw_arm_ik(sx: float, sy: float, hx: float, hy: float, is_front: bool,
                    carry_tea: bool = False) -> None:
        ex, ey, ahx, ahy = _solve_ik(sx, sy, hx, hy, upper_arm_l, forearm_l, bend_dir=1.0)
        if has_windbreaker:
            upper_c = BP.WIND if is_front else BP.WIND_SHADE
            fore_c = BP.WIND if is_front else BP.WIND_SHADE
            cuff_c = BP.WIND_HI if is_front else BP.WIND_DARK
        elif has_tropical:
            # Rolled short tropical sleeve + bare forearm
            upper_c = BP.TROP_TEAL if is_front else BP.TROP_TEAL_DK
            fore_c = BP.SKIN if is_front else BP.SKIN_SHADE
            cuff_c = BP.TROP_CORAL if is_front else None
        else:
            upper_c = BP.SKIN if is_front else BP.SKIN_SHADE
            fore_c = upper_c
            cuff_c = None

        c.capsule(ox + sx, sy, ox + ex, ey, 1.2, upper_c)
        c.capsule(ox + ex, ey, ox + ahx, ahy, 1.0, fore_c)
        if is_front and has_windbreaker:
            c.line(ox + sx + 0.6, sy, ox + ex + 0.6, ey, BP.WIND_HI)
        if cuff_c is not None:
            if has_windbreaker:
                c.set(ox + int(round(ahx * 0.78 + ex * 0.22)), int(round(ahy * 0.78 + ey * 0.22)), cuff_c)
            else:
                c.set(ox + int(round(ex)), int(round(ey)), cuff_c)
        c.circle(ox + ahx, ahy, 0.85, BP.SKIN if is_front else BP.SKIN_SHADE)

        if carry_tea:
            _draw_thai_tea_cup(c, ahx, ahy - 1.5, ox, tilt=(ahx - sx) * 0.05)

    def draw_outer_billow(hx: float, hy: float, sx: float, sy: float, wave: float, lift: float) -> None:
        """Trailing fabric behind the runner: open windbreaker (0..2) or tropical shirt hem (3)."""
        if has_windbreaker:
            drape = min(2.4, max(0.0, lift * 0.45))
            hem_y = min(25.5, hy + 5.2 - drape * 0.5)
            back_x = hx - 4.2 - drape * 0.95 + math.sin(wave) * 0.8
            c.polygon([
                (ox + sx - 1.5, sy + 2.0),
                (ox + hx + 0.2, hy - 0.6),
                (ox + hx - 0.6, hem_y - 0.2),
                (ox + back_x, hem_y - 0.6),
                (ox + hx - 2.6, hy + 1.8),
            ], BP.WIND_SHADE)
            c.polygon([
                (ox + sx - 1.2, sy + 1.4),
                (ox + hx + 0.1, hy - 0.8),
                (ox + hx - 0.9, hem_y - 1.0),
                (ox + back_x + 0.4, hem_y - 1.2),
                (ox + hx - 2.2, hy + 1.2),
            ], BP.WIND)
            c.line(ox + sx - 1.2, sy + 1.6, ox + back_x + 0.3, hem_y - 1.1, BP.WIND_HI)
            c.hline(ox + int(round(back_x)), int(round(hem_y - 0.8)), max(2, int(round(hx - 0.7 - back_x))), BP.WIND_DARK)
        elif has_tropical:
            # Bright tropical print shirt billowing widely behind (stage 3 signature!)
            drape = min(3.2, 1.0 + max(0.0, lift * 0.55))
            hem_y = min(23.8, hy + 3.2 - drape * 0.25)
            back_x = hx - 5.2 - drape * 0.85 + math.sin(wave) * 1.1
            c.polygon([
                (ox + sx - 1.6, sy + 1.6),
                (ox + hx + 0.2, hy - 0.4),
                (ox + hx - 1.0, hem_y + 0.4),
                (ox + back_x, hem_y - 0.6 + math.sin(wave) * 0.7),
                (ox + back_x + 0.8, hy - 1.8 + math.cos(wave) * 0.6),
            ], BP.TROP_TEAL)
            c.line(ox + sx - 1.5, sy + 1.6, ox + back_x + 0.6, hy - 1.6 + math.cos(wave) * 0.6, BP.TROP_TEAL_HI)
            # Coral & gold tropical blossom speckles on the billowing tail
            c.set(ox + int(round((hx + back_x) * 0.5)), int(round((hy + hem_y) * 0.5 - 0.6)), BP.TROP_CORAL)
            c.set(ox + int(round(back_x + 2.0)), int(round(hem_y - 1.2)), BP.TROP_GOLD)
            c.set(ox + int(round(hx - 2.4)), int(round(hy + 0.4)), BP.TROP_CORAL)

    def draw_torso(hx: float, hy: float, sx: float, sy: float, wave: float) -> None:
        dx, dy = sx - hx, sy - hy
        nx, ny = -dy, dx
        ln = max(1e-4, math.hypot(nx, ny))
        nx, ny = nx / ln, ny / ln

        if has_windbreaker:
            body_col = BP.WIND
        elif has_tropical:
            body_col = BP.TROP_TEAL
        else:
            body_col = BP.TANK

        poly = [
            (ox + sx + nx * 2.2, sy + ny * 2.2),
            (ox + sx - nx * 2.0, sy - ny * 2.0),
            (ox + hx - nx * 1.8, hy - ny * 1.8),
            (ox + hx + nx * 2.2, hy + ny * 2.2),
        ]
        c.polygon(poly, body_col)

        if has_windbreaker:
            # Open front showing vibrant teal/coral tropical shirt underneath
            c.line(ox + sx + 1.4, sy - 0.2, ox + hx + 1.2, hy - 0.2, BP.TROP_TEAL)
            c.line(ox + sx + 1.9, sy + 0.2, ox + hx + 1.7, hy + 0.2, BP.TROP_TEAL_HI)
            # Tropical print pops inside open windbreaker
            mid_x = sx * 0.55 + hx * 0.45 + 1.4
            mid_y = sy * 0.55 + hy * 0.45
            c.set(ox + int(round(mid_x)), int(round(mid_y)), BP.TROP_CORAL)
            c.set(ox + int(round(mid_x + 0.4)), int(round(mid_y - 1.6)), BP.TROP_GOLD)
            c.set(ox + int(round(mid_x - 0.2)), int(round(mid_y + 1.5)), BP.TROP_CORAL)
            # Light windbreaker shoulder highlight, defined back seam & collar
            c.line(ox + sx - 1.9, sy + 0.2, ox + hx - 2.0, hy + 0.2, BP.WIND_DARK)
            c.line(ox + sx - 1.3, sy, ox + hx - 1.4, hy + 0.2, BP.WIND_HI)
            c.hline(ox + int(round(sx - 2.0)), int(round(sy - 0.8)), 3, BP.WIND_SHADE)
        elif has_tropical:
            # Full vibrant teal shirt with coral & gold tropical motif
            c.line(ox + sx - 1.4, sy, ox + hx - 1.3, hy, BP.TROP_TEAL_DK)
            c.line(ox + sx + 1.4, sy, ox + hx + 1.3, hy, BP.TROP_TEAL_HI)
            c.set(ox + int(round(sx * 0.65 + hx * 0.35 + 0.6)), int(round(sy * 0.65 + hy * 0.35)), BP.TROP_CORAL)
            c.set(ox + int(round(sx * 0.35 + hx * 0.65 - 0.4)), int(round(sy * 0.35 + hy * 0.65)), BP.TROP_GOLD)
            c.set(ox + int(round(sx * 0.45 + hx * 0.55 + 1.2)), int(round(sy * 0.45 + hy * 0.55 + 0.4)), BP.TROP_CORAL)
            # Open camp collar
            c.set(ox + int(round(sx + 1.4)), int(round(sy - 0.4)), BP.SKIN)
        else:
            # Crisp white ribbed tank top + bare shoulder
            c.line(ox + sx + 0.9, sy, ox + hx + 1.1, hy, BP.TANK_RIB)
            c.line(ox + sx - 0.7, sy + 0.4, ox + hx - 0.6, hy, BP.TANK_RIB)
            c.circle(ox + sx + 0.1, sy + 0.5, 1.3, BP.SKIN)

        # Short waistband
        c.hline(ox + int(round(hx - 1.6)), int(round(hy + 0.8)), 4, BP.SHORT_BACK)

        if has_bag:
            # Diagonal crossbody strap + swinging canvas pouch at hip
            c.line(ox + sx + 1.4, sy - 0.4, ox + hx - 2.0, hy + 0.8, BP.STRAP)
            px = max(ox + 1, int(round(ox + hx - 4.4)))
            py = max(4, min(22, int(round(hy - 0.6 + math.sin(wave) * 0.5))))
            c.rect(px, py, 5, 4, BP.BAG_DK)
            c.rect(px + 1, py + 1, 3, 2, BP.BAG)
            c.hline(px, py, 5, BP.BAG_HI)
            c.set(px + 2, py + 2, BP.TROP_CORAL)  # woven tag patch

    def draw_head(hx: float, hy: float, panicked: bool = False) -> None:
        c.circle(ox + hx, hy, 2.65, BP.SKIN)
        c.set(ox + int(round(hx + 2.2)), int(round(hy + 0.2)), BP.SKIN_HI)
        c.set(ox + int(round(hx + 1.0)), int(round(hy + 2.0)), BP.SKIN_SHADE)
        # Tousled dark creative-commuter hair with wind-swept fringe
        c.capsule(ox + hx - 2.2, hy - 1.0, ox + hx + 1.0, hy - 2.2, 1.15, BP.HAIR)
        c.set(ox + int(round(hx - 2.2)), int(round(hy + 0.4)), BP.HAIR)
        c.set(ox + int(round(hx - 0.4)), int(round(hy - 2.6)), BP.HAIR_HI)
        c.set(ox + int(round(hx + 1.8)), int(round(hy - 1.9)), BP.HAIR)
        # Wind-blown tail tuft increases as runner gets frantic
        if stage >= 2:
            c.line(ox + hx - 2.4, hy - 1.2, ox + hx - 4.4, hy - 2.0, BP.HAIR)
        if stage >= 4:
            c.line(ox + hx - 2.2, hy - 2.0, ox + hx - 4.6, hy - 3.2, BP.HAIR_HI)
        # Crisp glasses / commuter shades
        c.rect(ox + int(round(hx + 0.4)), int(round(hy - 0.9)), 2, 2, BP.GLASSES)
        c.set(ox + int(round(hx - 0.4)), int(round(hy - 0.7)), P.VOID)
        if panicked or stage >= 2:
            c.set(ox + int(round(hx + 1.7)), int(round(hy + 1.1)), P.VOID)
        # Sweat drops (subtle in stages 2-3, heavy flying sweat in stage 4!)
        if stage >= 2 and (frame % 4 in (0, 1)):
            c.set(ox + int(round(hx - 3.5)), int(round(hy - 1.8)), P.SWEAT)
        if stage >= 4:
            if frame % 2 == 0:
                c.set(ox + int(round(hx - 4.2)), int(round(hy - 0.4)), P.SWEAT)
                c.set(ox + int(round(hx - 5.2)), int(round(hy - 2.6)), P.WHITE)
            else:
                c.set(ox + int(round(hx - 3.2)), int(round(hy - 3.2)), P.SWEAT)
                c.set(ox + int(round(hx - 4.8)), int(round(hy - 1.4)), P.SWEAT)

    # ---- Slide crouch (frame 28) ----
    if frame == 28:
        hip_x, hip_y = 11.4, 24.0
        sh_x, sh_y = 8.8, 19.2
        draw_outer_billow(hip_x, hip_y, sh_x, sh_y, wave=0.4, lift=2.6)
        draw_arm_ik(sh_x, sh_y + 0.4, 4.2, 27.6, is_front=False)
        draw_leg_ik(hip_x, hip_y, 11.8, 28.3, is_front=False)
        draw_torso(hip_x, hip_y, sh_x, sh_y, wave=0.4)
        draw_leg_ik(hip_x + 0.6, hip_y + 0.2, 22.8, 28.1, is_front=True, toe_pitch=-0.6)
        draw_arm_ik(sh_x + 0.8, sh_y + 0.4, 15.8, 20.6, is_front=True, carry_tea=has_tea)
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
        c.circle(ox + sh_x + 0.4, sh_y - 1.2, 1.25, BP.SKIN)

        ffx_o, ffy_o = _lerp_loop(_RUN_FOOT_OFFSETS, u)
        bfx_o, bfy_o = _lerp_loop(_RUN_FOOT_OFFSETS, u + 0.5)
        f_toe = -1.2 if ffx_o < -3.0 else (0.5 if ffx_o > 4.0 else 0.0)
        b_toe = -1.2 if bfx_o < -3.0 else (0.5 if bfx_o > 4.0 else 0.0)

        fhx_o, fhy_o = _lerp_loop(_RUN_HAND_OFFSETS, u + 0.5)
        bhx_o, bhy_o = _lerp_loop(_RUN_HAND_OFFSETS, u)
        if has_tea:
            # Keeps iced tea steadier in front while running
            fhx_o = max(2.2, fhx_o * 0.5 + 2.4)
            fhy_o = 3.2 + math.sin(phase_rad) * 0.6

        lift = 1.6 + abs(math.sin(phase_rad)) * 1.2
        draw_outer_billow(hip_x, hip_y, sh_x, sh_y, wave=phase_rad * 1.5, lift=lift)
        draw_arm_ik(sh_x, sh_y + 0.4, sh_x + bhx_o, sh_y + bhy_o, is_front=False)
        draw_leg_ik(hip_x, hip_y, hip_x + bfx_o, hip_y + bfy_o, is_front=False, toe_pitch=b_toe)
        draw_torso(hip_x, hip_y, sh_x, sh_y, wave=phase_rad * 1.5)
        draw_leg_ik(hip_x, hip_y, hip_x + ffx_o, hip_y + ffy_o, is_front=True, toe_pitch=f_toe)
        draw_arm_ik(sh_x + 0.3, sh_y + 0.5, sh_x + fhx_o, sh_y + fhy_o, is_front=True, carry_tea=has_tea)
        draw_head(hd_x, hd_y)
        return

    # ---- Jump launch / ascent (16..19) ----
    if frame <= 19:
        t = (frame - 16) / 3.0
        hip_x, hip_y = 14.0, 16.5 - t * 2.0
        sh_x, sh_y = hip_x + 3.4, hip_y - 6.6
        hd_x, hd_y = sh_x + 1.0, sh_y - 3.6
        draw_outer_billow(hip_x, hip_y, sh_x, sh_y, wave=0.8 + t * 1.8, lift=1.0)
        draw_arm_ik(sh_x, sh_y + 0.3, sh_x - 5.2, sh_y + 3.8, is_front=False)
        draw_leg_ik(hip_x, hip_y, hip_x - 5.8, hip_y + 10.6 - t * 1.4, is_front=False, toe_pitch=1.0)
        draw_torso(hip_x, hip_y, sh_x, sh_y, wave=t * 2.0)
        draw_leg_ik(hip_x, hip_y, hip_x + 5.8, hip_y + 7.2 - t * 1.4, is_front=True, toe_pitch=0.6)
        draw_arm_ik(sh_x + 0.3, sh_y + 0.3, sh_x + 5.2, sh_y - 1.6 - t * 1.6, is_front=True, carry_tea=has_tea)
        draw_head(hd_x, hd_y, panicked=True)
        return

    # ---- Airborne / Fall (20..26) ----
    if frame <= 26:
        t = (frame - 20) / 6.0
        wave = t * math.pi * 2.0
        hip_x, hip_y = 14.0, 15.8 + math.sin(wave) * 0.6
        sh_x, sh_y = hip_x + 1.8, hip_y - 6.5
        hd_x, hd_y = sh_x + 1.0, sh_y - 3.6
        draw_outer_billow(hip_x, hip_y, sh_x, sh_y, wave=wave * 1.8, lift=4.6)
        draw_arm_ik(sh_x, sh_y + 0.3, sh_x - 6.0, sh_y - 2.6 + math.sin(wave) * 1.4, is_front=False)
        draw_leg_ik(hip_x, hip_y, hip_x - 6.2 + math.sin(wave) * 1.2, hip_y + 9.2, is_front=False)
        draw_torso(hip_x, hip_y, sh_x, sh_y, wave=wave * 1.8)
        draw_leg_ik(hip_x, hip_y, hip_x + 5.6 - math.sin(wave) * 1.0, hip_y + 9.6, is_front=True)
        draw_arm_ik(sh_x + 0.3, sh_y + 0.3, sh_x + 5.6, sh_y - 2.4 - math.sin(wave) * 1.2, is_front=True, carry_tea=has_tea)
        draw_head(hd_x, hd_y, panicked=True)
        return

    # ---- Stumble / Scramble (27, 29..37) ----
    st = (frame - 27) / 10.0
    lean = math.sin(st * math.pi) * 3.8 + 3.2
    dip = math.sin(st * math.pi) * 3.6
    hip_x, hip_y = 13.0, 17.2 + dip
    sh_x, sh_y = hip_x + lean, hip_y - 6.0
    hd_x, hd_y = sh_x + 1.2, sh_y - 3.4
    draw_outer_billow(hip_x, hip_y, sh_x, sh_y, wave=st * 7.5, lift=1.8)
    draw_arm_ik(sh_x, sh_y + 0.3, sh_x - 5.2, min(27.5, sh_y + 4.4), is_front=False)
    draw_leg_ik(hip_x, hip_y, hip_x - 5.2 + st * 2.2, 28.4, is_front=False)
    draw_torso(hip_x, hip_y, sh_x, sh_y, wave=st * 7.5)
    draw_leg_ik(hip_x, hip_y, hip_x + 5.8, 28.4, is_front=True)
    draw_arm_ik(sh_x + 0.3, sh_y + 0.4, sh_x + 5.2, min(27.8, sh_y + 5.0), is_front=True, carry_tea=has_tea)
    draw_head(hd_x, hd_y, panicked=True)


def make_player_stage(stage: int) -> Canvas:
    c = Canvas(1140, 30)
    for f in range(38):
        _draw_bangkok_runner_frame(c, f * 30, f, stage)
    return c


# =============================================================================
# 2. OBSTACLES (72x18 = 4x18x18) & OBSTACLES2 (36x18 = 2x18x18), bottom-aligned
# =============================================================================

def make_obstacles() -> Canvas:
    c = Canvas(72, 18)

    # Frame 0 (0..17): Glowing night-market signboard stand (warm amber/coral)
    ox = 0
    # Dark steel A-frame stand legs grounded at y=17
    c.line(ox + 2, 17, ox + 4, 12, BP.STEEL_DARK)
    c.line(ox + 15, 17, ox + 13, 12, BP.STEEL_DARK)
    c.hline(ox + 2, 17, 3, P.VOID)
    c.hline(ox + 13, 17, 3, P.VOID)
    c.hline(ox + 4, 14, 10, BP.STEEL)
    # Sign frame & glowing amber/coral lightbox
    c.rect(ox + 2, 2, 14, 11, BP.STEEL_DARK)
    c.stroke_rect(ox + 2, 2, 14, 11, BP.STEEL_HI)
    c.rect(ox + 3, 3, 12, 9, BP.AMBER_DK)
    c.rect(ox + 4, 4, 10, 7, BP.AMBER)
    # Warm coral bottom banner & bright cream glow core
    c.rect(ox + 4, 8, 10, 3, BP.SILK_CORAL)
    c.hline(ox + 4, 4, 10, BP.GOLD_HI)
    # Stylized glowing night-market emblem (bowl + steam + warm border bars, no letters)
    c.hline(ox + 6, 5, 6, BP.GOLD_HI)
    c.set(ox + 7, 4, BP.CORE)
    c.set(ox + 10, 4, BP.CORE)
    c.rect(ox + 5, 6, 8, 2, BP.CORE)
    c.hline(ox + 6, 8, 6, BP.GOLD_HI)
    c.hline(ox + 6, 9, 6, BP.GOLD)
    c.set(ox + 8, 10, BP.CORE)
    c.set(ox + 9, 10, BP.CORE)
    # Subtle outer warm glow pips
    c.set(ox + 1, 5, with_alpha(BP.GOLD_HI, 170))
    c.set(ox + 16, 6, with_alpha(BP.SILK_CORAL, 170))

    # Frame 1 (18..35): Stacked green coconuts in bamboo basket (椰子筐)
    ox = 18
    # Piled green young coconuts (top mound)
    for cx, cy, r in ((23.5, 9.0, 2.7), (28.5, 9.0, 2.7), (31.5, 9.6, 2.4),
                      (25.5, 5.8, 2.6), (29.8, 6.0, 2.4), (27.4, 3.8, 2.1)):
        c.circle(cx, cy, r, BP.COCO_DK)
        c.circle(cx - 0.3, cy - 0.4, max(1.0, r - 0.6), BP.COCO)
        c.set(int(round(cx - 1.0)), int(round(cy - 1.0)), BP.COCO_HI)
    # Top shaved coconut with tiny straw!
    c.hline(26, 2, 3, BP.TEA_MILK)
    c.set(28, 0, BP.STRAW)
    c.set(28, 1, BP.STRAW)
    # Woven bamboo basket grounded at y=17
    c.polygon([(ox + 2, 10), (ox + 16, 10), (ox + 14, 17), (ox + 4, 17)], BP.BAMBOO_DK)
    c.polygon([(ox + 3, 11), (ox + 15, 11), (ox + 13, 16), (ox + 5, 16)], BP.BAMBOO)
    # Rim & woven criss-cross highlight
    c.hline(ox + 2, 10, 14, BP.BAMBOO_HI)
    for wy in (12, 14):
        c.hline(ox + 4, wy, 10, BP.BAMBOO_DK)
        for wx in range(ox + 4, ox + 14, 3):
            c.set(wx + (wy & 1), wy, BP.BAMBOO_HI)
    c.hline(ox + 4, 17, 10, BP.BAMBOO_DK)

    # Frame 2 (36..53): Colorful tuk-tuk mini canopy / roof rack crate
    ox = 36
    # Base crate & tiny rubber wheel edge grounded at y=17
    c.rect(ox + 2, 10, 14, 6, BP.TUK_BLUE)
    c.stroke_rect(ox + 2, 10, 14, 6, P.VOID)
    c.hline(ox + 3, 11, 12, BP.TUK_BLUE_HI)
    c.hline(ox + 3, 13, 12, BP.TUK_GOLD)
    c.rect(ox + 3, 14, 3, 4, P.VOID)
    c.set(ox + 4, 15, P.MID_LIGHT)
    c.rect(ox + 12, 14, 3, 4, P.VOID)
    c.set(ox + 13, 15, P.MID_LIGHT)
    c.rect(ox + 7, 14, 4, 2, BP.TUK_RED)
    # Steel canopy posts
    c.vline(ox + 3, 5, 5, P.LIGHT)
    c.vline(ox + 14, 5, 5, P.LIGHT)
    # Mini striped tuk-tuk canopy roof
    c.polygon([(ox + 1, 5), (ox + 3, 2), (ox + 15, 2), (ox + 17, 5)], BP.TUK_GOLD)
    for sx in (ox + 4, ox + 8, ox + 12):
        c.rect(sx, 2, 2, 3, BP.TUK_RED)
    c.hline(ox + 3, 2, 12, BP.TUK_GOLD_HI)
    c.hline(ox + 1, 5, 16, P.VOID)
    # Tiny headlamp glint
    c.set(ox + 15, 12, BP.CORE)

    # Frame 3 (54..71): Street iced-tea cooler cart with tiny umbrella top
    ox = 54
    # Umbrella pole
    c.vline(ox + 9, 4, 6, BP.STEEL_HI)
    # Tiny striped coral & cream umbrella canopy
    c.polygon([(ox + 2, 5), (ox + 9, 1), (ox + 16, 5)], BP.TEA_MILK)
    for x0 in (ox + 4, ox + 9, ox + 13):
        c.line(ox + 9, 1, x0, 5, BP.SILK_CORAL)
    c.hline(ox + 2, 5, 14, BP.SILK_CORAL_DK)
    c.set(ox + 9, 0, BP.GOLD_HI)
    # Cooler cart box
    c.rect(ox + 2, 9, 13, 6, BP.COOLER)
    c.stroke_rect(ox + 2, 9, 13, 6, P.VOID)
    c.hline(ox + 3, 10, 11, BP.COOLER_HI)
    c.rect(ox + 3, 12, 11, 2, BP.COOLER_DK)
    # Small orange tea dispenser & cup sitting on lid
    c.rect(ox + 4, 6, 4, 3, BP.TEA)
    c.hline(ox + 4, 6, 4, BP.TEA_MILK)
    c.set(ox + 5, 7, BP.TEA_MILK)
    c.rect(ox + 12, 7, 2, 2, BP.TEA)
    c.set(ox + 13, 6, BP.STRAW)
    # Push handle & grounded wheels at y=17
    c.line(ox + 15, 10, ox + 17, 9, BP.STEEL_HI)
    c.rect(ox + 3, 15, 3, 3, P.VOID)
    c.set(ox + 4, 16, P.LIGHT)
    c.rect(ox + 11, 15, 3, 3, P.VOID)
    c.set(ox + 12, 16, P.LIGHT)
    return c


def make_obstacles2() -> Canvas:
    c = Canvas(36, 18)

    # Frame 0 (0..17): Striped market vendor stall crate
    ox = 0
    # Produce & spice jars peeking above crate
    c.circle(ox + 5.0, 5.2, 2.0, BP.COCO)
    c.set(ox + 4, 4, BP.COCO_HI)
    c.circle(ox + 9.0, 4.8, 2.2, BP.TEA)
    c.set(ox + 8, 4, BP.GOLD_HI)
    c.circle(ox + 13.0, 5.4, 2.0, BP.TUK_RED)
    c.set(ox + 12, 4, BP.BUCKET_HI)
    # Sturdy bamboo/wooden crate grounded at y=17
    c.rect(ox + 2, 7, 14, 11, BP.BAMBOO_DK)
    c.rect(ox + 3, 8, 12, 9, BP.BAMBOO)
    c.hline(ox + 2, 12, 14, BP.BAMBOO_DK)
    c.hline(ox + 2, 15, 14, BP.BAMBOO_DK)
    c.vline(ox + 3, 8, 9, BP.BAMBOO_HI)
    # Coral & cream striped market awning drape across top front
    for xx in range(ox + 1, ox + 17):
        col = BP.SILK_CORAL if ((xx - ox) // 2) % 2 == 0 else BP.TEA_MILK
        c.vline(xx, 6, 4, col)
        if ((xx - ox) // 2) % 2 == 0:
            c.set(xx, 10, BP.SILK_CORAL_DK)
        else:
            c.set(xx, 10, BP.TEA_MILK)
    c.hline(ox + 1, 6, 16, BP.GOLD_HI)
    c.hline(ox + 2, 17, 14, P.VOID)

    # Frame 1 (18..35): Stacked plastic market stools + red bucket
    ox = 18
    # Tall stack of molded cyan/blue plastic stools (left side, grounded at y=17)
    for i, sy in enumerate((13, 10, 7, 4)):
        x_off = ox + 2 + (1 if i == 3 else 0)
        c.rect(x_off, sy, 8, 4, BP.STOOL_DK)
        c.hline(x_off, sy, 8, BP.STOOL_HI)
        c.rect(x_off + 1, sy + 1, 6, 2, BP.STOOL_CYAN)
        # Molded leg cutouts
        if i == 0:
            c.vline(x_off + 3, sy + 2, 3, P.VOID)
            c.vline(x_off + 4, sy + 2, 3, P.VOID)
        else:
            c.set(x_off + 3, sy + 2, BP.STOOL_DK)
            c.set(x_off + 4, sy + 2, BP.STOOL_DK)
    # Ground feet of bottom stool
    c.rect(ox + 2, 16, 2, 2, BP.STOOL_DK)
    c.rect(ox + 8, 16, 2, 2, BP.STOOL_DK)
    c.set(ox + 4, 4, BP.CORE)  # top carry hole hint

    # Bright red plastic market bucket (right side, grounded at y=17)
    c.polygon([(ox + 11, 10), (ox + 17, 10), (ox + 16, 17), (ox + 12, 17)], BP.BUCKET_RED)
    c.vline(ox + 12, 11, 6, BP.BUCKET_HI)
    c.vline(ox + 16, 11, 6, BP.BUCKET_DK)
    c.hline(ox + 11, 10, 6, BP.BUCKET_HI)
    c.hline(ox + 12, 11, 4, BP.BUCKET_DK)
    c.hline(ox + 12, 17, 4, BP.BUCKET_DK)
    # Wire bail handle draped over rim
    c.line(ox + 11, 10, ox + 13, 8, P.LIGHT)
    c.line(ox + 13, 8, ox + 15, 8, P.LIGHT)
    c.line(ox + 15, 8, ox + 17, 10, P.LIGHT)
    return c


# =============================================================================
# 3. FLIGHT PICKUPS (36x12 = 3x12x12)
#    0: Orange Thai iced tea cup with milk swirl & straw
#    1: Green/white BTS Skytrain single-journey ticket
#    2: Golden lotus blossom badge
# =============================================================================

def make_flight_pickup() -> Canvas:
    c = Canvas(36, 12)
    pal = {
        "O": BP.TEA,
        "o": BP.TEA_DK,
        "M": BP.TEA_MILK,
        "I": BP.TEA_ICE,
        "S": BP.STRAW,
        "s": BP.BTS_GREEN_HI,
        "G": BP.BTS_GREEN,
        "g": BP.BTS_GREEN_DK,
        "W": (248, 250, 252, 255),
        "K": P.SHADOW,
        "Y": BP.GOLD,
        "y": BP.GOLD_DK,
        "H": BP.GOLD_HI,
        "C": BP.CORE,
        "A": BP.AMBER,
    }
    thai_tea = [
        ".......SS...",
        "......Ss....",
        "......S.....",
        "..MMMMMMMM..",
        "..MIIMMMIM..",
        "..OMMOOOMO..",
        "..OOOMMOOo..",
        "..OOOOOOOo..",
        "...OOOoOo...",
        "...OOOOoo...",
        "...oOOoo....",
        "....oooo....",
    ]
    bts_ticket = [
        "............",
        ".GGGGGGGGGG.",
        "GGssGGGGGGsG",
        "GWWWWWWWWWWG",
        "GWGGKWWKKKWG",
        "GWWWWWWWWWWG",
        "GWKKKKKKKWWG",
        "GWWWWWWWWWWG",
        "GggggggggggG",
        ".gggggggHHg.",
        "............",
        "............",
    ]
    lotus = [
        ".....HH.....",
        "....HCCH....",
        ".H..HCCY..H.",
        ".YH.HYCH.HY.",
        ".YYHHCCHHYY.",
        "..YYCCCCYY..",
        ".HYAYCCYAYH.",
        "..AAYYYYAA..",
        "...yYYYYy...",
        "....yyyy....",
        ".....yy.....",
        "............",
    ]
    _stamp_map(c, 0, 0, thai_tea, pal)
    _stamp_map(c, 12, 0, bts_ticket, pal)
    _stamp_map(c, 24, 0, lotus, pal)
    return c


# =============================================================================
# 4. FLIGHT GLIDERS (36x22 each): Golden Sky Lantern & Warm Silk Wing Glider
# =============================================================================

def make_flight_coat_wing() -> Canvas:
    """Warm Thai silk wing glider with golden lantern core facing right."""
    c = Canvas(36, 22)
    pal = {
        "C": BP.CORE,
        "H": BP.GOLD_HI,
        "G": BP.GOLD,
        "A": BP.AMBER,
        "D": BP.AMBER_DK,
        "R": BP.SILK_CORAL,
        "r": BP.SILK_CORAL_DK,
        "B": BP.BAMBOO_DK,
    }
    rows = [
        "....................................",
        "........HHHHH.......................",
        "......HHGGGGGGH.....................",
        "....HGGGGGAAAAGG....................",
        "...RGGGGAAAAAAAGG...................",
        "...RRGGAAAAHHHGGGG....HHHHHHH.......",
        "....RRGAAAHHHHHGGGGHHHHHHHHHHHH.....",
        ".....RGGAAHHCCCHHHHGGGGGGGHHHHHHH...",
        "......RGGAAHCCCHHHHGGGGGGGGGGGHHHH..",
        ".......RGAAHCCCCHHHGGGGGGGGGGGRRHH..",
        "........GAAHCCCCHHHGGGAAAAAAARRRH...",
        ".........AAAHCCCHHHGAAAAAAAAARRR....",
        "..........AAAHHHGGGAAAAAAAAAARR.....",
        "...........BAAAAAGAAAAAGGGAAAR......",
        "..........BBAAAAAAAAAAGGGGAAA.......",
        ".........rBAAAAAGGGGGGDDDDDA........",
        "........rrDDDDDDDDDDDDDDDDD.........",
        ".......rrrDDDDDDDDDDDDDDD...........",
        "........rrBBBBBBBBBBBBB.............",
        "..........B...B...B.................",
        "....................................",
        "....................................",
    ]
    _stamp_map(c, 0, 0, rows, pal)
    # Soft warm inner glow halo pixels
    for gx, gy in ((11, 8), (12, 9), (13, 8), (14, 7), (15, 9)):
        c.set(gx, gy, with_alpha(BP.CORE, 210))
    return c


def make_flight_paper_plane() -> Canvas:
    """Golden sky lantern (孔明灯) dart glider with radiant glowing core facing right."""
    c = Canvas(36, 22)
    pal = {
        "C": BP.CORE,
        "H": BP.GOLD_HI,
        "G": BP.GOLD,
        "A": BP.AMBER,
        "D": BP.AMBER_DK,
        "R": BP.SILK_CORAL,
        "B": BP.BAMBOO_DK,
    }
    rows = [
        "....................................",
        "....................................",
        "..............................HH....",
        "...........................HHHCGH...",
        "........................HHHCCCGGH...",
        ".....................HHHCCCCCGGGH...",
        "..................HHHCCCCCCCGGGGH...",
        "...............HHHCCCCCCCCCGGGGGH...",
        "............HHHCCCCCHHHCCCGGAAAGH...",
        ".........HHHCCCCCCCHHHHCCGGAAAAGH...",
        "......HHHCCCCCCCCCCHHHCCGGAAAGGGH...",
        "...HHHCCCCCCCCCCCCCHHCCGGAAAGGGGH...",
        ".HHGGGGGGGGGGGAAAAAGGGGGGGGGGGGGH...",
        "..AAAAGGGGAAAAAAARRRAAAAAGGGGGAA....",
        "...DDAAAGGAAAARRRAAAAAGGGGGAAAD.....",
        ".....DDAAAGGAAAAAAGGGGGAAADD........",
        ".......DDAAAAGGGGGAAADDD............",
        ".........BBDAAAAAADDB...............",
        "..........R..B..R..B................",
        ".........H.....A....................",
        "....................................",
        "....................................",
    ]
    _stamp_map(c, 0, 0, rows, pal)
    # Subtle golden lantern bamboo ribs across the glowing upper paper sail
    for rx, ry, ln in ((13, 10, 5), (18, 8, 6), (23, 6, 6)):
        c.hline(rx, ry, ln, with_alpha(BP.GOLD, 165))
    # Delicate lantern ember trail off the open tail
    c.set(3, 14, with_alpha(BP.GOLD_HI, 175))
    c.set(1, 15, with_alpha(BP.AMBER, 130))
    c.set(5, 17, with_alpha(BP.CORE, 195))
    return c


# =============================================================================
# 5. SEAMLESS PARALLAX SKYLINES (neutral slate tones for clean theme tinting!)
# =============================================================================

def _draw_wrapped_rect(c: Canvas, x: int, y: int, w: int, h: int, col: RGBA) -> None:
    for off in (-c.width, 0, c.width):
        c.rect(x + off, y, w, h, col)


def _draw_wrapped_hline(c: Canvas, x: int, y: int, length: int, col: RGBA) -> None:
    for off in (-c.width, 0, c.width):
        c.hline(x + off, y, length, col)


def _draw_wrapped_vline(c: Canvas, x: int, y: int, length: int, col: RGBA) -> None:
    for off in (-c.width, 0, c.width):
        c.vline(x + off, y, length, col)


def _draw_wrapped_poly(c: Canvas, pts: list[Tuple[float, float]], col: RGBA) -> None:
    for off in (-c.width, 0, c.width):
        c.polygon([(px + off, py) for px, py in pts], col)


def _draw_wrapped_line(c: Canvas, x0: float, y0: float, x1: float, y1: float, col: RGBA) -> None:
    for off in (-c.width, 0, c.width):
        c.line(x0 + off, y0, x1 + off, y1, col)


def _draw_wrapped_pixel(c: Canvas, x: int, y: int, col: RGBA) -> None:
    c.set(x % c.width, y, col)


def _draw_chedi(c: Canvas, cx: int, base_y: int, h: int, body_col: RGBA) -> None:
    """Ornate Thai bell-shaped chedi / stupa silhouette in neutral slate tones."""
    hi = shade(body_col, 16)
    dk = shade(body_col, -10)
    # Stepped square lotus base
    bw = max(12, int(h * 0.62))
    _draw_wrapped_rect(c, cx - bw // 2, base_y - 5, bw, 6, body_col)
    _draw_wrapped_hline(c, cx - bw // 2, base_y - 5, bw, hi)
    tw = max(8, bw - 6)
    _draw_wrapped_rect(c, cx - tw // 2, base_y - 9, tw, 4, shade(body_col, 3))
    _draw_wrapped_hline(c, cx - tw // 2, base_y - 9, tw, hi)
    # Bell dome (anda)
    bell_top = base_y - int(h * 0.56)
    bell_w = max(6, tw - 2)
    _draw_wrapped_poly(c, [
        (cx - bell_w / 2, base_y - 8),
        (cx - bell_w * 0.36, bell_top + 4),
        (cx - bell_w * 0.16, bell_top),
        (cx + bell_w * 0.16, bell_top),
        (cx + bell_w * 0.36, bell_top + 4),
        (cx + bell_w / 2, base_y - 8),
    ], body_col)
    _draw_wrapped_line(c, cx - bell_w / 2, base_y - 8, cx - bell_w * 0.16, bell_top, hi)
    _draw_wrapped_line(c, cx + bell_w / 2, base_y - 8, cx + bell_w * 0.16, bell_top, dk)
    # Ringed spire (plong chanai) rising to slender finial
    spire_top = max(2, base_y - h)
    spire_h = max(6, bell_top - spire_top)
    _draw_wrapped_poly(c, [
        (cx - 2.6, bell_top + 1),
        (cx, spire_top),
        (cx + 2.6, bell_top + 1),
    ], shade(body_col, 4))
    _draw_wrapped_vline(c, cx, spire_top, spire_h, hi)
    for ry in range(bell_top - 2, spire_top + 3, -3):
        _draw_wrapped_hline(c, cx - 2, ry, 5, dk)


def _draw_prang(c: Canvas, cx: int, base_y: int, h: int, body_col: RGBA) -> None:
    """Tiered Khmer/Thai corn-cob temple prang (Wat Arun silhouette)."""
    hi = shade(body_col, 16)
    dk = shade(body_col, -11)
    tiers = 5
    for t in range(tiers):
        frac = t / tiers
        next_frac = (t + 1) / tiers
        ty = int(round(base_y - h * next_frac))
        th = max(3, int(round(h * (next_frac - frac))) + 1)
        tw = max(4, int(round((1.0 - frac * 0.72) * h * 0.56)))
        _draw_wrapped_rect(c, cx - tw // 2, ty, tw, th, shade(body_col, t * 2 - 2))
        _draw_wrapped_hline(c, cx - tw // 2, ty, tw, hi)
        _draw_wrapped_vline(c, cx + tw // 2 - 1, ty, th, dk)
        # Subtle corner finials (antefixes)
        if tw >= 8:
            _draw_wrapped_pixel(c, cx - tw // 2, ty - 1, hi)
            _draw_wrapped_pixel(c, cx + tw // 2 - 1, ty - 1, hi)
    _draw_wrapped_vline(c, cx, max(1, base_y - h - 5), 6, hi)


def make_background_bangkok() -> Canvas:
    """480x48 seamless distant Bangkok skyline with temple spires & BTS viaduct."""
    width, height = 480, 48
    c = Canvas(width, height)
    base = BG_SKYLINE_BASE  # (134, 134, 150, 255)
    rng = random.Random(2026)

    # 1. Distant riverside skyscrapers + stepped MahaNakhon-inspired towers
    x = 0
    while x < width:
        bw = rng.randint(14, 30)
        bh = rng.randint(16, 36)
        style = rng.randint(0, 4)
        body = shade(base, rng.randint(-8, 10))
        top = height - bh

        # Occasional low open gap for temple silhouettes
        if rng.random() < 0.14:
            x += rng.randint(6, 12)
            continue

        _draw_wrapped_rect(c, x, top, bw, bh, body)
        _draw_wrapped_hline(c, x, top, bw, shade(body, 16))
        _draw_wrapped_vline(c, x, top, bh, shade(body, 8))
        _draw_wrapped_vline(c, x + bw - 1, top, bh, shade(body, -10))

        if style == 1 and bw >= 16 and top > 8:
            # Stepped modern crown
            cw = max(8, bw - 8)
            cx = x + (bw - cw) // 2
            _draw_wrapped_rect(c, cx, top - 6, cw, 6, shade(body, 4))
            _draw_wrapped_hline(c, cx, top - 6, cw, shade(body, 18))
            _draw_wrapped_vline(c, cx + cw // 2, top - 11, 5, shade(body, 14))
        elif style == 2 and bw >= 16 and top > 10:
            # Pixelated carved-ribbon tower (MahaNakhon nod) with dark recessed cutouts
            _draw_wrapped_rect(c, x + bw - 4, top + 5, 4, 4, shade(base, -12))
            _draw_wrapped_rect(c, x, top + 9, 4, 4, shade(base, -12))
        elif style == 3 and bw >= 14 and top > 6:
            # Slanted riverside condo roof
            _draw_wrapped_poly(c, [
                (x, top + 1), (x + bw, top + 1), (x + bw, top - 6),
            ], shade(body, 5))
            _draw_wrapped_line(c, x, top, x + bw, top - 6, shade(body, 16))

        # Sparse faint distant windows (low contrast, neutral slate)
        for wy in range(top + 4, height - 12, 5):
            for wx in range(x + 2, x + bw - 3, 3):
                r = hash2d(wx, wy, 41) % 10
                if r == 0:
                    _draw_wrapped_pixel(c, wx, wy, shade(base, 24))
                elif r == 1:
                    _draw_wrapped_pixel(c, wx, wy, shade(base, -14))

        x += bw + rng.randint(0, 3)

    # Guarantee seamless horizontal continuity across x=0 / x=width
    seam_body = shade(base, -2)
    _draw_wrapped_rect(c, -10, height - 22, 20, 22, seam_body)
    _draw_wrapped_hline(c, -10, height - 22, 20, shade(seam_body, 14))

    # 2. Iconic ornate temple chedis & prangs rising softly between towers
    temple_specs = [
        ("prang", 52, 39, 34),
        ("chedi", 82, 41, 24),
        ("chedi", 168, 41, 31),
        ("prang", 268, 40, 36),
        ("chedi", 294, 41, 22),
        ("chedi", 374, 41, 33),
        ("prang", 436, 40, 30),
    ]
    for kind, cx, by, h in temple_specs:
        col = shade(base, -6 if kind == "prang" else 3)
        if kind == "prang":
            _draw_prang(c, cx, by, h, col)
        else:
            _draw_chedi(c, cx, by, h, col)

    # 3. Sleek BTS Skytrain elevated viaduct spanning the full 480px tile seamlessly
    deck_y = 35
    # Concrete support piers evenly spaced (divides 480 cleanly -> seamless!)
    for px in range(15, width, 40):
        _draw_wrapped_rect(c, px, deck_y + 3, 4, height - deck_y - 3, shade(base, -14))
        _draw_wrapped_vline(c, px, deck_y + 3, height - deck_y - 3, shade(base, -6))
        _draw_wrapped_hline(c, px - 2, deck_y + 3, 8, shade(base, -12))
    # Continuous elevated concrete beam & top parapet rail
    _draw_wrapped_rect(c, 0, deck_y, width, 3, shade(base, -16))
    _draw_wrapped_hline(c, 0, deck_y, width, shade(base, 14))
    _draw_wrapped_hline(c, 0, deck_y + 3, width, shade(base, -22))

    # Subtle elevated BTS Skytrain silhouettes (3-car neutral slate sleek trains)
    for tx in (110, 326):
        _draw_wrapped_rect(c, tx, deck_y - 4, 34, 4, shade(base, 18))
        _draw_wrapped_hline(c, tx + 1, deck_y - 4, 32, shade(base, 26))
        _draw_wrapped_hline(c, tx, deck_y - 1, 34, shade(base, -10))
        for wx in range(tx + 3, tx + 31, 5):
            _draw_wrapped_hline(c, wx, deck_y - 3, 3, shade(base, -18))
        _draw_wrapped_pixel(c, tx + 12, deck_y - 2, shade(base, -10))
        _draw_wrapped_pixel(c, tx + 22, deck_y - 2, shade(base, -10))

    # 4. Seamless bottom fade into exact BG_SKYLINE_BASE RGB (zero seam with skirt!)
    fade_h = 8
    for yy in range(fade_h):
        t = yy / max(1, fade_h - 1)
        y = height - fade_h + yy
        for xx in range(width):
            cur = c.px[xx, y]
            if cur[3] > 0:
                c.px[xx, y] = lerp_color(cur, base, t * t)
            elif yy >= fade_h - 2:
                c.px[xx, y] = base
    for xx in range(width):
        c.px[xx, height - 1] = base
    return c


def _draw_catenary_wire(c: Canvas, x0: int, y0: int, x1: int, y1: int, sag: float, col: RGBA) -> None:
    """Draw a smooth sagging overhead utility wire wrapped seamlessly modulo width."""
    steps = max(24, abs(x1 - x0) * 2)
    for i in range(steps + 1):
        t = i / steps
        x = int(round(x0 + (x1 - x0) * t)) % c.width
        y = int(round(y0 + (y1 - y0) * t + math.sin(t * math.pi) * sag))
        if 0 <= y < c.height:
            c.set(x, y, col)


def _draw_lantern_string(c: Canvas, x0: int, y0: int, x1: int, y1: int, sag: float,
                         wire_col: RGBA, glow_col: RGBA, spacing: int = 7) -> None:
    """Sagging night-market string of tiny glowing pixel lanterns (wrapped seamlessly)."""
    _draw_catenary_wire(c, x0, y0, x1, y1, sag, wire_col)
    dist = max(1, x1 - x0)
    count = max(2, dist // spacing)
    for i in range(1, count):
        t = i / count
        lx = int(round(x0 + dist * t)) % c.width
        ly = int(round(y0 + (y1 - y0) * t + math.sin(t * math.pi) * sag)) + 1
        if 0 <= ly < c.height - 2:
            c.set(lx, ly, glow_col)
            if i % 2 == 0 and ly + 1 < c.height - 2:
                c.set(lx, ly + 1, shade(glow_col, -16))


def _make_midground_bangkok(seed: int, dense_awnings: bool) -> Canvas:
    """480x97 seamless Bangkok shophouse & night-market midground tile.
    Neutral slate tones matched to MID_SKYLINE_BASE = (100, 106, 125, 255) and
    luminance range (~80..160, mean ~107) so Theme.swift tints cleanly.
    """
    width, height = 480, 97
    c = Canvas(width, height)
    base = MID_SKYLINE_BASE  # (100, 106, 125, 255)
    rng = random.Random(seed)

    # Shophouse blocks spanning full 480px seamlessly (including last block joining col 0!)
    x = 0
    pole_positions: list[Tuple[int, int]] = []
    alley_gaps: list[Tuple[int, int, int, int]] = []
    blocks: list[Tuple[int, int, int, int]] = []
    while x < width:
        bw = rng.randint(24, 42) if dense_awnings else rng.randint(22, 46)
        if x + bw > width:
            bw = width - x
        bh = rng.randint(36, 76) if dense_awnings else rng.randint(32, 82)
        blocks.append((x, bw, bh, rng.randint(0, 3)))
        gap = rng.randint(5, 11) if rng.random() < 0.48 else rng.randint(0, 2)
        if gap >= 5 and x + bw + gap < width:
            alley_gaps.append((x + bw, height - bh, x + bw + gap, height - rng.randint(34, 62)))
        x += bw + gap

    # Ensure seam building bridges cleanly across x = 0 / x = width with matching height
    seam_bh = 52
    blocks = [b for b in blocks if b[0] >= 10 and (b[0] + b[1]) <= width - 10]
    blocks.insert(0, (-12, 24, seam_bh, 0))

    wire_dark = shade(base, -18)
    wire_mid = shade(base, -10)
    win_lit = shade(base, 36)
    win_lit_soft = shade(base, 24)
    win_dark = shade(base, -18)
    awning_hi = shade(base, 20)
    awning_dk = shade(base, -12)

    for bx, bw, bh, style in blocks:
        top = height - bh
        body = shade(base, rng.randint(-6, 9))
        _draw_wrapped_rect(c, bx, top, bw, bh, body)
        _draw_wrapped_hline(c, bx, top, bw, shade(body, 18))
        _draw_wrapped_vline(c, bx, top, bh, shade(body, 9))
        _draw_wrapped_vline(c, bx + bw - 1, top, bh, shade(body, -11))

        # Roofline detail: water tank, stepped cornice, or rooftop corrugated shed
        if style == 1 and bw >= 22 and top > 12:
            shed_w = max(12, bw - 8)
            sx = bx + 3
            _draw_wrapped_rect(c, sx, top - 6, shed_w, 6, shade(body, -4))
            _draw_wrapped_line(c, sx - 2, top - 4, sx + shed_w + 1, top - 7, awning_hi)
            _draw_wrapped_line(c, sx - 2, top - 3, sx + shed_w + 1, top - 6, awning_dk)
        elif style == 2 and bw >= 24 and top > 14:
            # Utility mast / Bangkok TV antenna pole
            px = (bx + bw - 5) % width
            py = max(6, top - 16)
            _draw_wrapped_vline(c, px, py, top - py, shade(base, -16))
            _draw_wrapped_hline(c, px - 3, py + 3, 7, shade(base, -14))
            _draw_wrapped_hline(c, px - 2, py + 6, 5, shade(base, -14))
            pole_positions.append((px, py + 4))
        elif style == 3 and bw >= 20 and top > 10:
            # Traditional stepped Thai shophouse parapet crest
            cw = max(10, bw - 10)
            cx = bx + (bw - cw) // 2
            _draw_wrapped_rect(c, cx, top - 4, cw, 4, shade(body, 6))
            _draw_wrapped_hline(c, cx, top - 4, cw, awning_hi)

        # Shopfront balconies + glowing pixel windows
        for fy in range(top + 8, height - 18, 12):
            has_balcony = (rng.random() < 0.55)
            for wx in range(bx + 3, bx + bw - 5, 6):
                roll = hash2d(wx, fy, seed) % 10
                if roll in (0, 1):
                    _draw_wrapped_rect(c, wx, fy, 3, 5, win_lit)
                elif roll == 2:
                    _draw_wrapped_rect(c, wx, fy, 3, 5, win_lit_soft)
                elif roll in (3, 4, 5):
                    _draw_wrapped_rect(c, wx, fy, 3, 5, win_dark)
            if has_balcony:
                bal_y = fy + 5
                _draw_wrapped_hline(c, bx + 1, bal_y, bw - 2, shade(body, 14))
                _draw_wrapped_hline(c, bx + 1, bal_y + 1, bw - 2, shade(body, -14))
                for rx in range(bx + 2, bx + bw - 2, 3):
                    _draw_wrapped_pixel(c, rx, bal_y - 1, shade(body, -10))

        # Slanted corrugated night-market awnings on mid/lower facades
        awning_rows = (height - 24,) if not dense_awnings else (height - 28, height - 16)
        for ay in awning_rows:
            if ay <= top + 12:
                continue
            ah = 4
            _draw_wrapped_poly(c, [
                (bx - 1, ay + ah),
                (bx + 2, ay),
                (bx + bw - 1, ay),
                (bx + bw + 2, ay + ah),
            ], shade(body, 6))
            _draw_wrapped_hline(c, bx + 2, ay, bw - 3, awning_hi)
            # Corrugated ridge stripes
            for rx in range(bx + 1, bx + bw + 1, 3):
                _draw_wrapped_line(c, rx, ay + ah, rx + 2, ay, awning_dk)
            # Subtle glowing stall sign dots under awning
            for lx in range(bx + 4, bx + bw - 4, 6):
                if hash2d(lx, ay, seed + 7) % 3 != 0:
                    _draw_wrapped_pixel(c, lx, ay + ah + 1, win_lit)

    # Guarantee plenty of iconic Bangkok overhead utility poles evenly across the tile
    for px in range(28, width, 76):
        jitter_x = (px + rng.randint(-8, 8)) % width
        py = rng.randint(12, 26)
        _draw_wrapped_vline(c, jitter_x, py, 38, shade(base, -16))
        _draw_wrapped_hline(c, jitter_x - 4, py + 3, 9, shade(base, -12))
        _draw_wrapped_hline(c, jitter_x - 3, py + 8, 7, shade(base, -14))
        pole_positions.append((jitter_x, py + 4))

    # Sort poles along X and drape dramatic layered sagging wire loops around the full 480px loop!
    pole_positions.sort(key=lambda pt: pt[0])
    n_poles = len(pole_positions)
    for i in range(n_poles):
        x0, y0 = pole_positions[i]
        x1, y1 = pole_positions[(i + 1) % n_poles]
        if x1 <= x0:
            x1 += width
        span = x1 - x0
        if span > 130:
            continue
        _draw_catenary_wire(c, x0, y0, x1, y1, sag=min(14.0, span * 0.16), col=wire_dark)
        _draw_catenary_wire(c, x0, y0 + 2, x1, y1 + 2, sag=min(19.0, span * 0.21), col=wire_dark)
        _draw_catenary_wire(c, x0, y0 + 5, x1, y1 + 4, sag=min(11.0, span * 0.12), col=wire_mid)

    # Tiny lantern strings draped across alley gaps & market terraces
    for gx0, gy0, gx1, gy1 in alley_gaps:
        ly = max(28, min(height - 26, max(gy0, gy1) + 12))
        _draw_lantern_string(c, gx0 - 2, ly, gx1 + 2, ly + 1, sag=5.0,
                             wire_col=wire_dark, glow_col=shade(base, 44), spacing=5)
    for i in range(0, width, 96):
        ly = 56 if dense_awnings else 62
        _draw_lantern_string(c, i + 8, ly, i + 54, ly + rng.randint(-3, 3), sag=6.5,
                             wire_col=wire_dark, glow_col=shade(base, 42), spacing=8)

    # Bottom gradient blend straight into exact MID_SKYLINE_BASE RGB -> zero seam!
    fade_h = 12
    for yy in range(fade_h):
        t = yy / max(1, fade_h - 1)
        y = height - fade_h + yy
        for xx in range(width):
            cur = c.px[xx, y]
            if cur[3] > 0:
                c.px[xx, y] = lerp_color(cur, base, t * t)
            elif yy >= fade_h - 2:
                c.px[xx, y] = base
    for xx in range(width):
        c.px[xx, height - 1] = base
    return c


def make_midground1_bangkok() -> Canvas:
    return _make_midground_bangkok(seed=3101, dense_awnings=False)


def make_midground2_bangkok() -> Canvas:
    return _make_midground_bangkok(seed=3209, dense_awnings=True)


# =============================================================================
# 6. MOTHERSHIP: DREAMY YI PENG SKY LANTERN CLUSTER (240x40, soft contrast)
# =============================================================================

def make_mothership_bangkok() -> Canvas:
    """240x40 cluster of drifting Yi Peng glowing sky lanterns across the upper sky."""
    c = Canvas(240, 40)
    # (cx, cy, radius_w, radius_h, alpha_scale)
    lanterns = [
        (16, 26, 2.2, 2.8, 0.55),
        (32, 16, 3.0, 3.8, 0.72),
        (50, 28, 2.4, 3.0, 0.58),
        (68, 18, 3.2, 4.0, 0.76),
        (86, 11, 4.0, 5.0, 0.88),
        (102, 25, 2.8, 3.5, 0.72),
        (120, 15, 5.2, 6.4, 0.98),  # hero center lantern
        (138, 26, 3.2, 4.0, 0.78),
        (154, 11, 3.8, 4.8, 0.86),
        (170, 22, 3.0, 3.8, 0.74),
        (188, 13, 3.2, 4.0, 0.76),
        (204, 26, 2.5, 3.2, 0.62),
        (220, 18, 2.2, 2.8, 0.55),
    ]
    halo_col = (232, 206, 168, 86)
    outer_col = (196, 164, 124, 238)
    body_col = (234, 208, 164, 248)
    core_col = (250, 240, 214, 255)
    rim_col = (112, 92, 74, 220)

    for cx, cy, rw, rh, asc in lanterns:
        # Soft atmospheric outer halo (subtle dithered glow for dreamy contrast)
        c.dither_circle(cx, cy, max(rw, rh) * 1.75, with_alpha(halo_col, int(82 * asc)), 0.62)
        # Paper lantern silhouette (slightly wider upper crown, tapered base)
        pts = [
            (cx - rw * 0.55, cy - rh),
            (cx + rw * 0.55, cy - rh),
            (cx + rw, cy - rh * 0.2),
            (cx + rw * 0.72, cy + rh * 0.85),
            (cx - rw * 0.72, cy + rh * 0.85),
            (cx - rw, cy - rh * 0.2),
        ]
        c.polygon(pts, with_alpha(outer_col, int(235 * asc)))
        # Inner glowing paper body
        inner = [
            (cx - rw * 0.4, cy - rh * 0.78),
            (cx + rw * 0.4, cy - rh * 0.78),
            (cx + rw * 0.74, cy - rh * 0.15),
            (cx + rw * 0.52, cy + rh * 0.72),
            (cx - rw * 0.52, cy + rh * 0.72),
            (cx - rw * 0.74, cy - rh * 0.15),
        ]
        c.polygon(inner, with_alpha(body_col, int(245 * asc)))
        # Bright warm flame core inside lower-middle lantern
        c.circle(cx, cy + rh * 0.22, max(0.8, rw * 0.42), with_alpha(core_col, int(255 * asc)))
        # Subtle dark bamboo mouth rim at bottom
        rim_y = int(round(cy + rh * 0.85))
        c.hline(int(round(cx - rw * 0.65)), rim_y, max(2, int(round(rw * 1.3))), with_alpha(rim_col, int(215 * asc)))
        # Faint vertical paper crease ribs on larger lanterns
        if rw >= 3.2:
            c.vline(int(round(cx - rw * 0.35)), int(round(cy - rh * 0.75)), int(round(rh * 1.5)),
                    with_alpha(rim_col, 95))
            c.vline(int(round(cx + rw * 0.35)), int(round(cy - rh * 0.75)), int(round(rh * 1.5)),
                    with_alpha(rim_col, 95))
    return c


# =============================================================================
# 7. BOMB: GIANT FALLING NEON STREET SIGNBOARD (40x80 = 2 frames of 40x40)
#    Top (0..39):    falling tilted neon sign with steel bracket & bright glyphs
#    Bottom (40..79): embedded/tilted on impact with cracked tubes & sparks
# =============================================================================

def _draw_neon_glyphs(c: Canvas, ox: int, oy: int, lit: bool) -> None:
    """Original stylized geometric neon pixel glyphs inside the tilted signboard."""
    mag = BP.NEON_MAG if lit else BP.NEON_MAG_DK
    mag_hi = BP.NEON_MAG_HI if lit else BP.NEON_MAG
    amb = BP.NEON_AMB if lit else BP.NEON_AMB_DK
    amb_hi = BP.NEON_AMB_HI if lit else BP.NEON_AMB

    if lit:
        # Stylized lotus/flame diamond neon emblem on left (magenta)
        c.line(ox + 12, oy + 12, ox + 15, oy + 16, mag)
        c.line(ox + 15, oy + 16, ox + 12, oy + 20, mag)
        c.line(ox + 12, oy + 20, ox + 9, oy + 16, mag)
        c.line(ox + 9, oy + 16, ox + 12, oy + 12, mag)
        c.rect(ox + 11, oy + 15, 3, 3, mag_hi)
        c.set(ox + 12, oy + 16, P.WHITE)
        # Stylized stepped temple-roof / wave neon glyph on right (amber)
        c.line(ox + 19, oy + 16, ox + 22, oy + 13, amb)
        c.line(ox + 22, oy + 13, ox + 25, oy + 16, amb)
        c.hline(ox + 18, oy + 18, 8, amb)
        c.hline(ox + 20, oy + 20, 4, amb_hi)
        c.set(ox + 22, oy + 13, amb_hi)
        c.set(ox + 22, oy + 15, amb_hi)
        # Glowing underline neon accent bar & tiny corner bulbs
        c.line(ox + 9, oy + 22, ox + 26, oy + 24, mag)
        c.line(ox + 10, oy + 22, ox + 24, oy + 23, mag_hi)
        c.set(ox + 26, oy + 12, amb_hi)
        c.set(ox + 8, oy + 24, mag_hi)
    else:
        # Cracked half-dead neon emblem flickering on impact
        c.line(ox + 12, oy + 13, ox + 15, oy + 17, mag)
        c.line(ox + 9, oy + 17, ox + 12, oy + 13, mag)
        c.set(ox + 12, oy + 16, mag_hi)
        c.line(ox + 19, oy + 17, ox + 22, oy + 14, amb)
        c.hline(ox + 19, oy + 19, 5, amb)
        c.set(ox + 23, oy + 15, amb_hi)
        # Jagged crack diagonally across dark glass face
        c.line(ox + 12, oy + 10, ox + 21, oy + 25, BP.NEON_AMB_HI)
        c.line(ox + 24, oy + 12, ox + 15, oy + 23, BP.NEON_MAG)


def make_bomb_bangkok() -> Canvas:
    c = Canvas(40, 80)

    # ---- Frame 0 (top 0..39): Falling glowing neon street signboard ----
    # Trailing snapped cables & speed lines above
    c.vline(10, 1, 6, with_alpha(P.WHITE, 190))
    c.vline(29, 0, 7, with_alpha(P.WHITE, 170))
    c.line(15, 2, 13, 8, BP.STEEL_HI)
    c.line(25, 1, 23, 8, BP.STEEL_HI)
    # Outer steel bracket arms
    c.line(5, 7, 10, 10, BP.STEEL_HI)
    c.line(31, 10, 35, 14, BP.STEEL_HI)
    # Heavy steel signboard casing tilted slightly downward-right
    c.polygon([(7, 7), (32, 10), (29, 31), (4, 28)], BP.STEEL_DARK)
    c.polygon([(8, 8), (31, 11), (28, 30), (5, 27)], BP.STEEL)
    c.line(7, 7, 32, 10, BP.STEEL_HI)
    c.line(4, 28, 29, 31, BP.STEEL_DARK)
    # Dark interior backing glass for crisp neon pop
    c.polygon([(9, 10), (29, 12), (27, 28), (7, 26)], P.VOID)
    # Soft neon outer halo tint
    c.dither_circle(17, 18, 9.5, with_alpha(BP.NEON_MAG, 72), 0.7)
    c.dither_circle(22, 19, 7.5, with_alpha(BP.NEON_AMB, 68), 0.65)
    # Glowing neon border tubes
    c.line(9, 10, 29, 12, BP.NEON_MAG)
    c.line(29, 12, 27, 28, BP.NEON_AMB)
    c.line(27, 28, 7, 26, BP.NEON_MAG)
    c.line(7, 26, 9, 10, BP.NEON_AMB)
    _draw_neon_glyphs(c, 0, 0, lit=True)
    # Corner mounting bolts
    for bx, by in ((8, 9), (30, 12), (27, 29), (6, 26)):
        c.set(bx, by, P.BRIGHT)
    # Trailing spark specks on falling frame
    c.set(33, 18, BP.NEON_AMB_HI)
    c.set(3, 21, BP.NEON_MAG_HI)
    c.set(17, 34, BP.NEON_AMB)

    # ---- Frame 1 (bottom 40..79): Embedded & tilted on impact with sparks ----
    oy = 40
    # Scorch / dust impact cloud along bottom
    c.dither_circle(19, oy + 33, 10.5, with_alpha(BP.STEEL_DARK, 165), 0.78)
    c.dither_circle(12, oy + 34, 6.5, with_alpha(BP.STEEL, 130), 0.65)
    c.dither_circle(27, oy + 34, 7.0, with_alpha(BP.STEEL, 135), 0.65)
    # Bent steel bracket frame sticking up/sideways
    c.line(6, oy + 9, 12, oy + 12, BP.STEEL_HI)
    c.line(29, oy + 8, 35, oy + 17, BP.STEEL_HI)
    # Jammed tilted signboard
    c.polygon([(5, oy + 10), (31, oy + 15), (27, oy + 35), (2, oy + 30)], BP.STEEL_DARK)
    c.polygon([(6, oy + 11), (30, oy + 16), (26, oy + 34), (3, oy + 29)], BP.STEEL)
    c.line(5, oy + 10, 31, oy + 15, BP.STEEL_HI)
    c.polygon([(8, oy + 13), (28, oy + 17), (25, oy + 32), (5, oy + 28)], P.VOID)
    _draw_neon_glyphs(c, 0, oy + 2, lit=False)
    # Vivid magenta & amber electrical impact sparks!
    for sx, sy, col in (
        (9, oy + 8, BP.NEON_AMB_HI),
        (13, oy + 6, BP.NEON_MAG_HI),
        (23, oy + 7, BP.NEON_AMB),
        (33, oy + 11, BP.NEON_MAG),
        (35, oy + 24, BP.NEON_AMB_HI),
        (32, oy + 27, BP.NEON_MAG_HI),
        (4, oy + 22, BP.NEON_AMB),
        (2, oy + 25, BP.NEON_MAG_HI),
    ):
        c.set(sx, sy, col)
    c.line(27, oy + 28, 34, oy + 25, BP.NEON_AMB)
    c.line(29, oy + 31, 36, oy + 30, BP.NEON_MAG_HI)
    c.line(6, oy + 29, 1, oy + 26, BP.NEON_AMB_HI)
    return c


# =============================================================================
# CATALOG & PREVIEW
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
        "background-trimmed": make_background_bangkok,
        "midground1-trimmed": make_midground1_bangkok,
        "midground2-trimmed": make_midground2_bangkok,
        "mothership-filled": make_mothership_bangkok,
        "bomb": make_bomb_bangkok,
    }


def write_preview_sheets(out_dir: Path, preview_dir: Path) -> None:
    """Write enlarged contact sheets for visual QA (outside git repo)."""
    preview_dir.mkdir(parents=True, exist_ok=True)
    bg = (198, 204, 212, 255)

    # 1. Bangkok runner 5-stage contact sheet
    indices = [0, 3, 6, 10, 14, 17, 22, 28, 32]
    cell = 96
    sheet = Image.new("RGBA", (len(indices) * cell, 5 * cell), bg)
    for st in range(5):
        fname = "player.png" if st == 0 else f"player-stage{st}.png"
        pimg = Image.open(out_dir / fname).convert("RGBA")
        for col, idx in enumerate(indices):
            crop = pimg.crop((idx * 30, 0, (idx + 1) * 30, 30)).resize((cell - 6, cell - 6), Image.NEAREST)
            sheet.alpha_composite(crop, (col * cell + 3, st * cell + 3))
    sheet.save(preview_dir / "bangkok_runner.png")

    # 2. Props, flight & bomb contact sheet
    props = Image.new("RGBA", (760, 320), bg)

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
    paste_scaled("mothership-filled", 16, 240, 2)
    props.save(preview_dir / "bangkok_props.png")

    # 3. Seamless skyline tiling preview (2x horizontal tile to inspect seams!)
    sky = Image.new("RGBA", (960, 280), (48, 52, 68, 255))
    bg_s = Image.open(out_dir / "background-trimmed.png").convert("RGBA")
    m1 = Image.open(out_dir / "midground1-trimmed.png").convert("RGBA")
    m2 = Image.open(out_dir / "midground2-trimmed.png").convert("RGBA")
    ms = Image.open(out_dir / "mothership-filled.png").convert("RGBA")
    sky.alpha_composite(ms, (120, 14))
    sky.alpha_composite(ms, (540, 22))
    sky.alpha_composite(bg_s, (0, 62))
    sky.alpha_composite(bg_s, (480, 62))
    sky.alpha_composite(m1, (0, 74))
    sky.alpha_composite(m1, (480, 74))
    sky.alpha_composite(m2, (0, 178))
    sky.alpha_composite(m2, (480, 178))
    sky.save(preview_dir / "bangkok_skylines.png")


def main() -> None:
    parser = argparse.ArgumentParser(description="Generate original Verge Bangkok pixel-art pack.")
    parser.add_argument("--out", default="Assets/images/city/bangkok", help="Output directory for PNGs")
    parser.add_argument("--preview", default="", help="Optional directory for preview contact sheets")
    args = parser.parse_args()

    out_dir = Path(args.out)
    out_dir.mkdir(parents=True, exist_ok=True)
    cat = build_catalog()
    for name, fn in sorted(cat.items()):
        canvas = fn()
        canvas.save(out_dir / f"{name}.png")
    print(f"Generated {len(cat)} original Bangkok PNGs in {out_dir}")

    if args.preview:
        pdir = Path(args.preview)
        write_preview_sheets(out_dir, pdir)
        print(f"Wrote preview sheets to {pdir}")


if __name__ == "__main__":
    main()
