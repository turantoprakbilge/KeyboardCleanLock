#!/bin/zsh
set -euo pipefail

cd "$(dirname "$0")"

bundle="KeyboardCleanLock.app"
target_app="/Applications/KeyboardCleanLock.app"

# Kill any existing instance before replacing
killall KeyboardCleanLock 2>/dev/null || true

mkdir -p "$bundle/Contents/MacOS"
mkdir -p "$bundle/Contents/Resources"

echo "Compiling KeyboardCleanLock with Cocoa, Carbon, ApplicationServices, and CoreGraphics..."
clang -fobjc-arc -O2 \
  -framework Cocoa \
  -framework Carbon \
  -framework ApplicationServices \
  -framework CoreGraphics \
  "Sources/KeyboardCleanLock/main.m" \
  -o "$bundle/Contents/MacOS/KeyboardCleanLock"

echo "Copying bundle resources..."
cp "Resources/Info.plist" "$bundle/Contents/Info.plist"
if [[ -f "Resources/AppIcon.icns" ]]; then
  cp "Resources/AppIcon.icns" "$bundle/Contents/Resources/AppIcon.icns"
fi
if [[ -f "Resources/AppIcon.png" ]]; then
  cp "Resources/AppIcon.png" "$bundle/Contents/Resources/AppIcon.png"
fi

echo -n "APPL????" > "$bundle/Contents/PkgInfo"

echo "Code signing the application bundle with KeyboardCleanLock Developer certificate..."
codesign --force --deep -s "KeyboardCleanLock Developer" "$bundle"

echo "Deploying to $target_app..."
rm -rf "$target_app"
cp -R "$bundle" "$target_app"
codesign --force --deep -s "KeyboardCleanLock Developer" "$target_app"

# Clean up local build bundle so LaunchServices never indexes a duplicate
rm -rf "$bundle"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$target_app"

echo "Successfully built, signed, and deployed $target_app"
