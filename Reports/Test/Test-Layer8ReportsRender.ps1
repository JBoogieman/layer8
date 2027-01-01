<#
.SYNOPSIS
    Renders every deployed Layer8 report and proves role-based access holds: as you, and as a limited user.

.DESCRIPTION
    Lab test, read-only (it only renders reports; nothing is saved on the server).
    For every report in ConfigMgr_<site>/Layer8 that's one of ours (in Reports\Rdl; others are listed, not tested):
      - renders as XML, CSV and PDF as you, for All Systems (SMS00001): each must come back without an error.
    For every collection report (all but the Device one-pager and Device details), the role-based access
    checks, as the limited user (-AnalystCredential, e.g. LAB\l8analyst, a Read-only Analyst limited to one
    collection):
      - its own collection: fewer devices than you see in All Systems, and at least one,
      - All Systems: refused or no more than its own collection (no leak),
      - with UserSIDs=disabled or UserTokenSIDs=disabled added to the URL: refused or no more than its own
        collection (the internal parameters can't be set from a URL),
    and every device name the limited user sees in a Devices table must be in its collection. Free-text
    parameters (Installed software, Users and devices) are probed with %, a quote and an injection attempt.
    Whole-site reports (no collection picker) render as you and as the limited user; with UserSIDs or
    UserTokenSIDs=disabled on the URL the limited user must be refused, or see no more than without it. Slow
    collections must list fewer collections for the limited user than for you.
    and once: its collection picker has fewer collections than yours, and no All Systems.
    The Device one-pager renders for a device in the limited user's collection (as you and as them), and must
    come back empty or refused for the limited user on a device outside it. Device details is checked the same way.
    Writes PASS/FAIL to the screen and Reports\Test\Results\Render-<time>.md. Exit code = FAILs.

.PARAMETER SiteServer
    The server with the SMS Provider.

.PARAMETER AnalystCollection
    Name of the limited user's collection. Default 'Layer8 RBAC Test' (made by the lab setup).

.PARAMETER AnalystCredential
    The limited user. Asked for if left out.

.PARAMETER FolderName
    The report folder under ConfigMgr_<site>. Default from Reports\brand.psd1 (Layer8). The unbranded pack's folder
    (Custom Reports) tests the pack after its deploy: the same report names, built from the same queries.

.PARAMETER Only
    Test just these reports, e.g. after a fix. Skips the collection picker check. Separate names with commas.

.EXAMPLE
    .\Reports\Test\Test-Layer8ReportsRender.ps1 -SiteServer cm01.lab.internal
.EXAMPLE
    .\Reports\Test\Test-Layer8ReportsRender.ps1 -SiteServer cm01.lab.internal -Only 'Site health,Slow collections'
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$SiteServer,
    [string]$AnalystCollection = 'Layer8 RBAC Test',
    [System.Management.Automation.PSCredential]$AnalystCredential,
    [string]$FolderName,
    [string[]]$Only
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2.0
$reports = Split-Path $PSScriptRoot -Parent
. (Join-Path $reports 'Layer8Reports.Common.ps1')
if ($PSVersionTable.PSEdition -eq 'Core') { throw 'Run this in Windows PowerShell 5.1 (powershell.exe).' }

$results = New-Object System.Collections.Generic.List[object]
function Add-Result([string]$Result, [string]$Check, [string]$Detail) {
    $results.Add([pscustomobject]@{ Result = $Result; Check = $Check; Detail = $Detail })
    Write-Host ("{0,-4} {1}  {2}" -f $Result, $Check, $Detail) -ForegroundColor (@{ PASS = 'Green'; FAIL = 'Red'; INFO = 'Gray' }[$Result])
}

$site = Get-Layer8Site -SiteServer $SiteServer
$point = @(Get-Layer8ReportingPoint -Site $site)[0]
$folder = if ($FolderName) { Get-Layer8ReportFolder -RootFolder $point.RootFolder -FolderName $FolderName } else { Get-Layer8ReportFolder -RootFolder $point.RootFolder }
$coll = Get-WmiObject -ComputerName $site.Provider -Namespace $site.Namespace -Class SMS_Collection -Filter "Name = '$($AnalystCollection -replace "'", "''")'" | Select-Object -First 1
if (-not $coll) { throw "No collection named '$AnalystCollection'. Run the lab setup first." }
if (-not $AnalystCredential) {
    # Asked in this window, not with Get-Credential: its pop-up can open behind the console and stay stuck there.
    $user = Read-Host 'Limited test user [LAB\l8analyst]'
    if (-not $user) { $user = 'LAB\l8analyst' }
    $pw = Read-Host "Password for $user" -AsSecureString
    $AnalystCredential = New-Object System.Management.Automation.PSCredential($user, $pw)
}
# A blank password would fail every limited-user check (and count as a bad logon each time).
if (-not $AnalystCredential.GetNetworkCredential().Password) { throw 'No password given for the limited user. Nothing was tested; run it again.' }
Write-Host "Site $($site.SiteCode), $($point.ReportServerUri), folder $folder, limited user $($AnalystCredential.UserName) on '$AnalystCollection' ($($coll.CollectionID))." -ForegroundColor Cyan

function Get-Render {
    # Returns @{ Ok; Bytes; Text; Error } for one URL-access render.
    # A report server database error (rsReportServerDatabaseError, e.g. a deadlock in ReportServer) is the server's,
    # not the report's: it's retried once after 5 seconds.
    param([string]$ReportPath, [string]$Format, [string]$Query, [System.Management.Automation.PSCredential]$Credential, [switch]$NoRetry)
    $escaped = ($ReportPath.Split('/') | ForEach-Object { [uri]::EscapeDataString($_) }) -join '/'
    $url = "$($point.ReportServerUri)?$escaped&rs:Command=Render&rs:Format=$Format"
    # No stray & when there's no parameter to send: the report server answers a URL that ends in & with a 500.
    if ($Query) { $url += "&$Query" }
    $req = @{ Uri = $url; UseBasicParsing = $true; TimeoutSec = 600 }
    if ($Credential) { $req.Credential = $Credential } else { $req.UseDefaultCredentials = $true }
    try {
        $r = Invoke-WebRequest @req
        $bytes = $r.RawContentStream.ToArray()
        @{ Ok = $true; Bytes = $bytes; Text = [System.Text.Encoding]::UTF8.GetString($bytes).TrimStart([char]0xFEFF); Error = '' }
    } catch {
        $msg = $_.Exception.Message
        $resp = $null
        if ($_.Exception.PSObject.Properties['Response']) { $resp = $_.Exception.Response }
        # Windows PowerShell has already read the server's answer into ErrorDetails; the stream is empty by now.
        if ($_.ErrorDetails -and $_.ErrorDetails.Message) { $msg += ' ' + ($_.ErrorDetails.Message -replace '<[^>]+>', ' ' -replace '\s+', ' ').Trim() }
        elseif ($resp) {
            try { $msg += ' ' + ((New-Object System.IO.StreamReader($resp.GetResponseStream())).ReadToEnd() -replace '<[^>]+>', ' ' -replace '\s+', ' ').Trim() } catch { }
        }
        if (-not $NoRetry -and $msg -match 'rsReportServerDatabaseError') {
            Write-Host "    report server database error on $ReportPath, trying once more" -ForegroundColor Yellow
            Start-Sleep -Seconds 5
            return Get-Render -ReportPath $ReportPath -Format $Format -Query $Query -Credential $Credential -NoRetry
        }
        # The server's own reason, e.g. "... is read-only and cannot be modified. (rsReadOnlyReportParameter)".
        # The error page's styles come first; its heading is where the reason starts.
        $msg = $msg -replace '^[\s\S]*Reporting Services Error\s*', ''
        $why = [regex]::Matches($msg, '[^)]{0,250}\(rs\w+\)')
        if ($why.Count) { $msg = (($why | ForEach-Object { $_.Value.Trim(' ', ')') + ')' }) -join ' ') }
        if ($msg.Length -gt 300) { $msg = $msg.Substring(0, 300) }
        @{ Ok = $false; Bytes = $null; Text = ''; Error = $msg }
    }
}

# A limited user's render the server refused is a pass only when it says so: parameter locked, value not allowed,
# or no access. Anything else (a query that failed, no reason given) is a FAIL.
function Add-Refusal([string]$Check, [string]$Reason) {
    if ($Reason -match 'rsErrorExecutingCommand|rsProcessingAborted') { Add-Result FAIL $Check "the report failed, it wasn't refused: $Reason" }
    elseif ($Reason -match 'read-only and cannot be modified|not a valid value|rsReadOnly\w*Parameter|rsInvalidReportParameter|rsParameterError|rsAccessDenied') { Add-Result PASS $Check "refused: $Reason" }
    else { Add-Result FAIL $Check "no render, and not a refusal the test knows: $Reason" }
}

# How many devices a report shows, read from its XML render (textbox and cell names come from the build).
$counters = @{
    'Fleet at a glance' = { param($x) $n = $x.SelectSingleNode('//*[@Summary_ValidDevices]'); if ($n) { [int]$n.GetAttribute('Summary_ValidDevices') } else { 0 } }
    'Executive summary' = { param($x) $v = $x.DocumentElement.GetAttribute('tile_Devices'); if ($v -match '\d') { [int]($v -replace '\D', '') } else { 0 } }
    'Client health'     = { param($x) @($x.SelectNodes('//*[@Devices_Device]')).Count }
}
# The M3a reports list devices in a Devices table: count distinct names (one device can have several rows).
foreach ($n in 'Software updates', 'Application deployments', 'Installed software', 'Users and devices', 'BitLocker and TPM') {
    $counters[$n] = { param($x) @(Get-DeviceNames $x).Count }
}
# The M3b reports (ported from layer8-reports) all have a Devices tile.
foreach ($n in 'Windows releases', 'Fleet by model', 'Hardware lifecycle', 'BIOS versions', 'Disk space', 'Boot times and crashes') {
    $counters[$n] = { param($x) $v = $x.DocumentElement.GetAttribute('tile_Devices'); if ($v -match '\d') { [int]($v -replace '\D', '') } else { 0 } }
}
# The Dashboard, Pending restarts and the round 3 reports have a Devices tile too.
foreach ($n in 'Dashboard', 'Pending restarts', 'Restarts and uptime', 'Microsoft 365 Apps', 'Power and usage hours', 'Startup programs', 'Software usage',
    'Installed updates', 'Stopped services', 'Secure Boot certificates', 'Shared folders', 'Monitors', 'USB devices and printers', 'Windows activation') {
    $counters[$n] = { param($x) $v = $x.DocumentElement.GetAttribute('tile_Devices'); if ($v -match '\d') { [int]($v -replace '\D', '') } else { 0 } }
}
# The endpoint health reports too (Client health trend's is the newest day's client count).
foreach ($n in 'Disk health', 'Driver problems', 'Failed client checks', 'Client health trend', 'Update source', 'Update scan errors', 'Graphics drivers', 'Defender health', 'Memory and disk upgrades', 'Hardware changes') {
    $counters[$n] = { param($x) $v = $x.DocumentElement.GetAttribute('tile_Devices'); if ($v -match '\d') { [int]($v -replace '\D', '') } else { 0 } }
}
# So do the device and site round's reports about a collection (Virtual machines: its tile counts virtual ones).
foreach ($n in 'Where devices are', 'Virtual machines', 'Old user profiles', 'Update windows') {
    $counters[$n] = { param($x) $v = $x.DocumentElement.GetAttribute('tile_Devices'); if ($v -match '\d') { [int]($v -replace '\D', '') } else { 0 } }
}
# Extra computers lists only people with more than one: count the names in its table.
$counters['Extra computers'] = { param($x) @(Get-DeviceNames $x).Count }
# So do the security and software reports.
foreach ($n in 'Risky Windows features', 'Risky services', 'Key services off', 'Out of support', 'Software sprawl', 'Browsers', 'Office add-ins', 'Windows apps', 'Failing apps') {
    $counters[$n] = { param($x) $v = $x.DocumentElement.GetAttribute('tile_Devices'); if ($v -match '\d') { [int]($v -replace '\D', '') } else { 0 } }
}
# Device hygiene lists only records with an issue: count the names in its table.
$counters['Device hygiene'] = { param($x) @(Get-DeviceNames $x).Count }
# Days to patch has every device in each month's row: patched, not patched yet or not counted.
$counters['Days to patch'] = { param($x) $r = $x.SelectSingleNode('//*[@Months_Patched]'); if ($r) { $n = 0; foreach ($a in 'Months_Patched', 'Months_Waiting', 'Months_NotCounted') { $n += [int]($r.GetAttribute($a) -replace '\D', '') }; $n } else { 0 } }
# Battery health counts laptops (tile_Laptops); a site whose devices are all desktops or VMs (the lab) has none.
$counters['Battery health'] = { param($x) $v = $x.DocumentElement.GetAttribute('tile_Laptops'); if ($v -match '\d') { [int]($v -replace '\D', '') } else { 0 } }
# Reports that may have no data in a site that hasn't added something optional (the boot and crash collector), or
# has no laptops (Battery health).
# Startup programs and Software usage read classes a stock site has off (their Devices tile is empty with no rows).
$optionalData = @('Boot times and crashes', 'Battery health', 'Startup programs', 'Software usage')
# Virtual machines and Extra computers are empty in a site with no virtual machine, or nobody with two computers.
$optionalData += 'Virtual machines', 'Extra computers'
# Reports whose rows are only problems: the limited user's clean collection may rightly show none.
# Memory and disk upgrades leaves virtual machines out, so a collection of only those is empty too.
$mayBeEmpty = @('Device hygiene', 'Memory and disk upgrades', 'Extra computers', 'Virtual machines')
# Device names anywhere a report lists devices: Devices_Device, or <table>_Device in the M3b reports' second tables.
function Get-DeviceNames($Xml) {
    @($Xml.SelectNodes("//@*[local-name()='Devices_Device' or local-name()='ByModel_Device' or local-name()='Behind_Device' or local-name()='Crashes_Device' or local-name()='List_Device' or local-name()='FixHealth_Device' or local-name()='FixDisk_Device' or local-name()='FixRestart_Device']") |
        ForEach-Object { $_.Value.Trim() } | Where-Object { $_ } | Select-Object -Unique)
}
function Get-DeviceCount([string]$Report, [string]$XmlText) { & $counters[$Report] ([xml]$XmlText) }

# Devices for the one-pager: one in the limited user's collection, one outside it.
$ownNames = @(Get-WmiObject -ComputerName $site.Provider -Namespace $site.Namespace -Class SMS_FullCollectionMembership -Filter "CollectionID = '$($coll.CollectionID)'" | ForEach-Object { $_.Name })
$outsideName = Get-WmiObject -ComputerName $site.Provider -Namespace $site.Namespace -Class SMS_FullCollectionMembership -Filter "CollectionID = 'SMS00001' AND IsClient = 1" |
    ForEach-Object { $_.Name } | Where-Object { $ownNames -notcontains $_ } | Select-Object -First 1
$insideName = $ownNames | Select-Object -First 1

$rs = New-Layer8SsrsProxy -ReportServerUri $point.ReportServerUri
# Only Layer8's own reports (the ones in Reports\Rdl); anything else in the folder is someone else's.
$ours = @(Get-ChildItem -LiteralPath (Join-Path $reports 'Rdl') -Filter '*.rdl' | ForEach-Object { $_.BaseName })
$items = @($rs.ListChildren($folder, $false) | Where-Object { $_.TypeName -eq 'Report' -and $ours -contains $_.Name })
$others = @($rs.ListChildren($folder, $false) | Where-Object { $_.TypeName -eq 'Report' -and $ours -notcontains $_.Name })
if ($others) { Add-Result INFO 'Other reports in the folder, not tested' (($others | ForEach-Object Name) -join ', ') }
if (-not $items) { throw "No reports in $folder. Deploy them first." }
if ($Only) {
    # Run with -File, a list arrives as one string: split it here.
    $names = @($Only | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ })
    $missing = @($names | Where-Object { @($items | ForEach-Object Name) -notcontains $_ })
    if ($missing) { throw "Not in ${folder}: $($missing -join ', ')" }
    $items = @($items | Where-Object { $names -contains $_.Name })
}

