<#
.SYNOPSIS
    Builds the reports download: Build\Release\<version>\Layer8-Reports-<version>.zip, and checks it.

.DESCRIPTION
    The reports ship apart from the console extension, so people who only want the console tools get exactly what
    they got before. The zip holds:
        Reports\        the built reports (Rdl), their queries and definitions, Deploy-Layer8Reports.ps1,
                        Show-Layer8Query.ps1, the boot and crash collector, the battery inventory MOF, README and STYLE, and the lint, render and
                        timing tests in Test\
        Reports\version.txt   the Layer8 version, which the deploy stamps on each report (no SharedAssemblyInfo.cs here)
        LICENSE
    Then it checks the zip: unpacks it into an empty folder, makes sure every report is there and nothing that
    shouldn't be, and runs the linter from the unpacked copy. Writes the zip's SHA-256 beside it.

    Last, it builds the public unbranded pack from the same commit (tools\New-ReportsPackUnbranded.ps1 -Public):
    ConfigMgr-Reports-<version>.zip, for the configmgr-reports repo, never for Layer8's release page. A FAIL there
    fails this script too, so the two packs always ship together and match.

    Read-only on the repo apart from Build\. Runs in Windows PowerShell 5.1 (and PowerShell 7).

.EXAMPLE
    .\tools\New-Layer8ReportsZip.ps1
#>
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$repo = Split-Path $PSScriptRoot -Parent
. (Join-Path $repo 'Reports\Layer8Reports.Common.ps1')
$version = Get-Layer8Version -RepoRoot $repo
$outDir = Join-Path $repo "Build\Release\$version"
$zip = Join-Path $outDir "Layer8-Reports-$version.zip"
$stage = Join-Path ([System.IO.Path]::GetTempPath()) ("Layer8-Reports-" + [guid]::NewGuid().ToString('N'))

# The reports must match their queries before they ship.
& (Join-Path $repo 'Reports\Build-Layer8Reports.ps1') -Check
if ($LASTEXITCODE) { throw 'Reports\Rdl is out of date: run Reports\Build-Layer8Reports.ps1 and commit.' }

$src = Join-Path $repo 'Reports'
# Developer-only: test results, the scale database, the port check (needs layer8-reports), the console link test
# (needs the C# source) and the schema notes script.
$leaveOut = @('Test\Results\*', 'Test\Scale\*', 'Test\Compare-Layer8ReportsPort.ps1', 'Test\Test-Layer8ReportLinks.ps1', 'Test\Get-Layer8SchemaFacts.ps1')
try {
    $null = New-Item -ItemType Directory -Path (Join-Path $stage 'Reports') -Force
    foreach ($f in Get-ChildItem -LiteralPath $src -Recurse -File) {
        $rel = $f.FullName.Substring($src.Length + 1) -replace '/', '\'
        if ($leaveOut | Where-Object { $rel -like $_ }) { continue }
        if ($rel -eq 'version.txt' -or $rel -like 'Rdl\l8lint-*') { continue }
        $to = Join-Path (Join-Path $stage 'Reports') $rel
        $null = New-Item -ItemType Directory -Path (Split-Path $to -Parent) -Force
        Copy-Item -LiteralPath $f.FullName -Destination $to
    }
    [System.IO.File]::WriteAllText((Join-Path $stage 'Reports\version.txt'), $version)
    Copy-Item -LiteralPath (Join-Path $repo 'LICENSE') -Destination $stage

    $null = New-Item -ItemType Directory -Path $outDir -Force
    if (Test-Path -LiteralPath $zip) { Remove-Item -LiteralPath $zip }
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [System.IO.Compression.ZipFile]::CreateFromDirectory($stage, $zip, [System.IO.Compression.CompressionLevel]::Optimal, $false)
}
finally { if (Test-Path -LiteralPath $stage) { Remove-Item -LiteralPath $stage -Recurse -Force } }

