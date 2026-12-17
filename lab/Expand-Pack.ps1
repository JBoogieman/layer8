# Unpacks the newest unbranded pack (Build\Release\<version>\ConfigMgr-Reports-<version>.zip in the layer8 repo) into
# %USERPROFILE%\source\layer8-unbranded\pack, replacing what was there, so the next launchers run the pack exactly as
# it would be unzipped at another site. Touches only that pack folder.
$ErrorActionPreference = 'Stop'
$repo = Join-Path $env:USERPROFILE 'source\repos\layer8'
$zip = Get-ChildItem -LiteralPath (Join-Path $repo 'Build\Release') -Recurse -Filter 'ConfigMgr-Reports-*.zip' |
    Sort-Object LastWriteTime -Descending | Select-Object -First 1
if (-not $zip) { throw 'No ConfigMgr-Reports-*.zip under Build\Release. Run launcher 1 first.' }
$dest = Join-Path $env:USERPROFILE 'source\layer8-unbranded\pack'
if (Test-Path -LiteralPath $dest) { Remove-Item -LiteralPath $dest -Recurse -Force }
$null = New-Item -ItemType Directory -Path $dest -Force
Add-Type -AssemblyName System.IO.Compression.FileSystem
[System.IO.Compression.ZipFile]::ExtractToDirectory($zip.FullName, $dest)
# A zip copied from another machine would be blocked by Windows; this one was built here, but unblock anyway.
Get-ChildItem -LiteralPath $dest -Recurse -File | Unblock-File
Write-Host "Unpacked $($zip.Name) to $dest" -ForegroundColor Green
