#!/bin/sh
# Installs the libraries package-lock.json pins and copies the files the tool graphics/render loads into its
# vendor/ directory, packs/graphics/tools/render/vendor/, with each library's license. Run it before the pack is
# installed.
set -eu

package=$(cd "$(dirname "$0")" && pwd)
modules="$package/node_modules"
vendor="$package/../../packs/graphics/tools/render/vendor"

npm ci --prefix "$package" --no-audit --no-fund --ignore-scripts
rm -rf "$vendor"
mkdir -p "$vendor/three/build" "$vendor/three/examples" "$vendor/d3" "$vendor/lottie-web" "$vendor/matter-js" "$vendor/lucide-static"
cp "$modules/three/build/three.module.js" "$modules/three/build/three.core.js" "$modules/three/LICENSE" "$vendor/three/build/"
cp -R "$modules/three/examples/jsm" "$vendor/three/examples/jsm"
cp "$modules/d3/dist/d3.min.js" "$modules/d3/LICENSE" "$vendor/d3/"
cp "$modules/lottie-web/build/player/lottie_canvas.min.js" "$modules/lottie-web/LICENSE.md" "$vendor/lottie-web/"
cp "$modules/matter-js/build/matter.min.js" "$modules/matter-js/LICENSE" "$vendor/matter-js/"
cp -R "$modules/lucide-static/icons" "$vendor/lucide-static/icons"
cp "$modules/lucide-static/LICENSE" "$vendor/lucide-static/"
node -e 'const lock = require(process.argv[1]); const names = Object.keys(require(process.argv[2]).dependencies); console.log(JSON.stringify(Object.fromEntries(names.map(name => [name, lock.packages["node_modules/" + name].version])), null, 2))' \
  "$package/package-lock.json" "$package/package.json" > "$vendor/versions.json"
echo "$vendor"
