#!/bin/sh
set -eu

project_root=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
test_root=$(mktemp -d)
trap 'rm -rf "$test_root"' EXIT
cp -R "$project_root/src" "$project_root/assets" "$project_root/conf.lua" "$test_root/"
mkdir "$test_root/saves"

for suite in meadow sky_punch sky_punch_aim regression levitation; do
    cp "$project_root/tests/$suite.lua" "$test_root/main.lua"
    XDG_DATA_HOME="$test_root/saves/$suite" "${LOVE_BIN:-love}" "$test_root"
done
