<#
.SYNOPSIS
    Renders every deployed Layer8 report and proves role-based access holds: as you, and as a limited user.

.DESCRIPTION
    Lab test, read-only (it only renders reports; nothing is saved on the server).
    For every report in ConfigMgr_<site>/Layer8 that's one of ours (in Reports\Rdl; others are listed, not tested):
      - renders as XML, CSV and PDF as you, for All Systems (SMS00001): each must come back without an error.
    For every collection report (Fleet at a glance, Executive summary, Client health), the role-based access
    checks, as the limited user (-AnalystCredential, e.g. LAB\l8analyst, a Read-only Analyst limited to one
    collection):
      - its own collection: fewer devices than you see in All Systems, and at least one,
      - All Systems: refused or no more than its own collection (no leak),
      - with UserSIDs=disabled or UserTokenSIDs=disabled added to the URL: refused or no more than its own
        collection (the internal parameters can't be set from a URL),
    and once: its collection picker has fewer collections than yours, and no All Systems.
    The Device one-pager renders for a device in the limited user's collection (as you and as them), and must
    come back empty or refused for the limited user on a device outside it.
    Writes PASS/FAIL to the screen and Reports\Test\Results\Render-<time>.md. Exit code = FAILs.

.PARAMETER SiteServer
    The server with the SMS Provider.

.PARAMETER AnalystCollection
    Name of the limited user's collection. Default 'Layer8 RBAC Test' (made by the lab setup).

.PARAMETER AnalystCredential
    The limited user. Asked for if left out.

.EXAMPLE
    .\Reports\Test\Test-Layer8ReportsRender.ps1 -SiteServer cm01.lab.internal
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$SiteServer,
    [string]$AnalystCollection = 'Layer8 RBAC Test',
    [System.Management.Automation.PSCredential]$AnalystCredential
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
$folder = Get-Layer8ReportFolder -RootFolder $point.RootFolder
$coll = Get-WmiObject -ComputerName $site.Provider -Namespace $site.Namespace -Class SMS_Collection -Filter "Name = '$($AnalystCollection -replace "'", "''")'" | Select-Object -First 1
if (-not $coll) { throw "No collection named '$AnalystCollection'. Run the lab setup first." }
if (-not $AnalystCredential) {
    # Asked in this window, not with Get-Credential: its pop-up can open behind the console and stay stuck there.
    $user = Read-Host 'Limited test user [LAB\l8analyst]'
    if (-not $user) { $user = 'LAB\l8analyst' }
    $pw = Read-Host "Password for $user" -AsSecureString
    $AnalystCredential = New-Object System.Management.Automation.PSCredential($user, $pw)
}
Write-Host "Site $($site.SiteCode), $($point.ReportServerUri), folder $folder, limited user $($AnalystCredential.UserName) on '$AnalystCollection' ($($coll.CollectionID))." -ForegroundColor Cyan

function Get-Render {
    # Returns @{ Ok; Bytes; Text; Error } for one URL-access render.
    param([string]$ReportPath, [string]$Format, [string]$Query, [System.Management.Automation.PSCredential]$Credential)
    $escaped = ($ReportPath.Split('/') | ForEach-Object { [uri]::EscapeDataString($_) }) -join '/'
    $url = "$($point.ReportServerUri)?$escaped&rs:Command=Render&rs:Format=$Format&$Query"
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
        if ($resp) {
            try { $msg += ' ' + ((New-Object System.IO.StreamReader($resp.GetResponseStream())).ReadToEnd() -replace '<[^>]+>', ' ' -replace '\s+', ' ').Trim() } catch { }
        }
        if ($msg.Length -gt 300) { $msg = $msg.Substring(0, 300) }
        @{ Ok = $false; Bytes = $null; Text = ''; Error = $msg }
    }
}

