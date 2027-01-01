<#
    Saves what the report server draws, to look at: web pages (headless Edge), page 1 pictures for the README, and PDFs
    with their page counts. Read-only. No password: it runs as you.
    Usage: powershell -ExecutionPolicy Bypass -File Save-Pages.ps1 -SiteServer cm01.lab.internal -Repo C:\...\repo -OutDir C:\...
#>
param([Parameter(Mandatory)][string]$SiteServer, [Parameter(Mandatory)][string]$Repo, [Parameter(Mandatory)][string]$OutDir, [string]$DeviceName = 'DEV02',
    [string]$ReadmeCollection = 'LAB00014',   # Layer8 Dev: DEV01 and DEV02 only, so no real computer is in a public picture
    [switch]$ReadmeOnly)
$ErrorActionPreference = 'Stop'
. (Join-Path $Repo 'Reports\Layer8Reports.Common.ps1')
$site = Get-Layer8Site -SiteServer $SiteServer
$point = @(Get-Layer8ReportingPoint -Site $site)[0]
$folders = @{ Layer8 = Get-Layer8ReportFolder -RootFolder $point.RootFolder; Custom = Get-Layer8ReportFolder -RootFolder $point.RootFolder -FolderName 'Custom Reports' }
$null = New-Item -ItemType Directory -Path $OutDir -Force
function Get-Url([string]$Folder, [string]$Report, [string]$Query) {
    $p = ("$($folders[$Folder])/$Report".Split('/') | ForEach-Object { [uri]::EscapeDataString($_) }) -join '/'
    "$($point.ReportServerUri)?$p&rs:Command=Render$(if ($Query) { "&$Query" })"
}
function Save-Render([string]$Url, [string]$File) {
    Invoke-WebRequest -Uri $Url -UseDefaultCredentials -UseBasicParsing -TimeoutSec 600 -OutFile $File
}

Write-Host '== README pictures (page 1, 2200 x 1700: at 200 dpi every box starts on a whole pixel, so no seams)'
foreach ($r in @{ N = 'Dashboard'; F = 'dashboard' }, @{ N = 'Executive summary'; F = 'executive-summary' }, @{ N = 'Windows releases'; F = 'windows-releases' }, @{ N = 'Client health'; F = 'client-health' }, @{ N = 'Hardware lifecycle'; F = 'hardware-lifecycle' }) {
    $f = Join-Path $OutDir "reports-$($r.F).png"
    try { Save-Render ((Get-Url 'Layer8' $r.N "CollID=$ReadmeCollection") + '&rs:Format=IMAGE&rc:OutputFormat=PNG&rc:DpiX=200&rc:DpiY=200&rc:StartPage=1&rc:EndPage=1') $f; Write-Host "OK   $f" }
    catch { Write-Host "FAIL $($r.N): $($_.Exception.Message)" -ForegroundColor Red }
}

if ($ReadmeOnly) { return }

Write-Host '== PDFs'
foreach ($r in 'Hardware lifecycle', 'Windows releases', 'Battery health', 'Disk space', 'Fleet by model', 'Restarts and uptime') {
    $f = Join-Path $OutDir ("print-" + $r.ToLower().Replace(' ', '-') + '.pdf')
    try {
        Save-Render ((Get-Url 'Layer8' $r 'CollID=SMS00001') + '&rs:Format=PDF') $f
        Write-Host "OK   ${r}: $([regex]::Matches([System.Text.Encoding]::GetEncoding(28591).GetString([System.IO.File]::ReadAllBytes($f)), '/Type\s*/Page(?!s)').Count) page(s)"
    } catch { Write-Host "FAIL ${r}: $($_.Exception.Message)" -ForegroundColor Red }
}

Write-Host '== Web pages, as the browser shows them (parameter bar included)'
$edge = @("${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe", "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe") | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
if (-not $edge) { Write-Host 'No Edge on this computer: skipped.' -ForegroundColor Yellow; return }
$server = ([uri]$point.ReportServerUri).Host
$edgeProfile = Join-Path ([System.IO.Path]::GetTempPath()) ('edge-shots-' + (Get-Date).ToString('HHmmss'))
$shots = @(
    foreach ($w in 1280, 1440, 1920) {
        @{ D = 'Layer8'; N = 'Hardware lifecycle'; Q = 'CollID=SMS00001'; F = "bar-$w-hardware-lifecycle"; W = $w }
        @{ D = 'Layer8'; N = 'Software usage'; Q = 'CollID=SMS00001'; F = "bar-$w-software-usage"; W = $w }
        @{ D = 'Layer8'; N = 'Remote control sessions'; Q = ''; F = "bar-$w-remote-control-sessions"; W = $w }
        @{ D = 'Layer8'; N = 'Users and devices'; Q = 'CollID=SMS00001'; F = "bar-$w-users-and-devices"; W = $w }
        @{ D = 'Layer8'; N = 'Office add-ins'; Q = 'CollID=SMS00001'; F = "bar-$w-office-add-ins"; W = $w }
    }
    @{ D = 'Layer8'; N = 'Where devices are'; Q = 'CollID=SMS00001'; F = 'web-1-where-devices-are'; W = 1440 }
    @{ D = 'Layer8'; N = 'Where devices are'; Q = 'CollID=SMS00001&Show=Online&View=List'; F = 'web-2-where-devices-are-online'; W = 1440 }
    @{ D = 'Custom'; N = 'Disk space'; Q = 'CollID=SMS00001&Show=All&View=List'; F = 'web-3-custom-disk-space-all'; W = 1440 }
    @{ D = 'Custom'; N = 'Fleet by model'; Q = 'CollID=SMS00001'; F = 'web-4-custom-fleet-by-model'; W = 1440 }
    @{ D = 'Layer8'; N = 'Battery health'; Q = 'CollID=SMS00001&Show=All'; F = 'web-5-battery-health'; W = 1440 }
    @{ D = 'Layer8'; N = 'Monitors'; Q = 'CollID=SMS00001&View=List'; F = 'web-6-monitors'; W = 1440 }
)
foreach ($s in $shots) {
    $f = Join-Path $OutDir "$($s.F).png"
    if (Test-Path -LiteralPath $f) { Remove-Item -LiteralPath $f }
    $url = Get-Url $s.D $s.N $s.Q
    $list = '--headless=new', '--disable-gpu', '--no-first-run', "--user-data-dir=`"$edgeProfile`"", "--auth-server-allowlist=$server", "--window-size=$($s.W),1000", '--force-device-scale-factor=1', '--virtual-time-budget=45000', "--screenshot=`"$f`"", "`"$url`""
    $p = Start-Process -FilePath $edge -ArgumentList $list -PassThru
    if (-not $p.WaitForExit(120000)) { Stop-Process -Id $p.Id -Force; Write-Host "FAIL $($s.F): Edge didn't finish in 2 minutes" -ForegroundColor Red; continue }
    Start-Sleep -Seconds 1
    if (Test-Path -LiteralPath $f) { Write-Host "OK   $f" } else { Write-Host "FAIL $($s.F): no picture" -ForegroundColor Red }
}
Write-Host "`nSaved in $OutDir"
