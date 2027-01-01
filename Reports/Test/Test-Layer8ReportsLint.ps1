<#
.SYNOPSIS
    The portability linter: checks every Layer8 query and report against the rules in Reports\STYLE.md.

.DESCRIPTION
    Plug and play means a report works at any ConfigMgr site with no edits. This script fails anything that
    would break that: site codes, server or database names, writes, views that skip role-based access,
    SQL newer than SQL Server 2017, a report that lets 'disabled' through, a report out of step with its query.
    Each rule has an ID (STYLE.md explains it). Every query and report gets PASS or FAIL per rule, written to
    the screen and to Reports\Test\Results\Lint-<time>.md.

    -SelfTest also runs the files in Reports\Test\LintCases: each is broken on purpose and says on its first
    line which rule must catch it ("-- expect: L03"). The self test fails if a case passes or fails on the
    wrong rule.

    Read-only. Runs in Windows PowerShell 5.1 or PowerShell 7, on DEV01 or anywhere with the repo.

.PARAMETER SelfTest
    Also prove each rule catches its broken example.

.EXAMPLE
    .\Reports\Test\Test-Layer8ReportsLint.ps1 -SelfTest
#>
[CmdletBinding()]
param([switch]$SelfTest)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2.0
$reports = Split-Path $PSScriptRoot -Parent
. (Join-Path $reports 'Layer8Reports.Common.ps1')

$results = New-Object System.Collections.Generic.List[object]
function Add-Result([string]$Result, [string]$Item, [string]$Rule, [string]$Detail) {
    $results.Add([pscustomobject]@{ Result = $Result; Item = $Item; Rule = $Rule; Detail = $Detail })
    $color = @{ PASS = 'Green'; FAIL = 'Red'; WARN = 'Yellow'; INFO = 'Gray' }[$Result]
    Write-Host ("{0,-4} {1,-4} {2}  {3}" -f $Result, $Rule, $Item, $Detail) -ForegroundColor $color
}

# Allowed exceptions to L05 (a v_ view or a non-rbac function): "<file relative to Queries>|<name>|<why>".
$allowPath = Join-Path $PSScriptRoot 'lint-allow.txt'
$allow = @{}
if (Test-Path -LiteralPath $allowPath) {
    foreach ($line in Get-Content -LiteralPath $allowPath) {
        if ($line -match '^\s*#' -or -not $line.Trim()) { continue }
        $parts = $line.Split('|')
        if ($parts.Count -ge 3 -and $parts[2].Trim()) { $allow["$($parts[0].Trim())|$($parts[1].Trim().ToLowerInvariant())"] = $parts[2].Trim() }
    }
}

function Remove-SqlNoise([string]$Sql, [switch]$KeepStrings) {
    # Comments out; string literals emptied (unless -KeepStrings), so names in text can't trip a rule.
    $s = [regex]::Replace($Sql, '/\*[\s\S]*?\*/', ' ')
    $s = [regex]::Replace($s, '--[^\r\n]*', ' ')
    if (-not $KeepStrings) { $s = [regex]::Replace($s, "N?'(?:[^']|'')*'", "''") }
    $s
}

