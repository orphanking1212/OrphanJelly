#!/usr/bin/env bash
# A throwaway Jellyfin with three short films on this build machine (Linux, Mac or Windows), for integration_test/.
set -euo pipefail
cd "$(dirname "$0")/.."; mkdir -p build/ts/{Films,data,cache}; T=$PWD/build/ts; cd "$T"; B=http://127.0.0.1:8096; V=12.4
case "$(uname -s)" in
  Linux) curl -sLo j.tgz https://repo.jellyfin.org/files/server/linux/latest-stable/amd64/jellyfin_$V-amd64.tar.gz; tar xzf j.tgz; BIN=$T/jellyfin/jellyfin; FF=$(command -v ffmpeg); W=$T;;
  Darwin) ../../tool/mac-server.sh "$T/mac"; BIN=$T/mac/jellyfin/jellyfin; WEB=$T/mac/jellyfin/jellyfin-web; FF=$(find "$T/mac/ff" -name ffmpeg -type f | head -1); W=$T;;
  *) curl -sLo j.zip https://repo.jellyfin.org/files/server/windows/latest-stable/amd64/jellyfin_$V-amd64.zip; 7z x -y j.zip >/dev/null; BIN=$(find "$T" -name jellyfin.exe | head -1); FF=$(find "$T" -name ffmpeg.exe | head -1); [ -n "$FF" ] || { choco install -y --no-progress ffmpeg >/dev/null; FF=$(command -v ffmpeg); }; W=$(cygpath -m "$T"); FF=$(cygpath -m "$FF"); P=$(cygpath -w "$T/Films"); P=${P//\\/\\\\};;
esac
film(){ "$FF" -v error -y -f lavfi -i testsrc2=s=1280x720:r=24:d=120 -f lavfi -i sine=f=300:d=120 -preset ultrafast "$@"; }
film -c:v libx264 -pix_fmt yuv420p -c:a aac -movflags +faststart "$W/Films/Copper Moon (2023).mp4" &
film -c:v libx264 -pix_fmt yuv420p -c:a ac3 "$W/Films/Star Harbor (2019).mkv" &
film -c:v libx265 -x265-params log-level=error -pix_fmt yuv420p10le -c:a aac "$W/Films/Quiet Orchard (2021).mkv" &
wait
# What they are about, so that nothing is looked up: ratings for the kids' profile, one genre for "More Like This".
info(){ echo "<movie><title>$1</title><year>$2</year><mpaa>$3</mpaa><genre>Drama</genre><lockdata>true</lockdata></movie>" > "$T/Films/$1 ($2).nfo"; }
info "Copper Moon" 2023 G; info "Star Harbor" 2019 PG; info "Quiet Orchard" 2021 R
nohup "$BIN" --datadir "$W/data" --cachedir "$W/cache" ${WEB:+--webdir "$WEB"} --ffmpeg "$FF" > jellyfin.log 2>&1 &
A='MediaBrowser Client="ci", Device="ci", DeviceId="ci", Version="1"'
call(){ curl -s -m 20 -X "$1" -H "Authorization: $A" -H 'Content-Type: application/json' "$B$2" ${3:+-d "$3"}; }
for i in $(seq 90); do [ "$(curl -s -o /dev/null -w '%{http_code}' -H "Authorization: $A" $B/Startup/User)" = 200 ] && break; sleep 1; done
call POST /Startup/Configuration '{"UICulture":"en-US","MetadataCountryCode":"US","PreferredMetadataLanguage":"en"}'
call GET /Startup/User >/dev/null; call POST /Startup/User '{"Name":"tvtest","Password":"tvtest"}'; call POST /Startup/RemoteAccess '{"EnableRemoteAccess":true,"EnableAutomaticPortMapping":false}'; call POST /Startup/Complete
A="$A, Token=\"$(call POST /Users/AuthenticateByName '{"Username":"tvtest","Pw":"tvtest"}' | jq -r .AccessToken)\""
call POST "/Library/VirtualFolders?name=Films&collectionType=movies&refreshLibrary=true" "{\"LibraryOptions\":{\"PathInfos\":[{\"Path\":\"${P:-$W/Films}\"}]}}"
for i in $(seq 120); do n=$(call GET "/Items?recursive=true&includeItemTypes=Movie" | jq -r .TotalRecordCount | tr -d '\r'); [ "$n" = 3 ] && break; [ $((i % 30)) = 20 ] && call POST /Library/Refresh; sleep 1; done
ls -la "$T/Films"; echo "test server ready with $n films"; [ "$n" = 3 ] || { tail -60 jellyfin.log; exit 1; }
