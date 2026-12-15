#!/bin/zsh
set -eu
cd "${0:A:h:h}"
./scripts/build.sh
.build/MovaAerialSync --inspect
python3 scripts/service.py install