# Rules on SQL text. Each: ID, what it means, and a test returning the offending text (or nothing).
$sqlRules = @(
    @{ Id = 'L01'; Name = 'no USE'; Test = { param($c, $k) if ($c -match '(?i)\bUSE\s+(?!HINT\s*\()\[?\w') { $Matches[0] } } }
    @{ Id = 'L02'; Name = 'no three or four-part names'; Test = { param($c, $k) if ($c -match '(\[?[A-Za-z_][\w$]*\]?\s*\.\s*){2,}\[?[A-Za-z_][\w$]*\]?') { $Matches[0] } } }
    @{ Id = 'L03'; Name = 'no site codes or database names'; Test = { param($c, $k)
            if ($k -match '(?i)\bCM_[A-Z0-9]{3}\b') { return $Matches[0] }
            if ($k -match '(?i)\bConfigMgr_[A-Z0-9]{3}\b') { return $Matches[0] }
            foreach ($m in [regex]::Matches($k, "(?i)'([A-Z0-9]{3}[0-9A-F]{5})'")) { if ($m.Groups[1].Value -notmatch '(?i)^SMS0000[0-9A-F]$') { return $m.Value } } } }
    @{ Id = 'L04'; Name = 'read-only: SELECT only (temp tables allowed)'; Test = { param($c, $k)
            # Temp tables are scratch space in tempdb, gone when the report's connection closes (ConfigMgr's own reports
            # use them): SELECT ... INTO #x, an index on #x and DROP TABLE IF EXISTS #x pass. Anything else that writes fails.
            $t = $c -replace '(?i)\bINTO\s+#\w+', ' ' -replace '(?i)\bCREATE\s+(UNIQUE\s+)?(CLUSTERED\s+|NONCLUSTERED\s+)?INDEX\s+\w+\s+ON\s+#\w+', ' ' -replace '(?i)\bDROP\s+TABLE\s+IF\s+EXISTS\s+#\w+(\s*,\s*#\w+)*', ' ' -replace '#(?=\w)', 'tmp_'
            if ($t -match '(?i)\b(INSERT|UPDATE|DELETE|MERGE|EXEC|EXECUTE|TRUNCATE|DROP|ALTER|CREATE|GRANT|DENY|REVOKE|INTO|OPENROWSET|OPENQUERY|OPENDATASOURCE|BULK|xp_\w+|sp_\w+)\b') { $Matches[0] } } }
    @{ Id = 'L05'; Name = 'role-based access: fn_rbac_* only'; Test = { param($c, $k, $f)
            foreach ($m in [regex]::Matches($c, '(?i)\b(v_\w+|fn_(?!rbac_)\w+)\b')) { if (-not $allow.ContainsKey("$f|$($m.Value.ToLowerInvariant())")) { return $m.Value } } } }
    @{ Id = 'L06'; Name = 'no SELECT *'; Test = { param($c, $k) if ($c -match '(?i)SELECT\s+(DISTINCT\s+|TOP\s*\(?\d+\)?\s+)?\*|\w\.\*') { $Matches[0] } } }
    @{ Id = 'L07'; Name = 'SQL Server 2017 features only'; Test = { param($c, $k) if ($c -match '(?i)\b(?:APPROX_COUNT_DISTINCT|APPROX_PERCENTILE_\w+|GREATEST|LEAST|DATETRUNC|DATE_BUCKET|GENERATE_SERIES|JSON_OBJECT|JSON_ARRAY|JSON_OBJECTAGG|JSON_ARRAYAGG|EDIT_DISTANCE\w*|REGEXP_\w+|PRODUCT|BASE64_\w+)\s*\(|\bCURRENT_DATE\b|\bIS\s+(NOT\s+)?DISTINCT\s+FROM\b|\bWINDOW\s+\w+\s+AS\b|STRING_SPLIT\s*\([^()]*,[^()]*,') { $Matches[0] } } }
    @{ Id = 'L08'; Name = "no 'disabled' outside the header"; Test = { param($c, $k) if ($k -match "(?i)'disabled'") { $Matches[0] } } }
    @{ Id = 'L09'; Name = 'Add/Remove Programs: one view only'; Test = { param($c, $k) if ($c -match '(?i)ADD_REMOVE_PROGRAMS' -and $c -match '(?i)Add_Remove_Programs\b(?!_)' -and $c -match '(?i)GS_ADD_REMOVE_PROGRAMS') { 'combined view joined to a _GS_ view' } } }
    @{ Id = 'L10'; Name = 'no NOLOCK hints'; Test = { param($c, $k) if ($c -match '(?i)\bNOLOCK\b|READUNCOMMITTED') { $Matches[0] } } }
    @{ Id = 'L13'; Name = 'model names and Windows releases come from the shared includes'; Test = { param($c, $k, $f)
        if ($f -notmatch '^_Shared\\' -and ($k -match "(?i)PATINDEX\s*\(\s*N?'% Gen \[0-9\]%'|PATINDEX\s*\(\s*N?'% G\[0-9\]%'" -or $k -match "(?i)\(\s*\d{5}\s*,\s*\d\s*,\s*N?'Windows 1[01] ")) { 'use --#include ModelNames or --#include ReleaseNames' } } }
    @{ Id = 'L12'; Name = 'never recovery keys or LAPS passwords'; Test = { param($c, $k) if ($c -match '(?i)\b\w*(?:Recovery|AdmPwd|Password)\w*\b|(?:\b|_)LAPS(?:\b|_)\w*') { $Matches[0] } } }
    @{ Id = 'L14'; Name = 'never any part of a product key'; Test = { param($c, $k) if ($c -match '(?i)\b\w*(?:ProductKey|OfflineInstallationId|DigitalProductId)\w*\b') { $Matches[0] } } }
)

function Test-QueryFile([string]$Path, [string]$Rel) {
    $raw = [System.IO.File]::ReadAllText($Path) -replace '^\s*(--[^\r\n]*\r?\n)+', ''
    $failed = @()
    # L11: the header comment documents the query (STYLE.md).
    $head = [regex]::Match($raw, '^\s*/\*[\s\S]*?\*/')
    $missing = @('Purpose:', 'Parameters:', 'Times:', 'Tier:') | Where-Object { -not $head.Success -or $head.Value -notmatch [regex]::Escape($_) }
    if ($missing) { $failed += [pscustomobject]@{ Rule = 'L11'; Detail = 'header missing ' + ($missing -join ', ') } }
    $body = $raw -replace '^\s*/\*[\s\S]*?\*/', ''
    $own = Remove-SqlNoise $body -KeepStrings
    try { $body = Read-Layer8Query $Path } catch { $failed += [pscustomobject]@{ Rule = 'L13'; Detail = $_.Exception.Message } }
    $code = Remove-SqlNoise $body
    $keep = Remove-SqlNoise $body -KeepStrings
    foreach ($r in $sqlRules) {
        $hit = if ($r.Id -eq 'L13') { & $r.Test $code $own $Rel } else { & $r.Test $code $keep $Rel }
        if ($hit) { $failed += [pscustomobject]@{ Rule = $r.Id; Detail = "$($r.Name): $hit" } }
    }
    ,$failed
}

