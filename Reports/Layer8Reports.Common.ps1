# Shared helpers for the Layer8 reports scripts (Build, Deploy, Test). Dot-sourced; defines functions only.
# Read-only: nothing here changes a site, a report server or a database.

function Get-Layer8Version {
    # The version the reports are stamped with: AssemblyInformationalVersion from SharedAssemblyInfo.cs in the repo,
    # or Reports\version.txt in the reports download (tools\New-Layer8ReportsZip.ps1 writes it; there's no .cs there).
    param([string]$RepoRoot)
    $txt = Join-Path $RepoRoot 'Reports\version.txt'
    if (Test-Path -LiteralPath $txt) { return ([System.IO.File]::ReadAllText($txt)).Trim() }
    $path = Join-Path $RepoRoot 'SharedAssemblyInfo.cs'
    $m = [regex]::Match([System.IO.File]::ReadAllText($path), 'AssemblyInformationalVersion\("([^"]+)"\)')
    if (-not $m.Success) { throw "No AssemblyInformationalVersion in $path" }
    $m.Groups[1].Value
}

function Read-Layer8Query {
    # A query file's SQL without its leading /* header */ comment. The header holds the SSMS test line
    # (@UserSIDs = 'disabled'), which must never reach a report. A line "--#include Name" becomes the shared CTE in
    # Queries\_Shared\Name.cte.sql (minus its header), so one list of model names or Windows releases serves every
    # report that needs it.
    param([string]$Path)
    $text = [System.IO.File]::ReadAllText($Path) -replace "`r?`n", "`r`n"
    $text = $text -replace '^\s*/\*[\s\S]*?\*/\s*', ''
    $shared = Join-Path (Split-Path (Split-Path $Path -Parent) -Parent) '_Shared'
    if ((Split-Path (Split-Path $Path -Parent) -Leaf) -eq '_Shared') { $shared = Split-Path $Path -Parent }
    $text = [regex]::Replace($text, '(?m)^[ \t]*--#include[ \t]+(\w+)[ \t]*\r?$', {
        param($m)
        $inc = Join-Path $shared ($m.Groups[1].Value + '.cte.sql')
        if (-not (Test-Path -LiteralPath $inc)) { throw "$Path includes $($m.Groups[1].Value), but there's no $inc" }
        Read-Layer8Query $inc
    })
    $text.TrimEnd()
}

function Get-Layer8Site {
    # Site code and SMS Provider machine for -SiteServer, from root\SMS on that server.
    param([Parameter(Mandatory)][string]$SiteServer)
    $loc = @(Get-WmiObject -ComputerName $SiteServer -Namespace 'root\SMS' -Class SMS_ProviderLocation -ErrorAction Stop |
        Where-Object { $_.ProviderForLocalSite }) | Select-Object -First 1
    if (-not $loc) { throw "No SMS Provider for a local site on $SiteServer." }
    [pscustomobject]@{ SiteCode = $loc.SiteCode; Provider = $loc.Machine; Namespace = "root\SMS\site_$($loc.SiteCode)" }
}

function Get-Layer8ReportingPoint {
    # Every reporting services point of the site: server, ReportServerUri and root folder (ConfigMgr_<site>).
    # The values sit in Value2 of the role's Props (checked in the lab, Dec 11, 2026).
    param([Parameter(Mandatory)]$Site)
    $roles = @(Get-WmiObject -ComputerName $Site.Provider -Namespace $Site.Namespace -Class SMS_SCI_SysResUse `
        -Filter "RoleName = 'SMS SRS Reporting Point' AND SiteCode = '$($Site.SiteCode)'" -ErrorAction Stop)
    foreach ($r in $roles) {
        $props = @{}
        foreach ($p in $r.Props) { $props[$p.PropertyName] = if ($p.Value2) { $p.Value2 } else { $p.Value1 } }
        [pscustomobject]@{
            Server          = ($r.NetworkOSPath -replace '^\\\\', '')
            ReportServerUri = ([string]$props['ReportServerUri']).TrimEnd('/')
            RootFolder      = [string]$props['RootFolder']
            PortalUri       = ([string]$props['ReportManagerUri']).TrimEnd('/')
        }
    }
}

function New-Layer8SsrsProxy {
    # SOAP proxy for ReportService2010.asmx with the caller's own Windows credentials. Built into Windows
    # PowerShell 5.1, so nothing to install at someone else's site.
    param([Parameter(Mandatory)][string]$ReportServerUri)
    $proxy = New-WebServiceProxy -Uri "$ReportServerUri/ReportService2010.asmx?wsdl" -UseDefaultCredential -ErrorAction Stop
    $proxy.Url = "$ReportServerUri/ReportService2010.asmx"
    # Set the sign-in on the instance too: New-WebServiceProxy caches per URL within a PowerShell window, and in
    # the lab a deploy after the render test went out as the test's limited user (Dec 11, 2026).
    $proxy.UseDefaultCredentials = $true
    $proxy.Credentials = [System.Net.CredentialCache]::DefaultNetworkCredentials
    $proxy.Timeout = 300000
    $proxy
}

function Get-Layer8Brand {
    # The names the reports and the deploy show: report footer and description, the report folder, the deploy's
    # messages and log. From brand.psd1 beside this file, or from -Path (the unbranded pack's tools\Unbranded\brand.psd1).
    # Nothing else in the scripts names the product, so one small file decides how a build looks.
    param([string]$Path = (Join-Path $PSScriptRoot 'brand.psd1'))
    $b = Import-PowerShellDataFile -LiteralPath $Path
    foreach ($k in 'Name', 'PackName', 'FooterNote', 'FolderName', 'FolderDescription', 'AccentColor', 'LogName', 'AppName') {
        if (-not $b.ContainsKey($k)) { throw "$Path has no $k." }
    }
    if ($b.AccentColor -notmatch '^#[0-9A-Fa-f]{6}$') { throw "$Path`: AccentColor must look like #1F4E79." }
    if ($b.ContainsKey('Theme')) {
        foreach ($k in @($b.Theme.Keys)) { if ($b.Theme[$k] -notmatch '^#[0-9A-Fa-f]{6}$') { throw "$Path`: Theme.$k must look like #1F4E79." } }
    }
    if ($b.FolderName -match '[/\\?;@&=+$,:*"<>|]' -or -not $b.FolderName.Trim()) { throw "$Path`: FolderName '$($b.FolderName)' isn't a valid report folder name." }
    $b
}

function Get-Layer8ReportFolder {
    param([Parameter(Mandatory)][string]$RootFolder, [string]$FolderName = $ReportsBrand.FolderName)
    "/$RootFolder/$FolderName"
}

$Layer8DataSourceGuid = '{5C6358F2-4BB6-4a1b-A16E-8D96795D8602}'
$ReportsBrand = Get-Layer8Brand
