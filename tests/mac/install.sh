#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
godot="$HOME/Library/Application Support/TunShiTianDi2.Godot/Godot.app/Contents/MacOS/Godot"
target="$HOME/Applications/吞食天地Ⅱ·伐吴实测.app"
test -x "$godot"
mkdir -p "$HOME/Applications"
stage=$(mktemp -d "$HOME/Applications/.wu-test.XXXXXX")
app="$stage/Playtest.app"
project="$app/Contents/Resources/source"
mkdir -p "$app/Contents/MacOS" "$project/tests"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>Playtest</string>
<key>CFBundleIdentifier</key><string>local.fc2.wu.playtest</string>
<key>CFBundleName</key><string>伐吴实测</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
swiftc tests/mac/Playtest.swift -o "$app/Contents/MacOS/Playtest"
cp -R game data assets LICENSE THIRD_PARTY.md licenses default_bus_layout.tres project.godot "$project/"
cp tests/east{,_demo}.gd{,.uid} "$project/tests/"
printf '[application]\nconfig/use_custom_user_dir=true\nconfig/custom_user_dir_name="FC2-Wu-Playtest"\n' > "$project/override.cfg"
"$godot" --headless --path "$project" --import
codesign --force --sign - "$app"
for scene in start fan xiangyang retake gate palace luoyang play; do
  "$app/Contents/MacOS/Playtest" --check "$scene"
done
codesign --verify --strict "$app"
if [[ -e "$target" ]]; then
  mv "$target" "$stage/Previous.app"
  echo "上次实测版位于 $stage/Previous.app"
fi
mv "$app" "$target" || { if [[ -d "$stage/Previous.app" ]]; then mv "$stage/Previous.app" "$target"; fi; exit 1; }
rmdir "$stage" 2>/dev/null || true
echo "$target"
