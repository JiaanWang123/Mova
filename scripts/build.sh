#!/bin/zsh
set -eu
cd "${0:A:h:h}"
mkdir -p .build
for target in Power AerialSync; do
    cp "src/$target.swift" .build/main.swift
    xcrun swiftc -Osize -target arm64-apple-macosx26.0 src/Backend.swift .build/main.swift -o ".build/Mova$target"
done
unlink .build/main.swift