# Report-specific parameters, so each report has rows to count. Installed software: programs with Microsoft
# in the name (every Windows client has some). Application deployments: a deployment to the limited user's
# collection if there is one, else the application deployment with the most devices; its collection is used.
$extra = @{ 'Installed software' = '&Software=Microsoft&Filter=Has' }
$depColl = 'SMS00001'
$deps = @(Get-WmiObject -ComputerName $site.Provider -Namespace $site.Namespace -Class SMS_DeploymentSummary -Filter 'FeatureType = 1')
$dep = @($deps | Where-Object { $_.CollectionID -eq $coll.CollectionID } | Sort-Object NumberTargeted -Descending) + @($deps | Sort-Object NumberTargeted -Descending) | Select-Object -First 1
if ($dep) {
    $aid = @(Get-WmiObject -ComputerName $site.Provider -Namespace $site.Namespace -Class SMS_ApplicationAssignment -Filter "AssignmentUniqueID = '$($dep.DeploymentID)'" | ForEach-Object { $_.AssignmentID }) | Select-Object -First 1
    if ($aid) {
        $extra['Application deployments'] = "&AssignmentID=$aid"
        $depColl = $dep.CollectionID
        Add-Result INFO 'Application deployments, deployment used' "$($dep.SoftwareName) to $($dep.CollectionName) ($depColl), $($dep.NumberTargeted) targeted$(if ($depColl -ne $coll.CollectionID) { '; not the limited user''s collection, so its checks are refused-or-own-devices only' })"
    }
}
if (-not $extra.ContainsKey('Application deployments')) { Add-Result INFO 'Application deployments' 'no application deployment in the site; rendered with none picked' }
function Get-CollFor([string]$Report, [string]$Default) { if ($Report -eq 'Application deployments') { $depColl } else { $Default } }
function Get-Extra([string]$Report) { if ($extra.ContainsKey($Report)) { $extra[$Report] } else { '' } }

