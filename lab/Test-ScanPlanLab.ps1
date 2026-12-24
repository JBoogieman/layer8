<#
    Lab check of New-ScanPlan.ps1 against the real site. Read-only on the site.
    Makes two scans from the lab's own inventory, so the right answers are known:
      "same": each device's findings ask for exactly the version it has: Looks fixed (or the client is old or gone).
      "newer": they ask for version 999, or one Windows revision higher: never Looks fixed.
    A real application of the site is asked for at its own version, and its states are shown next to the console's counts.
    Usage: powershell -File Test-ScanPlanLab.ps1 -SiteServer cm01.lab.internal -Reports C:\...\layer8\Reports
#>
param([Parameter(Mandatory)][string]$SiteServer, [Parameter(Mandatory)][string]$Reports)
$ErrorActionPreference = 'Stop'
. (Join-Path $Reports 'Layer8Reports.Common.ps1')
$site = Get-Layer8Site -SiteServer $SiteServer
function Ask([string]$Wql) { Get-WmiObject -ComputerName $site.Provider -Namespace $site.Namespace -Query $Wql }
$pass = 0; $fail = 0
function Check([bool]$Ok, [string]$What) { if ($Ok) { $script:pass++; Write-Host "PASS  $What" -ForegroundColor Green } else { $script:fail++; Write-Host "FAIL  $What" -ForegroundColor Red } }
$root = Join-Path ([System.IO.Path]::GetTempPath()) ('scanplan-lab-' + (Get-Date).ToString('HHmmss'))
$null = New-Item -ItemType Directory -Path $root

$build = @{}
foreach ($d in Ask 'SELECT ResourceID, BuildExt FROM SMS_R_System') { $build[[int]$d.ResourceID] = [string]$d.BuildExt }
$devices = @{}
foreach ($d in Ask 'SELECT ResourceID, Name, IsClient, ClientActiveStatus FROM SMS_CombinedDeviceResources') {
    if ($d.Name -match ' ') { continue }   # the site's own "Unknown Computer" records
    $devices[[int]$d.ResourceID] = [pscustomobject]@{ Name = [string]$d.Name; Client = "$($d.IsClient)" -match '^(1|True)$'; Active = "$($d.ClientActiveStatus)" -eq '1' }
}
Write-Host "$($devices.Count) devices, $(@($devices.Values | Where-Object { $_.Client }).Count) with a client, $(@($devices.Values | Where-Object { $_.Active }).Count) active"

