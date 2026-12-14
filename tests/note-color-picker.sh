#!/bin/sh
set -eu
repo=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
# Isolate the model from source/import.hx, which imports the entire game.
tmp=$(mktemp -d)
trap 'rm -f -- "$tmp/options/NoteColorPicker.hx" "$tmp/NoteColorPickerTest.hx"; rmdir -- "$tmp/options" "$tmp"' EXIT
mkdir "$tmp/options"
cp "$repo/source/options/NoteColorPicker.hx" "$tmp/options/"
cp "$repo/tests/NoteColorPickerTest.hx" "$tmp/"
haxe -cp "$tmp" -main NoteColorPickerTest --interp
