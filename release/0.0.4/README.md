# Verge / Off The Clock: Escape — Release `0.0.4` Upload Assets

> Bundle ID: `net.hyperpurity.offtheclock`  
> Marketing Version: `1.0` (Build `64`)  
> Orientation: Landscape only (`UIInterfaceOrientationLandscapeLeft / Right`)  
> All images are **opaque sRGB PNG (no alpha channel)**, verified for App Store Connect upload.

- **文案与审核说明手册**：请直接打开 [`APP_STORE_METADATA.md`](APP_STORE_METADATA.md) 复制粘贴（含 6 种语言的名称、副标题、宣传文本、关键词、完整介绍、更新日志、内购配置、Game Center 排行榜、隐私声明与审核备注）。
- **通用上线流程 Skill（跨仓库共用，Claude / Cursor / AGY 自动读取）**：`~/.agents/skills/app-store-launch/SKILL.md`
- **公开英文 GitHub Pages（因为本源码仓库为 private）**：
  - Privacy Policy URL: `https://hyperpuritytech.github.io/offtheclock/privacy.html`
  - Support URL: `https://hyperpuritytech.github.io/offtheclock/support.html`
  - Homepage / Marketing URL: `https://hyperpuritytech.github.io/offtheclock/`
  - 对应公开仓库: `https://github.com/HyperPurityTech/offtheclock`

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
│   ├── city-pack-review-iphone-2622x1206.png  # 2622×1206 RGB PNG — IAP Review Screenshot (Dynamic Island medium)
│   └── city-pack-review-iphone-2868x1320.png  # 2868×1320 RGB PNG — IAP Review Screenshot (6.9" source)
├── game-center/
│   ├── leaderboard-endless-1024x1024.png      # 1024×1024 RGB PNG — Endless Distance leaderboard image
│   └── leaderboard-daily-1024x1024.png        # 1024×1024 RGB PNG — Daily Distance leaderboard image
├── screenshots/                               # Raw clean in-app iPhone 6.9" landscape screenshots (2868×1320 RGB)
│   └── <en|zh-Hans|ja|ko|fr|es>/iphone-6.9-landscape/
├── screenshots-2622x1206/                     # Raw clean backup for Dynamic Island Medium Display (2622×1206 RGB)
│   └── <en|zh-Hans|ja|ko|fr|es>/
├── store-banners/                             # Marketing showcase posters (2868×1320 RGB) with headlines & bezels
│   ├── app-store-header-1920x1080.png         # Widescreen promo header (web / social / featuring)
│   └── <en|zh-Hans|ja|ko|fr|es>/
├── store-banners-2622x1206/                   # Recommended upload set for ASC Dynamic Island Medium slot (2622×1206 RGB)
│   └── <en|zh-Hans|ja|ko|fr|es>/
└── creative-assets/                           # Optional Universal 16:9 Header (21:9) & Search Results (3:2) (5244×2950 RGB)
    └── <en|zh-Hans|ja|ko|fr|es>/header-search-universal-5244x2950.png
```

> **关于 iPad 截图说明**：`project.yml` 已改为 `TARGETED_DEVICE_FAMILY: "1"`（仅 iPhone），App Store 不要求 iPad 截图。

---

## Upload Mapping

- **App Previews and Screenshots (`2622×1206`, Dynamic Island Medium Display)**: Upload `store-banners-2622x1206/<lang>/*.png` (recommended for conversion). Keep `screenshots-2622x1206/<lang>/*.png` as a clean raw backup for Guideline 2.3.3.
- **Header and Search Results (`5244×2950`, Optional Universal 16:9)**: Upload `creative-assets/<lang>/header-search-universal-5244x2950.png` into **both** Header and Search Results slots.
- **IAP Review Screenshot** (`net.hyperpurity.offtheclock.cities.pack`): `iap/city-pack-review-iphone-2622x1206.png` (or `2868x1320` if legacy slot).
- **IAP Promotional Image**: `iap/city-pack-promo-1024x1024.png`.
- **Game Center Leaderboards**:
  - `net.hyperpurity.offtheclock.endless.distance`: `game-center/leaderboard-endless-1024x1024.png`
  - `net.hyperpurity.offtheclock.daily.distance`: `game-center/leaderboard-daily-1024x1024.png` (Daily reset **00:00 UTC** → `08:00 AM GMT+8`)
