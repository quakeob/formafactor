#!/usr/bin/env bash
set -euo pipefail
# pgrep/pkill fail under some locales (C.UTF-8), which left the old app running.
export LC_ALL=C

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# PLATE_APP_DIR builds the signed bundle somewhere else (staging for remote installs, see
# install-app-remote.sh); PLATE_NO_LAUNCH=1 skips the ~/bin link and the restart.
APP_DIR="${PLATE_APP_DIR:-${HOME}/Applications/Plate.app}"
CONTENTS_DIR="${APP_DIR}/Contents"
MACOS_DIR="${CONTENTS_DIR}/MacOS"
RESOURCES_DIR="${CONTENTS_DIR}/Resources"
FRAMEWORKS_DIR="${CONTENTS_DIR}/Frameworks"
# Signed with your own Developer ID when PLATE_SIGN_ID names one in the keychain; otherwise
# ad hoc, which runs fine on this Mac.
SIGN_ID="${PLATE_SIGN_ID:-}"

cd "${REPO_DIR}"
taskpolicy -c utility cargo build -j 3

mkdir -p "${MACOS_DIR}" "${RESOURCES_DIR}" "${FRAMEWORKS_DIR}" "${HOME}/bin"

rm -f "${MACOS_DIR}/plate" "${MACOS_DIR}/plate-helper"
cp -f "${REPO_DIR}/target/debug/plate" "${MACOS_DIR}/plate"
cp -f "${REPO_DIR}/target/debug/plate-helper" "${MACOS_DIR}/plate-helper"
chmod +x "${MACOS_DIR}/plate" "${MACOS_DIR}/plate-helper"

if [[ -f "${REPO_DIR}/assets/Plate.icns" ]]; then
  cp -f "${REPO_DIR}/assets/Plate.icns" "${RESOURCES_DIR}/Plate.icns"
fi

# No Sparkle until Plate publishes its own update feed. Update by pulling and running this again.
rm -rf "${FRAMEWORKS_DIR}/Sparkle.framework"

cat > "${CONTENTS_DIR}/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key>
  <string>plate</string>
  <key>CFBundleIconFile</key>
  <string>Plate</string>
  <key>CFBundleIdentifier</key>
  <string>dev.quakeob.plate</string>
  <key>CFBundleInfoDictionaryVersion</key>
  <string>6.0</string>
  <key>CFBundleName</key>
  <string>Plate</string>
  <key>CFBundleDisplayName</key>
  <string>Plate</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>0.1.0</string>
  <key>CFBundleVersion</key>
  <string>1</string>
  <key>LSMinimumSystemVersion</key>
  <string>15.0</string>
  <key>LSUIElement</key>
  <true/>
  <key>NSHighResolutionCapable</key>
  <true/>
  <key>NSScreenCaptureUsageDescription</key>
  <string>Plate captures your screen to build annotated agent bundles.</string>
  <key>NSMicrophoneUsageDescription</key>
  <string>Plate records your voice to align transcripts with keyframes.</string>
  <key>NSCameraUsageDescription</key>
  <string>Plate mirrors and records a cabled iPhone's screen.</string>
  <key>NSSpeechRecognitionUsageDescription</key>
  <string>Plate transcribes your narration on this Mac.</string>
  <key>NSAppleEventsUsageDescription</key>
  <string>Plate reads the address of the browser tab you captured, to send a capture of a dev site to its project's session.</string>
  <key>CFBundleURLTypes</key>
  <array>
    <dict>
      <key>CFBundleURLName</key>
      <string>dev.quakeob.plate</string>
      <key>CFBundleURLSchemes</key>
      <array>
        <string>plate</string>
      </array>
    </dict>
  </array>
</dict>
</plist>
PLIST

if [[ -n "${SIGN_ID}" ]] && security find-identity -v -p codesigning 2>/dev/null | grep -q "${SIGN_ID}"; then
  IDENTITY="${SIGN_ID}"
else
  IDENTITY="-"
fi
if [[ -d "${FRAMEWORKS_DIR}/Sparkle.framework/Versions/B" ]]; then
  SPARKLE_VER="${FRAMEWORKS_DIR}/Sparkle.framework/Versions/B"
  codesign --force --sign "${IDENTITY}" "${SPARKLE_VER}/XPCServices/Installer.xpc"
  codesign --force --sign "${IDENTITY}" --preserve-metadata=entitlements "${SPARKLE_VER}/XPCServices/Downloader.xpc"
  codesign --force --sign "${IDENTITY}" "${SPARKLE_VER}/Autoupdate"
  codesign --force --sign "${IDENTITY}" "${SPARKLE_VER}/Updater.app"
  codesign --force --sign "${IDENTITY}" "${FRAMEWORKS_DIR}/Sparkle.framework"
fi
codesign --force --sign "${IDENTITY}" --identifier "dev.quakeob.plate.helper" "${MACOS_DIR}/plate-helper"
codesign --force --sign "${IDENTITY}" --identifier "dev.quakeob.plate" "${APP_DIR}"

if [[ "${PLATE_NO_LAUNCH:-0}" == "1" ]]; then
  exit 0
fi

ln -sf "${MACOS_DIR}/plate" "${HOME}/bin/plate"

plate_running() {
  local status=0
  pgrep -f "Plate.app/Contents/MacOS/plate" >/dev/null || status=$?
  case "${status}" in
    0) return 0 ;;
    1) return 1 ;;
    *) echo "pgrep failed (exit ${status}); can't tell whether the old Plate stopped" >&2; exit 1 ;;
  esac
}

pkill -f "Plate.app/Contents/MacOS/plate" 2>/dev/null || true
pkill -f "target/debug/plate" 2>/dev/null || true
for _ in {1..40}; do
  plate_running || break
  sleep 0.05
done
if plate_running; then
  pgrep -fl "Plate.app/Contents/MacOS/plate" >&2 || true
  echo "the old Plate is still running; quit it and run this again" >&2
  exit 1
fi
open -a "${APP_DIR}" || (sleep 0.3 && open -n -a "${APP_DIR}")
sleep 0.3
pgrep -fl "Plate.app/Contents/MacOS/plate"
