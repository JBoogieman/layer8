<#
.SYNOPSIS
    Follows the click-ins of every deployed Layer8 report and compares each number with the list it opens.

.DESCRIPTION
    Lab test, read-only (it only renders reports; nothing is saved on the server).
    For every report in ConfigMgr_<site>/Layer8 that's one of ours (in Reports\Rdl) it renders the report, then for
    each link on it (a tile, a property, a column of the first row that has a value) works out what the click passes,
    opens the target with exactly that and checks:
      - the target renders,
      - when what was clicked is a whole number, a list the click changes has that many rows or devices (lists stop at
        5,000 rows, so a bigger number needs a list of 5,000). A table on the page that ignores the click, or that steps
        aside for the list, doesn't count,
      - when the list's heading has a count, "Devices: Behind (611)", it's that number too.
    Links whose values it can't work out from the page (choices inside grouped rows, conditions) are counted and
    listed as INFO, not tested; the cloud check covers their queries, a person clicks a few of them by hand.
    Run it a second time as the limited user (-Credential, -CollectionId) to prove a click never opens more than the
    user's own collection: the numbers have to match there too.
    Writes PASS/FAIL to the screen and Reports\Test\Results\Clicks-<time>.md. Exit code = FAILs.

.PARAMETER SiteServer
    The server with the SMS Provider.

.PARAMETER CollectionId
    The collection to open the reports on. Default SMS00001 (All Systems).

.PARAMETER DeviceName
    The device for the Device one-pager and Device details. Default: the first client in the collection.

.PARAMETER Credential
    Another user to render as. Default: you.

.PARAMETER Report
    Only reports with names like these, e.g. after a fix. Separate names with commas. Default all.

.PARAMETER FolderName
    The report folder under ConfigMgr_<site>. Default from Reports\brand.psd1 (Layer8).

.PARAMETER RdlFolder
    The .rdl files that were deployed there. Default Reports\Rdl; for the unbranded pack, the unpacked pack's Rdl folder.

.EXAMPLE
    .\Reports\Test\Test-Layer8ReportsClicks.ps1 -SiteServer cm01.lab.internal
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$SiteServer,
    [ValidatePattern('^[A-Za-z0-9]{8}$')][string]$CollectionId = 'SMS00001',
    [string]$DeviceName,
    [System.Management.Automation.PSCredential]$Credential,
    [string[]]$Report = '*',
    [string]$FolderName,
    [string]$RdlFolder
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2.0
$reports = Split-Path $PSScriptRoot -Parent
. (Join-Path $reports 'Layer8Reports.Common.ps1')
if ($PSVersionTable.PSEdition -eq 'Core') { throw 'Run this in Windows PowerShell 5.1 (powershell.exe).' }

if (-not $RdlFolder) { $RdlFolder = Join-Path $reports 'Rdl' }

# Numbers that aren't a count of the list's rows, on purpose: totals of a column the list shows, or people and apps.
$notRows = @{
    'Old user profiles|tile_Old' = 'profiles; the list has a row per device'; 'Old user profiles|tile_Unknown' = 'profiles; the list has a row per device'
    'Extra computers|tile_People' = 'people; the list has a row per computer'; 'Slow collections|tile_Round' = 'seconds'
    'Windows apps|tile_OtherApps' = 'apps; the list stops at 300'; 'Windows apps|tile_DevicesConsumer' = 'devices; the list has a row per app'
}

$results = New-Object System.Collections.Generic.List[object]
function Add-Result([string]$Result, [string]$Check, [string]$Detail) {
    $results.Add([pscustomobject]@{ Result = $Result; Check = $Check; Detail = $Detail })
    if ($Result -ne 'PASS') { Write-Host ("{0,-4} {1}  {2}" -f $Result, $Check, $Detail) -ForegroundColor (@{ FAIL = 'Red'; INFO = 'Gray' }[$Result]) }
}

