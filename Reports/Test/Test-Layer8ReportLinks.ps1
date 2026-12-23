<#
.SYNOPSIS
    Proves the addresses Layer8 > Reports opens work on the site's report server: built by Layer8's own code.

.DESCRIPTION
    Lab test, read-only (it only lists the Layer8 folder and renders reports). Loads Layer8.Device.dll (the built
    copy in Build\Release, or -Layer8Device) and asks its ReportUrl class for each address the console menus open,
    so the test can't drift from the console:
      - the folder listing the console reads before opening a report (rs:Command=ListChildren) names every Layer8
        report as >name<, the way ReportLinks looks for it,
      - Device one-pager and Device details for -DeviceName, with its record's ResourceID as the menu sends it, and
        every collection report on the menu for All Systems, each render (as XML here; the console opens the same address as a page),
      - All Layer8 reports... opens (the folder in the web portal),
      - a report that isn't in the folder isn't in the listing either (so the menu explains instead of opening).
    Runs in 32-bit Windows PowerShell (Layer8's DLLs are 32-bit like the console); started from 64-bit, it starts
    itself again in 32-bit.
    Writes PASS/FAIL to the screen and Reports\Test\Results\Links-<time>.md. Exit code = FAILs.

.PARAMETER SiteServer
    The server with the SMS Provider.

.PARAMETER DeviceName
    A device for the one-pager and Device details. Default DEV02 (the lab's test client).

.PARAMETER Layer8Device
    Path to Layer8.Device.dll. Default: Build\Release\Layer8.Device.dll in the repo.

.EXAMPLE
    .\Reports\Test\Test-Layer8ReportLinks.ps1 -SiteServer cm01.lab.internal
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$SiteServer,
    [string]$DeviceName = 'DEV02',
    [string]$Layer8Device
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2.0
$reports = Split-Path $PSScriptRoot -Parent
. (Join-Path $reports 'Layer8Reports.Common.ps1')
if ($PSVersionTable.PSEdition -eq 'Core') { throw 'Run this in Windows PowerShell 5.1 (powershell.exe).' }
# Layer8's DLLs are 32-bit, like the console: from 64-bit PowerShell, run again in the 32-bit one with the same arguments.
if ([Environment]::Is64BitProcess) {
    $ps32 = Join-Path $env:WINDIR 'SysWOW64\WindowsPowerShell\v1.0\powershell.exe'
    $relaunch = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $PSCommandPath, '-SiteServer', $SiteServer, '-DeviceName', $DeviceName)
    if ($Layer8Device) { $relaunch += @('-Layer8Device', $Layer8Device) }
    & $ps32 @relaunch
    exit $LASTEXITCODE
}
if (-not $Layer8Device) { $Layer8Device = Join-Path (Split-Path $reports -Parent) 'Build\Release\Layer8.Device.dll' }
if (-not (Test-Path -LiteralPath $Layer8Device)) { throw "No $Layer8Device. Build Layer8 first (tools\Build-Layer8Msi.ps1) or pass -Layer8Device." }

$results = New-Object System.Collections.Generic.List[object]
function Add-Result([string]$Result, [string]$Check, [string]$Detail) {
    $results.Add([pscustomobject]@{ Result = $Result; Check = $Check; Detail = $Detail })
    Write-Host ("{0,-4} {1}  {2}" -f $Result, $Check, $Detail) -ForegroundColor (@{ PASS = 'Green'; FAIL = 'Red'; INFO = 'Gray' }[$Result])
}

# Only ReportUrl is used: it has nothing from the console in it, so the DLL loads without the console's own.
$assembly = [Reflection.Assembly]::LoadFrom((Resolve-Path -LiteralPath $Layer8Device).Path)
$reportUrl = $assembly.GetType('Layer8.Device.ReportUrl', $true)
$site = Get-Layer8Site -SiteServer $SiteServer
$point = @(Get-Layer8ReportingPoint -Site $site)[0]
Add-Result INFO 'Layer8.Device.dll' "$Layer8Device, $($assembly.GetName().Version)"
Add-Result INFO 'Reporting point' "$($point.ReportServerUri), root $($point.RootFolder)"

function Get-Text([string]$Url) {
    try {
        $r = Invoke-WebRequest -Uri $Url -UseDefaultCredentials -UseBasicParsing -TimeoutSec 300
        @{ Ok = $true; Text = [System.Text.Encoding]::UTF8.GetString($r.RawContentStream.ToArray()).TrimStart([char]0xFEFF); Error = '' }
    } catch { @{ Ok = $false; Text = ''; Error = $_.Exception.Message } }
}

$listUrl = $reportUrl.GetMethod('ListFolder').Invoke($null, [object[]]@($point.ReportServerUri, $point.RootFolder))
$listing = Get-Text $listUrl
if (-not $listing.Ok) { Add-Result FAIL 'Folder listing' "$listUrl`: $($listing.Error)" }
# The record the console would send along with the name: its ResourceID, if the deployed reports take one.
$recordId = 0
$record = Get-WmiObject -ComputerName $site.Provider -Namespace $site.Namespace -Query "SELECT ResourceID FROM SMS_R_System WHERE Name = '$($DeviceName -replace "'", "''")' AND Client = 1" | Select-Object -First 1
if (-not $record) { Add-Result FAIL "$DeviceName's record" 'no client record by that name on the site' }
elseif ($reportUrl.GetMethod('TakesRecordId').Invoke($null, [object[]]@([string]$listing.Text))) { $recordId = [int]$record.ResourceID }
else { Add-Result INFO 'Record ID' 'the deployed reports are 1.6.0''s, which don''t take one: left off, as the menu does' }

foreach ($name in $reportUrl.GetField('Reports').GetValue($null)) {
    $html = [System.Net.WebUtility]::HtmlEncode($name)
    if ($listing.Ok -and $listing.Text.IndexOf(">$html<", [StringComparison]::OrdinalIgnoreCase) -ge 0) { Add-Result PASS "Listing names $name" 'the menu will open it' }
    else { Add-Result FAIL "Listing names $name" 'not found: the menu would say the reports aren''t deployed' }

    $device = $reportUrl.GetMethod('IsDeviceReport').Invoke($null, [object[]]@($name))
    $value = if ($device) { $DeviceName } else { 'SMS00001' }
    $url = $reportUrl.GetMethod('Build').Invoke($null, [object[]]@($point.ReportServerUri, $point.RootFolder, $name, $value, $recordId))
    if ($url -match '(?i)UserSIDs|UserTokenSIDs') { Add-Result FAIL "$name address" "passes a role-based parameter: $url"; continue }
    $r = Get-Text ($url + '&rs:Format=XML')
    if (-not $r.Ok) { Add-Result FAIL "$name for $value" "$url`: $($r.Error)"; continue }
    try { $x = [xml]$r.Text } catch { Add-Result FAIL "$name for $value" 'not XML'; continue }
    if ($name -eq 'Device details') {
        $rows = $x.SelectNodes("//@*[substring(local-name(), string-length(local-name()) - 4) = '_Name']").Count
        if ($rows) { Add-Result PASS "$name for $value" "$rows programs: $url" } else { Add-Result FAIL "$name for $value" "rendered, but no programs: $url" }
    } elseif ($device) {
        if ($x.DocumentElement.GetAttribute('Identity_Device') -eq $DeviceName) { Add-Result PASS "$name for $value" $url }
        else { Add-Result FAIL "$name for $value" "rendered, but no device row: $url" }
    } else { Add-Result PASS "$name for $value" $url }
}
# All Layer8 reports...: the folder in the web portal (or the server's own listing when the site has no portal address).
$portal = $point.PortalUri
if (-not $portal) {
    # As the console does: the site left ReportManagerUri empty, so try the usual address beside the report server.
    $guess = $reportUrl.GetMethod('PortalFromServer').Invoke($null, [object[]]@($point.ReportServerUri))
    if ($guess -and (Get-Text $reportUrl.GetMethod('Browse').Invoke($null, [object[]]@($guess, $point.ReportServerUri, $point.RootFolder))).Ok) { $portal = $guess }
    Add-Result INFO 'Portal address' $(if ($portal) { "not published by the site; $portal answers" } else { 'not published, and none answers beside the report server: the folder listing opens instead' })
}
$browseUrl = $reportUrl.GetMethod('Browse').Invoke($null, [object[]]@($portal, $point.ReportServerUri, $point.RootFolder))
$b = Get-Text $browseUrl
if ($b.Ok) { Add-Result PASS 'All Layer8 reports opens' $browseUrl } else { Add-Result FAIL 'All Layer8 reports opens' "$browseUrl`: $($b.Error)" }
if ($listing.Ok -and $listing.Text.IndexOf('>Not a Layer8 report<', [StringComparison]::OrdinalIgnoreCase) -lt 0) { Add-Result PASS 'Listing leaves out a report that isn''t there' 'the menu would explain instead of opening' }

$fails = @($results | Where-Object Result -eq 'FAIL').Count
$passes = @($results | Where-Object Result -eq 'PASS').Count
$resultsDir = Join-Path $PSScriptRoot 'Results'
if (-not (Test-Path -LiteralPath $resultsDir)) { $null = New-Item -ItemType Directory -Path $resultsDir }
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$md = @("# Layer8 report links test, $stamp", '', "$passes PASS, $fails FAIL. Site $($site.SiteCode), $($point.ReportServerUri).", '', '| Result | Check | Detail |', '|---|---|---|')
$md += $results | ForEach-Object { "| $($_.Result) | $($_.Check) | $($_.Detail -replace '\|', '/') |" }
$out = Join-Path $resultsDir "Links-$stamp.md"
Set-Content -LiteralPath $out -Value $md -Encoding UTF8
Write-Host "$passes PASS, $fails FAIL. Report: $out" -ForegroundColor $(if ($fails) { 'Red' } else { 'Green' })
exit $fails
