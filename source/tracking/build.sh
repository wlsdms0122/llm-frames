#!/bin/sh
# Builds the tool tracking/track in release and puts its executable in the pack, at packs/tracking/tools/track/track,
# where the pack's tool.json names it, and puts the module the tool tracking/follow imports,
# source/tool-support/python/tool_support.py, beside it at packs/tracking/tools/follow/tool_support.py. The pack is
# installed after this has run.
set -eu

package=$(cd "$(dirname "$0")" && pwd)
tool="$package/../../packs/tracking/tools/track"
follow="$package/../../packs/tracking/tools/follow"

swift build --package-path "$package" --configuration release --product track
cp "$(swift build --package-path "$package" --configuration release --show-bin-path)/track" "$tool/track"
cp "$package/../tool-support/python/tool_support.py" "$follow/tool_support.py"
echo "$tool/track"
echo "$follow/tool_support.py"
