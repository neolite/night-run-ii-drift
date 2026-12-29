#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")"
dest="${1:-Night Run II Drift.app}"
if [[ -e "$dest" && ! -f "$dest/Contents/MacOS/NightRun" ]]; then
    echo "Target is occupied: $dest" >&2
    exit 1
fi
stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT
bundle="$stage/Night Run II Drift.app"
mkdir -p "$bundle/Contents/MacOS" "$bundle/Contents/Resources"
odin check .
odin test . -out:"$stage/tests"
odin build . -o:speed -out:"$bundle/Contents/MacOS/NightRun"
cp assets/Info.plist "$bundle/Contents/"
cp assets/*.{bin,wav,metal} "$bundle/Contents/Resources/"
codesign --force --sign - "$bundle"
codesign --verify --deep --strict "$bundle"
"$bundle/Contents/MacOS/NightRun" --test
"$bundle/Contents/MacOS/NightRun" --window-test
ditto "$bundle" "$dest"
