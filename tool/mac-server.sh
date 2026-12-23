#!/usr/bin/env bash
# mac-server.sh <folder>: Jellyfin and its ffmpeg for tests on a Mac, straight from Jellyfin's own downloads (Homebrew is unreliable on build machines).
set -euo pipefail
mkdir -p "$1"; cd "$1"; R=https://repo.jellyfin.org/files; get(){ curl -fsSL --retry 5 --retry-all-errors -o "$1" "$2"; }
if [ "$(uname -m)" = arm64 ]; then A=arm64 D=arm64 F=macarm64; else A=amd64 D=x86_64 F=mac64; fi
get j.txz $R/server/macos/latest-stable/$A/jellyfin_12.4-$A.tar.xz & S=$!
get f.txz $R/ffmpeg/macos/latest-7.x/$D/jellyfin-ffmpeg_7.1.4-3_portable_$F-gpl.tar.xz; wait $S
tar xJf j.txz; mkdir -p ff; tar xJf f.txz -C ff; rm j.txz f.txz; xattr -cr . || true
[ -x jellyfin/jellyfin ]; find ff -name ffmpeg -type f | grep -q .
