#!/bin/bash
# Convert fully opaque simulator captures to RGB PNGs without resizing or
# changing a pixel. Run on the downloaded artifacts before App Store upload.
set -euo pipefail
input=${1:?Provide a directory of simulator captures}
output=${2:-build/store-ready}
mkdir -p "$output"
if [[ "$input" -ef "$output" ]]; then
    echo "Use a separate output folder." >&2
    exit 1
fi
if command -v magick >/dev/null; then
    convert_image=(magick)
    compare_image=(magick compare)
else
    convert_image=(convert)
    compare_image=(compare)
fi
for family in iPhone iPad; do
    for screen in 01-Today 02-Library 03-Reader 04-Map 05-Live 06-Compare 07-Letters 08-Widgets 09-LockWidgets; do
        source="$input/$family-$screen.png"
        target="$output/$family-$screen.png"
        if [[ ! -f "$source" ]]; then
            echo "Missing capture $source" >&2
            exit 1
        fi
        if [[ $("${convert_image[@]}" "$source" -format '%[opaque]' info:) != [Tt]rue ]]; then
            echo "Unexpected transparent pixels in $source" >&2
            exit 1
        fi
        "${convert_image[@]}" "$source" -alpha off -depth 8 -strip "PNG24:$target"
        "${compare_image[@]}" -metric AE -channel RGB "$source" "$target" null: 2>&1
        echo " differing pixels in $target"
    done
done
python3 "$(dirname "$0")/check-screenshots.py" "$output"
