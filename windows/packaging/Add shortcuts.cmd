@echo off
rem Adds OrphanJelly to the Start menu and the desktop. Run it again after
rem moving this folder. "Add shortcuts.cmd" /remove takes the shortcuts away.
setlocal
set "OJ_DIR=%~dp0"
set "OJ_MODE=%~1"
powershell -NoProfile -ExecutionPolicy Bypass -Command "$ErrorActionPreference='Stop'; $exe=Join-Path $env:OJ_DIR 'orphanjelly.exe'; $links='Desktop','Programs' | %% { Join-Path ([Environment]::GetFolderPath($_)) 'OrphanJelly.lnk' }; if ($env:OJ_MODE -eq '/remove') { $links | ? { Test-Path -LiteralPath $_ } | %% { Remove-Item -LiteralPath $_ }; 'The shortcuts are gone.'; exit 0 }; if (-not (Test-Path -LiteralPath $exe)) { 'Extract the whole zip first, then run this from the extracted folder.'; exit 1 }; $sh=New-Object -ComObject WScript.Shell; foreach ($l in $links) { $s=$sh.CreateShortcut($l); $s.TargetPath=$exe; $s.WorkingDirectory=$env:OJ_DIR.TrimEnd('\'); $s.IconLocation=$exe+',0'; $s.Description='Watch your Jellyfin library'; $s.Save() }; 'OrphanJelly is in your Start menu and on your desktop.'"
set "OJ_CODE=%ERRORLEVEL%"
if /i not "%~2"=="/quiet" pause
exit /b %OJ_CODE%
