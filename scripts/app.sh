#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
dep="$HOME/Library/Application Support/Mova/backend/phosphene"
rev=9ecb15285555326b25d76d1d54ee166b3d5b153c
mkdir -p .build "${dep:h}"
if [[ ! -d "$dep/.git" ]]; then
    git init -q "$dep"
fi
if ! git -C "$dep" cat-file -e "$rev^{commit}" 2>/dev/null; then
    git -C "$dep" fetch --depth=1 --no-tags https://github.com/kageroumado/phosphene.git "$rev"
fi
tmp=$(mktemp -d "$HOME/Library/Application Support/Mova/backend/bridge.XXXXXXXX")
trap 'python3 -c "import shutil,sys; shutil.rmtree(sys.argv[1])" "$tmp"' EXIT
git -C "$dep" archive "$rev" PhospheneExtension LICENSE | tar xf - -C "$tmp"
bridge="$tmp/PhospheneExtension"
python3 scripts/bridge.py "$bridge" "$tmp"
bundle="$PWD/.build/Mova.app/Contents"
host="$PWD/.build/MovaProvider.app/Contents"
ext="$host/Extensions/MovaWallpaper.appex/Contents"
mkdir -p "$host/MacOS" "$ext/MacOS" "$bundle/MacOS" "$bundle/Resources" "$ext/Resources"
cmp "$tmp/LICENSE" docs/Phosphene-LICENSE.txt
cp LICENSE "$bundle/Resources/Mova-LICENSE"
cp "$tmp/LICENSE" "$ext/Resources/Phosphene-LICENSE"
flags=(-Osize -sdk "$(xcrun --sdk macosx --show-sdk-path)" -target arm64-apple-macosx26.0 -parse-as-library)
swiftc "${flags[@]}" -application-extension -Xlinker -e -Xlinker _NSExtensionMain \
 -module-name MovaWallpaper -import-objc-header "$bridge/WallpaperExtension-Bridging-Header.h" \
 "$bridge"/{CallerValidation,RuntimeHelpers,CodableShims,SettingsPush,WallpaperIDProbe}.swift "$tmp/Adapter.swift" src/Settings.swift src/Wallpaper/*.swift -o "$ext/MacOS/MovaWallpaper"
mkdir -p "$tmp/Mova.iconset"
swift scripts/icon.swift "$tmp/Mova.iconset"
iconutil -c icns "$tmp/Mova.iconset" -o "$bundle/Resources/Mova.icns"
python3 scripts/bundle.py "$bundle" "$ext" "$tmp" "$host"
codesign --force --sign - --entitlements "$tmp/sandbox.plist" "${ext:h}"
swiftc "${flags[@]}" src/WallpaperHost.swift -o "$host/MacOS/MovaProvider"
codesign --force --sign - "${host:h}"
codesign --verify --deep --strict "${host:h}"
swiftc "${flags[@]}" -module-name Mova src/Settings.swift src/App/*.swift -o "$bundle/MacOS/Mova"
codesign --force --sign - "${bundle:h}"
codesign --verify --deep --strict "${bundle:h}"
