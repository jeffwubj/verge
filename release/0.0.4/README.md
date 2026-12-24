# Verge / Off The Clock: Escape — Release `0.0.4` Upload Assets

> Bundle ID: `net.hyperpurity.offtheclock`  
> Marketing Version: `0.0.4` (Build `55`+)  
> Orientation: Landscape only (`UIInterfaceOrientationLandscapeLeft / Right`)  
> All images are **opaque sRGB PNG (no alpha channel)**, verified for App Store Connect upload.

- **文案与审核说明手册**：请直接打开 [`APP_STORE_METADATA.md`](APP_STORE_METADATA.md) 复制粘贴（含 6 种语言的名称、副标题、宣传文本、关键词、完整介绍、更新日志、内购配置、Game Center 排行榜、隐私声明与审核备注）。

---

## Directory Structure

```text
release/0.0.4/
├── README.md                                  # This index & checklist
├── APP_STORE_METADATA.md                      # Complete copy-paste App Store Connect metadata (6 languages)
├── app-icon/
│   └── AppIcon-1024.png                       # 1024×1024 RGB PNG (crisp vector sunset leaping salaryman)
├── iap/
│   ├── city-pack-promo-1024x1024.png          # 1024×1024 RGB PNG — Promoted IAP artwork (no text, clear bottom-left)
│   └── city-pack-review-iphone-2868x1320.png  # 2868×1320 RGB PNG — IAP Review Screenshot (actual paywall UI)
├── game-center/
│   ├── leaderboard-endless-1024x1024.png      # 1024×1024 RGB PNG — Endless Distance leaderboard image
│   └── leaderboard-daily-1024x1024.png        # 1024×1024 RGB PNG — Daily Distance leaderboard image
├── screenshots/                               # Raw clean in-app iPhone 6.9" landscape screenshots (2868×1320 RGB)
│   ├── en/iphone-6.9-landscape/               # English (required primary language)
│   ├── zh-Hans/iphone-6.9-landscape/          # 简体中文
│   ├── ja/iphone-6.9-landscape/               # 日本語
│   ├── ko/iphone-6.9-landscape/               # 한국어
│   ├── fr/iphone-6.9-landscape/               # Français
│   └── es/iphone-6.9-landscape/               # Español
└── store-banners/                             # Marketing showcase posters (2868×1320 RGB) with headlines & bezels
    ├── app-store-header-1920x1080.png         # Widescreen promo header (web / social / featuring)
    ├── en/                                    # 6 showcase posters (2868×1320 RGB)
    ├── zh-Hans/
    ├── ja/
    ├── ko/
    ├── fr/
    └── es/
```

> **关于 iPad 截图说明**：已移除之前因模拟器方向异常旋转的 iPad 截图。由于目前 `project.yml` 里仍为 `TARGETED_DEVICE_FAMILY: "1,2"`（iPhone + iPad 通用），如果确定**只面向 iPhone 发布**，只需将 `project.yml` 里的 `TARGETED_DEVICE_FAMILY` 改为 `"1"` 即可跳过 App Store 的 iPad 13" 截图必传要求。

---

## Upload Mapping

- **iPhone 6.9" App Store Gallery** (`2868×1320`): Upload either the framed marketing posters (`store-banners/<lang>/*.png`, recommended for conversion!) **or** the raw gameplay screenshots (`screenshots/<lang>/iphone-6.9-landscape/*.png`).
- **IAP Review Screenshot** (`net.hyperpurity.offtheclock.cities.pack`): `iap/city-pack-review-iphone-2868x1320.png`.
- **IAP Promotional Image**: `iap/city-pack-promo-1024x1024.png`.
- **Game Center Leaderboards**:
  - `net.hyperpurity.offtheclock.endless.distance`: `game-center/leaderboard-endless-1024x1024.png`
  - `net.hyperpurity.offtheclock.daily.distance`: `game-center/leaderboard-daily-1024x1024.png` (Daily reset **00:00 UTC**)