$queryRoot = Join-Path $reports 'Queries'
Write-Host "== Queries" -ForegroundColor Cyan
foreach ($f in Get-ChildItem -LiteralPath $queryRoot -Recurse -Filter '*.sql' | Sort-Object FullName) {
    $rel = $f.FullName.Substring($queryRoot.Length + 1) -replace '/', '\'
    $failed = Test-QueryFile $f.FullName $rel
    if ($failed.Count) { foreach ($x in $failed) { Add-Result FAIL $rel $x.Rule $x.Detail } }
    else { Add-Result PASS $rel 'L*' 'all query rules' }
}

function Get-FieldScope([string]$Text, [int]$At) {
    # The dataset an aggregate around a field names as its last argument, or nothing: First(Fields!X.Value, "Set"),
    # Sum(IIf(Fields!X.Value = 1, 1, 0), "Set"). A name anywhere else isn't a scope.
    $bare = [regex]::Replace($Text, '"[^"]*"', { param($q) '"' + ('_' * ($q.Length - 2)) + '"' })   # brackets inside text don't count
    $depth = 0
    for ($i = $At - 1; $i -ge 0; $i--) {
        if ($bare[$i] -eq ')') { $depth++; continue }
        if ($bare[$i] -ne '(') { continue }
        if ($depth) { $depth--; continue }
        if ($bare.Substring(0, $i) -notmatch '\b(First|Last|Sum|Count|CountDistinct|Max|Min|Avg)$') { continue }
        $d = 0
        for ($j = $i; $j -lt $bare.Length; $j++) {
            if ($bare[$j] -eq '(') { $d++ } elseif ($bare[$j] -eq ')') { $d--; if (-not $d) { break } }
        }
        if ($Text.Substring($i, [math]::Min($j, $Text.Length) - $i) -match ',\s*"([^"]+)"\s*$') { return $Matches[1] }
        return ''
    }
    ''
}