# Programs whose name in the scan and in inventory are known to belong together.
$programs = [ordered]@{ 'Google Chrome' = '^Google Chrome$'; 'Microsoft Edge (Chromium)' = '^Microsoft Edge$'; 'Mozilla Firefox' = '^Mozilla Firefox(?!.*ESR)'; '7-Zip' = '^7-Zip'; 'Notepad++' = '^Notepad\+\+'; 'Microsoft Edge WebView2 Runtime' = '^Microsoft Edge WebView2 Runtime$' }
$has = @{}
foreach ($class in 'SMS_G_System_ADD_REMOVE_PROGRAMS', 'SMS_G_System_ADD_REMOVE_PROGRAMS_64') {
    foreach ($p in Ask "SELECT ResourceID, DisplayName, Version FROM $class") {
        if (-not $devices.ContainsKey([int]$p.ResourceID)) { continue }
        foreach ($name in $programs.Keys) { if ($p.DisplayName -match $programs[$name] -and $p.Version -match '^\d+(\.\d+)+$') { $has["$name|$($p.ResourceID)"] = [string]$p.Version } }
    }
}
$scan = @{ same = @(); newer = @() }
function Finding($Id, $Name, $Output) { [pscustomobject]@{ Host = $devices[$Id].Name + '.lab.example'; Name = $Name; Risk = 'High'; CVE = ''; Solution = ''; 'Plugin Output' = $Output } }
foreach ($key in $has.Keys) {
    $name, $id = $key -split '\|'
    foreach ($kind in 'same', 'newer') {
        $want = if ($kind -eq 'same') { $has[$key] } else { '999.0' }
        $scan[$kind] += Finding ([int]$id) "$name < $want" "`n  Path              : C:\Program Files\x`n  Installed version : $($has[$key])`n  Fixed version     : $want`n"
    }
}
foreach ($id in @($devices.Keys)) {
    if ($build[$id] -notmatch '^10\.0\.(\d{5})\.(\d+)$') { continue }
    $b = $Matches[1]; $u = [int]$Matches[2]
    $scan.same += Finding $id 'KB5000001: Windows Security Update' "`n    Remote version : 10.0.$b.1`n    Should be      : 10.0.$b.$u`n"
    $scan.newer += Finding $id 'KB5000001: Windows Security Update' "`n    Remote version : 10.0.$b.1`n    Should be      : 10.0.$b.$($u + 1)`n"
}
$app = @(Ask 'SELECT LocalizedDisplayName, SoftwareVersion, ModelName, IsDeployed FROM SMS_ApplicationLatest' | Where-Object { "$($_.IsDeployed)" -match '^(1|True)$' -and $_.SoftwareVersion -match '^\d+(\.\d+)+$' }) | Select-Object -First 1
$appFix = $null
if ($app) {
    $appFix = [string]$app.LocalizedDisplayName
    foreach ($id in $devices.Keys) { $scan.same += Finding $id "$appFix < $($app.SoftwareVersion)" "`n  Fixed version     : $($app.SoftwareVersion)`n" }
}
$plans = @{}
foreach ($kind in 'same', 'newer') {
    $csv = Join-Path $root "$kind.csv"
    $scan[$kind] | Export-Csv -LiteralPath $csv -NoTypeInformation -Encoding UTF8
    $t = [System.Diagnostics.Stopwatch]::StartNew()
    & (Join-Path $Reports 'New-ScanPlan.ps1') -Csv $csv -SiteServer $SiteServer -OutDir (Join-Path $root $kind) -NoOpen
    Write-Host ("      {0:N0} s" -f $t.Elapsed.TotalSeconds)
    $dir = (Get-ChildItem -LiteralPath (Join-Path $root $kind) -Directory | Select-Object -Last 1).FullName
    $plans[$kind] = @(Import-Csv -LiteralPath (Join-Path $dir 'devices.csv'))
    $plans["$kind page"] = Join-Path $dir 'Scan action plan.html'
}
$byName = @{}; foreach ($d in $devices.Values) { if (-not $byName[$d.Name] -or $d.Client) { $byName[$d.Name] = $d } }
$mine = @($plans.same | Where-Object { $_.Fix -ne $appFix })
$wrong = @($mine | Where-Object { $d = $byName[$_.Device]; $_.State -ne $(if (-not $d.Client) { 'No client' } else { 'Looks fixed' }) })
Check ($mine.Count -gt 0 -and -not $wrong) "asked for the version it has: all $($mine.Count) answers right"
$wrong | Select-Object -First 10 | ForEach-Object { Write-Host "      $($_.Fix), $($_.Device): $($_.State), has $($_.'Version it has'), wants $($_.'Version wanted')" }
$wrong = @($plans.newer | Where-Object { $d = $byName[$_.Device]; $want = if (-not $d.Client) { '^No client$' } elseif (-not $d.Active) { '^Client stopped reporting$' } else { '^(Needs it|Not in inventory)$' }; $_.State -notmatch $want })
Check ($plans.newer.Count -gt 0 -and -not $wrong) "asked for a newer version: all $($plans.newer.Count) answers right"
$wrong | Select-Object -First 10 | ForEach-Object { Write-Host "      $($_.Fix), $($_.Device): $($_.State), has $($_.'Version it has'), wants $($_.'Version wanted')" }
if ($app) {
    Write-Host "Application '$appFix' $($app.SoftwareVersion), by the plan:"
    $plans.same | Where-Object { $_.Fix -eq $appFix } | Group-Object State | ForEach-Object { Write-Host "      $($_.Count) $($_.Name)" }
    Write-Host '   by the site (deployment summary):'
    Ask "SELECT * FROM SMS_DeploymentSummary WHERE FeatureType = 1" | Where-Object { ($_.ModelName -replace '/\d+$', '') -eq $app.ModelName } | ForEach-Object { Write-Host "      $($_.CollectionName): targeted $($_.NumberTargeted), success $($_.NumberSuccess), in progress $($_.NumberInProgress), error $($_.NumberErrors), other $($_.NumberOther), unknown $($_.NumberUnknown)" }
}
Write-Host "Pages: $($plans['same page'])`n       $($plans['newer page'])"
Write-Host "$pass PASS, $fail FAIL"
exit $fail
