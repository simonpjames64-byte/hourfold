#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
build="${BUILD_DIR:-$PWD/build}"
stage=$(mktemp -d "${TMPDIR:-/tmp}/hourfold.XXXXXXXX")
app="$stage/Hourfold.app/Contents"
mkdir -p "$app/MacOS" "$app/Resources" "$build/mod"
if [[ ! -f "$build/zones.bin" ]]; then
  if [[ ! -f "$build/timezones.zip" ]]; then
    curl -fL --retry 2 https://github.com/evansiroky/timezone-boundary-builder/releases/download/2026f/timezones.geojson.zip -o "$build/timezones.zip"
  fi
  python3 mac/boundaries.py "$build/timezones.zip" "$build/zones.tmp"
  mv "$build/zones.tmp" "$build/zones.bin"
fi
cp mac/Info.plist "$app/"
cp "$build/zones.bin" extension/engine.js mac/NOTICE.txt LICENSE "$app/Resources/"
cp mac/Hourfold.icns "$app/Resources/"
# Some upgraded Command Line Tools installations contain a stale duplicate
# SwiftBridging module. Mask it for this compilation only, leaving the SDK intact.
headers="$(xcode-select -p)/usr/include/swift"
extra=()
if grep -qs 'module SwiftBridging' "$headers/module.modulemap" && grep -qs 'module SwiftBridging' "$headers/bridging.modulemap"; then
  : > "$build/empty.modulemap"
  python3 - "$headers" "$build" <<'PYTHON'
import json, sys, os
headers, build = sys.argv[1], os.path.abspath(sys.argv[2])
with open(build+"/overlay.json", "w") as f:
    json.dump({"version":0, "roots":[{"type":"file","name":headers+"/module.modulemap","external-contents":build+"/empty.modulemap"}]}, f)
PYTHON
  extra=(-vfsoverlay "$build/overlay.json" -Xcc -ivfsoverlay -Xcc "$build/overlay.json")
fi
swiftc "${extra[@]}" -whole-module-optimization -O -swift-version 5 -target "$(uname -m)-apple-macosx13.0" -module-cache-path "$build/mod" mac/*.swift -o "$app/MacOS/Hourfold"
# Sign before copying to a folder that may add Finder or sync metadata.
# Use the same identity across updates when one is available. Never silently
# fall back to ad hoc signing if a requested identity is missing.
if [[ -n "${HOURFOLD_SIGN_IDENTITY:-}" ]]; then
  codesign --force --sign "$HOURFOLD_SIGN_IDENTITY" --options runtime --timestamp "$stage/Hourfold.app"
else
  echo "Local build. Recheck Accessibility access after replacing an earlier version." >&2
  codesign --force --sign - "$stage/Hourfold.app"
fi
codesign --verify --strict "$stage/Hourfold.app"
ditto --norsrc --noextattr "$stage/Hourfold.app" "$build/Hourfold.app"
python3 -c 'import shutil,sys; shutil.rmtree(sys.argv[1])' "$stage"