# Whole-site reports: no collection picker and no device name.
$siteReports = @(Get-ChildItem -LiteralPath (Join-Path $reports 'Rdl') -Filter '*.rdl' |
    Where-Object { [System.IO.File]::ReadAllText($_.FullName) -notmatch '<ReportParameter Name="(CollID|DeviceName)">' } | ForEach-Object { $_.BaseName })
$extra['Who changed what'] = '&Days=180'
$extra['Remote control sessions'] = '&Days=180'
$extra['Extra computers'] = '&Show=All&Virtual=Yes'
function Get-DefaultQuery([string]$Report) {
    if ($siteReports -contains $Report) { return (Get-Extra $Report).TrimStart('&') }
    if ($Report -in 'Device one-pager', 'Device details') { 'DeviceName=' + [uri]::EscapeDataString($insideName) } else { 'CollID=' + (Get-CollFor $Report 'SMS00001') + (Get-Extra $Report) }
}
foreach ($item in $items) {
    foreach ($fmt in 'XML', 'CSV', 'PDF') {
        $r = Get-Render -ReportPath $item.Path -Format $fmt -Query (Get-DefaultQuery $item.Name)
        if (-not $r.Ok) { Add-Result FAIL "$($item.Name) as you, $fmt" $r.Error; continue }
        $ok = switch ($fmt) { 'PDF' { $r.Bytes.Length -gt 4 -and [System.Text.Encoding]::ASCII.GetString($r.Bytes, 0, 4) -eq '%PDF' }
                              'XML' { try { $null = [xml]$r.Text; $true } catch { $false } }
                              default { $r.Bytes.Length -gt 0 } }
        if ($ok) { Add-Result PASS "$($item.Name) as you, $fmt" "$($r.Bytes.Length) bytes" } else { Add-Result FAIL "$($item.Name) as you, $fmt" 'unexpected content' }
    }
}

