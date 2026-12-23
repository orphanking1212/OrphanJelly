#!/usr/bin/env bash
# Runs the simulator app against a throwaway Jellyfin server on this Mac: signed in, plays, jumps, stops. Pictures go to build/shots.
set -uo pipefail
cd "$(dirname "$0")/.."; mkdir -p build/shots build/media/Films build/jf; OUT=$PWD/build/shots; M=$PWD/build/media; fail=0
check(){ if [ "$2" = 1 ]; then echo "ok    $1"; else echo "FAIL  $1"; fail=1; fi; }
B=http://127.0.0.1:8096; ID=io.github.orphanking1212.OrphanJelly.tv; APP=build/xcode-appletvsimulator/Build/Products/Release-appletvsimulator/OrphanJelly.app
A='MediaBrowser Client="ci", Device="ci", DeviceId="ci", Version="1"'
call(){ curl -s -m 20 -X "$1" -H "Authorization: $A" -H 'Content-Type: application/json' "$B$2" ${3:+-d "$3"}; }
../tool/mac-server.sh build/mac; FF=$(find build/mac/ff -name ffmpeg -type f | head -1)
V="-f lavfi -i testsrc2=s=1280x720:r=24:d=90 -f lavfi -i sine=f=300:d=90"
"$FF" -v error -y $V -c:v libx264 -preset ultrafast -pix_fmt yuv420p -c:a aac -movflags +faststart "$M/Films/Copper Moon (2023).mp4" &
"$FF" -v error -y $V -c:v libx264 -preset ultrafast -pix_fmt yuv420p -c:a ac3 "$M/Films/Star Harbor (2019).mkv" &
wait
BIN=$PWD/build/mac/jellyfin/jellyfin; WEB=$PWD/build/mac/jellyfin/jellyfin-web
"$BIN" --datadir build/jf ${WEB:+--webdir "$WEB"} --ffmpeg "$PWD/$FF" > build/jellyfin.log 2>&1 &
for i in $(seq 120); do call GET /System/Info/Public | grep -q '"Version"' && break; sleep 1; done; sleep 3
for i in $(seq 20); do [ "$(curl -s -o /dev/null -w '%{http_code}' -H "Authorization: $A" $B/Startup/User)" = 200 ] && break; sleep 1; done
call POST /Startup/Configuration '{"UICulture":"en-US","MetadataCountryCode":"US","PreferredMetadataLanguage":"en"}'
call GET /Startup/User >/dev/null; call POST /Startup/User '{"Name":"tvtest","Password":"tvtest"}'; call POST /Startup/RemoteAccess '{"EnableRemoteAccess":true,"EnableAutomaticPortMapping":false}'; call POST /Startup/Complete
R=$(call POST /Users/AuthenticateByName '{"Username":"tvtest","Pw":"tvtest"}'); A="$A, Token=\"$(jq -r .AccessToken <<<"$R")\""
call POST "/Library/VirtualFolders?name=Films&collectionType=movies&refreshLibrary=true" "{\"LibraryOptions\":{\"PathInfos\":[{\"Path\":\"$M/Films\"}]}}"
for i in $(seq 120); do n=$(call GET "/Items?recursive=true&includeItemTypes=Movie" | jq -r .TotalRecordCount); [ "$n" = 2 ] && break; [ $((i % 30)) = 15 ] && call POST /Library/Refresh; sleep 1; done; check "test server has two films ($n)" $([ "$n" = 2 ] && echo 1 || echo 0)
TV=$(xcrun simctl list devices available | grep -m1 'Apple TV' | grep -oE '[0-9A-F-]{36}'); xcrun simctl bootstatus "$TV" -b >/dev/null
xcrun simctl install "$TV" "$APP"; xcrun simctl launch "$TV" $ID; sleep 25; xcrun simctl io "$TV" screenshot "$OUT/1-first-start.png"
xcrun simctl terminate "$TV" $ID
# The app's own session, as if someone had signed in. A second sign-in gives it its own token.
A2='MediaBrowser Client="OrphanJelly", Device="Apple TV", DeviceId="appletvci", Version="1"'
S=$(curl -s -X POST -H "Authorization: $A2" -H 'Content-Type: application/json' $B/Users/AuthenticateByName -d '{"Username":"tvtest","Pw":"tvtest"}')
w(){ xcrun simctl spawn "$TV" defaults write $ID "oj.$1" -string "$2"; }
w server $B; w token "$(jq -r .AccessToken <<<"$S")"; w userId "$(jq -r .User.Id <<<"$S")"; w userName tvtest; w deviceId appletvci
sess(){ call GET /Sessions | jq -r "[.[]|select(.DeviceId==\"appletvci\")][0]|$1"; }
xcrun simctl launch "$TV" $ID
for i in $(seq 90); do [ "$(sess .SupportsRemoteControl)" = true ] && break; sleep 1; done; sleep 5; xcrun simctl io "$TV" screenshot "$OUT/2-home.png"
SID=$(sess .Id); check "the server can control the app" $([ "$(sess .SupportsRemoteControl)" = true ] && echo 1 || echo 0)
at(){ sess '(.PlayState.PositionTicks // 0)/10000000|floor'; }
for F in "Copper Moon" "Star Harbor"; do
  I=$(call GET "/Items?recursive=true&includeItemTypes=Movie&searchTerm=${F// /%20}" | jq -r '.Items[0].Id')
  call POST "/Sessions/$SID/Playing?playCommand=PlayNow&itemIds=$I&startPositionTicks=200000000"
  p=0; for i in $(seq 45); do sleep 1; p=$(at); [ "$p" -ge 22 ] && [ "$p" -lt 60 ] && break; done; check "$F plays from 20 s (at $p, $(sess '.PlayState.PlayMethod'))" $([ "$p" -ge 22 ] && [ "$p" -lt 60 ] && echo 1 || echo 0)
  xcrun simctl io "$TV" screenshot "$OUT/3-${F%% *}.png"
  call POST "/Sessions/$SID/Playing/Pause"; sleep 2; check "$F pauses" $([ "$(sess .PlayState.IsPaused)" = true ] && echo 1 || echo 0); xcrun simctl io "$TV" screenshot "$OUT/4-${F%% *}-paused.png"
  call POST "/Sessions/$SID/Playing/Unpause"; call POST "/Sessions/$SID/Playing/Seek?seekPositionTicks=700000000"
  for i in $(seq 25); do sleep 1; p=$(at); [ "$p" -ge 71 ] && break; done; check "$F jumps to 70 s (at $p)" $([ "$p" -ge 71 ] && echo 1 || echo 0)
  call POST "/Sessions/$SID/Playing/Stop"; sleep 3; check "$F stops" $([ "$(sess '.NowPlayingItem.Name // "none"')" = none ] && echo 1 || echo 0); xcrun simctl io "$TV" screenshot "$OUT/5-${F%% *}-stopped.png"
done
# Remote keys through the Simulator window, where the machine allows it.
open -a Simulator; sleep 6
key(){ osascript -e "tell application \"System Events\" to key code $1" 2>&1; sleep 1.2; }
osascript -e 'tell application "Simulator" to activate' 2>&1; sleep 1; key 125; xcrun simctl io "$TV" screenshot "$OUT/6-down.png"; key 124; key 36; sleep 4; xcrun simctl io "$TV" screenshot "$OUT/7-ok.png"; key 53; sleep 2; xcrun simctl io "$TV" screenshot "$OUT/8-menu.png"; key 53; key 53; sleep 3; xcrun simctl io "$TV" screenshot "$OUT/9-left-app.png"
xcrun simctl spawn "$TV" log show --last 5m --predicate 'process == "OrphanJelly" AND messageType >= 16' --style compact 2>/dev/null | tail -30 > build/shots/app.log
exit $fail
