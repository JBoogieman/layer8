<#
.SYNOPSIS
    Turns a vulnerability scan's CSV into a plan: what to fix, on which devices, and what the site already has for it.

.DESCRIPTION
    Takes the CSV your security team exports from Tenable (Vulnerability Management, Nessus or Security Center; any
    CSV with a device column and a finding or CVE column works) and:
      1. boils its findings down to fixes: ten "Google Chrome < x" findings are one fix, the highest version asked for,
      2. finds the devices in ConfigMgr, and sets aside the ones no deployment will reach,
      3. checks inventory: the scan is days old, so some are fixed already,
      4. looks for an application, package or update that's new enough, where it's deployed and where it fails,
      5. writes the plan, worst first: a page to read, two CSVs, and a list of device names per fix.
    Given a folder, it takes the newest CSV in it and compares with the last run: new, still open, gone.

    Read-only: it reads the site through the SMS Provider with your own sign-in and changes nothing on it. Nothing
    is sent anywhere. The plan lists every weak spot of every device, so keep its folder as private as the scan.

    Windows PowerShell 5.1, nothing to install. You need rights to read collections, applications and deployments.

.PARAMETER Csv
    The scan's CSV, or the folder the file lands in every week.

.PARAMETER SiteServer
    The server with the SMS Provider (usually the site server). Asked for if left out.

.PARAMETER OutDir
    Where the plans go, a folder per run. Default: Scan plans in your Documents.

.PARAMETER HostColumn
    The column with the device's name, if the script picks the wrong one or can't tell.

.PARAMETER NoOpen
    Don't open the page when it's done.

.PARAMETER InstallTask
    Makes a scheduled task that does this every week, after y/n. It runs as you, while you're signed in.

.PARAMETER Day
    The task's day. Default: Monday.

.PARAMETER At
    The task's time. Default: 08:00.

.PARAMETER SiteData
    For trying it without a site: a folder with a CSV per SMS Provider class (Test\Test-ScanPlan.ps1 makes one).

.EXAMPLE
    .\Reports\New-ScanPlan.ps1 -Csv C:\Scans\weekly.csv -SiteServer cm01.contoso.com
.EXAMPLE
    .\Reports\New-ScanPlan.ps1 -Csv \\server\share\Scans -SiteServer cm01.contoso.com -InstallTask
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Csv,
    [string]$SiteServer,
    [string]$OutDir,
    [string]$HostColumn,
    [switch]$NoOpen,
    [switch]$InstallTask,
    [ValidateSet('Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday')][string]$Day = 'Monday',
    [ValidatePattern('^\d{1,2}:\d{2}$')][string]$At = '08:00',
    [string]$SiteData
)
Set-StrictMode -Version 2
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Layer8Reports.Common.ps1')
$parts = Join-Path $PSScriptRoot 'ScanPlan'
$clock = [System.Diagnostics.Stopwatch]::StartNew()
function Say([string]$Text) { Write-Host ('{0,5:0} s  {1}' -f $clock.Elapsed.TotalSeconds, $Text) }

# --- The file --------------------------------------------------------------------------------------------------
if (-not (Test-Path -LiteralPath $Csv)) { throw "There's no $Csv." }
$file = Get-Item -LiteralPath $Csv
if ($file.PSIsContainer) {
    $file = Get-ChildItem -LiteralPath $file.FullName -File | Where-Object { $_.Extension -eq '.csv' } | Sort-Object LastWriteTime | Select-Object -Last 1
    if (-not $file) { throw "There's no CSV file in $Csv." }
}
if (-not $OutDir) { $OutDir = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'Scan plans' }
$OutDir = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutDir)
if (-not $SiteServer -and -not $SiteData) { $SiteServer = Read-Host 'Site server (the one with the SMS Provider)' }