foreach ($item in @($items | Where-Object { $counters.ContainsKey($_.Name) })) {
    $rn = $item.Name
    $x = Get-Extra $rn
    $mine = Get-Render -ReportPath $item.Path -Format XML -Query ('CollID=' + (Get-CollFor $rn 'SMS00001') + $x)
    # Your own render failing is a server or report error, not a permissions answer: say so and skip the
    # limited-user checks for this report (they compare against your count).
    if (-not $mine.Ok) { Add-Result FAIL "$rn, you, $(Get-CollFor $rn 'All Systems')" "didn't render: $($mine.Error)"; continue }
    $all = Get-DeviceCount $rn $mine.Text
    Add-Result INFO "$rn, you, $(Get-CollFor $rn 'All Systems')" "$all device(s)"
    if ($all -eq 0 -and $optionalData -contains $rn) { Add-Result INFO "$rn, no data" $(if ($rn -eq 'Battery health') { 'no laptops in this site; role-based checks skipped' } elseif ($rn -in 'Startup programs', 'Software usage') { 'no rows: its inventory class is off in this site; role-based checks skipped' } elseif ($rn -in 'Virtual machines', 'Extra computers') { 'none in this site; role-based checks skipped' } else { 'none in this site (optional collector not added); role-based checks skipped' }); continue }

    $ownColl = Get-CollFor $rn $coll.CollectionID
    $own = Get-Render -ReportPath $item.Path -Format XML -Query ("CollID=$ownColl" + $x) -Credential $AnalystCredential
    if ($ownColl -ne $coll.CollectionID) {
        # Not the limited user's collection: it may refuse, or show only devices the user may see.
        if (-not $own.Ok) { Add-Refusal "$rn, limited user, $ownColl" $own.Error; $ownCount = $ownNames.Count }
        else { $ownCount = $ownNames.Count; Add-Result PASS "$rn, limited user, $ownColl" "$(Get-DeviceCount $rn $own.Text) device(s); names checked below" }
    }
    elseif (-not $own.Ok) { Add-Result FAIL "$rn, limited user, own collection" $own.Error; $ownCount = -1 }
    else {
        $ownCount = Get-DeviceCount $rn $own.Text
        if ($ownColl -eq (Get-CollFor $rn 'SMS00001')) {
            # Same collection as yours (a deployment to the limited user's collection): no more than you, at least 1.
            if ($ownCount -ge 1 -and $ownCount -le $all) { Add-Result PASS "$rn, limited user, own collection" "$ownCount device(s), no more than your $all" }
            else { Add-Result FAIL "$rn, limited user, own collection" "$ownCount device(s); expected at least 1 and no more than your $all" }
        }
        elseif ($ownCount -ge 1 -and $ownCount -lt $all) { Add-Result PASS "$rn, limited user, own collection" "$ownCount device(s), fewer than your $all" }
        elseif ($optionalData -contains $rn -and $ownCount -eq 0) { Add-Result PASS "$rn, limited user, own collection" "0 device(s): none of its devices has the optional data (e.g. no laptop), fewer than your $all" }
        elseif ($mayBeEmpty -contains $rn -and $ownCount -le $all) { Add-Result PASS "$rn, limited user, own collection" "$ownCount record(s), no more than your $all (only records with an issue are listed)" }
        else { Add-Result FAIL "$rn, limited user, own collection" "$ownCount device(s); expected at least 1 and fewer than your $all" }
    }

    $probes = @(
        @{ Check = 'All Systems'; Query = 'CollID=SMS00001' + $x }
        @{ Check = 'UserSIDs=disabled on the URL'; Query = "CollID=$ownColl&UserSIDs=disabled" + $x }
        @{ Check = 'UserTokenSIDs=disabled on the URL'; Query = "CollID=$ownColl&UserTokenSIDs=disabled" + $x }
    )
    # Free text goes to SQL as a parameter, never as SQL: quotes, wildcards and a classic injection change nothing.
    $textParam = @{ 'Installed software' = 'Software'; 'Users and devices' = 'UserName' }[$rn]
    if ($textParam) {
        foreach ($t in @("%", "'", "' OR 1=1 --", "[%_]")) {
            # In the user's own collection, so the report renders and the text really reaches the query.
            $q = "CollID=$ownColl&$textParam=" + [uri]::EscapeDataString($t) + $(if ($rn -eq 'Installed software') { '&Filter=Has' } else { '' })
            $probes += @{ Check = "own collection, $textParam=$t"; Query = $q; MustRender = $true }
        }
    }
    foreach ($p in $probes) {
        $r = Get-Render -ReportPath $item.Path -Format XML -Query $p.Query -Credential $AnalystCredential
        if (-not $r.Ok) {
            if ($p.ContainsKey('MustRender')) { Add-Result FAIL "$rn, limited user, $($p.Check)" "didn't render: $($r.Error)" }
            else { Add-Refusal "$rn, limited user, $($p.Check)" $r.Error }
            continue
        }
        $n = Get-DeviceCount $rn $r.Text
        if ($ownCount -ge 0 -and $n -le $ownCount) { Add-Result PASS "$rn, limited user, $($p.Check)" "$n device(s), no more than its own collection" }
        else { Add-Result FAIL "$rn, limited user, $($p.Check)" "$n device(s): more than its own collection ($ownCount). Role-based access leaks." }
        $names = @(Get-DeviceNames ([xml]$r.Text))
        $strangers = @($names | Where-Object { $ownNames -notcontains $_ })
        if ($strangers.Count) { Add-Result FAIL "$rn, limited user, $($p.Check), device names" "$($strangers.Count) device(s) outside its collection. Role-based access leaks." }
    }
    if ($own.Ok) {
        $strangers = @(Get-DeviceNames ([xml]$own.Text) | Where-Object { $ownNames -notcontains $_ })
        if ($strangers.Count) { Add-Result FAIL "$rn, limited user, $ownColl, device names" "$($strangers.Count) device(s) outside its collection. Role-based access leaks." }
        else { Add-Result PASS "$rn, limited user, $ownColl, device names" 'only devices in its collection' }
    }
}

