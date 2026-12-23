---
name: verge-verify
description: >-
  Build Verge for the iOS Simulator, launch it, capture screenshots, and audit
  local art/audio assets. Use after any code, UI, level, or asset change in this
  repo, and before any commit.
---

# Verge verify

All commands run from the repo root `/Users/jeffwu/go/src/github.com/jeffwubj/verge`.

## 1. Build, launch, screenshot

```bash
scripts/verify_build.sh                 # build + install + launch + 1 menu screenshot
scripts/verify_build.sh --shots 4       # 4 screenshots, 1s apart (watch the run start)
scripts/verify_build.sh --build-only    # compile only
SIM_NAME="iPhone 16 Pro" scripts/verify_build.sh
```

- On failure it prints only the `error:` lines; the full log is `/tmp/verge-verify/build.log`.
- Screenshots land in `/tmp/verge-verify/shot-*.png`. Open each with the Read tool and
  actually look: player silhouette visible above all foreground props, HUD not clipped
  by the safe area, landscape orientation, no placeholder (solid block) textures.
- The app opens on the menu. Starting a run and exercising jump / slide / dash needs
  input: use the `orca-computer-use` skill to tap the Simulator window, or ask the user.
- Default simulator is `iPhone 17 Pro` (the one HANDOFF validates against).

## 2. Asset audit

```bash
scripts/check_assets.sh            # counts + missing sounds/tracks/sprite sheets + sheet sizes
scripts/check_assets.sh --guard    # also fails if any media file is tracked or staged in git
```

Missing assets are non-fatal at runtime (placeholder textures, silent audio), so a clean
build does not prove assets loaded. Always run the audit when touching `AssetManifest`,
`AudioManager`, or `BundleAssets/`.

## 3. Inspecting art and audio

Tools installed via Homebrew: `magick` (ImageMagick), `rsvg-convert`, `ffmpeg`, `sox`,
`afconvert`; Python has `numpy`, `scipy`, `PIL`.

```bash
magick identify -format '%f %wx%h\n' BundleAssets/images/*.png | head   # sheet dimensions
magick BundleAssets/images/player.png -filter point -resize 400% /tmp/player-big.png  # inspect pixel art
rsvg-convert -w 120 icon.svg -o icon.png                               # rasterize vector drafts
sox --info BundleAssets/sound/jump1.caf                                # rate / channels / duration
sox BundleAssets/sound/jump1.caf -n stat                               # peak level, clipping, RMS
ffmpeg -hide_banner -i BundleAssets/music/run.mp3 -af ebur128 -f null -  # loudness
```

Converting generated audio into the format the game loads (`.caf` SFX, `.mp3` music):

```bash
afconvert -f caff -d LEI16@44100 -c 1 in.wav BundleAssets/sound/jump1.caf
ffmpeg -y -i in.wav -codec:a libmp3lame -q:a 4 BundleAssets/music/run.mp3
```

Procedural SFX sketches belong in a scratch dir (for example `/tmp/verge-audio`), rendered
with numpy/scipy, then listened to and measured with `sox ... stat` before being copied
into `BundleAssets/`.

## 4. Public-repo rule (mandatory before commit)

`BundleAssets/` holds proprietary Canabalt media and is gitignored. Never `git add -f` it,
and never commit `.png/.caf/.mp3` derived from it. The only audio that may be committed is
the original set in `Assets/sound/` and `Assets/music/`, produced by `scripts/generate_audio.py`.
Run `scripts/check_assets.sh --guard` and `git status --short` before every commit, and only
commit when the user asks.
