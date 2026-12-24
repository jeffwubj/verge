#!/usr/bin/env bash
# Report which local art/audio assets Verge can find, and guard the public repo
# against accidentally committing proprietary media.
#
# Usage:
#   scripts/check_assets.sh            # inventory + missing-file report
#   scripts/check_assets.sh --guard    # additionally fail if media is staged/tracked in git
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
cd "${PROJECT_DIR}"

IMAGES="Assets/images"
SOUND="Assets/sound"
MUSIC="Assets/music"

# Names the code loads by hand (see AudioManager.preloadAll and MusicTrack).
SFX=(jump1 jump2 jump3 foot1 foot2 foot3 foot4 footc1 footc2 footc3 footc4
     tumble wall glass1 glass2 obstacle1 obstacle2 obstacle3 flap1 flap2 flap3
     bomb_pre bomb_launch bomb_explode bomb_hit crumble giant_leg giant_leg_release flyby)
TRACKS=(run daringescape machrunner)
SHEETS=(player obstacles obstacles2 dove doors glass smoke bomb walker)

count() { find "$1" -maxdepth 1 -name "*.$2" 2>/dev/null | wc -l | tr -d ' '; }

echo "images: $(count "${IMAGES}" png) .png   sound: $(count "${SOUND}" caf) .caf   music: $(count "${MUSIC}" m4a) .m4a"

missing=0
for n in "${SFX[@]}"; do
  [[ -f "${SOUND}/${n}.caf" ]] || { echo "missing sound: ${n}.caf"; missing=$((missing+1)); }
done
for t in "${TRACKS[@]}"; do
  for f in "${t}.m4a" "${t}-title.m4a"; do
    [[ -f "${MUSIC}/${f}" ]] || { echo "missing music: ${f}"; missing=$((missing+1)); }
  done
done
for s in "${SHEETS[@]}"; do
  [[ -f "${IMAGES}/${s}.png" ]] || { echo "missing sheet: ${s}.png"; missing=$((missing+1)); }
done

if [[ "${missing}" == "0" ]]; then
  echo "all code-referenced sounds, tracks and sprite sheets are present"
else
  echo "${missing} referenced asset(s) missing — the game falls back silently (placeholder textures / no audio)"
fi

if command -v magick >/dev/null; then
  echo "-- sprite sheet sizes --"
  for s in "${SHEETS[@]}"; do
    [[ -f "${IMAGES}/${s}.png" ]] && printf '%-12s %s\n' "${s}" "$(magick identify -format '%wx%h' "${IMAGES}/${s}.png")"
  done
fi

if [[ "${1:-}" == "--guard" ]]; then
  BAD="$(git ls-files --cached --others --exclude-standard | grep -Ei '\.(png|jpe?g|gif|caf|mp3|wav|m4a|aiff?|ogg)$' | grep -vE '^(Assets/images/|Assets/sound/|Assets/music/|Sources/Assets\.xcassets/|release/)' || true)"
  if [[ -n "${BAD}" ]]; then
    echo "GUARD FAILED: non-original media files are tracked or untracked-but-not-ignored:"
    echo "${BAD}"
    exit 1
  fi
  STAGED_BAD="$(git diff --cached --name-only | grep -Ei '\.(png|jpe?g|gif|caf|mp3|wav|m4a|aiff?|ogg)$' | grep -vE '^(Assets/images/|Assets/sound/|Assets/music/|Sources/Assets\.xcassets/|release/)' || true)"
  if [[ -n "${STAGED_BAD}" ]]; then
    echo "GUARD FAILED: non-original media files are staged:"
    echo "${STAGED_BAD}"
    exit 1
  fi
  echo "guard ok: only original Assets/images, Assets/sound, Assets/music, AppIcon, and release assets allowed"
fi
