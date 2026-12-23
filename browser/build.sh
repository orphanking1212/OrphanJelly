#!/bin/bash
# Makes dist-browser/: the full app, the TV app and the helper, ready to zip.
set -e
cd "$(dirname "$0")/.."
cp browser/bootstrap.js web/flutter_bootstrap.js
nice flutter build web --release --no-web-resources-cdn --no-wasm-dry-run
[ -d tv/node_modules ] || (cd tv && npm ci)
(cd tv && node build.mjs)
O=dist-browser; rm -rf $O; mkdir -p $O/orphanjelly
cp -r build/web $O/orphanjelly/app; cp -r tv/dist/browser $O/orphanjelly/tv
cp browser/index.html $O/orphanjelly/; echo '{}' > $O/orphanjelly/helper.json
cp browser/docker-compose.yml browser/start.sh $O/; cat docs/install/{browser,first-start,seerr}.md > $O/README.txt
A=$O/orphanjelly/app
sed -i 's|<base href="[^"]*">|<base href="./">|' $A/index.html
rm -rf $A/canvaskit/*.symbols $A/canvaskit/*/*.symbols $A/canvaskit/skwasm* $A/canvaskit/wimp* $A/canvaskit/experimental* $A/flutter.js.map $A/flutter_service_worker.js
# Browsers have no system font to lend, and would ask Google for one.
F="$(dirname "$(readlink -f "$(command -v flutter)")")/cache/artifacts/material_fonts"
mkdir -p $A/assets/fonts; cp $F/Roboto-{Regular,Medium,Bold}.ttf $F/Roboto_LICENSE.txt $A/assets/fonts/
python3 - $A/assets/FontManifest.json <<'P'
import json,sys
p=sys.argv[1]; m=json.load(open(p))
m.append({"family":"Roboto","fonts":[{"asset":"fonts/Roboto-Regular.ttf"},{"asset":"fonts/Roboto-Medium.ttf","weight":500},{"asset":"fonts/Roboto-Bold.ttf","weight":700}]})
json.dump(m,open(p,'w'))
P
du -sh $O
