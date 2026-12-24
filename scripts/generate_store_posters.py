#!/usr/bin/env python3
"""Generate polished App Store showcase posters (2868x1320 RGB PNG, no alpha) for all 6 languages,
plus a widescreen 1920x1080 promotional header image.

Uses the verified clean iPhone 6.9" landscape screenshots under release/<version>/screenshots/<lang>/iphone-6.9-landscape/.
"""
from __future__ import annotations

import math
import sys
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parent.parent
VERSION = sys.argv[1] if len(sys.argv) > 1 else "0.0.4"
REL = ROOT / "release" / VERSION
OUT = REL / "store-banners"

W, H = 2868, 1320

# Native macOS system fonts with crisp bold weights per script.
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

# (filename, source_rel_path, gradient_stops, accent_hex, badge, headline, subtitle)
COPY: dict[str, list[tuple]] = {
    "en": [
        ("01-escape-banner.png", "01-title-newyork.png", ((36, 20, 62), (108, 46, 86), (222, 114, 72)), (255, 214, 92), "9:55 PM", "No Overtime\nToday", "Kick open the office door & escape across 9 pixel-art cities."),
        ("02-dash-banner.png", "02-action-surge.png", ((24, 34, 62), (46, 82, 118), (228, 138, 66)), (255, 214, 92), "ONE THUMB", "Tap. Slide.\nSurge Dash.", "Pure gesture controls. Smash desks, dodge laptops, stay sharp."),
        ("03-fly-banner.png", "03-action-night-flight.png", ((12, 14, 42), (46, 24, 88), (112, 32, 118)), (0, 245, 255), "MAX CHARGE", "Take Flight\nAbove the City", "Fill the surge bar to 100% and soar past the angry boss."),
        ("04-cities-banner.png", "IAP", ((22, 26, 48), (64, 38, 86), (176, 82, 74)), (100, 223, 223), "9 CITIES", "One Pack.\n8 More Worlds.", "New York is free. Unlock Tokyo, London, Shanghai, SF & more."),
        ("05-shop-banner.png", "05-cosmetic-shop.png", ((24, 24, 46), (52, 42, 82), (132, 72, 92)), (255, 224, 102), "COSMETICS", "Spend Your\nEscape Salary", "Unlock dash trails, glowing auras & custom coat tints."),
        ("06-payslip-banner.png", "06-payslip-gameover.png", ((20, 32, 48), (38, 72, 74), (118, 92, 58)), (132, 230, 148), "GAME CENTER", "Beat Daily &\nEndless Boards", "Earn payslips, save highlight clips & share your escape."),
    ],
    "zh-Hans": [
        ("01-escape-banner.png", "01-title-newyork.png", ((36, 20, 62), (108, 46, 86), (222, 114, 72)), (255, 214, 92), "晚上 9:55", "今天坚决\n不加班", "推开办公室大门，甩开老板穿过九座像素城市屋顶。"),
        ("02-dash-banner.png", "02-action-surge.png", ((24, 34, 62), (46, 82, 118), (228, 138, 66)), (255, 214, 92), "单手操作", "轻触 · 滑铲\n能量冲刺", "纯粹手势无按键，躲避笔记本电脑，一路撞飞障碍。"),
        ("03-fly-banner.png", "03-action-night-flight.png", ((12, 14, 42), (46, 24, 88), (112, 32, 118)), (0, 245, 255), "满格蓄力", "上滑起飞\n夜航逃班", "冲刺能量蓄满 100%，展开风衣冲破霓虹夜空。"),
        ("04-cities-banner.png", "IAP", ((22, 26, 48), (64, 38, 86), (176, 82, 74)), (100, 223, 223), "九座城市", "一次买断\n解锁八城", "纽约免费。东京、伦敦、上海、旧金山等专属能力全开。"),
        ("05-shop-banner.png", "05-cosmetic-shop.png", ((24, 24, 46), (52, 42, 82), (132, 72, 92)), (255, 224, 102), "外观商店", "用工资兑换\n酷炫外观", "自由搭配冲刺尾迹、发光光环与风衣色调。"),
        ("06-payslip-banner.png", "06-payslip-gameover.png", ((20, 32, 48), (38, 72, 74), (118, 92, 58)), (132, 230, 148), "GAME CENTER", "冲刺无尽榜\n与每日挑战", "结算工资条、自动录制高光短片，一键分享逃离成绩。"),
    ],
    "ja": [
        ("01-escape-banner.png", "01-title-newyork.png", ((36, 20, 62), (108, 46, 86), (222, 114, 72)), (255, 214, 92), "21:55", "今日は絶対\n残業しない", "オフィスの扉を蹴破り、9都市のドット絵屋上を駆け抜けろ。"),
        ("02-dash-banner.png", "02-action-surge.png", ((24, 34, 62), (46, 82, 118), (228, 138, 66)), (255, 214, 92), "片手操作", "タップ・滑る\nダッシュ", "ボタンゼロの直感ジェスチャーで障害物を吹き飛ばせ。"),
        ("03-fly-banner.png", "03-action-night-flight.png", ((12, 14, 42), (46, 24, 88), (112, 32, 118)), (0, 245, 255), "MAXチャージ", "上スワイプで\n夜空へ飛行", "満タンでコートの翼を広げ、部長を振り切れ！"),
        ("04-cities-banner.png", "IAP", ((22, 26, 48), (64, 38, 86), (176, 82, 74)), (100, 223, 223), "9都市", "1回購入で\n8都市解放", "NYは無料。東京・ロンドン・上海など専用能力つき。"),
        ("05-shop-banner.png", "05-cosmetic-shop.png", ((24, 24, 46), (52, 42, 82), (132, 72, 92)), (255, 224, 102), "ショップ", "給料で\nスキン交換", "トレイル・オーラ・カラーを自由にカスタマイズ。"),
        ("06-payslip-banner.png", "06-payslip-gameover.png", ((20, 32, 48), (38, 72, 74), (118, 92, 58)), (132, 230, 148), "GAME CENTER", "記録を競おう\n毎日・無尽", "給与明細シェアと自動ハイライト録画に対応。"),
    ],
    "ko": [
        ("01-escape-banner.png", "01-title-newyork.png", ((36, 20, 62), (108, 46, 86), (222, 114, 72)), (255, 214, 92), "밤 9:55", "오늘은 절대\n야근 안 해", "사무실 문을 박차고 9개 픽셀 도시의 옥상을 탈출하세요."),
        ("02-dash-banner.png", "02-action-surge.png", ((24, 34, 62), (46, 82, 118), (228, 138, 66)), (255, 214, 92), "한 손 조작", "탭 · 슬라이드\n에너지 대시", "버튼 없는 순수 제스처로 장애물을 부수며 질주하세요."),
        ("03-fly-banner.png", "03-action-night-flight.png", ((12, 14, 42), (46, 24, 88), (112, 32, 118)), (0, 245, 255), "충전 완료", "위로 스와이프\n야간 비행", "에너지 100%로 네온 하늘을 날아 상사를 따돌리세요."),
        ("04-cities-banner.png", "IAP", ((22, 26, 48), (64, 38, 86), (176, 82, 74)), (100, 223, 223), "9개 도시", "한 번 구매로\n8개 도시 해금", "뉴욕 무료. 도쿄, 런던, 상하이 등 고유 능력 포함."),
        ("05-shop-banner.png", "05-cosmetic-shop.png", ((24, 24, 46), (52, 42, 82), (132, 72, 92)), (255, 224, 102), "꾸미기 상점", "급여로\n외형 해제", "트레일, 오라, 코트 틴트를 마음대로 조합하세요."),
        ("06-payslip-banner.png", "06-payslip-gameover.png", ((20, 32, 48), (38, 72, 74), (118, 92, 58)), (132, 230, 148), "GAME CENTER", "무한 & 일일\n랭킹 도전", "급여명세서 결과와 하이라이트 클립을 바로 공유하세요."),
    ],
    "fr": [
        ("01-escape-banner.png", "01-title-newyork.png", ((36, 20, 62), (108, 46, 86), (222, 114, 72)), (255, 214, 92), "21 H 55", "Pas d'heures\nsup' ce soir", "Claquez la porte et fuyez sur les toits de 9 villes en pixels."),
        ("02-dash-banner.png", "02-action-surge.png", ((24, 34, 62), (46, 82, 118), (228, 138, 66)), (255, 214, 92), "UN DOIGT", "Sauter. Glisser.\nSprinter.", "Contrôles gestuels purs. Brisez les obstacles à toute allure."),
        ("03-fly-banner.png", "03-action-night-flight.png", ((12, 14, 42), (46, 24, 88), (112, 32, 118)), (0, 245, 255), "ÉNERGIE MAX", "Envolez-vous\ndans la nuit", "Remplissez la jauge à 100 % et semez le patron furieux."),
        ("04-cities-banner.png", "IAP", ((22, 26, 48), (64, 38, 86), (176, 82, 74)), (100, 223, 223), "9 VILLES", "Un seul pack.\n8 villes en plus.", "New York est gratuite. Débloquez Tokyo, Londres, Shanghai…"),
        ("05-shop-banner.png", "05-cosmetic-shop.png", ((24, 24, 46), (52, 42, 82), (132, 72, 92)), (255, 224, 102), "BOUTIQUE", "Débloquez\ndes skins", "Traînées, auras et teintes achetables avec votre salaire."),
        ("06-payslip-banner.png", "06-payslip-gameover.png", ((20, 32, 48), (38, 72, 74), (118, 92, 58)), (132, 230, 148), "GAME CENTER", "Classements\nInfini & Jour", "Fiche de paie finale et clips des meilleurs moments."),
    ],
    "es": [
        ("01-escape-banner.png", "01-title-newyork.png", ((36, 20, 62), (108, 46, 86), (222, 114, 72)), (255, 214, 92), "21:55", "Hoy no hay\nhoras extra", "Sal de la oficina y escapa por 9 ciudades pixel art."),
        ("02-dash-banner.png", "02-action-surge.png", ((24, 34, 62), (46, 82, 118), (228, 138, 66)), (255, 214, 92), "UN DEDO", "Salta. Desliza.\nImpúlsate.", "Controles táctiles puros para esquivar y arrasar."),
        ("03-fly-banner.png", "03-action-night-flight.png", ((12, 14, 42), (46, 24, 88), (112, 32, 118)), (0, 245, 255), "CARGA MÁX", "Vuela sobre\nla ciudad", "Llena la barra al 100 % y deja atrás al jefe furioso."),
        ("04-cities-banner.png", "IAP", ((22, 26, 48), (64, 38, 86), (176, 82, 74)), (100, 223, 223), "9 CIUDADES", "Un solo pack.\n8 mundos más.", "Nueva York gratis. Desbloquea Tokio, Londres, Shanghái…"),
        ("05-shop-banner.png", "05-cosmetic-shop.png", ((24, 24, 46), (52, 42, 82), (132, 72, 92)), (255, 224, 102), "TIENDA", "Gasta tu\nsueldo virtual", "Estelas, auras y tonos exclusivos para tu corredor."),
        ("06-payslip-banner.png", "06-payslip-gameover.png", ((20, 32, 48), (38, 72, 74), (118, 92, 58)), (132, 230, 148), "GAME CENTER", "Ranking Diario\ne Infinito", "Nómina final y clips automáticos listos para compartir."),
    ],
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


def make_diag_gradient(w: int, h: int, c0, c1, c2) -> Image.Image:
    small_w, small_h = 360, 166
    img = Image.new("RGB", (small_w, small_h))
    px = img.load()
    for y in range(small_h):
        ty = y / max(1, small_h - 1)
        for x in range(small_w):
            tx = x / max(1, small_w - 1)
            t = max(0.0, min(1.0, 0.55 * tx + 0.45 * ty))
            if t < 0.5:
                px[x, y] = lerp_rgb(c0, c1, t * 2.0)
            else:
                px[x, y] = lerp_rgb(c1, c2, (t - 0.5) * 2.0)
    return img.resize((w, h), Image.Resampling.BICUBIC)


def round_mask(size: tuple[int, int], radius: int) -> Image.Image:
    m = Image.new("L", size, 0)
    ImageDraw.Draw(m).rounded_rectangle([0, 0, size[0], size[1]], radius=radius, fill=255)
    return m


def wrap_text(draw: ImageDraw.ImageDraw, text: str, font, max_w: int) -> list[str]:
    lines: list[str] = []
    for para in text.split("\n"):
        if draw.textlength(para, font=font) <= max_w:
            lines.append(para)
            continue
        # Word wrap if spaces exist, else character wrap for CJK.
        if " " in para:
            words = para.split(" ")
            cur = ""
            for wd in words:
                cand = f"{cur} {wd}".strip()
                if draw.textlength(cand, font=font) <= max_w:
                    cur = cand
                else:
                    if cur:
                        lines.append(cur)
                    cur = wd
            if cur:
                lines.append(cur)
        else:
            cur = ""
            for ch in para:
                cand = cur + ch
                if draw.textlength(cand, font=font) <= max_w:
                    cur = cand
                else:
                    if cur:
                        lines.append(cur)
                    cur = ch
            if cur:
                lines.append(cur)
    return lines


def render_poster(lang: str, out_name: str, src_path: Path, stops, accent, badge: str, headline: str, subtitle: str) -> None:
    c0, c1, c2 = stops
    bg = make_diag_gradient(W, H, c0, c1, c2).convert("RGBA")

    # Subtle ambient glow behind the framed screenshot on the right.
    glow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    gd.ellipse([1050, 80, 2900, 1260], fill=(*accent, 42))
    gd.ellipse([80, -240, 1180, 820], fill=(255, 255, 255, 16))
    glow = glow.filter(ImageFilter.GaussianBlur(70))
    bg = Image.alpha_composite(bg, glow)

    # Framed landscape device card on the right side (crisp bezel + soft drop shadow).
    shot = Image.open(src_path).convert("RGB")
    card_w = 1790
    card_h = int(card_w * (shot.height / shot.width))
    shot_resized = shot.resize((card_w, card_h), Image.Resampling.LANCZOS)

    bezel = 20
    fw, fh = card_w + bezel * 2, card_h + bezel * 2
    frame = Image.new("RGBA", (fw, fh), (0, 0, 0, 0))
    fd = ImageDraw.Draw(frame)
    fd.rounded_rectangle([0, 0, fw, fh], radius=54, fill=(14, 15, 22, 255), outline=(255, 255, 255, 90), width=4)
    shot_rgba = shot_resized.convert("RGBA")
    shot_rgba.putalpha(round_mask((card_w, card_h), 38))
    frame.alpha_composite(shot_rgba, (bezel, bezel))

    fx = W - fw - 72
    fy = (H - fh) // 2

    # Soft shadow under device bezel
    shadow = Image.new("RGBA", (fw + 120, fh + 120), (0, 0, 0, 0))
    ImageDraw.Draw(shadow).rounded_rectangle([60, 60, 60 + fw, 60 + fh], radius=58, fill=(0, 0, 0, 165))
    shadow = shadow.filter(ImageFilter.GaussianBlur(34))
    bg.alpha_composite(shadow, (fx - 52, fy - 34))
    bg.alpha_composite(frame, (fx, fy))

    # Left typography column
    draw = ImageDraw.Draw(bg)
    left_x = 112
    max_text_w = fx - left_x - 70

    badge_font = load_font(FONT_PATHS[lang], 34)
    head_font = load_font(FONT_PATHS[lang], 102 if lang in ("zh-Hans", "ja", "ko") else 94)
    sub_font = load_font(SUB_FONT_PATHS[lang], 42 if lang in ("zh-Hans", "ja", "ko") else 38)

    # Top pill badge
    bw = int(draw.textlength(badge, font=badge_font)) + 56
    by = 290
    draw.rounded_rectangle([left_x, by, left_x + bw, by + 66], radius=33, fill=(*accent, 255))
    # Luminance check for dark text on bright pill
    lum = 0.299 * accent[0] + 0.587 * accent[1] + 0.114 * accent[2]
    b_text_col = (18, 20, 28, 255) if lum > 150 else (255, 255, 255, 255)
    draw.text((left_x + 28, by + 13), badge, font=badge_font, fill=b_text_col)

    # Headline
    hy = by + 114
    head_lines = headline.split("\n")
    for line in head_lines:
        draw.text((left_x + 3, hy + 5), line, font=head_font, fill=(0, 0, 0, 110))
        draw.text((left_x, hy), line, font=head_font, fill=(255, 255, 255, 255))
        hy += 126 if lang in ("zh-Hans", "ja", "ko") else 112

    # Accent underline bar
    draw.rounded_rectangle([left_x, hy + 18, left_x + 128, hy + 28], radius=5, fill=(*accent, 255))

    # Subtitle
    sy = hy + 62
    for sline in wrap_text(draw, subtitle, sub_font, max_text_w):
        draw.text((left_x, sy), sline, font=sub_font, fill=(242, 244, 248, 232))
        sy += 62 if lang in ("zh-Hans", "ja", "ko") else 54

    out_path = OUT / lang / out_name
    out_path.parent.mkdir(parents=True, exist_ok=True)
    bg.convert("RGB").save(out_path, format="PNG", dpi=(72, 72), optimize=True)


def render_widescreen_header() -> None:
    """1920x1080 widescreen marketing header (App Store / web / social showcase)."""
    hw, hh = 1920, 1080
    bg = make_diag_gradient(hw, hh, (34, 18, 60), (112, 46, 86), (226, 116, 72)).convert("RGBA")

    # Giant sunset glow
    glow = Image.new("RGBA", (hw, hh), (0, 0, 0, 0))
    ImageDraw.Draw(glow).ellipse([660, -80, 1980, 1160], fill=(255, 224, 130, 56))
    bg = Image.alpha_composite(bg, glow.filter(ImageFilter.GaussianBlur(70)))

    # Crisp App Icon badge on top-left
    icon = Image.open(REL / "app-icon/AppIcon-1024.png").convert("RGBA").resize((190, 190), Image.Resampling.LANCZOS)
    icon.putalpha(round_mask((190, 190), 42))
    bg.alpha_composite(icon, (104, 152))

    # Overlapping action + flight showcase cards on the right
    flight = Image.open(REL / "screenshots/en/iphone-6.9-landscape/03-action-night-flight.png").convert("RGB")
    surge = Image.open(REL / "screenshots/en/iphone-6.9-landscape/02-action-surge.png").convert("RGB")

    for img, cw, x, y, ang in [(surge, 860, 960, 130, -3.5), (flight, 920, 880, 440, 2.2)]:
        ch = int(cw * img.height / img.width)
        r = img.resize((cw, ch), Image.Resampling.LANCZOS).convert("RGBA")
        r.putalpha(round_mask((cw, ch), 28))
        card = Image.new("RGBA", (cw + 24, ch + 24), (0, 0, 0, 0))
        ImageDraw.Draw(card).rounded_rectangle([0, 0, cw + 24, ch + 24], radius=38, fill=(14, 14, 22, 255), outline=(255, 255, 255, 110), width=3)
        card.alpha_composite(r, (12, 12))
        rot = card.rotate(ang, resample=Image.Resampling.BICUBIC, expand=True)
        sh = Image.new("RGBA", rot.size, (0, 0, 0, 125))
        sh.putalpha(rot.getchannel("A").point(lambda v: int(v * 0.5)))
        sh = sh.filter(ImageFilter.GaussianBlur(18))
        bg.alpha_composite(sh, (x + 12, y + 18))
        bg.alpha_composite(rot, (x, y))

    draw = ImageDraw.Draw(bg)
    title_f = load_font(FONT_PATHS["en"], 84)
    sub_f = load_font(SUB_FONT_PATHS["en"], 36)
    pill_f = load_font(FONT_PATHS["en"], 28)

    tx = 104
    draw.text((tx, 390), "OFF THE CLOCK:", font=title_f, fill=(255, 255, 255, 255))
    draw.text((tx, 488), "ESCAPE", font=title_f, fill=(255, 218, 98, 255))
    draw.text((tx, 608), "No overtime today.\nSprint across 9 pixel-art cities.", font=sub_f, fill=(244, 246, 250, 232), spacing=14)

    pill = "9 CITIES  /  5 WEATHERS  /  GAME CENTER"
    pw = int(draw.textlength(pill, font=pill_f)) + 52
    draw.rounded_rectangle([tx, 760, tx + pw, 818], radius=29, fill=(18, 20, 32, 190), outline=(255, 218, 98, 175), width=2)
    draw.text((tx + 26, 773), pill, font=pill_f, fill=(255, 224, 120, 255))

    out_path = OUT / "app-store-header-1920x1080.png"
    out_path.parent.mkdir(parents=True, exist_ok=True)
    bg.convert("RGB").save(out_path, format="PNG", dpi=(72, 72), optimize=True)
    print(f"wrote {out_path} ({hw}x{hh} RGB)")


def main() -> None:
    count = 0
    for lang, items in COPY.items():
        for fname, src_key, stops, accent, badge, headline, subtitle in items:
            if src_key == "IAP":
                src = REL / "iap/city-pack-review-iphone-2868x1320.png"
            else:
                src = REL / "screenshots" / lang / "iphone-6.9-landscape" / src_key
            if not src.exists():
                print(f"skip missing {src}", file=sys.stderr)
                continue
            render_poster(lang, fname, src, stops, accent, badge, headline, subtitle)
            count += 1
        print(f"ok generated {len(items)} store banners for {lang}")
    render_widescreen_header()
    print(f"total posters: {count} + 1 header")


if __name__ == "__main__":
    main()