function Get-Clicks {
    # Every link of a built report: Box, ValueText, Target, Params (name -> expression), Row (in a table) and Fields
    # (field name -> the textbox of the same table that shows it as is).
    param([Parameter(Mandatory)][string]$Path)
    $x = [xml][System.IO.File]::ReadAllText($Path)
    $ns = New-Object System.Xml.XmlNamespaceManager $x.NameTable
    $ns.AddNamespace('r', $x.DocumentElement.NamespaceURI)
    foreach ($dt in $x.SelectNodes('//r:Textbox//r:Drillthrough', $ns)) {
        $box = $dt.SelectSingleNode('ancestor::r:Textbox[1]', $ns)
        if ($box.GetAttribute('Name') -like '*_caption') { continue }
        $table = $dt.SelectSingleNode('ancestor::r:Tablix[1]', $ns)
        $fields = @{}
        if ($table) {
            # A group row's own name: what a click on one of its numbers passes in Only.
            foreach ($b in $table.SelectNodes('.//r:Textbox', $ns)) {
                $v = $b.SelectSingleNode('.//r:TextRun/r:Value', $ns)
                if ($v -and $v.InnerText -match '^=IIf\(Fields!(\w+)\.Value = "", "\(none\)", Fields!\1\.Value\)$') { $fields['group ' + $Matches[1]] = $b.GetAttribute('Name') }
            }
            foreach ($b in $table.SelectNodes('.//r:Textbox', $ns)) {
                $v = $b.SelectSingleNode('.//r:TextRun/r:Value', $ns)
                if ($v -and $v.InnerText -match '^=Fields!(\w+)\.Value$' -and -not $fields.ContainsKey($Matches[1])) { $fields[$Matches[1]] = $b.GetAttribute('Name') }
            }
        }
        $params = [ordered]@{}
        foreach ($p in $dt.SelectNodes('r:Parameters/r:Parameter', $ns)) { $params[$p.GetAttribute('Name')] = $p.SelectSingleNode('r:Value', $ns).InnerText }
        # "=IIf(<there's something in the box>, "Client health", Nothing)": a blank or a zero isn't a link. Any other
        # condition (When in the definition) can't be worked out from the page and stays an expression.
        $target = $dt.SelectSingleNode('r:ReportName', $ns).InnerText
        if ($target -match '^=IIf\((.+), "([^"]+)", Nothing\)$') {
            $name = $Matches[2]
            if ($Matches[1] -match '^\((.+) & ""\) <> "" And \(\1 & ""\) <> "0"$|^Not IsNothing\(.+\)$') { $target = $name }
        }
        [pscustomobject]@{ Box = $box.GetAttribute('Name'); Target = $target; Params = $params; Row = [bool]$table; Fields = $fields }
    }
}

function Get-Defaults {
    # The report's own default for each parameter that has a fixed one.
    param([Parameter(Mandatory)][string]$Path)
    $x = [xml][System.IO.File]::ReadAllText($Path)
    $ns = New-Object System.Xml.XmlNamespaceManager $x.NameTable
    $ns.AddNamespace('r', $x.DocumentElement.NamespaceURI)
    $d = @{}
    foreach ($p in $x.SelectNodes('//r:ReportParameter', $ns)) {
        $v = $p.SelectSingleNode('r:DefaultValue/r:Values/r:Value', $ns)
        if ($v -and $v.InnerText -notlike '=*') { $d[$p.GetAttribute('Name')] = $v.InnerText }
    }
    $d
}

function Resolve-Value {
    # What a click passes for one parameter, or $null when the page doesn't show enough to know.
    param([string]$Expression, [hashtable]$Current, [hashtable]$Fields, [System.Xml.XmlElement]$RowNode)
    if ($Expression -notlike '=*') { return $Expression }
    if ($Expression -match '^=Parameters!(\w+)\.Value$') { if ($Current.ContainsKey($Matches[1])) { return $Current[$Matches[1]] } else { return $null } }
    if ($Expression -eq '=First(Fields!CollectionID.Value, "LinkCollection")') { return $Current['LinkCollection'] }   # what the page says, below
    if ($Expression -match '^=(""""\s*&\s*)?Fields!(\w+)\.Value(\s*&\s*"""")?$') {
        $quoted = $Matches.ContainsKey(1) -and $Matches[1]
        $f = $Matches[2]
        if (-not $RowNode -or -not $Fields.ContainsKey($f) -or -not $RowNode.HasAttribute($Fields[$f])) { return $null }
        $v = $RowNode.GetAttribute($Fields[$f])
        if ($quoted) { return '"' + $v + '"' } else { return $v }
    }
    # A number on a top group row passes the group's name; on an inner one also the names above it, which this row doesn't show.
    if ($Expression -match '^=IIf\(Fields!(\w+)\.Value & "" = "", "\(none\)", Fields!\1\.Value & ""\)$' -and $RowNode -and $Fields.ContainsKey('group ' + $Matches[1])) {
        $a = $Fields['group ' + $Matches[1]]
        if ($RowNode.HasAttribute($a)) { return $RowNode.GetAttribute($a) }
    }
    $null
}

