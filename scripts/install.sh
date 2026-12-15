#!/bin/zsh
set -eu
cd "${0:A:h:h}"
[[ -d "$HOME/Applications/Mova.app" && ! -L "$HOME/Applications/Mova.app" ]] || { echo "Run scripts/setup.sh first."; exit 1; }
python3 scripts/initialize.py
./scripts/build.sh
.build/MovaAerialSync --inspect
python3 scripts/service.py install
