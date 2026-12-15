#!/bin/zsh
set -eu
cd "${0:A:h:h}"
source scripts/backend.sh
probe="$PWD/.build/surface"
if [[ "${1:-}" == --frames ]]; then
    swiftc tests/surface.swift -o "$probe"
    "$probe" "${app:t:r}"
fi
cd "$HOME/Library/Containers/$identifier/Data/Documents"
[[ ! -e frame-power-battery ]] && pmset -g batt |grep -q "'AC Power'" || exit 1
restore() {
 if pmset -g batt|grep -q "'AC Power'" && [[ -f frame-power-battery ]]; then
   unlink frame-power-battery
   notifyutil -p local.frame-power.changed
 fi
}
pid=$(pgrep -x "$extName")
log="$HOME/Library/Logs/Mova/extension.log"
before=$(wc -l <"$log")
trap restore EXIT
touch frame-power-battery
notifyutil -p local.frame-power.changed
if [[ "${1:-}" == --frames ]]; then
    sleep 1
    first=$("$probe" "${app:t:r}" sample)
    sleep 2
    held=$("$probe" "${app:t:r}" sample)
else
    sleep 4
fi
restore
trap - EXIT
sleep 1
[[ "$(pgrep -x "$extName")" == "$pid" ]]
tail -n +$((before+1)) "$log" |grep -E "FramePower|rate="

if [[ "${1:-}" == --frames ]]; then
    resumed=$("$probe" "${app:t:r}" sample)
    printf '%s\n' "$first" "$held" "$resumed"
    python3 -B - "$probe" "$first" "$held" "$resumed" <<'PYTEST'
from pathlib import Path
import sys
sys.path.insert(0, str(Path(sys.argv[1]).parents[1] / "tests"))
from displays import read_frames
first, held, resumed = map(read_frames, sys.argv[2:])
if first != held or held.keys() != resumed.keys():
    sys.exit("Wallpaper windows changed during pause")
if any(held[w] == resumed[w] for w in held):
    sys.exit("A wallpaper did not resume")
PYTEST
fi
