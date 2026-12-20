#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"

echo "note: Verge images are now self-contained original art generated directly into Assets/images/."
echo "note: Run 'python3 scripts/generate_art.py' to regenerate them (no external asset directory needed)."
echo "note: Audio falls back cleanly to SynthAudioEngine when BundleAssets/sound and BundleAssets/music are absent."
exit 0