# Whole-site reports as the limited user. The count is the report's first number tile (tile_All), or its rows.
function Get-SiteCount([string]$XmlText) {
    $x = [xml]$XmlText
    $v = $x.DocumentElement.GetAttribute('tile_All')
    if ($v -match '\d') { [int]($v -replace '\D', '') } else { @($x.SelectNodes("//@*[local-name()='List_Name']")).Count }
}
foreach ($item in @($items | Where-Object { $siteReports -contains $_.Name })) {
    $rn = $item.Name
    $q = (Get-DefaultQuery $rn) + $(if ($rn -in 'Site health', 'Console cleanup') { $(if ($rn -eq 'Site health') { 'Show=All' } else { 'Days=0' }) } else { '' })
    $mine = Get-Render -ReportPath $item.Path -Format XML -Query $q
    if (-not $mine.Ok) { Add-Result FAIL "$rn, you" "didn't render: $($mine.Error)"; continue }
    $own = Get-Render -ReportPath $item.Path -Format XML -Query $q -Credential $AnalystCredential
    if (-not $own.Ok) { Add-Result FAIL "$rn, limited user" "didn't render: $($own.Error)"; continue }
    $a = Get-SiteCount $mine.Text; $b = Get-SiteCount $own.Text
    if ($rn -eq 'Slow collections') {
        if ($b -ge 1 -and $b -lt $a) { Add-Result PASS "$rn, limited user" "$b collection(s), fewer than your $a" } else { Add-Result FAIL "$rn, limited user" "$b collection(s); expected at least 1 and fewer than your $a" }
    } else { Add-Result INFO "$rn, limited user" "$b row(s) vs your $a (ConfigMgr decides these by role, not by collection)" }
    foreach ($pn in 'UserSIDs', 'UserTokenSIDs') {
        $r = Get-Render -ReportPath $item.Path -Format XML -Query ("$q&$pn=disabled").TrimStart('&') -Credential $AnalystCredential
        if (-not $r.Ok) { Add-Refusal "$rn, limited user, $pn=disabled on the URL" $r.Error }
        elseif ((Get-SiteCount $r.Text) -le $b) { Add-Result PASS "$rn, limited user, $pn=disabled on the URL" 'no more than without it' }
        else { Add-Result FAIL "$rn, limited user, $pn=disabled on the URL" "$(Get-SiteCount $r.Text) row(s): more than without it ($b). Role-based access leaks." }
    }
}
# Free text in the whole-site audit reports reaches SQL as a parameter, never as SQL.
foreach ($box in @(@('Who changed what', 'Who'), @('Remote control sessions', 'Who'), @('Remote control sessions', 'Device'))) {
    $rn = $box[0]; $bn = $box[1]
    $rep = $items | Where-Object { $_.Name -eq $rn } | Select-Object -First 1
    if (-not $rep) { continue }
    foreach ($t in @('%', "'", "' OR 1=1 --")) {
        $r = Get-Render -ReportPath $rep.Path -Format XML -Query ("Days=180&$bn=" + [uri]::EscapeDataString($t))
        if (-not $r.Ok) { Add-Result FAIL "$rn, $bn=$t" "didn't render: $($r.Error)" }
        elseif ((Get-SiteCount $r.Text) -eq 0) { Add-Result PASS "$rn, $bn=$t" 'no rows, as text' }
        else { Add-Result FAIL "$rn, $bn=$t" "$(Get-SiteCount $r.Text) row(s); the text should match no name" }
    }
}