function Test-RdlFile([string]$Path) {
    $text = [System.IO.File]::ReadAllText($Path)
    try { [xml]$x = $text } catch { return ,@("R01 not valid XML: $($_.Exception.Message)") }
    $ns = New-Object System.Xml.XmlNamespaceManager($x.NameTable)
    $ns.AddNamespace('r', $x.DocumentElement.NamespaceURI)
    $bad = @()
    $params = @($x.SelectNodes('//r:ReportParameters/r:ReportParameter', $ns))
    if ($params.Count -lt 2 -or $params[0].GetAttribute('Name') -ne 'UserTokenSIDs' -or $params[1].GetAttribute('Name') -ne 'UserSIDs') { $bad += 'R02 UserTokenSIDs and UserSIDs must be the first two parameters' }
    foreach ($p in $params | Where-Object { $_.GetAttribute('Name') -in 'UserTokenSIDs', 'UserSIDs' }) {
        if ($p.SelectSingleNode('r:Prompt', $ns)) { $bad += "R02 $($p.GetAttribute('Name')) must be internal (no Prompt), so a URL can't set it" }
    }
    $tok = $x.SelectSingleNode("//r:ReportParameter[@Name='UserTokenSIDs']/r:DefaultValue/r:Values/r:Value", $ns)
    if (-not $tok -or $tok.InnerText -ne '=SrsResources.UserIdentity.GetUserSIDs(User!UserID)') { $bad += 'R02 UserTokenSIDs default must be SrsResources.UserIdentity.GetUserSIDs(User!UserID)' }
    if (-not ($x.SelectNodes('//r:CodeModules/r:CodeModule', $ns) | Where-Object { $_.InnerText -eq 'SrsResources, culture=neutral' })) { $bad += 'R03 CodeModule SrsResources, culture=neutral missing' }
    foreach ($q in $x.SelectNodes('//r:DataSet/r:Query', $ns)) {
        $setName = $q.ParentNode.GetAttribute('Name')
        $t = $q.SelectSingleNode('r:Timeout', $ns)
        if (-not $t -or [int]$t.InnerText -lt 60) { $bad += "R04 dataset $setName needs a Timeout of at least 60 s" }
        if ($setName -ne 'AdminID' -and $q.SelectSingleNode('r:CommandText', $ns).InnerText -notmatch '@UserSIDs') { $bad += "R09 dataset $setName doesn't use @UserSIDs" }
        # R12: every field a dataset declares is in its query (the report server logs an error for one that isn't).
        $sqlText = $q.SelectSingleNode('r:CommandText', $ns).InnerText
        foreach ($df in $q.ParentNode.SelectNodes('r:Fields/r:Field/r:DataField', $ns)) {
            if ($sqlText -notmatch ('\b' + [regex]::Escape($df.InnerText) + '\b')) { $bad += "R12 dataset $setName declares field $($df.InnerText), which its query doesn't return" }
        }
        $sqlFailed = @()
        $c = Remove-SqlNoise $q.SelectSingleNode('r:CommandText', $ns).InnerText
        $k = Remove-SqlNoise $q.SelectSingleNode('r:CommandText', $ns).InnerText -KeepStrings
        foreach ($r in $sqlRules) { if ($r.Id -notin 'L05', 'L13') { $hit = & $r.Test $c $k ''; if ($hit) { $sqlFailed += "$($r.Id) in dataset $($setName): $hit" } } }
        $bad += $sqlFailed
    }
    foreach ($d in $x.SelectNodes('//r:DataSources/r:DataSource', $ns)) {
        $ref = $d.SelectSingleNode('r:DataSourceReference', $ns)
        if (-not $ref -or $ref.InnerText -notmatch [regex]::Escape($Layer8DataSourceGuid)) { $bad += "R05 data source $($d.GetAttribute('Name')) must reference $Layer8DataSourceGuid" }
    }
    if ($text -match "(?i)'disabled'|>disabled<") { $bad += "R08 the word 'disabled' as a value is in the report" }
    # R13: the parameter grid has 8 columns at most (the report server refuses the upload otherwise; the schema allows it).
    $cols = $x.SelectSingleNode('//r:ReportParametersLayout/r:GridLayoutDefinition/r:NumberOfColumns', $ns)
    if ($cols -and [int]$cols.InnerText -gt 8) { $bad += "R13 the parameter grid has $($cols.InnerText) columns; the report server takes 8 at most" }
    # R14: an expression with a piece missing, such as "= & Fields!Person.Value & ". It's well-formed XML, so only the
    # report server would notice, and it refuses the whole report (lab, Dec 23, 2026).
    foreach ($v in $x.SelectNodes("//*[not(*) and starts-with(text(), '=')]", $ns)) {
        $bare = [regex]::Replace($v.InnerText.Substring(1), '"(?:[^"]|"")*"', 'S').Trim()
        $why = if ($bare.Contains('"')) { 'a quote is never closed' }
            elseif ($bare -match '^$|^[&*/=<>,)]|[&+\-*/=<>,(]$') { 'a value is missing at the start or end' }
            elseif ($bare -match '&\s*[&,)*/=<>]|[(,+*/=]\s*&|,\s*[,)]|\(\s*,') { 'a value is missing in the middle' }
            elseif (($bare -replace '[^(]').Length -ne ($bare -replace '[^)]').Length) { "the brackets don't match" }
        if ($why) { $bad += "R14 $($why): $($v.InnerText)" }
    }
    # R10: every Fields!X.Value points at a field its dataset declares (the report server refuses it otherwise).
    $declared = @{}
    foreach ($set in $x.SelectNodes('//r:DataSets/r:DataSet', $ns)) {
        $declared[$set.GetAttribute('Name')] = @($set.SelectNodes('r:Fields/r:Field', $ns) | ForEach-Object { $_.GetAttribute('Name') })
    }
    # Any expression (values, chart groups and labels, colours, visibility), not just <Value>.
    foreach ($v in $x.SelectNodes("//*[not(*) and contains(text(), 'Fields!')]", $ns)) {
        foreach ($m in [regex]::Matches($v.InnerText, 'Fields!(\w+)\.Value')) {
            $scope = Get-FieldScope $v.InnerText $m.Index
            if (-not $scope) {
                $t = $v.SelectSingleNode('(ancestor::r:Tablix | ancestor::r:Chart)[last()]/r:DataSetName', $ns)
                if ($t) { $scope = $t.InnerText }
            }
            if (-not $scope) { $bad += "R10 $($m.Value) has no dataset scope"; continue }
            if (-not $declared.ContainsKey($scope)) { $bad += "R10 $($m.Value): no dataset $scope"; continue }
            if ($declared[$scope] -notcontains $m.Groups[1].Value) { $bad += "R10 $($m.Value): $scope doesn't declare field $($m.Groups[1].Value)" }
        }
    }
    # R11: a drillthrough opens a Layer8 report that's built here, passes only parameters that report has,
    # and never the role-based ones (they're internal; passing them is how someone would try to widen access).
    foreach ($dt in $x.SelectNodes('//r:Drillthrough', $ns)) {
        $target = $dt.SelectSingleNode('r:ReportName', $ns).InnerText
        # A click only some rows have (When in the definition): the name is still written out, and Nothing means no link.
        if ($target -match '^=IIf\(.+, "([^"]+)", Nothing\)$') { $target = $Matches[1] }
        $targetPath = Join-Path (Join-Path $reports 'Rdl') ($target + '.rdl')
        if (-not (Test-Path -LiteralPath $targetPath)) { $bad += "R11 drillthrough to '$target', which isn't a Layer8 report"; continue }
        if (-not $script:targetParams.ContainsKey($target)) {
            [xml]$tx = [System.IO.File]::ReadAllText($targetPath)
            $tns = New-Object System.Xml.XmlNamespaceManager($tx.NameTable); $tns.AddNamespace('r', $tx.DocumentElement.NamespaceURI)
            $script:targetParams[$target] = @($tx.SelectNodes('//r:ReportParameters/r:ReportParameter', $tns) | ForEach-Object { $_.GetAttribute('Name') })
        }
        $has = $script:targetParams[$target]
        foreach ($p in $dt.SelectNodes('r:Parameters/r:Parameter', $ns)) {
            $n = $p.GetAttribute('Name')
            if ($n -in 'UserSIDs', 'UserTokenSIDs') { $bad += "R11 drillthrough to '$target' passes $n" }
            elseif ($has -notcontains $n) { $bad += "R11 drillthrough to '$target' passes $n, which it doesn't have" }
            # R17: a device report opened by name says All Systems in FromColl, and an admin limited to some collections can't open that.
            elseif ($n -eq 'CollID' -and $p.SelectSingleNode('r:Value', $ns).InnerText -match 'Parameters!FromColl\.') { $bad += "R17 a click opens '$target' on FromColl, which this user may not see; use LinkCollection" }
        }
    }
    # R15: a click opens its list at the top. A report where the other parts step aside for the list (it has a View
    # parameter) says View = List in every click on itself, has one way back, and has a table that stays.
    if ($x.SelectSingleNode("//r:ReportParameters/r:ReportParameter[@Name='View']", $ns)) {
        $self = $x.SelectSingleNode("//r:Textbox[@Name='Title']//r:Value", $ns).InnerText
        $back = 0
        foreach ($dt in $x.SelectNodes('//r:Drillthrough', $ns)) {
            $target = $dt.SelectSingleNode('r:ReportName', $ns).InnerText
            if ($target -match '^=IIf\(.+, "([^"]+)", Nothing\)$') { $target = $Matches[1] }
            if ($target -ne $self) { continue }
            $view = $dt.SelectSingleNode("r:Parameters/r:Parameter[@Name='View']/r:Value", $ns)
            if ($view -and $view.InnerText -eq '') { $back++ }
            elseif (-not $view -or $view.InnerText -ne 'List') { $bad += "R15 a click on the report itself doesn't pass View = List: $($dt.ParentNode.ParentNode.ParentNode.ParentNode.GetAttribute('Name'))" }
        }
        if ($back -ne 1) { $bad += "R15 $back links go back to the full report; it needs exactly one" }
        $stay = @($x.SelectNodes('//r:Tablix', $ns) | Where-Object { $h = $_.SelectSingleNode('r:Visibility/r:Hidden', $ns); -not $h -or $h.InnerText -notmatch 'Parameters!View\.Value' })
        $stayIf = @($x.SelectNodes('//r:Tablix', $ns) | Where-Object { $h = $_.SelectSingleNode('r:Visibility/r:Hidden', $ns); $h -and $h.InnerText -match 'Not \(' })
        if (-not $stay -and -not $stayIf) { $bad += 'R15 no table stays when a click opens the list' }
    }
    # R16: a table is as high as its rows say. Any more and the report server leaves that gap when the table is hidden.
    foreach ($t in $x.SelectNodes('//r:Tablix', $ns)) {
        $rowsHigh = 0.0; foreach ($h in $t.SelectNodes('r:TablixBody/r:TablixRows/r:TablixRow/r:Height', $ns)) { $rowsHigh += [double]($h.InnerText -replace 'in$') }
        $high = [double]($t.SelectSingleNode('r:Height', $ns).InnerText -replace 'in$')
        if ([math]::Abs($high - $rowsHigh) -gt 0.001) { $bad += "R16 $($t.GetAttribute('Name')) is $high in high and its rows are $rowsHigh in" }
    }
    # R19: every table sorts by a click on a header. A table in groups sorts its top rows, and a list a click opens isn't
    # in groups: a sort there would only work inside each group.
    foreach ($t in $x.SelectNodes('//r:Tablix[r:DataSetName]', $ns)) {
        $tn = $t.GetAttribute('Name')
        if (-not $t.SelectSingleNode('.//r:UserSort', $ns)) { $bad += "R19 $tn has no header to sort by" }
        $groupName = ($tn -replace '^tbl_') + '_G0'
        if (-not $t.SelectSingleNode(".//r:Group[@Name='$groupName']", $ns)) { continue }
        foreach ($us in $t.SelectNodes('.//r:UserSort', $ns)) {
            $in = $us.SelectSingleNode('r:SortExpressionScope', $ns)
            if (-not $in -or $in.InnerText -ne $groupName) { $bad += "R19 $tn is in groups and a header doesn't sort them"; break }
        }
        $h = $t.SelectSingleNode('r:Visibility/r:Hidden', $ns)
        if ($x.SelectSingleNode("//r:ReportParameters/r:ReportParameter[@Name='View']", $ns) -and (-not $h -or $h.InnerText -match '^=Not ')) { $bad += "R19 $tn is in groups and stays when a click opens the list" }
    }
    # R20: the choices at the top fit across a 1440 pixel window, each row of them. Estimated from the letters, and checked
    # against the lab's report server (Dec 31, 2026: within 20 pixels for the widest ones) with its longest collection name, 41
    # letters with the ID. A list is at least 128 pixels wide there, however short its options, and a text box about 220.
    $shown = @{}
    foreach ($p in $x.SelectNodes('//r:ReportParameters/r:ReportParameter', $ns)) {
        $prompt = $p.SelectSingleNode('r:Prompt', $ns)
        $hid = $p.SelectSingleNode('r:Hidden', $ns)
        if (-not $prompt -or ($hid -and $hid.InnerText -eq 'true')) { continue }
        $labels = @($p.SelectNodes('.//r:ParameterValue/r:Label', $ns) | ForEach-Object { $_.InnerText.Length })
        $box = if ($p.GetAttribute('Name') -eq 'CollID') { 41 * 7 + 4 } elseif ($labels) { [math]::Max(132, ($labels | Measure-Object -Maximum).Maximum * 7 + 4) } elseif ($p.SelectSingleNode('r:ValidValues', $ns)) { 30 * 7 + 4 } else { 235 }
        $shown[$p.GetAttribute('Name')] = 43 + 6.2 * $prompt.InnerText.Length + $box
    }
    $barRows = @{}
    foreach ($cell in $x.SelectNodes('//r:ReportParametersLayout//r:CellDefinition', $ns)) {
        $pn = $cell.SelectSingleNode('r:ParameterName', $ns); $row = $cell.SelectSingleNode('r:RowIndex', $ns).InnerText
        if ($pn -and $shown.ContainsKey($pn.InnerText)) { $barRows[$row] = $shown[$pn.InnerText] + $(if ($barRows.ContainsKey($row)) { $barRows[$row] } else { 0 }) }
    }
    foreach ($row in $barRows.Keys) { if ($barRows[$row] + 92 -gt 1440) { $bad += "R20 the choices at the top need about $([math]::Round($barRows[$row] + 92)) pixels, more than a 1440 window: shorten a label or a choice" } }
    if ($barRows.Count -gt 1 -and $shown.Count -le 6) { $bad += "R20 $($shown.Count) choices on $($barRows.Count) rows; up to six go on one" }
    # R18: nothing sticks out of the paper. A box a hair too wide prints on a page of its own.
    $in = { param($Node, $What) $v = $Node.SelectSingleNode("r:$What", $ns); if ($v) { [double]($v.InnerText -replace 'in$') } else { 0.0 } }
    $page = $x.SelectSingleNode('//r:ReportSection/r:Page', $ns)
    $room = (& $in $page 'PageWidth') - (& $in $page 'LeftMargin') - (& $in $page 'RightMargin')
    foreach ($item in $x.SelectNodes('//r:Body/r:ReportItems/*', $ns)) {
        $right = (& $in $item 'Left') + (& $in $item 'Width')
        if ($right -gt $room + 0.0001) { $bad += "R18 $($item.GetAttribute('Name')) ends at $right in and the page is $room in wide" }
    }
    $footer = $x.SelectSingleNode("//r:PageFooter//r:Textbox[@Name='Footer']", $ns)
    if (-not $footer -or $footer.InnerText -notmatch 'Layer8 ') { $bad += 'R06 footer with the Layer8 version missing' }
    ,$bad
}

