<#
.SYNOPSIS
    Prints a Layer8 report query ready to run in SSMS: its DECLARE test line, then the SQL with any shared part
    (a "--#include Name" line) filled in.

.DESCRIPTION
    Most queries in Queries\ can be pasted into SSMS as they are. The ones that share the model names or the Windows
    release list (--#include ModelNames, --#include ReleaseNames) need those parts filled in first; this does it.
    Read-only: it prints text and changes nothing.

.PARAMETER Path
    The query file, e.g. .\Queries\WindowsReleases\Devices.sql.

.PARAMETER Copy
    Also put the result on the clipboard.

.EXAMPLE
    .\Reports\Show-Layer8Query.ps1 .\Reports\Queries\WindowsReleases\Devices.sql -Copy
#>
param(
    [Parameter(Mandatory)][string]$Path,
    [switch]$Copy
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Layer8Reports.Common.ps1')
$full = (Resolve-Path -LiteralPath $Path).ProviderPath
$header = [regex]::Match([System.IO.File]::ReadAllText($full), '^\s*/\*[\s\S]*?\*/').Value
$declare = [regex]::Match($header, '(?m)^SSMS:\s*(DECLARE .*)$').Groups[1].Value
$text = $(if ($declare) { $declare + "`r`n" } else { '' }) + (Read-Layer8Query $full)
if ($Copy) { Set-Clipboard -Value $text }
$text
