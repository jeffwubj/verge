#!/usr/bin/env python3
"""Generate cohesive 1024x1024 RGB (no alpha) App Store & Game Center marketing artworks.

By default preserves an existing AI-generated daily leaderboard PNG if present (pass --regen-daily to overwrite).
Outputs under release/<version>/:
  - app-icon/AppIcon-1024.png
  - iap/city-pack-promo-1024x1024.png
  - game-center/leaderboard-endless-1024x1024.png
  - game-center/leaderboard-daily-1024x1024.png
"""
from __future__ import annotations

import math
import random
import sys
from collections import deque
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
ARGS = [a for a in sys.argv[1:] if not a.startswith("--")]
REGEN_DAILY = "--regen-daily" in sys.argv[1:]
VERSION = ARGS[0] if ARGS else "0.0.4"
OUT = ROOT / "release" / VERSION
ICON_PATH = ROOT / "Sources/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png"
PLAYER_SHEET = ROOT / "Assets/images/player.png"

SIZE = 1024


def lerp(a: float, b: float, t: float) -> float:
    return a + (b - a) * t


def lerp_rgb(c1: tuple[int, int, int], c2: tuple[int, int, int], t: float) -> tuple[int, int, int]:
    t = max(0.0, min(1.0, t))
    return (int(lerp(c1[0], c2[0], t)), int(lerp(c1[1], c2[1], t)), int(lerp(c1[2], c2[2], t)))


def make_gradient(stops: list[tuple[float, tuple[int, int, int]]]) -> Image.Image:
    img = Image.new("RGB", (SIZE, SIZE))
    px = img.load()
    for y in range(SIZE):
        t = y / (SIZE - 1)
        c = stops[-1][1]
        for i in range(len(stops) - 1):
            p0, c0 = stops[i]
            p1, c1 = stops[i + 1]
            if p0 <= t <= p1:
                c = lerp_rgb(c0, c1, (t - p0) / max(1e-6, p1 - p0))
                break
        for x in range(SIZE):
            px[x, y] = c
    return img


def add_radial_glow(base: Image.Image, center: tuple[int, int], radius: int, color: tuple[int, int, int], alpha: float) -> Image.Image:
    glow = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    d = ImageDraw.Draw(glow)
    steps = 36
    for i in range(steps, 0, -1):
        r = int(radius * i / steps)
        a = int(255 * alpha * ((1 - i / steps) ** 1.8) * 0.22)
        d.ellipse([center[0] - r, center[1] - r, center[0] + r, center[1] + r], fill=(*color, a))
    return Image.alpha_composite(base.convert("RGBA"), glow).convert("RGB")


def add_stars(base: Image.Image, count: int, max_y: int, seed: int = 42) -> Image.Image:
    rng = random.Random(seed)
    overlay = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    d = ImageDraw.Draw(overlay)
    for _ in range(count):
        x = rng.randint(28, SIZE - 28)
        y = rng.randint(28, max_y)
        r = rng.choice([1, 2, 2, 3])
        a = rng.randint(75, 195)
        d.ellipse([x - r, y - r, x + r, y + r], fill=(255, 245, 215, a))
    return Image.alpha_composite(base.convert("RGBA"), overlay).convert("RGB")


