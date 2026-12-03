#!/bin/sh
# Records the fixtures of the checks of ocr/find-text and tracking/follow again: renders the media of media/ with a
# frames executable and runs each tool on its fixture documents with that frames, which writes what each frames
# command printed into the fixtures. The packs ocr and tracking are built and installed for that frames first
# (source/ocr/build.sh, source/tracking/build.sh, frames install), since the tools run ocr/recognize and
# tracking/track.
#
#   source/tool-support/recording/record.sh /abs/path/to/frames
set -eu

frames=$1
here=$(cd "$(dirname "$0")" && pwd)
source=$here/../..
media=$(mktemp -d)
trap 'rm -r "$media"' EXIT

for name in board screen; do
    "$frames" render "$here/media/$name.json" --at 0 -o "$media/$name.png" > /dev/null
done
for name in moving clip; do
    "$frames" render "$here/media/$name.json" -o "$media/$name.mp4" --progress none > /dev/null
done
"$frames" extract "$media/moving.mp4" "$media/moving-frames" --step frame > /dev/null
"$frames" extract "$media/clip.mp4" "$media/clip-frames" --step 0.5 > /dev/null

python3 "$source/ocr/Tests/tools/find-text/record.py" "$frames" "$media"
python3 "$source/tracking/Tests/tools/follow/record.py" "$frames" "$media"