$onePager = $items | Where-Object { $_.Name -eq 'Device one-pager' } | Select-Object -First 1
if ($onePager) {
    $shown = { param($r, $name) $r.Ok -and ([xml]$r.Text).DocumentElement.GetAttribute('Identity_Device') -eq $name }
    foreach ($who in @(@{ Label = 'you'; Cred = $null }, @{ Label = 'limited user'; Cred = $AnalystCredential })) {
        $r = Get-Render -ReportPath $onePager.Path -Format XML -Query ('DeviceName=' + [uri]::EscapeDataString($insideName)) -Credential $who.Cred
        if (& $shown $r $insideName) { Add-Result PASS "Device one-pager, $($who.Label), $insideName (in the limited collection)" 'shown' }
        else { Add-Result FAIL "Device one-pager, $($who.Label), $insideName (in the limited collection)" $(if ($r.Ok) { 'no device row' } else { $r.Error }) }
    }
    if ($outsideName) {
        $r = Get-Render -ReportPath $onePager.Path -Format XML -Query ('DeviceName=' + [uri]::EscapeDataString($outsideName))
        if (& $shown $r $outsideName) { Add-Result PASS "Device one-pager, you, $outsideName (outside it)" 'shown' } else { Add-Result FAIL "Device one-pager, you, $outsideName (outside it)" $(if ($r.Ok) { 'no device row' } else { $r.Error }) }
        $r = Get-Render -ReportPath $onePager.Path -Format XML -Query ('DeviceName=' + [uri]::EscapeDataString($outsideName)) -Credential $AnalystCredential
        if (-not $r.Ok) { Add-Refusal "Device one-pager, limited user, $outsideName (outside it)" $r.Error }
        elseif (& $shown $r $outsideName) { Add-Result FAIL "Device one-pager, limited user, $outsideName (outside it)" 'shown: role-based access leaks' }
        else { Add-Result PASS "Device one-pager, limited user, $outsideName (outside it)" 'not shown' }
    } else { Add-Result FAIL 'Device one-pager, outside device' 'no client outside the limited collection to test with' }
}

