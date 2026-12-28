#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
swift build --disable-automatic-resolution --product Liftlet
bin="$(swift build --show-bin-path)"
mkdir -p .build
stage="$(mktemp -d .build/bundle.XXXXXX)"
trap 'rm -rf "$stage"' EXIT
app="$stage/Liftlet.app/Contents"
mkdir -p "$app/MacOS" "$app/Resources" .build/AppIcon.iconset
swift Tools/Icon.swift
iconutil -c icns .build/AppIcon.iconset -o "$app/Resources/AppIcon.icns"
cp "$bin/Liftlet" "$app/MacOS/Liftlet"
cp LICENSE "$app/Resources/Liftlet-LICENSE.txt"
for dep in Subsurface Scribe swift-syntax; do
    source=".build/checkouts/$dep/LICENSE"
    if [[ "$dep" == swift-syntax ]]; then source="$source.txt"; fi
    cp "$source" "$app/Resources/$dep-LICENSE.txt"
done
cat > "$app/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>Liftlet</string>
<key>CFBundleExecutable</key><string>Liftlet</string>
<key>CFBundleIdentifier</key><string>io.github.flomaxker.Liftlet</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleIconFile</key><string>AppIcon.icns</string>
<key>CFBundleVersion</key><string>11</string>
<key>CFBundleShortVersionString</key><string>0.7.0</string>
<key>LSMinimumSystemVersion</key><string>15.0</string>
<key>LSUIElement</key><true/>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
# Keep personal signing configuration in this checkout only. Let codesign
# fail if the selected certificate is unavailable instead of changing identity.
identity="${LIFTLET_SIGN_IDENTITY:-}"
if [[ -z "$identity" && -e .git ]]; then
    identity="$(git config --local --get liftlet.signIdentity)" || [[ $? == 1 ]]
fi
codesign --force --sign "${identity:--}" "$stage/Liftlet.app"
codesign --verify --strict "$stage/Liftlet.app"
if [[ -e Liftlet.app ]]; then
    mv Liftlet.app ".build/previous-$(basename "$stage").app"
fi
mv "$stage/Liftlet.app" Liftlet.app
echo "Built $PWD/Liftlet.app"
