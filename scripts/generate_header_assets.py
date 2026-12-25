#!/usr/bin/env python3
"""Generate Apple Universal Header & Search Results creative assets (5244x2950 RGB PNG, no alpha)
for all 6 shipped languages under release/0.0.4/creative-assets/.

Safe-zone rules (single 16:9 universal asset fills both Header 21:9 and Search Results 3:2):
  - 21:9 Header crop retains roughly y = 350..2600
  - 3:2 Search Results crop retains roughly x = 410..4834
All text, icon, and primary cards stay cleanly within x = 520..4724, y = 520..2430.
"""
from __future__ import annotations

import sys
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parent.parent
VERSION = sys.argv[1] if len(sys.argv) > 1 else "0.0.4"
REL = ROOT / "release" / VERSION
OUT = REL / "creative-assets"

W, H = 5244, 2950

FONT_PATHS = {
    "en": ["/System/Library/Fonts/Supplemental/Arial Rounded Bold.ttf", "/System/Library/Fonts/HelveticaNeue.ttc"],
    "fr": ["/System/Library/Fonts/Supplemental/Arial Rounded Bold.ttf", "/System/Library/Fonts/HelveticaNeue.ttc"],
    "es": ["/System/Library/Fonts/Supplemental/Arial Rounded Bold.ttf", "/System/Library/Fonts/HelveticaNeue.ttc"],
    "zh-Hans": ["/System/Library/Fonts/STHeiti Medium.ttc", "/System/Library/Fonts/Hiragino Sans GB.ttc"],
    "ja": ["/System/Library/Fonts/Hiragino Sans GB.ttc", "/System/Library/Fonts/STHeiti Medium.ttc"],
    "ko": ["/System/Library/Fonts/AppleSDGothicNeo.ttc", "/System/Library/Fonts/STHeiti Medium.ttc"],
}

SUB_FONT_PATHS = {
    "en": ["/System/Library/Fonts/HelveticaNeue.ttc", "/System/Library/Fonts/Supplemental/Arial Bold.ttf"],
    "fr": ["/System/Library/Fonts/HelveticaNeue.ttc", "/System/Library/Fonts/Supplemental/Arial Bold.ttf"],
    "es": ["/System/Library/Fonts/HelveticaNeue.ttc", "/System/Library/Fonts/Supplemental/Arial Bold.ttf"],
    "zh-Hans": ["/System/Library/Fonts/STHeiti Light.ttc", "/System/Library/Fonts/Hiragino Sans GB.ttc"],
    "ja": ["/System/Library/Fonts/Hiragino Sans GB.ttc", "/System/Library/Fonts/STHeiti Light.ttc"],
    "ko": ["/System/Library/Fonts/AppleSDGothicNeo.ttc"],
}

COPY: dict[str, dict[str, str]] = {
    "en": {
        "kicker": "NO OVERTIME TODAY",
        "title1": "OFF THE CLOCK:",
        "title2": "ESCAPE",
        "sub": "Outrun the angry boss across\n9 iconic pixel-art cities.",
        "pill": "9 CITIES  /  5 WEATHERS  /  GAME CENTER",
    },
    "zh-Hans": {
        "kicker": "今天坚决不加班",
        "title1": "准点下班",
        "title2": "屋顶逃离",
        "sub": "甩开丢笔记本的暴怒老板\n单手穿越九座像素城市屋顶。",
        "pill": "9 座城市  /  5 种天气  /  GAME CENTER",
    },
    "ja": {
        "kicker": "今日は絶対に残業しない",
        "title1": "定時退社",
        "title2": "屋上脱出ラン",
        "sub": "部長のノートPCをかわして\n世界9都市の屋上を駆け抜けろ。",
        "pill": "9都市  /  5つの天気  /  GAME CENTER",
    },
    "ko": {
        "kicker": "오늘은 절대 야근 안 해",
        "title1": "정시 퇴근:",
        "title2": "옥상 탈출",
        "sub": "노트북을 던지는 부장을 피해\n9개 픽셀 도시를 질주하세요.",
        "pill": "9개 도시  /  5가지 날씨  /  GAME CENTER",
    },
    "fr": {
        "kicker": "PAS D'HEURES SUP' CE SOIR",
        "title1": "FIN DE SERVICE :",
        "title2": "ÉVASION",
        "sub": "Semez le patron furieux sur\nles toits de 9 villes en pixels.",
        "pill": "9 VILLES  /  5 MÉTÉOS  /  GAME CENTER",
    },
    "es": {
        "kicker": "HOY NO HAY HORAS EXTRA",
        "title1": "FIN DE JORNADA:",
        "title2": "ESCAPE",
        "sub": "Esquiva al jefe furioso por\n9 ciudades pixel art.",
        "pill": "9 CIUDADES  /  5 CLIMAS  /  GAME CENTER",
    },
}


