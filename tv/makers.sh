#!/bin/bash
# Makes dist-makers/: one folder each for Titan OS, VIDAA and Vizio, with the page to host and the pictures their stores ask for. Needs ImageMagick.
set -e
cd "$(dirname "$0")/.."
[ -d tv/node_modules ] || (cd tv && npm ci)
(cd tv && node build.mjs)
O=dist-makers I=macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_1024.png BG='#0B0B10'
rm -rf $O; mkdir -p $O/pictures
magick $I -background "$BG" -alpha remove -alpha off $O/pictures/icon-1024x1024.png
magick -size 1920x1080 "xc:$BG" \( $I -resize 760x760 \) -gravity center -composite -alpha off $O/pictures/icon-1920x1080.png
magick $I $O/pictures/logo-transparent.png
magick -size 3840x2160 "radial-gradient:#3b1d6e-$BG" -alpha off -quality 92 $O/pictures/background-3840x2160.jpg
cp tv/store/*.png $O/pictures/
for m in titan vidaa vizio; do cp -r tv/dist/$m $O/$m; cp -r $O/pictures $O/$m-pictures; done; rm -r $O/pictures
cp docs/tv-makers.md $O/README.md; cp LICENSE $O/
du -sh $O
