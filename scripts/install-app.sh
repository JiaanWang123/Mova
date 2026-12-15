#!/bin/zsh
set -eu
cd "${0:A:h:h}"
base="$HOME/Library/Application Support/Mova"
ui=/Applications/Mova.app
provider=/Applications/MovaProvider.app
register=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
for name in Mova MovaProvider; do
    codesign --verify --deep --strict ".build/$name.app"
done
if [[ "${1:-}" != --provider-only ]] && pgrep -x Mova >/dev/null; then echo "Close Mova before updating."; exit 1; fi
if [[ -d "$ui" ]]; then
    [[ "$(plutil -extract CFBundleIdentifier raw "$ui/Contents/Info.plist")" == local.mova.studio ]]
fi
if [[ -d "$provider" ]]; then
    [[ "$(plutil -extract CFBundleIdentifier raw "$provider/Contents/Info.plist")" == local.mova.app ]]
fi
mkdir -p "$base/backups"
old=$(mktemp -d "$base/backups/native.XXXXXXXX")
echo "Backup: $old"
swapBundle() {
    local target="$1" name="$2"
    ditto ".build/${target:t}" "$old/$name.new"
    codesign --verify --deep --strict "$old/$name.new"
    if [[ -d "$target" ]]; then mv "$target" "$old/$name"; fi
    mv "$old/$name.new" "$target" || { [[ ! -d "$old/$name" ]] || mv "$old/$name" "$target"; return 1; }
}
activateProvider() {
    open -gj "$provider" || return 1
    sleep 4
    pluginkit -e use -i local.mova.app.wallpaper || return 1
    pluginkit -m -A -v -i local.mova.app.wallpaper | grep -F "$provider/" || return 1
    # Refresh the renderer only when the installed provider owns the desktop.
    local store="$HOME/Library/Application Support/com.apple.wallpaper/Store/Index.plist"
    if [[ "$(plutil -extract AllSpacesAndDisplays.Desktop.Content.Choices.0.Provider raw "$store" 2>/dev/null)" == local.mova.app.wallpaper ]]; then
        killall -u "$USER" WallpaperAgent || return 1
        sleep 4
        python3 tests/ownership.py || return 1
    fi
}
if [[ "${1:-}" != --provider-only ]]; then
    swapBundle "$ui" studio
    "$register" -f "$ui"
fi
if [[ "${1:-}" == --studio-only ]]; then exit 0; fi
swapBundle "$provider" provider
if ! activateProvider; then
    if [[ -d "$old/provider" ]]; then
        mv "$provider" "$old/failed"
        mv "$old/provider" "$provider"
        activateProvider
    fi
    exit 1
fi