# Check: unpack into an empty folder and look.
$check = Join-Path ([System.IO.Path]::GetTempPath()) ("Layer8-Reports-check-" + [guid]::NewGuid().ToString('N'))
$fails = 0
try {
    [System.IO.Compression.ZipFile]::ExtractToDirectory($zip, $check)
    $want = @(Get-ChildItem -LiteralPath (Join-Path $repo 'Reports\Rdl') -Filter '*.rdl' | ForEach-Object Name)
    $got = @(Get-ChildItem -LiteralPath (Join-Path $check 'Reports\Rdl') -Filter '*.rdl' | ForEach-Object Name)
    $missing = @($want | Where-Object { $got -notcontains $_ })
    if ($missing) { Write-Host "FAIL reports missing from the zip: $($missing -join ', ')" -ForegroundColor Red; $fails++ }
    else { Write-Host "PASS all $($want.Count) reports are in the zip" -ForegroundColor Green }
    foreach ($must in 'Reports\Deploy-Layer8Reports.ps1', 'Reports\Layer8Reports.Common.ps1', 'Reports\Show-Layer8Query.ps1', 'Reports\New-ScanPlan.ps1', 'Reports\ScanPlan\ScanPlan.cs', 'Reports\ScanPlan\scan-rules.json', 'Reports\ScanPlan\known-exploited.csv', 'Reports\brand.psd1', 'Reports\README.md', 'Reports\Collector\Layer8-BootAndCrash.ps1', 'Reports\Inventory\Battery-Health.mof', 'Reports\Inventory\Monitors.mof', 'Reports\Inventory\Secure-Boot-Certificates.mof', 'Reports\Inventory\Secure-Boot-Certificates.configuration.mof', 'Reports\version.txt', 'LICENSE') {
        if (Test-Path -LiteralPath (Join-Path $check $must)) { Write-Host "PASS $must" -ForegroundColor Green } else { Write-Host "FAIL $must is missing" -ForegroundColor Red; $fails++ }
    }
    $bad = @(Get-ChildItem -LiteralPath $check -Recurse -File | Where-Object { ($_.FullName -replace '/', '\') -match '\\Test\\(Results|Scale)\\|\.(cs|csproj|sln|dll|exe|cab|msi)$' -and $_.Name -ne 'ScanPlan.cs' })
    if ($bad) { Write-Host "FAIL files that don't belong in the reports download: $(($bad | ForEach-Object Name) -join ', ')" -ForegroundColor Red; $fails++ }
    else { Write-Host 'PASS nothing from the console extension, no test results, no scale tools' -ForegroundColor Green }
    $v = ([System.IO.File]::ReadAllText((Join-Path $check 'Reports\version.txt'))).Trim()
    if ($v -eq $version) { Write-Host "PASS version.txt says $v" -ForegroundColor Green } else { Write-Host "FAIL version.txt says '$v', not $version" -ForegroundColor Red; $fails++ }
    $lint = Join-Path $check 'Reports\Test\Test-Layer8ReportsLint.ps1'
    & $lint -SelfTest *> $null
    if ($LASTEXITCODE) { Write-Host "FAIL the linter, run from the unpacked zip: $LASTEXITCODE FAIL(s)" -ForegroundColor Red; $fails++ }
    else { Write-Host 'PASS the linter (with its self tests) passes when run from the unpacked zip' -ForegroundColor Green }
}
finally { if (Test-Path -LiteralPath $check) { Remove-Item -LiteralPath $check -Recurse -Force } }

$hash = (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash
Set-Content -LiteralPath "$zip.sha256" -Value "$hash  $(Split-Path $zip -Leaf)" -Encoding ASCII
Write-Host ''
Write-Host "$zip ($([math]::Round((Get-Item -LiteralPath $zip).Length / 1KB)) KB), SHA-256 $hash"

# The public unbranded pack, same commit, same queries.
Write-Host ''
Write-Host 'Public unbranded pack (for the configmgr-reports repo, not this release page):'
& (Join-Path $repo 'tools\New-ReportsPackUnbranded.ps1') -Public -SelfTest
if ($LASTEXITCODE) { Write-Host "FAIL the public unbranded pack: $LASTEXITCODE check(s) failed" -ForegroundColor Red; $fails++ }
else { Write-Host 'PASS the public unbranded pack' -ForegroundColor Green }
if ($fails) { Write-Host "$fails check(s) failed." -ForegroundColor Red }
exit $fails
