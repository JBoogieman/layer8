<#
.SYNOPSIS
    Checks that the six reports ported from layer8-reports give the same answer as the originals: runs each old
    query and its new one against the site database and compares them device by device.

.DESCRIPTION
    Read-only. Runs as you, with role-based filtering off ('disabled', as in SSMS), on one collection. For each report
    it matches rows by device name and compares the columns that carry the report's verdict (Status, release, family
    and generation, and so on).

    Expected differences, reported as WARN, not FAIL:
      - Devices only in the old report: the new ones also leave out decommissioned records (V1 in STYLE.md).
      - Release names the old report spelled from its own short list and the new one from ReleaseNames.
    Anything else that differs is a FAIL, with the first few devices named on screen (not in the results file).

.PARAMETER SqlServer
    The site database server, e.g. cm01.

.PARAMETER Database
    The site database, e.g. CM_LAB.

.PARAMETER OldRepo
    A copy of layer8-reports (the folder with reports\ in it).

.PARAMETER CollID
    The collection to compare on. Default SMS00001 (All Systems).

.EXAMPLE
    .\Reports\Test\Compare-Layer8ReportsPort.ps1 -SqlServer cm01 -Database CM_LAB -OldRepo C:\Code\layer8-reports
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$SqlServer,
    [Parameter(Mandatory)][string]$Database,
    [Parameter(Mandatory)][string]$OldRepo,
    [string]$CollID = 'SMS00001'
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2.0
$reports = Split-Path $PSScriptRoot -Parent
. (Join-Path $reports 'Layer8Reports.Common.ps1')

$builder = New-Object System.Data.SqlClient.SqlConnectionStringBuilder
$builder['Data Source'] = $SqlServer
$builder['Initial Catalog'] = $Database
$builder['Integrated Security'] = $true
$builder['Application Name'] = 'Layer8 port check'
$builder['ApplicationIntent'] = 'ReadOnly'
$conn = New-Object System.Data.SqlClient.SqlConnection $builder.ConnectionString
$conn.Open()

$results = New-Object System.Collections.Generic.List[object]
function Add-Result([string]$Result, [string]$Check, [string]$Detail) {
    $results.Add([pscustomobject]@{ Result = $Result; Check = $Check; Detail = $Detail })
    $color = @{ PASS = 'Green'; FAIL = 'Red'; WARN = 'Yellow'; INFO = 'Gray' }[$Result]
    Write-Host ('{0,-5} {1}  {2}' -f $Result, $Check, $Detail) -ForegroundColor $color
}

function Invoke-Rows([string]$Sql, [hashtable]$Params) {
    $cmd = $conn.CreateCommand()
    $cmd.CommandTimeout = 600
    $cmd.CommandText = $Sql
    foreach ($k in $Params.Keys) { if ($Sql -match "@$k\b") { $null = $cmd.Parameters.AddWithValue("@$k", $Params[$k]) } }
    $table = New-Object System.Data.DataTable
    $reader = $cmd.ExecuteReader()
    try { $table.Load($reader) } finally { $reader.Close() }
    ,$table
}

# Old file, new file, the columns to compare (old name = new name unless given as old=new), and each side's parameters.
# The old queries take numbers; the new ones take text, as the report sends them.
$pairs = @(
    @{ Report = 'Windows releases'; Old = 'WindowsReleases\WindowsReleases.sql'; New = 'WindowsReleases\Devices.sql'
       Columns = 'Status', 'Release', 'BuildNo', 'WhyBehind', 'Family', 'Generation'; OldParams = @{ TargetBuild = 0 }; NewParams = @{ TargetBuild = '0' } }
    @{ Report = 'Fleet by model'; Old = 'FleetByModel\FleetByModel.sql'; New = 'FleetByModel\Devices.sql'
       Columns = 'Status', 'Windows', 'Family', 'Generation', 'Model', 'RamGB', 'BiosVersion'; OldParams = @{ IdleDays = 30 }; NewParams = @{ IdleDays = '30' } }
    @{ Report = 'Hardware lifecycle'; Old = 'HardwareLifecycle\HardwareLifecycle.sql'; New = 'HardwareLifecycle\Devices.sql'
       Columns = 'Lifecycle', 'Status', 'AgeYears', 'ReplacedBy', 'AtStart', 'Departed', 'Arrived', 'Rebuilt', 'GenMedianAge', 'GenDepartedPerYear'
       OldParams = @{ IdleDays = 30; WindowDays = 90 }; NewParams = @{ IdleDays = '30'; WindowDays = '90' } }
    @{ Report = 'BIOS versions'; Old = 'BIOSVersions\BIOSVersions.sql'; New = 'BiosVersions\Devices.sql'
       Columns = 'Status', 'NewestVersion', 'AgeYears', 'GenMedianAge', 'AllMedianAge'; OldParams = @{}; NewParams = @{} }
    @{ Report = 'Disk space'; Old = 'DiskSpace\DiskSpace.sql'; New = 'DiskSpace\Devices.sql'
       Columns = 'Status', 'FreeGB', 'SizeGB', 'GBPerWeek', 'DaysToLow', 'GenMedianFreeGB'; OldParams = @{ LowGB = 10; Days = 30 }; NewParams = @{ LowGB = '10'; Days = '30' } }
    @{ Report = 'Boot times and crashes'; Old = 'BootTimesAndCrashes\BootTimesAndCrashes.sql'; New = 'BootTimes\Devices.sql'
       Columns = 'DataStatus', 'Boots', 'TimedBoots', 'MedianBoot', 'BlueScreens', 'PowerLosses', 'TopBugcheck', 'ModelMedian'; OldParams = @{ Days = 30 }; NewParams = @{ Days = '30' }
       Needs = 'v_GS_LAYER8_BOOT' }
)