function Get-ClickedTables {
    # The target's tables that the click changes: their filter or query uses a choice the click set to something other
    # than its default. When the click sets nothing special, every table that lists rows. With View = List the parts
    # that aren't the list are hidden, so they don't count.
    param([Parameter(Mandatory)][string]$Path, [Parameter(Mandatory)][hashtable]$Passed)
    $x = [xml][System.IO.File]::ReadAllText($Path)
    $ns = New-Object System.Xml.XmlNamespaceManager $x.NameTable
    $ns.AddNamespace('r', $x.DocumentElement.NamespaceURI)
    $default = Get-Defaults $Path
    $set = @($Passed.Keys | Where-Object { $_ -notin 'CollID', 'DeviceName', 'FromColl', 'RecordID', 'View' -and $Passed[$_] -ne $(if ($default.ContainsKey($_)) { $default[$_] } else { '' }) })
    $all = @(); $changed = @()
    foreach ($t in $x.SelectNodes('//r:Tablix[r:DataSetName]', $ns)) {
        $name = $t.GetAttribute('Name') -replace '^tbl_', ''
        if (-not $t.SelectSingleNode(".//r:Group[@Name='$($name)_Details']", $ns)) { continue }
        $hidden = @($t.SelectNodes('ancestor-or-self::*/r:Visibility/r:Hidden', $ns) | ForEach-Object { $_.InnerText })
        if ($Passed.ContainsKey('View') -and $Passed['View'] -eq 'List' -and @($hidden | Where-Object { $_ -match 'Parameters!View\.Value' -and $_ -notmatch ' And Not \(|^=Not \(' }).Count) { continue }
        $all += $name
        $uses = @($t.SelectNodes('r:Filters//r:FilterExpression', $ns) | ForEach-Object { $_.InnerText }) + $hidden
        $uses += @($x.SelectNodes("//r:DataSet[@Name='$($t.SelectSingleNode('r:DataSetName', $ns).InnerText)']//r:QueryParameter/r:Value", $ns) | ForEach-Object { $_.InnerText })
        if (@($set | Where-Object { $uses -match "Parameters!$_\." }).Count) { $changed += $name }
    }
    if ($changed.Count) { $changed } else { $all }
}

function Get-ListCounts {
    # For each of these tables in an XML render: its rows, and its different device names (0 when it's empty).
    param([Parameter(Mandatory)][xml]$Xml, [string[]]$Table)
    foreach ($t in $Table) {
        $rows = @($Xml.SelectNodes("//*[local-name() = '$($t)_Details']"))
        $rows.Count
        if ($rows.Count) { @($rows | ForEach-Object { $_.Attributes } | Where-Object { $_.LocalName -like '*_Device' } | ForEach-Object { $_.Value } | Select-Object -Unique).Count }
    }
}

function Get-HeadingCount([xml]$Xml, [string[]]$Table) {
    # The number a list's heading gives: 611 in "Devices: Behind (611)", 36 and 29 in "(36 parts on 29 devices)".
    foreach ($t in $Table) {
        $h = $Xml.SelectSingleNode("//@*[local-name() = 'head_$t']")
        if ($h -and $h.Value -match '\((?:first )?([\d.,\s]+?)(?: \D+ ([\d.,\s]+?) \D+)?\)$') { foreach ($g in 1, 2) { if ($Matches.ContainsKey($g)) { [int64]($Matches[$g] -replace '\D') } } }
    }
}