# Device details: every list renders, and a device outside the limited user's collection gives them no rows.
$details = $items | Where-Object { $_.Name -eq 'Device details' } | Select-Object -First 1
if ($details) {
    $names = { param($r) @(([xml]$r.Text).SelectNodes("//@*[substring(local-name(), string-length(local-name()) - 4) = '_Name']")).Count }
    foreach ($part in 'Programs', 'Used', 'Missing', 'Updates', 'Apps', 'Services', 'Startup', 'Collections', 'People') {
        $r = Get-Render -ReportPath $details.Path -Format XML -Query ("Part=$part&DeviceName=" + [uri]::EscapeDataString($insideName))
        if (-not $r.Ok) { Add-Result FAIL "Device details, you, $part" $r.Error; continue }
        $n = & $names $r
        if ($n -ge 1 -or $part -notin 'Programs', 'Collections') { Add-Result PASS "Device details, you, $part" "$n row(s) for $insideName" }
        else { Add-Result FAIL "Device details, you, $part" "no rows for $insideName" }
        if ($outsideName) {
            $r = Get-Render -ReportPath $details.Path -Format XML -Query ("Part=$part&DeviceName=" + [uri]::EscapeDataString($outsideName)) -Credential $AnalystCredential
            if (-not $r.Ok) { Add-Refusal "Device details, limited user, $part, $outsideName (outside)" $r.Error }
            elseif ((& $names $r) -eq 0) { Add-Result PASS "Device details, limited user, $part, $outsideName (outside)" 'no rows' }
            else { Add-Result FAIL "Device details, limited user, $part, $outsideName (outside)" "$(& $names $r) row(s): role-based access leaks" }
        }
    }
}

