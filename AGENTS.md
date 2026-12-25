# Repository Instructions — Verge (Off The Clock: Escape)

## App Store Launch & Release Knowledge

For any App Store Connect launch, asset generation, Privacy Policy / Support GitHub Pages hosting, IAP, Game Center, or submission review task, read and follow the global skill:

- `~/.agents/skills/app-store-launch/SKILL.md` (with `references/asset-specs.md`, `references/github-pages-privacy-support.md`, and `references/asc-pitfalls.md`)

### Verge-Specific Release Facts
- **Bundle ID**: `net.hyperpurity.offtheclock` (iPhone-only: `TARGETED_DEVICE_FAMILY: "1"`, landscape-only)
- **Shipped Languages**: `en`, `zh-Hans`, `ja`, `ko`, `fr`, `es` (home-screen names live in `Sources/Localization/*.lproj/InfoPlist.strings`)
- **Non-Consumable IAP**: `net.hyperpurity.offtheclock.cities.pack` ("City Pack", unlocks 8 cities; New York stays free)
- **Game Center Leaderboards**:
  - `net.hyperpurity.offtheclock.endless.distance` (Classic, meters, High to Low)
  - `net.hyperpurity.offtheclock.daily.distance` (Recurring, daily reset **`00:00 UTC`**, meters, High to Low)
- **Public English GitHub Pages** (this source repo is private):
  - Repo: `https://github.com/HyperPurityTech/offtheclock` (public, `main` `/`, HTTPS enforced)
  - Privacy Policy URL: `https://hyperpuritytech.github.io/offtheclock/privacy.html`
  - Support URL: `https://hyperpuritytech.github.io/offtheclock/support.html`
  - Homepage / Marketing URL: `https://hyperpuritytech.github.io/offtheclock/`
- **Release Asset Scripts**:
  - `scripts/generate_release_art.py <version>` — `1024×1024` App Icon, IAP promo, Game Center icons
  - `scripts/capture_release_screenshots.sh <version>` — raw `2868×1320` iPhone screenshots + IAP review shot
  - `scripts/generate_store_posters.py <version>` — localized framed store banners
  - `scripts/generate_header_assets.py <version>` — localized `5244×2950` universal 16:9 Header & Search Results
  - `scripts/check_assets.sh --guard` — verify assets and guard against stray media in git
- **Metadata & Index**: `release/0.0.4/APP_STORE_METADATA.md`, `release/0.0.4/README.md`
