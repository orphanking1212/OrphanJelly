# Installs the app on this Windows PC, opens it, and lets the test server play films on it.
$ErrorActionPreference = 'Stop'; Set-Location $PSScriptRoot; New-Item -ItemType Directory -Force shots | Out-Null
$script:bad = 0
function Check($what, $ok) { if ($ok) { "ok    $what" } else { "FAIL  $what"; $script:bad++ } }
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
function Shot($n) { $s = [Windows.Forms.Screen]::PrimaryScreen.Bounds; $b = New-Object Drawing.Bitmap $s.Width, $s.Height; [Drawing.Graphics]::FromImage($b).CopyFromScreen(0, 0, 0, 0, $b.Size); $b.Save("$PSScriptRoot/shots/$n.png") }
Import-Certificate out/OrphanJelly.cer -CertStoreLocation Cert:\LocalMachine\TrustedPeople | Out-Null
$app = Get-ChildItem out/OrphanJelly-Xbox.* | Select-Object -First 1
Add-AppxPackage $app.FullName -DependencyPath (Get-ChildItem out/Dependencies).FullName -ForceApplicationShutdown
$k = Get-AppxPackage OrphanKing.OrphanJelly; Check "installed $($k.Version)" ($null -ne $k)
CheckNetIsolation LoopbackExempt -a "-n=$($k.PackageFamilyName)" | Out-Null
$state = "$env:LOCALAPPDATA\Packages\$($k.PackageFamilyName)\LocalState"
$log = "$state\orphanjelly.log"
function Open-App { Start-Process "shell:AppsFolder\$($k.PackageFamilyName)!App" }
function Stop-App { Get-Process OrphanJelly -ErrorAction Ignore | Stop-Process -Force; Start-Sleep 2 }
Open-App
foreach ($i in 1..40) { Start-Sleep 1; if ((Test-Path $log) -and (Select-String -Quiet 'opened True' $log)) { break } }
Start-Sleep 12; Shot '1-first-start'
Check 'app is running' ($null -ne (Get-Process OrphanJelly -ErrorAction Ignore))
Check 'the page opened' ((Test-Path $log) -and (Select-String -Quiet 'opened True' $log))
$B = 'http://127.0.0.1:8096'
$A = 'MediaBrowser Client="ci", Device="ci", DeviceId="ci", Version="1"'
function Api($m, $u, $body) { $h = @{ Authorization = $script:A }; if ($body) { Invoke-RestMethod -Method $m "$B$u" -Headers $h -ContentType 'application/json' -Body $body } else { Invoke-RestMethod -Method $m "$B$u" -Headers $h } }
$r = Api POST '/Users/AuthenticateByName' '{"Username":"tvtest","Pw":"tvtest"}'; $A += ", Token=`"$($r.AccessToken)`""
# A second sign-in is the app's own, as if someone had typed it in.
$own = Invoke-RestMethod -Method POST "$B/Users/AuthenticateByName" -Headers @{ Authorization = 'MediaBrowser Client="OrphanJelly", Device="Xbox", DeviceId="xboxci", Version="1.0.3"' } -ContentType 'application/json' -Body '{"Username":"tvtest","Pw":"tvtest"}'
Stop-App
@{ server = $B; token = $own.AccessToken; userId = $own.User.Id } | ConvertTo-Json | Set-Content "$state\test-sign-in.json"
Open-App
$me = $null
foreach ($i in 1..60) { Start-Sleep 1; $me = (Api GET '/Sessions') | Where-Object { $_.DeviceId -eq 'xboxci' -and $_.SupportsRemoteControl } | Select-Object -First 1; if ($me) { break } }
Start-Sleep 4; Shot '2-home'; Check 'signed in, and the server can control the app' ($null -ne $me)
if ($me) {
  function Now { (Api GET '/Sessions') | Where-Object { $_.Id -eq $me.Id } }
  function At { $n = Now; if ($n.NowPlayingItem) { [int](($n.PlayState.PositionTicks + 0) / 1e7) } else { -1 } }
  foreach ($film in 'Copper Moon', 'Star Harbor', 'Quiet Orchard') {
    $it = (Api GET "/Items?recursive=true&includeItemTypes=Movie&searchTerm=$([uri]::EscapeDataString($film))").Items[0]
    Api POST "/Sessions/$($me.Id)/Playing?playCommand=PlayNow&itemIds=$($it.Id)&startPositionTicks=200000000" | Out-Null
    $p = 0; foreach ($i in 1..40) { Start-Sleep 1; $p = At; if ($p -ge 23) { break } }
    Check "$film plays from 20 s (at $p, $((Now).PlayState.PlayMethod))" ($p -ge 23 -and $p -lt 60); Shot "3-$($film.Split(' ')[0])"
    Api POST "/Sessions/$($me.Id)/Playing/Pause" | Out-Null; $q = $false
    foreach ($i in 1..4) { Start-Sleep 1; $q = [bool](Now).PlayState.IsPaused; if ($q) { break } }
    $p = At; Start-Sleep 11; Check "$film pauses (server knew after $i s, stays at $p)" ($q -and (At) -eq $p)
    Api POST "/Sessions/$($me.Id)/Playing/Unpause" | Out-Null
    Api POST "/Sessions/$($me.Id)/Playing/Seek?seekPositionTicks=700000000" | Out-Null
    foreach ($i in 1..25) { Start-Sleep 1; $p = At; if ($p -ge 72) { break } }; Check "$film jumps to 70 s and plays on (at $p)" ($p -ge 72); Shot "4-$($film.Split(' ')[0])-jumped"
    Api POST "/Sessions/$($me.Id)/Playing/Stop" | Out-Null; Start-Sleep 3; Check "$film stops" ((At) -eq -1)
  }
}
Check 'app is still running' ($null -ne (Get-Process OrphanJelly -ErrorAction Ignore)); Shot '5-end'
if (Test-Path $log) { Copy-Item $log shots/orphanjelly.log; Get-Content $log | Select-Object -First 60 }
exit $script:bad