def load_font(paths: list[str], size: int) -> ImageFont.FreeTypeFont:
    for p in paths:
        if Path(p).exists():
            try:
                return ImageFont.truetype(p, size=size)
            except OSError:
                continue
    return ImageFont.load_default()


def lerp_rgb(c1, c2, t: float):
    return tuple(int(c1[i] + (c2[i] - c1[i]) * t) for i in range(3))


def make_gradient(w: int, h: int, c0, c1, c2) -> Image.Image:
    sw, sh = 480, 270
    img = Image.new("RGB", (sw, sh))
    px = img.load()
    for y in range(sh):
        ty = y / max(1, sh - 1)
        for x in range(sw):
            tx = x / max(1, sw - 1)
            t = max(0.0, min(1.0, 0.56 * tx + 0.44 * ty))
            if t < 0.5:
                px[x, y] = lerp_rgb(c0, c1, t * 2.0)
            else:
                px[x, y] = lerp_rgb(c1, c2, (t - 0.5) * 2.0)
    return img.resize((w, h), Image.Resampling.BICUBIC)


def round_mask(size: tuple[int, int], radius: int) -> Image.Image:
    m = Image.new("L", size, 0)
    ImageDraw.Draw(m).rounded_rectangle([0, 0, size[0], size[1]], radius=radius, fill=255)
    return m


def make_card(src_path: Path, card_w: int, angle: float) -> Image.Image:
    img = Image.open(src_path).convert("RGB")
    card_h = int(card_w * img.height / img.width)
    resized = img.resize((card_w, card_h), Image.Resampling.LANCZOS).convert("RGBA")
    resized.putalpha(round_mask((card_w, card_h), 58))
    bezel = 34
    card = Image.new("RGBA", (card_w + bezel * 2, card_h + bezel * 2), (0, 0, 0, 0))
    ImageDraw.Draw(card).rounded_rectangle(
        [0, 0, card_w + bezel * 2, card_h + bezel * 2],
        radius=82,
        fill=(14, 15, 24, 255),
        outline=(255, 255, 255, 115),
        width=6,
    )
    card.alpha_composite(resized, (bezel, bezel))
    return card.rotate(angle, resample=Image.Resampling.BICUBIC, expand=True)


