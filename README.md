# Verge

A modern **Swift + SpriteKit + SwiftUI** momentum rooftop runner for iOS 17+ (landscape).

现代重构的 **Verge** 屋顶极限跑酷游戏（iOS 17+ 横屏，基于 Swift / SpriteKit / SwiftUI），融合了可变跳高、土狼时间、跳跃缓冲、二段跳、下滑/俯冲翻滚、完美边缘起跳加速、能量冲刺残影破障以及 4 套实时切换的视觉氛围主题。

## Assets & License Notice

This repository contains **only** the newly written Swift/SpriteKit/SwiftUI source code and project configuration. No third-party proprietary game art, sound effects, or music files are included.

For personal local testing with an existing local asset pack, you can point `scripts/sync_assets.sh` at your local `data/` directory via `CANABALT_DATA_DIR`. `BundleAssets/` is gitignored and must **never** be committed or redistributed. Without local assets, `Verge` builds cleanly using fallback placeholder graphics.

## Architecture

```text
Verge/
├── project.yml                  # XcodeGen specification (iOS 17+, landscape)
├── scripts/sync_assets.sh       # Optional local asset sync into gitignored BundleAssets/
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
chmod +x scripts/sync_assets.sh
./scripts/sync_assets.sh          # optional: CANABALT_DATA_DIR=/path/to/local/data ./scripts/sync_assets.sh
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
