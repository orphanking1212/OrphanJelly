#!/usr/bin/env bash
# Build Android, Linux and Roku files, then publish a GitHub release.
set -euo pipefail
cd "$(dirname "$0")"

VERSION=$(sed -n 's/^version: *\([^+]*\).*/\1/p' pubspec.yaml)
TAG="v$VERSION"
OUT="$HOME/OrphanJelly-releases"
NAME="$OUT/OrphanJelly-$TAG"

[ "$(git branch --show-current)" = main ] || { echo "Switch to main first"; exit 1; }
[ -z "$(git status --porcelain --untracked-files=no)" ] || { echo "Commit your changes first"; exit 1; }
git pull --ff-only
gh auth status
if gh release view "$TAG" >/dev/null 2>&1; then
  echo "$TAG is already released. Raise the version in pubspec.yaml first."; exit 1
fi

# Copy the pubspec version into the app and Roku manifest before building.
IFS=. read -r MAJOR MINOR PATCH <<< "$VERSION"
CONFIG=lib/core/theme/orphan_config.dart
MANIFEST=roku-build/manifest
sed -i "s/^const kAppVersion = .*/const kAppVersion = '$VERSION';/" "$CONFIG"
grep -qF "const kAppVersion = '$VERSION';" "$CONFIG" || { echo "Could not set kAppVersion"; exit 1; }
sed -i -e "s/^major_version=.*/major_version=$MAJOR/" -e "s/^minor_version=.*/minor_version=$MINOR/" \
  -e "s/^build_version=.*/build_version=${PATCH:-0}/" "$MANIFEST"
git diff --quiet -- "$CONFIG" "$MANIFEST" || git commit -m "Set version $VERSION" "$CONFIG" "$MANIFEST"

mkdir -p "$OUT"
flutter pub get
flutter build apk --release
cp build/app/outputs/flutter-apk/app-release.apk "$NAME-Android-and-FireTV.apk"
flutter build linux --release
tar -czf "$NAME-Linux-x64.tar.gz" -C build/linux/x64/release/bundle .
rm -f "$NAME-Roku.zip"
(cd roku-build && test -f manifest && zip -qr "$NAME-Roku.zip" . -x README.md)

git push origin main
gh release create "$TAG" "$NAME-Android-and-FireTV.apk" "$NAME-Linux-x64.tar.gz" "$NAME-Roku.zip" \
  --target "$(git rev-parse HEAD)" --title "OrphanJelly $TAG" --generate-notes
echo "Published $TAG"