function Get-Render([string]$ReportPath, [hashtable]$Params) {
    $escaped = ($ReportPath.Split('/') | ForEach-Object { [uri]::EscapeDataString($_) }) -join '/'
    $q = ($Params.Keys | Sort-Object | ForEach-Object { "$_=" + [uri]::EscapeDataString([string]$Params[$_]) }) -join '&'
    $req = @{ Uri = "$($point.ReportServerUri)?$escaped&rs:Command=Render&rs:Format=XML&$q"; UseBasicParsing = $true; TimeoutSec = 600 }
    if ($Credential) { $req.Credential = $Credential } else { $req.UseDefaultCredentials = $true }
    try { @{ Ok = $true; Xml = [xml][System.Text.Encoding]::UTF8.GetString((Invoke-WebRequest @req).RawContentStream.ToArray()).TrimStart([char]0xFEFF); Error = '' } }
    catch {
        $msg = $_.Exception.Message
        if ($_.Exception.PSObject.Properties['Response'] -and $_.Exception.Response) {
            try { $msg += ' ' + ((New-Object System.IO.StreamReader($_.Exception.Response.GetResponseStream())).ReadToEnd() -replace '<[^>]+>', ' ' -replace '\s+', ' ').Trim() } catch { }
        }
        @{ Ok = $false; Xml = $null; Error = $msg.Substring(0, [math]::Min(300, $msg.Length)) }
    }
}

$site = Get-Layer8Site -SiteServer $SiteServer
$point = @(Get-Layer8ReportingPoint -Site $site)[0]
$folder = if ($FolderName) { Get-Layer8ReportFolder -RootFolder $point.RootFolder -FolderName $FolderName } else { Get-Layer8ReportFolder -RootFolder $point.RootFolder }
if (-not $DeviceName) {
    $DeviceName = Get-WmiObject -ComputerName $site.Provider -Namespace $site.Namespace -Class SMS_FullCollectionMembership -Filter "CollectionID = '$CollectionId' AND IsClient = 1" |
        ForEach-Object { $_.Name } | Sort-Object | Select-Object -First 1
}
if (-not $DeviceName) { throw "No client in $CollectionId that you can see." }
$rs = New-Layer8SsrsProxy -ReportServerUri $point.ReportServerUri
$deployed = @($rs.ListChildren($folder, $false) | Where-Object { $_.TypeName -eq 'Report' } | ForEach-Object { $_.Name })
$who = if ($Credential) { $Credential.UserName } else { 'you' }
Write-Host "Site $($site.SiteCode), folder $folder, as $who, collection $CollectionId, device $DeviceName." -ForegroundColor Cyan