def save_rgb_png(img: Image.Image, path: Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    rgb = img.convert("RGB")
    rgb.save(path, format="PNG", dpi=(72, 72), optimize=True)
    print(f"wrote {path} ({rgb.size[0]}x{rgb.size[1]}, mode={rgb.mode})")


def generate_app_icon_copy() -> None:
    icon = Image.open(ICON_PATH).convert("RGB")
    if icon.size != (SIZE, SIZE):
        icon = icon.resize((SIZE, SIZE), Image.Resampling.LANCZOS)
    save_rgb_png(icon, OUT / "app-icon/AppIcon-1024.png")


def draw_world_landmarks(d: ImageDraw.ImageDraw, base_y: int, fill: tuple[int, int, int, int], lit: tuple[int, int, int, int]) -> None:
    """Draw a cohesive flat-vector montage of the 8 paid cities' iconic silhouettes."""
    # 1. Los Angeles (palm trees + Hollywood hills on far left)
    d.pieslice([-80, base_y - 125, 220, base_y + 125], 180, 360, fill=fill)
    for tx, th, lean in [(38, 130, -14), (82, 108, 18)]:
        top_x, top_y = tx + lean, base_y - th
        d.line([(tx, base_y), (tx + lean // 2, base_y - th // 2), (top_x, top_y)], fill=fill, width=9)
        for ang in [-2.6, -1.9, -1.2, -0.5, 0.2]:
            ex = top_x + math.cos(ang) * 44
            ey = top_y + math.sin(ang) * 26 + 10
            d.polygon([(top_x, top_y), ((top_x + ex) / 2, top_y - 14), (ex, ey)], fill=fill)

    # 2. San Francisco (Golden Gate Bridge tower + suspension cable)
    gg_x = 185
    for dx in (-26, 26):
        d.rectangle([gg_x + dx - 7, base_y - 220, gg_x + dx + 7, base_y], fill=fill)
    for by in (base_y - 195, base_y - 145, base_y - 95):
        d.rectangle([gg_x - 32, by, gg_x + 32, by + 11], fill=fill)
    # Cables
    d.arc([gg_x - 165, base_y - 215, gg_x - 22, base_y - 30], 0, 95, fill=fill, width=6)
    d.arc([gg_x + 22, base_y - 215, gg_x + 170, base_y - 30], 85, 180, fill=fill, width=6)
    d.rectangle([gg_x - 120, base_y - 68, gg_x + 120, base_y - 56], fill=fill)

    # 3. London (Big Ben clock tower)
    bb_x = 345
    d.rectangle([bb_x - 28, base_y - 245, bb_x + 28, base_y], fill=fill)
    d.rectangle([bb_x - 33, base_y - 260, bb_x + 33, base_y - 242], fill=fill)
    d.polygon([(bb_x - 28, base_y - 260), (bb_x, base_y - 340), (bb_x + 28, base_y - 260)], fill=fill)
    d.ellipse([bb_x - 16, base_y - 232, bb_x + 16, base_y - 200], fill=lit)
    d.line([(bb_x, base_y - 216), (bb_x, base_y - 228)], fill=fill, width=3)
    d.line([(bb_x, base_y - 216), (bb_x + 9, base_y - 216)], fill=fill, width=3)

    # 4. Barcelona (Sagrada-inspired organic twin spires)
    bc_x = 468
    d.rectangle([bc_x - 44, base_y - 115, bc_x + 44, base_y], fill=fill)
    for sx, sh, sw in [(-32, 200, 11), (-11, 255, 13), (11, 255, 13), (32, 200, 11)]:
        d.polygon([(bc_x + sx - sw, base_y - 115), (bc_x + sx, base_y - sh), (bc_x + sx + sw, base_y - 115)], fill=fill)
        d.ellipse([bc_x + sx - 5, base_y - sh - 6, bc_x + sx + 5, base_y - sh + 4], fill=lit)

    # 5. Beijing (classic tiered roof hall)
    bj_x = 595
    d.rectangle([bj_x - 52, base_y - 82, bj_x + 52, base_y], fill=fill)
    # Tier 1
    d.polygon([(bj_x - 68, base_y - 78), (bj_x - 44, base_y - 118), (bj_x + 44, base_y - 118), (bj_x + 68, base_y - 78)], fill=fill)
    # Tier 2
    d.rectangle([bj_x - 36, base_y - 144, bj_x + 36, base_y - 118], fill=fill)
    d.polygon([(bj_x - 54, base_y - 138), (bj_x - 28, base_y - 174), (bj_x + 28, base_y - 174), (bj_x + 54, base_y - 138)], fill=fill)
    d.rectangle([bj_x - 5, base_y - 196, bj_x + 5, base_y - 172], fill=lit)

    # 6. Shanghai (Oriental Pearl Tower)
    sh_x = 716
    d.polygon([(sh_x - 34, base_y), (sh_x - 8, base_y - 125), (sh_x + 8, base_y - 125), (sh_x + 34, base_y)], fill=fill)
    d.rectangle([sh_x - 9, base_y - 315, sh_x + 9, base_y], fill=fill)
    d.ellipse([sh_x - 36, base_y - 178, sh_x + 36, base_y - 106], fill=fill)
    d.ellipse([sh_x - 24, base_y - 266, sh_x + 24, base_y - 218], fill=fill)
    d.ellipse([sh_x - 10, base_y - 308, sh_x + 10, base_y - 288], fill=lit)
    d.line([(sh_x, base_y - 308), (sh_x, base_y - 368)], fill=fill, width=6)

    # 7. Tokyo (Tokyo Tower)
    tk_x = 838
    d.polygon([(tk_x - 62, base_y), (tk_x - 18, base_y - 215), (tk_x + 18, base_y - 215), (tk_x + 62, base_y)], fill=fill)
    d.polygon([(tk_x - 18, base_y - 215), (tk_x, base_y - 352), (tk_x + 18, base_y - 215)], fill=fill)
    d.rectangle([tk_x - 36, base_y - 128, tk_x + 36, base_y - 108], fill=lit)
    d.rectangle([tk_x - 20, base_y - 224, tk_x + 20, base_y - 208], fill=lit)
    d.polygon([(tk_x - 22, base_y), (tk_x, base_y - 44), (tk_x + 22, base_y)], fill=(42, 26, 56, 255))

    # 8. Bangkok (Wat Arun-inspired spire on far right)
    bk_x = 955
    d.polygon([(bk_x - 42, base_y), (bk_x - 26, base_y - 95), (bk_x + 26, base_y - 95), (bk_x + 42, base_y)], fill=fill)
    d.polygon([(bk_x - 22, base_y - 95), (bk_x - 10, base_y - 175), (bk_x + 10, base_y - 175), (bk_x + 22, base_y - 95)], fill=fill)
    d.polygon([(bk_x - 10, base_y - 175), (bk_x, base_y - 255), (bk_x + 10, base_y - 175)], fill=fill)
    d.line([(bk_x, base_y - 255), (bk_x, base_y - 285)], fill=lit, width=5)


def draw_pixel_runner_large(scale: int = 16) -> Image.Image:
    """Scale a crisp running pose directly from Assets/images/player.png."""
    sheet = Image.open(PLAYER_SHEET).convert("RGBA")
    # Frame 0 (dynamic stride pose with briefcase clearly visible!) from the 30x30 sprite sheet.
    fh = sheet.height
    frame = sheet.crop((0, 0, fh, fh))
    bbox = frame.getbbox()
    if bbox:
        frame = frame.crop(bbox)
    return frame.resize((frame.width * scale, frame.height * scale), Image.Resampling.NEAREST)


def extract_clean_runner_from_icon() -> Image.Image:
    """Cleanly extract the runner using corner-seeded flood-fill + color-matched sun cleanup."""
    src = Image.open(ICON_PATH).convert("RGB")
    w, h = src.size
    px = src.load()
    # Build sky-colored mask from edges + inner sun disc sample.
    visited = [[False] * w for _ in range(h)]
    bg_mask = [[False] * w for _ in range(h)]

    def is_close(c1, c2, tol):
        return (abs(c1[0] - c2[0]) + abs(c1[1] - c2[1]) + abs(c1[2] - c2[2])) <= tol

    # 1) Flood-fill from top border & side borders to catch all sky gradient pixels smoothly.
    q = deque()
    for x in range(w):
        q.append((x, 0))
        visited[0][x] = True
    for y in range(845):
        for x in (0, w - 1):
            if not visited[y][x]:
                q.append((x, y))
                visited[y][x] = True

    while q:
        x, y = q.popleft()
        bg_mask[y][x] = True
        cur = px[x, y]
        for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
            if 0 <= nx < w and 0 <= ny < 845 and not visited[ny][nx]:
                # Keep tolerance tight enough to never bleed into khaki coat or skin!
                if is_close(cur, px[nx, ny], 24):
                    visited[ny][nx] = True
                    q.append((nx, ny))

    # 2) Also flood-fill inside the sun disc from a known empty sun pixel.
    sun_seeds = [(512, 185), (300, 320), (430, 200), (650, 220), (250, 500), (770, 550), (480, 620), (350, 680), (590, 680)]
    for sx, sy in sun_seeds:
        c = px[sx, sy]
        if c[0] > 235 and c[1] > 210 and c[2] > 110 and not visited[sy][sx]:
            q.append((sx, sy))
            visited[sy][sx] = True
            while q:
                x, y = q.popleft()
                bg_mask[y][x] = True
                cur = px[x, y]
                for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
                    if 0 <= nx < w and 0 <= ny < 845 and not visited[ny][nx]:
                        nc = px[nx, ny]
                        if nc[0] > 226 and nc[1] > 196 and nc[2] > 102 and is_close(cur, nc, 26):
                            visited[ny][nx] = True
                            q.append((nx, ny))

    # Remove horizontal floor bar below y=835.
    out = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    opx = out.load()
    for y in range(130, 836):
        for x in range(100, 870):
            if not bg_mask[y][x]:
                r, g, b = px[x, y]
                # Skip faint horizontal white motion streaks left of the runner.
                if x < 440 and y < 385 and r > 238 and g > 222 and b > 175:
                    continue
                opx[x, y] = (r, g, b, 255)

    # Anti-alias 1px rim cleanup via alpha erosion+soften.
    a = out.getchannel("A")
    a = a.filter(ImageFilter.MinFilter(3))
    out.putalpha(a)
    bbox = a.getbbox()
    if bbox:
        out = out.crop(bbox)
    return out


def generate_city_pack_promo() -> None:
    """1024x1024 Promoted IAP artwork — crisp 8-city vector landmark montage, zero text, clean bottom-left."""
    bg = make_gradient([
        (0.00, (42, 22, 68)),
        (0.30, (104, 44, 88)),
        (0.58, (214, 102, 72)),
        (0.76, (248, 178, 86)),
        (1.00, (34, 24, 52)),
    ])
    bg = add_stars(bg, 56, 360, seed=101)
    bg = add_radial_glow(bg, (540, 465), 480, (255, 222, 126), 0.96)

    canvas = bg.convert("RGBA")
    d = ImageDraw.Draw(canvas)

    # Big golden sun disc with delicate concentric rings (zero hard box edges!).
    cx, cy, r = 540, 470, 315
    d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=(252, 226, 134, 255))
    d.ellipse([cx - r - 30, cy - r - 30, cx + r + 30, cy + r + 30], outline=(255, 224, 134, 100), width=4)
    d.ellipse([cx - r - 66, cy - r - 66, cx + r + 66, cy + r + 66], outline=(255, 198, 118, 52), width=3)

    # Subtle glowing sun rays behind the city montage.
    rays = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    rd = ImageDraw.Draw(rays)
    for i in range(14):
        ang = -math.pi + (i / 13) * math.pi
        sp = 0.06
        rd.polygon([
            (cx, cy),
            (cx + math.cos(ang - sp) * 620, cy + math.sin(ang - sp) * 620),
            (cx + math.cos(ang + sp) * 620, cy + math.sin(ang + sp) * 620),
        ], fill=(255, 244, 194, 30))
    canvas.alpha_composite(rays)

    # Soft far city horizon hills/blocks behind the 8 iconic landmarks.
    far_blocks = [
        (0, 620, 120, 775), (90, 560, 210, 775), (260, 595, 360, 775),
        (415, 580, 525, 775), (560, 575, 675, 775), (760, 585, 890, 775), (900, 610, 1024, 775),
    ]
    for box in far_blocks:
        d.rectangle(box, fill=(104, 52, 86, 175))

    # Crisp 8-city iconic landmark silhouette montage (LA, SF, LDN, BCN, BJ, SH, TYO, BKK)!
    draw_world_landmarks(d, base_y=772, fill=(46, 26, 62, 255), lit=(255, 224, 124, 240))

    # Luminous golden rooftop ledge + clean dark twilight floor (keeps bottom-left clear for App Store icon overlay).
    d.rectangle([0, 766, SIZE, 778], fill=(255, 218, 122, 255))
    d.rectangle([0, 778, SIZE, 808], fill=(64, 42, 84, 255))
    d.rectangle([0, 808, SIZE, SIZE], fill=(28, 20, 44, 255))

    # 8 glowing colored city dots floating gracefully along an arc over the landmarks.
    arc_colors = [0xFF7849, 0x6BB6D9, 0x5B7B9A, 0x2FD3B2, 0xC83E37, 0x00D4FF, 0xFF5C8A, 0xFF4757]
    for idx, hex_c in enumerate(arc_colors):
        t = idx / 7.0
        px_x = int(lerp(130, 910, t))
        px_y = int(430 - math.sin(t * math.pi) * 210)
        col = ((hex_c >> 16) & 255, (hex_c >> 8) & 255, hex_c & 255)
        d.ellipse([px_x - 22, px_y - 22, px_x + 22, px_y + 22], fill=(*col, 72))
        d.ellipse([px_x - 10, px_y - 10, px_x + 10, px_y + 10], fill=(*col, 255), outline=(255, 255, 255, 240), width=3)

    # Crisp pixel-art salaryman hero soaring over the golden arc — zero cutout halo, 100% authentic game art!
    runner = draw_pixel_runner_large(scale=12)
    rx = 512 - runner.width // 2
    ry = 240
    # Warm rim glow behind runner
    glow = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    gd.ellipse([rx - 30, ry - 10, rx + runner.width + 30, ry + runner.height + 10], fill=(255, 242, 180, 95))
    glow = glow.filter(ImageFilter.GaussianBlur(28))
    canvas.alpha_composite(glow)
    # Crisp speed trail behind pixel runner
    for ox, oy, w_px, h_px, a in [(-180, 120, 140, 12, 200), (-150, 175, 115, 10, 175), (-210, 230, 160, 10, 150)]:
        d.rounded_rectangle([rx + ox, ry + oy, rx + ox + w_px, ry + oy + h_px], radius=5, fill=(255, 246, 206, a))
    canvas.alpha_composite(runner, (rx, ry))

    # Subtle fluttering white office papers in upper corners.
    for px_x, px_y, pw, ph, ang in [(145, 205, 42, 28, -22), (835, 195, 38, 25, 26), (255, 125, 32, 22, 14)]:
        p = Image.new("RGBA", (pw + 12, ph + 12), (0, 0, 0, 0))
        pd = ImageDraw.Draw(p)
        pd.rounded_rectangle([6, 6, 6 + pw, 6 + ph], radius=3, fill=(255, 250, 236, 235), outline=(66, 38, 72, 190), width=2)
        pr = p.rotate(ang, resample=Image.Resampling.BICUBIC, expand=True)
        canvas.alpha_composite(pr, (px_x, px_y))

    save_rgb_png(canvas, OUT / "iap/city-pack-promo-1024x1024.png")


def generate_endless_leaderboard_art() -> None:
    """1024x1024 Game Center Endless Distance Leaderboard artwork — NO text, bold iconic golden trophy."""
    bg = make_gradient([
        (0.00, (24, 18, 56)),
        (0.35, (78, 36, 86)),
        (0.68, (206, 94, 68)),
        (0.86, (248, 178, 84)),
        (1.00, (28, 20, 46)),
    ])
    bg = add_stars(bg, 65, 430, seed=202)
    bg = add_radial_glow(bg, (512, 470), 500, (255, 214, 102), 0.96)

    canvas = bg.convert("RGBA")
    d = ImageDraw.Draw(canvas)

    cx, cy = 512, 465
    d.ellipse([cx - 320, cy - 320, cx + 320, cy + 320], fill=(252, 224, 128, 255))
    d.ellipse([cx - 375, cy - 375, cx + 375, cy + 375], outline=(255, 220, 120, 92), width=5)
    d.ellipse([cx - 425, cy - 425, cx + 425, cy + 425], outline=(255, 190, 110, 52), width=3)

    # Soft radiant sunbeams.
    rays = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    rd = ImageDraw.Draw(rays)
    for i in range(16):
        ang = (i / 16) * math.pi * 2
        spread = 0.09
        r_in, r_out = 210, 620
        pts = [
            (cx + math.cos(ang - spread) * r_in, cy + math.sin(ang - spread) * r_in),
            (cx + math.cos(ang - spread * 0.45) * r_out, cy + math.sin(ang - spread * 0.45) * r_out),
            (cx + math.cos(ang + spread * 0.45) * r_out, cy + math.sin(ang + spread * 0.45) * r_out),
            (cx + math.cos(ang + spread) * r_in, cy + math.sin(ang + spread) * r_in),
        ]
        rd.polygon(pts, fill=(255, 240, 180, 28))
    canvas.alpha_composite(rays)

    # Crisp rooftop skyline behind horizon.
    for x0, y0, x1 in [
        (0, 650, 95), (95, 595, 185), (185, 635, 290), (290, 580, 370),
        (654, 585, 745), (745, 630, 845), (845, 600, 940), (940, 645, 1024),
    ]:
        d.rectangle([x0, y0, x1, 745], fill=(64, 34, 70, 245))

    # Full-bleed dark rooftop runway below horizon.
    d.rectangle([0, 745, SIZE, SIZE], fill=(32, 22, 52, 255))
    # Sweeping endless golden perspective speed track.
    d.polygon([(462, 745), (562, 745), (760, 1024), (264, 1024)], fill=(250, 206, 102, 215))
    d.polygon([(476, 745), (548, 745), (710, 1024), (314, 1024)], fill=(255, 236, 162, 230))
    for t in [0.06, 0.16, 0.30, 0.48, 0.70, 0.94]:
        y = int(lerp(752, 1005, t ** 1.45))
        hw = int(lerp(20, 130, t ** 1.25))
        h = int(lerp(4, 14, t))
        d.rounded_rectangle([512 - hw, y, 512 + hw, y + h], radius=h // 2, fill=(214, 142, 34, 165))
    d.rectangle([0, 740, SIZE, 750], fill=(255, 226, 132, 255))

    # Bold iconic golden Trophy emblem (zero overlapping stroke artifacts!).
    gold_main = (255, 208, 72, 255)
    gold_bright = (255, 244, 182, 255)
    gold_shade = (214, 142, 28, 255)
    outline = (58, 30, 52, 255)

    # Smooth closed trophy handles tucked cleanly behind cup body.
    d.ellipse([255, 275, 425, 445], fill=gold_main, outline=outline, width=10)
    d.ellipse([288, 308, 392, 412], fill=(252, 224, 128, 255), outline=outline, width=8)
    d.ellipse([599, 275, 769, 445], fill=gold_main, outline=outline, width=10)
    d.ellipse([632, 308, 736, 412], fill=(252, 224, 128, 255), outline=outline, width=8)

    # Cup body.
    cup = [(338, 232), (686, 232), (656, 445), (596, 540), (428, 540), (368, 445)]
    d.polygon(cup, fill=gold_main, outline=outline, width=10)
    d.polygon([(366, 250), (465, 250), (446, 505), (412, 472)], fill=gold_bright)
    d.polygon([(580, 250), (668, 250), (636, 442), (582, 520)], fill=gold_shade)
    d.rounded_rectangle([318, 212, 706, 252], radius=18, fill=gold_bright, outline=outline, width=9)

    # Stem & stepped pedestal.
    d.rounded_rectangle([476, 534, 548, 636], radius=10, fill=gold_shade, outline=outline, width=9)
    d.rounded_rectangle([396, 626, 628, 672], radius=14, fill=gold_main, outline=outline, width=9)
    d.rounded_rectangle([356, 666, 668, 720], radius=16, fill=gold_shade, outline=outline, width=9)

    # Crisp 5-point star crest on cup.
    star_cx, star_cy = 512, 378
    star_pts = []
    for i in range(10):
        ang = -math.pi / 2 + i * (math.pi / 5)
        rad = 68 if i % 2 == 0 else 28
        star_pts.append((star_cx + math.cos(ang) * rad, star_cy + math.sin(ang) * rad))
    d.polygon(star_pts, fill=(255, 252, 232, 255), outline=outline, width=7)

    # Smooth continuous infinity symbol (∞) on pedestal base.
    inf_pts = []
    for i in range(80):
        t = (i / 80) * math.pi * 2
        denom = 1 + math.sin(t) ** 2
        ix = 512 + (46 * math.cos(t)) / denom
        iy = 693 + (22 * math.sin(t) * math.cos(t)) / denom
        inf_pts.append((ix, iy))
    inf_pts.append(inf_pts[0])
    d.line(inf_pts, fill=(255, 246, 196, 245), width=6, joint="curve")

    save_rgb_png(canvas, OUT / "game-center/leaderboard-endless-1024x1024.png")


if __name__ == "__main__":
    generate_app_icon_copy()
    generate_city_pack_promo()
    generate_endless_leaderboard_art()
    daily_path = OUT / "game-center/leaderboard-daily-1024x1024.png"
    if REGEN_DAILY or not daily_path.exists():
        print("note: daily leaderboard art missing; please provide or regenerate with image-generator")
    else:
        print(f"kept existing {daily_path}")
