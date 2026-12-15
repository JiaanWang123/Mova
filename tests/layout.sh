#!/bin/zsh
set -eu
cd "${0:A:h:h}"
mkdir -p .build
sed '/^@main/,$d' src/App/Mova.swift >.build/Studio.swift
swiftc -sdk "$(xcrun --sdk macosx --show-sdk-path)" -parse-as-library src/Settings.swift src/App/{Library,Gallery,WallpaperStore}.swift .build/Studio.swift tests/Layout.swift -o .build/layout-test
.build/layout-test
