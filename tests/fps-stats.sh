#!/bin/sh
set -eu
repo=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
# Isolate the pure stats class from source/import.hx, which imports the whole game.
tmp=$(mktemp -d)
trap 'rm -f -- "$tmp/debug/FpsStats.hx" "$tmp/FpsStatsTest.hx"; rmdir -- "$tmp/debug" "$tmp"' EXIT
mkdir "$tmp/debug"
cp "$repo/source/debug/FpsStats.hx" "$tmp/debug/"
cp "$repo/tests/FpsStatsTest.hx" "$tmp/"
haxe -cp "$tmp" -main FpsStatsTest --interp