# How many devices a report shows, read from its XML render (textbox and cell names come from the build).
$counters = @{
    'Fleet at a glance' = { param($x) $n = $x.SelectSingleNode('//*[@Summary_ValidDevices]'); if ($n) { [int]$n.GetAttribute('Summary_ValidDevices') } else { 0 } }
    'Executive summary' = { param($x) $v = $x.DocumentElement.GetAttribute('tile_Devices'); if ($v -match '\d') { [int]($v -replace '\D', '') } else { 0 } }
    'Client health'     = { param($x) @($x.SelectNodes('//*[@Devices_Device]')).Count }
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

function Get-DefaultQuery([string]$Report) {
    if ($Report -eq 'Device one-pager') { 'DeviceName=' + [uri]::EscapeDataString($insideName) } else { 'CollID=SMS00001' }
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
    $mine = Get-Render -ReportPath $item.Path -Format XML -Query 'CollID=SMS00001'
    $all = if ($mine.Ok) { Get-DeviceCount $rn $mine.Text } else { -1 }
    Add-Result INFO "$rn, you, All Systems" "$all device(s)"

    $own = Get-Render -ReportPath $item.Path -Format XML -Query "CollID=$($coll.CollectionID)" -Credential $AnalystCredential
    if (-not $own.Ok) { Add-Result FAIL "$rn, limited user, own collection" $own.Error; $ownCount = -1 }
    else {
        $ownCount = Get-DeviceCount $rn $own.Text
        if ($ownCount -ge 1 -and $ownCount -lt $all) { Add-Result PASS "$rn, limited user, own collection" "$ownCount device(s), fewer than your $all" }
        else { Add-Result FAIL "$rn, limited user, own collection" "$ownCount device(s); expected at least 1 and fewer than your $all" }
    }

    $probes = @(
        @{ Check = 'All Systems'; Query = 'CollID=SMS00001' }
        @{ Check = 'UserSIDs=disabled on the URL'; Query = "CollID=$($coll.CollectionID)&UserSIDs=disabled" }
        @{ Check = 'UserTokenSIDs=disabled on the URL'; Query = "CollID=$($coll.CollectionID)&UserTokenSIDs=disabled" }
    )
    foreach ($p in $probes) {
        $r = Get-Render -ReportPath $item.Path -Format XML -Query $p.Query -Credential $AnalystCredential
        if (-not $r.Ok) { Add-Result PASS "$rn, limited user, $($p.Check)" "refused: $($r.Error)"; continue }
        $n = Get-DeviceCount $rn $r.Text
        if ($ownCount -ge 0 -and $n -le $ownCount) { Add-Result PASS "$rn, limited user, $($p.Check)" "$n device(s), no more than its own collection" }
        else { Add-Result FAIL "$rn, limited user, $($p.Check)" "$n device(s): more than its own collection ($ownCount). Role-based access leaks." }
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
        if (-not $r.Ok) { Add-Result PASS "Device one-pager, limited user, $outsideName (outside it)" "refused: $($r.Error)" }
        elseif (& $shown $r $outsideName) { Add-Result FAIL "Device one-pager, limited user, $outsideName (outside it)" 'shown: role-based access leaks' }
        else { Add-Result PASS "Device one-pager, limited user, $outsideName (outside it)" 'not shown' }
    } else { Add-Result FAIL 'Device one-pager, outside device' 'no client outside the limited collection to test with' }
}

$proof = $items | Where-Object { $_.Name -eq 'Fleet at a glance' } | Select-Object -First 1
if (-not $proof) { Add-Result FAIL 'Collection picker' 'Fleet at a glance is not deployed' }
else {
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
$md = @("# Layer8 reports render test, $stamp", '', "$passes PASS, $fails FAIL. Site $($site.SiteCode), $($point.ReportServerUri), limited user on '$AnalystCollection'.", '', '| Result | Check | Detail |', '|---|---|---|')
$md += $results | ForEach-Object { "| $($_.Result) | $($_.Check) | $($_.Detail -replace '\|', '/') |" }
$out = Join-Path $resultsDir "Render-$stamp.md"
Set-Content -LiteralPath $out -Value $md -Encoding UTF8
Write-Host "$passes PASS, $fails FAIL. Report: $out" -ForegroundColor $(if ($fails) { 'Red' } else { 'Green' })
exit $fails