foreach ($p in $pairs) {
    $oldPath = Join-Path $OldRepo ('reports\' + $p.Old)
    if (-not (Test-Path -LiteralPath $oldPath)) { Add-Result FAIL $p.Report "no old query at $oldPath"; continue }
    if ($p.ContainsKey('Needs')) {
        $has = Invoke-Rows "SELECT CASE WHEN OBJECT_ID(N'dbo.$($p.Needs)') IS NULL THEN 0 ELSE 1 END AS Has" @{}
        if ($has.Rows[0].Has -eq 0) {
            $new = Invoke-Rows (Read-Layer8Query (Join-Path $reports ('Queries\' + $p.New))) (@{ UserSIDs = 'disabled'; CollID = $CollID } + $p.NewParams)
            if ($new.Rows.Count -eq 0) { Add-Result PASS "$($p.Report), no collector" 'the new query returns no rows and no error, as designed' }
            else { Add-Result FAIL "$($p.Report), no collector" "the new query returned $($new.Rows.Count) row(s) without the collector" }
            continue
        }
    }
    try {
        $old = Invoke-Rows ([System.IO.File]::ReadAllText($oldPath)) (@{ UserSIDs = 'disabled'; CollectionID = $CollID } + $p.OldParams)
        $new = Invoke-Rows (Read-Layer8Query (Join-Path $reports ('Queries\' + $p.New))) (@{ UserSIDs = 'disabled'; CollID = $CollID } + $p.NewParams)
    }
    catch { Add-Result FAIL $p.Report $_.Exception.GetBaseException().Message; continue }

    $oldBy = @{}; foreach ($r in $old.Rows) { $oldBy[[string]$r['Device']] = $r }
    $newBy = @{}; foreach ($r in $new.Rows) { $newBy[[string]$r['Device']] = $r }
    $onlyOld = @($oldBy.Keys | Where-Object { -not $newBy.ContainsKey($_) })
    $onlyNew = @($newBy.Keys | Where-Object { -not $oldBy.ContainsKey($_) })
    Add-Result INFO $p.Report "old $($old.Rows.Count) row(s), new $($new.Rows.Count)"
    if ($onlyOld.Count) { Add-Result WARN "$($p.Report), devices only in the old report" "$($onlyOld.Count) (decommissioned records are left out now)" }
    if ($onlyNew.Count) { Add-Result FAIL "$($p.Report), devices only in the new report" "$($onlyNew.Count)" }

    foreach ($col in $p.Columns) {
        if (-not $old.Columns.Contains($col)) { Add-Result INFO "$($p.Report), $col" 'not in the old query; skipped'; continue }
        if (-not $new.Columns.Contains($col)) { Add-Result FAIL "$($p.Report), $col" 'missing from the new query'; continue }
        $diff = @()
        foreach ($d in $oldBy.Keys) {
            if (-not $newBy.ContainsKey($d)) { continue }
            $a = $oldBy[$d][$col]; $b = $newBy[$d][$col]
            $sa = if ($a -is [System.DBNull]) { '' } else { "$a".Trim() }
            $sb = if ($b -is [System.DBNull]) { '' } else { "$b".Trim() }
            if ($sa -ne $sb) {
                $na = 0.0; $nb = 0.0
                if ([double]::TryParse($sa, [ref]$na) -and [double]::TryParse($sb, [ref]$nb) -and [math]::Abs($na - $nb) -lt 0.051) { continue }
                $diff += "${d}: '$sa' -> '$sb'"
            }
        }
        if (-not $diff.Count) { Add-Result PASS "$($p.Report), $col" 'same on every device' }
        else {
            $kind = if ($col -in 'Release', 'Windows') { 'WARN' } else { 'FAIL' }
            Add-Result $kind "$($p.Report), $col" "$($diff.Count) device(s) differ"
            $diff | Select-Object -First 5 | ForEach-Object { Write-Host "        $_" -ForegroundColor DarkGray }
        }
    }
}
$conn.Close()

$fails = @($results | Where-Object Result -eq 'FAIL').Count
$pass = @($results | Where-Object Result -eq 'PASS').Count
$dir = Join-Path $PSScriptRoot 'Results'
if (-not (Test-Path -LiteralPath $dir)) { $null = New-Item -ItemType Directory -Path $dir }
$out = Join-Path $dir ('Port-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.md')
$md = @("# Layer8 port check, $(Get-Date -Format 'yyyy-MM-dd HH:mm')", '', "$pass PASS, $fails FAIL", '', '| Result | Check | Detail |', '|---|---|---|')
$md += $results | ForEach-Object { "| $($_.Result) | $($_.Check) | $($_.Detail -replace '\|', '/') |" }
Set-Content -LiteralPath $out -Value $md -Encoding UTF8
Write-Host ''
Write-Host "$pass PASS, $fails FAIL. Report: $out"
exit $fails
