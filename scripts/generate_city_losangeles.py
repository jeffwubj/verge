#!/usr/bin/env python3
"""Deterministic generator for Verge's Wave 4B Los Angeles (洛杉矶) pixel-art pack.

Generates 15 LA-themed PNGs into Assets/images/city/losangeles/ matching exact
dimensions, RGBA mode, frame semantics, and skyline luminance ranges of
Assets/images/. Reuses Canvas, P, IK helpers, and shading primitives from
scripts/generate_art.py so Los Angeles looks completely native to Verge.

Usage:
    python3 scripts/generate_city_losangeles.py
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
# Los Angeles Palette Accents (foreground sprites & props; skylines stay
# neutral mid-grey/slate so all Theme.swift palettes tint seamlessly).
# =============================================================================
class LA:
    # LA studio writer / commuter runner
    DENIM = (62, 102, 148, 255)          # classic mid-wash indigo denim jacket
    DENIM_HI = (108, 148, 192, 255)      # sun-faded shoulder / collar edge
    DENIM_SH = (40, 68, 104, 255)        # back sleeve / fold shadow
    DENIM_DK = (26, 44, 70, 255)         # cuff / hem seam / pocket
    DENIM_STITCH = (214, 174, 96, 255)   # brass buttons & topstitch

    PANTS = (48, 52, 60, 255)            # relaxed dark charcoal studio chinos
    PANTS_HI = (78, 86, 98, 255)
    PANTS_SH = (30, 34, 42, 255)

    TEE = (238, 240, 244, 255)           # crisp California white tee
    TEE_SH = (188, 194, 204, 255)

    BINDER = (226, 178, 54, 255)         # golden-yellow script binder
    BINDER_HI = (248, 214, 104, 255)
    BINDER_DK = (154, 114, 28, 255)
    BINDER_TAB = (206, 68, 62, 255)      # red "REVISED" tab edge
    PAGE = (246, 246, 242, 255)

    HAIR = (96, 68, 46, 255)             # sun-bleached warm brown hair
    HAIR_HI = (146, 108, 74, 255)
    HAIR_DK = (58, 38, 26, 255)

    SHADE_FR = (20, 22, 28, 255)         # classic black Wayfarer sunglasses
    SHADE_GL = (152, 216, 244, 255)      # coastal sky glint

    SNEAK = (34, 38, 46, 255)            # dark canvas sneakers
    SNEAK_HI = (78, 86, 100, 255)
    SNEAK_SOLE = (238, 240, 244, 255)    # crisp white rubber foxing & toe cap

    # Studio & beach props
    WOOD = (164, 114, 68, 255)           # warm teak / cedar wood
    WOOD_HI = (206, 156, 104, 255)
    WOOD_DK = (104, 68, 38, 255)

    CANVAS = (44, 48, 58, 255)           # black director chair sling canvas
    CANVAS_HI = (84, 92, 108, 255)
    CANVAS_DK = (24, 26, 34, 255)

    SURF_TEAL = (48, 178, 184, 255)      # Venice Beach turquoise board
    SURF_TEAL_HI = (122, 224, 226, 255)
    SURF_TEAL_DK = (26, 116, 124, 255)
    SURF_CORAL = (232, 98, 78, 255)      # sunset coral racing stripe
    SURF_CORAL_HI = (248, 152, 128, 255)
    SURF_CORAL_DK = (154, 54, 40, 255)
    SURF_CREAM = (246, 236, 212, 255)    # vintage cream surfboard resin
    SURF_CREAM_SH = (206, 194, 168, 255)

    CASE_BODY = (52, 56, 64, 255)        # matte road/flight case shell
    CASE_DK = (28, 30, 36, 255)
    ALUM = (192, 200, 212, 255)          # brushed aluminum trim & rivets
    ALUM_HI = (232, 238, 246, 255)
    ALUM_DK = (118, 126, 140, 255)

    TERRA = (178, 102, 74, 255)          # patio terracotta umbrella base
    TERRA_HI = (214, 138, 106, 255)
    TERRA_DK = (116, 60, 40, 255)

    BRASS = (218, 178, 72, 255)          # red-carpet stanchion brass
    BRASS_HI = (250, 226, 132, 255)
    BRASS_DK = (142, 108, 34, 255)

    VELVET = (174, 34, 46, 255)          # crimson velvet stanchion rope
    VELVET_HI = (224, 72, 82, 255)
    VELVET_DK = (106, 18, 26, 255)

    CONE = (236, 104, 34, 255)           # LA freeway traffic cone orange
    CONE_HI = (252, 152, 82, 255)
    CONE_DK = (158, 58, 18, 255)

    # Pickups: cold brew, gold trophy, clapperboard
    BREW_DK = (58, 34, 22, 255)
    BREW_MID = (116, 68, 40, 255)
    BREW_CREAM = (218, 186, 144, 255)
    ICE = (214, 238, 250, 255)
    STRAW = (46, 168, 118, 255)

    GOLD = (228, 184, 52, 255)
    GOLD_HI = (254, 232, 128, 255)
    GOLD_DK = (146, 106, 24, 255)

    # Skateboard glider accents
    DECK_MAPLE = (196, 150, 96, 255)
    DECK_HI = (230, 192, 138, 255)
    DECK_DK = (128, 86, 48, 255)
    WHEEL = (242, 198, 72, 255)

    # Vintage biplane & sky banner (muted atmospheric silhouette matching distant sky)
    PLANE_DARK = (38, 42, 50, 255)
    PLANE_MID = (72, 78, 92, 255)
    PLANE_HI = (128, 136, 150, 255)
    BANNER = (146, 152, 164, 255)
    BANNER_SH = (110, 116, 130, 255)
    BANNER_DK = (62, 68, 80, 255)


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


def _wrap_dither_band(
    c: Canvas,
    y_center: float,
    thickness: float,
    col: RGBA,
    seed: int,
    phase: float = 0.0,
    amp: float = 2.0,
    freq: int = 2,
) -> None:
    """Wrap-safe dithered horizontal haze/marine-layer band spanning full tile."""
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
            density = 1.0 - dist * dist
            thresh = BAYER_4X4[y & 3][x & 3] / 16.0
            if density * 0.90 >= thresh:
                c.set(x, y, col)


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


def _draw_palm(
    c: Canvas,
    base_x: float,
    base_y: float,
    top_y: float,
    lean: float,
    frond_r: float,
    trunk_col: RGBA,
    crown_col: RGBA,
    trunk_w: int = 1,
) -> None:
    """Wrap-safe slender California fan palm silhouette with curved trunk & full arching fronds."""
    steps = max(4, int(abs(base_y - top_y)))
    prev_x = base_x
    prev_y = base_y
    for i in range(1, steps + 1):
        t = i / steps
        cx = base_x + math.sin(t * math.pi * 0.85) * lean + t * lean * 0.35
        cy = base_y - (base_y - top_y) * t
        _wrap_line(c, prev_x, prev_y, cx, cy, trunk_col)
        if trunk_w >= 2 and t < 0.78:
            _wrap_line(c, prev_x + 1, prev_y, cx + 1, cy, shade(trunk_col, -5))
        prev_x, prev_y = cx, cy

    tx, ty = prev_x, top_y
    # Dense palm crown heart so fronds always read as a lush umbrella silhouette
    heart_r = 2 if frond_r >= 6.0 else 1
    _wrap_rect(c, int(round(tx)) - heart_r, int(round(ty)) - 1, heart_r * 2 + 1, 3, shade(crown_col, -6))
    # Symmetrical arching feather fronds fanning gracefully left, up, and right
    angles = (-3.05, -2.55, -2.05, -1.57, -1.10, -0.60, -0.10, 0.25, 2.88)
    for idx, ang in enumerate(angles):
        r = frond_r * (1.0 if idx % 2 == 0 else 0.82)
        mx = tx + math.cos(ang) * (r * 0.50)
        my = ty + math.sin(ang) * (r * 0.62) - 1.2
        ex = tx + math.cos(ang) * r
        ey = ty + math.sin(ang) * (r * 0.42) + (1.6 if abs(math.cos(ang)) > 0.55 else 0.2)
        col = shade(crown_col, 7 if math.sin(ang) < -0.3 else -4)
        _wrap_line(c, tx, ty, mx, my, col)
        _wrap_line(c, mx, my, ex, ey, crown_col)
        # Slightly thicker feathery leaflet pass for larger midground palms
        if frond_r >= 6.0:
            _wrap_line(c, tx, ty + 1, mx, my + 1, shade(crown_col, -6))
            droop_y = max(0, min(c.height - 1, int(round(ey + 1))))
            c.set(int(round(mx)) % c.width, max(0, min(c.height - 1, int(round(my + 2)))), shade(crown_col, -8))
            c.set(int(round(ex)) % c.width, droop_y, shade(crown_col, -8))
            if abs(math.cos(ang)) > 0.65:
                c.set(int(round(ex - math.copysign(1, math.cos(ang)))) % c.width, droop_y, crown_col)
        else:
            c.set(int(round(ex)) % c.width, max(0, min(c.height - 1, int(round(ey + 1)))), shade(crown_col, -6))


# =============================================================================
# 1. LA STUDIO WRITER / COMMUTER RUNNER (1140x30, 38 frames of 30x30 x 5 stages)
#    Stage 0: denim jacket + script binder + dark sunglasses + canvas sneakers
#    Stage 1: script binder gone
#    Stage 2: sneakers gone (barefoot)
#    Stage 3: denim jacket off, white tee + sunglasses (barefoot)
#    Stage 4: white tank top + barefoot + flying sweat
# =============================================================================

def _draw_la_runner_frame(c: Canvas, ox: int, frame: int, stage: int) -> None:
    has_binder = (stage == 0)
    has_sneakers = (stage <= 1)
    has_jacket = (stage <= 2)
    has_tee = (stage == 3)
    has_shades = (stage <= 3)

    thigh_l = 6.5
    shin_l = 6.5
    upper_arm_l = 4.6
    forearm_l = 4.5

    def draw_leg_ik(
        hx: float, hy: float, fx: float, fy: float,
        is_front: bool, toe_pitch: float = 0.0,
    ) -> None:
        kx, ky, afx, afy = _solve_ik(hx, hy, fx, fy, thigh_l, shin_l, bend_dir=-1.0)
        pants = LA.PANTS if is_front else LA.PANTS_SH
        c.capsule(ox + hx, hy, ox + kx, ky, 1.55, pants)
        c.capsule(ox + kx, ky, ox + afx, min(28.0, afy), 1.25, pants)
        if is_front:
            c.line(ox + hx + 0.9, hy, ox + kx + 0.9, ky, LA.PANTS_HI)
        fy_cl = min(28.5, afy)
        if has_sneakers:
            shoe_col = LA.SNEAK if is_front else P.VOID
            tx = afx + 2.8
            ty = max(22.0, min(28.5, fy_cl + toe_pitch))
            c.capsule(ox + afx - 0.5, fy_cl, ox + tx, ty, 0.95, shoe_col)
            # Crisp white canvas sneaker rubber sole & toe cap
            sole_col = LA.SNEAK_SOLE if is_front else P.MID_LIGHT
            c.line(ox + afx - 0.4, min(28.4, fy_cl + 0.45), ox + tx, min(28.4, ty + 0.45), sole_col)
            if is_front:
                c.set(ox + int(round(tx - 0.1)), min(28, int(round(ty - 0.2))), LA.SNEAK_SOLE)
                c.set(ox + int(round(afx + 1.0)), min(27, int(round(fy_cl - 0.4))), LA.SNEAK_HI)
        else:
            skin_c = P.SKIN if is_front else P.SKIN_SHADE
            c.capsule(
                ox + afx - 0.3, fy_cl,
                ox + afx + 2.2, min(28.5, fy_cl + toe_pitch * 0.6),
                0.85, skin_c,
            )
            c.set(ox + int(round(afx)), min(27, int(round(fy_cl - 1.0))), skin_c)
            if is_front:
                c.set(ox + int(round(afx + 2.1)), min(28, int(round(fy_cl))), P.SKIN_HI)

    def draw_jacket_hem(hx: float, hy: float, sx: float, sy: float, wave: float, lift: float) -> None:
        if not has_jacket:
            return
        flap = min(1.8, max(0.0, lift * 0.35))
        back_x = hx - 3.6 - flap * 0.7 + math.sin(wave) * 0.55
        hem_y = min(24.0, hy + 2.8 - flap * 0.3)
        c.polygon([
            (ox + sx - 1.5, sy + 2.4),
            (ox + hx + 0.2, hy - 0.4),
            (ox + hx - 0.6, hem_y),
            (ox + back_x, hem_y - 0.4),
            (ox + hx - 2.3, hy + 0.8),
        ], LA.DENIM_SH)
        c.line(ox + hx - 1.8, hy + 0.2, ox + back_x, hem_y - 0.4, LA.DENIM_HI)

    def draw_arm_ik(
        sx: float, sy: float, hx: float, hy: float,
        is_front: bool, carry_binder: bool = False,
    ) -> None:
        ex, ey, ahx, ahy = _solve_ik(sx, sy, hx, hy, upper_arm_l, forearm_l, bend_dir=1.0)
        if has_jacket:
            sleeve = LA.DENIM if is_front else LA.DENIM_SH
            cuff = LA.DENIM_HI if is_front else LA.DENIM_DK
            c.capsule(ox + sx, sy, ox + ex, ey, 1.28, sleeve)
            c.capsule(ox + ex, ey, ox + ahx, ahy, 1.08, sleeve)
            if is_front:
                c.line(ox + sx + 0.5, sy - 0.2, ox + ex + 0.5, ey - 0.2, LA.DENIM_HI)
            c.set(
                ox + int(round(ahx * 0.78 + ex * 0.22)),
                int(round(ahy * 0.78 + ey * 0.22)),
                cuff,
            )
        elif has_tee:
            c.capsule(ox + sx, sy, ox + ex, ey, 1.28, LA.TEE if is_front else LA.TEE_SH)
            c.capsule(ox + ex, ey, ox + ahx, ahy, 1.0, P.SKIN if is_front else P.SKIN_SHADE)
            if is_front:
                c.line(ox + sx + 0.5, sy - 0.2, ox + ex + 0.4, ey - 0.2, P.WHITE)
        else:
            sleeve = P.SKIN if is_front else P.SKIN_SHADE
            c.capsule(ox + sx, sy, ox + ex, ey, 1.22, sleeve)
            c.capsule(ox + ex, ey, ox + ahx, ahy, 1.0, sleeve)

        c.circle(ox + ahx, ahy, 0.9, P.SKIN if is_front else P.SKIN_SHADE)

        if carry_binder:
            # Bright yellow screenplay 3-ring binder tucked under grip
            bx = max(ox + 1, min(ox + 22, int(round(ox + ahx - 2.6))))
            by = max(2, min(22, int(round(ahy + 0.4))))
            c.rect(bx, by, 7, 7, LA.BINDER_DK)
            c.rect(bx + 1, by + 1, 5, 5, LA.BINDER)
            c.hline(bx + 1, by + 1, 5, LA.BINDER_HI)
            # Crisp white script pages & red revision tab peeking out top/right
            c.hline(bx + 1, by, 4, LA.PAGE)
            c.vline(bx + 6, by + 1, 4, LA.PAGE)
            c.set(bx + 6, by + 2, LA.BINDER_TAB)
            # Tiny brass binder brads on spine
            c.set(bx + 1, by + 2, LA.DENIM_STITCH)
            c.set(bx + 1, by + 4, LA.DENIM_STITCH)

    def draw_torso(hx: float, hy: float, sx: float, sy: float, wave: float) -> None:
        dx, dy = sx - hx, sy - hy
        nx, ny = -dy, dx
        ln = max(1e-4, math.hypot(nx, ny))
        nx, ny = nx / ln, ny / ln

        if has_jacket:
            body_col = LA.DENIM
        elif has_tee:
            body_col = LA.TEE
        else:
            body_col = P.TANK

        poly = [
            (ox + sx + nx * 2.45, sy + ny * 2.45),
            (ox + sx - nx * 2.15, sy - ny * 2.15),
            (ox + hx - nx * 1.9, hy - ny * 1.9),
            (ox + hx + nx * 2.45, hy + ny * 2.45),
        ]
        c.polygon(poly, body_col)
        mid_x = (hx * 0.62 + sx * 0.38) + 1.25
        mid_y = (hy * 0.62 + sy * 0.38)
        c.circle(ox + mid_x, mid_y, 1.85, body_col)

        if has_jacket:
            # Open indigo denim jacket revealing white tee strip down chest
            c.line(ox + sx + 1.7, sy - 0.3, ox + hx + 1.5, hy + 0.2, LA.TEE)
            c.line(ox + sx + 2.1, sy - 0.2, ox + hx + 1.9, hy + 0.1, P.WHITE)
            c.line(ox + sx - 1.5, sy, ox + hx - 1.6, hy + 0.3, LA.DENIM_HI)
            # Jacket collar & chest pocket brass button
            c.hline(ox + int(round(sx - 1.2)), int(round(sy - 0.6)), 3, LA.DENIM_HI)
            c.set(ox + int(round(sx + 0.5)), int(round(sy + 1.6)), LA.DENIM_STITCH)
            c.set(ox + int(round(hx + 0.3)), int(round(hy - 1.0)), LA.DENIM_STITCH)
            c.hline(ox + int(round(hx - 1.8)), int(round(hy + 1.0)), 5, LA.DENIM_DK)
            # Subtle sparkle on stage 1 once script binder is gone
            if stage == 1 and frame % 3 != 2:
                c.set(ox + int(round(sx - 2.8)), int(round(sy + 0.4 + (frame % 2))), LA.BINDER_HI)
        elif has_tee:
            # Clean white tee with subtle fold shading & fluttering hem
            c.line(ox + sx - 1.2, sy + 0.2, ox + hx - 1.3, hy + 0.1, LA.TEE_SH)
            c.line(ox + sx + 1.5, sy + 0.1, ox + hx + 1.3, hy - 0.2, P.WHITE)
            # Subtle minimal sunset chest stripe
            mx = ox + int(round((sx + hx) * 0.5 + 0.6))
            my = int(round((sy + hy) * 0.5 - 0.2))
            c.hline(mx - 1, my, 3, LA.SURF_CORAL)
            c.hline(ox + int(round(hx - 1.8)), int(round(hy + 1.0)), 5, P.BELT)
            flap = math.sin(wave) * 0.7
            c.line(ox + hx - 1.4, hy + 0.6, ox + hx - 3.3, hy + 1.3 + flap, LA.TEE)
        else:
            # White ribbed tank top + bare shoulders + dark belt
            c.line(ox + sx + 1.0, sy, ox + hx + 1.4, hy, P.TANK_RIB)
            c.line(ox + sx - 0.8, sy + 0.4, ox + hx - 0.6, hy, P.TANK_RIB)
            c.circle(ox + sx + 0.2, sy + 0.6, 1.35, P.SKIN)
            c.hline(ox + int(round(hx - 1.8)), int(round(hy + 1.0)), 5, P.BELT)
            c.set(ox + int(round(hx + 2.0)), int(round(hy + 1.0)), P.BUCKLE)

    def draw_head(hx: float, hy: float, panicked: bool = False) -> None:
        c.circle(ox + hx, hy, 2.75, P.SKIN)
        c.set(ox + int(round(hx + 2.4)), int(round(hy + 0.2)), P.SKIN_HI)
        c.set(ox + int(round(hx + 1.2)), int(round(hy + 2.1)), P.SKIN_SHADE)
        # Sun-bleached swept-back LA writer hair
        c.capsule(ox + hx - 2.4, hy - 1.4, ox + hx + 1.1, hy - 2.3, 1.1, LA.HAIR)
        c.capsule(ox + hx - 2.6, hy - 0.1, ox + hx - 1.5, hy - 1.5, 0.95, LA.HAIR_DK)
        c.set(ox + int(round(hx - 0.1)), int(round(hy - 2.6)), LA.HAIR_HI)
        c.set(ox + int(round(hx + 1.0)), int(round(hy - 2.4)), LA.HAIR_HI)
        if stage >= 3:
            c.line(ox + hx - 2.4, hy - 1.5, ox + hx - 4.4, hy - 2.6, LA.HAIR)
            c.set(ox + int(round(hx - 3.6)), int(round(hy - 1.0)), LA.HAIR_DK)

        if has_shades:
            # Dark Wayfarer sunglasses with bright sky reflection pixel
            sx_i = ox + int(round(hx + 0.2))
            sy_i = int(round(hy - 1.0))
            c.hline(sx_i - 1, sy_i, 4, LA.SHADE_FR)
            c.rect(sx_i, sy_i, 3, 2, LA.SHADE_FR)
            c.set(sx_i + 1, sy_i, LA.SHADE_GL)
        else:
            # Stage 4: sunglasses lost — wide panicked eye!
            c.set(ox + int(round(hx + 1.5)), int(round(hy - 0.6)), P.WHITE)
            c.set(ox + int(round(hx + 2.0)), int(round(hy - 0.5)), P.VOID)

        if panicked or stage >= 2:
            c.set(ox + int(round(hx + 1.9)), int(round(hy + 1.2)), P.VOID)

        # Flying sweat spray — big dramatic burst on stage 4
        if stage >= 4:
            phase = frame % 3
            c.set(ox + int(round(hx - 3.4 - phase * 0.8)), int(round(hy - 2.4 - (phase % 2))), P.SWEAT)
            c.set(ox + int(round(hx - 4.9 - ((phase + 1) % 2))), int(round(hy - 0.3)), P.WHITE)
            c.set(ox + int(round(hx - 2.4)), int(round(hy - 4.1 + (phase % 2))), P.SWEAT)
            c.set(ox + int(round(hx - 5.2)), int(round(hy - 2.1 + (phase % 2))), LA.SHADE_GL)
        elif stage >= 2 and (frame % 4 in (0, 1)):
            c.set(ox + int(round(hx - 3.5)), int(round(hy - 2.0)), P.SWEAT)

    # ---- Slide crouch (frame 28) ----
    if frame == 28:
        hip_x, hip_y = 11.4, 24.0
        sh_x, sh_y = 8.8, 19.2
        draw_jacket_hem(hip_x, hip_y, sh_x, sh_y, wave=0.4, lift=2.2)
        draw_arm_ik(sh_x, sh_y + 0.4, 4.2, 27.6, is_front=False)
        draw_leg_ik(hip_x, hip_y, 11.8, 28.3, is_front=False)
        draw_torso(hip_x, hip_y, sh_x, sh_y, wave=0.4)
        draw_leg_ik(hip_x + 0.6, hip_y + 0.2, 22.8, 28.1, is_front=True, toe_pitch=-0.6)
        draw_arm_ik(sh_x + 0.8, sh_y + 0.4, 15.8, 20.6, is_front=True, carry_binder=has_binder)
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
        if has_binder:
            fhx_o = fhx_o * 0.45 - 0.4
            fhy_o = 5.8 + abs(math.sin(phase_rad)) * 0.7

        draw_jacket_hem(hip_x, hip_y, sh_x, sh_y, wave=phase_rad * 1.5, lift=1.5 + abs(math.sin(phase_rad)))
        draw_arm_ik(sh_x, sh_y + 0.4, sh_x + bhx_o, sh_y + bhy_o, is_front=False)
        draw_leg_ik(hip_x, hip_y, hip_x + bfx_o, hip_y + bfy_o, is_front=False, toe_pitch=b_toe)
        draw_torso(hip_x, hip_y, sh_x, sh_y, wave=phase_rad * 1.5)
        draw_leg_ik(hip_x, hip_y, hip_x + ffx_o, hip_y + ffy_o, is_front=True, toe_pitch=f_toe)
        draw_arm_ik(sh_x + 0.3, sh_y + 0.5, sh_x + fhx_o, sh_y + fhy_o, is_front=True, carry_binder=has_binder)
        draw_head(hd_x, hd_y)
        return

    # ---- Jump launch / ascent (16..19) ----
    if frame <= 19:
        t = (frame - 16) / 3.0
        hip_x, hip_y = 14.0, 16.5 - t * 2.0
        sh_x, sh_y = hip_x + 3.4, hip_y - 6.6
        hd_x, hd_y = sh_x + 1.0, sh_y - 3.6
        draw_jacket_hem(hip_x, hip_y, sh_x, sh_y, wave=0.8 + t * 1.8, lift=1.0)
        draw_arm_ik(sh_x, sh_y + 0.3, sh_x - 5.2, sh_y + 3.8, is_front=False)
        draw_leg_ik(hip_x, hip_y, hip_x - 5.8, hip_y + 10.6 - t * 1.4, is_front=False, toe_pitch=1.0)
        draw_torso(hip_x, hip_y, sh_x, sh_y, wave=t * 2.0)
        draw_leg_ik(hip_x, hip_y, hip_x + 5.8, hip_y + 7.2 - t * 1.4, is_front=True, toe_pitch=0.6)
        draw_arm_ik(sh_x + 0.3, sh_y + 0.3, sh_x + 5.8, sh_y - 2.6 - t * 1.8, is_front=True, carry_binder=has_binder)
        draw_head(hd_x, hd_y, panicked=True)
        return

    # ---- Airborne / Fall (20..26) ----
    if frame <= 26:
        t = (frame - 20) / 6.0
        wave = t * math.pi * 2.0
        hip_x, hip_y = 14.0, 15.8 + math.sin(wave) * 0.6
        sh_x, sh_y = hip_x + 1.8, hip_y - 6.5
        hd_x, hd_y = sh_x + 1.0, sh_y - 3.6
        draw_jacket_hem(hip_x, hip_y, sh_x, sh_y, wave=wave * 1.8, lift=3.8)
        draw_arm_ik(sh_x, sh_y + 0.3, sh_x - 6.0, sh_y - 2.6 + math.sin(wave) * 1.4, is_front=False)
        draw_leg_ik(hip_x, hip_y, hip_x - 6.2 + math.sin(wave) * 1.2, hip_y + 9.2, is_front=False)
        draw_torso(hip_x, hip_y, sh_x, sh_y, wave=wave * 1.8)
        draw_leg_ik(hip_x, hip_y, hip_x + 5.6 - math.sin(wave) * 1.0, hip_y + 9.6, is_front=True)
        draw_arm_ik(sh_x + 0.3, sh_y + 0.3, sh_x + 6.2, sh_y - 3.2 - math.sin(wave) * 1.2, is_front=True, carry_binder=has_binder)
        draw_head(hd_x, hd_y, panicked=True)
        return

    # ---- Stumble / Scramble (27, 29..37) ----
    st = (frame - 27) / 10.0
    lean = math.sin(st * math.pi) * 3.8 + 3.2
    dip = math.sin(st * math.pi) * 3.6
    hip_x, hip_y = 13.0, 17.2 + dip
    sh_x, sh_y = hip_x + lean, hip_y - 6.0
    hd_x, hd_y = sh_x + 1.2, sh_y - 3.4
    draw_jacket_hem(hip_x, hip_y, sh_x, sh_y, wave=st * 7.5, lift=1.8)
    draw_arm_ik(sh_x, sh_y + 0.3, sh_x - 5.2, min(27.5, sh_y + 4.4), is_front=False)
    draw_leg_ik(hip_x, hip_y, hip_x - 5.2 + st * 2.2, 28.4, is_front=False)
    draw_torso(hip_x, hip_y, sh_x, sh_y, wave=st * 7.5)
    draw_leg_ik(hip_x, hip_y, hip_x + 5.8, 28.4, is_front=True)
    draw_arm_ik(sh_x + 0.3, sh_y + 0.4, sh_x + 5.4, min(27.8, sh_y + 5.4), is_front=True, carry_binder=has_binder)
    draw_head(hd_x, hd_y, panicked=True)


def make_player_stage(stage: int) -> Canvas:
    c = Canvas(1140, 30)
    for f in range(38):
        _draw_la_runner_frame(c, f * 30, f, stage)
    return c


# =============================================================================
# 2. OBSTACLES (72x18 = 4x18x18) & OBSTACLES2 (36x18 = 2x18x18)
# =============================================================================

def make_obstacles() -> Canvas:
    c = Canvas(72, 18)

    # Frame 0: Director folding chair (warm wood X-frame + black canvas back & seat)
    ox = 0
    # Crossed X-legs bottom-aligned at y=17
    c.line(ox + 3, 9, ox + 14, 17, LA.WOOD_DK)
    c.line(ox + 4, 9, ox + 15, 17, LA.WOOD)
    c.line(ox + 14, 9, ox + 3, 17, LA.WOOD_DK)
    c.line(ox + 13, 9, ox + 2, 17, LA.WOOD_HI)
    # Dark foot caps at y=17
    c.hline(ox + 2, 17, 3, P.VOID)
    c.hline(ox + 13, 17, 3, P.VOID)
    # Center brass pivot rivet
    c.set(ox + 9, 13, LA.BRASS_HI)
    # Vertical back posts & armrests
    c.rect(ox + 2, 2, 2, 8, LA.WOOD_HI)
    c.rect(ox + 14, 2, 2, 8, LA.WOOD)
    c.hline(ox + 2, 7, 14, LA.WOOD_HI)
    c.hline(ox + 2, 8, 14, LA.WOOD_DK)
    # Black director canvas backrest banner
    c.rect(ox + 3, 2, 12, 4, LA.CANVAS_DK)
    c.rect(ox + 4, 3, 10, 2, LA.CANVAS)
    c.hline(ox + 4, 3, 10, LA.CANVAS_HI)
    # Subtle chalk "DIR" tick dots on backrest
    c.set(ox + 6, 3, P.WHITE)
    c.set(ox + 8, 3, P.WHITE)
    c.set(ox + 10, 3, P.WHITE)
    # Seat canvas sling
    c.rect(ox + 3, 9, 12, 2, LA.CANVAS_DK)
    c.hline(ox + 4, 9, 10, LA.CANVAS_HI)

    # Frame 1: Surfboard stand (wooden rack holding bright turquoise/coral surfboard)
    ox = 18
    # Wooden A-frame stand base (y=17)
    c.rect(ox + 2, 16, 14, 2, P.VOID)
    c.hline(ox + 3, 16, 12, LA.WOOD)
    c.line(ox + 3, 16, ox + 5, 9, LA.WOOD_HI)
    c.line(ox + 14, 16, ox + 12, 9, LA.WOOD_DK)
    c.hline(ox + 4, 11, 10, LA.WOOD_HI)
    c.hline(ox + 4, 12, 10, LA.WOOD_DK)
    # Upright retro turquoise & coral surfboard leaning inside stand
    c.polygon([
        (ox + 9, 1), (ox + 12, 4), (ox + 13, 10),
        (ox + 11, 16), (ox + 7, 16), (ox + 5, 10), (ox + 6, 4),
    ], P.VOID)
    c.polygon([
        (ox + 9, 2), (ox + 11, 4), (ox + 12, 10),
        (ox + 10, 15), (ox + 8, 15), (ox + 6, 10), (ox + 7, 4),
    ], LA.SURF_TEAL)
    c.vline(ox + 7, 4, 8, LA.SURF_TEAL_HI)
    c.vline(ox + 11, 5, 7, LA.SURF_TEAL_DK)
    # Bold vintage coral & cream racing band across board
    c.hline(ox + 6, 7, 6, LA.SURF_CREAM)
    c.hline(ox + 6, 8, 6, LA.SURF_CORAL)
    c.hline(ox + 6, 9, 6, LA.SURF_CREAM)
    c.vline(ox + 9, 2, 13, P.WHITE)  # glossy center stringer highlight
    # Re-stamp front horizontal rack cradle bar
    c.hline(ox + 3, 12, 12, LA.WOOD_HI)
    c.hline(ox + 3, 13, 12, LA.WOOD_DK)

    # Frame 2: Film gear flight case (matte black road case + aluminum rails & corners)
    ox = 36
    # Low rubber caster feet (y=17)
    c.rect(ox + 2, 16, 3, 2, P.VOID)
    c.rect(ox + 13, 16, 3, 2, P.VOID)
    c.set(ox + 3, 16, LA.ALUM_DK)
    c.set(ox + 14, 16, LA.ALUM_DK)
    # Heavy road case box
    c.rect(ox + 1, 5, 16, 11, P.VOID)
    c.rect(ox + 2, 6, 14, 9, LA.CASE_BODY)
    # Brushed aluminum perimeter extrusions & shiny ball corners
    c.stroke_rect(ox + 1, 5, 16, 11, LA.ALUM_DK)
    c.hline(ox + 2, 5, 14, LA.ALUM_HI)
    c.vline(ox + 1, 6, 9, LA.ALUM)
    for cx, cy in ((1, 5), (15, 5), (1, 14), (15, 14)):
        c.rect(ox + cx, cy, 2, 2, LA.ALUM)
        c.set(ox + cx, cy, LA.ALUM_HI)
    # Lid seam + twin butterfly latches
    c.hline(ox + 2, 9, 14, P.VOID)
    c.rect(ox + 4, 8, 2, 3, LA.ALUM_HI)
    c.rect(ox + 12, 8, 2, 3, LA.ALUM_HI)
    # Top carrying grip handle
    c.hline(ox + 7, 3, 4, P.VOID)
    c.hline(ox + 7, 4, 4, LA.ALUM_HI)
    c.set(ox + 6, 4, P.VOID)
    c.set(ox + 11, 4, P.VOID)
    # Subtle yellow "FRAGILE / CAM" studio tape label
    c.rect(ox + 6, 11, 6, 3, LA.BINDER)
    c.hline(ox + 7, 12, 4, LA.CASE_DK)

    # Frame 3: Patio umbrella base (heavy terracotta weighted pedestal + folded striped umbrella)
    ox = 54
    # Weighted round terracotta base bottom-aligned at y=17
    c.rect(ox + 3, 15, 12, 3, P.VOID)
    c.rect(ox + 4, 14, 10, 3, LA.TERRA)
    c.hline(ox + 4, 14, 10, LA.TERRA_HI)
    c.hline(ox + 4, 16, 10, LA.TERRA_DK)
    # Short brass collar clamp
    c.rect(ox + 7, 12, 4, 2, LA.BRASS)
    c.hline(ox + 7, 12, 4, LA.BRASS_HI)
    # Steel shaft rising up (dark outline anchored cleanly into terracotta base)
    c.vline(ox + 7, 6, 8, P.VOID)
    c.vline(ox + 8, 4, 8, LA.ALUM_DK)
    c.vline(ox + 9, 4, 8, LA.ALUM_HI)
    # Tilted café umbrella canopy silhouette (coral & cream stripes)
    c.polygon([
        (ox + 2, 6), (ox + 9, 1), (ox + 16, 6), (ox + 15, 7), (ox + 3, 7),
    ], P.VOID)
    for ax in range(3, 15):
        stripe = ((ax - 3) // 2) % 2 == 0
        col = LA.SURF_CORAL if stripe else LA.SURF_CREAM
        top_y = int(round(2 + abs(ax - 9) * 0.62))
        for yy in range(top_y, 7):
            c.set(ox + ax, yy, col)
    c.hline(ox + 8, 1, 2, LA.BRASS_HI)  # finial knob
    c.hline(ox + 3, 6, 12, LA.SURF_CORAL_DK)  # shadow underside rim
    return c


def make_obstacles2() -> Canvas:
    c = Canvas(36, 18)

    # Frame 0: Red carpet stanchion (twin gleaming brass posts + draped crimson velvet rope)
    ox = 0
    for px in (3, 14):
        # Heavy domed brass base (y=17)
        c.rect(ox + px - 2, 15, 5, 3, P.VOID)
        c.hline(ox + px - 1, 15, 3, LA.BRASS_HI)
        c.hline(ox + px - 1, 16, 3, LA.BRASS)
        c.hline(ox + px - 2, 17, 5, LA.BRASS_DK)
        # Brass stanchion pole
        c.rect(ox + px - 1, 5, 3, 10, P.VOID)
        c.vline(ox + px, 5, 10, LA.BRASS)
        c.set(ox + px, 5, LA.BRASS_HI)
        # Rounded brass ball finial
        c.circle(ox + px + 0.5, 4.0, 1.7, LA.BRASS)
        c.set(ox + px, 3, LA.BRASS_HI)
    # Draped sagging crimson velvet rope catenary between the two posts
    for i in range(11):
        t = i / 10.0
        rx = ox + 4 + i
        ry = int(round(7 + 4.8 * 4.0 * t * (1.0 - t)))
        c.set(rx, ry - 1, LA.VELVET_HI)
        c.set(rx, ry, LA.VELVET)
        c.set(rx, ry + 1, LA.VELVET_DK)
    # Tiny brass clasp rings at both rope ends
    c.set(ox + 4, 7, LA.BRASS_HI)
    c.set(ox + 13, 7, LA.BRASS_HI)

    # Frame 1: Traffic cone stack (two nested orange LA freeway cones with white bands)
    ox = 18
    # Heavy black rubber square base resting at y=17
    c.rect(ox + 2, 15, 14, 3, P.VOID)
    c.hline(ox + 3, 15, 12, P.DARK)
    c.hline(ox + 3, 16, 12, P.SHADOW)
    # Lower nested cone peeking below upper cone
    c.polygon([(ox + 4, 15), (ox + 7, 7), (ox + 11, 7), (ox + 14, 15)], P.VOID)
    c.polygon([(ox + 5, 15), (ox + 7, 8), (ox + 11, 8), (ox + 13, 15)], LA.CONE_DK)
    c.hline(ox + 5, 12, 8, P.LIGHT)  # lower cone white band peeking out
    # Upper crisp bright cone stacked cleanly atop
    c.polygon([(ox + 4, 11), (ox + 8, 1), (ox + 10, 1), (ox + 14, 11)], P.VOID)
    c.polygon([(ox + 5, 11), (ox + 8, 2), (ox + 10, 2), (ox + 13, 11)], LA.CONE)
    c.line(ox + 5, 11, ox + 8, 2, LA.CONE_HI)
    c.line(ox + 13, 11, ox + 10, 2, LA.CONE_DK)
    # Reflective white safety stripe collar
    c.hline(ox + 7, 5, 4, P.WHITE)
    c.hline(ox + 6, 8, 6, P.WHITE)
    c.hline(ox + 6, 9, 6, P.BRIGHT)
    c.hline(ox + 8, 2, 2, LA.CONE_HI)
    return c


# =============================================================================
# 3. FLIGHT PICKUP (36x12 = 3 frames of 12x12)
#    0: Iced cold brew cup
#    1: Mini gold award trophy
#    2: Tiny clapperboard
# =============================================================================

def make_flight_pickup() -> Canvas:
    c = Canvas(36, 12)
    pal = {
        # Cold brew cup
        "K": P.DEEP, "G": LA.STRAW, "W": P.WHITE, "L": LA.ICE,
        "C": LA.BREW_CREAM, "M": LA.BREW_MID, "B": LA.BREW_DK,
        # Gold trophy
        "g": LA.GOLD, "h": LA.GOLD_HI, "d": LA.GOLD_DK, "s": P.VOID, "p": P.MID_DARK,
        # Clapperboard
        "D": P.VOID, "A": P.DARK, "S": P.MID_LIGHT,
    }
    cold_brew = [
        "......G.....",
        "....KWGK....",
        "...KLLLLK...",
        "..KWWWWWWK..",
        "..KLCCCCLK..",
        "...KMCCMK...",
        "...KMBBMK...",
        "...KBBBBK...",
        "...KMBBMK...",
        "....KBBK....",
        "....KKKK....",
        "............",
    ]
    trophy = [
        ".....hh.....",
        "....hghh....",
        "...hgghgh...",
        "...dggggd...",
        "....dggd....",
        "....hggh....",
        ".....gg.....",
        "....dggd....",
        "...dggggd...",
        "...spppps...",
        "..ssssssss..",
        "............",
    ]
    clapper = [
        ".DWDWDWDWD..",
        ".WDWDWDWDW..",
        ".DDDDDDDDDD.",
        ".DAAAAAAAA..",
        ".DWWWSWWWA..",
        ".DAAAAAAAA..",
        ".DWWWWWWWA..",
        ".DAAAAAAAA..",
        ".DWWSWWSSA..",
        ".DAAAAAAAA..",
        ".DDDDDDDDDD.",
        "............",
    ]
    _stamp_map(c, 0, 0, cold_brew, pal)
    _stamp_map(c, 12, 0, trophy, pal)
    _stamp_map(c, 24, 0, clapper, pal)
    return c


# =============================================================================
# 4. FLIGHT GLIDERS (36x22)
#    flight-coat-wing.png:   retro longboard surfboard glider (facing right)
#    flight-paper-plane.png: retro skateboard wing glider (facing right)
# =============================================================================

def make_flight_coat_wing() -> Canvas:
    """Retro Venice Beach longboard surfboard glider (cream, teal, coral stripes)."""
    c = Canvas(36, 22)
    pal = {
        "K": P.VOID,
        "C": LA.SURF_CREAM, "c": LA.SURF_CREAM_SH,
        "T": LA.SURF_TEAL, "t": LA.SURF_TEAL_HI, "b": LA.SURF_TEAL_DK,
        "R": LA.SURF_CORAL, "r": LA.SURF_CORAL_HI, "d": LA.SURF_CORAL_DK,
        "W": P.WHITE, "S": LA.ALUM_DK,
    }
    rows = [
        "....................................",
        "....................................",
        "....................................",
        "....................................",
        "....................................",
        ".............KKKKKK.................",
        ".........KKKKttttttKKKK.............",
        "......KKKtttCCCCCCCCtttKKKK.........",
        "....KKttCCWWCCCCCCCCWWWWCCCttKK.....",
        "..KKttCCRRCCCCCCCCRRRRCCCCtttCCKK...",
        ".KttCCRRTTCCCCCCCCRTTTCCCCCCtttCCK..",
        ".KCCRRRRTTWWCCCCCCWWWWWWCCCCCCWCCK..",
        "..KKbbddTTccCCCCCCccccTTccccbbCKK...",
        "....KKbbddccccccccccbbTTbbbbKK......",
        "......KKKddcccccccccbbbbKKKK........",
        ".........KKKKSSSSSSKKKK.............",
        "...........KSSSSKK..................",
        "..........KSSKK.....................",
        "....................................",
        "....................................",
        "....................................",
        "....................................",
    ]
    _stamp_map(c, 0, 0, rows, pal)
    return c


def make_flight_paper_plane() -> Canvas:
    """Retro cruiser skateboard wing glider (maple deck, sunset graphic, wheels)."""
    c = Canvas(36, 22)
    pal = {
        "K": P.VOID,
        "M": LA.DECK_MAPLE, "H": LA.DECK_HI, "D": LA.DECK_DK,
        "T": LA.SURF_TEAL, "t": LA.SURF_TEAL_HI,
        "R": LA.SURF_CORAL, "r": LA.SURF_CORAL_HI,
        "W": LA.WHEEL, "A": LA.ALUM, "a": LA.ALUM_DK, "P": P.WHITE,
    }
    rows = [
        "....................................",
        "....................................",
        "....................................",
        "....................................",
        "....................................",
        "................KKKKK...............",
        "..............KKttttttKK............",
        "..KK........KKttPPPPPPttKK..........",
        ".KHHKK....KKHHHHHHHHHHHHHHKKK.......",
        ".KHMMMKKKKMMMMMMMMMMMMMMHHHHHKK.....",
        "..KMMRRRRRTTTTTTTTTTTTTRRRRRHHHK....",
        "...KDMMrrrtttttttttttttrrrMMHHHK....",
        "....KDDDDMMMMMMMMMMMMMMMMDDMMKK.....",
        ".....KKKKaaDDDDDDDDDDDDaaKKKK.......",
        "........KWWK..........KWWK..........",
        "........KAAK..........KAAK..........",
        ".........KK............KK...........",
        "....................................",
        "....................................",
        "....................................",
        "....................................",
        "....................................",
    ]
    _stamp_map(c, 0, 0, rows, pal)
    return c


# =============================================================================
# 5. SEAMLESS LOS ANGELES SKYLINES
#    background-trimmed.png (480x48, BG_SKYLINE_BASE = #868696)
#    midground1-trimmed.png & midground2-trimmed.png (480x97, MID_SKYLINE_BASE = #646A7D)
# =============================================================================

def _draw_dtla_cluster(c: Canvas, base_rgba: RGBA, h: int, seed: int) -> None:
    """Cluster of sleek DTLA glass towers (sail spire + cylinder crown + boxy high-rises)."""
    rng = random.Random(seed)
    towers = [
        (292, 16, 20), (306, 18, 28), (322, 15, 23),
        (372, 17, 25), (387, 16, 30), (402, 19, 22), (420, 16, 17),
    ]
    for tx, bw, bh in towers:
        top = h - bh
        col = shade(base_rgba, rng.randint(-6, 6))
        _wrap_rect(c, tx, top, bw, bh, col)
        _wrap_hline(c, tx, top, bw, shade(col, 14))
        _wrap_vline(c, tx, top, bh, shade(col, 8))
        _wrap_vline(c, tx + bw - 1, top, bh, shade(col, -10))

    # Signature cylindrical stepped crown tower (US Bank Tower inspired, x=340)
    col_u = shade(base_rgba, 4)
    _wrap_rect(c, 338, 12, 14, h - 12, col_u)
    _wrap_rect(c, 340, 8, 10, 4, shade(col_u, 8))
    _wrap_rect(c, 342, 6, 6, 2, shade(col_u, 14))
    _wrap_vline(c, 338, 12, h - 12, shade(col_u, 12))
    _wrap_vline(c, 351, 12, h - 12, shade(col_u, -12))

    # Sleek tapered glass sail tower + needle spire (Wilshire Grand inspired, x=356)
    col_w = shade(base_rgba, 6)
    _wrap_rect(c, 355, 14, 15, h - 14, col_w)
    _wrap_poly(c, [(355, 14), (366, 6), (370, 14)], shade(col_w, 10))
    _wrap_line(c, 355, 14, 366, 6, shade(col_w, 22))
    _wrap_vline(c, 366, 1, 6, shade(col_w, 24))
    _wrap_vline(c, 369, 14, h - 14, shade(col_w, -12))

    # Sparse atmospheric glass-tower window glints
    win_hi = with_alpha(P.BRIGHT, 52)
    win_dk = with_alpha(P.DEEP, 40)
    for wy in range(16, h - 9, 4):
        for wx in range(292, 436, 3):
            if c.px[wx % c.width, wy][3] == 0:
                continue
            roll = hash2d(wx, wy, seed) % 14
            if roll == 0:
                c.set(wx % c.width, wy, win_hi)
            elif roll == 1:
                c.set(wx % c.width, wy, win_dk)


def make_background_skyline() -> Canvas:
    """Seamless 480x48 LA skyline: Hollywood Hills + subtle sign ridge + DTLA towers + palms."""
    w, h = 480, 48
    c = Canvas(w, h)

    # Far Santa Monica / Hollywood Hills silhouette wrapping seamlessly (period = 480)
    ridge_col = shade(BG_SKYLINE_BASE, -9)
    for x in range(w):
        ang = (x / w) * math.tau
        hill = (
            math.sin(ang * 2.0 - 0.35) * 6.5
            + math.cos(ang * 3.0 + 0.9) * 3.2
            + math.sin(ang * 5.0 + 1.7) * 1.4
            + math.cos(ang * 1.0 - 1.1) * 4.0
        )
        # Higher sweeping ridge around x=55..205 for Hollywood Hills & sign
        hill_boost = math.exp(-((x - 130.0) / 72.0) ** 2) * 12.0
        top = int(round(max(13, min(39, 32 - hill_boost + hill * 0.6))))
        _wrap_vline(c, x, top, h - top, ridge_col)
        c.set(x, top, shade(ridge_col, 12))

    # Subtle iconic observatory triple-dome silhouette planted firmly on left hill crest (x=58..78)
    obs_col = shade(BG_SKYLINE_BASE, 4)
    _wrap_rect(c, 58, 22, 20, h - 22, obs_col)
    _wrap_hline(c, 58, 22, 20, shade(obs_col, 14))
    _wrap_poly(c, [(63, 22), (65, 17), (71, 17), (73, 22)], shade(obs_col, 10))
    _wrap_poly(c, [(58, 22), (59, 19), (62, 19), (63, 22)], shade(obs_col, 6))
    _wrap_poly(c, [(73, 22), (74, 19), (77, 19), (78, 22)], shade(obs_col, 6))
    _wrap_hline(c, 65, 17, 6, shade(obs_col, 20))
    # Tiny dark observatory arch windows
    for wx in (61, 66, 70, 75):
        c.set(wx, 25, shade(obs_col, -16))
        c.set(wx, 26, shade(obs_col, -16))

    # Re-draw crest slope smoothly in front of observatory lower wall so it sits nestled on the hill
    for x in range(54, 84):
        ang = (x / w) * math.tau
        hill = (
            math.sin(ang * 2.0 - 0.35) * 6.5
            + math.cos(ang * 3.0 + 0.9) * 3.2
            + math.sin(ang * 5.0 + 1.7) * 1.4
            + math.cos(ang * 1.0 - 1.1) * 4.0
        )
        hill_boost = math.exp(-((x - 130.0) / 72.0) ** 2) * 12.0
        top = int(round(max(13, min(39, 32 - hill_boost + hill * 0.6))))
        # Only raise the foothill slightly across observatory lower skirt
        skirt_y = max(top, 27)
        _wrap_vline(c, x, skirt_y, h - skirt_y, ridge_col)
        c.set(x, skirt_y, shade(ridge_col, 10))

    # Subtle abstract Hollywood-Hills sign ridge letters (tiny neutral slate vertical glyphs!)
    sign_col = shade(BG_SKYLINE_BASE, 26)
    sign_sh = shade(BG_SKYLINE_BASE, -16)
    glyph_xs = [110, 114, 118, 122, 126, 130, 134, 138, 142]
    for i, gx in enumerate(glyph_xs):
        gy = int(round(23 + math.sin(i * 0.48) * 1.1))
        # Tiny 2x4 neutral ridge letter silhouette with soft shadow pixel underneath
        _wrap_vline(c, gx, gy, 4, sign_col)
        _wrap_vline(c, gx + 1, gy + (i % 2), 3, shade(sign_col, -4))
        c.set(gx, gy + 4, sign_sh)
        c.set(gx + 1, gy + 4, sign_sh)

    # Secondary closer foothill slope dipping gracefully across full width
    mid_ridge = shade(BG_SKYLINE_BASE, -4)
    for x in range(w):
        ang = (x / w) * math.tau
        ridge2 = (
            math.sin(ang * 2.0 + 1.8) * 3.8
            + math.cos(ang * 4.0 - 0.5) * 1.8
        )
        top = int(round(36 + ridge2))
        _wrap_vline(c, x, top, h - top, mid_ridge)
        c.set(x, top, shade(mid_ridge, 8))

    # DTLA glass skyscrapers rising cleanly at right-center (x=292..436)
    _draw_dtla_cluster(c, BG_SKYLINE_BASE, h, seed=213)

    # Scattered slender California palm crowns punctuating hills & edges
    palm_specs = [
        (20, 40, 21, 2.2, 4.4),
        (30, 41, 25, -1.6, 3.8),
        (230, 42, 20, 2.8, 4.8),
        (246, 42, 24, -2.0, 4.0),
        (264, 41, 18, 1.8, 4.8),
        (450, 42, 20, -2.4, 4.6),
        (464, 41, 25, 1.9, 3.9),
    ]
    p_trunk = shade(BG_SKYLINE_BASE, -12)
    p_crown = shade(BG_SKYLINE_BASE, -10)
    for bx, by, ty, lean, fr in palm_specs:
        _draw_palm(c, bx, by, ty, lean, fr, p_trunk, p_crown, trunk_w=1)

    # Drifting Pacific coastal haze / golden-hour mist bands near ridge base
    haze_hi = with_alpha(shade(BG_SKYLINE_BASE, 18), 155)
    haze_mid = with_alpha(shade(BG_SKYLINE_BASE, 10), 130)
    _wrap_dither_band(c, y_center=39.5, thickness=4.6, col=haze_mid, seed=7, phase=0.2, amp=2.0, freq=2)
    _wrap_dither_band(c, y_center=42.8, thickness=3.5, col=haze_hi, seed=19, phase=1.8, amp=1.6, freq=3)

    _fade_skyline_bottom(c, BG_SKYLINE_BASE, fade_h=8)
    return c


def _draw_soundstage(
    c: Canvas, tx: int, bw: int, wall_top: int, h: int, base: RGBA, seed: int,
) -> None:
    """Classic Hollywood arched barrel-vault studio soundstage hangar."""
    bh = h - wall_top
    hi = shade(base, 14)
    dk = shade(base, -14)
    # Main stucco hangar walls
    _wrap_rect(c, tx, wall_top, bw, bh, base)
    _wrap_vline(c, tx, wall_top, bh, hi)
    _wrap_vline(c, tx + bw - 1, wall_top, bh, dk)

    # Arched barrel-vault roof profile rising gently across width
    arch_h = min(14, max(8, bw // 5))
    for i in range(bw):
        t = (i + 0.5) / bw
        dy = int(round(math.sin(t * math.pi) * arch_h))
        ay = wall_top - dy
        _wrap_vline(c, tx + i, ay, dy + 1, shade(base, 3))
        c.set((tx + i) % c.width, ay, shade(base, 18))
        if i % 6 == 0 and dy >= 3:
            _wrap_vline(c, tx + i, ay + 1, dy - 1, shade(base, -5))

    # Crisp horizontal cornice overhang band
    _wrap_hline(c, tx - 1, wall_top, bw + 2, hi)
    _wrap_hline(c, tx, wall_top + 1, bw, dk)

    # Twin small rooftop HVAC vents & studio stage-number plaque silhouette
    vx = tx + bw // 4
    _wrap_rect(c, vx, wall_top - arch_h + 1, 5, 4, shade(base, -8))
    _wrap_hline(c, vx, wall_top - arch_h + 1, 5, hi)

    # Tall ribbed studio bay door opening + tiny overhead bulb
    door_w = min(14, max(8, bw // 4))
    dx = tx + (bw - door_w) // 2
    door_top = h - 32
    if door_top > wall_top + 8:
        _wrap_rect(c, dx, door_top, door_w, 22, shade(base, -16))
        _wrap_hline(c, dx, door_top, door_w, shade(base, 12))
        for sy in range(door_top + 3, h - 12, 3):
            _wrap_hline(c, dx + 1, sy, door_w - 2, shade(base, -8))

    # Small square stage sign plaque near top center
    if bw >= 34:
        px = tx + bw // 2 - 4
        _wrap_rect(c, px, wall_top + 6, 8, 5, shade(base, -10))
        _wrap_hline(c, px + 1, wall_top + 8, 6, shade(base, 18))

    # Subtle side concrete pilasters
    if seed % 2 == 0 and bw >= 40:
        for bx in (tx + 6, tx + bw - 8):
            _wrap_vline(c, bx, wall_top + 2, bh - 12, shade(base, 9))
            _wrap_vline(c, bx + 1, wall_top + 2, bh - 12, shade(base, -8))


def _draw_sunset_sign(
    c: Canvas, tx: int, bw: int, top: int, h: int, base: RGBA,
    window_alpha: int, seed: int, has_marquee: bool,
) -> None:
    """Low Sunset Strip building crowned by a rooftop billboard/marquee frame."""
    bh = h - top
    hi = shade(base, 14)
    dk = shade(base, -14)
    _wrap_rect(c, tx, top, bw, bh, base)
    _wrap_hline(c, tx, top, bw, hi)
    _wrap_vline(c, tx, top, bh, shade(base, 8))
    _wrap_vline(c, tx + bw - 1, top, bh, dk)

    # Rooftop billboard strut frame & angled panel
    if bw >= 22:
        sw = bw - 6
        sx = tx + 3
        sh = 12 if has_marquee else 15
        sy = top - sh - 5
        # Twin steel strut legs
        _wrap_vline(c, sx + 3, sy + sh, 5, shade(base, -14))
        _wrap_vline(c, sx + sw - 4, sy + sh, 5, shade(base, -14))
        # Subtle cross-brace
        _wrap_line(c, sx + 3, sy + sh, sx + sw - 4, top - 1, shade(base, -10))
        # Billboard / marquee panel in neutral slate with abstract light bars
        _wrap_rect(c, sx, sy, sw, sh, shade(base, -6))
        _wrap_hline(c, sx, sy, sw, shade(base, 22))
        _wrap_hline(c, sx, sy + sh - 1, sw, shade(base, -18))
        _wrap_vline(c, sx, sy, sh, shade(base, 14))
        _wrap_vline(c, sx + sw - 1, sy, sh, shade(base, -14))
        # Abstract unreadable signage horizontal blocks & tiny marquee bulb row
        _wrap_hline(c, sx + 2, sy + 3, max(4, sw - 6), shade(base, 20))
        _wrap_hline(c, sx + 3, sy + 6, max(4, sw - 10), shade(base, 12))
        if has_marquee and sh >= 12:
            for mx in range(sx + 2, sx + sw - 2, 3):
                c.set(mx % c.width, sy + sh - 3, with_alpha(P.BRIGHT, min(140, window_alpha + 24)))
        # Tiny rooftop light arm overhanging top
        _wrap_line(c, sx + 2, sy, sx + 2, sy - 2, shade(base, 18))
        _wrap_line(c, sx + sw - 3, sy, sx + sw - 3, sy - 2, shade(base, 18))

    # Sparse Sunset Strip facade window slits
    win_lit = with_alpha(P.BRIGHT, window_alpha)
    win_dk = with_alpha(P.DEEP, int(window_alpha * 0.85))
    for wy in range(top + 7, h - 18, 9):
        for wx in range(tx + 4, tx + bw - 5, 6):
            roll = hash2d(wx, wy, seed) % 7
            if roll == 0:
                _wrap_rect(c, wx, wy, 3, 4, win_lit)
            elif roll in (1, 2):
                _wrap_rect(c, wx, wy, 3, 4, win_dk)


def _draw_water_tower_prop(c: Canvas, cx: int, base_y: int, base: RGBA) -> None:
    """Subtle silhouette of a classic Hollywood studio lot water tower."""
    col = shade(base, -10)
    hi = shade(base, 10)
    # Crossed trestle legs
    _wrap_line(c, cx - 5, base_y, cx - 3, base_y - 12, col)
    _wrap_line(c, cx + 5, base_y, cx + 3, base_y - 12, col)
    _wrap_line(c, cx - 4, base_y - 5, cx + 4, base_y - 5, col)
    _wrap_line(c, cx - 4, base_y - 9, cx + 4, base_y - 4, shade(col, -4))
    # Cylindrical wooden tank & conical cap
    _wrap_rect(c, cx - 5, base_y - 22, 11, 10, col)
    _wrap_vline(c, cx - 5, base_y - 22, 10, hi)
    _wrap_hline(c, cx - 5, base_y - 19, 11, shade(col, -8))
    _wrap_hline(c, cx - 5, base_y - 15, 11, shade(col, -8))
    _wrap_poly(c, [(cx - 6, base_y - 22), (cx, base_y - 28), (cx + 6, base_y - 22)], shade(col, 4))
    _wrap_line(c, cx - 6, base_y - 22, cx, base_y - 28, hi)


def _make_midground_la(seed: int, window_alpha: int, phase: float) -> Canvas:
    w, h = 480, 97
    c = Canvas(w, h)
    rng = random.Random(seed)

    # Low studio soundstages + Sunset Strip sign buildings tiling seamlessly across 480px
    x = 0
    slots: list[Tuple[int, int, str]] = []
    patterns = ["stage", "strip", "low", "sign", "stage", "low", "strip", "sign"]
    idx = 0
    while x < w:
        kind = patterns[(idx + seed) % len(patterns)]
        if kind == "stage":
            bw = rng.randint(52, 68)
        elif kind == "strip":
            bw = rng.randint(36, 48)
        elif kind == "sign":
            bw = rng.randint(30, 42)
        else:
            bw = rng.randint(24, 34)
        if x + bw > w:
            rem = w - x
            if rem < 22 and slots:
                px, pbw, pk = slots.pop()
                slots.append((px, pbw + rem, pk))
                break
            bw = rem
            kind = "low" if rem < 32 else "strip"
        slots.append((x, bw, kind))
        x += bw
        idx += 1

    # Draw subtle low horizon berm behind buildings so gaps never feel abrupt
    berm_col = shade(MID_SKYLINE_BASE, -6)
    for bx in range(w):
        ang = (bx / w) * math.tau + phase
        top = int(round(68 + math.sin(ang * 2.0) * 3.0))
        _wrap_vline(c, bx, top, h - top, berm_col)

    for i, (tx, bw, kind) in enumerate(slots):
        base = (
            max(0, min(255, MID_SKYLINE_BASE[0] + rng.randint(-6, 7))),
            max(0, min(255, MID_SKYLINE_BASE[1] + rng.randint(-6, 7))),
            max(0, min(255, MID_SKYLINE_BASE[2] + rng.randint(-6, 7))),
            255,
        )
        if kind == "stage":
            wall_top = rng.randint(46, 56)
            _draw_soundstage(c, tx, bw, wall_top, h, base, seed + i * 11)
            if i % 3 == 0:
                _draw_water_tower_prop(c, tx + bw - 10, wall_top, base)
        elif kind in ("strip", "sign"):
            top = rng.randint(48, 60)
            _draw_sunset_sign(
                c, tx, bw, top, h, base, window_alpha, seed + i * 7,
                has_marquee=(kind == "sign"),
            )
        else:
            top = rng.randint(58, 68)
            _wrap_rect(c, tx, top, bw, h - top, base)
            _wrap_hline(c, tx, top, bw, shade(base, 14))
            _wrap_vline(c, tx, top, h - top, shade(base, 8))
            _wrap_vline(c, tx + bw - 1, top, h - top, shade(base, -12))
            for wy in range(top + 6, h - 18, 9):
                for wx in range(tx + 4, tx + bw - 5, 6):
                    if hash2d(wx, wy, seed + i) % 6 == 0:
                        _wrap_rect(c, wx, wy, 3, 4, with_alpha(P.BRIGHT, window_alpha))

    # Tall sinuous California palm silhouettes rising gracefully along the strip
    palm_col = shade(MID_SKYLINE_BASE, -16)
    crown_col = shade(MID_SKYLINE_BASE, -12)
    palm_x = 12 + (seed % 18)
    p_idx = 0
    while palm_x < w:
        top_y = rng.randint(12, 34)
        lean = rng.choice([-7.0, -4.5, 4.5, 7.5])
        fr = rng.uniform(7.0, 10.5)
        _draw_palm(c, palm_x, h - 12, top_y, lean, fr, palm_col, crown_col, trunk_w=2)
        palm_x += rng.randint(46, 78)
        p_idx += 1

    # Soft drifting haze wisp near base for effortless depth separation
    haze_soft = with_alpha(shade(MID_SKYLINE_BASE, 16), 68)
    _wrap_dither_band(c, y_center=h - 14.0, thickness=5.5, col=haze_soft, seed=seed + 5,
                      phase=phase, amp=2.4, freq=2)

    _fade_skyline_bottom(c, MID_SKYLINE_BASE, fade_h=12)
    return c


def make_midground1() -> Canvas:
    return _make_midground_la(seed=310, window_alpha=86, phase=0.4)


def make_midground2() -> Canvas:
    return _make_midground_la(seed=818, window_alpha=102, phase=2.2)


# =============================================================================
# 6. BOMB (40x80 = 1x2 vertical grid of 40x40)
#    Giant falling black & white movie clapperboard!
#    Top frame (0..39):    open hinged clapstick tilted plummeting down
#    Bottom frame (40..79): slammed into rooftop with snapped sticks & dust
# =============================================================================

def _draw_rotated_rect(
    c: Canvas, cx: float, cy: float, angle: float,
    u0: float, v0: float, u1: float, v1: float, col: RGBA,
) -> None:
    ca, sa = math.cos(angle), math.sin(angle)
    corners = [(u0, v0), (u1, v0), (u1, v1), (u0, v1)]
    pts = [(cx + u * ca - v * sa, cy + u * sa + v * ca) for u, v in corners]
    c.polygon(pts, col)


def _draw_striped_bar(
    c: Canvas, cx: float, cy: float, angle: float,
    u0: float, u1: float, v0: float, v1: float, stripes: int = 5,
) -> None:
    """Draw a diagonal black-and-white zebra clapstick bar."""
    _draw_rotated_rect(c, cx, cy, angle, u0 - 0.8, v0 - 0.8, u1 + 0.8, v1 + 0.8, P.VOID)
    step = (u1 - u0) / stripes
    for i in range(stripes):
        su0 = u0 + i * step
        su1 = su0 + step
        col = P.WHITE if i % 2 == 0 else P.DEEP
        # Slight diagonal slant for classic Hollywood clapstick look
        ca, sa = math.cos(angle), math.sin(angle)
        slant = 1.8
        pts = [
            (su0 + slant * 0.4, v0),
            (su1 + slant * 0.4, v0),
            (su1 - slant * 0.4, v1),
            (su0 - slant * 0.4, v1),
        ]
        rot = [(cx + u * ca - v * sa, cy + u * sa + v * ca) for u, v in pts]
        c.polygon(rot, col)


def make_bomb() -> Canvas:
    c = Canvas(40, 80)

    for spent in (False, True):
        oy = 40 if spent else 0
        if not spent:
            cx, cy = 20.0, oy + 23.0
            base_ang = 0.16
            top_stick_ang = -0.36  # wide-open hinged clapstick jaw while falling!
            # Crisp falling motion streaks above
            c.vline(9, oy + 1, 8, with_alpha(P.WHITE, 195))
            c.vline(20, oy + 0, 6, with_alpha(P.WHITE, 185))
            c.vline(30, oy + 2, 7, with_alpha(P.BRIGHT, 165))
        else:
            cx, cy = 20.0, oy + 25.0
            base_ang = -0.20
            top_stick_ang = -0.14  # slammed shut / slightly askew on impact!
            # Impact dust & rubble cloud
            c.dither_circle(14, oy + 35, 9.5, with_alpha(P.DEEP, 195), 0.88)
            c.dither_circle(26, oy + 36, 8.5, with_alpha(P.MID_DARK, 185), 0.84)
            c.dither_circle(20, oy + 32, 6.2, with_alpha(P.LIGHT, 138), 0.72)

        # Lower matte-black slate body with crisp white border
        _draw_rotated_rect(c, cx, cy, base_ang, -13.0, -7.0, 13.0, 11.5, P.VOID)
        _draw_rotated_rect(c, cx, cy, base_ang, -12.0, -6.0, 12.0, 10.5, P.DEEP)
        _draw_rotated_rect(c, cx, cy, base_ang, -11.0, -5.0, 11.0, -4.2, P.MID_LIGHT)
        # Abstract white chalk slate grid lines (PROD / ROLL / SCENE / TAKE)
        _draw_rotated_rect(c, cx, cy, base_ang, -10.0, -2.0, 10.0, -1.1, P.WHITE)
        _draw_rotated_rect(c, cx, cy, base_ang, -10.0, 3.0, 10.0, 3.9, P.WHITE)
        _draw_rotated_rect(c, cx, cy, base_ang, -2.0, -2.0, -1.1, 8.6, P.WHITE)
        _draw_rotated_rect(c, cx, cy, base_ang, 4.0, -2.0, 4.9, 8.6, P.WHITE)
        # Tiny chalk scribble dashes inside cells
        _draw_rotated_rect(c, cx, cy, base_ang, -8.5, 0.2, -4.0, 1.4, P.BRIGHT)
        _draw_rotated_rect(c, cx, cy, base_ang, -0.2, 0.2, 2.8, 1.4, P.BRIGHT)
        _draw_rotated_rect(c, cx, cy, base_ang, 6.0, 0.2, 9.0, 1.4, P.BRIGHT)
        _draw_rotated_rect(c, cx, cy, base_ang, -8.5, 5.4, -3.5, 6.8, P.LIGHT)
        _draw_rotated_rect(c, cx, cy, base_ang, -0.2, 5.4, 2.5, 6.8, LA.BINDER_HI if not spent else P.MID)

        # Fixed lower black/white zebra clapstick bar along top edge of slate
        _draw_striped_bar(c, cx, cy, base_ang, -12.2, 12.2, -9.8, -6.2, stripes=6)

        # Hinged pivot coordinates (left edge corner of clapper)
        ca, sa = math.cos(base_ang), math.sin(base_ang)
        hx = cx + (-11.0) * ca - (-9.8) * sa
        hy = cy + (-11.0) * sa + (-9.8) * ca

        # Upper hinged black/white zebra clapstick arm pivoting from (hx, hy)
        _draw_striped_bar(c, hx, hy, top_stick_ang, -0.5, 24.5, -4.2, -0.4, stripes=6)

        # Gleaming metal hinge bracket & bolts on left pivot
        c.circle(hx, hy, 2.6, P.VOID)
        c.circle(hx, hy, 1.6, LA.ALUM_HI)
        c.set(int(round(hx)), int(round(hy)), P.DEEP)

        if spent:
            # Cracked white chalk sparks & splintered wood chips on slam
            c.set(7, oy + 26, P.WHITE)
            c.set(33, oy + 27, P.WHITE)
            c.set(11, oy + 21, P.EMBER)
            c.set(30, oy + 22, P.WARN)
            c.line(29, oy + 30, 35, oy + 34, P.WHITE)
            c.line(8, oy + 31, 4, oy + 35, P.BRIGHT)

    return c


# =============================================================================
# 7. MOTHERSHIP (240x40 RGBA)
#    Distant vintage biplane towing a waving sky banner silhouette!
# =============================================================================

def make_mothership() -> Canvas:
    c = Canvas(240, 40)

    # --- Trailing sky banner (left/center: x=12..156) ---
    bx0, bx1 = 12, 156
    for x in range(bx0, bx1 + 1):
        t = (x - bx0) / (bx1 - bx0)
        wave = math.sin(t * math.pi * 3.5) * 1.9
        slope = math.cos(t * math.pi * 3.5)
        # Tapered swallowtail notch at far left end (x=12..20)
        if x < bx0 + 8:
            notch = int(round((bx0 + 8 - x) * 0.7))
        else:
            notch = 0
        y_top = int(round(12 + wave))
        y_bot = int(round(27 + wave))
        # Continuous smooth fabric fold shading (brighter on windward slopes)
        fold_col = lerp_color(LA.BANNER_SH, LA.BANNER, (slope + 1.0) * 0.5)
        for y in range(y_top, y_bot + 1):
            if notch > 0 and abs(y - (y_top + y_bot) * 0.5) < notch:
                continue
            if y == y_top:
                col = shade(fold_col, 18)
            elif y == y_bot:
                col = LA.BANNER_DK
            else:
                col = fold_col
            c.set(x, y, col)

    # Subtle unreadable dark banner lettering bars fluttering along the cloth
    bar_specs = [
        (30, 12), (46, 8), (58, 14), (78, 10), (94, 14), (114, 9), (128, 16),
    ]
    for sx, slen in bar_specs:
        for i in range(slen):
            xx = sx + i
            t = (xx - bx0) / (bx1 - bx0)
            wave = math.sin(t * math.pi * 3.5) * 1.9
            ym = int(round(19.5 + wave))
            c.set(xx, ym - 1, LA.BANNER_DK)
            c.set(xx, ym, LA.BANNER_DK)
            if i % 3 != 1:
                c.set(xx, ym - 2, LA.BANNER_DK)
                c.set(xx, ym + 1, LA.BANNER_DK)

    # Leading-edge vertical wooden bridle pole on banner front
    c.vline(bx1 + 1, 11, 17, LA.PLANE_DARK)
    # Tow cable V-bridle connecting banner to biplane tail
    c.line(bx1 + 1, 12, 170, 19, LA.PLANE_MID)
    c.line(bx1 + 1, 27, 170, 19, LA.PLANE_MID)
    c.line(170, 19, 190, 19, LA.PLANE_DARK)

    # --- Classic Vintage Biplane Silhouette (right: x=186..234, flying right) ---
    # Rear tail fin & rudder
    c.polygon([(188, 19), (191, 10), (197, 10), (198, 19)], LA.PLANE_DARK)
    c.line(191, 10, 197, 10, LA.PLANE_HI)
    c.hline(186, 19, 12, LA.PLANE_MID)

    # Sleek tapered fuselage body
    c.polygon([
        (190, 19), (206, 15), (225, 16), (229, 19), (229, 24), (206, 25), (190, 21),
    ], LA.PLANE_DARK)
    c.hline(204, 16, 21, LA.PLANE_HI)
    c.hline(198, 20, 28, LA.PLANE_MID)

    # Open cockpit windscreen bump & tiny pilot silhouette head
    c.circle(211.0, 14.5, 2.0, LA.PLANE_DARK)
    c.set(213, 14, P.BRIGHT)

    # Double stacked biplane wings + vertical struts!
    # Upper wing
    c.rect(203, 9, 24, 3, LA.PLANE_DARK)
    c.hline(203, 9, 24, LA.PLANE_HI)
    # Lower wing
    c.rect(206, 23, 20, 3, LA.PLANE_DARK)
    c.hline(206, 23, 20, LA.PLANE_MID)
    # Wing struts connecting upper & lower wing
    for sx in (208, 221):
        c.vline(sx, 12, 11, LA.PLANE_MID)
    # Delicate diagonal cross-wire glint
    c.line(208, 12, 221, 23, with_alpha(LA.PLANE_HI, 140))

    # Fixed vintage landing gear & wheel
    c.line(217, 25, 219, 32, LA.PLANE_DARK)
    c.line(223, 25, 220, 32, LA.PLANE_DARK)
    c.circle(219.5, 32.5, 2.4, P.VOID)
    c.set(219, 32, LA.PLANE_HI)

    # Nose cowling, spinning propeller blur & faint airflow dashes
    c.rect(227, 16, 3, 8, LA.PLANE_MID)
    c.vline(230, 8, 24, with_alpha(P.WHITE, 165))
    c.vline(231, 11, 18, with_alpha(P.BRIGHT, 120))
    c.set(230, 20, P.WHITE)
    for lx, ly, ln in ((4, 15, 5), (6, 24, 4), (233, 19, 4)):
        c.hline(lx, ly, ln, with_alpha(P.WHITE, 95))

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
        default=Path("Assets/images/city/losangeles"),
        help="Output directory for Los Angeles city PNG assets",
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
