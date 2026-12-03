#!/bin/sh
# Builds the tool recognize for release and copies it into the tool's directory of the pack ocr,
# packs/ocr/tools/recognize/, where the pack's tool.json names it, and copies the module the tool find-text imports,
# source/tool-support/python/tool_support.py, beside it in packs/ocr/tools/find-text/. Run it before the pack is
# installed.
set -eu

package=$(cd "$(dirname "$0")" && pwd)
tool="$package/../../packs/ocr/tools/recognize"
find_text="$package/../../packs/ocr/tools/find-text"

swift build --package-path "$package" -c release --product recognize
cp "$(swift build --package-path "$package" -c release --show-bin-path)/recognize" "$tool/recognize"
cp "$package/../tool-support/python/tool_support.py" "$find_text/tool_support.py"
echo "$tool/recognize"
echo "$find_text/tool_support.py"