Write-Host "== Reports" -ForegroundColor Cyan
$script:targetParams = @{}   # each report's parameter names, read once
foreach ($f in Get-ChildItem -LiteralPath (Join-Path $reports 'Rdl') -Filter '*.rdl' | Sort-Object Name) {
    $name = $f.Name
    $bad = Test-RdlFile $f.FullName
    if ($bad) { foreach ($b in $bad) { Add-Result FAIL $name $b.Substring(0, 3) $b.Substring(4) } }
    else { Add-Result PASS $name 'R*' 'RBAC parameters, SrsResources, timeouts, data source, footer, declared fields, drillthroughs, list view, SQL rules' }
}

Write-Host "== Reports match their queries" -ForegroundColor Cyan
$build = Join-Path $reports 'Build-Layer8Reports.ps1'
$out = & $build -Check 6>&1 2>&1 | Out-String
if ($LASTEXITCODE -eq 0) { Add-Result PASS 'Rdl\*.rdl' 'R07' 'every report equals what its definition and queries build' }
else { Add-Result FAIL 'Rdl\*.rdl' 'R07' ("stale: " + (($out -split "`r?`n") | Where-Object { $_ -match 'STALE' }) -join '; ') }

if ($SelfTest) {
    Write-Host "== Self test (broken on purpose)" -ForegroundColor Cyan
    foreach ($f in Get-ChildItem -LiteralPath (Join-Path $PSScriptRoot 'LintCases') -Filter '*.sql' | Sort-Object Name) {
        $first = (Get-Content -LiteralPath $f.FullName -TotalCount 1)
        if ($first -notmatch 'expect:\s*(L\d\d)') { Add-Result FAIL "LintCases\$($f.Name)" 'SELF' 'first line must say "-- expect: Lnn"'; continue }
        $expect = $Matches[1]
        $failed = Test-QueryFile $f.FullName "LintCases\$($f.Name)"
        $rules = @($failed | ForEach-Object { $_.Rule } | Sort-Object -Unique)
        if ($rules -contains $expect) { Add-Result PASS "LintCases\$($f.Name)" $expect ("caught" + $(if ($rules.Count -gt 1) { " (also $((@($rules) | Where-Object { $_ -ne $expect }) -join ', '))" } else { '' })) }
        else { Add-Result FAIL "LintCases\$($f.Name)" $expect ("not caught; got: " + $(if ($rules) { $rules -join ', ' } else { 'nothing' })) }
    }
}

