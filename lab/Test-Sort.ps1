<#
    Sorts tables on the report server the way a click on a header does, and checks the result. Read-only.
    For each case it opens the report, finds the header's sort link, sorts up and down inside the same session, and
    reads the rows back as XML: the same rows, in the right order, both ways. Writes sort-tests.md in -OutDir; last line DONE.
    Usage: powershell -ExecutionPolicy Bypass -File Test-Sort.ps1 -SiteServer cm01.lab.internal -Repo C:\...\repo -OutDir C:\...
#>
param([Parameter(Mandatory)][string]$SiteServer, [Parameter(Mandatory)][string]$Repo, [Parameter(Mandatory)][string]$OutDir, [string]$FolderName)
$ErrorActionPreference = 'Stop'

function Find-SortId([string]$Html, [string]$Header) {
    # The sort link nearest to the header's text. Ids look like 217iT1.
    $ids = [regex]::Matches($Html, "Sort\('([^']+)', ?'(?:A|De)scending'\)")
    $best = $null; $near = 2000
    foreach ($h in [regex]::Matches($Html, '>' + [regex]::Escape([System.Net.WebUtility]::HtmlEncode($Header)) + '<')) {
        foreach ($i in $ids) { $d = [math]::Abs($i.Index - $h.Index); if ($d -lt $near) { $near = $d; $best = $i.Groups[1].Value } }
    }
    $best
}
function Get-SortParts([string]$Html) {
    # The page's own script: where a sort goes, and the two names around it.
    $r = @{}
    foreach ($n in 'sortUrlBase', 'sortDirection', 'clearSort') { $r[$n] = if ($Html -match "$n\s*=\s*`"([^`"]*)`"") { [System.Net.WebUtility]::HtmlDecode($Matches[1]) -replace '\\u0026', '&' } else { '' } }
    $r
}
function Get-Rows([xml]$Xml, [string]$Row, [string]$Column) {
    , @($Xml.SelectNodes("//*[local-name() = '$Row']") | ForEach-Object { $_.GetAttribute($Column) })
}
function Test-Order([object[]]$Values, [string]$Kind, [bool]$Up) {
    # Blank cells sort together at one end; the rest has to be in order.
    $v = @($Values | Where-Object { $_ -ne '' } | ForEach-Object { if ($Kind -eq 'number') { [double]($_ -replace ',') } elseif ($Kind -eq 'date') { [datetime]$_ } else { [string]$_ } })
    for ($i = 1; $i -lt $v.Count; $i++) {
        $c = if ($Kind -eq 'text') { [string]::Compare($v[$i - 1], $v[$i], $true, [cultureinfo]'en-US') } else { $v[$i - 1].CompareTo($v[$i]) }
        if (($Up -and $c -gt 0) -or (-not $Up -and $c -lt 0)) { return $false }
    }
    $true
}
if ($MyInvocation.InvocationName -eq '.') { return }

. (Join-Path $Repo 'Reports\Layer8Reports.Common.ps1')
$site = Get-Layer8Site -SiteServer $SiteServer
$point = @(Get-Layer8ReportingPoint -Site $site)[0]
$folder = if ($FolderName) { Get-Layer8ReportFolder -RootFolder $point.RootFolder -FolderName $FolderName } else { Get-Layer8ReportFolder -RootFolder $point.RootFolder }
$null = New-Item -ItemType Directory -Path $OutDir -Force
$out = Join-Path $OutDir $(if ($FolderName) { 'sort-tests-custom.md' } else { 'sort-tests.md' })

# R report, Q what a click passes, H header, Row and Column in the XML, Kind.
$cases = @(
    @{ R = 'Windows releases'; Q = 'CollID=SMS00001&Show=All&View=List'; H = 'Model'; Row = 'List_Details'; Column = 'List_Model'; Kind = 'text' }
    @{ R = 'Disk space'; Q = 'CollID=SMS00001&Show=All&View=List'; H = 'Free GB'; Row = 'Devices_Details'; Column = 'Devices_FreeGB'; Kind = 'number' }
    @{ R = 'Restarts and uptime'; Q = 'CollID=SMS00001&Show=All&View=List'; H = 'Days up'; Row = 'List_Details'; Column = 'List_DaysUp'; Kind = 'number' }
    @{ R = 'Where devices are'; Q = 'CollID=SMS00001&Show=All&View=List'; H = 'Last active'; Row = 'List_Details'; Column = 'List_LastActive'; Kind = 'date' }
    @{ R = 'Fleet by model'; Q = 'CollID=SMS00001&Show=All&View=List'; H = 'Device'; Row = 'List_Details'; Column = 'List_Device'; Kind = 'text' }
    @{ R = 'Virtual machines'; Q = 'CollID=SMS00001&Show=All&View=List'; H = 'Machine'; Row = 'List_Details'; Column = 'List_Device'; Kind = 'text' }
    @{ R = 'Console cleanup'; Q = 'Show=Collections&View=List'; H = 'Item'; Row = 'List_Details'; Column = 'List_Name'; Kind = 'text' }
    @{ R = 'Console cleanup'; Q = ''; H = 'Items'; Row = 'ByKind_G0'; Column = 'ByKind_g0_Count'; Kind = 'number' }
    @{ R = 'Where devices are'; Q = 'CollID=SMS00001'; H = 'Devices'; Row = 'ByPlace_G0'; Column = 'ByPlace_g0_Count'; Kind = 'number' }
    @{ R = 'Fleet by model'; Q = 'CollID=SMS00001'; H = 'Devices'; Row = 'Devices_G0'; Column = 'Devices_g0_Count'; Kind = 'number' }
    @{ R = 'Who changed what'; Q = ''; H = 'Person'; Row = 'ByPerson_G0'; Column = 'ByPerson_g0_Person'; Kind = 'text' }
)
$lines = @("# Sort tests, $(Get-Date -Format 'yyyy-MM-dd HH:mm'), $folder", '', '| Result | Table | Detail |', '|---|---|---|'); $pass = 0; $fail = 0
foreach ($c in $cases) {
    $what = "$($c.R), $(if ($c.Q -match 'View=List') { 'the list a click opens' } else { 'the full report' }), by $($c.H)"
    try {
        $path = ("$folder/$($c.R)".Split('/') | ForEach-Object { [uri]::EscapeDataString($_) }) -join '/'
        $page = Invoke-WebRequest -Uri "$($point.ReportServerUri)?$path&rs:Command=Render&rs:Format=HTML5&rc:Toolbar=false$(if ($c.Q) { "&$($c.Q)" })" -UseDefaultCredentials -UseBasicParsing -TimeoutSec 600 -SessionVariable web
        $html = $page.Content
        $id = Find-SortId $html $c.H
        if (-not $id) { throw "no sort link at the header $($c.H)" }
        $p = Get-SortParts $html
        if (-not $p.sortUrlBase) { throw 'the page has no sort address' }
        # Without the toolbar the session is in a cookie, not in the address.
        $session = @($web.Cookies.GetCookies([uri]$point.ReportServerUri) | Where-Object { $_.Name -like 'RSExecutionSession*' } | ForEach-Object { [System.Net.WebUtility]::UrlDecode($_.Value) -replace '^.*=' })[0]
        if ($p.sortUrlBase -match 'rs(?:%3A|:)SessionID=([^&]+)') { $session = $Matches[1] }
        if (-not $session) { throw 'no session, in the address or in a cookie' }
        $xmlUrl = "$($point.ReportServerUri)?$path&rs:SessionID=$session&rs:Command=Render&rs:Format=XML"
        $read = { ([xml][System.Text.Encoding]::UTF8.GetString((Invoke-WebRequest -Uri $xmlUrl -UseDefaultCredentials -UseBasicParsing -WebSession $web -TimeoutSec 600).RawContentStream.ToArray()).TrimStart([char]0xFEFF)) }
        $before = Get-Rows (& $read) $c.Row $c.Column
        $notes = @("$($before.Count) rows")
        foreach ($dir in 'Ascending', 'Descending') {
            $clock = [System.Diagnostics.Stopwatch]::StartNew()
            $null = Invoke-WebRequest -Uri ($p.sortUrlBase + $id + $p.sortDirection + $dir + $p.clearSort + 'True') -UseDefaultCredentials -UseBasicParsing -WebSession $web -TimeoutSec 600
            $ms = $clock.ElapsedMilliseconds
            $after = Get-Rows (& $read) $c.Row $c.Column
            if ((($before | Sort-Object) -join '|') -ne (($after | Sort-Object) -join '|')) { throw "$dir changed the rows: $($before.Count) before, $($after.Count) after" }
            if (-not (Test-Order $after $c.Kind ($dir -eq 'Ascending'))) { throw "$dir isn't in order: $(($after | Select-Object -First 8) -join ', ')" }
            $notes += "$dir in $ms ms, first: $(@($after)[0])"
        }
        if ($before.Count -lt 2) { $notes += 'fewer than 2 rows, so the order proves nothing' }
        $pass++; $lines += "| PASS | $what | $($notes -join '; ') |"; Write-Host "PASS $what"
    } catch { $fail++; $lines += "| FAIL | $what | $($_.Exception.Message -replace '[\r\n|]+', ' ') |"; Write-Host "FAIL ${what}: $($_.Exception.Message)" -ForegroundColor Red }
}
$lines += @('', "$pass PASS, $fail FAIL", 'DONE')
Set-Content -LiteralPath $out -Encoding UTF8 -Value $lines
Write-Host "$pass PASS, $fail FAIL. $out"
exit $fail