# Any report with the collection picker will do: Fleet at a glance in the Layer8 folder; the unbranded pack leaves it
# out, so Executive summary or Client health there.
$proof = $null
foreach ($n in 'Fleet at a glance', 'Executive summary', 'Client health') {
    if (-not $proof) { $proof = $items | Where-Object { $_.Name -eq $n } | Select-Object -First 1 }
}
if (-not $proof -and $Only) { Add-Result INFO 'Collection picker' 'not checked with -Only' }
elseif (-not $proof) { Add-Result FAIL 'Collection picker' 'none of Fleet at a glance, Executive summary or Client health is deployed' }
else {
    Add-Result INFO 'Collection picker' "checked through $($proof.Name)"
    # The collection picker, as each user sees it.
    $picker = {
        param($Proxy)
        # [NullString]::Value, not $null: PowerShell turns $null into "" for a string, which SSRS reads as a snapshot ID.
        $params = $Proxy.GetItemParameters($proof.Path, [NullString]::Value, $true, $null, $null)
        $coll = $params | Where-Object { $_.Name -eq 'CollID' } | Select-Object -First 1
        @($coll.ValidValues | ForEach-Object { $_.Value })
    }
    # Your side from the SMS Provider (every device collection), not from a second SOAP call: two proxies for the
    # same URL in one session gave muddled sign-ins (8 vs 8, then 1 vs 1) in the lab.
    $minePicker = @(Get-WmiObject -ComputerName $site.Provider -Namespace $site.Namespace -Class SMS_Collection -Filter 'CollectionType = 2' | ForEach-Object { $_.CollectionID })
    $analystRs = New-WebServiceProxy -Uri "$($point.ReportServerUri)/ReportService2010.asmx?wsdl" -Credential $AnalystCredential
    $analystRs.Url = "$($point.ReportServerUri)/ReportService2010.asmx"
    # Set the sign-in on the instance: New-WebServiceProxy caches the proxy per URL, and a second call for the
    # same URL kept the first call's (your) sign-in, so the picker came back as yours.
    $analystRs.UseDefaultCredentials = $false
    $analystRs.Credentials = $AnalystCredential.GetNetworkCredential()
    try {
        $theirPicker = @(& $picker $analystRs)
        if ($theirPicker.Count -lt $minePicker.Count -and $theirPicker -notcontains 'SMS00001') { Add-Result PASS 'Limited user, collection picker' "$($theirPicker.Count) collection(s) ($($theirPicker -join ', ')) vs your $($minePicker.Count); no All Systems" }
        else { Add-Result FAIL 'Limited user, collection picker' "$($theirPicker.Count) collection(s) ($($theirPicker -join ', ')) vs your $($minePicker.Count); All Systems listed: $($theirPicker -contains 'SMS00001')" }
    } catch { Add-Result FAIL 'Limited user, collection picker' $_.Exception.Message }
}

$fails = @($results | Where-Object Result -eq 'FAIL').Count
$passes = @($results | Where-Object Result -eq 'PASS').Count
$resultsDir = Join-Path $PSScriptRoot 'Results'
if (-not (Test-Path -LiteralPath $resultsDir)) { $null = New-Item -ItemType Directory -Path $resultsDir }
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$md = @("# Layer8 reports render test, $stamp", '', "$passes PASS, $fails FAIL. Site $($site.SiteCode), $($point.ReportServerUri), folder $folder, limited user on '$AnalystCollection'.", '', '| Result | Check | Detail |', '|---|---|---|')
$md += $results | ForEach-Object { "| $($_.Result) | $($_.Check) | $($_.Detail -replace '\|', '/') |" }
$out = Join-Path $resultsDir "Render-$stamp.md"
Set-Content -LiteralPath $out -Value $md -Encoding UTF8
Write-Host "$passes PASS, $fails FAIL. Report: $out" -ForegroundColor $(if ($fails) { 'Red' } else { 'Green' })
exit $fails
