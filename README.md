# Verge

A modern **Swift + SpriteKit + SwiftUI** momentum rooftop runner for iOS 17+ (landscape).

现代重构的 **Verge** 屋顶极限跑酷游戏（iOS 17+ 横屏，基于 Swift / SpriteKit / SwiftUI），融合了可变跳高、土狼时间、跳跃缓冲、二段跳、下滑/俯冲翻滚、完美边缘起跳加速、能量冲刺残影破障以及 4 套实时切换的视觉氛围主题。

## Assets & License Notice

All game images in `Assets/images/` are **100% original** Verge pixel art generated deterministically by `scripts/generate_art.py` (middle-aged salaryman escaping in 5 progressive outfit-shedding stages, office desks/computers/whiteboards/chairs/cabinets/water coolers, architecture tiles, props, and parallax skylines). No external image directory is required for Debug, Release, CI, or TestFlight builds.

Audio falls back cleanly to `SynthAudioEngine` (built-in synthesized SFX & music) when optional local files in gitignored `BundleAssets/sound/` and `BundleAssets/music/` are absent. `BundleAssets/` is gitignored and must **never** be committed or redistributed.

## Architecture

```text
Verge/
├── project.yml                  # XcodeGen specification (iOS 17+, landscape)
├── Assets/images/               # Original self-contained pixel art (140 PNGs, bundled always)
├── scripts/generate_art.py      # Deterministic generator for Assets/images/
├── scripts/check_assets.sh      # Inventory, sheet size verification, and media guard
└── Sources/
    ├── Core/                    # Config, state types, themes, asset loader, audio manager
    ├── Gameplay/                # PlayerController, PlayerNode, LevelBuilder, PropNodes, SequenceTypes
    ├── Atmosphere/              # ParallaxBackground, WeatherEffects
    ├── UI/                      # MenuOverlayView, GameHUDView, GameOverView
    └── Game/                    # VergeApp, GameContainerView, GameScene
```

## Features

- **Responsive Platformer Physics**: Variable-height jump scaled by speed, coyote time (`0.10s`), jump buffer (`0.12s`), double jump, stumble recovery instead of instant death on small clips.
- **Expanded Moveset**: Ground slide / midair fast-fall dive (passes under low overhead girders), edge perfect jump boost & combo multiplier, Surge Dash (invulnerable burst with afterimages and obstacle smashing).
- **Procedural Rooftop Set-Pieces**: Hallways with shatterable glass, rooftops with silhouettes/props, collapsing buildings, missile strikes, tower cranes, billboards, giant walker legs, plus overhead slide barriers.
- **4 Live Themes & Weather**: 灰雾 (`Classic`)、黄昏 (`Dusk`)、赛博 (`Cyber`)、暴雨 (`Rain`) — switchable live on both the title screen and mid-run.

## Controls

- **Touch** (one thumb, no on-screen buttons): Tap/hold anywhere to jump (tap again midair for double jump) · Swipe down to slide on the ground or fast-fall in the air (keep the finger down to hold the slide) · Swipe right when surge energy ≥ 50% to Dash. A tap commits ~90 ms after touch-down so a quick swipe never also jumps; the energy ring in the top HUD lights up and pulses on the beat when a dash is available.
- **Learning the moves**: the title screen shows animated gesture cues; on your first runs an in-game cue appears ~1.1 s before the first overhead beam ("Swipe down to slide") and the first time surge energy is ready ("Surge ready · swipe right to dash"). Cues fade once you perform the move.
- **Keyboard** (Simulator / iPad): `Space / W / ↑` Jump · `S / ↓` Slide / Fast-fall · `Shift / D / →` Dash · `T` Cycle theme · `P / Esc` Pause · `R` Restart.

## Build & Run

Requires Xcode 17+ and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
python3 scripts/generate_art.py  # optional: regenerate Assets/images/
xcodegen generate
open Verge.xcodeproj
```

Or build from CLI for the iOS Simulator:

```bash
xcodebuild -project Verge.xcodeproj \
  -scheme Verge \
  -configuration Debug \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  CODE_SIGNING_ALLOWED=NO \
  build
```
