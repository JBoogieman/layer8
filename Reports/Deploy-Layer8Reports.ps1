<#
.SYNOPSIS
    Installs (or removes) the Layer8 reports on your site's reporting services point.

.DESCRIPTION
    Finds everything from the site itself, so there's nothing to edit:
      1. the site code, from the SMS Provider on -SiteServer,
      2. the reporting services point, its report server URL and its ConfigMgr_<site> folder,
      3. the site's shared data source in that folder.
    Then it shows the plan and asks y/n before it changes anything. It creates ConfigMgr_<site>/Layer8,
    uploads every report in Reports\Rdl (replacing older copies), points each at the site's data source and
    stamps its description with the Layer8 version. Safe to run again.

    What it never touches: the site database, the built-in reports, other reports in the Layer8 folder, any other folder, permissions (the Layer8
    folder inherits ConfigMgr's report roles from ConfigMgr_<site>).

    Runs in Windows PowerShell 5.1 with nothing to install. Uses your own Windows sign-in; you need rights to
    manage reports on the report server (ConfigMgr's Full Administrator has them).

.PARAMETER SiteServer
    The server with the SMS Provider (usually the site server). Asked for if left out.

.PARAMETER ReportServerUri
    Only if the site has several reporting points: which one, e.g. http://cm01/ReportServer.

.PARAMETER FolderName
    The folder under ConfigMgr_<site>. Default: FolderName in brand.psd1 (Layer8; the console's Reports menu looks there).

.PARAMETER Uninstall
    Removes the reports this package installs from ConfigMgr_<site>/Layer8, after y/n. Other reports in that
    folder stay; the folder goes only if it ends up empty.

.PARAMETER Yes
    Don't ask; for scripted runs. Without it the script always asks before a change.

.EXAMPLE
    .\Reports\Deploy-Layer8Reports.ps1 -SiteServer cm01.contoso.com -WhatIf
.EXAMPLE
    .\Reports\Deploy-Layer8Reports.ps1 -SiteServer cm01.contoso.com
.EXAMPLE
    .\Reports\Deploy-Layer8Reports.ps1 -SiteServer cm01.contoso.com -Uninstall
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [string]$SiteServer,
    [string]$ReportServerUri,
    [string]$FolderName,
    [switch]$Uninstall,
    [switch]$Yes
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2.0
$root = $PSScriptRoot
. (Join-Path $root 'Layer8Reports.Common.ps1')

$brand = $ReportsBrand
if (-not $FolderName) { $FolderName = $brand.FolderName }
if ($FolderName -match '[/\\?;@&=+$,:*"<>|]' -or -not $FolderName.Trim()) { throw "'$FolderName' isn't a valid report folder name." }
$log = Join-Path ([System.IO.Path]::GetTempPath()) $brand.LogName
function Say([string]$Text, [string]$Color = 'Gray') {
    Write-Host $Text -ForegroundColor $Color
    Add-Content -WhatIf:$false -LiteralPath $log -Value ("{0:yyyy-MM-dd HH:mm:ss}  {1}" -f (Get-Date), $Text)
}
function Confirm-Step([string]$Question) {
    if ($Yes) { return $true }
    (Read-Host "$Question y/n") -eq 'y'
}

if ($PSVersionTable.PSEdition -eq 'Core') { throw 'Run this in Windows PowerShell 5.1 (powershell.exe). PowerShell 7 has no New-WebServiceProxy.' }
if (-not $SiteServer) { $SiteServer = Read-Host 'Site server (the one with the SMS Provider)' }
if (-not $SiteServer) { throw 'No site server given.' }

Say "$($brand.PackName) deploy, $(Get-Date -Format g). Log: $log" 'Cyan'
$version = Get-Layer8Version -RepoRoot (Split-Path $root -Parent)

# 1. Site and reporting point
$site = Get-Layer8Site -SiteServer $SiteServer
Say "Site $($site.SiteCode), SMS Provider on $($site.Provider)."
$points = @(Get-Layer8ReportingPoint -Site $site)
if (-not $points) { throw "Site $($site.SiteCode) has no reporting services point. Add one first (Administration > Site Configuration > Servers and Site System Roles)." }
if ($ReportServerUri) {
    $point = $points | Where-Object { $_.ReportServerUri -eq $ReportServerUri.TrimEnd('/') } | Select-Object -First 1
    if (-not $point) { throw "No reporting point with $ReportServerUri. The site has: $(($points | ForEach-Object ReportServerUri) -join ', ')" }
} elseif ($points.Count -gt 1) {
    for ($i = 0; $i -lt $points.Count; $i++) { Say ("  {0}. {1} ({2})" -f ($i + 1), $points[$i].ReportServerUri, $points[$i].Server) }
    $pick = Read-Host 'Which reporting point? Number'
    $n = 0
    if (-not [int]::TryParse($pick, [ref]$n) -or $n -lt 1 -or $n -gt $points.Count) { throw "No reporting point number $pick. Nothing changed." }
    $point = $points[$n - 1]
} else { $point = $points[0] }
if (-not $point.ReportServerUri -or -not $point.RootFolder) { throw "The reporting point on $($point.Server) has no report server URL or folder in its settings." }
$folder = Get-Layer8ReportFolder -RootFolder $point.RootFolder -FolderName $FolderName
$dataSourcePath = "/$($point.RootFolder)/$Layer8DataSourceGuid"
Say "Reporting point $($point.Server): $($point.ReportServerUri), folder /$($point.RootFolder)."

# 2. Report server
$rs = New-Layer8SsrsProxy -ReportServerUri $point.ReportServerUri
$rsNs = $rs.GetType().Namespace
if ($rs.GetItemType("/$($point.RootFolder)") -ne 'Folder') { throw "/$($point.RootFolder) isn't on $($point.ReportServerUri). Is the reporting point healthy? Check srsrp.log on $($point.Server)." }
if ($rs.GetItemType($dataSourcePath) -ne 'DataSource') { throw "The site's data source $dataSourcePath isn't there. Check the reporting point (srsrp.log)." }
$folderType = $rs.GetItemType($folder)

if ($Uninstall) {
    if ($folderType -eq 'Unknown') { Say "$folder isn't there. Nothing to remove." 'Green'; return }
    # Only the reports this package ships (Reports\Rdl). Anything else in the folder was put there by someone
    # else and stays; the folder goes only if it ends up empty.
    $ours = @(Get-ChildItem -LiteralPath (Join-Path $root 'Rdl') -Filter '*.rdl' | ForEach-Object { $_.BaseName })
    $children = @($rs.ListChildren($folder, $false))
    $mine = @($children | Where-Object { $_.TypeName -eq 'Report' -and $ours -contains $_.Name })
    $theirs = @($children | Where-Object { -not ($_.TypeName -eq 'Report' -and $ours -contains $_.Name) })
    if (-not $mine) { Say "None of the $($brand.PackName) are in $folder. Nothing to remove." 'Green'; return }
    Say "Will delete $($mine.Count) report(s):" 'Yellow'
    $mine | ForEach-Object { Say "  $($_.Path)" }
    if ($theirs) { Say "Leaving $($theirs.Count) other item(s) in $folder alone: $(($theirs | ForEach-Object Name) -join ', ')" }
    else { Say "Then the empty folder $folder." }
    if (-not $PSCmdlet.ShouldProcess($folder, "Delete $($mine.Count) report(s)")) { return }
    if (-not (Confirm-Step 'Delete them?')) { Say 'Nothing changed.'; return }
    foreach ($m in $mine) { $rs.DeleteItem($m.Path); Say "Deleted $($m.Path)." 'Green' }
    if (-not $theirs) { $rs.DeleteItem($folder); Say "Deleted $folder." 'Green' }
    return
}

# 3. Plan
$files = @(Get-ChildItem -LiteralPath (Join-Path $root 'Rdl') -Filter '*.rdl' | Where-Object { $_.Name -notlike 'l8lint-*' } | Sort-Object Name)
if (-not $files) { throw 'No .rdl files in Reports\Rdl.' }
Say "Plan ($($brand.PackName) $version):" 'Yellow'
if ($folderType -eq 'Unknown') { Say "  create folder $folder" }
elseif ($folderType -ne 'Folder') { throw "$folder exists but is a $folderType, not a folder. Rename or remove it first." }
else { Say "  folder $folder is there" }
if ($folderType -eq 'Folder') {
    $ourNames = @($files | ForEach-Object { $_.BaseName })
    $others = @($rs.ListChildren($folder, $false) | Where-Object { $ourNames -notcontains $_.Name })
    if ($others) { Say "  left alone: $(($others | ForEach-Object Name) -join ', ')" }
}
foreach ($f in $files) {
    $path = "$folder/$($f.BaseName)"
    $state = if ($folderType -eq 'Folder' -and $rs.GetItemType($path) -eq 'Report') { 'replace' } else { 'add' }
    Say "  $state report $path, data source $dataSourcePath"
}
if (-not $PSCmdlet.ShouldProcess($folder, "Upload $($files.Count) report(s)")) { return }
if (-not (Confirm-Step 'Go ahead?')) { Say 'Nothing changed.'; return }

# 4. Do it
if ($folderType -eq 'Unknown') {
    $desc = New-Object "$rsNs.Property"; $desc.Name = 'Description'; $desc.Value = $brand.FolderDescription
    $null = $rs.CreateFolder($FolderName, "/$($point.RootFolder)", @($desc))
    Say "Created $folder." 'Green'
}
$failed = 0
foreach ($f in $files) {
    $name = $f.BaseName
    $path = "$folder/$name"
    try {
        $bytes = [System.IO.File]::ReadAllBytes($f.FullName)
        $desc = New-Object "$rsNs.Property"; $desc.Name = 'Description'
        $desc.Value = ([xml][System.IO.File]::ReadAllText($f.FullName)).Report.Description
        $warnings = $null
        $null = $rs.CreateCatalogItem('Report', $name, $folder, $true, $bytes, @($desc), [ref]$warnings)
        $sources = @($rs.GetItemDataSources($path))
        $fixed = foreach ($s in $sources) {
            $ref = New-Object "$rsNs.DataSourceReference"; $ref.Reference = $dataSourcePath
            $ds = New-Object "$rsNs.DataSource"; $ds.Name = $s.Name; $ds.Item = $ref
            $ds
        }
        if ($fixed) { $rs.SetItemDataSources($path, @($fixed)) }
        # Two warnings come with every upload and mean nothing here: the report's own data source isn't on the server
        # (it's repointed to the site's just below), and the one-pager's "no such device" box sits over its fields on purpose.
        $shown = @(@($warnings) | Where-Object { $_ -and $_.Code -notin 'rsDataSourceReferenceNotPublished', 'rsOverlappingReportItems' })
        $note = if ($shown) { " ($($shown.Count) server warning(s): $(($shown | ForEach-Object Message) -join '; '))" } else { '' }
        Say "Uploaded $path$note" 'Green'
    } catch {
        $failed++
        Say "FAILED $($path): $($_.Exception.Message)" 'Red'
    }
}
if ($failed) { Say "$failed of $($files.Count) report(s) failed; the others are uploaded. Fix the cause and run this again." 'Red'; exit 1 }
Say "Done. Open them in the console under Monitoring > Reporting > Reports > $FolderName, or at $($point.ReportServerUri)?$folder" 'Green'
