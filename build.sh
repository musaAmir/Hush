#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
NAME="Hush"
MODE="${1:-native}"
case "$MODE" in native) ARCHITECTURES=("$(uname -m)");; universal) ARCHITECTURES=(arm64 x86_64);; *) echo "Usage: ./build.sh [native|universal]"; exit 2;; esac
mkdir -p build
STAGING="$(mktemp -d "$PWD/build/.bundle.XXXXXX")"
trap 'rm -rf "$STAGING"' EXIT
APP="$STAGING/$NAME.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp Resources/Info.plist "$APP/Contents/Info.plist"
# The Xcode SwiftPM backend currently records the deployment target as the SDK
# version. Native SwiftPM links the installed SDK, enabling modern AppKit styling.
BINS=()
INPUTS=()
for ARCH in "${ARCHITECTURES[@]}"; do
  swift build --build-system native -c release --arch "$ARCH" --scratch-path "build/spm-$ARCH"
  BIN="$(swift build --build-system native -c release --arch "$ARCH" --scratch-path "build/spm-$ARCH" --show-bin-path)"
  BINS+=("$BIN")
  SLICE="$STAGING/$NAME-$ARCH"
  cp "$BIN/$NAME" "$SLICE"
  # Keep the system Swift runtime and the bundle's relative Frameworks path.
  # SwiftPM can add absolute toolchain paths that fail Apple's distribution checks.
  RPATHS="$(otool -l "$SLICE" | awk '
    $1 == "cmd" { rpath = ($2 == "LC_RPATH") }
    rpath && $1 == "path" {
      sub(/^[[:space:]]*path /, "")
      sub(/ \(offset [0-9]+\)$/, "")
      if ($0 ~ /^\// && $0 !~ /^\/(usr\/lib|System\/Library)\//) print
    }
  ')"
  while IFS= read -r RPATH; do
    if [[ -n "$RPATH" ]]; then install_name_tool -delete_rpath "$RPATH" "$SLICE"; fi
  done <<< "$RPATHS"
  INPUTS+=("$SLICE")
done
lipo -create "${INPUTS[@]}" -output "$APP/Contents/MacOS/$NAME"
strip -x "$APP/Contents/MacOS/$NAME"
# Sparkle's universal framework keeps its own signature; the app is signed around it.
mkdir -p "$APP/Contents/Frameworks"
ditto "build/spm-${ARCHITECTURES[0]}/artifacts/sparkle/Sparkle/Sparkle.xcframework/macos-arm64_x86_64/Sparkle.framework" "$APP/Contents/Frameworks/Sparkle.framework"
if [[ "$NAME" == UniCopy ]]; then
  mkdir -p "$APP/Contents/Helpers"
  INPUTS=()
  for BIN in "${BINS[@]}"; do INPUTS+=("$BIN/UniCopyOCR"); done
  lipo -create "${INPUTS[@]}" -output "$APP/Contents/Helpers/UniCopyOCR"
  strip -x "$APP/Contents/Helpers/UniCopyOCR"
  codesign --force --sign - --timestamp=none "$APP/Contents/Helpers/UniCopyOCR"
fi
swift scripts/make-icon.swift "$NAME" "$APP/Contents/Resources/AppIcon.icns"
# A stable certificate keeps Accessibility approval across rebuilds and updates.
# Ad-hoc signing changes the app's identity on every build.
IDENTITY="${HUSH_SIGN_IDENTITY:-Hush Signing}"
if security find-certificate -c "$IDENTITY" >/dev/null 2>&1; then SIGNED="signed by $IDENTITY"
else echo "warning: \"$IDENTITY\" certificate not found; signing ad-hoc." >&2; IDENTITY="-"; SIGNED="ad-hoc signed"; fi
codesign --force --sign "$IDENTITY" --timestamp=none "$APP"
codesign --verify --deep --strict "$APP"
# Replace only this script's build output.
rm -rf "build/$NAME.app"
mv "$APP" "build/$NAME.app"
echo "Built $PWD/build/$NAME.app ($MODE; $SIGNED, not notarized)"