$opened = @{}
$untested = 0
foreach ($file in @(Get-ChildItem -LiteralPath $RdlFolder -Filter '*.rdl' | Where-Object { $n = $_.BaseName; $deployed -contains $n -and @($Report -split ',' | Where-Object { $n -like $_.Trim() }).Count })) {
    $rn = $file.BaseName
    $now = Get-Defaults $file.FullName
    $names = @(([xml][System.IO.File]::ReadAllText($file.FullName)).Report.ReportParameters.ReportParameter | ForEach-Object { $_.Name })
    if ($names -contains 'CollID') { $now['CollID'] = $CollectionId }
    if ($names -contains 'DeviceName') { $now['DeviceName'] = $DeviceName }
    if ($names -contains 'TargetBuild') { $now['TargetBuild'] = '0' }   # Windows releases: what Windows offers, its first choice
    foreach ($k in 'UserSIDs', 'UserTokenSIDs') { $now.Remove($k) }
    $page = Get-Render "$folder/$rn" $now
    if (-not $page.Ok) { Add-Result FAIL "$rn" "didn't open: $($page.Error)"; continue }
    # A device report opened by name picks the collection its links use, and says which: "Links look in All Systems (SMS00001)".
    # A report on the whole site (Remote control sessions) has no such line.
    $scopeLine = $page.Xml.SelectSingleNode("//@*[local-name() = 'Scope']")
    if ($scopeLine -and $scopeLine.Value -match 'Links look in .+ \((\w{8})\)$') { $now['LinkCollection'] = $Matches[1] }
    foreach ($c in @(Get-Clicks $file.FullName)) {
        $check = "$rn, $($c.Box) opens $($c.Target)"
        if ($c.Target -like '=*' -or $deployed -notcontains $c.Target) { if ($c.Target -notlike '=*') { Add-Result FAIL $check 'the target is not deployed' } else { $untested++ }; continue }
        # The first place on the page where the box has something in it.
        $node = $page.Xml.SelectSingleNode("//*[@*[local-name() = '$($c.Box)' and string-length(.) > 0 and . != '0']]")
        if (-not $node) { $untested++; continue }
        $shown = $node.GetAttribute($c.Box)
        if ($shown -match '^(-|no .*)$') { $untested++; continue }   # a tile with no data isn't a link
        $pass = @{}; $known = $true
        foreach ($k in $c.Params.Keys) {
            $v = Resolve-Value $c.Params[$k] $now $c.Fields $(if ($c.Row) { $node } else { $null })
            if ($null -eq $v) { $known = $false; break }
            $pass[$k] = $v
        }
        if (-not $known) { $untested++; continue }
        $key = $c.Target + '|' + (($pass.Keys | Sort-Object | ForEach-Object { "$_=$($pass[$_])" }) -join '|')
        if (-not $opened.ContainsKey($key)) {
            $r = Get-Render "$folder/$($c.Target)" $pass
            $opened[$key] = if ($r.Ok) {
                $lists = @(Get-ClickedTables (Join-Path $RdlFolder "$($c.Target).rdl") $pass)
                @{ Ok = $true; Counts = @(Get-ListCounts $r.Xml $lists); Heads = @(Get-HeadingCount $r.Xml $lists) }
            } else { $r }
        }
        $o = $opened[$key]
        if (-not $o.Ok) { Add-Result FAIL $check "the click failed: $($o.Error)"; continue }
        if ($shown -notmatch '^[\d,.\s]+$' -or $shown -match '[.,]\d{1,2}$' -or $c.Box -match '_(Version|Build|Release|Code|KB)$') { Add-Result PASS $check "'$shown' opened"; continue }
        $n = [int64]($shown -replace '\D', '')
        if ($notRows.ContainsKey("$rn|$($c.Box)")) { Add-Result PASS $check "$n $($notRows["$rn|$($c.Box)"])" }
        elseif (($o.Counts -contains $n -and (-not $o.Heads -or $o.Heads -contains $n)) -or ($n -gt 5000 -and $o.Counts -contains 5000)) { Add-Result PASS $check "$n, and the list has $n" }
        elseif ($o.Counts -contains $n) { Add-Result FAIL $check "$n clicked and the list has $n, but its heading says $($o.Heads -join ', ')" }
        else { Add-Result FAIL $check "$n clicked, but the list it opens has $(@($o.Counts | Select-Object -Unique) -join ', ') rows or devices" }
    }
}
Add-Result INFO 'Not tested here' "$untested link(s): nothing in the box on this site, or the value depends on a condition or a group"

$fails = @($results | Where-Object Result -eq 'FAIL').Count
$passes = @($results | Where-Object Result -eq 'PASS').Count
$resultsDir = Join-Path $PSScriptRoot 'Results'
if (-not (Test-Path -LiteralPath $resultsDir)) { $null = New-Item -ItemType Directory -Path $resultsDir }
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$md = @("# Layer8 reports click test, $stamp", '', "$passes PASS, $fails FAIL. Site $($site.SiteCode), folder $folder, as $who, collection $CollectionId, device $DeviceName.", '', '| Result | Check | Detail |', '|---|---|---|')
$md += $results | ForEach-Object { "| $($_.Result) | $($_.Check) | $($_.Detail -replace '\|', '/') |" }
$out = Join-Path $resultsDir "Clicks-$stamp.md"
Set-Content -LiteralPath $out -Value $md -Encoding UTF8
Write-Host "$passes PASS, $fails FAIL. Report: $out" -ForegroundColor $(if ($fails) { 'Red' } else { 'Green' })
exit $fails