if ($SelfTest) {
    # Each report rule against a copy of a built report, broken one way at a time. The copy sits in Rdl\ (so
    # R11 can find the drillthrough targets) under a name no definition uses, and is removed after.
    $rdlDir = Join-Path $reports 'Rdl'
    if (Test-Path -LiteralPath (Join-Path $rdlDir 'Fleet at a glance.rdl')) {
        $cases = @(
            @{ Rule = 'R02'; What = 'UserSIDs given a prompt (settable from a URL)'; From = '<ReportParameter Name="UserSIDs"><DataType>String</DataType>'; To = '<ReportParameter Name="UserSIDs"><DataType>String</DataType><Prompt>x</Prompt>' }
            @{ Rule = 'R02'; What = 'UserTokenSIDs default changed'; From = '=SrsResources.UserIdentity.GetUserSIDs(User!UserID)'; To = '=User!UserID' }
            @{ Rule = 'R03'; What = 'SrsResources module removed'; From = '<CodeModule>SrsResources, culture=neutral</CodeModule>'; To = '' }
            @{ Rule = 'R04'; What = 'timeout 30 s'; From = '<Timeout>300</Timeout>'; To = '<Timeout>30</Timeout>' }
            @{ Rule = 'R05'; What = 'data source pointed elsewhere'; From = '<DataSourceReference>{5C6358F2-4BB6-4a1b-A16E-8D96795D8602}</DataSourceReference>'; To = '<DataSourceReference>/Other/Source</DataSourceReference>' }
            @{ Rule = 'R08'; What = "'disabled' in a query"; From = 'fn_rbac_R_System(@UserSIDs)'; To = "fn_rbac_R_System('disabled')" }
            @{ Rule = 'R06'; What = 'footer removed'; From = 'Name="Footer"'; To = 'Name="NotFooter"' }
            @{ Rule = 'R10'; What = 'a used field not declared'; From = '<Field Name="ActivePercent"><DataField>ActivePercent</DataField></Field>'; To = '' }
            @{ Rule = 'R10'; What = 'a chart field not declared'; Sample = 'Executive summary'; From = '<Field Name="Status"><DataField>Status</DataField></Field>'; To = '' }
            @{ Rule = 'R11'; What = 'drillthrough to a report that does not exist'; Sample = 'Executive summary'; From = '<ReportName>Client health</ReportName>'; To = '<ReportName>Some other report</ReportName>' }
            @{ Rule = 'R11'; What = 'a link only some rows have, to a report that does not exist'; Sample = 'Slow collections'; From = '&quot;Client health&quot;, Nothing)'; To = '&quot;Some other report&quot;, Nothing)' }
            @{ Rule = 'R11'; What = 'drillthrough passes UserSIDs'; Sample = 'Executive summary'; From = '<Parameter Name="CollID">'; To = '<Parameter Name="UserSIDs"><Value>x</Value></Parameter><Parameter Name="CollID">' }
            @{ Rule = 'R11'; What = 'drillthrough passes a parameter the target lacks'; Sample = 'Client health'; From = '<Parameter Name="DeviceName">'; To = '<Parameter Name="Colour"><Value>x</Value></Parameter><Parameter Name="DeviceName">' }
            @{ Rule = 'R10'; What = 'a field only a view''s filter uses, not declared'; Sample = 'Dashboard'; From = '<Field Name="Section"><DataField>Section</DataField></Field>'; To = '' }
            @{ Rule = 'R13'; What = 'more than 8 parameter columns'; Sample = 'Software usage'; From = '<NumberOfColumns>4</NumberOfColumns>'; To = '<NumberOfColumns>9</NumberOfColumns>' }
            @{ Rule = 'R14'; What = 'quotes lost from a clicked value'; Sample = 'Software usage'; From = '=&quot;&quot;&quot;&quot; &amp; Fields!Person.Value &amp; &quot;&quot;&quot;&quot;'; To = '= &amp; Fields!Person.Value &amp; ' }
            @{ Rule = 'R14'; What = 'a bracket never closed'; Sample = 'Software usage'; From = '=First(Fields!'; To = '=(First(Fields!' }
            @{ Rule = 'R12'; What = 'a declared field the query does not return'; Sample = 'Shared folders'; From = '<Field Name="ShareName">'; To = '<Field Name="NotThere"><DataField>NotThere</DataField></Field><Field Name="ShareName">' }
            @{ Rule = 'R11'; What = 'a tile or bar drillthrough to a report that does not exist'; Sample = 'Dashboard'; From = '&quot;Pending restarts&quot;, Nothing)'; To = '&quot;Restarts&quot;, Nothing)' }
            @{ Rule = 'R15'; What = 'a click that leaves the list where it was'; Sample = 'Windows releases'; From = '<Parameter Name="View"><Value>List</Value></Parameter>'; To = '' }
            @{ Rule = 'R15'; What = 'no way back to the full report'; Sample = 'Windows releases'; From = '<Parameter Name="View"><Value></Value></Parameter>'; To = '<Parameter Name="View"><Value>List</Value></Parameter>' }
            @{ Rule = 'R16'; What = 'a table higher than its rows'; From = '<Height>0.5in</Height>'; To = '<Height>0.9in</Height>' }
            @{ Rule = 'R18'; What = 'a box wider than the paper'; From = '<Left>0in</Left><Height>0.4in</Height><Width>10in</Width>'; To = '<Left>0in</Left><Height>0.4in</Height><Width>10.001in</Width>' }
            @{ Rule = 'R19'; What = 'a table in groups whose headers sort inside the groups'; Sample = 'Windows releases'; From = '<SortExpressionScope>ByModel_G0</SortExpressionScope>'; To = '' }
            @{ Rule = 'R19'; What = 'a list in groups behind a click'; Sample = 'Where devices are'; From = '<Hidden>=(Parameters!View'; To = '<Hidden>=Not (Parameters!View' }
            @{ Rule = 'R20'; What = 'a label too long for one row of choices'; Sample = 'Hardware lifecycle'; From = '<Prompt>Price</Prompt>'; To = '<Prompt>Price per device (blank for counts only)</Prompt>' }
            @{ Rule = 'R20'; What = 'a sixth choice that makes the row too wide'; Sample = 'Hardware lifecycle'; From = '<Prompt>Quiet</Prompt><Hidden>true</Hidden>'; To = '<Prompt>Quiet</Prompt>' }
            @{ Rule = 'R20'; What = 'three choices on two rows'; Sample = 'Windows releases'; From = '<RowIndex>0</RowIndex><ParameterName>Show<'; To = '<RowIndex>1</RowIndex><ParameterName>Show<' }
            @{ Rule = 'R17'; What = 'a device report''s click on a collection the user may not see'; Sample = 'Device details'; From = '=First(Fields!CollectionID.Value, &quot;LinkCollection&quot;)</Value>'; To = '=Parameters!FromColl.Value</Value>' }
        )
        $tmp = Join-Path $rdlDir ('l8lint-selftest-' + [guid]::NewGuid().ToString('N') + '.rdl')
        try {
            foreach ($c in $cases) {
                $sampleName = if ($c.ContainsKey('Sample')) { $c.Sample } else { 'Fleet at a glance' }
                $samplePath = Join-Path $rdlDir ($sampleName + '.rdl')
                $good = if (Test-Path -LiteralPath $samplePath) { [System.IO.File]::ReadAllText($samplePath) } else { '' }
                if (-not $good.Contains($c.From)) { Add-Result FAIL "rdl: $($c.What)" $c.Rule "$sampleName lacks the text to break"; continue }
                [System.IO.File]::WriteAllText($tmp, $good.Replace($c.From, $c.To))
                $rules = @(Test-RdlFile $tmp | ForEach-Object { $_.Substring(0, 3) } | Sort-Object -Unique)
                if ($rules -contains $c.Rule) { Add-Result PASS "rdl: $($c.What)" $c.Rule 'caught' }
                else { Add-Result FAIL "rdl: $($c.What)" $c.Rule ("not caught; got: " + $(if ($rules) { $rules -join ', ' } else { 'nothing' })) }
            }
        } finally { Remove-Item -LiteralPath $tmp -ErrorAction SilentlyContinue }
    }
}

$fails = @($results | Where-Object Result -eq 'FAIL').Count
$passes = @($results | Where-Object Result -eq 'PASS').Count
$resultsDir = Join-Path $PSScriptRoot 'Results'
if (-not (Test-Path -LiteralPath $resultsDir)) { $null = New-Item -ItemType Directory -Path $resultsDir }
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$md = @("# Layer8 reports lint, $stamp", '', "$passes PASS, $fails FAIL", '', '| Result | Rule | Item | Detail |', '|---|---|---|---|')
$md += $results | ForEach-Object { "| $($_.Result) | $($_.Rule) | $($_.Item) | $($_.Detail -replace '\|', '/') |" }
$report = Join-Path $resultsDir "Lint-$stamp.md"
Set-Content -LiteralPath $report -Value $md -Encoding UTF8
Write-Host ''
Write-Host "$passes PASS, $fails FAIL. Report: $report" -ForegroundColor $(if ($fails) { 'Red' } else { 'Green' })
exit $fails
