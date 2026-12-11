#!/bin/bash
set -eu
cd "$(dirname "$0")"
app="$PWD/build/访达智能.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
swiftc -O Sources/*.swift -o "$app/Contents/MacOS/FinderLLM"
cp Resources/Info.plist "$app/Contents/"
iconset="$PWD/build/AppIcon.iconset"
mkdir -p "$iconset"
sips -s format png Resources/AppIcon.svg --out "$PWD/build/AppIcon.png" >/dev/null
for size in 16 32 128 256 512; do
    for scale in 1 2; do
        suffix=""
        if [[ "$scale" == 2 ]]; then suffix="@2x"; fi
        sips -z "$((size * scale))" "$((size * scale))" "$PWD/build/AppIcon.png" \
            --out "$iconset/icon_${size}x${size}${suffix}.png" >/dev/null
    done
done
iconutil -c icns "$iconset" -o "$app/Contents/Resources/AppIcon.icns"
cp Resources/selection.applescript Resources/summarize.py Resources/model_catalog.py "$app/Contents/Resources/"
codesign --force --sign - "$app"
echo "$app"
