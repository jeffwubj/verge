#!/usr/bin/env bash
# Capture clean, alpha-free App Store Connect screenshots across ALL 6 shipped languages
# for both iPhone 6.9" landscape (2868x1320) and iPad 13" landscape (2752x2064).
#
# Also captures IAP review screenshots for City Pack.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
VERSION="${1:-0.0.4}"
OUT="${ROOT}/release/${VERSION}"
APP="${ROOT}/DerivedData/Build/Products/Debug-iphonesimulator/Verge.app"
BUNDLE="net.hyperpurity.offtheclock"

IPHONE_ID="${IPHONE_ID:-3B67A24B-0201-4078-BD36-8313904D2D44}" # iPhone 17 Pro Max (2868x1320 landscape)
IPAD_ID="${IPAD_ID:-A9CDE57E-84ED-4446-BDC4-08875DB1C583}"     # iPad Pro 13-inch (M5) (2752x2064 landscape)

# Map launch flag -> App Store Connect folder name
LANG_MAP=(
  "en:en"
  "zh:zh-Hans"
  "ja:ja"
  "ko:ko"
  "fr:fr"
  "es:es"
)

if [[ ! -d "${APP}" ]]; then
  echo "error: ${APP} not found. Build Verge first." >&2
  exit 1
fi

boot_and_install() {
  local sim_id="$1"
  local label="$2"
  if ! xcrun simctl list devices booted | grep -q "${sim_id}"; then
    echo "==> booting ${label} (${sim_id})"
    xcrun simctl boot "${sim_id}"
    xcrun simctl bootstatus "${sim_id}" -b >/dev/null
  fi
  echo "==> installing Verge.app on ${label}"
  xcrun simctl install "${sim_id}" "${APP}"
}

capture_one() {
  local sim_id="$1"
  local out_path="$2"
  local expected_w="$3"
  local expected_h="$4"
  shift 4

  mkdir -p "$(dirname "${out_path}")"
  local tmp_png="${out_path}.tmp.png"

  local attempt=1
  while [[ $attempt -le 2 ]]; do
    xcrun simctl terminate "${sim_id}" "${BUNDLE}" >/dev/null 2>&1 || true
    xcrun simctl launch "${sim_id}" "${BUNDLE}" --hide-perf "$@" >/dev/null
    sleep 5.2
    xcrun simctl io "${sim_id}" screenshot "${tmp_png}" >/dev/null 2>&1

    # Convert to opaque RGB, verify orientation, size, and non-blank content.
    if python3 - "$tmp_png" "$out_path" "$expected_w" "$expected_h" <<'PYEOF'
import sys
from PIL import Image, ImageStat

src_path, dst_path, ew, eh = sys.argv[1], sys.argv[2], int(sys.argv[3]), int(sys.argv[4])
img = Image.open(src_path).convert("RGB")
w, h = img.size
# If simulator emitted portrait despite landscape app, rotate to landscape safely.
if h > w and ew > eh:
    img = img.rotate(90, expand=True)
    w, h = img.size

# Check that image isn't just the blank launch gradient (low horizontal variance across center strip).
mid = img.crop((int(w * 0.15), int(h * 0.35), int(w * 0.85), int(h * 0.65)))
stat = ImageStat.Stat(mid)
std_sum = sum(stat.stddev)
if std_sum < 42:
    print(f"WARN: low variance ({std_sum:.1f}), likely still on launch screen", file=sys.stderr)
    sys.exit(2)

if (w, h) != (ew, eh):
    img = img.resize((ew, eh), Image.Resampling.LANCZOS)

img.save(dst_path, format="PNG", dpi=(72, 72), optimize=True)
print(f"ok {dst_path} ({ew}x{eh} RGB, std={std_sum:.1f})")
PYEOF
    then
      rm -f "${tmp_png}"
      return 0
    fi
    attempt=$((attempt + 1))
  done

  rm -f "${tmp_png}"
  echo "FAILED: ${out_path}" >&2
  return 1
}

capture_device_set() {
  local sim_id="$1"
  local device_label="$2"
  local folder="$3"
  local ew="$4"
  local eh="$5"

  boot_and_install "${sim_id}" "${device_label}"

  # IAP review screenshot (English paywall inside the app)
  if [[ "${folder}" == "iphone-6.9-landscape" ]]; then
    capture_one "${sim_id}" "${OUT}/iap/city-pack-review-iphone-${ew}x${eh}.png" "${ew}" "${eh}" \
      --language=en --show-city-pack
  else
    capture_one "${sim_id}" "${OUT}/iap/city-pack-review-ipad-${ew}x${eh}.png" "${ew}" "${eh}" \
      --language=en --show-city-pack
  fi

  # Localized App Store screenshots for EVERY shipped language (English first!)
  for entry in "${LANG_MAP[@]}"; do
    local flag="${entry%%:*}"
    local dir="${entry##*:}"
    local base="${OUT}/screenshots/${dir}/${folder}"
    echo "==> [${device_label}] language=${dir}"
    capture_one "${sim_id}" "${base}/01-title-newyork.png"          "${ew}" "${eh}" --language="${flag}" --city newYork --theme sunny
    capture_one "${sim_id}" "${base}/02-action-surge.png"           "${ew}" "${eh}" --language="${flag}" --city newYork --theme sunny --autostart --surge=75
    capture_one "${sim_id}" "${base}/03-action-night-flight.png"    "${ew}" "${eh}" --language="${flag}" --city newYork --theme night --autostart --flight-demo
    capture_one "${sim_id}" "${base}/04-missions-achievements.png"  "${ew}" "${eh}" --language="${flag}" --city newYork --theme sunny --show-drawer
    capture_one "${sim_id}" "${base}/05-cosmetic-shop.png"          "${ew}" "${eh}" --language="${flag}" --city newYork --theme sunny --show-drawer --shop
    capture_one "${sim_id}" "${base}/06-payslip-gameover.png"       "${ew}" "${eh}" --language="${flag}" --city newYork --theme sunny --game-over-demo=1284
  done
}

# Support capturing only one device via env ONLY=iphone|ipad
ONLY="${ONLY:-all}"
if [[ "${ONLY}" == "all" || "${ONLY}" == "iphone" ]]; then
  capture_device_set "${IPHONE_ID}" "iPhone 17 Pro Max" "iphone-6.9-landscape" 2868 1320
fi
if [[ "${ONLY}" == "all" || "${ONLY}" == "ipad" ]]; then
  capture_device_set "${IPAD_ID}" "iPad Pro 13-inch (M5)" "ipad-13-landscape" 2752 2064
fi

echo "==> All release screenshots captured under ${OUT}"
