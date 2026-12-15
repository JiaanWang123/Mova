#!/bin/zsh
set -eu
cd "${0:A:h:h}"
python3 scripts/service.py status
.build/MovaAerialSync --inspect
.build/MovaPower --display-test