# --- The weekly task ---------------------------------------------------------------------------------------------
if ($InstallTask) {
    $source = (Get-Item -LiteralPath $Csv).FullName
    if (-not (Get-Item -LiteralPath $Csv).PSIsContainer) { throw 'For the weekly task, give -Csv the folder the scan lands in, not one file.' }
    foreach ($p in $source, $OutDir, $SiteServer, $HostColumn) { if ($p -and $p.Contains('"')) { throw "A quote can't be part of $p." } }
    $taskArgs = '-NoProfile -ExecutionPolicy Bypass -File "{0}" -Csv "{1}" -SiteServer "{2}" -OutDir "{3}" -NoOpen' -f $PSCommandPath, $source.TrimEnd('\'), $SiteServer, $OutDir.TrimEnd('\')
    if ($HostColumn) { $taskArgs += ' -HostColumn "{0}"' -f $HostColumn }
    Write-Host "Task:   Scan action plan, every $Day at $At, as $([Environment]::UserDomainName)\$([Environment]::UserName) while signed in"
    Write-Host "Reads:  the newest CSV in $source"
    Write-Host "Writes: a folder per run in $OutDir"
    if ((Read-Host 'Make this task? (y/n)') -ne 'y') { Write-Host 'Nothing made.'; return }
    $action = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument $taskArgs
    $trigger = New-ScheduledTaskTrigger -Weekly -DaysOfWeek $Day -At $At
    $settings = New-ScheduledTaskSettingsSet -StartWhenAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries
    $null = Register-ScheduledTask -TaskName 'Scan action plan' -Action $action -Trigger $trigger -Settings $settings -Description 'Turns the newest vulnerability scan into a plan. Read-only.' -Force
    Write-Host "Made. To remove it: Unregister-ScheduledTask -TaskName 'Scan action plan'"
    return
}

# --- What it knows about findings ----------------------------------------------------------------------------------
if (-not ('ScanPlanner.Planner' -as [type])) {
    $more = @{}
    if ($PSVersionTable.PSEdition -ne 'Core') { $more['ReferencedAssemblies'] = 'System.Core' }
    try { Add-Type -TypeDefinition ([System.IO.File]::ReadAllText((Join-Path $parts 'ScanPlan.cs'))) @more }
    catch { throw "This PC doesn't let PowerShell compile the script's helper (ScanPlan\ScanPlan.cs), usually an application control policy. Run it on another one. $($_.Exception.Message)" }
}
$json = [System.IO.File]::ReadAllText((Join-Path $parts 'scan-rules.json')) | ConvertFrom-Json
$rules = New-Object 'System.Collections.Generic.List[ScanPlanner.Rule]'
foreach ($r in $json.Rules) {
    $has = @{}
    foreach ($p in $r.PSObject.Properties) { $has[$p.Name] = $p.Value }
    $rule = New-Object ScanPlanner.Rule
    $rule.Name = $has['Name']; $rule.Kind = $has['Kind']; $rule.Do = $has['Do']; $rule.Branches = [bool]$has['Branches']
    $rule.Finding = [ScanPlanner.Rule]::Pattern($has['Finding'])
    $rule.NotInstalled = [ScanPlanner.Rule]::Pattern($has['NotInstalled'])
    $rule.NotApp = [ScanPlanner.Rule]::Pattern($has['NotApp'])
    $rule.VersionFromName = [ScanPlanner.Rule]::Pattern($has['VersionFromName'])
    if ($has['Installed']) { $rule.Installed = [string[]]@($has['Installed']) }
    if ($has['App']) { $rule.App = [regex[]]@($has['App'] | ForEach-Object { [ScanPlanner.Rule]::Pattern($_) }) }
    $rules.Add($rule)
}
$errorWords = New-Object 'System.Collections.Generic.Dictionary[uint32,string]'
foreach ($p in $json.Errors.PSObject.Properties) { $errorWords[[uint32]$p.Name] = $p.Value }
$exploited = New-Object 'System.Collections.Generic.Dictionary[string,ScanPlanner.ExploitedFlaw]'
$listDate = ''
foreach ($line in [System.IO.File]::ReadAllLines((Join-Path $parts 'known-exploited.csv'))) {
    if ($line -match '^#.*?(\d{4}-\d\d-\d\d)') { $listDate = $Matches[1]; continue }
    $c = $line.Split(',')
    if ($c[0] -notlike 'CVE-*') { continue }
    $flaw = New-Object ScanPlanner.ExploitedFlaw
    $flaw.Due = [datetime]::ParseExact($c[1], 'yyyy-MM-dd', [cultureinfo]::InvariantCulture)
    $flaw.Ransomware = $c[2] -eq '1'
    $exploited[$c[0]] = $flaw
}

# --- 1. Read the scan ------------------------------------------------------------------------------------------------
Say "Reading $($file.Name) ($('{0:N1}' -f ($file.Length / 1MB)) MB, from $($file.LastWriteTime.ToString('g')))"
$plan = New-Object ScanPlanner.Planner -ArgumentList $rules, $exploited, $errorWords
$problem = $plan.Load($file.FullName, $HostColumn)
if ($problem) {
    Write-Host $problem -ForegroundColor Yellow
    Write-Host "Its columns: $($plan.Header -join ', ')"
    throw "Can't make a plan from $($file.Name)."
}
Say ("{0:N0} rows about {1:N0} devices. Device name from: {2}. Finding from: {3}." -f $plan.Rows, $plan.ScannedDevices.Count, $plan.HostColumns, $plan.FindingColumn)
if ($plan.SkippedNoDevice) { Write-Host ("         {0:N0} rows have no device or no finding, and are left out." -f $plan.SkippedNoDevice) -ForegroundColor Yellow }

# --- 2. What the site knows --------------------------------------------------------------------------------------------
if (-not $SiteData) { $site = Get-Layer8Site -SiteServer $SiteServer }

function Read-Site {
    # Rows of an SMS Provider class. Every read of the site goes through here, and it only ever selects.
    param([string]$Class, [string[]]$Columns, [string]$Where)
    if ($SiteData) {
        $path = Join-Path $SiteData "$Class.csv"
        if (Test-Path -LiteralPath $path) { Import-Csv -LiteralPath $path }
        return
    }
    $wql = "SELECT $($Columns -join ', ') FROM $Class"
    if ($Where) { $wql += " WHERE $Where" }
    Get-WmiObject -ComputerName $site.Provider -Namespace $site.Namespace -Query $wql
}
function ConvertTo-Wql([string]$Text) { $Text.Replace('\', '\\').Replace("'", "\'") }
function Test-Yes($Value) { "$Value" -eq 'True' -or "$Value" -eq '1' }

$builds = @{}
foreach ($d in Read-Site SMS_R_System ResourceID, BuildExt 'BuildExt IS NOT NULL') { $builds[[int]$d.ResourceID] = [string]$d.BuildExt }
$known = 0
foreach ($d in Read-Site SMS_CombinedDeviceResources ResourceID, Name, IsClient, ClientActiveStatus, LastActiveTime) {
    if (-not $plan.ScannedDevices.Contains([ScanPlanner.Planner]::ShortName([string]$d.Name))) { continue }
    $seen = [string]$d.LastActiveTime
    if ($seen -match '^(\d{4})(\d\d)(\d\d)(\d\d)(\d\d)') { $seen = '{0}-{1}-{2}' -f $Matches[1], $Matches[2], $Matches[3] }
    $plan.AddDevice([int]$d.ResourceID, [string]$d.Name, (Test-Yes $d.IsClient), (Test-Yes $d.ClientActiveStatus), $builds[[int]$d.ResourceID], $seen)
    $known++
}
Say ("Devices read from the site: {0:N0} of the scan's are there" -f $known)
$plan.Boil()

# A query per program would take minutes on a big site, so each query asks for twenty names.
$products = @($plan.Products)
$ask = @(foreach ($product in $products) {
    foreach ($name in $product.Installed) {
        # In WQL's LIKE, _ and [ mean something; in a program's name they don't.
        [pscustomobject]@{ Product = $product
            Where = "DisplayName LIKE '" + (ConvertTo-Wql ($name.Replace('[', '[[]').Replace('_', '[_]'))) + "'"
            Match = New-Object regex -ArgumentList ('^' + [regex]::Escape($name).Replace('%', '.*') + '$'), 'IgnoreCase, CultureInvariant' }
    }
})
for ($n = 0; $n -lt $ask.Count; $n += 20) {
    $some = @($ask | Select-Object -Skip $n -First 20)
    Write-Progress -Activity 'Reading what is installed' -Status "$($n + $some.Count) of $($ask.Count) names" -PercentComplete (100 * $n / $ask.Count)
    foreach ($class in 'SMS_G_System_ADD_REMOVE_PROGRAMS', 'SMS_G_System_ADD_REMOVE_PROGRAMS_64') {
        foreach ($p in Read-Site $class ResourceID, DisplayName, Version (@($some | ForEach-Object { $_.Where }) -join ' OR ')) {
            foreach ($one in $some) { if ($one.Match.IsMatch([string]$p.DisplayName)) { $plan.AddProgram($one.Product, [int]$p.ResourceID, [string]$p.DisplayName, [string]$p.Version) } }
        }
    }
}
Write-Progress -Activity 'Reading what is installed' -Completed
Say "Inventory read for $($products.Count) programs"

foreach ($a in Read-Site SMS_ApplicationLatest LocalizedDisplayName, SoftwareVersion, ModelName, IsDeployed, IsExpired, IsSuperseded) {
    if ((Test-Yes $a.IsExpired) -or (Test-Yes $a.IsSuperseded)) { continue }
    $plan.AddSoftware('application', [string]$a.LocalizedDisplayName, [string]$a.SoftwareVersion, [string]$a.ModelName, (Test-Yes $a.IsDeployed))
}
foreach ($a in Read-Site SMS_Package Name, Version, PackageID) { $plan.AddSoftware('package', [string]$a.Name, [string]$a.Version, [string]$a.PackageID, $false) }
# Third-party updates have the version in their title; Windows and Office updates aren't matched to a program.
foreach ($a in Read-Site SMS_SoftwareUpdate LocalizedDisplayName, ArticleID, IsDeployed, IsExpired, IsSuperseded, CI_UniqueID "IsExpired = 0 AND IsSuperseded = 0 AND NOT LocalizedDisplayName LIKE '%(KB%'") {
    if ((Test-Yes $a.IsExpired) -or (Test-Yes $a.IsSuperseded) -or [string]$a.LocalizedDisplayName -match '\(KB\d+\)') { continue }
    $plan.AddSoftware('update', [string]$a.LocalizedDisplayName, '', [string]$a.CI_UniqueID, (Test-Yes $a.IsDeployed))
}
$plan.Match()

$wanted = @{}
foreach ($fix in $plan.Fixes) { foreach ($s in $fix.Ready) { if ($s.Kind -eq 'application' -and $s.Deployed) { $wanted[$s.Id] = $s } } }
$read = 0
if ($wanted.Count) {
    foreach ($d in @(Read-Site SMS_DeploymentSummary AssignmentID, ModelName, CollectionID, CollectionName, DeploymentIntent, DesiredConfigType, FeatureType 'FeatureType = 1')) {
        $app = $wanted[([string]$d.ModelName -replace '/\d+$', '')]
        if (-not $app -or [int]$d.FeatureType -ne 1 -or [int]$d.DesiredConfigType -eq 2) { continue }
        $read++
        $required = [int]$d.DeploymentIntent -eq 1
        $id = [string]$d.AssignmentID
        $collection = [string]$d.CollectionName
        $codes = @{}
        foreach ($e in Read-Site SMS_AppDeploymentErrorAssetDetails MachineID, ErrorCode, AssignmentID "AssignmentID = $id") {
            if ([string]$e.AssignmentID -eq $id -and $e.ErrorCode) { $codes[[int]$e.MachineID] = [uint32]([int64]$e.ErrorCode -band 0xFFFFFFFFL) }
        }
        foreach ($m in Read-Site SMS_AppDeploymentAssetDetails MachineID, AppStatusType, AssignmentID "AssignmentID = $id") {
            if ([string]$m.AssignmentID -ne $id) { continue }
            $code = [uint32]0
            if ($codes.ContainsKey([int]$m.MachineID)) { $code = $codes[[int]$m.MachineID] }
            $plan.AddStatus($app, [int]$m.MachineID, [int]$m.AppStatusType, $required, $code, $collection)
        }
        # Targeted devices that haven't said anything yet have no status row.
        foreach ($m in Read-Site SMS_FullCollectionMembership ResourceID, CollectionID, ResourceType "CollectionID = '$(ConvertTo-Wql ([string]$d.CollectionID))' AND ResourceType = 5") {
            if ([string]$m.CollectionID -eq [string]$d.CollectionID -and [int]$m.ResourceType -eq 5) { $plan.AddStatus($app, [int]$m.ResourceID, 4, $required, 0, $collection) }
        }
    }
}
Say "Applications, packages and updates checked, and the status of $read deployments"

# --- 3. The plan ---------------------------------------------------------------------------------------------------------
$plan.Judge((Get-Date))
$null = New-Item -ItemType Directory -Path $OutDir -Force
# The last run that was about another file: running twice on one file shouldn't make everything "still open".
$scanId = '{0}|{1}|{2}' -f $file.Name, $file.Length, $file.LastWriteTimeUtc.ToString('s')
$last = $null
foreach ($run in Get-ChildItem -LiteralPath $OutDir -Directory | Sort-Object Name -Descending) {
    $info = Join-Path $run.FullName 'run.json'
    if (-not (Test-Path -LiteralPath $info) -or -not (Test-Path -LiteralPath (Join-Path $run.FullName 'devices.csv'))) { continue }
    $about = [System.IO.File]::ReadAllText($info) | ConvertFrom-Json
    if ($about.Scan -eq $scanId) { continue }
    $last = $about
    $plan.Compare((Join-Path $run.FullName 'devices.csv'))
    break
}

$dir = Join-Path $OutDir ('Scan plan ' + (Get-Date).ToString('yyyy-MM-dd HHmmss'))
$lists = Join-Path $dir 'Device lists'
$null = New-Item -ItemType Directory -Path $lists -Force
$excel = New-Object System.Text.UTF8Encoding($true)
$bad = '[' + [regex]::Escape(-join ([char[]]'<>:"/\|?*' + [char[]](0..31))) + ']'
foreach ($fix in $plan.Fixes) {
    $name = ($fix.Name -replace $bad, '-').Trim(' .')
    if ($name.Length -gt 60) { $name = $name.Substring(0, 60).Trim() }
    $used = @{}
    foreach ($step in $fix.Steps) {
        $label = $step.Action.ToLowerInvariant()
        if ($used[$label]) { $used[$label]++; $label = "$label $($used[$label])" } else { $used[$label] = 1 }
        $step.List = '{0:000} {1} - {2}.txt' -f $fix.Number, $name, $label
        [System.IO.File]::WriteAllLines((Join-Path $lists $step.List), [ScanPlanner.Planner]::Names($fix, $step))
    }
}
[System.IO.File]::WriteAllLines((Join-Path $dir 'devices.csv'), $plan.DeviceRows(), $excel)

$rows = New-Object System.Collections.Generic.List[string]
$rows.Add([ScanPlanner.Planner]::CsvRow('Number', 'Fix', 'Version', 'Action', 'What to do', 'Severity', 'Known exploited', 'Fix by', 'Past date', 'Devices open', 'Looks fixed', "Can't reach", 'New', 'Still open', 'Gone', 'CVEs', 'Findings'))
foreach ($fix in $plan.Fixes) {
    $away = $fix.Count('NotFound') + $fix.Count('NoClient') + $fix.Count('NotActive')
    $version = ''; if ($fix.Version) { $version = $(if ($fix.Over) { 'newer than ' } else { '' }) + $fix.Version }
    $due = ''; if ($fix.Due) { $due = $fix.Due.ToString('yyyy-MM-dd') }
    $week = '', '', ''; if ($plan.Compared) { $week = $fix.New, $fix.Still, $fix.Gone }
    $rows.Add([ScanPlanner.Planner]::CsvRow($fix.Number, $fix.Name, $version, $fix.Action, (@($fix.Steps | ForEach-Object { $_.Text }) -join ' '), [ScanPlanner.Planner]::SeverityText($fix.Severity),
        $(if ($fix.Exploited) { 'Yes' } else { '' }), $due, $(if ($fix.PastDue) { 'Yes' } else { '' }), $fix.Open, $fix.Count('Fixed'), $away, $week[0], $week[1], $week[2], (@($fix.Cves | Sort-Object) -join ' '), (@($fix.Findings) -join '; ')))
}
[System.IO.File]::WriteAllLines((Join-Path $dir 'plan.csv'), $rows, $excel)

# --- 4. The page ------------------------------------------------------------------------------------------------------------
function Esc([string]$Text) { [System.Net.WebUtility]::HtmlEncode($Text) }
function Num($Value) { ([int]$Value).ToString('N0', [cultureinfo]::InvariantCulture) }
$open = @($plan.Fixes | Where-Object { $_.Open -gt 0 })
$age = [int][math]::Floor(((Get-Date) - $file.LastWriteTime).TotalDays)
$notes = New-Object System.Collections.Generic.List[string]
if ($age -gt 8) { $notes.Add("This scan is $age days old. Their weekly scan or its export may not have run: ask before you chase it.") }
if ($plan.SkippedNoDevice) { $notes.Add("$(Num $plan.SkippedNoDevice) rows of the scan have no device or no finding, and aren't in this plan.") }
if ($listDate -and ((Get-Date) - [datetime]$listDate).TotalDays -gt 60) { $notes.Add("The list of known exploited flaws is from $listDate. A newer copy comes with a newer download of these scripts.") }

$away = New-Object System.Collections.Generic.HashSet[string]
$hitOpen = New-Object System.Collections.Generic.HashSet[string]
foreach ($fix in $plan.Fixes) {
    foreach ($hit in $fix.Hits.Values) {
        if ([int]$hit.State -ge 7) { $null = $away.Add($hit.Name) } elseif ([int]$hit.State -lt 6) { $null = $hitOpen.Add($hit.Name) }
    }
}
$tiles = @(
    @('Fixes to make', (Num $open.Count), ''),
    @('Devices that need one', (Num $hitOpen.Count), ''),
    @('Known exploited', (Num @($open | Where-Object { $_.Exploited }).Count), 'bad'),
    @("Past CISA's date", (Num @($open | Where-Object { $_.PastDue }).Count), 'bad'),
    @("Can't reach", "$(Num $away.Count) devices", '')
)
if ($plan.Compared) {
    $newAll = 0; $goneAll = $plan.GoneDevices
    foreach ($fix in $plan.Fixes) { $newAll += $fix.New; $goneAll += $fix.Gone }
    $tiles += , @('Since the last scan', "$(Num $newAll) new, $(Num $goneAll) gone", '')
}

$h = New-Object System.Text.StringBuilder
$null = $h.Append(@'
<!DOCTYPE html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>Scan action plan</title>
<style>
:root{--bg:#f5f6f8;--card:#fff;--ink:#1d2733;--dim:#5b6775;--line:#dde2e8;--bad:#b3261e;--badbg:#fbe9e7;--chip:#e7ecf2;--link:#1f5f99}
@media (prefers-color-scheme:dark){:root{--bg:#14181d;--card:#1c2229;--ink:#e6eaef;--dim:#9aa6b2;--line:#303943;--bad:#ff9a90;--badbg:#43211f;--chip:#2b343e;--link:#8cc0f0}}
*{box-sizing:border-box}body{margin:0;background:var(--bg);color:var(--ink);font:15px/1.5 "Segoe UI",system-ui,sans-serif}
main{max-width:1100px;margin:0 auto;padding:28px 20px 60px}h1{font-size:26px;margin:0 0 2px}p{margin:0 0 8px}.dim{color:var(--dim)}a{color:var(--link)}
.tiles{display:flex;flex-wrap:wrap;gap:10px;margin:18px 0}.tile{background:var(--card);border:1px solid var(--line);border-radius:8px;padding:10px 16px;flex:1 1 150px}
.tile b{display:block;font-size:22px;font-weight:600}.tile.bad b{color:var(--bad)}.note{background:var(--badbg);border-radius:8px;padding:10px 14px;margin:0 0 8px}
.pick{display:flex;flex-wrap:wrap;gap:6px;margin:0 0 12px}.pick button{font:inherit;font-size:14px;color:inherit;background:var(--card);border:1px solid var(--line);border-radius:16px;padding:4px 12px;cursor:pointer}
.pick button[aria-pressed=true]{background:var(--ink);color:var(--bg);border-color:var(--ink)}
details{background:var(--card);border:1px solid var(--line);border-radius:8px;margin:0 0 8px}summary{display:grid;grid-template-columns:34px 1fr 130px 150px;gap:12px;align-items:center;padding:11px 16px;cursor:pointer;list-style:none}
summary::-webkit-details-marker{display:none}summary:hover{background:var(--chip);border-radius:8px}.no{color:var(--dim);text-align:right}.name{font-weight:600;overflow-wrap:anywhere}.name small{display:block;font-weight:400;font-size:13px;color:var(--dim)}
.name small em{font-style:normal;color:var(--bad);font-weight:600}.act{background:var(--chip);border-radius:6px;padding:3px 10px;text-align:center;font-size:14px;white-space:nowrap}.count{text-align:right}.count small{display:block;color:var(--dim);font-size:13px}
.in{border-top:1px solid var(--line);padding:12px 16px 14px 62px}.in ul{margin:0 0 10px;padding-left:18px}.in li{margin:0 0 6px}.in .dim{font-size:13px;overflow-wrap:anywhere}h2{font-size:18px;margin:26px 0 8px}
@media (max-width:700px){summary{grid-template-columns:1fr auto}.no{display:none}.act{justify-self:end}.count{grid-column:1/-1;text-align:left}.count small{display:inline;margin-left:8px}.in{padding-left:16px}}
@media print{.pick{display:none}details{break-inside:avoid}}
</style></head><body><main>
'@)
$null = $h.Append("<h1>Scan action plan</h1><p class=`"dim`">$(Esc $file.Name), from $(Esc $file.LastWriteTime.ToString('D')). $(Num $plan.Rows) rows about $(Num $plan.ScannedDevices.Count) devices. Made $(Esc (Get-Date).ToString('f')).</p>")
$null = $h.Append('<div class="tiles">')
foreach ($t in $tiles) { $null = $h.Append("<div class=`"tile $($t[2])`"><b>$(Esc $t[1])</b>$(Esc $t[0])</div>") }
$null = $h.Append('</div>')
foreach ($note in $notes) { $null = $h.Append("<p class=`"note`">$(Esc $note)</p>") }
$null = $h.Append('<div class="pick"><button type="button" data-a="" aria-pressed="true">All</button>')
foreach ($g in $plan.Fixes | Group-Object Action | Sort-Object Count -Descending) { $null = $h.Append("<button type=`"button`" data-a=`"$(Esc $g.Name)`" aria-pressed=`"false`">$(Esc $g.Name) ($($g.Count))</button>") }
$null = $h.Append('</div>')
foreach ($fix in $plan.Fixes) {
    $tags = @()
    if ($fix.Exploited) { $tags += '<em>' + $(if ($fix.Ransomware) { 'Known exploited, used by ransomware' } else { 'Known exploited' }) + $(if ($fix.PastDue) { ", CISA's date was $($fix.Due.ToString('yyyy-MM-dd'))" } elseif ($fix.Due) { ", fix by $($fix.Due.ToString('yyyy-MM-dd'))" } else { '' }) + '</em>' }
    if ($fix.Severity -gt 0) { $tags += [ScanPlanner.Planner]::SeverityText($fix.Severity) }
    $tags += "$($fix.Findings.Count) finding$(if ($fix.Findings.Count -ne 1) { 's' })"
    $week = ''
    if ($plan.Compared) { $week = "<small>$(Num $fix.New) new, $(Num $fix.Gone) gone</small>" }
    $count = if ($fix.Open) { "$([ScanPlanner.Planner]::Devices($fix.Open)) open" } else { 'None open' }
    $null = $h.Append("<details data-a=`"$(Esc $fix.Action)`"><summary><span class=`"no`">$($fix.Number)</span><span class=`"name`">$(Esc $fix.Title)<small>$($tags -join ' &middot; ')</small></span><span class=`"act`">$(Esc $fix.Action)</span><span class=`"count`">$count$week</span></summary><div class=`"in`"><ul>")
    foreach ($step in $fix.Steps) { $null = $h.Append("<li>$(Esc $step.Text) <a href=`"Device%20lists/$([uri]::EscapeDataString($step.List))`">Device list</a></li>") }
    $null = $h.Append('</ul>')
    if ($fix.ExploitedCves.Count) { $null = $h.Append("<p class=`"dim`">Known exploited: $(Esc (@($fix.ExploitedCves | Sort-Object) -join ', '))</p>") }
    $names = @($fix.Findings)
    $more = if ($names.Count -gt 12) { "; and $($names.Count - 12) more, in plan.csv" } else { '' }
    $null = $h.Append("<p class=`"dim`">From the scan: $(Esc (($names | Select-Object -First 12) -join '; '))$more</p></div></details>`n")
}
if ($plan.GoneFixes.Count) { $null = $h.Append("<h2>Gone since the last scan</h2><p>$(Esc ($plan.GoneFixes -join ', '))</p>") }
$from = if ($last) { " Compared with the plan of $(Esc $last.Made), from $(Esc $last.File)." } else { ' Nothing to compare with yet: the next scan shows what is new and what is gone.' }
$null = $h.Append("<h2>Good to know</h2><p class=`"dim`">Every device and fix is in devices.csv, and this list in plan.csv. The device lists are names, one per line: paste them where your tool takes a list of devices. &quot;Open&quot; leaves out devices that look fixed and devices no deployment reaches. Known exploited is CISA's list of $(Esc $listDate).$from</p>")
$null = $h.Append("<p class=`"dim`">This plan lists the weak spots of every device. Keep it as private as the scan.</p>")
$null = $h.Append(@'
<script>
var picks=document.querySelectorAll('.pick button');
picks.forEach(function(b){b.addEventListener('click',function(){
  picks.forEach(function(x){x.setAttribute('aria-pressed',String(x===b));});
  document.querySelectorAll('details').forEach(function(d){d.hidden=!!b.dataset.a&&d.dataset.a!==b.dataset.a;});
});});
</script></main></body></html>
'@)
$page = Join-Path $dir 'Scan action plan.html'
[System.IO.File]::WriteAllText($page, $h.ToString(), $excel)
$about = [ordered]@{ Scan = $scanId; File = $file.Name; Made = (Get-Date).ToString('yyyy-MM-dd'); Devices = $plan.ScannedDevices.Count; Open = $open.Count }
[System.IO.File]::WriteAllText((Join-Path $dir 'run.json'), ($about | ConvertTo-Json), (New-Object System.Text.UTF8Encoding($false)))

Say 'Done'
Write-Host ''
foreach ($note in $notes) { Write-Host $note -ForegroundColor Yellow }
if (-not $open.Count) { Write-Host 'Nothing left to fix.' }
foreach ($fix in $open | Select-Object -First 10) {
    Write-Host ('{0,3}  {1,-15} {2,6}  {3}{4}' -f $fix.Number, $fix.Action, (Num $fix.Open), $fix.Title, $(if ($fix.Exploited) { '  (known exploited)' } else { '' }))
}
if ($open.Count -gt 10) { Write-Host "     and $($open.Count - 10) more" }
Write-Host ''
Write-Host "Plan: $page"
if (-not $NoOpen) { Invoke-Item -LiteralPath $page }
