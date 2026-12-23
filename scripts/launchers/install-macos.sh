#!/usr/bin/env bash
# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at http://mozilla.org/MPL/2.0/.

set -euo pipefail

usage() {
  echo "Usage: $0 [PATH | --uninstall | -h | --help]"
  echo "  --uninstall  Remove the launcher and keep the Zen Lite profile."
}

if (( $# > 1 )); then
  usage >&2
  exit 2
fi
case "${1:-}" in
  -h|--help) usage; exit 0 ;;
  --uninstall) : "${HOME:?HOME must be set for uninstall}" ;;
  -*) echo "Unknown option: $1" >&2; usage >&2; exit 2 ;;
esac

APP_BUNDLE="$HOME/Applications/Zen Browser Lite.app"
if [[ "${1:-}" == --uninstall ]]; then
  if [[ -e "$APP_BUNDLE" ]]; then
    if [[ -L "$APP_BUNDLE" || ! -f "$APP_BUNDLE/Contents/Info.plist" ]] ||
       ! grep -Fq '<string>io.github.m3lonxd.zen-browser-lite</string>' "$APP_BUNDLE/Contents/Info.plist"; then
      echo "Refusing to remove an unrecognized app: $APP_BUNDLE" >&2
      exit 1
    fi
    contents="$APP_BUNDLE/Contents"
    for dir in "$contents" "$contents/MacOS" "$contents/Resources"; do
      if [[ -L "$dir" ]]; then
        echo "Refusing to uninstall through a symlink: $dir" >&2
        exit 1
      fi
    done
    rm -f "$contents/MacOS/zen-lite" "$contents/Resources/zen-lite.icns" "$contents/Info.plist"
    rmdir "$contents/MacOS" "$contents/Resources" "$contents" "$APP_BUNDLE" 2>/dev/null || true
  fi
  exit 0
fi

TARGET_APP="${1:-}"
if [[ -z "$TARGET_APP" ]]; then
  for candidate in \
    "/Applications/Zen.app" \
    "/Applications/Zen Browser.app" \
    "$HOME/Applications/Zen.app" \
    "$HOME/Applications/Zen Browser.app"; do
    if [[ -d "$candidate" ]]; then
      TARGET_APP="$candidate"
      break
    fi
  done
fi

if [[ -z "$TARGET_APP" || ! -x "$TARGET_APP/Contents/MacOS/zen" ]]; then
  usage >&2
  echo "Could not find a valid Zen.app bundle containing Contents/MacOS/zen." >&2
  exit 1
fi

MACOS_DIR="$APP_BUNDLE/Contents/MacOS"
RES_DIR="$APP_BUNDLE/Contents/Resources"
mkdir -p "$MACOS_DIR" "$RES_DIR"

ICON_NAME="zen-lite.icns"
SOURCE_ICON=""
for icns in \
  "$TARGET_APP/Contents/Resources/firefox.icns" \
  "$TARGET_APP/Contents/Resources/zen.icns"; do
  if [[ -f "$icns" ]]; then
    SOURCE_ICON="$icns"
    break
  fi
done
if [[ -n "$SOURCE_ICON" ]]; then
  cp "$SOURCE_ICON" "$RES_DIR/$ICON_NAME"
fi

VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$TARGET_APP/Contents/Info.plist" 2>/dev/null ||
  defaults read "$TARGET_APP/Contents/Info.plist" CFBundleShortVersionString 2>/dev/null || true)"
if [[ ! "$VERSION" =~ ^[0-9][a-zA-Z0-9.+_-]*$ ]]; then
  VERSION="0.0.0"
fi

cat > "$APP_BUNDLE/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key>
  <string>en</string>
  <key>CFBundleExecutable</key>
  <string>zen-lite</string>
  <key>CFBundleIconFile</key>
  <string>${ICON_NAME}</string>
  <key>CFBundleIdentifier</key>
  <string>io.github.m3lonxd.zen-browser-lite</string>
  <key>CFBundleInfoDictionaryVersion</key>
  <string>6.0</string>
  <key>CFBundleName</key>
  <string>Zen Browser Lite</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>$VERSION</string>
  <key>LSMinimumSystemVersion</key>
  <string>11.0</string>
  <key>NSHighResolutionCapable</key>
  <true/>
</dict>
</plist>
EOF

cat > "$MACOS_DIR/zen-lite" <<EOF
#!/usr/bin/env bash
set -euo pipefail

BIN="${TARGET_APP}/Contents/MacOS/zen"
PROFILE_DIR="\${HOME}/Library/Application Support/Zen Browser Lite/profile"

has_profile_arg=0
for arg in "\$@"; do
  case "\$arg" in
    -P|-p|--profile|-profile|--ProfileManager|-ProfileManager|--profile=*|-P=*|-p=*)
      has_profile_arg=1
      break
      ;;
  esac
done

export MOZ_APP_REMOTINGNAME=zen-lite

if [[ "\$has_profile_arg" -eq 0 ]]; then
  mkdir -p "\$PROFILE_DIR"
  exec "\$BIN" --profile "\$PROFILE_DIR" "\$@"
else
  exec "\$BIN" "\$@"
fi
EOF
chmod +x "$MACOS_DIR/zen-lite"

if command -v xattr >/dev/null 2>&1; then
  xattr -cr "$APP_BUNDLE" 2>/dev/null || true
fi

echo "Installed macOS wrapper app: $APP_BUNDLE"
echo "Uses isolated profile + MOZ_APP_REMOTINGNAME=zen-lite."
