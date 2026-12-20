#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"

DEST_IMAGES="${PROJECT_DIR}/BundleAssets/images"
DEST_SOUND="${PROJECT_DIR}/BundleAssets/sound"
DEST_MUSIC="${PROJECT_DIR}/BundleAssets/music"

mkdir -p "${DEST_IMAGES}" "${DEST_SOUND}" "${DEST_MUSIC}"

# Locate an optional local asset pack via CANABALT_DATA_DIR or sibling checkout.
# Proprietary assets are NEVER committed to this repository; without them, Verge
# still generates and builds using procedural fallback textures.
DATA_DIR="${CANABALT_DATA_DIR:-}"
if [[ -z "${DATA_DIR}" ]]; then
  for candidate in \
    "${PROJECT_DIR}/../canabalt-ios/data" \
    "${HOME}/orca/workspaces/canabalt-ios/main/data"
  do
    if [[ -d "${candidate}/images/raw" ]]; then
      DATA_DIR="${candidate}"
      break
    fi
  done
fi

if [[ -z "${DATA_DIR}" || ! -d "${DATA_DIR}/images/raw" ]]; then
  echo "note: no local asset directory found (set CANABALT_DATA_DIR=/path/to/data to sync optional local assets)."
  echo "note: Verge will build with empty BundleAssets/ folders and procedural fallback graphics."
  exit 0
fi

SRC_IMAGES="${DATA_DIR}/images/raw"
SRC_SOUND="${DATA_DIR}/sound"
SRC_MUSIC="${DATA_DIR}/music"

cp -f "${SRC_IMAGES}"/*.png "${DEST_IMAGES}/"
if [[ -d "${SRC_SOUND}" ]]; then
  cp -f "${SRC_SOUND}"/*.caf "${DEST_SOUND}/"
fi
if [[ -d "${SRC_MUSIC}" ]]; then
  cp -f "${SRC_MUSIC}"/*.mp3 "${DEST_MUSIC}/"
fi

IMAGE_COUNT="$(find "${DEST_IMAGES}" -maxdepth 1 -name '*.png' | wc -l | tr -d ' ')"
SOUND_COUNT="$(find "${DEST_SOUND}" -maxdepth 1 -name '*.caf' | wc -l | tr -d ' ')"
MUSIC_COUNT="$(find "${DEST_MUSIC}" -maxdepth 1 -name '*.mp3' | wc -l | tr -d ' ')"

echo "Synced local assets from ${DATA_DIR} into ${PROJECT_DIR}/BundleAssets:"
echo "  images: ${IMAGE_COUNT} .png files"
echo "  sound:  ${SOUND_COUNT} .caf files"
echo "  music:  ${MUSIC_COUNT} .mp3 files"
