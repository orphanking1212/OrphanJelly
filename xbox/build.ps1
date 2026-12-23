# Makes xbox/out: the app package, what it depends on, and the certificate it is signed with. xbox/web holds the page (dist-browser/orphanjelly).
$ErrorActionPreference = 'Stop'; Set-Location $PSScriptRoot
Remove-Item -Recurse -Force web/tv, web/index.html, web/helper.json -ErrorAction Ignore
if (-not (Test-Path web/app/index.html)) { throw 'xbox/web/app is missing' }
$c = New-SelfSignedCertificate -Type Custom -Subject 'CN=OrphanKing' -KeyUsage DigitalSignature -FriendlyName OrphanJelly -CertStoreLocation Cert:\CurrentUser\My -NotAfter (Get-Date).AddYears(10) -TextExtension @('2.5.29.37={text}1.3.6.1.5.5.7.3.3', '2.5.29.19={text}')
msbuild OrphanJelly.csproj /restore /m /v:minimal /p:Configuration=Release /p:Platform=x64 /p:AppxBundle=Never /p:UapAppxPackageBuildMode=SideloadOnly /p:AppxPackageDir="$PWD\AppPackages\" /p:PackageCertificateThumbprint=$($c.Thumbprint) /p:PackageCertificateKeyFile=
if ($LASTEXITCODE) { exit $LASTEXITCODE }
$p = Get-ChildItem AppPackages -Recurse -Include *.msix, *.appx | Where-Object { $_.FullName -notmatch '\\Dependencies\\' } | Select-Object -First 1
New-Item -ItemType Directory -Force out/Dependencies | Out-Null
Copy-Item $p.FullName "out/OrphanJelly-Xbox$($p.Extension)"
Copy-Item (Join-Path $p.DirectoryName 'Dependencies/x64/*') out/Dependencies
Export-Certificate -Cert $c -FilePath out/OrphanJelly.cer | Out-Null
Get-ChildItem out -Recurse | ForEach-Object { '{0,12} {1}' -f $_.Length, $_.FullName }
