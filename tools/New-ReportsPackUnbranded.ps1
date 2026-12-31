<#
.SYNOPSIS
    Builds the unbranded reports pack: Build\Release\<version>\<PackName>-<version>.zip, and checks it.

.DESCRIPTION
    The same reports and queries as Layer8-Reports-<version>.zip, with nothing in them that names the product, its
    author or the lab, for a site where the reports should look like the site's own. The names come from
    tools\Unbranded\brand.psd1 (footer, description, report folder, accent colour, deploy messages).

    What it does:
      1. builds the reports with that brand file into a temp folder (Build-Layer8Reports.ps1 -Brand -OutDir), leaving
         out every report whose definition has a Needs key (it needs something beyond default inventory, like the
         boot and crash collector) and any named in -Leave. Every other Layer8 report is in the pack, so a new
         report lands in both without anyone remembering,
      2. copies the kept reports' queries with a short neutral header (the SSMS test line stays),
      3. copies the deploy, common, show-query and timing scripts without their comments and with neutral names,
      4. writes brand.psd1, version.txt and a README,
      5. checks the folder, zips it, unpacks the zip into an empty folder and checks again:
           - no forbidden word in any file or file name (product, author, GitHub, lab machines and accounts),
           - the pack holds exactly the Layer8 reports without a Needs key (names listed on a mismatch),
           - every kept report's SQL is the same as in the Layer8 build, dataset by dataset,
           - every script parses, every report is well-formed RDL with the role-based plumbing, every
             drill-through goes to a report in the pack, and the pack's own query reader gives the same SQL.
    -SelfTest also plants a forbidden word in a copy and makes sure the check fails.

    -Public builds the copy published on its own (the configmgr-reports repo and its releases): the same reports
    and scripts, plus LICENSE (MIT, under the author's GitHub handle) and one credit line at the end of README.
    The word check allows the handle and GitHub in exactly those two lines and nowhere else; the reports, queries
    and scripts stay clean either way. Without -Public the zip is fully anonymous.

    The unbranded .rdl files are never written into Reports\Rdl and never committed. Layer8's own release page
    never carries this zip; tools\New-Layer8ReportsZip.ps1 builds it (with -Public) beside the Layer8 one.
    Read-only on the repo apart from Build\. Windows PowerShell 5.1 or PowerShell 7.

.PARAMETER Brand
    The brand file. Default tools\Unbranded\brand.psd1.

.PARAMETER Leave
    More reports to leave out, on top of the ones with a Needs key. Default none.

.PARAMETER Version
    The pack's version (zip name, version.txt, README). Default: Layer8's version. Only for a pack-only fix
    between Layer8 releases, e.g. 1.6.1 while Layer8 is still 1.6.0; the next Layer8 release catches up.

.PARAMETER Public
    Add LICENSE and the credit line (see above).

.PARAMETER SelfTest
    Also prove the word check catches a planted word.

.EXAMPLE
    .\tools\New-ReportsPackUnbranded.ps1 -SelfTest
#>
[CmdletBinding()]
param(
    [string]$Brand,
    [string[]]$Leave = @(),
    [switch]$Public,
    [ValidatePattern('^\d+\.\d+\.\d+$')][string]$Version,
    [switch]$SelfTest
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2.0
function P { [System.IO.Path]::Combine([string[]]@($args | ForEach-Object { $_ })) }   # path from parts; works on Windows and in the container

$repo = Split-Path $PSScriptRoot -Parent
$src = P $repo 'Reports'
. (P $src 'Layer8Reports.Common.ps1')
if (-not $Brand) { $Brand = P $PSScriptRoot 'Unbranded' 'brand.psd1' }
$b = Get-Layer8Brand -Path $Brand
$version = if ($Version) { $Version } else { Get-Layer8Version -RepoRoot $repo }
$packFile = ($b.PackName -replace '[^A-Za-z0-9]+', '-').Trim('-') + "-$version"
$outDir = P $repo 'Build' 'Release' $version
$zip = P $outDir "$packFile.zip"
$tmp = [System.IO.Path]::GetTempPath()
$stage = P $tmp ('rpt-pack-' + [guid]::NewGuid().ToString('N'))
$pack = P $stage 'Reports'

# Words that must not be anywhere in the pack: product, author, where it's published, lab machines, accounts,
# domain and site. Case-insensitive, file contents and file names.
$forbidden = @('layer8', 'layer 8', 'jboogieman', 'boogieman', 'github', 'justin', 'brueggemann', 'cm01', 'dev01', 'dev02',
    'dc01', 'lab.internal', 'l8analyst', 'l8lint', 'cm_lab', 'configmgr_lab', 'svc-cmreports', 'administrator\source')

# -Public: the only lines that may name the GitHub handle and GitHub, exactly as written (file, line). Every other
# word (product, real name, lab) is still refused in them.
$credit = 'Free and open source (MIT, see LICENSE). Source, updates and issues: https://github.com/JBoogieman/configmgr-reports'
$copyright = "Copyright (c) $((Get-Date).Year) JBoogieman"
$allowedWords = @('jboogieman', 'boogieman', 'github')
$allowedLines = @{}
if ($Public) { $allowedLines['README.md'] = $credit; $allowedLines['LICENSE'] = $copyright }

$fails = 0
$lines = New-Object System.Collections.Generic.List[string]
function Result([bool]$Ok, [string]$Text) {
    $line = $(if ($Ok) { 'PASS' } else { 'FAIL' }) + " $Text"
    $lines.Add("- $line")
    Write-Host $line -ForegroundColor $(if ($Ok) { 'Green' } else { 'Red' })
    if (-not $Ok) { $script:fails++ }
}

function Remove-Comments([string]$Text) {
    # Drops every comment (help blocks included) using PowerShell's own tokenizer, so strings that look like
    # comments stay. A line left with only spaces goes; lines that were blank stay blank (one at most).
    $tokens = $null; $errs = $null
    $null = [System.Management.Automation.Language.Parser]::ParseInput($Text, [ref]$tokens, [ref]$errs)
    if ($errs) { throw "Doesn't parse: $($errs[0].Message)" }
    $sb = New-Object System.Text.StringBuilder $Text
    foreach ($t in @($tokens | Where-Object { $_.Kind -eq 'Comment' } | Sort-Object { $_.Extent.StartOffset } -Descending)) {
        $len = $t.Extent.EndOffset - $t.Extent.StartOffset
        $keep = "`n" * ([regex]::Matches($t.Extent.Text, "`n").Count)   # same line count, so lines can be matched up
        $null = $sb.Remove($t.Extent.StartOffset, $len).Insert($t.Extent.StartOffset, $keep)
    }
    $out = New-Object System.Collections.Generic.List[string]
    $orig = $Text -split "`r?`n"
    $new = $sb.ToString() -split "`r?`n"
    if ($orig.Count -ne $new.Count) { throw 'Lines got out of step while removing comments.' }
    for ($i = 0; $i -lt $new.Count; $i++) {
        $line = $new[$i].TrimEnd()
        if (-not $line) {
            if ($orig[$i].Trim()) { continue }                       # was only a comment
            if ($out.Count -and -not $out[$out.Count - 1]) { continue }   # one blank line at most
        }
        $out.Add($line)
    }
    ($out -join "`r`n").Trim() + "`r`n"
}

# What each script says at the top of the pack (its own help is a comment and goes).
$scripts = [ordered]@{
    'Deploy-Layer8Reports.ps1'     = @{ To = 'Deploy-Reports.ps1'; Help = @(
        'Installs (or with -Uninstall removes) the reports on the site''s reporting services point.',
        'Finds the site, the reporting point and the site''s data source from -SiteServer (the SMS Provider), shows the plan',
        'and asks y/n before any change. Writes only to the report server folder ConfigMgr_<site>/<folder>; never to the',
        'site database, built-in reports or permissions. Windows PowerShell 5.1, nothing to install.',
        'Parameters: -SiteServer, -ReportServerUri (only with several reporting points), -FolderName, -Uninstall, -WhatIf, -Yes.',
        'Example: .\Reports\Deploy-Reports.ps1 -SiteServer siteserver.contoso.com -WhatIf') }
    'Layer8Reports.Common.ps1'     = @{ To = 'Reports.Common.ps1'; Help = @(
        'Shared helpers for the other scripts (dot-sourced). Read-only: defines functions and reads brand.psd1.') }
    'Show-Layer8Query.ps1'         = @{ To = 'Show-Query.ps1'; Help = @(
        'Prints a report query ready for SSMS: its DECLARE test line, then the SQL with shared parts filled in.',
        'Example: .\Reports\Show-Query.ps1 .\Reports\Queries\WindowsReleases\Devices.sql -Copy') }
    'New-ScanPlan.ps1'             = @{ To = 'New-ScanPlan.ps1'; Help = @(
        'Turns a vulnerability scan''s CSV (Tenable) into a plan: what to fix, on which devices, and what the site already',
        'has for it. Reads the site through the SMS Provider with your own Windows sign-in and changes nothing on it.',
        'Writes a folder per run to Documents\Scan plans: a page, two CSVs and a device list per step. Windows PowerShell 5.1.',
        'Parameters: -Csv (a file, or the folder it lands in every week), -SiteServer, -OutDir, -HostColumn, -NoOpen,',
        '-InstallTask with -Day and -At (a weekly scheduled task, after y/n).',
        'Example: .\Reports\New-ScanPlan.ps1 -Csv C:\Scans\weekly.csv -SiteServer siteserver.contoso.com') }
    'Test\Invoke-Layer8Queries.ps1' = @{ To = 'Tools\Test-QueryTimings.ps1'; Help = @(
        'Times every report query against the site database with your Windows sign-in. Writes only query names, row',
        'counts and timings to Reports\Tools\Results; no device names or other data. Read-only (single SELECTs).',
        'Parameters: -SqlServer, -Database (CM_<site>), -CollID (default SMS00001), -Repeat (default 3).',
        'Example: .\Reports\Tools\Test-QueryTimings.ps1 -SqlServer sql01 -Database CM_ABC') }
}

function Convert-Script([string]$Text) {
    $t = Remove-Comments $Text
    $t = $t.Replace('Layer8Reports.Common.ps1', 'Reports.Common.ps1')
    $t = $t.Replace(" | Where-Object { `$_.Name -notlike 'l8lint-*' }", '')   # the linter's scratch reports; none in the pack
    $t -creplace 'Layer8', 'Rpt'
}

function Test-Words([string]$Root) {
    $hits = @()
    foreach ($f in Get-ChildItem -LiteralPath $Root -Recurse -File) {
        $rel = $f.FullName.Substring($Root.Length + 1)
        foreach ($w in $forbidden) { if ($rel.ToLowerInvariant().Contains($w)) { $hits += "$rel (file name): $w" } }
        $n = 0
        $ok = if ($allowedLines.ContainsKey($rel)) { $allowedLines[$rel] } else { $null }
        foreach ($line in [System.IO.File]::ReadAllLines($f.FullName)) {
            $n++
            $low = $line.ToLowerInvariant()
            foreach ($w in $forbidden) {
                if ($ok -and $line -ceq $ok -and $allowedWords -contains $w) { continue }
                if ($low.Contains($w)) { $hits += "$($rel):$($n): $w" }
            }
        }
    }
    , $hits
}

function Get-CommandTexts([string]$RdlPath) {
    $x = [xml][System.IO.File]::ReadAllText($RdlPath)
    $ns = New-Object System.Xml.XmlNamespaceManager $x.NameTable
    $ns.AddNamespace('r', $x.DocumentElement.NamespaceURI)
    , @($x.SelectNodes('//r:DataSet', $ns) | ForEach-Object { $_.Name + "`n" + ($_.SelectSingleNode('r:Query/r:CommandText', $ns).InnerText -replace "`r`n", "`n") })
}

function Test-Pack([string]$Root, [string]$Label) {
    # Root = the folder that holds README.md and Reports\.
    $r = P $Root 'Reports'
    $hits = Test-Words $Root
    Result (-not $hits) "$($Label): no product, author or lab names ($(@(Get-ChildItem -LiteralPath $Root -Recurse -File).Count) files)"
    $hits | Select-Object -First 20 | ForEach-Object { Write-Host "    $_" -ForegroundColor Red; $lines.Add("    - $_") }

    $rdls = @(Get-ChildItem -LiteralPath (P $r 'Rdl') -Filter '*.rdl')
    $names = @($rdls | ForEach-Object BaseName)
    $missing = @($kept | Where-Object { $names -notcontains $_ })
    $extra = @($names | Where-Object { $kept -notcontains $_ })
    $note = @(); if ($missing) { $note += "missing: $($missing -join ', ')" }; if ($extra) { $note += "extra: $($extra -join ', ')" }
    Result (-not $missing -and -not $extra) "$($Label): $($rdls.Count) reports, every Layer8 report except $($left.Count) left out ($($left -join ', '))$(if ($note) { '; ' + ($note -join '; ') })"
    if ($Public) {
        $lic = P $Root 'LICENSE'
        $okLic = (Test-Path -LiteralPath $lic) -and ([System.IO.File]::ReadAllText($lic) -match '(?m)^MIT License') -and @([System.IO.File]::ReadAllLines($lic)) -ccontains $copyright
        $okCredit = @([System.IO.File]::ReadAllLines((P $Root 'README.md'))) -ccontains $credit
        Result ($okLic -and $okCredit) "$($Label): public: LICENSE (MIT, $copyright) and the README credit line"
    } else {
        Result (-not (Test-Path -LiteralPath (P $Root 'LICENSE'))) "$($Label): anonymous: no LICENSE"
    }
    $bad = @()
    foreach ($f in $rdls) {
        $text = [System.IO.File]::ReadAllText($f.FullName)
        try { $x = [xml]$text } catch { $bad += "$($f.Name): not XML"; continue }
        $ns = New-Object System.Xml.XmlNamespaceManager $x.NameTable
        $ns.AddNamespace('r', $x.DocumentElement.NamespaceURI)
        $p = @($x.SelectNodes('//r:ReportParameter', $ns) | ForEach-Object Name)
        if ($p.Count -lt 2 -or $p[0] -ne 'UserTokenSIDs' -or $p[1] -ne 'UserSIDs') { $bad += "$($f.Name): role-based parameters not first" }
        if ($text -notmatch '<CodeModule>SrsResources, culture=neutral</CodeModule>') { $bad += "$($f.Name): no SrsResources" }
        if ($text -match "'disabled'") { $bad += "$($f.Name): 'disabled' in a report" }
        $sets = @($x.SelectNodes('//r:DataSet', $ns)).Count
        if (@($x.SelectNodes('//r:Query/r:Timeout', $ns)).Count -ne $sets) { $bad += "$($f.Name): a dataset without a timeout" }
        foreach ($d in @($x.SelectNodes('//r:Drillthrough/r:ReportName', $ns))) {
            # A link only some rows have is written =IIf(<condition>, "<report>", Nothing).
            $to = if ($d.InnerText -match '^=IIf\(.+, "([^"]+)", Nothing\)$') { $Matches[1] } else { $d.InnerText }
            if ($names -notcontains $to) { $bad += "$($f.Name): drills to '$to', not in the pack" }
        }
        if ($b.Name) {
            if ($text -notmatch [regex]::Escape("$($b.Name) $version")) { $bad += "$($f.Name): footer or description without '$($b.Name) $version'" }
        } else {
            if ($text -notmatch [regex]::Escape('=&quot;Run &quot; &amp;')) { $bad += "$($f.Name): footer isn't the plain 'Run ... Page x of y'" }
            if ($text.Contains($version)) { $bad += "$($f.Name): still shows the version $version" }
        }
        $titleColor = if ($b.ContainsKey('Theme') -and $b.Theme.ContainsKey('Title')) { $b.Theme.Title } else { $b.AccentColor }
        if ($text -notmatch [regex]::Escape("<Color>$titleColor</Color>")) { $bad += "$($f.Name): title not in $titleColor" }
    }
    Result (-not $bad) "$($Label): every report well-formed, role-based parameters first, SrsResources, timeouts, drill-throughs inside the pack, plain footer and description, title in the theme colour"
    $bad | ForEach-Object { Write-Host "    $_" -ForegroundColor Red; $lines.Add("    - $_") }

    $diff = @()
    foreach ($f in $rdls) {
        $mine = Get-CommandTexts $f.FullName
        $theirs = Get-CommandTexts $publicRdl[$f.BaseName]
        if (($mine -join "`n--`n") -cne ($theirs -join "`n--`n")) { $diff += $f.Name }
    }
    $count = 0; foreach ($f in $rdls) { $count += (Get-CommandTexts $f.FullName).Count }
    Result (-not $diff) "$($Label): every dataset's SQL is the same as in the Layer8 build ($count datasets)$(if ($diff) { ': ' + ($diff -join ', ') })"

    $perr = @()
    foreach ($s in Get-ChildItem -LiteralPath $r -Recurse -Filter '*.ps1') {
        $tk = $null; $er = $null
        $null = [System.Management.Automation.Language.Parser]::ParseFile($s.FullName, [ref]$tk, [ref]$er)
        if ($er) { $perr += "$($s.Name): $($er[0].Message)" }
    }
    Result (-not $perr) "$($Label): every script parses"
    $perr | ForEach-Object { Write-Host "    $_" -ForegroundColor Red; $lines.Add("    - $_") }

    $null = & (P $src 'Test' 'Test-ScanPlan.ps1') -Script (P $r 'New-ScanPlan.ps1') *>&1
    Result ($LASTEXITCODE -eq 0) "$($Label): the pack's scan plan script gives every answer Test-ScanPlan.ps1 expects"

    # The pack's own query reader (renamed, comments gone) must give the SQL the reports hold.
    # A script block with parameters, so no path is ever pasted into code; it runs in its own scope.
    $probe = { param($Common, $Query) . $Common; $ReportsBrand.FolderName; Read-RptQuery $Query }
    try {
        $out = @(& $probe (P $r 'Reports.Common.ps1') (P $r 'Queries' 'WindowsReleases' 'Devices.sql'))
        $folderOk = $out[0] -eq $b.FolderName
        $sqlOk = (($out[1] -replace "`r`n", "`n") -ceq ((Get-CommandTexts (P $r 'Rdl' 'Windows releases.rdl')) | Where-Object { $_ -like "Devices`n*" } | ForEach-Object { $_.Substring(8) }))
        Result ($folderOk -and $sqlOk) "$($Label): the pack's common script loads its brand.psd1 (folder '$($out[0])') and reads a query with a shared part exactly as the report holds it"
    } catch { Result $false "$($Label): the pack's common script didn't load: $($_.Exception.Message)" }
}

# --- Build ---------------------------------------------------------------------------------------------------
& (P $src 'Build-Layer8Reports.ps1') -Check *> $null
if ($LASTEXITCODE) { throw 'Reports\Rdl is out of date: run Reports\Build-Layer8Reports.ps1 and commit first, so both packs come from the same queries.' }

$defs = @{}
$needs = @{}
foreach ($d in Get-ChildItem -LiteralPath (P $src 'Definitions') -Filter '*.psd1') {
    $def = Import-PowerShellDataFile -LiteralPath $d.FullName
    $defs[$def.Name] = $d
    if ($def.ContainsKey('Needs') -and $def.Needs) { $needs[$def.Name] = $def.Needs }
}
foreach ($l in $Leave) { if (-not $defs.ContainsKey($l)) { throw "-Leave '$l': there's no such report." } }
$left = @(@($needs.Keys) + $Leave | Sort-Object -Unique)
$Leave = $left
$kept = @($defs.Keys | Where-Object { $left -notcontains $_ } | Sort-Object)
# Every Layer8 report that will be in the public zip must have a .rdl to compare against.
foreach ($k in $kept) { if (-not (Test-Path -LiteralPath (P $src 'Rdl' "$k.rdl"))) { throw "$k has a definition but no Reports\Rdl\$k.rdl." } }
$publicRdl = @{}
foreach ($k in $kept) { $publicRdl[$k] = P $src 'Rdl' "$k.rdl" }

try {
    $null = New-Item -ItemType Directory -Path (P $pack 'Rdl') -Force
    & (P $src 'Build-Layer8Reports.ps1') -Brand $Brand -OutDir (P $pack 'Rdl') -Leave $Leave *> $null

    # Queries: kept reports and the shared parts, header replaced, SQL untouched.
    $qSrc = P $src 'Queries'
    $keptFolders = @($kept | ForEach-Object { $defs[$_].BaseName }) + '_Shared'
    foreach ($f in Get-ChildItem -LiteralPath $qSrc -Recurse -Filter '*.sql') {
        $folder = Split-Path (Split-Path $f.FullName -Parent) -Leaf
        if ($keptFolders -notcontains $folder) { continue }
        $text = [System.IO.File]::ReadAllText($f.FullName) -replace "`r?`n", "`r`n"
        $m = [regex]::Match($text, '^\s*/\*[\s\S]*?\*/\s*')
        $declare = [regex]::Match($m.Value, '(?m)^SSMS:\s*(DECLARE .*?)\s*$').Groups[1].Value
        $declare = $declare -replace "N'DEV0\d'", "N'PC001'"
        $title = if ($folder -eq '_Shared') { "Shared part: $($f.BaseName -replace '\.cte$', '')" } else { "$(($defs.GetEnumerator() | Where-Object { $_.Value.BaseName -eq $folder }).Name) / $($f.BaseName)" }
        $head = "/*`r`n$title`r`n" + $(if ($declare) { "SSMS:       $declare`r`n" } else { '' }) + "*/`r`n"
        $to = P $pack 'Queries' $folder $f.Name
        $null = New-Item -ItemType Directory -Path (Split-Path $to -Parent) -Force
        [System.IO.File]::WriteAllText($to, $head + $text.Substring($m.Length), (New-Object System.Text.UTF8Encoding($false)))
    }

    # The inventory classes some reports need: plain MOF files to import in Client Settings, copied as is.
    $mofs = @{ 'Battery health' = @('Battery-Health.mof'); 'Monitors' = @('Monitors.mof')
               'Secure Boot certificates' = @('Secure-Boot-Certificates.mof', 'Secure-Boot-Certificates.configuration.mof') }
    foreach ($n in $kept) {
        if (-not $mofs.ContainsKey($n)) { continue }
        $null = New-Item -ItemType Directory -Path (P $pack 'Inventory') -Force
        foreach ($f in $mofs[$n]) { Copy-Item -LiteralPath (P $src 'Inventory' $f) -Destination (P $pack 'Inventory' $f) }
    }

    foreach ($s in $scripts.Keys) {
        $from = P $src ($s -split '\\')
        $to = P $pack ($scripts[$s].To -split '\\')
        $null = New-Item -ItemType Directory -Path (Split-Path $to -Parent) -Force
        $help = "<#`r`n" + (($scripts[$s].Help | ForEach-Object { "    $_" }) -join "`r`n") + "`r`n#>`r`n"
        # UTF-8 with a byte order mark, so Windows PowerShell 5.1 reads it right.
        [System.IO.File]::WriteAllText($to, $help + (Convert-Script ([System.IO.File]::ReadAllText($from))), (New-Object System.Text.UTF8Encoding($true)))
    }

    # What the scan plan script knows: its helper, its rules and CISA's list, copied as they are.
    $null = New-Item -ItemType Directory -Path (P $pack 'ScanPlan') -Force
    foreach ($f in Get-ChildItem -LiteralPath (P $src 'ScanPlan') -File) { Copy-Item -LiteralPath $f.FullName -Destination (P $pack 'ScanPlan' $f.Name) }

    $bl = @('@{') + @('Name', 'PackName', 'FooterNote', 'FolderName', 'FolderDescription', 'AccentColor', 'LogName', 'AppName' | ForEach-Object { "    $_ = '$(([string]$b[$_]).Replace("'", "''"))'" })
    if ($b.ContainsKey('Theme')) { $bl += '    Theme = @{'; foreach ($k in @($b.Theme.Keys | Sort-Object)) { $bl += "        $k = '$($b.Theme[$k])'" }; $bl += '    }' }
    $bl += '}'
    [System.IO.File]::WriteAllText((P $pack 'brand.psd1'), ($bl -join "`r`n") + "`r`n")
    [System.IO.File]::WriteAllText((P $pack 'version.txt'), $version)

    $list = @($kept | ForEach-Object { $d = Import-PowerShellDataFile -LiteralPath $defs[$_].FullName; "- **$_**: $($d.Description)$(if ($d.ContainsKey('Setup')) { " $($d.Setup)" })" }) -join "`r`n"
    $readme = [System.IO.File]::ReadAllText((P $PSScriptRoot 'Unbranded' 'README.md'))
    $readme = $readme.Replace('{PackName}', $b.PackName).Replace('{Version}', $version).Replace('{FolderName}', $b.FolderName).Replace('{LogName}', $b.LogName).Replace('{Count}', [string]$kept.Count).Replace('{Reports}', $list)
    if ($Public) {
        $readme = $readme.TrimEnd() + "`n`n$credit`n"
        $mit = [System.IO.File]::ReadAllText((P $PSScriptRoot 'Unbranded' 'LICENSE.txt')).Replace('{Copyright}', $copyright)
        [System.IO.File]::WriteAllText((P $stage 'LICENSE'), ($mit -replace "`r?`n", "`r`n"))
    }
    [System.IO.File]::WriteAllText((P $stage 'README.md'), ($readme -replace "`r?`n", "`r`n"))

    # --- Check, zip, check again --------------------------------------------------------------------------------
    $lines.Add("# Unbranded pack check, $packFile, $(Get-Date -Format 'yyyy-MM-dd HH:mm')"); $lines.Add('')
    $lines.Add("Brand: $Brand. $(if ($Public) { 'Public (LICENSE + credit line).' } else { 'Anonymous.' }) Left out: $(@($left | ForEach-Object { if ($needs.ContainsKey($_)) { "$_ (needs $($needs[$_]))" } else { "$_ (-Leave)" } }) -join ', ')."); $lines.Add('')
    Test-Pack $stage 'staged'

    if ($SelfTest) {
        $copy = P $tmp ('rpt-pack-self-' + [guid]::NewGuid().ToString('N'))
        Copy-Item -LiteralPath $stage -Destination $copy -Recurse
        Add-Content -LiteralPath (P $copy 'Reports' 'Queries' '_Shared' 'AdminID.sql') -Value '-- Layer8'
        $planted = Test-Words $copy   # one array back (the function returns it with a leading comma), so no @() around it
        $caught = $planted.Count -gt 0
        Remove-Item -LiteralPath $copy -Recurse -Force
        Result $caught 'self test: a planted product name is caught'
        if ($Public) {
            $copy = P $tmp ('rpt-pack-self-' + [guid]::NewGuid().ToString('N'))
            Copy-Item -LiteralPath $stage -Destination $copy -Recurse
            Add-Content -LiteralPath (P $copy 'README.md') -Value 'Questions: github.com/JBoogieman'
            Add-Content -LiteralPath (P $copy 'Reports' 'Deploy-Reports.ps1') -Value '# JBoogieman'
            $hits = Test-Words $copy
            Remove-Item -LiteralPath $copy -Recurse -Force
            Result ($hits.Count -eq 5) "self test: the handle outside the two allowed lines is caught ($($hits.Count) hits, 5 expected)"
        }
    }

    $null = New-Item -ItemType Directory -Path $outDir -Force
    if (Test-Path -LiteralPath $zip) { Remove-Item -LiteralPath $zip }
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [System.IO.Compression.ZipFile]::CreateFromDirectory($stage, $zip, [System.IO.Compression.CompressionLevel]::Optimal, $false)
}
finally { if (Test-Path -LiteralPath $stage) { Remove-Item -LiteralPath $stage -Recurse -Force } }

$check = P $tmp ('rpt-pack-check-' + [guid]::NewGuid().ToString('N'))
try {
    [System.IO.Compression.ZipFile]::ExtractToDirectory($zip, $check)
    Test-Pack $check 'unzipped'
    $zipNames = @([System.IO.Compression.ZipFile]::OpenRead($zip).Entries | ForEach-Object FullName)
    $badNames = @($zipNames | Where-Object { $n = $_.ToLowerInvariant(); $forbidden | Where-Object { $n.Contains($_) } })
    Result (-not $badNames) "zip entry names clean ($($zipNames.Count) entries)"
}
finally { if (Test-Path -LiteralPath $check) { Remove-Item -LiteralPath $check -Recurse -Force } }

$hash = (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash
Set-Content -LiteralPath "$zip.sha256" -Value "$hash  $(Split-Path $zip -Leaf)" -Encoding ASCII
$lines.Add(''); $lines.Add("$(Split-Path $zip -Leaf): $([math]::Round((Get-Item -LiteralPath $zip).Length / 1KB)) KB, SHA-256 $hash. $fails FAIL.")
Set-Content -LiteralPath (P $outDir "$packFile-check.md") -Value $lines -Encoding UTF8
Write-Host ''
Write-Host "$zip ($([math]::Round((Get-Item -LiteralPath $zip).Length / 1KB)) KB), SHA-256 $hash"
Write-Host "Report: $(P $outDir "$packFile-check.md")"
if ($fails) { Write-Host "$fails check(s) failed." -ForegroundColor Red }
exit $fails
