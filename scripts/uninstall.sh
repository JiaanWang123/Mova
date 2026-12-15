#!/bin/zsh
set -eu
cd "${0:A:h:h}"
exec python3 -B scripts/bundles.py --uninstall