def render_language(lang: str) -> Path:
    copy = COPY[lang]
    bg = make_gradient(W, H, (30, 16, 56), (110, 44, 86), (228, 118, 72)).convert("RGBA")

    # Warm ambient sunset glow behind the right artwork stack (renders softly at small size then upscales fast).
    gw, gh = 656, 369
    glow_s = Image.new("RGBA", (gw, gh), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow_s)
    gd.ellipse([270, -40, 720, 410], fill=(255, 222, 126, 70))
    gd.ellipse([30, 120, 290, 380], fill=(255, 140, 92, 26))
    glow_s = glow_s.filter(ImageFilter.GaussianBlur(28))
    bg = Image.alpha_composite(bg, glow_s.resize((W, H), Image.Resampling.BICUBIC))

    # Crisp right-side screenshot stack using native 2868x1320 clean gameplay shots (zero upscaling blur!).
    surge_path = REL / "screenshots" / lang / "iphone-6.9-landscape/02-action-surge.png"
    flight_path = REL / "screenshots" / lang / "iphone-6.9-landscape/03-action-night-flight.png"
    if not surge_path.exists():
        surge_path = REL / "screenshots/en/iphone-6.9-landscape/02-action-surge.png"
    if not flight_path.exists():
        flight_path = REL / "screenshots/en/iphone-6.9-landscape/03-action-night-flight.png"

    for path, cw, x, y, ang in [
        (surge_path, 2100, 2540, 610, -3.0),
        (flight_path, 2220, 2360, 1290, 2.2),
    ]:
        rot = make_card(path, cw, ang)
        # Drop shadow
        sh = Image.new("RGBA", rot.size, (0, 0, 0, 130))
        sh.putalpha(rot.getchannel("A").point(lambda v: int(v * 0.52)))
        sh = sh.filter(ImageFilter.GaussianBlur(30))
        bg.alpha_composite(sh, (x + 28, y + 40))
        bg.alpha_composite(rot, (x, y))

    # Left safe-zone identity column (x=540..2300, y=640..2260)
    icon_size = 420
    icon = Image.open(REL / "app-icon/AppIcon-1024.png").convert("RGBA").resize((icon_size, icon_size), Image.Resampling.LANCZOS)
    icon.putalpha(round_mask((icon_size, icon_size), 92))
    icon_x, icon_y = 540, 640
    # Subtle soft shadow under icon
    ish = Image.new("RGBA", (icon_size + 80, icon_size + 80), (0, 0, 0, 0))
    ImageDraw.Draw(ish).rounded_rectangle([40, 40, 40 + icon_size, 40 + icon_size], radius=96, fill=(0, 0, 0, 125))
    ish = ish.filter(ImageFilter.GaussianBlur(24))
    bg.alpha_composite(ish, (icon_x - 32, icon_y - 20))
    bg.alpha_composite(icon, (icon_x, icon_y))

    draw = ImageDraw.Draw(bg)
    is_cjk = lang in ("zh-Hans", "ja", "ko")
    kicker_f = load_font(FONT_PATHS[lang], 52 if is_cjk else 46)
    title_f = load_font(FONT_PATHS[lang], 210 if is_cjk else 182)
    sub_f = load_font(SUB_FONT_PATHS[lang], 78 if is_cjk else 70)
    pill_f = load_font(FONT_PATHS[lang], 48 if is_cjk else 44)

    tx = 540
    # Kicker pill
    ky = 1130
    kw = int(draw.textlength(copy["kicker"], font=kicker_f)) + 84
    draw.rounded_rectangle([tx, ky, tx + kw, ky + 96], radius=48, fill=(255, 214, 92, 255))
    draw.text((tx + 42, ky + (18 if is_cjk else 20)), copy["kicker"], font=kicker_f, fill=(22, 20, 32, 255))

    # Main 2-line title with crisp subtle drop shadow
    t1y = ky + 148
    t2y = t1y + (248 if is_cjk else 212)
    draw.text((tx + 6, t1y + 8), copy["title1"], font=title_f, fill=(0, 0, 0, 110))
    draw.text((tx, t1y), copy["title1"], font=title_f, fill=(255, 255, 255, 255))
    draw.text((tx + 6, t2y + 8), copy["title2"], font=title_f, fill=(0, 0, 0, 110))
    draw.text((tx, t2y), copy["title2"], font=title_f, fill=(255, 218, 98, 255))

    # Subtitle
    sy = t2y + (270 if is_cjk else 232)
    draw.text((tx, sy), copy["sub"], font=sub_f, fill=(244, 246, 250, 236), spacing=28)

    # Bottom info pill (still well above y=2430 safe margin!)
    py = sy + (258 if is_cjk else 224)
    pw = int(draw.textlength(copy["pill"], font=pill_f)) + 96
    draw.rounded_rectangle([tx, py, tx + pw, py + 104], radius=52, fill=(18, 18, 30, 198), outline=(255, 218, 98, 185), width=4)
    draw.text((tx + 48, py + (24 if is_cjk else 26)), copy["pill"], font=pill_f, fill=(255, 224, 120, 255))

    out_path = OUT / lang / "header-search-universal-5244x2950.png"
    out_path.parent.mkdir(parents=True, exist_ok=True)
    bg.convert("RGB").save(out_path, format="PNG", dpi=(72, 72), optimize=True)
    print(f"wrote {out_path} ({W}x{H} RGB)")
    return out_path


def main() -> None:
    for lang in COPY:
        render_language(lang)


if __name__ == "__main__":
    main()
