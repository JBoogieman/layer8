<#
.SYNOPSIS
    Rebuilds Reports\Queries\_Shared\WindowsUpdates.cte.sql, the list of Windows updates the Days to patch report uses.

.DESCRIPTION
    Reads Microsoft's release information pages for Windows 11 and Windows 10 and writes one row per release (build)
    and update: patch level (UBR), KB number, release date and kind (B = the month's security update, Hotpatch = the
    same month's update without a restart, D = the optional preview, OOB = out-of-band). Run it before each Layer8 release, look at what it says changed, then run
    Reports\Build-Layer8Reports.ps1.

    It stops and leaves the file alone when a page can't be read, when a table has changed shape, when a month's B
    update or hotpatch isn't on a second Tuesday or has a lower patch level than an older update, or when a row that was on the list is gone or different. -Force writes anyway.

    Needs internet. Windows PowerShell 5.1 or PowerShell 7. Changes only that one file.

.PARAMETER Since
    The oldest release date to keep. Default: the first day of the month 6 months before the newest update.

.PARAMETER Check
    Only says what would change.

.PARAMETER Force
    Writes the file even when a check fails.

.PARAMETER Html
    Saved copies of the pages to read instead of the web (for testing).

.EXAMPLE
    .\tools\Update-Layer8WindowsUpdates.ps1

.EXAMPLE
    .\tools\Update-Layer8WindowsUpdates.ps1 -Check
#>
[CmdletBinding()]
param([datetime]$Since, [switch]$Check, [switch]$Force, [string[]]$Html)

$ErrorActionPreference = 'Stop'
$pages = 'https://learn.microsoft.com/en-us/windows/release-health/windows11-release-information',
         'https://learn.microsoft.com/en-us/windows/release-health/release-information'
$file = Join-Path (Split-Path $PSScriptRoot -Parent) 'Reports\Queries\_Shared\WindowsUpdates.cte.sql'
$invariant = [Globalization.CultureInfo]::InvariantCulture

function Get-CellText([string]$Cell) {
    ([Net.WebUtility]::HtmlDecode(($Cell -replace '<[^>]+>', ' ')) -replace '[\s\u00A0]+', ' ').Trim()
}

# The tables with an availability date, a build and a KB article, whatever order their columns are in.
function Get-Update([string]$Page) {
    foreach ($table in [regex]::Matches($Page, '(?is)<table\b.*?</table>')) {
        $at = $null
        foreach ($row in [regex]::Matches($table.Value, '(?is)<tr\b.*?</tr>')) {
            $cells = @([regex]::Matches($row.Value, '(?is)<t[hd]\b[^>]*>(.*?)</t[hd]>') | ForEach-Object { Get-CellText $_.Groups[1].Value })
            if (-not $at) {
                $find = { param($like) for ($i = 0; $i -lt $cells.Count; $i++) { if ($cells[$i] -like $like) { return $i } }; -1 }
                $type = & $find 'Type'
                $at = @{ Kind = & $find 'Update type*'; Date = & $find 'Availability date*'; Build = & $find 'Build*'; KB = & $find 'KB article*' }
                if (@($at.Values | Where-Object { $_ -lt 0 }).Count) { break }
                continue
            }
            if ($cells.Count -le ($at.Values | Measure-Object -Maximum).Maximum) { continue }
            $kind = [regex]::Match($cells[$at.Kind], '^\d{4}[-.]\d{2} (B|D|OOB)\b')
            $build = [regex]::Match($cells[$at.Build], '^(\d{5})\.(\d+)$')
            $kb = [regex]::Match($cells[$at.KB], '^KB(\d+)')
            $date = [datetime]::MinValue
            $isDate = [datetime]::TryParseExact($cells[$at.Date], 'yyyy-MM-dd', $invariant, 'None', [ref]$date)
            # The hotpatch calendars have a Type column: Hotpatch, or Baseline for a normal update the other tables have.
            if ($type -ge 0 -and $cells[$type] -ne 'Hotpatch') { continue }
            # First releases, the C and E weeks' optional updates of old versions and rows with no KB aren't monthly updates.
            if ($kind.Success -and $build.Success -and $kb.Success -and $isDate) {
                [pscustomobject]@{ Build = [int]$build.Groups[1].Value; UBR = [int]$build.Groups[2].Value; KB = [int]$kb.Groups[1].Value; Released = $date; Kind = $(if ($type -ge 0) { 'Hotpatch' } else { $kind.Groups[1].Value }) }
            }
        }
    }
}

$problems = New-Object System.Collections.Generic.List[string]
$found = @(
    if ($Html) { foreach ($path in $Html) { Get-Update ([IO.File]::ReadAllText((Resolve-Path $path).Path)) } }
    else {
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
        foreach ($url in $pages) {
            $rows = @(Get-Update (Invoke-WebRequest -Uri $url -UseBasicParsing).Content)
            "$($rows.Count) updates on $url" | Write-Host
            if (-not $rows.Count) { throw "No update table found on $url. Microsoft may have changed the page." }
            $rows
        }
    }
)
if (-not $found.Count) { throw 'No updates found.' }

$newest = ($found | Measure-Object -Property Released -Maximum).Maximum
if (-not $PSBoundParameters.ContainsKey('Since')) { $Since = (Get-Date -Year $newest.Year -Month $newest.Month -Day 1).Date.AddMonths(-6) }
$list = @($found | Where-Object { $_.Released -ge $Since } | Sort-Object Build, UBR, KB -Unique |
    Sort-Object @{ Expression = 'Released'; Descending = $true }, @{ Expression = 'Build'; Descending = $true }, @{ Expression = 'UBR'; Descending = $true })

foreach ($u in $list | Where-Object { $_.Kind -in 'B', 'Hotpatch' }) {
    if ($u.Released.DayOfWeek -ne 'Tuesday' -or $u.Released.Day -lt 8 -or $u.Released.Day -gt 14) {
        $problems.Add("KB$($u.KB) is a $($u.Kind) update from $($u.Released.ToString('yyyy-MM-dd', $invariant)), which isn't a second Tuesday")
    }
    # The report reads a month as patched from its lowest patch level up.
    foreach ($o in $list | Where-Object { $_.Build -eq $u.Build -and $_.Released -lt $u.Released -and $_.UBR -ge $u.UBR }) {
        $problems.Add("$($u.Build).$($u.UBR) ($($u.Kind)) is newer than $($o.Build).$($o.UBR), but has a lower patch level")
    }
}
foreach ($g in $list | Group-Object { "$($_.Build).$($_.UBR)" } | Where-Object { $_.Count -gt 1 }) { $problems.Add("$($g.Name) has more than one KB") }

$line = { param($u) "($($u.Build), $($u.UBR), $($u.KB), '$($u.Released.ToString('yyyy-MM-dd', $invariant))', N'$($u.Kind)')" }
$new = @($list | ForEach-Object { & $line $_ })
$text = [IO.File]::ReadAllText($file)
$old = @([regex]::Matches($text, "\(\d{5}, \d+, \d+, '(\d{4}-\d{2}-\d{2})', N'\w+'\)") | ForEach-Object { $_.Value })
$sinceText = $Since.ToString('yyyy-MM-dd', $invariant)
$gone = @($old | Where-Object { $_ -notin $new -and [regex]::Match($_, '\d{4}-\d{2}-\d{2}').Value -ge $sinceText })
foreach ($g in $gone) { $problems.Add("was on the list, and isn't on Microsoft's pages like that: $g") }
$added = @($new | Where-Object { $_ -notin $old })

"$($new.Count) updates from $sinceText to $($newest.ToString('yyyy-MM-dd', $invariant)), $($added.Count) new, $(@($old | Where-Object { $_ -notin $new }).Count) dropped"
$added | ForEach-Object { "  new: $_" }
$problems | ForEach-Object { Write-Warning $_ }
if ($Check) { return }
if ($problems.Count -and -not $Force) { throw "Nothing written: $($problems.Count) problem(s) above. Look at them, then use -Force if they're fine." }
if ($old.Count -eq $new.Count -and -not $added.Count) { 'Already up to date.'; return }

$eol = if ($text.Contains("`r`n")) { "`r`n" } else { "`n" }
$body = ($new | ForEach-Object { "        $_" }) -join ",$eol"
$start = $text.IndexOf('(VALUES') + '(VALUES'.Length
$end = $text.IndexOf(') AS wu (', $start)
if ($start -lt '(VALUES'.Length -or $end -lt 0) { throw "Can't find the list in $file" }
$out = $text.Substring(0, $start) + $eol + $body + $eol + '    ' + $text.Substring($end)
$bytes = [IO.File]::ReadAllBytes($file)
$bom = $bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB
[IO.File]::WriteAllText($file, $out, (New-Object Text.UTF8Encoding $bom))
"Written: $file"
'Now run Reports\Build-Layer8Reports.ps1.'
