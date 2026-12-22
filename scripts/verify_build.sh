#!/usr/bin/env bash
# Build Verge for the iOS Simulator, install and launch it, and capture screenshots.
#
# Usage:
#   scripts/verify_build.sh                 # build + launch + menu screenshot
#   scripts/verify_build.sh --shots 3       # take 3 screenshots, 1s apart
#   scripts/verify_build.sh --build-only    # compile only
#   SIM_NAME="iPhone 16 Pro" scripts/verify_build.sh
#
# Output: prints BUILD status and the screenshot paths (under /tmp/verge-verify).
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
SIM_NAME="${SIM_NAME:-iPhone 17 Pro}"
SIM_ID="${SIM_ID:-}"
DESTINATION="platform=iOS Simulator,name=${SIM_NAME}"
if [[ -n "${SIM_ID}" ]]; then
  DESTINATION="platform=iOS Simulator,id=${SIM_ID}"
fi
BUNDLE_ID="net.hyperpurity.offtheclock"
OUT_DIR="${OUT_DIR:-/tmp/verge-verify}"
SHOTS=1
BUILD_ONLY=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --shots) SHOTS="$2"; shift 2 ;;
    --build-only) BUILD_ONLY=1; shift ;;
    *) echo "unknown arg: $1" >&2; exit 2 ;;
  esac
done

cd "${PROJECT_DIR}"
mkdir -p "${OUT_DIR}"
LOG="${OUT_DIR}/build.log"

echo "==> xcodegen generate"
xcodegen generate >/dev/null

echo "==> xcodebuild (simulator: ${SIM_NAME})"
if ! xcodebuild -project Verge.xcodeproj \
  -scheme Verge \
  -configuration Debug \
  -destination "${DESTINATION}" \
  -derivedDataPath DerivedData \
  -jobs 2 \
  CODE_SIGNING_ALLOWED=NO \
  build >"${LOG}" 2>&1; then
  echo "BUILD FAILED — errors:"
  grep -E "error:" "${LOG}" | sort -u | head -40
  echo "full log: ${LOG}"
  exit 1
fi
WARN_COUNT="$(grep -cE 'warning:' "${LOG}" || true)"
echo "BUILD SUCCEEDED (${WARN_COUNT} warning lines, log: ${LOG})"

if [[ "${BUILD_ONLY}" == "1" ]]; then
  exit 0
fi

APP="${PROJECT_DIR}/DerivedData/Build/Products/Debug-iphonesimulator/Verge.app"
if [[ ! -d "${APP}" ]]; then
  echo "error: built app not found at ${APP}" >&2
  exit 1
fi

# Several devices can share a name across runtimes; prefer one that is already booted.
extract_id() { sed -E 's/.*\(([0-9A-F-]{36})\).*/\1/'; }
if [[ -z "${SIM_ID}" ]]; then
  SIM_ID="$(xcrun simctl list devices booted | grep -F "${SIM_NAME} (" | head -1 | extract_id)"
fi
if [[ -z "${SIM_ID}" ]]; then
  SIM_ID="$(xcrun simctl list devices available | grep -F "${SIM_NAME} (" | head -1 | extract_id)"
fi
if [[ -z "${SIM_ID}" ]]; then
  echo "error: simulator '${SIM_NAME}' not found" >&2
  exit 1
fi

if ! xcrun simctl list devices booted | grep -q "${SIM_ID}"; then
  echo "==> booting ${SIM_NAME}"
  xcrun simctl boot "${SIM_ID}"
  xcrun simctl bootstatus "${SIM_ID}" -b >/dev/null
fi

echo "==> install + launch"
xcrun simctl terminate "${SIM_ID}" "${BUNDLE_ID}" >/dev/null 2>&1 || true
xcrun simctl install "${SIM_ID}" "${APP}"
xcrun simctl launch "${SIM_ID}" "${BUNDLE_ID}" >/dev/null
sleep 3

STAMP="$(date +%Y%m%d-%H%M%S)"
for ((i = 1; i <= SHOTS; i++)); do
  SHOT="${OUT_DIR}/shot-${STAMP}-${i}.png"
  xcrun simctl io "${SIM_ID}" screenshot "${SHOT}" >/dev/null 2>&1
  echo "screenshot: ${SHOT}"
  [[ $i -lt $SHOTS ]] && sleep 1
done

echo "SIM_ID=${SIM_ID}"
