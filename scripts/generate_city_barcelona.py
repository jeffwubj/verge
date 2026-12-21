#!/usr/bin/env python3
"""Deterministic generator for Verge's Wave 4B Barcelona (巴塞罗那) original pixel-art pack.

Generates 15 Barcelona-themed RGBA PNGs directly into Assets/images/city/barcelona/
matching exact dimensions, frame layouts, seamless tiling, and skyline luminance
ranges of Assets/images/. Reuses Canvas, P, IK helpers, and skyline base constants
from scripts/generate_art.py so Barcelona blends seamlessly across all themes.

Usage:
    python3 scripts/generate_city_barcelona.py
    python3 scripts/generate_city_barcelona.py --out Assets/images/city/barcelona
    python3 scripts/generate_city_barcelona.py --preview /tmp/verge-barcelona-preview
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
# BARCELONA PALETTE
# Foreground sprites carry rich Mediterranean warmth and trencadis mosaic color.
# Distant & midground skylines stay close to BG_SKYLINE_BASE / MID_SKYLINE_BASE
# luminance with subtle slate-warm architectural shading so Theme.swift tints cleanly.
# =============================================================================

class BCN:
    # Creative designer hero skin & dark wavy Mediterranean hair
    SKIN = (230, 190, 158, 255)
    SKIN_HI = (248, 218, 192, 255)
    SKIN_SH = (188, 146, 118, 255)
    HAIR = (36, 28, 26, 255)
    HAIR_HI = (78, 58, 48, 255)
    GLASSES = (234, 246, 252, 255)

    # Warm ochre/amber cardigan-jacket (stages 0..2)
    JACKET = (198, 134, 72, 255)
    JACKET_HI = (232, 174, 108, 255)
    JACKET_SH = (150, 96, 48, 255)
    JACKET_DK = (104, 62, 30, 255)

    # Classic tilted beret (rich Catalan burgundy)
    BERET = (152, 38, 52, 255)
    BERET_HI = (198, 66, 78, 255)
    BERET_DK = (98, 22, 34, 255)

    # Flowy scarf (Mediterranean teal with coral stripe)
    SCARF = (44, 154, 158, 255)
    SCARF_HI = (94, 198, 198, 255)
    SCARF_DK = (26, 98, 106, 255)
    SCARF_ACC = (232, 102, 78, 255)

    # Breton striped shirt (stage 3, visible peeking out at stages 0..2)
    BRETON_CREAM = (242, 236, 222, 255)
    BRETON_SH = (198, 192, 178, 255)
    BRETON_NAVY = (42, 62, 98, 255)

    # Ribbed white tank top (stage 4)
    TANK = (244, 244, 246, 255)
    TANK_RIB = (204, 208, 218, 255)

    # Designer slim trousers & belt
    PANTS = (48, 54, 68, 255)
    PANTS_HI = (84, 94, 114, 255)
    PANTS_BACK = (30, 34, 44, 255)
    BELT = (74, 48, 30, 255)
    BUCKLE = (224, 186, 86, 255)

    # Crossbody drafting / art tube (stage 0)
    TUBE = (64, 72, 84, 255)
    TUBE_HI = (118, 130, 148, 255)
    TUBE_DK = (36, 40, 48, 255)
    TUBE_CAP = (212, 92, 64, 255)
    STRAP = (122, 78, 44, 255)

    # Canvas sneakers (stages 0..1)
    SHOE = (236, 230, 216, 255)
    SHOE_TRIM = (192, 78, 62, 255)
    SHOE_SOLE = (46, 40, 38, 255)

    # Sweat droplets (stage 4)
    SWEAT = (158, 222, 252, 255)
    SWEAT_HI = (224, 248, 255, 255)

    # Trencadis mosaic palette (Park Guell bench, bollard, pickup, bomb)
    MOS_COBALT = (38, 86, 178, 255)
    MOS_TEAL = (44, 176, 168, 255)
    MOS_TEAL_HI = (114, 224, 214, 255)
    MOS_GOLD = (242, 192, 58, 255)
    MOS_GOLD_HI = (255, 232, 132, 255)
    MOS_CORAL = (226, 88, 68, 255)
    MOS_CORAL_HI = (250, 142, 114, 255)
    MOS_CREAM = (242, 236, 220, 255)
    MOS_GROUT = (176, 170, 160, 255)

    # Terracotta, wood, wrought iron & foliage
    TERRA = (196, 98, 64, 255)
    TERRA_HI = (230, 134, 94, 255)
    TERRA_SH = (144, 66, 42, 255)
    TERRA_DK = (98, 42, 26, 255)

    WOOD = (152, 102, 58, 255)
    WOOD_HI = (198, 144, 92, 255)
    WOOD_SH = (108, 68, 38, 255)
    WOOD_DK = (68, 42, 24, 255)

    IRON = (40, 42, 48, 255)
    IRON_HI = (94, 98, 110, 255)
    IRON_DK = (20, 22, 26, 255)

    BRASS = (218, 174, 66, 255)
    BRASS_HI = (252, 224, 128, 255)
    BRASS_DK = (128, 92, 28, 255)

    LEAF = (62, 138, 68, 255)
    LEAF_HI = (108, 188, 96, 255)
    LEAF_DK = (36, 88, 42, 255)
    FLOWER = (224, 72, 84, 255)
    FLOWER_HI = (250, 134, 142, 255)

    # Cafe chalk stand & coffee / croissant
    SLATE = (42, 48, 56, 255)
    SLATE_HI = (68, 76, 88, 255)
    CHALK = (234, 234, 224, 255)
    CROISSANT = (216, 152, 68, 255)
    CROISSANT_HI = (244, 196, 114, 255)
    CROISSANT_DK = (146, 88, 32, 255)
    COFFEE = (96, 56, 34, 255)
    CREMA = (196, 148, 98, 255)
    PORC = (244, 242, 236, 255)
    PORC_SH = (194, 190, 182, 255)

    # Spanish guitar case & pick
    CASE = (106, 54, 34, 255)
    CASE_HI = (154, 86, 56, 255)
    CASE_DK = (62, 28, 18, 255)
    PICK = (206, 72, 52, 255)
    PICK_HI = (246, 156, 98, 255)
    PICK_DK = (118, 34, 26, 255)

    # Painted Spanish folding fan (abanico) wing palettes
    FAN_WOOD = (92, 48, 28, 255)
    FAN_WOOD_HI = (146, 88, 52, 255)
    FAN_RED = (208, 58, 52, 255)
    FAN_RED_HI = (244, 114, 92, 255)
    FAN_GOLD = (242, 192, 68, 255)
    FAN_GOLD_HI = (255, 232, 142, 255)
    FAN_TEAL = (44, 162, 158, 255)
    FAN_TEAL_HI = (114, 214, 206, 255)
    FAN_CREAM = (246, 238, 218, 255)
    FAN_CREAM_SH = (208, 196, 174, 255)
    FAN_NAVY = (42, 68, 126, 255)
    FAN_LACE = (252, 248, 238, 255)

    # Subtle neutral warm-slate accents for Barcelona midgrounds (luminance ~106-109!)
    # Blended near MID_SKYLINE_BASE (100, 106, 125) so Theme.swift tints cleanly.
    MID_TERRA = (118, 102, 108, 255)      # lum ~107.1
    MID_TERRA_HI = (138, 118, 120, 255)   # lum ~122.4
    MID_TERRA_DK = (96, 84, 94, 255)      # lum ~87.3
    MID_MOS_A = (96, 116, 128, 255)       # cool teal-slate mosaic tile
    MID_MOS_B = (128, 114, 106, 255)      # warm ochre-slate mosaic tile
    MID_MOS_C = (122, 100, 110, 255)      # muted coral-slate mosaic tile
    MID_IRON = (80, 84, 100, 255)         # wrought-iron balcony railing


# =============================================================================
# 1. BARCELONA CREATIVE DESIGNER RUNNER (1140x30, 38 frames x 30x30, 5 stages)
#    Stage 0: warm cardigan/jacket + beret + crossbody art tube + scarf + sneakers
#    Stage 1: art tube gone
#    Stage 2: sneakers gone (barefoot)
#    Stage 3: jacket off, striped Breton shirt + scarf + beret (barefoot)
#    Stage 4: white tank top + barefoot + flying sweat
#    Frame indices match generate_art.py:
#      0..15 run | 16..19 jump | 20..26 airborne/fall | 27,29..37 stumble | 28 slide
# =============================================================================

def _draw_designer_frame(c: Canvas, ox: int, frame: int, stage: int) -> None:
    has_tube = (stage == 0)
    has_shoes = (stage <= 1)
    has_jacket = (stage <= 2)
    has_breton = (stage == 3)
    has_scarf = (stage <= 3)
    has_beret = (stage <= 3)

    thigh_l = 6.5
    shin_l = 6.5
    upper_arm_l = 4.6
    forearm_l = 4.4

    def draw_art_tube(hx: float, hy: float, sx: float, sy: float, swing: float) -> None:
        """Cylindrical drafting/art tube slung diagonally crossbody across the back."""
        if not has_tube:
            return
        # Diagonal crossbody slant from behind upper shoulder across back past opposite hip.
        x0, y0 = sx - 6.0 + math.sin(swing) * 0.4, max(2.0, sy - 3.8)
        x1, y1 = hx - 0.4 - math.sin(swing) * 0.3, min(22.2, hy + 2.8)
        c.capsule(ox + x0, y0, ox + x1, y1, 1.55, BCN.TUBE_DK)
        c.capsule(ox + x0, y0, ox + x1, y1, 1.15, BCN.TUBE)
        c.line(ox + x0 - 0.5, y0 + 0.5, ox + x1 - 0.5, y1 + 0.5, BCN.TUBE_HI)
        # Signature coral end cap peeking behind shoulder
        c.circle(ox + x0, y0, 1.45, BCN.TUBE_CAP)
        c.set(ox + int(round(x0 - 0.4)), int(round(y0 - 0.6)), BCN.MOS_CORAL_HI)
        # Subtle brass seam band near bottom cap
        bx = x0 * 0.25 + x1 * 0.75
        by = y0 * 0.25 + y1 * 0.75
        c.circle(ox + bx, by, 1.1, BCN.TUBE_CAP)
        c.set(ox + int(round(x1)), int(round(y1)), BCN.TUBE_DK)

    def draw_scarf_tail(sx: float, sy: float, wave: float, lift: float) -> None:
        """Fluttering Catalan teal scarf tail trailing behind neck/shoulder."""
        if not has_scarf:
            return
        tip_x = sx - 7.0 - min(2.4, lift * 0.35)
        tip_y = sy + 0.6 - min(2.8, lift * 0.45) + math.sin(wave) * 1.3
        mid_x = sx - 3.6
        mid_y = sy + 0.4 - min(1.5, lift * 0.25) + math.sin(wave + 0.7) * 0.8
        # Lower dark fold
        c.capsule(ox + sx - 0.8, sy + 0.2, ox + mid_x, mid_y + 0.6, 0.95, BCN.SCARF_DK)
        c.capsule(ox + mid_x, mid_y + 0.4, ox + tip_x, tip_y + 0.5, 0.75, BCN.SCARF_DK)
        # Lit main scarf ribbon
        c.capsule(ox + sx - 0.6, sy - 0.2, ox + mid_x, mid_y, 0.85, BCN.SCARF)
        c.capsule(ox + mid_x, mid_y, ox + tip_x, tip_y, 0.68, BCN.SCARF)
        c.set(ox + int(round(mid_x)), int(round(mid_y - 0.5)), BCN.SCARF_HI)
        # Coral tassel/stripe near tail end
        c.set(ox + int(round(tip_x + 0.9)), int(round(tip_y)), BCN.SCARF_ACC)
        c.set(ox + int(round(tip_x - 0.2)), int(round(tip_y + 0.4)), BCN.SCARF_ACC)

    def draw_leg_ik(hx: float, hy: float, fx: float, fy: float, is_front: bool, toe_pitch: float = 0.0) -> None:
        kx, ky, afx, afy = _solve_ik(hx, hy, fx, fy, thigh_l, shin_l, bend_dir=-1.0)
        pants = BCN.PANTS if is_front else BCN.PANTS_BACK
        c.capsule(ox + hx, hy, ox + kx, ky, 1.5, pants)
        c.capsule(ox + kx, ky, ox + afx, min(28.0, afy), 1.2, pants)
        if is_front:
            c.line(ox + hx + 0.8, hy, ox + kx + 0.8, ky, BCN.PANTS_HI)
        if has_shoes:
            fy_cl = min(28.4, afy)
            tx = afx + 2.7
            ty = max(22.0, min(28.4, fy_cl + toe_pitch))
            # Crisp cream canvas sneakers with coral accent stripe & dark sole
            sole_c = BCN.SHOE_SOLE if is_front else P.VOID
            upper_c = BCN.SHOE if is_front else shade(BCN.SHOE, -70)
            c.capsule(ox + afx - 0.5, fy_cl + 0.3, ox + tx, ty + 0.3, 0.9, sole_c)
            c.capsule(ox + afx - 0.4, fy_cl - 0.2, ox + tx - 0.2, ty - 0.2, 0.85, upper_c)
            if is_front:
                c.set(ox + int(round(afx + 0.8)), min(28, int(round(fy_cl - 0.4))), BCN.SHOE_TRIM)
                c.set(ox + int(round(tx - 0.2)), min(28, int(round(ty - 0.4))), P.WHITE)
        else:
            # Barefoot! Warm skin ankle + foot + toe highlight
            skin_c = BCN.SKIN if is_front else BCN.SKIN_SH
            fy_cl = min(28.4, afy)
            c.capsule(ox + afx - 0.3, fy_cl, ox + afx + 2.2, min(28.4, fy_cl + toe_pitch * 0.6), 0.82, skin_c)
            c.set(ox + int(round(afx)), min(27, int(round(fy_cl - 1.0))), skin_c)
            if is_front:
                c.set(ox + int(round(afx + 2.1)), min(28, int(round(fy_cl))), BCN.SKIN_HI)

    def draw_arm_ik(sx: float, sy: float, hx: float, hy: float, is_front: bool) -> None:
        ex, ey, ahx, ahy = _solve_ik(sx, sy, hx, hy, upper_arm_l, forearm_l, bend_dir=1.0)
        if has_jacket:
            sleeve = BCN.JACKET if is_front else BCN.JACKET_SH
            cuff = BCN.JACKET_HI if is_front else BCN.JACKET_DK
        elif has_breton:
            sleeve = BCN.BRETON_CREAM if is_front else BCN.BRETON_SH
            cuff = BCN.BRETON_NAVY
        else:
            sleeve = BCN.SKIN if is_front else BCN.SKIN_SH
            cuff = None

        c.capsule(ox + sx, sy, ox + ex, ey, 1.2, sleeve)
        c.capsule(ox + ex, ey, ox + ahx, ahy, 1.0, sleeve)
        if has_breton and is_front:
            # Navy Breton stripes wrapping forearm/elbow
            c.set(ox + int(round(sx * 0.5 + ex * 0.5)), int(round(sy * 0.5 + ey * 0.5)), BCN.BRETON_NAVY)
            c.set(ox + int(round(ex)), int(round(ey)), BCN.BRETON_NAVY)
        if is_front and has_jacket:
            c.line(ox + sx + 0.5, sy, ox + ex + 0.5, ey, BCN.JACKET_HI)
        if cuff is not None:
            c.set(ox + int(round(ahx * 0.78 + ex * 0.22)), int(round(ahy * 0.78 + ey * 0.22)), cuff)
        c.circle(ox + ahx, ahy, 0.85, BCN.SKIN if is_front else BCN.SKIN_SH)

    def draw_cardigan_tail(hx: float, hy: float, sx: float, sy: float, wave: float, lift: float) -> None:
        """Warm flowing ochre cardigan skirt behind hips when sprinting."""
        if not has_jacket:
            return
        drape = min(2.2, max(0.0, lift * 0.4))
        hem_y = min(25.2, hy + 5.2 - drape * 0.5)
        back_x = hx - 3.8 - drape * 0.75 + math.sin(wave) * 0.65
        c.polygon([
            (ox + sx - 1.2, sy + 2.4),
            (ox + hx + 0.4, hy - 0.6),
            (ox + hx + 0.9, hy + 2.0),
            (ox + hx - 0.6, hem_y - 0.4),
            (ox + back_x, hem_y - 0.6),
            (ox + hx - 2.2, hy + 1.8),
        ], BCN.JACKET_SH)
        c.line(ox + hx - 1.2, hy + 0.4, ox + back_x, hem_y - 0.6, BCN.JACKET)
        c.hline(ox + int(round(back_x)), int(round(hem_y - 0.5)), max(2, int(round(hx - 0.5 - back_x))), BCN.JACKET_DK)

    def draw_torso(hx: float, hy: float, sx: float, sy: float, coat_wave: float) -> None:
        dx, dy = sx - hx, sy - hy
        nx, ny = -dy, dx
        ln = max(1e-4, math.hypot(nx, ny))
        nx, ny = nx / ln, ny / ln

        if has_jacket:
            body_col = BCN.JACKET
        elif has_breton:
            body_col = BCN.BRETON_CREAM
        else:
            body_col = BCN.TANK

        poly = [
            (ox + sx + nx * 2.3, sy + ny * 2.3),
            (ox + sx - nx * 2.0, sy - ny * 2.0),
            (ox + hx - nx * 1.8, hy - ny * 1.8),
            (ox + hx + nx * 2.3, hy + ny * 2.3),
        ]
        c.polygon(poly, body_col)

        if has_jacket:
            # Open warm cardigan showing Breton stripes peeking underneath!
            c.line(ox + sx + 1.7, sy - 0.2, ox + hx + 1.5, hy, BCN.BRETON_CREAM)
            for k in (0.2, 0.45, 0.7):
                px = int(round(sx + (hx - sx) * k + 1.6))
                py = int(round(sy + (hy - sy) * k))
                c.set(ox + px, py, BCN.BRETON_NAVY)
            # Cardigan highlight & dark trim edge + buttons
            c.line(ox + sx - 1.5, sy, ox + hx - 1.5, hy + 0.2, BCN.JACKET_HI)
            c.line(ox + sx + 0.8, sy + 0.4, ox + hx + 0.7, hy, BCN.JACKET_DK)
            # Crossbody leather strap when carrying the art tube
            if has_tube:
                c.line(ox + sx - 1.0, sy - 0.4, ox + hx + 1.9, hy + 0.4, BCN.STRAP)
                c.set(ox + int(round((sx + hx) * 0.5 + 0.3)), int(round((sy + hy) * 0.5)), BCN.BUCKLE)
            # Belt peeking at waist
            c.hline(ox + int(round(hx - 1.6)), int(round(hy + 1.1)), 4, BCN.BELT)
        elif has_breton:
            # Iconic horizontal navy & cream Breton mariniere stripes
            top_y = int(round(sy))
            bot_y = int(round(hy + 1.0))
            for sy_row in range(top_y + 1, bot_y):
                if (sy_row - top_y) % 2 == 0:
                    t = (sy_row - sy) / max(0.5, hy - sy)
                    cx = sx + (hx - sx) * t
                    c.hline(ox + int(round(cx - 1.8)), sy_row, 4, BCN.BRETON_NAVY)
            # Fluttering hem edge & leather belt
            c.hline(ox + int(round(hx - 1.8)), int(round(hy + 1.0)), 5, BCN.BELT)
            c.set(ox + int(round(hx + 2.0)), int(round(hy + 1.0)), BCN.BUCKLE)
            flap = math.sin(coat_wave) * 0.7
            c.line(ox + hx - 1.6, hy + 0.6, ox + hx - 3.6, hy + 1.4 + flap, BCN.BRETON_CREAM)
        else:
            # Sleeveless white ribbed tank top + bare shoulders + belt
            c.line(ox + sx + 0.9, sy, ox + hx + 1.2, hy, BCN.TANK_RIB)
            c.line(ox + sx - 0.8, sy + 0.3, ox + hx - 0.6, hy, BCN.TANK_RIB)
            c.circle(ox + sx + 0.2, sy + 0.6, 1.3, BCN.SKIN)
            c.hline(ox + int(round(hx - 1.7)), int(round(hy + 1.0)), 5, BCN.BELT)
            c.set(ox + int(round(hx + 2.1)), int(round(hy + 1.0)), BCN.BUCKLE)

        # Teal scarf collar wrap snugly around neck (stages 0..3)
        if has_scarf:
            c.capsule(ox + sx - 1.3, sy - 0.6, ox + sx + 2.0, sy - 0.3, 1.0, BCN.SCARF_DK)
            c.capsule(ox + sx - 1.2, sy - 0.9, ox + sx + 1.9, sy - 0.6, 0.85, BCN.SCARF)
            c.set(ox + int(round(sx + 1.0)), int(round(sy - 0.8)), BCN.SCARF_ACC)
            c.set(ox + int(round(sx - 0.4)), int(round(sy - 1.2)), BCN.SCARF_HI)

    def draw_head(hx: float, hy: float, panicked: bool = False) -> None:
        # Warm Mediterranean face
        c.circle(ox + hx, hy, 2.7, BCN.SKIN)
        c.set(ox + int(round(hx + 2.3)), int(round(hy + 0.2)), BCN.SKIN_HI)
        c.set(ox + int(round(hx + 1.1)), int(round(hy + 2.0)), BCN.SKIN_SH)
        # Wavy dark designer hair peeking below beret / flying free in stage 4
        c.capsule(ox + hx - 2.3, hy - 0.4, ox + hx - 0.4, hy - 2.1, 1.05, BCN.HAIR)
        c.set(ox + int(round(hx - 2.0)), int(round(hy + 0.7)), BCN.HAIR)
        c.set(ox + int(round(hx - 1.6)), int(round(hy - 1.4)), BCN.HAIR_HI)

        if has_beret:
            # Iconic tilted burgundy creative beret with soft crown & stem!
            c.polygon([
                (ox + hx - 3.9, hy - 2.3),
                (ox + hx - 2.6, hy - 4.2),
                (ox + hx + 0.8, hy - 4.4),
                (ox + hx + 2.8, hy - 3.0),
                (ox + hx + 1.8, hy - 1.6),
                (ox + hx - 2.8, hy - 1.2),
            ], BCN.BERET)
            c.line(ox + hx - 2.4, hy - 3.9, ox + hx + 0.7, hy - 4.1, BCN.BERET_HI)
            c.line(ox + hx - 2.6, hy - 1.3, ox + hx + 1.7, hy - 1.7, BCN.BERET_DK)
            c.set(ox + int(round(hx - 0.9)), int(round(hy - 5.0)), BCN.BERET_DK)  # tiny stem nub
        else:
            # Stage 4: wind-blown tousled dark curls, no beret!
            c.capsule(ox + hx - 1.6, hy - 2.4, ox + hx + 1.6, hy - 2.2, 1.15, BCN.HAIR)
            c.line(ox + hx - 2.2, hy - 1.6, ox + hx - 4.3, hy - 2.8, BCN.HAIR)
            c.set(ox + int(round(hx - 0.5)), int(round(hy - 3.0)), BCN.HAIR_HI)
            c.set(ox + int(round(hx + 0.8)), int(round(hy - 2.8)), BCN.HAIR)

        # Creative round glasses glint & dark eye
        c.rect(ox + int(round(hx + 0.4)), int(round(hy - 0.9)), 2, 2, BCN.GLASSES)
        c.set(ox + int(round(hx - 0.3)), int(round(hy - 0.7)), P.VOID)
        if panicked or stage >= 3:
            c.set(ox + int(round(hx + 1.8)), int(round(hy + 1.2)), P.VOID)

        # Stage 4 flying sweat droplets! (subtle hint also at stage 3)
        if stage == 4:
            phase = frame % 4
            dx1 = -3.8 - (phase * 0.7)
            dy1 = -2.0 + (phase % 2) * 0.8
            c.set(ox + int(round(hx + dx1)), int(round(hy + dy1)), BCN.SWEAT)
            c.set(ox + int(round(hx + dx1 - 0.8)), int(round(hy + dy1 - 0.5)), BCN.SWEAT_HI)
            c.set(ox + int(round(hx - 3.2 - ((phase + 2) % 3) * 0.9)),
                  int(round(hy + 0.4 - (phase % 2) * 0.6)), BCN.SWEAT)
            if phase in (0, 2):
                c.set(ox + int(round(hx + 1.8)), int(round(hy - 2.2)), BCN.SWEAT_HI)
        elif stage >= 2 and (frame % 4 in (0, 1)):
            c.set(ox + int(round(hx - 3.7)), int(round(hy - 2.0)), BCN.SWEAT)

    # ---- Slide crouch (frame 28) ----
    if frame == 28:
        hip_x, hip_y = 11.4, 24.0
        sh_x, sh_y = 8.8, 19.2
        draw_art_tube(hip_x, hip_y, sh_x, sh_y, swing=0.6)
        draw_scarf_tail(sh_x, sh_y, wave=0.5, lift=2.5)
        draw_cardigan_tail(hip_x, hip_y, sh_x, sh_y, wave=0.4, lift=2.4)
        draw_arm_ik(sh_x, sh_y + 0.4, 4.2, 27.6, is_front=False)
        draw_leg_ik(hip_x, hip_y, 11.8, 28.3, is_front=False)
        draw_torso(hip_x, hip_y, sh_x, sh_y, coat_wave=0.4)
        draw_leg_ik(hip_x + 0.6, hip_y + 0.2, 22.8, 28.1, is_front=True, toe_pitch=-0.6)
        draw_arm_ik(sh_x + 0.8, sh_y + 0.4, 15.8, 20.6, is_front=True)
        draw_head(9.6, 15.6, panicked=True)
        return

    # ---- Run cycle (0..15): smooth 2-bone IK sprint gait ----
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
        c.circle(ox + sh_x + 0.4, sh_y - 1.2, 1.3, BCN.SKIN)

        ffx_o, ffy_o = _lerp_loop(_RUN_FOOT_OFFSETS, u)
        bfx_o, bfy_o = _lerp_loop(_RUN_FOOT_OFFSETS, u + 0.5)
        f_toe = -1.2 if ffx_o < -3.0 else (0.5 if ffx_o > 4.0 else 0.0)
        b_toe = -1.2 if bfx_o < -3.0 else (0.5 if bfx_o > 4.0 else 0.0)

        fhx_o, fhy_o = _lerp_loop(_RUN_HAND_OFFSETS, u + 0.5)
        bhx_o, bhy_o = _lerp_loop(_RUN_HAND_OFFSETS, u)

        draw_art_tube(hip_x, hip_y, sh_x, sh_y, swing=phase_rad)
        draw_scarf_tail(sh_x, sh_y, wave=phase_rad * 1.4, lift=1.2 + abs(math.sin(phase_rad)) * 1.1)
        draw_cardigan_tail(hip_x, hip_y, sh_x, sh_y, wave=phase_rad * 1.5, lift=1.5 + abs(math.sin(phase_rad)) * 1.1)
        draw_arm_ik(sh_x, sh_y + 0.4, sh_x + bhx_o, sh_y + bhy_o, is_front=False)
        draw_leg_ik(hip_x, hip_y, hip_x + bfx_o, hip_y + bfy_o, is_front=False, toe_pitch=b_toe)
        draw_torso(hip_x, hip_y, sh_x, sh_y, coat_wave=phase_rad * 1.5)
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
        draw_art_tube(hip_x, hip_y, sh_x, sh_y, swing=t * 1.8)
        draw_scarf_tail(sh_x, sh_y, wave=t * 2.2, lift=0.8)
        draw_cardigan_tail(hip_x, hip_y, sh_x, sh_y, wave=0.8 + t * 1.8, lift=0.8)
        draw_arm_ik(sh_x, sh_y + 0.3, sh_x - 5.2, sh_y + 3.8, is_front=False)
        draw_leg_ik(hip_x, hip_y, hip_x - 5.8, hip_y + 10.6 - t * 1.4, is_front=False, toe_pitch=1.0)
        draw_torso(hip_x, hip_y, sh_x, sh_y, coat_wave=t * 2.0)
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
        draw_art_tube(hip_x, hip_y, sh_x, sh_y, swing=wave)
        draw_scarf_tail(sh_x, sh_y, wave=wave * 1.8, lift=4.2)
        draw_cardigan_tail(hip_x, hip_y, sh_x, sh_y, wave=wave * 1.8, lift=4.4)
        draw_arm_ik(sh_x, sh_y + 0.3, sh_x - 6.0, sh_y - 2.6 + math.sin(wave) * 1.4, is_front=False)
        draw_leg_ik(hip_x, hip_y, hip_x - 6.2 + math.sin(wave) * 1.2, hip_y + 9.2, is_front=False)
        draw_torso(hip_x, hip_y, sh_x, sh_y, coat_wave=wave * 1.8)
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
    draw_art_tube(hip_x, hip_y, sh_x, sh_y, swing=st * 6.0)
    draw_scarf_tail(sh_x, sh_y, wave=st * 7.0, lift=2.0)
    draw_cardigan_tail(hip_x, hip_y, sh_x, sh_y, wave=st * 7.5, lift=1.8)
    draw_arm_ik(sh_x, sh_y + 0.3, sh_x - 5.2, min(27.5, sh_y + 4.4), is_front=False)
    draw_leg_ik(hip_x, hip_y, hip_x - 5.2 + st * 2.2, 28.4, is_front=False)
    draw_torso(hip_x, hip_y, sh_x, sh_y, coat_wave=st * 7.5)
    draw_leg_ik(hip_x, hip_y, hip_x + 5.8, 28.4, is_front=True)
    draw_arm_ik(sh_x + 0.3, sh_y + 0.4, sh_x + 5.4, min(27.8, sh_y + 5.4), is_front=True)
    draw_head(hd_x, hd_y, panicked=True)


def make_player_stage(stage: int) -> Canvas:
    c = Canvas(1140, 30)
    for f in range(38):
        _draw_designer_frame(c, f * 30, f, stage)
    return c


# =============================================================================
# 2. OBSTACLES (72x18 = 4 frames of 18x18, bottom-aligned to y=17)
#    0: mosaic park bench (Park Guell trencadis wave bench)
#    1: Spanish classical guitar case
#    2: terracotta planter rack with overflowing blooms
#    3: wooden painter's easel with coastal canvas
# =============================================================================

def _draw_mosaic_bench(c: Canvas, ox: int) -> None:
    # Wrought-iron curved legs grounded at y=17
    c.rect(ox + 2, 13, 2, 5, BCN.IRON_DK)
    c.rect(ox + 14, 13, 2, 5, BCN.IRON_DK)
    c.set(ox + 2, 14, BCN.IRON_HI)
    c.set(ox + 14, 14, BCN.IRON_HI)
    c.hline(ox + 1, 17, 4, BCN.IRON)
    c.hline(ox + 13, 17, 4, BCN.IRON)
    c.hline(ox + 4, 15, 10, BCN.IRON)
    # Serpentine Gaudi-inspired undulating mosaic backrest
    pal = {
        "G": BCN.MOS_GROUT,
        "B": BCN.MOS_COBALT,
        "T": BCN.MOS_TEAL,
        "t": BCN.MOS_TEAL_HI,
        "Y": BCN.MOS_GOLD,
        "y": BCN.MOS_GOLD_HI,
        "C": BCN.MOS_CORAL,
        "c": BCN.MOS_CORAL_HI,
        "W": BCN.MOS_CREAM,
        "D": BCN.IRON_DK,
    }
    rows = [
        "....GGtGG..GGyGG..",
        "...GBTWTCGGCYBTBG.",
        "..GTCBYBCTBTYWBCTG",
        ".GBYWTCTBYGCTBYWBG",
        ".GCTBGTYWCTBGTYCTG",
        "..GWWWWWWWWWWWWG..",
        ".GBYCTBTYCWBTYCBG.",
        ".GTTWWCCYYBBTTWWG.",
        "..DDDDDDDDDDDDDD..",
    ]
    _stamp_map(c, ox, 5, rows, pal)


def _draw_guitar_case(c: Canvas, ox: int) -> None:
    # Spanish classical guitar hardshell case propped upright slightly tilted
    c.polygon([(ox + 5, 17), (ox + 12, 17), (ox + 14, 11), (ox + 11, 7),
               (ox + 11, 1), (ox + 7, 1), (ox + 7, 7), (ox + 4, 11)], BCN.CASE_DK)
    c.polygon([(ox + 6, 16), (ox + 11, 16), (ox + 13, 11), (ox + 10, 7),
               (ox + 10, 2), (ox + 8, 2), (ox + 8, 7), (ox + 5, 11)], BCN.CASE)
    # Warm leather bevel highlight along left/top rim
    c.line(ox + 6, 16, ox + 5, 11, BCN.CASE_HI)
    c.line(ox + 5, 11, ox + 8, 7, BCN.CASE_HI)
    c.vline(ox + 8, 2, 5, BCN.CASE_HI)
    c.hline(ox + 7, 1, 5, BCN.CASE_HI)
    # Center stitched seam & brass latches + rubber feet
    c.vline(ox + 9, 2, 15, BCN.CASE_DK)
    for ly in (5, 10, 14):
        c.set(ox + 6 if ly > 8 else ox + 7, ly, BCN.BRASS)
        c.set(ox + 12 if ly > 8 else ox + 11, ly, BCN.BRASS_HI)
    # Side carry handle
    c.vline(ox + 14, 9, 4, BCN.IRON_DK)
    c.set(ox + 13, 9, BCN.BRASS)
    c.set(ox + 13, 12, BCN.BRASS)
    # Small colorful Barcelona mosaic decal sticker on body
    c.rect(ox + 10, 12, 2, 2, BCN.MOS_TEAL)
    c.set(ox + 11, 12, BCN.MOS_GOLD)
    # Rubber base bumpers flush on y=17
    c.set(ox + 5, 17, BCN.IRON_DK)
    c.set(ox + 12, 17, BCN.IRON_DK)


def _draw_planter_rack(c: Canvas, ox: int) -> None:
    # Wrought-iron two-tier stand grounded at y=17
    c.vline(ox + 3, 5, 13, BCN.IRON_DK)
    c.vline(ox + 14, 5, 13, BCN.IRON_DK)
    c.vline(ox + 4, 6, 11, BCN.IRON_HI)
    c.hline(ox + 2, 17, 3, BCN.IRON)
    c.hline(ox + 13, 17, 3, BCN.IRON)
    c.hline(ox + 3, 10, 12, BCN.IRON)
    c.hline(ox + 3, 15, 12, BCN.IRON)
    # Top decorative iron arch finial
    c.hline(ox + 5, 4, 8, BCN.IRON_DK)
    c.set(ox + 4, 5, BCN.IRON_DK)
    c.set(ox + 13, 5, BCN.IRON_DK)

    # Bottom pair of terracotta pots
    for px in (5, 10):
        c.polygon([(ox + px, 12), (ox + px + 4, 12), (ox + px + 3, 15), (ox + px + 1, 15)], BCN.TERRA)
        c.hline(ox + px - 0, 12, 4, BCN.TERRA_HI)
        c.vline(ox + px + 3, 13, 2, BCN.TERRA_SH)
        c.set(ox + px + 1, 15, BCN.TERRA_DK)
        # Leafy sprouts
        c.rect(ox + px, 10, 3, 2, BCN.LEAF)
        c.set(ox + px + 1, 9, BCN.LEAF_HI)
        c.set(ox + px + 2, 10, BCN.FLOWER)
    # Hero upper terracotta planter overflowing with geraniums
    c.polygon([(ox + 5, 6), (ox + 13, 6), (ox + 11, 10), (ox + 7, 10)], BCN.TERRA)
    c.hline(ox + 5, 6, 8, BCN.TERRA_HI)
    c.hline(ox + 6, 7, 6, BCN.TERRA_SH)
    c.vline(ox + 11, 7, 3, BCN.TERRA_DK)
    # Trailing foliage & vibrant Mediterranean blossoms
    c.circle(ox + 7, 4, 2.2, BCN.LEAF_DK)
    c.circle(ox + 10, 4, 2.4, BCN.LEAF)
    c.set(ox + 6, 3, BCN.LEAF_HI)
    c.set(ox + 11, 3, BCN.LEAF_HI)
    c.set(ox + 4, 7, BCN.LEAF)
    c.set(ox + 13, 7, BCN.LEAF_DK)
    for bx, by in ((6, 2), (9, 2), (11, 4), (7, 4)):
        c.set(ox + bx, by, BCN.FLOWER)
    c.set(ox + 9, 1, BCN.FLOWER_HI)
    c.set(ox + 6, 1, BCN.FLOWER_HI)


def _draw_wooden_easel(c: Canvas, ox: int) -> None:
    # A-frame painter's tripod easel grounded at y=17
    c.line(ox + 8, 2, ox + 3, 17, BCN.WOOD_SH)
    c.line(ox + 9, 2, ox + 14, 17, BCN.WOOD_DK)
    c.line(ox + 9, 3, ox + 10, 17, BCN.WOOD_SH)  # rear support leg
    c.line(ox + 8, 2, ox + 4, 16, BCN.WOOD_HI)
    # Cross shelf tray
    c.hline(ox + 3, 12, 12, BCN.WOOD_DK)
    c.hline(ox + 3, 11, 12, BCN.WOOD_HI)
    # Tiny paint dabs on shelf
    c.set(ox + 5, 10, BCN.MOS_CORAL)
    c.set(ox + 8, 10, BCN.MOS_TEAL)
    c.set(ox + 11, 10, BCN.MOS_GOLD)
    # Stretched canvas painting a sunny Barcelona sea & sky scene!
    c.rect(ox + 3, 3, 11, 8, BCN.WOOD_DK)
    c.rect(ox + 4, 4, 9, 6, BCN.PORC)
    # Mediterranean blue sky + sun + sea stripes + white sailboat dot
    c.hline(ox + 4, 4, 9, BCN.MOS_TEAL_HI)
    c.hline(ox + 4, 5, 9, BCN.MOS_TEAL_HI)
    c.rect(ox + 10, 4, 2, 2, BCN.MOS_GOLD_HI)
    c.hline(ox + 4, 6, 9, BCN.MOS_GOLD)
    c.hline(ox + 4, 7, 9, BCN.MOS_CORAL)
    c.hline(ox + 4, 8, 9, BCN.MOS_COBALT)
    c.hline(ox + 4, 9, 9, BCN.MOS_TEAL)
    c.set(ox + 7, 7, BCN.PORC)
    c.set(ox + 7, 6, BCN.PORC)
    # Top brass clamp & feet grounded flush on y=17
    c.hline(ox + 7, 2, 4, BCN.WOOD_HI)
    c.set(ox + 3, 17, BCN.WOOD_DK)
    c.set(ox + 10, 17, BCN.WOOD_DK)
    c.set(ox + 14, 17, BCN.WOOD_DK)


def make_obstacles() -> Canvas:
    c = Canvas(72, 18)
    _draw_mosaic_bench(c, 0)
    _draw_guitar_case(c, 18)
    _draw_planter_rack(c, 36)
    _draw_wooden_easel(c, 54)
    return c


# =============================================================================
# 3. OBSTACLES2 (36x18 = 2 frames of 18x18, bottom-aligned to y=17)
#    0: cafe chalk stand (sidewalk A-frame menu board)
#    1: tiled bollard (mosaic-wrapped street bollard)
# =============================================================================

def _draw_cafe_chalk_stand(c: Canvas, ox: int) -> None:
    # A-frame wooden legs angled cleanly in 3/4 view, grounded at y=17
    c.line(ox + 3, 4, ox + 2, 17, BCN.WOOD_DK)
    c.line(ox + 13, 4, ox + 14, 17, BCN.WOOD_DK)
    c.line(ox + 13, 5, ox + 16, 17, BCN.WOOD_SH)  # rear back-brace leg joined to top corner
    c.hline(ox + 5, 13, 10, BCN.IRON)  # stabilizing chain bar
    # Wooden border frame
    c.rect(ox + 3, 3, 11, 12, BCN.WOOD)
    c.hline(ox + 3, 3, 11, BCN.WOOD_HI)
    c.vline(ox + 3, 3, 12, BCN.WOOD_HI)
    c.vline(ox + 13, 3, 12, BCN.WOOD_DK)
    # Dark slate chalkboard face
    c.rect(ox + 4, 4, 9, 10, BCN.SLATE)
    c.hline(ox + 4, 4, 9, BCN.SLATE_HI)
    # Mini chalk menu lettering + warm coffee icon doodle
    c.hline(ox + 5, 5, 7, BCN.MOS_GOLD_HI)
    c.hline(ox + 5, 7, 5, BCN.CHALK)
    c.hline(ox + 5, 9, 6, BCN.CHALK)
    c.hline(ox + 5, 11, 4, BCN.MOS_CORAL_HI)
    # Tiny steaming chalk cup on right side
    c.rect(ox + 10, 10, 2, 2, BCN.CHALK)
    c.set(ox + 11, 9, BCN.MOS_TEAL_HI)
    # Grounded feet on y=17
    c.set(ox + 2, 17, BCN.WOOD_DK)
    c.set(ox + 14, 17, BCN.WOOD_DK)
    c.set(ox + 16, 17, BCN.WOOD_DK)
    # Tiny brass hinge pin at top center
    c.set(ox + 8, 2, BCN.BRASS_HI)


def _draw_tiled_bollard(c: Canvas, ox: int) -> None:
    # Heavy stone/iron base plinth grounded at y=17
    c.rect(ox + 4, 15, 10, 3, BCN.IRON_DK)
    c.hline(ox + 4, 15, 10, BCN.IRON_HI)
    c.hline(ox + 3, 17, 12, BCN.IRON_DK)
    # Cylindrical bollard core wrapped in colorful trencadis mosaic bands
    c.rect(ox + 5, 5, 8, 10, BCN.MOS_GROUT)
    tile_rows = [
        "BTTYYCCB",
        "WCCBBTTW",
        "YBBWCCYY",
        "TTCCYYBT",
        "CCYTTBWW",
        "BYYCCTTB",
        "TTWBBYYC",
        "WCCYYTTB",
        "BBTTCCYY",
        "YYYYWWWW",
    ]
    pal = {
        "B": BCN.MOS_COBALT,
        "T": BCN.MOS_TEAL,
        "Y": BCN.MOS_GOLD,
        "C": BCN.MOS_CORAL,
        "W": BCN.MOS_CREAM,
    }
    _stamp_map(c, ox + 5, 5, tile_rows, pal)
    # Cylindrical shading: highlight left edge, darken right edge
    for yy in range(5, 15):
        c.set(ox + 5, yy, lerp_color(c.get(ox + 5, yy), P.WHITE, 0.25))
        c.set(ox + 12, yy, lerp_color(c.get(ox + 12, yy), BCN.IRON_DK, 0.35))
    # Iron collar ring + domed mosaic cap
    c.hline(ox + 4, 5, 10, BCN.IRON_DK)
    c.hline(ox + 4, 4, 10, BCN.BRASS)
    c.polygon([(ox + 5, 4), (ox + 6, 2), (ox + 11, 2), (ox + 12, 4)], BCN.MOS_TEAL)
    c.hline(ox + 6, 2, 6, BCN.MOS_TEAL_HI)
    c.set(ox + 7, 3, BCN.MOS_GOLD_HI)
    c.set(ox + 9, 3, BCN.MOS_CORAL_HI)
    c.set(ox + 11, 3, BCN.MOS_COBALT)
    c.set(ox + 8, 1, BCN.BRASS_HI)
    c.set(ox + 9, 1, BCN.BRASS_HI)


def make_obstacles2() -> Canvas:
    c = Canvas(36, 18)
    _draw_cafe_chalk_stand(c, 0)
    _draw_tiled_bollard(c, 18)
    return c


# =============================================================================
# 4. FLIGHT PICKUP (36x12 = 3 frames of 12x12)
#    0: croissant & coffee cup (cortado)
#    1: colorful mosaic tile diamond
#    2: Spanish guitar pick
# =============================================================================

def make_flight_pickup() -> Canvas:
    c = Canvas(36, 12)
    pal = {
        # Croissant + cafe cup
        "S": (236, 232, 224, 215), "s": (204, 198, 186, 190),
        "P": BCN.PORC, "p": BCN.PORC_SH,
        "K": BCN.COFFEE, "m": BCN.CREMA,
        "G": BCN.CROISSANT, "g": BCN.CROISSANT_HI, "d": BCN.CROISSANT_DK,
        # Mosaic diamond
        "W": P.WHITE, "O": BCN.MOS_GROUT,
        "B": BCN.MOS_COBALT, "T": BCN.MOS_TEAL, "t": BCN.MOS_TEAL_HI,
        "Y": BCN.MOS_GOLD, "y": BCN.MOS_GOLD_HI,
        "C": BCN.MOS_CORAL, "c": BCN.MOS_CORAL_HI,
        # Guitar pick
        "R": BCN.PICK, "r": BCN.PICK_HI, "D": BCN.PICK_DK,
        "A": BCN.MOS_GOLD_HI,
    }
    croissant_coffee = [
        "........S...",
        ".......s.S..",
        "......PPPP..",
        ".....PmmKPP.",
        ".....PKKKP..",
        ".ggd..PPP...",
        "gGGGd.PpP...",
        "gGggd.ppp...",
        "dGGGggGGd...",
        ".dGGGGGd....",
        "..ddddd.....",
        "............",
    ]
    mosaic_diamond = [
        ".....WW.....",
        "....WtTW....",
        "...WTTYYW...",
        "..WtTCcBYW..",
        ".WTTCCBBYYW.",
        "WtyCBWWBCytW",
        "WtyCBWWBCytW",
        ".WYYBBCCtTW.",
        "..WYBcCTtW..",
        "...WYYTTW...",
        "....WTTW....",
        ".....WW.....",
    ]
    guitar_pick = [
        "............",
        "..DDDDDDDD..",
        ".DrrAAAARRD.",
        "DrrAARRRRrrD",
        "DRrRRRRrRRRD",
        "DRRRrrWRRRRD",
        ".DRRRWRRRRD.",
        ".DRRRRRRRRD.",
        "..DRRRRRRD..",
        "...DRRRRD...",
        "....DRRD....",
        ".....DD.....",
    ]
    _stamp_map(c, 0, 0, croissant_coffee, pal)
    _stamp_map(c, 12, 0, mosaic_diamond, pal)
    _stamp_map(c, 24, 0, guitar_pick, pal)
    return c


# =============================================================================
# 5. FLIGHT GLIDER WINGS (36x22 RGBA each)
#    Painted Spanish folding fan (abanico) wings facing right!
#    flight-coat-wing.png: richly painted crimson/gold/teal silk abanico glider
#    flight-paper-plane.png: brighter ivory/cream & gold painted abanico dart
# =============================================================================

def _draw_spanish_fan_wing(c: Canvas, variant: str) -> None:
    """Procedural radial pleated Spanish folding fan (abanico) glider wing."""
    pivot_x, pivot_y = 6.0, 17.5
    is_light = (variant == "paper")

    # Angle sweep in screen coords (Y down): fans gracefully up and right
    ang_start = -math.radians(82)   # steep leading top rib
    ang_end = -math.radians(4)      # near-horizontal trailing rib
    outer_r = 28.0 if not is_light else 27.0
    inner_r = 10.2
    num_pleats = 7

    for y in range(c.height):
        for x in range(c.width):
            dx = (x + 0.5) - pivot_x
            dy = (y + 0.5) - pivot_y
            r = math.hypot(dx, dy)
            if r < 1.0:
                continue
            ang = math.atan2(dy, dx)
            if ang < ang_start or ang > ang_end:
                continue

            u = (ang - ang_start) / (ang_end - ang_start)  # 0..1 across fan arc
            # Subtle scalloped edge at outer rim for authentic abanico silhouette
            pleat_pos = (u * num_pleats) % 1.0
            scallop = math.sin(pleat_pos * math.pi) * 1.35
            r_max = outer_r - (1.0 - math.sin(u * math.pi)) * 2.0 + scallop
            if r > r_max:
                continue

            # Pleat index and ridge shading (alternating convex/concave silk folds)
            pleat_i = int(math.floor(u * num_pleats))
            ridge_shade = -18 if pleat_pos < 0.25 else (14 if pleat_pos > 0.72 else 0)

            # Wooden ribs (calado fretwork sticks) radiating from brass pivot pin
            on_rib = (pleat_pos < 0.11 or pleat_pos > 0.90)
            if r < inner_r:
                if on_rib or r < 4.5 or (pleat_pos > 0.44 and pleat_pos < 0.56 and r > 5.0):
                    col = BCN.FAN_WOOD_HI if pleat_pos > 0.7 else BCN.FAN_WOOD
                    if is_light:
                        col = lerp_color(col, BCN.FAN_GOLD, 0.52)
                    c.set(x, y, shade(col, ridge_shade // 2))
                continue

            # Outer painted silk / paper leaf (pais / abanico canopy)
            edge_dist = r_max - r
            if edge_dist < 1.4:
                # Crisp lace / gold scalloped rim highlight
                c.set(x, y, BCN.FAN_LACE if is_light else BCN.FAN_GOLD_HI)
                continue
            if edge_dist < 2.8:
                trim_col = BCN.FAN_GOLD if is_light else BCN.FAN_NAVY
                c.set(x, y, shade(trim_col, ridge_shade // 2))
                continue

            if is_light:
                # Bright airy ivory-cream & gold painted fan (matches higher paper-plane lum!)
                if r < inner_r + 4.5:
                    col = BCN.FAN_GOLD_HI if pleat_i % 2 == 0 else BCN.FAN_CREAM
                elif pleat_i % 2 == 0:
                    col = BCN.FAN_CREAM
                else:
                    col = BCN.FAN_LACE
                # Subtle teal & coral floral mosaic dots painted on middle band
                if abs(r - (inner_r + 9.2)) < 2.0 and 0.3 < pleat_pos < 0.72:
                    col = BCN.MOS_CORAL_HI if pleat_i % 2 == 0 else BCN.FAN_TEAL_HI
                # Gold filigree inner arc
                if abs(r - (inner_r + 1.0)) < 0.9:
                    col = BCN.FAN_GOLD
                c.set(x, y, shade(col, ridge_shade // 2))
            else:
                # Rich Mediterranean crimson / coral / teal / gold abanico glider
                if abs(r - (inner_r + 1.0)) < 0.95:
                    col = BCN.FAN_GOLD_HI
                elif r < inner_r + 5.2:
                    col = BCN.FAN_TEAL if pleat_i % 2 == 0 else BCN.FAN_NAVY
                elif pleat_i % 3 == 0:
                    col = BCN.FAN_RED
                elif pleat_i % 3 == 1:
                    col = BCN.FAN_RED_HI
                else:
                    col = BCN.FAN_GOLD
                # Painted mosaic floral petal highlight along mid-outer band
                if abs(r - (inner_r + 10.0)) < 2.1 and 0.34 < pleat_pos < 0.68:
                    col = BCN.FAN_CREAM if pleat_i % 3 != 2 else BCN.FAN_TEAL_HI
                c.set(x, y, shade(col, ridge_shade))

    # Crisp outer guard sticks trimmed flush with the scalloped silk edges
    guard_r = outer_r - 2.2
    tx = pivot_x + math.cos(ang_start) * guard_r
    ty = pivot_y + math.sin(ang_start) * guard_r
    bx = pivot_x + math.cos(ang_end) * guard_r
    by = pivot_y + math.sin(ang_end) * guard_r
    guard_col = BCN.FAN_GOLD if is_light else BCN.FAN_WOOD_HI
    c.line(pivot_x, pivot_y, tx, ty, guard_col)
    c.line(pivot_x, pivot_y, bx, by, BCN.FAN_WOOD if not is_light else BCN.FAN_CREAM_SH)

    # Ornate brass pivot pin (clavillo) at lower-left handle corner
    c.circle(pivot_x, pivot_y, 1.9, BCN.BRASS_DK)
    c.circle(pivot_x, pivot_y, 1.2, BCN.BRASS)
    c.set(int(round(pivot_x - 0.3)), int(round(pivot_y - 0.4)), BCN.BRASS_HI)


def make_flight_coat_wing() -> Canvas:
    c = Canvas(36, 22)
    _draw_spanish_fan_wing(c, variant="coat")
    return c


def make_flight_paper_plane() -> Canvas:
    c = Canvas(36, 22)
    _draw_spanish_fan_wing(c, variant="paper")
    return c


# =============================================================================
# WRAPPED SEAMLESS DRAWING HELPERS (for 480px parallax tiles)
# =============================================================================

def _w_rect(c: Canvas, x: int, y: int, w: int, h: int, col: RGBA) -> None:
    for xx in range(x, x + w):
        wx = xx % c.width
        for yy in range(max(0, y), min(c.height, y + h)):
            c.set(wx, yy, col)


def _w_hline(c: Canvas, x: int, y: int, length: int, col: RGBA) -> None:
    if 0 <= y < c.height:
        for i in range(length):
            c.set((x + i) % c.width, y, col)


def _w_vline(c: Canvas, x: int, y: int, length: int, col: RGBA) -> None:
    wx = x % c.width
    for i in range(length):
        yy = y + i
        if 0 <= yy < c.height:
            c.set(wx, yy, col)


def _w_poly(c: Canvas, pts: list[Tuple[float, float]], col: RGBA) -> None:
    for off in (-c.width, 0, c.width):
        c.polygon([(px + off, py) for px, py in pts], col)


def _w_line(c: Canvas, x0: float, y0: float, x1: float, y1: float, col: RGBA) -> None:
    for off in (-c.width, 0, c.width):
        c.line(x0 + off, y0, x1 + off, y1, col)


def _w_px(c: Canvas, x: int, y: int, col: RGBA) -> None:
    if 0 <= y < c.height:
        c.set(x % c.width, y, col)


# =============================================================================
# 6. BACKGROUND SKYLINE (480x48 RGBA, seamless, neutral mid-grey/slate)
#    Sagrada Familia cluster of ornate parabolic spires + coastal lighthouse
#    silhouette + Mediterranean low rooftops. Matched to BG_SKYLINE_BASE = (134,134,150).
# =============================================================================

def _draw_sagrada_spire(c: Canvas, cx: int, base_y: int, h: int, half_w: float, body_col: RGBA) -> None:
    """Parabolic perforated Gaudi bell tower with sculpted trencadis finial cross."""
    hi = shade(body_col, 14)
    dk = shade(body_col, -12)
    top_y = max(2, base_y - h)
    # Tapered parabolic silhouette
    for y in range(top_y + 4, base_y + 1):
        t = (y - top_y) / max(1.0, base_y - top_y)  # 0 at tip -> 1 at base
        hw = max(1.0, half_w * (t ** 0.62))
        x0 = int(round(cx - hw))
        x1 = int(round(cx + hw))
        _w_hline(c, x0, y, x1 - x0 + 1, body_col)
        _w_px(c, x0, y, hi)
        _w_px(c, x1, y, dk)
        # Signature perforated louver bands along the bell tower
        if (y - top_y) % 4 == 0 and (x1 - x0) >= 3:
            for lx in range(x0 + 1, x1, 2):
                _w_px(c, lx, y, dk)
    # Ornate pine-cone / lantern pinnacle & subtle finial tip
    _w_rect(c, cx - 1, top_y + 1, 3, 3, shade(body_col, 8))
    _w_px(c, cx, top_y, shade(body_col, 18))
    _w_px(c, cx - 1, top_y + 2, hi)
    _w_px(c, cx + 1, top_y + 2, dk)


def _draw_sagrada_cluster(c: Canvas, cx: int, base_y: int, body_col: RGBA) -> None:
    """Iconic Sagrada Familia basilica cluster: base nave, 4 bell spires & central lantern."""
    hi = shade(body_col, 12)
    dk = shade(body_col, -11)
    # Wide sculpted facade base & stepped buttresses
    _w_rect(c, cx - 26, base_y - 16, 53, 17, body_col)
    _w_hline(c, cx - 26, base_y - 16, 53, hi)
    # Central transept gable & rose window dots
    _w_poly(c, [(cx - 10, base_y - 16), (cx, base_y - 24), (cx + 10, base_y - 16)], shade(body_col, 3))
    _w_rect(c, cx - 2, base_y - 14, 5, 5, dk)
    _w_px(c, cx, base_y - 12, shade(body_col, 20))
    # Lancet arched gallery openings
    for ax in (-19, -14, -9, 9, 14, 19):
        _w_vline(c, cx + ax, base_y - 11, 5, dk)
        _w_px(c, cx + ax, base_y - 12, dk)

    # Four soaring parabolic Nativity/Passion bell spires + taller central tower
    _draw_sagrada_spire(c, cx - 20, base_y - 11, 27, 3.6, shade(body_col, -2))
    _draw_sagrada_spire(c, cx - 12, base_y - 13, 31, 4.0, body_col)
    _draw_sagrada_spire(c, cx + 12, base_y - 13, 31, 4.0, shade(body_col, 2))
    _draw_sagrada_spire(c, cx + 20, base_y - 11, 26, 3.6, shade(body_col, -4))
    # Towering central Jesus Christ lantern spire rising gracefully above all four
    _draw_sagrada_spire(c, cx, base_y - 16, 31, 5.2, shade(body_col, 4))
    # Subtle four-armed finial cross at apex
    apex_y = max(1, base_y - 47)
    _w_vline(c, cx, apex_y, 4, shade(body_col, 20))
    _w_hline(c, cx - 1, apex_y + 1, 3, shade(body_col, 20))


def _draw_coastal_lighthouse(c: Canvas, cx: int, base_y: int, h: int, body_col: RGBA) -> None:
    """Mediterranean stone lighthouse perched on a low coastal headland."""
    hi = shade(body_col, 14)
    dk = shade(body_col, -12)
    # Gentle rocky headland mound
    _w_poly(c, [
        (cx - 20, base_y + 6),
        (cx - 12, base_y - 2),
        (cx + 12, base_y - 2),
        (cx + 22, base_y + 6),
    ], shade(body_col, -5))
    _w_line(c, cx - 12, base_y - 2, cx + 12, base_y - 2, shade(body_col, 8))

    # Tapered cylindrical stone tower with subtle horizontal bands
    top_y = base_y - h
    for y in range(top_y + 5, base_y):
        t = (y - top_y) / max(1.0, h)
        hw = 2.6 + t * 2.2
        x0, x1 = int(round(cx - hw)), int(round(cx + hw))
        stripe = shade(body_col, 6 if ((y - top_y) // 5) % 2 == 0 else -4)
        _w_hline(c, x0, y, x1 - x0 + 1, stripe)
        _w_px(c, x0, y, hi)
        _w_px(c, x1, y, dk)

    # Corbel gallery balcony, lantern room & domed cap
    _w_hline(c, cx - 4, top_y + 4, 9, dk)
    _w_hline(c, cx - 4, top_y + 3, 9, hi)
    _w_rect(c, cx - 2, top_y + 1, 5, 3, shade(body_col, 22))  # bright lantern slit
    _w_vline(c, cx, top_y + 1, 3, shade(body_col, 28))
    _w_poly(c, [(cx - 3, top_y + 1), (cx, top_y - 2), (cx + 3, top_y + 1)], dk)
    _w_px(c, cx, top_y - 2, hi)
    # Soft faint horizontal lighthouse beam wisps (very subtle grey)
    for dx in (5, 7, 9, 12):
        _w_px(c, cx + dx, top_y + 2, with_alpha(shade(body_col, 26), max(45, 130 - dx * 8)))
        _w_px(c, cx - dx, top_y + 2, with_alpha(shade(body_col, 26), max(45, 130 - dx * 8)))


def make_background_barcelona() -> Canvas:
    width, height = 480, 48
    c = Canvas(width, height)
    base = BG_SKYLINE_BASE  # (134, 134, 150, 255)
    rng = random.Random(4201)

    # 1. Rolling Montjuic / coastal ridge silhouette spanning 480px seamlessly
    for x in range(width):
        a = x / width * math.pi * 2.0
        ridge = 29 + math.sin(a * 2.0 + 0.4) * 4.5 + math.sin(a * 5.0 - 0.7) * 2.0
        ry = int(round(ridge))
        _w_vline(c, x, ry, height - ry, shade(base, -4))
        _w_px(c, x, ry, shade(base, 8))

    # 2. Low Mediterranean city block silhouettes with occasional domes & pitched gables
    x = 0
    while x < width:
        # Leave breathing room around the two iconic Sagrada & Lighthouse zones
        if 76 <= x <= 146 or 258 <= x <= 316 or 382 <= x <= 440:
            x += 8
            continue
        bw = rng.randint(12, 24)
        bh = rng.randint(14, 24)
        top = height - bh
        body = shade(base, rng.randint(-6, 9))
        _w_rect(c, x, top, bw, bh, body)
        _w_hline(c, x, top, bw, shade(body, 14))
        _w_vline(c, x, top, bh, shade(body, 6))
        _w_vline(c, x + bw - 1, top, bh, shade(body, -10))

        style = rng.randint(0, 3)
        if style == 1 and bw >= 14:
            # Gentle rounded Mediterranean dome / cupola
            _w_poly(c, [
                (x + 3, top),
                (x + bw // 2 - 2, top - 5),
                (x + bw // 2 + 2, top - 5),
                (x + bw - 3, top),
            ], shade(body, 5))
            _w_px(c, x + bw // 2, top - 6, shade(body, 15))
        elif style == 2 and bw >= 16:
            # Twin slim bell turret
            _w_rect(c, x + 2, top - 6, 4, 6, shade(body, -2))
            _w_px(c, x + 3, top - 7, shade(body, 12))

        # Sparse low-contrast neutral window pixels
        for wy in range(top + 4, height - 10, 4):
            for wx in range(x + 2, x + bw - 2, 3):
                r = hash2d(wx, wy, 107) % 9
                if r == 0:
                    _w_px(c, wx, wy, shade(base, 20))
                elif r == 1:
                    _w_px(c, wx, wy, shade(base, -12))
        x += bw + rng.randint(1, 4)

    # Guarantee smooth seam continuity across x=0 / x=width
    _w_rect(c, -10, height - 18, 20, 18, shade(base, -2))
    _w_hline(c, -10, height - 18, 20, shade(base, 12))

    # 3. Iconic Sagrada Familia clusters + coastal lighthouse silhouettes
    _draw_sagrada_cluster(c, 112, 42, shade(base, 2))
    _draw_coastal_lighthouse(c, 286, 40, 26, shade(base, 1))
    _draw_sagrada_cluster(c, 412, 42, shade(base, -1))
    # Subtle smaller harbor lighthouse / Torre-style dome near x=204
    _draw_coastal_lighthouse(c, 204, 41, 18, shade(base, -3))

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


# =============================================================================
# 7. MIDGROUND1 & MIDGROUND2 (480x97 RGBA, seamless)
#    Warm Mediterranean terracotta roofs, wrought-iron balconies, arched windows,
#    and mosaic trim bands kept tightly matched to MID_SKYLINE_BASE luminance (~107).
# =============================================================================

def _draw_arched_window(c: Canvas, wx: int, wy: int, w: int, h: int, fill_col: RGBA,
                        frame_col: RGBA, sill_col: RGBA) -> None:
    """Mediterranean arched window with subtle rounded crown and shutters/frame."""
    # Arch top
    if w >= 4:
        _w_hline(c, wx + 1, wy, w - 2, fill_col)
        _w_rect(c, wx, wy + 1, w, h - 1, fill_col)
        _w_px(c, wx, wy, frame_col)
        _w_px(c, wx + w - 1, wy, frame_col)
    else:
        _w_px(c, wx + 1, wy, fill_col)
        _w_rect(c, wx, wy + 1, w, h - 1, fill_col)
    # Subtle side shutters & bottom stone sill
    _w_vline(c, wx - 1, wy + 1, h - 1, frame_col)
    _w_vline(c, wx + w, wy + 1, h - 1, frame_col)
    _w_hline(c, wx - 1, wy + h, w + 2, sill_col)


def _draw_wrought_balcony(c: Canvas, bx: int, by: int, bw: int, rail_col: RGBA,
                          ledge_col: RGBA, has_planter: bool) -> None:
    """Classic Eixample wrought-iron balcony with scroll balusters & stone corbel."""
    _w_hline(c, bx, by, bw, ledge_col)
    _w_hline(c, bx, by + 1, bw, shade(ledge_col, -16))
    _w_hline(c, bx, by - 3, bw, rail_col)
    for rx in range(bx, bx + bw, 2):
        _w_vline(c, rx, by - 3, 3, rail_col)
    # Subtle corbel brackets beneath balcony slab
    _w_px(c, bx + 1, by + 2, shade(ledge_col, -18))
    _w_px(c, bx + bw - 2, by + 2, shade(ledge_col, -18))
    if has_planter and bw >= 6:
        px = bx + bw // 2 - 1
        _w_hline(c, px, by - 4, 3, BCN.MID_TERRA_HI)
        _w_px(c, px, by - 5, shade(BCN.MID_MOS_A, 6))
        _w_px(c, px + 2, by - 5, shade(BCN.MID_MOS_A, 6))


def _draw_mosaic_trim_band(c: Canvas, bx: int, y: int, bw: int, seed: int) -> None:
    """Checkered trencadis mosaic frieze band subtly matching MID luminance."""
    tiles = (BCN.MID_MOS_A, BCN.MID_MOS_B, BCN.MID_MOS_C, shade(MID_SKYLINE_BASE, 16))
    for i in range(bw):
        col = tiles[(i + seed) % len(tiles)]
        _w_px(c, bx + i, y, col)
        _w_px(c, bx + i, y + 1, tiles[(i + seed + 2) % len(tiles)])


def _draw_terracotta_roof(c: Canvas, bx: int, top: int, bw: int, style: int, base: RGBA) -> None:
    """Sloped/scalloped Mediterranean barrel-tile roof in muted warm-slate tones."""
    hi = shade(BCN.MID_TERRA_HI, 4)
    mid = BCN.MID_TERRA
    dk = BCN.MID_TERRA_DK
    if style == 0:
        # Low pitched barrel-tile roof
        rh = min(8, max(4, bw // 6))
        for ry in range(rh):
            inset = int(round((1.0 - ry / max(1, rh)) * (bw * 0.14)))
            y = top - rh + ry
            _w_hline(c, bx + inset - 1, y, bw - inset * 2 + 2, mid if ry % 2 == 0 else dk)
        # Curved terracotta barrel ridge scallops along eave
        for tx in range(bx - 1, bx + bw + 1, 2):
            _w_px(c, tx, top - 1, hi)
            _w_px(c, tx + 1, top - 1, dk)
        _w_hline(c, bx + 2, top - rh, max(2, bw - 4), hi)
    elif style == 1:
        # Undulating Modernista/Gaudi curved parapet roofline
        for i in range(bw):
            wave = int(round(math.sin((i / max(1, bw - 1)) * math.pi) * 6.0))
            for y in range(top - wave, top):
                _w_px(c, bx + i, y, mid)
            _w_px(c, bx + i, top - wave, hi)
            if i % 3 == 0:
                _w_px(c, bx + i, top - wave + 1, BCN.MID_MOS_A if i % 6 == 0 else BCN.MID_MOS_B)
    else:
        # Classic Eixample stepped cornice with terracotta cap & rooftop chimneys
        _w_rect(c, bx - 1, top - 3, bw + 2, 3, mid)
        _w_hline(c, bx - 1, top - 3, bw + 2, hi)
        _w_hline(c, bx, top - 1, bw, dk)
        if bw >= 22:
            # Sculpted twisting chimney stack nod
            cx = bx + bw // 2
            _w_rect(c, cx - 2, top - 9, 4, 6, shade(base, 6))
            _w_hline(c, cx - 2, top - 9, 4, hi)
            _w_px(c, cx - 1, top - 8, BCN.MID_MOS_A)
            _w_px(c, cx, top - 7, BCN.MID_MOS_B)


def _make_midground_barcelona(seed: int, closer: bool) -> Canvas:
    width, height = 480, 97
    c = Canvas(width, height)
    base = MID_SKYLINE_BASE  # (100, 106, 125, 255)
    rng = random.Random(seed)

    # Generate full 480px row of Eixample / Gothic Quarter apartment blocks
    x = 0
    blocks: list[Tuple[int, int, int, int]] = []
    while x < width:
        bw = rng.randint(28, 48) if closer else rng.randint(24, 44)
        if x + bw > width:
            bw = width - x
        bh = rng.randint(44, 78) if closer else rng.randint(38, 72)
        blocks.append((x, bw, bh, rng.randint(0, 2)))
        gap = rng.randint(2, 6) if rng.random() < 0.35 else rng.randint(0, 1)
        x += bw + gap

    # Ensure seamless seam-bridging block across x=0 / x=width
    seam_bh = 56 if closer else 48
    blocks = [b for b in blocks if b[0] >= 12 and (b[0] + b[1]) <= width - 12]
    blocks.insert(0, (-14, 28, seam_bh, 0))

    win_lit = shade(base, 42)
    win_lit_soft = shade(base, 26)
    win_dark = shade(base, -18)
    shutter_col = shade(base, -10)
    ledge_col = shade(base, 18)

    for idx, (bx, bw, bh, roof_style) in enumerate(blocks):
        top = height - bh
        # Subtle alternation between cool-slate & warm-terracotta-tinted facade stone
        warm_mix = 0.25 if idx % 3 == 0 else (0.12 if idx % 2 == 0 else 0.0)
        body = lerp_color(shade(base, rng.randint(-6, 8)), BCN.MID_TERRA, warm_mix)
        _w_rect(c, bx, top, bw, bh, body)
        _w_vline(c, bx, top, bh, shade(body, 9))
        _w_vline(c, bx + bw - 1, top, bh, shade(body, -11))

        # Horizontal stucco stringcourses
        for fy in range(top + 12, height - 14, 15):
            _w_hline(c, bx, fy - 2, bw, shade(body, 6))

        # Mosaic trim frieze band right under the roofline cornice
        _draw_mosaic_trim_band(c, bx, top + 2, bw, seed=idx + seed)
        if closer and bh >= 58:
            _draw_mosaic_trim_band(c, bx, top + 30, bw, seed=idx + seed + 3)

        # Sloped terracotta barrel-tile roof or curved Modernista parapet
        _draw_terracotta_roof(c, bx, top, bw, roof_style, base)

        # Arched Mediterranean windows & wrought-iron balconies across floors
        win_w = 4 if closer else 3
        win_h = 7 if closer else 6
        step_x = 9 if closer else 8
        for floor_i, fy in enumerate(range(top + 8, height - 16, 15)):
            for wx in range(bx + 4, bx + bw - win_w - 2, step_x):
                roll = hash2d(wx, fy, seed) % 9
                if roll == 0:
                    fill = win_lit
                elif roll in (1, 2):
                    fill = win_lit_soft
                else:
                    fill = win_dark
                _draw_arched_window(c, wx, fy, win_w, win_h, fill, shutter_col, ledge_col)
                # Wrought-iron balcony beneath arched doors/windows
                if (roll % 2 == 0) or (closer and floor_i == 1):
                    _draw_wrought_balcony(c, wx - 1, fy + win_h, win_w + 2,
                                          BCN.MID_IRON, ledge_col,
                                          has_planter=((wx + floor_i) % 3 == 0))

        # Ground-floor Gothic arched arcade along lower zone (blends nicely into fade!)
        if height - 18 > top + 24:
            for ax in range(bx + 4, bx + bw - 6, 10):
                _draw_arched_window(c, ax, height - 20, 5, 7, shade(base, -16), shutter_col, ledge_col)

    # Seamless bottom fade directly into exact MID_SKYLINE_BASE RGB -> zero seam!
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


def make_midground1_barcelona() -> Canvas:
    return _make_midground_barcelona(seed=4101, closer=False)


def make_midground2_barcelona() -> Canvas:
    return _make_midground_barcelona(seed=4209, closer=True)


# =============================================================================
# 8. MOTHERSHIP: DRIFTING COASTAL HOT-AIR BALLOONS (240x40 RGBA)
#    Soft muted grey-tinted tones so ParallaxBackground colorBlendFactor tints
#    cleanly across every city weather mood.
# =============================================================================

def make_mothership_barcelona() -> Canvas:
    c = Canvas(240, 40)
    # (cx, cy, rx, ry, alpha_scale, stripe_phase)
    balloons = [
        (22, 23, 4.2, 5.2, 0.56, 0),
        (54, 15, 5.8, 7.2, 0.72, 1),
        (88, 24, 4.6, 5.6, 0.62, 2),
        (120, 14, 7.6, 9.6, 0.94, 0),   # hero center balloon
        (156, 22, 5.0, 6.2, 0.68, 1),
        (188, 14, 6.0, 7.4, 0.78, 2),
        (218, 22, 4.0, 5.0, 0.54, 0),
    ]

    # Soft neutral muted grey-slate palette with faint warm-cool undertone variation
    col_light = (196, 200, 208, 255)
    col_mid = (152, 158, 168, 255)
    col_shade = (118, 124, 136, 255)
    col_stripe_a = (172, 174, 184, 255)
    col_stripe_b = (134, 140, 152, 255)
    col_basket = (98, 96, 102, 255)
    col_rope = (108, 112, 122, 255)
    halo = (210, 214, 222, 64)

    for cx, cy, rx, ry, asc, sph in balloons:
        # Subtle atmospheric halo behind envelope
        c.dither_circle(cx, cy - 1.0, max(rx, ry) * 1.25, with_alpha(halo, int(62 * asc)), 0.55)

        # Classic teardrop hot-air balloon envelope pixel raster
        min_y = max(0, int(math.floor(cy - ry - 1)))
        max_y = min(c.height - 1, int(math.ceil(cy + ry + 1)))
        min_x = max(0, int(math.floor(cx - rx - 1)))
        max_x = min(c.width - 1, int(math.ceil(cx + rx + 1)))

        for y in range(min_y, max_y + 1):
            ny = (y + 0.5 - cy) / ry  # -1 top crown -> +1 narrow mouth
            if ny < -1.0 or ny > 1.0:
                continue
            # Rounded crown above equator, gracefully tapering cone below
            if ny < 0.0:
                half_w = rx * math.sqrt(max(0.0, 1.0 - ny * ny))
            else:
                half_w = rx * ((1.0 - ny * 0.72) * math.sqrt(max(0.0, 1.0 - ny * ny * 0.65)))
            for x in range(min_x, max_x + 1):
                dx = (x + 0.5) - cx
                if abs(dx) > half_w:
                    continue
                nx = dx / max(0.5, half_w)  # -1 left -> +1 right
                # Vertical gore stripes across envelope
                stripe = int(math.floor((nx + 1.0) * 2.5 + sph)) % 3
                if stripe == 0:
                    col = col_light if nx < 0.1 else col_mid
                elif stripe == 1:
                    col = col_stripe_a if nx < 0.25 else col_stripe_b
                else:
                    col = col_mid if nx < -0.2 else col_shade
                # Subtle horizontal decorative belly band
                if 0.02 < ny < 0.20:
                    col = shade(col, -12 if ((x + y) % 2 == 0) else 8)
                # Rim shading
                if nx < -0.62:
                    col = shade(col, 14)
                elif nx > 0.62:
                    col = shade(col, -14)
                c.set(x, y, with_alpha(col, int(238 * asc)))

        # Mouth collar, suspension rigging lines & small wicker gondola basket
        mouth_y = int(round(cy + ry))
        mw = max(2, int(round(rx * 0.42)))
        c.hline(int(round(cx - mw * 0.5)), mouth_y, mw, with_alpha(col_shade, int(225 * asc)))
        basket_y = min(c.height - 4, mouth_y + (3 if rx >= 5.5 else 2))
        if basket_y > mouth_y:
            c.line(cx - mw * 0.45, mouth_y, cx - 1, basket_y, with_alpha(col_rope, int(190 * asc)))
            c.line(cx + mw * 0.45, mouth_y, cx + 1, basket_y, with_alpha(col_rope, int(190 * asc)))
        bw = 4 if rx >= 6.5 else 3
        bh = 3 if rx >= 5.5 else 2
        c.rect(int(round(cx - bw / 2.0)), basket_y, bw, bh, with_alpha(col_basket, int(235 * asc)))
        c.hline(int(round(cx - bw / 2.0)), basket_y, bw, with_alpha(shade(col_basket, 22), int(235 * asc)))
    return c


# =============================================================================
# 9. BOMB: FALLING ORNATE COLORFUL MOSAIC PLANTER / BELL (40x80 = 2 x 40x40)
#    Top (0..39):    falling ornate mosaic bell-planter with chains & drag leaves
#    Bottom (40..79): cracked impact tilted on ground with scattered mosaic shards
# =============================================================================

def _paint_mosaic_shell(c: Canvas, cx: int, cy: int, top_w: float, bot_w: float,
                        h: int, oy: int, cracked: bool = False) -> None:
    """Draw a scalloped bell-shaped trencadis mosaic planter/bell body."""
    mosaic_cols = [
        BCN.MOS_COBALT, BCN.MOS_TEAL, BCN.MOS_GOLD,
        BCN.MOS_CORAL, BCN.MOS_CREAM, BCN.MOS_TEAL_HI,
    ]
    for yy in range(h):
        t = yy / max(1, h - 1)  # 0 top -> 1 bottom flare
        # Bell flare profile: tighter crown, wide ornate lower lip
        hw = top_w + (bot_w - top_w) * (t ** 1.35)
        y = oy + cy + yy
        x0 = int(round(cx - hw))
        x1 = int(round(cx + hw))
        for x in range(x0, x1 + 1):
            nx = (x - cx) / max(1.0, hw)
            # Chunky trencadis tile clusters with subtle grout lines
            cell_x = (x + (yy // 3)) // 3
            cell_y = yy // 3
            is_grout = ((x + yy) % 4 == 0 and yy % 3 == 0)
            if yy in (0, 1):
                col = BCN.BRASS_HI if yy == 0 else BCN.BRASS_DK
            elif yy >= h - 2:
                col = BCN.TERRA_HI if yy == h - 2 else BCN.TERRA_DK
            elif is_grout:
                col = BCN.MOS_GROUT
            else:
                idx = hash2d(cell_x, cell_y, 709) % len(mosaic_cols)
                col = mosaic_cols[idx]
            # Cylindrical left-lit / right-shaded curvature
            if nx < -0.58:
                col = shade(col, 24)
            elif nx > 0.55:
                col = shade(col, -34)
            # Jagged ceramic fracture line cutting across impact frame
            if cracked:
                jag = math.sin(yy * 1.15) * 1.6 + ((yy % 3) - 1) * 0.4
                if abs((x - cx) - (yy - 6) * 0.38 - jag) < 0.85:
                    col = P.VOID
                elif yy > 8 and abs((x - cx) + (yy - 11) * 0.55 - 1.2) < 0.65:
                    col = P.VOID
            c.set(x, y, col)
    # Dark interior hollow mouth underneath rim
    if not cracked:
        c.hline(int(round(cx - bot_w + 1)), oy + cy + h, max(4, int(round(bot_w * 2 - 2))), BCN.TERRA_DK)
        c.hline(int(round(cx - bot_w + 3)), oy + cy + h + 1, max(2, int(round(bot_w * 2 - 6))), P.VOID)


def make_bomb_barcelona() -> Canvas:
    c = Canvas(40, 80)

    # ---- Frame 0 (top 0..39): Falling ornate mosaic planter/bell ----
    # High-speed falling air streaks & snapping wrought-iron chains above
    c.vline(9, 1, 7, with_alpha(P.WHITE, 185))
    c.vline(30, 0, 8, with_alpha(P.WHITE, 175))
    c.line(15, 2, 17, 10, BCN.IRON_HI)
    c.line(25, 1, 22, 10, BCN.IRON_HI)
    for link_y in (3, 6, 9):
        c.set(16, link_y, BCN.IRON_DK)
        c.set(23, link_y, BCN.IRON_DK)

    # Ornate wrought-iron top bail ring & hanging foliage swept upward by drag
    c.circle(20, 10, 3.0, BCN.BRASS_DK)
    c.circle(20, 10, 1.8, BCN.BRASS_HI)
    for hy_off in (-1, 0, 1):
        for hx_off in (-1, 0, 1):
            if abs(hx_off) + abs(hy_off) <= 1:
                c.replace(20 + hx_off, 10 + hy_off, P.TRANS)
    # Trailing green leaves & coral petals flapping upwards off crown
    for lx, ly, col in (
        (13, 8, BCN.LEAF), (11, 6, BCN.LEAF_HI), (14, 11, BCN.LEAF_DK),
        (26, 7, BCN.LEAF), (28, 5, BCN.LEAF_HI), (25, 11, BCN.LEAF_DK),
        (15, 6, BCN.FLOWER), (24, 9, BCN.FLOWER_HI),
    ):
        c.rect(lx, ly, 2, 2, col)

    # Bell-shaped colorful trencadis mosaic planter body
    _paint_mosaic_shell(c, cx=20, cy=12, top_w=5.5, bot_w=11.5, h=18, oy=0, cracked=False)

    # Brass clapper ball peeking beneath bell rim
    c.circle(20, 32, 2.2, BCN.BRASS_DK)
    c.circle(19.5, 31.5, 1.4, BCN.BRASS_HI)
    # Subtle golden trim studs along bell lip
    for sx in range(11, 30, 3):
        c.set(sx, 28, BCN.MOS_GOLD_HI)
    # Speed specks falling around rim
    c.set(6, 18, BCN.MOS_TEAL_HI)
    c.set(34, 21, BCN.MOS_CORAL_HI)
    c.set(20, 36, BCN.MOS_GOLD_HI)

    # ---- Frame 1 (bottom 40..79): Shattered mosaic planter/bell on impact ----
    oy = 40
    # Warm dust impact puff along base
    c.dither_circle(20, oy + 32, 11.5, with_alpha(BCN.MOS_GROUT, 165), 0.78)
    c.dither_circle(11, oy + 33, 6.8, with_alpha(BCN.TERRA_SH, 130), 0.64)
    c.dither_circle(29, oy + 33, 7.0, with_alpha(BCN.TERRA_SH, 130), 0.64)
    # Bent iron chain slumped over top edge
    c.line(13, oy + 12, 18, oy + 15, BCN.IRON_HI)
    c.line(23, oy + 14, 29, oy + 11, BCN.IRON_HI)
    c.set(15, oy + 13, BCN.BRASS_HI)

    # Cracked mosaic bell shell settled lower on ground
    _paint_mosaic_shell(c, cx=19, cy=16, top_w=5.8, bot_w=12.2, h=17, oy=oy, cracked=True)

    # Crushed terracotta chip & spilled soil at base
    c.polygon([(12, oy + 32), (27, oy + 32), (29, oy + 35), (10, oy + 35)], BCN.TERRA_DK)
    c.hline(14, oy + 33, 10, BCN.TERRA_SH)
    # Flying colorful broken mosaic shards exploding outward!
    shards = [
        (7, oy + 18, BCN.MOS_TEAL_HI),
        (4, oy + 24, BCN.MOS_CORAL),
        (8, oy + 28, BCN.MOS_GOLD_HI),
        (32, oy + 17, BCN.MOS_COBALT),
        (35, oy + 23, BCN.MOS_CORAL_HI),
        (33, oy + 29, BCN.MOS_TEAL),
        (14, oy + 11, BCN.MOS_GOLD),
        (27, oy + 10, BCN.MOS_CREAM),
        (6, oy + 33, BCN.MOS_COBALT),
        (34, oy + 33, BCN.MOS_GOLD),
    ]
    for sx, sy, col in shards:
        c.rect(sx, sy, 2, 2, col)
        c.set(sx, sy, lerp_color(col, P.WHITE, 0.35))
    # Torn leaves & loose brass clapper rolling beside base
    c.circle(31, oy + 32, 1.8, BCN.BRASS_DK)
    c.set(30, oy + 31, BCN.BRASS_HI)
    c.rect(9, oy + 23, 2, 1, BCN.LEAF_HI)
    c.rect(29, oy + 25, 2, 1, BCN.LEAF)
    return c


# =============================================================================
# CATALOG & PREVIEW SHEETS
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
        "background-trimmed": make_background_barcelona,
        "midground1-trimmed": make_midground1_barcelona,
        "midground2-trimmed": make_midground2_barcelona,
        "mothership-filled": make_mothership_barcelona,
        "bomb": make_bomb_barcelona,
    }


def write_preview_sheets(out_dir: Path, preview_dir: Path) -> None:
    """Write enlarged contact sheets for visual QA (outside git repo)."""
    preview_dir.mkdir(parents=True, exist_ok=True)
    bg = (202, 206, 214, 255)

    # 1. Barcelona creative designer 5-stage contact sheet
    indices = [0, 3, 6, 10, 14, 17, 22, 28, 32]
    cell = 96
    sheet = Image.new("RGBA", (len(indices) * cell, 5 * cell), bg)
    for st in range(5):
        fname = "player.png" if st == 0 else f"player-stage{st}.png"
        pimg = Image.open(out_dir / fname).convert("RGBA")
        for col, idx in enumerate(indices):
            crop = pimg.crop((idx * 30, 0, (idx + 1) * 30, 30)).resize((cell - 6, cell - 6), Image.NEAREST)
            sheet.alpha_composite(crop, (col * cell + 3, st * cell + 3))
    sheet.save(preview_dir / "barcelona_runner.png")

    # 2. Obstacles, flight & bomb contact sheet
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
    props.save(preview_dir / "barcelona_props.png")

    # 3. Seamless skyline tiling preview (2x horizontal tile to inspect seams!)
    sky = Image.new("RGBA", (960, 280), (54, 62, 78, 255))
    bg_s = Image.open(out_dir / "background-trimmed.png").convert("RGBA")
    m1 = Image.open(out_dir / "midground1-trimmed.png").convert("RGBA")
    m2 = Image.open(out_dir / "midground2-trimmed.png").convert("RGBA")
    ms = Image.open(out_dir / "mothership-filled.png").convert("RGBA")
    sky.alpha_composite(ms, (120, 10))
    sky.alpha_composite(ms, (540, 18))
    sky.alpha_composite(bg_s, (0, 62))
    sky.alpha_composite(bg_s, (480, 62))
    sky.alpha_composite(m1, (0, 74))
    sky.alpha_composite(m1, (480, 74))
    sky.alpha_composite(m2, (0, 178))
    sky.alpha_composite(m2, (480, 178))
    sky.save(preview_dir / "barcelona_skylines.png")


def main() -> None:
    parser = argparse.ArgumentParser(description="Generate original Verge Barcelona pixel-art pack.")
    parser.add_argument("--out", default="Assets/images/city/barcelona", help="Output directory for PNGs")
    parser.add_argument("--preview", default="", help="Optional directory for preview contact sheets")
    args = parser.parse_args()

    out_dir = Path(args.out)
    out_dir.mkdir(parents=True, exist_ok=True)
    cat = build_catalog()
    for name, fn in sorted(cat.items()):
        canvas = fn()
        canvas.save(out_dir / f"{name}.png")
    print(f"Generated {len(cat)} original Barcelona PNGs in {out_dir}")

    if args.preview:
        pdir = Path(args.preview)
        write_preview_sheets(out_dir, pdir)
        print(f"Wrote preview sheets to {pdir}")


if __name__ == "__main__":
    main()
