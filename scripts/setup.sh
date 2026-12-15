#!/bin/zsh
# Build and install for the logged-in user. No sudo or changes to Gatekeeper.
set -euo pipefail
cd "${0:A:h:h}"
if [[ "$(uname -m)" != arm64 || "$(sw_vers -productVersion | cut -d. -f1)" -lt 26 ]]; then
    echo "Mova requires Apple Silicon and macOS 26 or later." >&2
    exit 1
fi
if [[ "$EUID" == 0 || ! -w /Applications ]]; then
    echo "Run as a signed-in user with write access to /Applications, without sudo." >&2
    exit 1
fi
if pgrep -x Mova >/dev/null; then
    echo "Quit the Mova editor before updating." >&2
    exit 1
fi
xcrun --find swiftc >/dev/null
scripts/app.sh
scripts/build.sh
python3 scripts/initialize.py
scripts/install-app.sh
python3 scripts/service.py install
python3 scripts/service.py status
open /Applications/Mova.app
