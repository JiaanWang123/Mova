#!/bin/zsh
set -eu
cd "${0:A:h:h}"
[[ "${1:-}" == --switch ]] && pmset -g batt | grep -q "'AC Power'" || exit 1
mkdir -p .build
swiftc -sdk "$(xcrun --sdk macosx --show-sdk-path)" -parse-as-library \
    src/Settings.swift src/App/Library.swift src/App/Gallery.swift src/App/WallpaperStore.swift tests/Native.swift -o .build/native-test
.build/native-test --switch
python3 tests/ownership.py
