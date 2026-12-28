<#
.SYNOPSIS
    Layer8's regression checks that don't need the console. docs\REGRESSION.md is the checklist around it: install
    the test build, run this, do the console steps, then run it again with -Since.

.DESCRIPTION
    Read only: nothing changes on any device, on the site or in Active Directory. It writes its report to
    Build\Regression and works in a temporary folder, deleted at the end. Loading Layer8's DLLs for the Library
    checks writes a few lines to Layer8.log, as the console does when it loads them.

    The sections, in the order they run:

      Build      The DLLs carry SharedAssemblyInfo.cs's version and are newer than their code; the cab and the MSI
                 are from that build; the cab's manifest matches its files; the cab and its DLLs are signed by one
                 certificate; every XML file in the cab parses.
      Menus      The device and collection menus in the cab, entry for entry against the layout this script expects
                 ($expectedMenus): each console node's copy, each entry naming its own node, and the groups both
                 menus have offering the same items in the same order. The deployment menu on each node it's on
                 ($expectedDeploymentMenus), with that node's kinds and items.
      Security  The security analyzers' findings from this build (Build\Analysis\Release\*.sarif, set up in
                 Directory.Build.*): each project's SARIF is from its current DLL and lists the security rules, every
                 open finding is a FAIL, and every suppression is listed with its justification. Then tools\*.ps1
                 through PSScriptAnalyzer's security rules (tools\PSScriptAnalyzerSettings.psd1) and every
                 InjectionHunter rule, at pinned versions. Nothing is run: both only read the scripts.
      Installed  The console's newest copy of Layer8 is this build's cab, file for file; Layer8.msi's files aren't
                 there as well; the console last loaded this version.
      Customize  The one-file release copy of Customize-Layer8Cab.ps1, alone in a folder with a space in its name,
                 leaves LAPS, BitLockerKeys and RestartComputer out of a copy of the cab: none of their menu items
                 left, every other item kept, no stray separators, the manifest's hashes right.
      Library    In 32-bit PowerShell, as the console runs: Error Lookup's parsing and its text from the console's
                 catalog, the signature check on HP and Lenovo downloads, the Lenovo catalog's signature check on
                 a good copy and on changed ones, and the checks behind deletes and writes whose paths come from a
                 device or a catalog (Client Cache, Driver Grabber, driver packs, legacy packages), the driver
                 importers' folder hash, Export's formula guard, how a copied LAPS or BitLocker password goes
                 onto the clipboard, WQL escaping, the computer-name check, picking a computer object, XML read
                 without DTDs, the hash and lock on driver packs, a file that isn't a cab refused by the cab
                 extract, Dell's .exe packs and the switches they and HP's SoftPaqs unpack
                 with, Dell's and HP's catalog signatures on
                 the copies their wizards keep (and that every Dell pack has a hash, and how many of each format),
                 the list copy and an empty error, and
                 the AD Cleanup Report's attribute list and every one of its tiles and matching rules on made-up
                 computer objects and site records; and its fixes on made-up ones: which tile offers which, the
                 objects no fix touches, the second read's rules, the questions and the typed count, AD's refusals
                 in words, and protection from accidental deletion. Recent Sign-ins' rules on made-up events: a
                 4624's fields at both versions, which logons are people, the unlock and split-token pairs counted
                 once, a sign-in with no session, each person's figures, and its columns and tab. Why Isn't It
                 Patched?'s verdicts on made-up devices: every one, their order, one KB under two IDs, the device's
                 clock, a scan's error code, and the site's answer for an offline device.
      Settings   Layer8 Settings at their defaults (HKCU\SOFTWARE\Layer8).
      Devices    That the SMS Provider reads names escaped the way Layer8 escapes them. Every member of the
                 collection, read from the same places the Health Dashboard reads: what each column should show,
                 each device's issues and the tile counts.
      Tools      In 32-bit PowerShell, as the console runs them: Online Status, Quick Status, Client Info, Check
                 Pending Restart, BitLocker Status, Defender Status, List Missing Updates, Why Isn't It Patched? and
                 Recent Sign-ins on every member of the collection, through the code the Client Tools menu and its
                 progress window use. Why Isn't It Patched?'s verdict is checked where the device's own state settles
                 it, and its offline path like Recent Sign-ins'.
                 Each answer is checked against the Devices section's reading of that device, and the registry view
                 Check Pending Restart reads against Windows' own. Recent Sign-ins, and System Information's
                 Sign-ins tab, are checked against this script's own read of each device's logs and ProfileList
                 (Get-WinEvent, or WMI where the event log service doesn't answer), and its offline path (a name
                 not in DNS with a client's site record) against the site's record.
      ADCleanup  In 32-bit PowerShell, as the console runs: the AD Cleanup Report's reads of AD and the site and the
                 tile each computer object and device record gets, at Layer8 Settings' days and at 1 day, each
                 checked against this script's own reading of AD and the site and its own copy of the rules. Then
                 its fixes' reads, all read-only: the domain controller, the site's servers, the Recycle Bin, the
                 OUs a move can use, and each computer object read again as a fix reads it.
      Deployments
                 Deployment Status and Why Isn't It Installed? (1.5): the SMS Provider classes and columns they read,
                 on the site's own class definitions; in 32-bit PowerShell, Why Isn't It Installed?'s verdicts on
                 made-up devices and site records, Deployment Status's rows for the site's deployments (up to 25)
                 against the console's own counts, and Why Isn't It Installed? on each device of the device-targeted
                 application deployments, and on a name not in DNS lent a device's site record. Then that neither
                 window's code calls a method that writes.
      DashboardNext
                 Free up space and the Disk health and Battery worn tiles (1.5): that a profile delete is reachable only
                 through the question, then in 32-bit PowerShell the never-list on made-up profiles, the sign-out time,
                 the disk and battery rules, and each online device's plan as Free up space reads it (read only),
                 checked against the rules and against ProfileList read here; the lab's L8Old1, L8Old2 and L8New.
      InstallMany
                 Install Application on many devices (1.5), in 32-bit PowerShell: its read of the site's application
                 and task sequence deployments and which reach -InstallDevice, each Available task sequence's wipe
                 check, and on -InstallDevice the app and task sequence lookups a run starts with, each against this
                 script's own read. Nothing is installed or run. The wipe check on made-up task sequence XML, the
                 typed count and name, the devices a wiping one leaves out, and (from the code) that ExecuteProgram
                 is only reached after the questions.
      Log       With -Since: the errors, warnings and slow steps Layer8 logged since then (Recent Sign-ins'
                 two on a device whose event log service doesn't answer are listed as known), each fix run from a
                 Health Dashboard tile (the right action for its tile, a restart on 50 devices at most and never on
                 a server or this computer), each AD Cleanup fix (the right fix for its tile, a delete on 50 at
                 most, and each changed object looked up in AD now, read-only, to show what the log says), and the
                 last Health Dashboard run on the collection compared with the Devices section.
      Changes    The files changed since the last commit that changed docs\STATUS.md (the last recorded run), and
                 the sections of docs\REGRESSION.md whose Files lines name them.

    Each check prints PASS, FAIL, WARN, SKIP or INFO. The exit code is the number of FAILs.

    The Devices section reads the same WMI classes and registry values as the dashboard, but in 64-bit PowerShell,
    so it reads the registry as Windows itself does. It's a second copy of the same reads: it catches the dashboard
    drifting from what the device says, not a mistake made the same way in both. Started from 32-bit PowerShell,
    the script runs itself again in 64-bit for that reason; the Library and Tools sections start their own 32-bit
    PowerShell either way.

.PARAMETER Since
    For the second run, after the console steps: adds the Log section from this time on, and skips Build, Menus,
    Security, Customize, Library, Tools, ADCleanup, Deployments, DashboardNext and InstallMany (unless -Skip says otherwise). The first
    run prints the command to use.

.PARAMETER Collection
    The collection the Devices and Log sections look at. Default: All Systems.

.PARAMETER SiteServer
    The SMS Provider to read the collection from. Default: the server the console last connected to.

.PARAMETER SiteCode
    The site code. Default: the site the console last connected to.

.PARAMETER LenovoCatalog
    A copy of Lenovo's catalogv2.xml. Default: the copy the Lenovo Driver Pack wizard keeps in the temp folder.
    Without one, the catalog checks are skipped.

.PARAMETER Skip
    Sections to leave out: Build, Menus, Security, Installed, Customize, Library, Settings, Devices, Tools, ADCleanup,
    Deployments, DashboardNext, InstallMany, Log, Changes.

.PARAMETER InstallDevice
    The device the InstallMany section looks up apps and task sequences on. Default: DEV02.

.EXAMPLE
    .\tools\Test-Layer8Regression.ps1

.EXAMPLE
    .\tools\Test-Layer8Regression.ps1 -Since '2026-11-20 19:25:00'

.EXAMPLE
    .\tools\Test-Layer8Regression.ps1 -Skip Customize, Library
#>
[CmdletBinding()]
param(
    [datetime]$Since,
    [string]$Collection = 'All Systems',
    [string]$SiteServer,
    [string]$SiteCode,
    [string]$LenovoCatalog = (Join-Path ([IO.Path]::GetTempPath()) 'LenovoCatalogV2.xml'),
    [ValidateSet('Build', 'Menus', 'Security', 'Installed', 'Customize', 'Library', 'Settings', 'Devices', 'Tools', 'ADCleanup', 'Deployments', 'DashboardNext', 'InstallMany', 'Log', 'Changes')]
    [string[]]$Skip,
    [string]$InstallDevice = 'DEV02'
)

# The Devices section has to read the registry as Windows does: from 32-bit PowerShell, WMI's registry provider
# answers with the 32-bit view (WOW6432Node), the blind spot the Tools section looks for in Layer8. So run again in
# 64-bit, with the same parameters. The 32-bit parts start their own 32-bit PowerShell.
if ([IntPtr]::Size -eq 4 -and [Environment]::Is64BitOperatingSystem) {
    # PowerShell's own escaping, which also doubles the curly quotes (U+2018 to U+201B): PowerShell reads those as
    # single quotes too, so doubling only ' let a collection name with a right single quote run as a second command.
    $quote = { param($text) "'" + [Management.Automation.Language.CodeGeneration]::EscapeSingleQuotedStringContent([string]$text) + "'" }
    $command = '& ' + (& $quote $PSCommandPath)
    foreach ($name in $PSBoundParameters.Keys) {
        $value = $PSBoundParameters[$name]
        if ($value -is [datetime]) { $value = $value.ToString('yyyy-MM-dd HH:mm:ss') }
        $command += " -$name " + ((@($value) | ForEach-Object { & $quote $_ }) -join ', ')
    }
    Write-Host 'Started in 32-bit PowerShell: running in 64-bit PowerShell instead.' -ForegroundColor DarkGray
    & (Join-Path $env:SystemRoot 'Sysnative\WindowsPowerShell\v1.0\powershell.exe') -NoProfile -Command ($command + '; exit $LASTEXITCODE')
    exit $LASTEXITCODE
}

$ErrorActionPreference = 'Stop'
$started = Get-Date
$repo = Split-Path $PSScriptRoot -Parent
. (Join-Path $PSScriptRoot 'Layer8Features.ps1')
Import-Module CimCmdlets
Add-Type -AssemblyName System.Management

$sinceGiven = $PSBoundParameters.ContainsKey('Since')
# The second run comes after the console steps, which don't change the build or the devices' answers, so by default
# it doesn't repeat those checks.
if ($sinceGiven -and -not $PSBoundParameters.ContainsKey('Skip')) { $Skip = 'Build', 'Menus', 'Security', 'Customize', 'Library', 'Tools', 'ADCleanup', 'Deployments', 'DashboardNext', 'InstallMany' }

# Layer8's permanent console extension ID, the same in every Layer8 cab (Build-Layer8Extension.ps1).
$extensionId = '3b900076-0ea8-46a7-b3b3-57bc7336c50f'
$dlls = 'Layer8.dll', 'Layer8.Device.dll', 'Layer8.DriverManager.dll', 'Layer8.IniFileParser.dll'
# The code each DLL is built from, for "built after the last change". Directory.Build.* goes into every one of them,
# and SharedAssemblyInfo.cs into Layer8's own three.
$dllSources = @{
    'Layer8.dll'               = 'Layer8', 'SharedAssemblyInfo.cs', 'Directory.Build.props', 'Directory.Build.targets'
    'Layer8.Device.dll'        = 'Layer8.Device', 'SharedAssemblyInfo.cs', 'Directory.Build.props', 'Directory.Build.targets'
    'Layer8.DriverManager.dll' = 'Layer8.DriverManager', 'SharedAssemblyInfo.cs', 'Directory.Build.props', 'Directory.Build.targets'
    'Layer8.IniFileParser.dll' = 'IniFileParser', 'Directory.Build.props', 'Directory.Build.targets'
}
# The ini parser is a copy of a library with its own version (2.2.3, in its AssemblyInfo.cs), not SharedAssemblyInfo.cs's,
# and msbuild doesn't rebuild it when only Layer8's version changes.
$ownVersion = 'Layer8.IniFileParser.dll'

$buildDir = Join-Path $repo 'Build\Release'
$sharedInfo = Get-Content -LiteralPath (Join-Path $repo 'SharedAssemblyInfo.cs') -Raw
$version = [version][regex]::Match($sharedInfo, 'AssemblyFileVersion\("([0-9.]+)"\)').Groups[1].Value
# A signed test build is named with the whole version, an unsigned (release) build with three parts
# (Build-Layer8Extension.ps1). The test build is the one the console steps install.
$cabPath = Join-Path $repo ('Build\Extension\Layer8-{0}.cab' -f $version)
$releaseCabPath = Join-Path $repo ('Build\Extension\Layer8-{0}.cab' -f $version.ToString(3))
if (-not (Test-Path -LiteralPath $cabPath) -and (Test-Path -LiteralPath $releaseCabPath)) { $cabPath = $releaseCabPath }
$msiPath = Join-Path $repo 'Build\Installer\Release\Layer8.msi'

# SMS_ADMIN_UI_PATH is the console's bin\i386 folder.
$adminConsole = $null
$consoleBin = $null
if ($env:SMS_ADMIN_UI_PATH) {
    $consoleBin = Split-Path $env:SMS_ADMIN_UI_PATH.TrimEnd('\')
    $adminConsole = Split-Path $consoleBin
}
$logFolder = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'Layer8\Logs'

$work = Join-Path ([IO.Path]::GetTempPath()) ('Layer8 regression ' + $started.ToString('yyyyMMdd-HHmmss'))

# --- Results ---------------------------------------------------------------------------------------------------

$results = New-Object System.Collections.Generic.List[object]
$resultColors = @{ PASS = 'Green'; FAIL = 'Red'; WARN = 'Yellow'; SKIP = 'DarkGray'; INFO = 'Gray' }
$section = ''

function Add-Result([string]$Result, [string]$Check, [string]$Detail = '') {
    $results.Add([pscustomobject]@{ Section = $script:section; Result = $Result; Check = $Check; Detail = $Detail })
    $line = '  {0}  {1}' -f $Result, $Check
    if ($Detail) { $line += ': ' + $Detail }
    Write-Host $line -ForegroundColor $resultColors[$Result]
}

function Test-Equal([string]$Check, $Expected, $Actual) {
    if ("$Expected" -ceq "$Actual") { Add-Result PASS $Check "$Actual" }
    else { Add-Result FAIL $Check "expected '$Expected', got '$Actual'" }
}

# --- Helpers -----------------------------------------------------------------------------------------------------

function Get-Sha256([string]$Path) { (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash }

function Get-NewestFile([string[]]$Paths) {
    $names = @(& git -C $repo ls-files --cached --others --exclude-standard -- $Paths | Where-Object { $_ })
    $names | ForEach-Object { Get-Item -LiteralPath (Join-Path $repo $_) -ErrorAction SilentlyContinue } |
        Sort-Object LastWriteTime -Descending | Select-Object -First 1
}

function Expand-Cab([string]$Cab, [string]$Destination) {
    New-Item -ItemType Directory -Force -Path $Destination | Out-Null
    $output = & (Join-Path $env:SystemRoot 'System32\expand.exe') $Cab -F:* $Destination 2>&1
    if ($LASTEXITCODE -or -not (Test-Path -LiteralPath (Join-Path $Destination 'manifest.xml'))) {
        throw "Unpacking $Cab found no manifest.xml: $($output -join ' ')"
    }
}

# This build's cab, unpacked once for every section that needs it.
$builtCab = $null
function Get-BuiltCab {
    if ($script:builtCab) { return $script:builtCab }
    if (-not (Test-Path -LiteralPath $cabPath)) { throw "$cabPath isn't there: run tools\Build-Layer8Extension.ps1" }
    $folder = Join-Path $work 'built cab'
    Expand-Cab $cabPath $folder
    $manifest = New-Object Xml.XmlDocument
    $manifest.Load((Join-Path $folder 'manifest.xml'))
    $script:builtCab = [pscustomobject]@{ Path = $cabPath; Folder = $folder; Manifest = $manifest }
    $script:builtCab
}

# Every file a cab's manifest lists: menu files by console node, then the dialogs and DLLs.
function Get-ManifestFiles([Xml.XmlDocument]$Manifest) {
    foreach ($deployment in @($Manifest.DocumentElement.SelectNodes('Deployments/*'))) {
        $node = $deployment.GetAttribute('ParentNode')
        foreach ($file in @($deployment.SelectNodes('FileList/File'))) {
            $name = $file.GetAttribute('Name')
            $kind = 'Dialog'
            if ($deployment.LocalName -eq 'ActionExtensionDeployment') { $kind = 'Menu' }
            elseif ($name -like '*.dll') { $kind = 'DLL' }
            [pscustomobject]@{ Name = $name; Hash = $file.SelectSingleNode('Hash').InnerText; Kind = $kind; Node = $node }
        }
    }
}

# A manifest's files against the folder it was unpacked to: missing files, wrong hashes, a hash used twice.
function Test-Manifest([string]$Label, [string]$Folder, [Xml.XmlDocument]$Manifest) {
    $files = @(Get-ManifestFiles $Manifest)
    $bad = @(foreach ($file in $files) {
        $path = Join-Path $Folder $file.Name
        if (-not (Test-Path -LiteralPath $path)) { "$($file.Name) missing" }
        elseif ((Get-Sha256 $path) -ne $file.Hash) { "$($file.Name) has a different hash" }
    })
    $listed = @($files | ForEach-Object Name) + 'manifest.xml'
    $extra = @(Get-ChildItem -LiteralPath $Folder -File | Where-Object { $listed -notcontains $_.Name } | ForEach-Object { "$($_.Name) not in the manifest" })
    # The console rejects a manifest that lists the same hash twice.
    $twice = @($files | Group-Object Hash | Where-Object Count -gt 1 | ForEach-Object { ($_.Group.Name -join ' = ') + ' share a hash' })
    $problems = @($bad) + @($extra) + @($twice)
    if ($problems) { Add-Result FAIL "$Label manifest" (($problems | Select-Object -First 5) -join '; ') }
    else { Add-Result PASS "$Label manifest" "$($files.Count) files, each with its hash" }
}

# Reads a file that the console may be writing to.
function Read-SharedText([string]$Path) {
    $stream = New-Object IO.FileStream($Path, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]'ReadWrite, Delete')
    try {
        $reader = New-Object IO.StreamReader($stream, [Text.Encoding]::UTF8, $true)
        $reader.ReadToEnd()
    }
    finally {
        $stream.Dispose()
    }
}

# Layer8.log's entries, oldest first: the rolled-over Layer8.lo_ (Layer8Log keeps one, 2 MB), then Layer8.log.
$logEntries = $null
function Get-LogEntries {
    if ($null -ne $script:logEntries) { return $script:logEntries }
    $entries = New-Object System.Collections.Generic.List[object]
    # CMTrace format. A message can span lines (an exception's stack trace), so the whole file is matched at once.
    $pattern = [regex]'(?s)<!\[LOG\[(.*?)\]LOG\]!><time="([0-9:.]+)[+-][0-9]+" date="([0-9-]+)" component="([^"]*)" context="[^"]*" type="([0-9])"'
    foreach ($name in 'Layer8.lo_', 'Layer8.log') {
        $path = Join-Path $logFolder $name
        if (-not (Test-Path -LiteralPath $path)) { continue }
        foreach ($match in $pattern.Matches((Read-SharedText $path))) {
            $when = [datetime]::ParseExact($match.Groups[3].Value + ' ' + $match.Groups[2].Value, 'MM-dd-yyyy HH:mm:ss.fff', [Globalization.CultureInfo]::InvariantCulture)
            $entries.Add([pscustomobject]@{ Time = $when; Text = $match.Groups[1].Value; Component = $match.Groups[4].Value; Type = [int]$match.Groups[5].Value })
        }
    }
    $script:logEntries = $entries
    $entries
}

function Get-FirstLine([string]$Text, [int]$Length = 220) {
    $line = ($Text -split "`r?`n")[0].Trim()
    if ($line.Length -gt $Length) { $line = $line.Substring(0, $Length) + '...' }
    $line
}

# --- Build ---------------------------------------------------------------------------------------------------------

function Test-Build {
    Add-Result INFO 'Version' "$version (SharedAssemblyInfo.cs)"

    foreach ($dll in $dlls) {
        $path = Join-Path $buildDir $dll
        if (-not (Test-Path -LiteralPath $path)) { Add-Result FAIL "$dll built" 'not in Build\Release: run tools\Build-Layer8Msi.ps1'; continue }
        $item = Get-Item -LiteralPath $path
        if ($dll -eq $ownVersion) { Add-Result INFO "$dll version" "$($item.VersionInfo.FileVersion), its own" }
        else { Test-Equal "$dll version" $version $item.VersionInfo.FileVersion }
        $newest = Get-NewestFile $dllSources[$dll]
        if ($newest -and $newest.LastWriteTime -gt $item.LastWriteTime) {
            Add-Result WARN "$dll newer than its code" ("{0} changed at {1:g}, after the build at {2:g}: build again" -f $newest.FullName.Substring($repo.Length + 1), $newest.LastWriteTime, $item.LastWriteTime)
        }
        else { Add-Result PASS "$dll newer than its code" ("built {0:g}" -f $item.LastWriteTime) }
    }
    $layer8Dll = Get-Item -LiteralPath (Join-Path $buildDir 'Layer8.dll') -ErrorAction SilentlyContinue

    # The cab: from this build, and from the current menu XML.
    if (-not (Test-Path -LiteralPath $cabPath)) { Add-Result FAIL 'Cab built' "$cabPath isn't there: run tools\Build-Layer8Extension.ps1"; return }
    $cabItem = Get-Item -LiteralPath $cabPath
    $newestXml = Get-NewestFile 'Extensions'
    if ($layer8Dll -and $cabItem.LastWriteTime -lt $layer8Dll.LastWriteTime) {
        Add-Result FAIL 'Cab newer than the DLLs' ("cab {0:g}, Layer8.dll {1:g}: run tools\Build-Layer8Extension.ps1" -f $cabItem.LastWriteTime, $layer8Dll.LastWriteTime)
    }
    elseif ($newestXml -and $cabItem.LastWriteTime -lt $newestXml.LastWriteTime) {
        Add-Result WARN 'Cab newer than the menu XML' ("{0} changed at {1:g}, after the cab: build it again" -f $newestXml.FullName.Substring($repo.Length + 1), $newestXml.LastWriteTime)
    }
    else { Add-Result PASS 'Cab newer than the DLLs and the menu XML' ("{0} ({1:g})" -f $cabItem.Name, $cabItem.LastWriteTime) }

    $cab = Get-BuiltCab
    $root = $cab.Manifest.DocumentElement
    Test-Equal 'Cab extension ID' $extensionId $root.GetAttribute('ExtensionID')
    Test-Equal 'Cab version' $version $root.GetAttribute('Version')
    if ($root.GetAttribute('Description') -match 'Built without: (.*)\.$') { Add-Result WARN 'Cab has every feature' "built without $($Matches[1])" }
    else { Add-Result PASS 'Cab has every feature' 'nothing left out' }
    Test-Manifest 'Cab' $cab.Folder $cab.Manifest
    foreach ($dll in $dlls) {
        $path = Join-Path $cab.Folder $dll
        if ($dll -eq $ownVersion -or -not (Test-Path -LiteralPath $path)) { continue }
        Test-Equal "$dll version in the cab" $version (Get-Item -LiteralPath $path).VersionInfo.FileVersion
    }

    # Signatures. A site checks the DLLs in a signed cab too: unsigned DLLs fail the import (Build-Layer8Extension.ps1).
    $cabSignature = Get-AuthenticodeSignature -LiteralPath $cabPath
    if ($cabSignature.Status -eq 'NotSigned') {
        Add-Result WARN 'Cab signed' 'not signed: right for a release build, but a test build is signed (CertificateThumbprint)'
    }
    elseif ($cabSignature.Status -ne 'Valid') {
        Add-Result FAIL 'Cab signed' "$($cabSignature.Status): $($cabSignature.StatusMessage)"
    }
    else {
        $signer = $cabSignature.SignerCertificate
        $stamped = 'no timestamp'
        if ($cabSignature.TimeStamperCertificate) { $stamped = 'timestamped' }
        Add-Result PASS 'Cab signed' "$($signer.Subject), $stamped"
        foreach ($dll in $dlls) {
            $signature = Get-AuthenticodeSignature -LiteralPath (Join-Path $cab.Folder $dll)
            if ($signature.Status -eq 'Valid' -and $signature.SignerCertificate.Thumbprint -eq $signer.Thumbprint) { Add-Result PASS "$dll in the cab signed" 'same certificate as the cab' }
            elseif ($signature.Status -eq 'NotSigned') { Add-Result FAIL "$dll in the cab signed" 'not signed, so the site refuses the signed cab' }
            else { Add-Result FAIL "$dll in the cab signed" "$($signature.Status), $($signature.SignerCertificate.Subject)" }
        }
    }

    # Every XML file parses: a menu file that doesn't is dropped by the console without a word.
    $xmlFiles = @(Get-ChildItem -LiteralPath $cab.Folder -Filter *.xml -File)
    $broken = @(foreach ($file in $xmlFiles) {
        try { (New-Object Xml.XmlDocument).Load($file.FullName) } catch { "$($file.Name): $($_.Exception.InnerException.Message)" }
    })
    if ($broken) { Add-Result FAIL 'Cab XML parses' ($broken -join '; ') }
    else {
        $files = @(Get-ManifestFiles $cab.Manifest)
        $menus = @($files | Where-Object Kind -eq 'Menu')
        Add-Result PASS 'Cab XML parses' ("{0} menu files on {1} console nodes, {2} dialog files" -f $menus.Count, @($menus | Group-Object Node).Count, @($files | Where-Object Kind -eq 'Dialog').Count)
    }

    # The MSI from the same build.
    if (-not (Test-Path -LiteralPath $msiPath)) { Add-Result FAIL 'MSI built' "$msiPath isn't there: run tools\Build-Layer8Msi.ps1"; return }
    $msiItem = Get-Item -LiteralPath $msiPath
    if ($layer8Dll -and $msiItem.LastWriteTime -lt $layer8Dll.LastWriteTime) { Add-Result FAIL 'MSI newer than the DLLs' ("MSI {0:g}, Layer8.dll {1:g}" -f $msiItem.LastWriteTime, $layer8Dll.LastWriteTime) }
    else { Add-Result PASS 'MSI newer than the DLLs' ("{0:g}" -f $msiItem.LastWriteTime) }
    Test-Equal 'MSI ProductVersion' $version (Get-MsiProperty $msiPath 'ProductVersion')
}

# One property from an MSI's Property table, opened read-only.
function Get-MsiProperty([string]$Path, [string]$Property) {
    $installer = New-Object -ComObject WindowsInstaller.Installer
    $database = $null; $view = $null; $record = $null
    try {
        $database = $installer.GetType().InvokeMember('OpenDatabase', 'InvokeMethod', $null, $installer, @($Path, 0))
        $view = $database.GetType().InvokeMember('OpenView', 'InvokeMethod', $null, $database, @("SELECT Value FROM Property WHERE Property = '$Property'"))
        [void]$view.GetType().InvokeMember('Execute', 'InvokeMethod', $null, $view, $null)
        $record = $view.GetType().InvokeMember('Fetch', 'InvokeMethod', $null, $view, $null)
        if ($record) { $record.GetType().InvokeMember('StringData', 'GetProperty', $null, $record, @(1)) }
        [void]$view.GetType().InvokeMember('Close', 'InvokeMethod', $null, $view, $null)
    }
    finally {
        # Released, or the MSI stays locked until PowerShell exits.
        foreach ($comObject in $record, $view, $database, $installer) { if ($comObject) { [void][Runtime.InteropServices.Marshal]::ReleaseComObject($comObject) } }
    }
}

# --- Security ------------------------------------------------------------------------------------------------------

# The C# projects by the name their SARIF is written under (MSBuildProjectName, Directory.Build.targets), with their DLL.
$analyzedProjects = [ordered]@{
    'Layer8'               = 'Layer8.dll'
    'Layer8.Device'        = 'Layer8.Device.dll'
    'Layer8.DriverManager' = 'Layer8.DriverManager.dll'
    'INIFileParser'        = 'Layer8.IniFileParser.dll'
}
# The PowerShell analyzers at the versions these checks were tested with. They're installed by hand from the PowerShell
# Gallery (CONTRIBUTING.md), so a version with new rules comes in on purpose, not with whatever Install-Module gets.
$scriptAnalyzerVersion = [version]'1.25.0'
$injectionHunterVersion = [version]'1.0.0'

# "file:line" for a finding, relative to the repo.
function Get-FindingPlace([string]$Path, $Line) {
    if ($Path -like "$repo\*") { $Path = $Path.Substring($repo.Length + 1) }
    '{0}:{1}' -f $Path, $Line
}

function Test-Security {
    # A vendor's pack that runs elevated has to run from Authenticode.RunCopy's private folder: started from the
    # download folder, a DLL left beside it would run as administrator too (finding 32: Lenovo's packs did).
    $elevated = @(Get-ChildItem -LiteralPath $repo -Recurse -Filter *.cs -File |
        Where-Object { $_.FullName -notmatch '\\(Build|obj|bin)\\' -and $_.Name -ne 'Authenticode.cs' } |
        Select-String -Pattern 'Verb\s*=\s*"RunAs"')
    if ($elevated) { Add-Result FAIL 'Elevated runs only through RunCopy' (($elevated | ForEach-Object { '{0}:{1}' -f $_.Filename, $_.LineNumber }) -join ', ') }
    else { Add-Result PASS 'Elevated runs only through RunCopy' 'no "RunAs" outside Authenticode.cs' }

    # Misspellings found in what admins read (audit U1), so they don't come back. Not a security check; it reads the
    # same source files, so it lives here.
    $typos = @(Get-ChildItem -LiteralPath $repo -Recurse -Filter *.cs -File |
        Where-Object { $_.FullName -notmatch '\\(Build|obj|bin)\\' } |
        Select-String -Pattern 'requirments|retrive|admininistrator|notifcation|notifaction|"Could download')
    if ($typos) { Add-Result FAIL 'Spelling in what admins read' (($typos | ForEach-Object { '{0}:{1}' -f $_.Filename, $_.LineNumber }) -join ', ') }
    else { Add-Result PASS 'Spelling in what admins read' 'none of the misspellings fixed in 1.5' }

    # C#: the analyzers run inside the build and write each project's results as SARIF (Directory.Build.*).
    $analysisDir = Join-Path $repo 'Build\Analysis\Release'
    foreach ($project in $analyzedProjects.Keys) {
        $sarif = Join-Path $analysisDir "$project.sarif"
        if (-not (Test-Path -LiteralPath $sarif)) { Add-Result FAIL "$project analyzed" "no $project.sarif in Build\Analysis\Release: run tools\Build-Layer8Msi.ps1"; continue }
        # The compiler writes the SARIF 4 to 6 ms after the DLL, and the copy into Build\Release keeps the DLL's time, so
        # a SARIF older than its DLL means that DLL came from a compile without the analyzers.
        $dll = Get-Item -LiteralPath (Join-Path $buildDir $analyzedProjects[$project]) -ErrorAction SilentlyContinue
        $written = (Get-Item -LiteralPath $sarif).LastWriteTime
        if ($dll -and $written -lt $dll.LastWriteTime.AddSeconds(-2)) {
            Add-Result FAIL "$project analyzed" ("its SARIF is from {0:g}, {1} from {2:g}: that DLL was built without the analyzers" -f $written, $dll.Name, $dll.LastWriteTime)
            continue
        }
        $run = (Get-Content -Raw -LiteralPath $sarif | ConvertFrom-Json).runs[0]
        # The SARIF lists every rule the compiler loaded, with its category, whether or not it found anything.
        $rules = @($run.tool.driver.rules | Where-Object { $_.properties.category -eq 'Security' })
        if (-not $rules) { Add-Result FAIL "$project analyzed" "its SARIF lists no security rules: the analyzers didn't load"; continue }
        # Only the Security category is switched on, so every CA result is a security finding. Compiler warnings (CS) aren't.
        $findings = @($run.results | Where-Object { $_.ruleId -like 'CA*' })
        foreach ($finding in $findings) {
            $location = $finding.locations[0].physicalLocation
            $place = Get-FindingPlace ([Uri]$location.artifactLocation.uri).LocalPath $location.region.startLine
            if ($finding.suppressions) {
                $why = $finding.suppressions[0].justification
                if (-not $why) { $why = "no justification ($($finding.suppressions[0].properties.suppressionType))" }
                Add-Result INFO "$($finding.ruleId) suppressed" "${place}: $why"
            }
            else { Add-Result FAIL $finding.ruleId ('{0}: {1}' -f $place, (Get-FirstLine $finding.message.text)) }
        }
        $open = @($findings | Where-Object { -not $_.suppressions }).Count
        if ($open) { Add-Result INFO "$project security analysis" "$($rules.Count) security rules, $open open finding(s)" }
        else { Add-Result PASS "$project security analysis" "$($rules.Count) security rules, no open findings ($($findings.Count) suppressed)" }
    }

    # System Information's Registry tab is read-only on purpose (1.5): RegistryBrowser.cs may call StdRegProv's Enum and
    # Get methods only. A Set, Create or Delete there would make the tab able to change a device's registry.
    $registrySource = Get-Content -LiteralPath (Join-Path $repo 'Layer8.Device\RegistryBrowser.cs') -Raw
    $registryCalls = @([regex]::Matches($registrySource, '"(\w+)"') | ForEach-Object { $_.Groups[1].Value } |
        Where-Object { $_ -match '^(Enum|Get|Set|Create|Delete|Check)\w*' } | Sort-Object -Unique)
    $writes = @($registryCalls | Where-Object { $_ -notmatch '^(EnumKey|EnumValues|Get\w*Value)$' })
    if ($writes) { Add-Result FAIL 'Registry tab is read-only' "RegistryBrowser.cs names $($writes -join ', '): only EnumKey, EnumValues and Get...Value are allowed" }
    elseif (-not $registryCalls) { Add-Result FAIL 'Registry tab is read-only' "RegistryBrowser.cs names no StdRegProv methods at all (moved?)" }
    else { Add-Result PASS 'Registry tab is read-only' "RegistryBrowser.cs calls only $($registryCalls -join ', ')" }

    # The Startup, Events and Client Settings tabs are read-only (1.5): their readers may run queries, Task Scheduler's
    # GetInfoByName and event log reads, nothing else. A method call, a write or a process here would change the device.
    foreach ($file in 'StartupReader.cs', 'EventReader.cs', 'ClientSettingsReader.cs') {
        $source = Get-Content -LiteralPath (Join-Path $repo "Layer8.Device\$file") -Raw
        $methods = @([regex]::Matches($source, 'GetMethodParameters\("(\w+)"\)|InvokeMethod\("(\w+)"') | ForEach-Object { $_.Groups[1].Value + $_.Groups[2].Value } | Sort-Object -Unique)
        $writes = @([regex]::Matches($source, '\.(Put|Delete|Terminate|ClearLog|Create|SetPropertyValue)\(|StartRemoteProcess|Process\.Start|eventcreate|RegisterByXml') | ForEach-Object Value | Sort-Object -Unique)
        $calls = @($methods | Where-Object { $_ -ne 'GetInfoByName' }) + $writes
        if ($calls) { Add-Result FAIL "$file is read-only" "it names $($calls -join ', '): only queries, GetInfoByName and event log reads are allowed" }
        else { Add-Result PASS "$file is read-only" $(if ($methods) { "only reads: queries and $($methods -join ', ')" } else { 'only reads: no method calls, writes or processes' }) }
    }

    # PowerShell: tools\*.ps1 through PSScriptAnalyzer's security rules (tools\PSScriptAnalyzerSettings.psd1), then every
    # InjectionHunter rule in a second pass. Both read the scripts; neither runs them.
    $analyzer = Get-Module -ListAvailable PSScriptAnalyzer | Where-Object Version -eq $scriptAnalyzerVersion | Select-Object -First 1
    $hunter = Get-Module -ListAvailable InjectionHunter | Where-Object Version -eq $injectionHunterVersion | Select-Object -First 1
    $missing = @()
    if (-not $analyzer) { $missing += "PSScriptAnalyzer $scriptAnalyzerVersion" }
    if (-not $hunter) { $missing += "InjectionHunter $injectionHunterVersion" }
    if ($missing) {
        Add-Result WARN 'PowerShell analysis' ("not run, not installed: {0}. Install-Module PSScriptAnalyzer -RequiredVersion {1} -Scope CurrentUser, and Install-Module InjectionHunter -RequiredVersion {2} -Scope CurrentUser" -f ($missing -join ' and '), $scriptAnalyzerVersion, $injectionHunterVersion)
        return
    }
    Import-Module $analyzer.Path -Force
    $settings = Join-Path $repo 'tools\PSScriptAnalyzerSettings.psd1'
    # A rule name PSScriptAnalyzer doesn't have would be skipped without a word, so each one is checked.
    $named = @((Import-PowerShellDataFile -LiteralPath $settings).IncludeRules)
    $known = @(Get-ScriptAnalyzerRule | ForEach-Object RuleName)
    $unknown = @($named | Where-Object { $known -notcontains $_ })
    if ($unknown) { Add-Result FAIL 'PowerShell analysis rules' "PSScriptAnalyzer $scriptAnalyzerVersion has no rule named $($unknown -join ', ') (tools\PSScriptAnalyzerSettings.psd1)" }
    $hunterRules = @(Get-ScriptAnalyzerRule -CustomRulePath $hunter.Path)
    if (-not $hunterRules) { Add-Result FAIL 'PowerShell analysis rules' "InjectionHunter $injectionHunterVersion loaded no rules from $($hunter.Path)"; return }

    $files = @(Get-ChildItem -LiteralPath (Join-Path $repo 'tools') -Filter *.ps1 -File | Sort-Object Name)
    $records = @(foreach ($file in $files) {
        Invoke-ScriptAnalyzer -Path $file.FullName -Settings $settings -IncludeSuppressed
        Invoke-ScriptAnalyzer -Path $file.FullName -CustomRulePath $hunter.Path -IncludeSuppressed
    })
    foreach ($record in $records) {
        $place = Get-FindingPlace $record.ScriptPath $record.Line
        if ($record.Suppression) { Add-Result INFO "$($record.RuleName) suppressed" "${place}: $($record.Suppression[0].Justification)" }
        else { Add-Result FAIL $record.RuleName ('{0}: {1}' -f $place, (Get-FirstLine $record.Message)) }
    }
    $open = @($records | Where-Object { -not $_.Suppression }).Count
    $summary = '{0} scripts, {1} PSScriptAnalyzer rules and {2} InjectionHunter rules' -f $files.Count, ($named.Count - $unknown.Count), $hunterRules.Count
    if ($open) { Add-Result INFO 'PowerShell analysis' "${summary}: $open open finding(s)" }
    else { Add-Result PASS 'PowerShell analysis' "${summary}: no open findings ($($records.Count) suppressed)" }
}

# --- Installed ------------------------------------------------------------------------------------------------------

function Test-Installed {
    if (-not $adminConsole) { Add-Result SKIP 'Console' 'no ConfigMgr console on this computer (SMS_ADMIN_UI_PATH)'; return }

    # The console only loads approved extensions while this folder exists (docs\INSTALL.md).
    $xmlStorageActions = Join-Path $adminConsole 'XmlStorage\Extensions\Actions'
    if (Test-Path -LiteralPath $xmlStorageActions) { Add-Result PASS 'XmlStorage\Extensions\Actions exists' 'the console loads approved extensions' }
    else { Add-Result FAIL 'XmlStorage\Extensions\Actions exists' 'missing, so the console loads no approved extension (docs\INSTALL.md)' }

    # Never both: on a hierarchy that allows both, every Layer8 menu would show twice.
    $msiFiles = @()
    if (Test-Path -LiteralPath (Join-Path $consoleBin 'Layer8.dll')) { $msiFiles += 'bin\Layer8.dll' }
    $msiMenus = @(Get-ChildItem -LiteralPath $xmlStorageActions -Recurse -Filter 'Layer8*.xml' -File -ErrorAction SilentlyContinue | Where-Object Name -ne 'Layer8Probe.xml')
    if ($msiMenus) { $msiFiles += "$($msiMenus.Count) menu files in XmlStorage" }
    if ($msiFiles) { Add-Result FAIL "Layer8.msi isn't installed as well" "$($msiFiles -join ', '): uninstall the MSI (tools\Uninstall-Layer8Dev.ps1 or msiexec /x)" }
    else { Add-Result PASS "Layer8.msi isn't installed as well" 'no Layer8 files in the console''s own bin or XmlStorage' }
    $probe = @(Get-ChildItem -LiteralPath $xmlStorageActions -Recurse -Filter 'Layer8Probe.xml' -File -ErrorAction SilentlyContinue)
    if ($probe) { Add-Result INFO 'Developer items' "Probe Selection is on $($probe.Count) nodes (tools\Dev-Loop.ps1 -WithDevTools)" }

    $installRoot = Join-Path $adminConsole "Extensions\$extensionId"
    $installed = @(Get-ChildItem -LiteralPath $installRoot -Directory -ErrorAction SilentlyContinue | Where-Object { $_.Name -as [version] } | Sort-Object { [version]$_.Name })
    if (-not $installed) { Add-Result FAIL 'Installed as an approved extension' "nothing in $installRoot"; return }
    $newest = $installed[-1]
    if ($newest.Name -ne "$version") {
        Add-Result FAIL 'Newest installed version' "the console has $($newest.Name), this build is $version`: import, approve and install the cab"
    }
    else {
        Add-Result PASS 'Newest installed version' ("{0}, installed {1:g}" -f $newest.Name, $newest.CreationTime)
        # Installed where the console puts each kind of file: Actions\<node>, Forms and bin.
        $cab = Get-BuiltCab
        $files = @(Get-ManifestFiles $cab.Manifest)
        $different = @(foreach ($file in $files) {
            $relative = switch ($file.Kind) { 'Menu' { "Actions\$($file.Node)\$($file.Name)" } 'Dialog' { "Forms\$($file.Name)" } default { "bin\$($file.Name)" } }
            $path = Join-Path $newest.FullName $relative
            if (-not (Test-Path -LiteralPath $path)) { "$relative missing" }
            elseif ((Get-Sha256 $path) -ne (Get-Sha256 (Join-Path $cab.Folder $file.Name))) { "$relative differs" }
        })
        if ($different) { Add-Result FAIL 'Installed files match the cab' ("{0} of {1}: {2}. A cab with the same version was installed before this one: delete it on the site, import again" -f $different.Count, $files.Count, (($different | Select-Object -First 3) -join '; ')) }
        else { Add-Result PASS 'Installed files match the cab' "all $($files.Count)" }
    }

    # What the console last loaded. Layer8Log writes this line whenever a process loads Layer8; only the console's
    # have a 5.x version (the Library checks' 32-bit PowerShell writes one too).
    $loaded = Get-LogEntries | Where-Object { $_.Text -match '^Layer8 (\S+) loaded in console (5\.\S+)' } | Select-Object -Last 1
    if (-not $loaded) { Add-Result WARN 'Version the console loaded' 'Layer8.log has no line from the console loading Layer8'; return }
    $null = $loaded.Text -match '^Layer8 (\S+) loaded in console (5\.\S+)'
    $what = "Layer8 $($Matches[1]) in console $($Matches[2]) at $($loaded.Time.ToString('g'))"
    # Layer8Log writes the line the first time the console runs something of Layer8's, not when the console starts, so
    # a load from before this copy was installed only means nothing has run since. The dashboard run will.
    if ($Matches[1] -ne "$version" -and $newest.Name -eq "$version" -and $loaded.Time -lt $newest.CreationTime) {
        Add-Result WARN 'Version the console loaded' "nothing of Layer8's has run since $version was installed (last: $what). The -Since run checks it after the dashboard"
    }
    elseif ($Matches[1] -ne "$version") { Add-Result FAIL 'Version the console loaded' "$what`: close the console and open it again" }
    elseif ($newest.Name -eq "$version" -and $loaded.Time -lt $newest.CreationTime) { Add-Result WARN 'Version the console loaded' "$what, before this copy was installed: close the console and open it again" }
    else { Add-Result PASS 'Version the console loaded' $what }
}

# --- Customize ------------------------------------------------------------------------------------------------------

# A menu item's place: its name and the names of the menus it's in, "Remote Tools > Ping".
function Get-MenuPath([Xml.XmlNode]$Node) {
    $names = @()
    while ($Node -is [Xml.XmlElement]) {
        if ($Node.LocalName -eq 'ActionDescription') {
            $name = $Node.GetAttribute('DisplayName')
            if (-not $name) { $name = $Node.GetAttribute('MnemonicDisplayName') }
            $names = @($name) + $names
        }
        $Node = $Node.ParentNode
    }
    $names -join ' > '
}

# Every menu item in a set of menu files, and every menu whose separators are out of place.
function Get-MenuShape([string]$Folder, $MenuFiles) {
    $items = New-Object System.Collections.Generic.List[object]
    $strays = New-Object System.Collections.Generic.List[string]
    foreach ($file in $MenuFiles) {
        $xml = New-Object Xml.XmlDocument
        $xml.Load((Join-Path $Folder $file.Name))
        foreach ($action in @($xml.SelectNodes('//ActionDescription'))) {
            if ($action.GetAttribute('Class') -in 'Separator', 'None') { continue }
            $items.Add([pscustomobject]@{
                Key   = $file.Name + '|' + (Get-MenuPath $action)
                Names = @($action.GetAttribute('DisplayName'), $action.GetAttribute('MnemonicDisplayName')) | Where-Object { $_ }
                Leaf  = $null -eq $action.SelectSingleNode('ActionGroups/ActionDescription')
            })
        }
        foreach ($groups in @($xml.SelectNodes('//ActionGroups'))) {
            $entries = @($groups.ChildNodes | Where-Object { $_ -is [Xml.XmlElement] -and $_.LocalName -eq 'ActionDescription' })
            if (-not $entries) { continue }
            $where = $file.Name + ': ' + (Get-MenuPath $groups.ParentNode)
            $separator = @($entries | ForEach-Object { $_.GetAttribute('Class') -eq 'Separator' })
            if ($separator[0]) { $strays.Add("$where starts with a separator") }
            if ($separator[-1]) { $strays.Add("$where ends with a separator") }
            for ($i = 1; $i -lt $separator.Count; $i++) {
                if ($separator[$i] -and $separator[$i - 1]) { $strays.Add("$where has two separators together"); break }
            }
            if (-not @($entries | Where-Object { $_.GetAttribute('Class') -notin 'Separator', 'None' })) { $strays.Add("$where has nothing but separators") }
        }
    }
    [pscustomobject]@{ Items = $items; Strays = $strays }
}

function Test-Customize {
    $cab = Get-BuiltCab
    # The release copy: Layer8Features.ps1 built in, so it runs with nothing next to it.
    $releaseCopy = Join-Path $repo 'Build\Extension\Customize-Layer8Cab.ps1'
    if (-not (Test-Path -LiteralPath $releaseCopy)) { Add-Result FAIL 'Release copy of Customize-Layer8Cab.ps1' "not in Build\Extension: run tools\Build-Layer8Extension.ps1"; return }

    $exclude = 'LAPS', 'BitLockerKeys', 'RestartComputer'
    $excludedItems = @($exclude | ForEach-Object { $Layer8Features[$_] })
    # A downloads folder with a space in its name, as a release's users have.
    $downloads = Join-Path $work 'My Downloads'
    New-Item -ItemType Directory -Path $downloads | Out-Null
    Copy-Item -LiteralPath $releaseCopy, $cab.Path -Destination $downloads
    $copy = Join-Path $downloads (Split-Path $cab.Path -Leaf)
    # Each line's own text: Out-String wraps at the window's width, which in the ISE broke the summary line in two.
    $output = (& (Join-Path $downloads 'Customize-Layer8Cab.ps1') -Path $copy -Exclude $exclude *>&1 | ForEach-Object {
        if ($_ -is [System.Management.Automation.InformationRecord]) { [string]$_.MessageData } else { [string]$_ }
    }) -join "`n"
    $counts = [regex]::Match($output, '\((\d+) menu files dropped, (\d+) changed\)')
    if ($counts.Success) { Add-Result INFO 'Customize-Layer8Cab.ps1 ran' "without $($exclude -join ', '): $($counts.Groups[1].Value) menu files dropped, $($counts.Groups[2].Value) changed" }
    else { Add-Result WARN 'Customize-Layer8Cab.ps1 ran' "its summary line wasn't there: $(Get-FirstLine $output.Trim())" }

    $customCab = Join-Path $downloads ('{0}-custom.cab' -f [IO.Path]::GetFileNameWithoutExtension($copy))
    if (-not (Test-Path -LiteralPath $customCab)) { Add-Result FAIL 'Customized cab' "no $(Split-Path $customCab -Leaf)"; return }
    $customFolder = Join-Path $work 'custom cab'
    Expand-Cab $customCab $customFolder
    $customManifest = New-Object Xml.XmlDocument
    $customManifest.Load((Join-Path $customFolder 'manifest.xml'))
    Test-Manifest 'Customized cab' $customFolder $customManifest

    $description = $customManifest.DocumentElement.GetAttribute('Description')
    if ($description -like "* Built without: $($exclude -join ', ').") { Add-Result PASS 'Customized cab says what it left out' "Built without: $($exclude -join ', ')." }
    else { Add-Result FAIL 'Customized cab says what it left out' "its description: $description" }

    $before = Get-MenuShape $cab.Folder @(Get-ManifestFiles $cab.Manifest | Where-Object Kind -eq 'Menu')
    $after = Get-MenuShape $customFolder @(Get-ManifestFiles $customManifest | Where-Object Kind -eq 'Menu')
    $isExcluded = { param($item) @($item.Names | Where-Object { $excludedItems -contains $_ }).Count -gt 0 }

    $hadThem = @($before.Items | Where-Object { & $isExcluded $_ })
    if (-not $hadThem) { Add-Result WARN 'Left-out items were in the cab' 'the built cab has none of them, so this proves little' }
    $left = @($after.Items | Where-Object { & $isExcluded $_ } | ForEach-Object Key)
    if ($left) { Add-Result FAIL 'Left-out items are gone' (($left | Select-Object -First 5) -join '; ') }
    else { Add-Result PASS 'Left-out items are gone' "$($hadThem.Count) items, among them $(($excludedItems | Select-Object -First 3) -join ', ')" }

    $afterKeys = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::Ordinal)
    foreach ($item in $after.Items) { [void]$afterKeys.Add($item.Key) }
    $kept = @($before.Items | Where-Object { $_.Leaf -and -not (& $isExcluded $_) })
    $lost = @($kept | Where-Object { -not $afterKeys.Contains($_.Key) } | ForEach-Object Key)
    if ($lost) { Add-Result FAIL 'Every other item kept' ("{0} lost: {1}" -f $lost.Count, (($lost | Select-Object -First 5) -join '; ')) }
    else { Add-Result PASS 'Every other item kept' "all $($kept.Count) menu items" }

    $newStrays = @($after.Strays | Where-Object { $before.Strays -notcontains $_ })
    if ($newStrays) { Add-Result FAIL 'No stray separators' (($newStrays | Select-Object -First 5) -join '; ') }
    else { Add-Result PASS 'No stray separators' 'none at the start or end of a menu, none together' }

    # Leaving features out only changes menu files; the DLLs go through untouched.
    $changedDlls = @(foreach ($dll in $dlls) { if ((Get-Sha256 (Join-Path $customFolder $dll)) -ne (Get-Sha256 (Join-Path $cab.Folder $dll))) { $dll } })
    if ($changedDlls) { Add-Result FAIL 'DLLs untouched' ($changedDlls -join ', ') }
    else { Add-Result PASS 'DLLs untouched' 'same hashes as the built cab' }
}

# --- Menus ----------------------------------------------------------------------------------------------------------

# The default device and collection menus as they ship, one line per entry in the order the console shows them: a
# group on its own line before its items, "Group > Item", and "----" for a separator. Moving, renaming, adding or
# cutting a menu item means changing this list too, so a change to the menus is a decision, not a slip (the menu
# audit for 1.3.0 cut them from 57 and 42 items to 54 and 40).
$expectedMenus = [ordered]@{
    'Layer8Devices'     = @'
Health Dashboard
----
Status
Status > BitLocker Status
Status > Check Pending Restart
Status > Client Info
Status > Defender Status
Status > Find Software...
Status > List Missing Updates
Status > Online Status (Ping)
Status > Quick Status
Status > Recent Sign-ins
Status > Warranty
Status > Why Isn't It Patched?
Client Cycles
Client Cycles > Application Deployment Evaluation Cycle
Client Cycles > Discovery Data Collection Cycle
Client Cycles > Full Hardware Inventory Cycle
Client Cycles > Hardware Inventory Cycle
Client Cycles > Machine Policy Retrieval and Evaluation Cycle
Client Cycles > Software Inventory Cycle
Client Cycles > Software Updates Deployment Evaluation Cycle
Client Cycles > Software Updates Scan Cycle
Fix
Fix > Clear Client Cache
Fix > Client Cache Settings...
Fix > Defender Quick Scan
Fix > Full Machine Policy Refresh
Fix > Group Policy Update (Computer)
Fix > Install Application...
Fix > Install Missing Updates
Fix > Repair Client
Fix > Reset Policy
Fix > Restart SMS Agent Host Service
Fix > Run Client Health Check
Fix > Turn Off Provisioning Mode
Power and Users
Power and Users > Cancel Restart
Power and Users > Restart Computer
Power and Users > Send Message...
Security
Security > BitLocker Recovery Key
Security > LAPS Password
Security > Windows Security...
Remote Tools
Remote Tools > Continuous Ping
Remote Tools > Remote Desktop
Remote Tools > Remote Assistance
Remote Tools > PowerShell Session
Remote Tools > ----
Remote Tools > Browse C$
Remote Tools > Client Logs
Remote Tools > Browse ccmcache
Remote Tools > Client Log in CMTrace...
Remote Tools > Collect Client Logs
Remote Tools > Driver Grabber
Remote Tools > ----
Remote Tools > Computer Management
Remote Tools > Event Viewer
Remote Tools > Services
Reports
Reports > Device one-pager
Reports > Device details
----
Copy Device Info
Copy Names
Error Lookup...
System Information...
----
Layer8 Settings...
'@
    'Layer8Collections' = @'
Health Dashboard
----
Status
Status > BitLocker Status
Status > Check Pending Restart
Status > Client Info
Status > Defender Status
Status > Find Software...
Status > List Missing Updates
Status > Online Status (Ping)
Status > Quick Status
Status > Recent Sign-ins
Status > Warranty
Status > Why Isn't It Patched?
Client Cycles
Client Cycles > Application Deployment Evaluation Cycle
Client Cycles > Discovery Data Collection Cycle
Client Cycles > Full Hardware Inventory Cycle
Client Cycles > Hardware Inventory Cycle
Client Cycles > Machine Policy Retrieval and Evaluation Cycle
Client Cycles > Software Inventory Cycle
Client Cycles > Software Updates Deployment Evaluation Cycle
Client Cycles > Software Updates Scan Cycle
Fix
Fix > Clear Client Cache
Fix > Client Cache Settings...
Fix > Defender Quick Scan
Fix > Full Machine Policy Refresh
Fix > Group Policy Update (Computer)
Fix > Install Application...
Fix > Install Missing Updates
Fix > Repair Client
Fix > Reset Policy
Fix > Restart SMS Agent Host Service
Fix > Retry All Failed Deployments
Fix > Run Client Health Check
Fix > Turn Off Provisioning Mode
Power and Users
Power and Users > Cancel Restart
Power and Users > Restart Computer
Power and Users > Send Message...
Reports
Reports > Dashboard
Reports > Executive summary
Reports > Client health
Reports > Software updates
Reports > Pending restarts
Reports > Application deployments
Reports > Installed software
Reports > Windows releases
Reports > Battery health
Reports > All Layer8 reports...
----
AD Cleanup Report
Add Devices from a List...
Collect Client Logs
Copy Member Names
Error Lookup...
Remove Devices from a List...
----
Layer8 Settings...
'@
}
# On one of the two menus only, by design (a device report on devices, collection reports on collections). Every other item in a group both menus have is on both, in the same order.
$oneMenuOnly = 'Retry All Failed Deployments', 'Device one-pager', 'Device details', 'Dashboard', 'Executive summary', 'Client health', 'Software updates', 'Pending restarts', 'Application deployments', 'Installed software', 'Windows releases', 'Battery health', 'All Layer8 reports...'

# Layer8's deployment menu: on Monitoring > Deployments for applications and packages, and on the Deployments tab of
# task sequences, baselines, software update groups and software updates. Monitoring > Deployments shows updates, task
# sequences and baselines from other queries of the same view (93218e21, e6a632fa in MonitoringNode.xml), and the
# console doesn't load an extension's menu on those (1.4.0.68 to .70). Each node: the group's FeatureType pattern
# ('' for none: an update tab's rows are assignments, without FeatureType), then its items. Each copy's group has its
# own NamespaceGuid.
$expectedDeploymentMenus = [ordered]@{
    'd1621955-48ad-4bba-9c85-95f74c0c6538' = '^(1|2)$', "Deployment Status|Why Isn't It Installed?|Retry Failed Devices|Copy Failed Devices|Error Lookup...|Layer8 Settings..."
    '172d85e7-bb7a-4479-a6a2-768f175b75cb' = '', 'Deployment Status|Error Lookup...|Layer8 Settings...'
    '16d43bdd-43fa-491d-9d5f-ffca03b1aaba' = '', 'Deployment Status|Retry Failed Devices|Copy Failed Devices|Re-evaluate Non-compliant Devices|Error Lookup...|Layer8 Settings...'
    'aa1cf6ab-d613-466d-a6f5-63c55370ee0a' = '', 'Deployment Status|Retry Failed Devices|Copy Failed Devices|Error Lookup...|Layer8 Settings...'
    'eaf4069d-1bf5-4a5e-ba8c-64c79a825d4b' = '', 'Deployment Status|Retry Failed Devices|Copy Failed Devices|Error Lookup...|Layer8 Settings...'
}

# A menu file's entries as $expectedMenus writes them.
function Get-MenuOutline([Xml.XmlDocument]$Xml) {
    foreach ($action in @($Xml.DocumentElement.SelectNodes('ActionGroups//ActionDescription'))) {
        $groups = @()
        $node = $action.ParentNode.ParentNode
        while ($node -is [Xml.XmlElement] -and -not [object]::ReferenceEquals($node, $Xml.DocumentElement)) {
            $groups = @($node.GetAttribute('DisplayName')) + $groups
            $node = $node.ParentNode.ParentNode
        }
        $name = switch ($action.GetAttribute('Class')) {
            'Separator' { '----' }
            'None' { '(a nameless placeholder)' }
            default { $action.GetAttribute('DisplayName') }
        }
        (@($groups) + $name) -join ' > '
    }
}

# Every item inside a Layer8 menu has an icon of its own (1.9.0), and the icon it names is in Layer8.dll. The Layer8
# menu itself, and Layer8's items directly in the console's own menus, keep the L8 plate ("tools").
function Get-MenuIconProblems([Xml.XmlNode]$Menu, [string]$FileName, $IconNames, $Seen) {
    $used = @{}
    foreach ($action in @($Menu.SelectNodes('ActionGroups/ActionDescription'))) {
        if ($action.GetAttribute('Class') -in 'Separator', 'None') { continue }
        $item = $action.GetAttribute('DisplayName')
        $node = $action.SelectSingleNode('ImagesDescription/ImageResourceName')
        $icon = if ($node) { $node.InnerText } else { '' }
        # The Software Library files have a Layer8 menu inside a Layer8 ribbon group: both are the Layer8 menu.
        if ($item -cne 'Layer8') {
            if (-not $icon) { "$FileName`: $item has no icon" }
            elseif ($icon -eq 'tools') { "$FileName`: $item has the L8 plate, not its own icon" }
            elseif ($used.ContainsKey($icon)) { "$FileName`: $item has the same icon as $($used[$icon])" }
            if ($icon) { $used[$icon] = $item }
            # The same action looks the same on every menu. A group and an item can share a name.
            $key = "$($action.GetAttribute('Class') -eq 'Group')|$($item.TrimEnd('.'))"
            if ($Seen.ContainsKey($key) -and $Seen[$key] -cne $icon) { "$FileName`: $item is $icon here, $($Seen[$key]) on another menu" }
            $Seen[$key] = $icon
        }
        if ($icon -and $IconNames -cnotcontains $icon) { "$FileName`: $item names $icon, which isn't in Layer8.dll" }
        Get-MenuIconProblems $action $FileName $IconNames $Seen
    }
}

function Test-MenuIcons($Cab, $MenuFiles) {
    # Read from the bytes, so the DLL isn't locked or loaded; only the names are read, not the icons.
    $assembly = [Reflection.Assembly]::ReflectionOnlyLoad([IO.File]::ReadAllBytes((Join-Path $Cab.Folder 'Layer8.dll')))
    $stream = $assembly.GetManifestResourceStream('Layer8.Properties.Resources.resources')
    if (-not $stream) { Add-Result FAIL 'Menu icons' 'Layer8.dll has no Layer8.Properties.Resources.resources'; return }
    $reader = New-Object Resources.ResourceReader $stream
    try {
        $iconNames = @()
        $entries = $reader.GetEnumerator()
        while ($entries.MoveNext()) { $iconNames += [string]$entries.Key }
    }
    finally { $reader.Close() }

    $seen = @{}
    $problems = @(foreach ($file in $MenuFiles) {
        $xml = New-Object Xml.XmlDocument
        $xml.Load((Join-Path $Cab.Folder $file.Name))
        Get-MenuIconProblems $xml.DocumentElement $file.Name $iconNames $seen
    })
    if ($problems) { Add-Result FAIL 'Menu icons' ("{0}: {1}" -f $problems.Count, (($problems | Select-Object -First 5) -join '; ')) }
    else { Add-Result PASS 'Menu icons' "$($seen.Count) items and groups, each with its own icon from Layer8.dll, the same on every menu" }

    # The icons are Microsoft's, under the MIT license, which has to travel with them.
    if (@($assembly.GetManifestResourceNames()) -ccontains 'Layer8.Resources.Menu.LICENSE.txt') { Add-Result PASS 'Menu icons license' 'in Layer8.dll' }
    else { Add-Result FAIL 'Menu icons license' 'Layer8.Resources.Menu.LICENSE.txt is not in Layer8.dll' }
}

function Test-Menus {
    $cab = Get-BuiltCab
    $menuFiles = @(Get-ManifestFiles $cab.Manifest | Where-Object Kind -eq 'Menu')
    Test-MenuIcons $cab $menuFiles
    $outlines = [ordered]@{}
    foreach ($menu in $expectedMenus.Keys) {
        # The build names each console node's copy after the node (Layer8Devices.3fd01cd1.xml); a file on one node
        # keeps its own name.
        $copies = @($menuFiles | Where-Object { $_.Name -match ('^{0}(\.[0-9a-f]{{8}})?\.xml$' -f $menu) })
        if (-not $copies) { Add-Result FAIL "$menu menu" 'not in the cab'; continue }
        $expected = @($expectedMenus[$menu] -split "`r?`n" | Where-Object { $_ })
        foreach ($copy in $copies) {
            $xml = New-Object Xml.XmlDocument
            $xml.Load((Join-Path $cab.Folder $copy.Name))
            $actual = @(Get-MenuOutline $xml)
            $outlines[$copy.Name] = $actual

            $first = -1
            for ($i = 0; $i -lt [Math]::Max($expected.Count, $actual.Count); $i++) {
                if ($expected[$i] -cne $actual[$i]) { $first = $i; break }
            }
            if ($first -lt 0) {
                $groups = @($actual | Where-Object { $line = $_; @($actual | Where-Object { $_.StartsWith("$line > ") }).Count -gt 0 })
                $items = @($actual | Where-Object { $_ -notmatch '(^|> )----$' -and $groups -notcontains $_ })
                Add-Result PASS "$($copy.Name) layout" "$($items.Count) items in $($groups.Count) groups, in the expected order"
            }
            else {
                $show = { param($line) if ($null -eq $line) { '(nothing)' } else { "'$line'" } }
                Add-Result FAIL "$($copy.Name) layout" ("entry {0}: expected {1}, found {2} ({3} entries expected, {4} found)" -f ($first + 1), (& $show $expected[$first]), (& $show $actual[$first]), $expected.Count, $actual.Count)
            }

            # Each copy's entries belong to the node it's deployed to: a copy made by hand can keep the other's GUID.
            $wrongNode = @($xml.SelectNodes('//ActionDescription[@NodeInConsole]') | Where-Object { $_.GetAttribute('NodeInConsole') -ne $copy.Node } | ForEach-Object { $_.GetAttribute('DisplayName') })
            if ($wrongNode) { Add-Result FAIL "$($copy.Name) console node" ("{0} entries name another node than {1}: {2}" -f $wrongNode.Count, $copy.Node, (($wrongNode | Select-Object -First 3) -join ', ')) }
            else { Add-Result PASS "$($copy.Name) console node" "every entry names $($copy.Node)" }
        }
    }

    # The deployment menu on each Monitoring > Deployments node, with that node's kinds and items.
    $deploymentCopies = @($menuFiles | Where-Object { $_.Name -match '^Layer8MonitoringDeploymentsRetry(\.[0-9a-f]{8})?\.xml$' })
    $deploymentNamespaces = @{}
    foreach ($node in $expectedDeploymentMenus.Keys) {
        $pattern, $items = $expectedDeploymentMenus[$node]
        $copy = @($deploymentCopies | Where-Object Node -eq $node)[0]
        if (-not $copy) { Add-Result FAIL "Deployment menu on $node" 'not in the cab'; continue }
        $xml = New-Object Xml.XmlDocument
        $xml.Load((Join-Path $cab.Folder $copy.Name))
        $actualPattern = "$($xml.DocumentElement.SelectSingleNode('MatchPattern').InnerText)"
        $actual = (@(Get-MenuOutline $xml) -join '|')
        $wrongNode = @($xml.SelectNodes('//ActionDescription[@NodeInConsole]') | Where-Object { $_.GetAttribute('NodeInConsole') -ne $node })
        $problems = @()
        if ($actualPattern -cne $pattern) { $problems += "matches '$actualPattern', expected '$pattern'" }
        if ($actual -cne $items) { $problems += "items $actual, expected $items" }
        if ($wrongNode) { $problems += "$($wrongNode.Count) entries name another node" }
        $namespace = $xml.DocumentElement.GetAttribute('NamespaceGuid')
        if ($deploymentNamespaces.ContainsKey($namespace)) { $problems += "its NamespaceGuid $namespace is also the group's on $($deploymentNamespaces[$namespace])" }
        else { $deploymentNamespaces[$namespace] = $node }
        if ($problems) { Add-Result FAIL "Deployment menu on $node" ($problems -join '; ') }
        else { Add-Result PASS "Deployment menu on $node" "FeatureType $(if ($pattern) { $pattern } else { 'any' }), $(($items -split '\|').Count) items, every entry on its node, its own NamespaceGuid" }
    }

    # A group on both menus offers the same items in the same order, apart from $oneMenuOnly.
    $device = @($outlines.Keys | Where-Object { $_ -like 'Layer8Devices*' })[0]
    $collection = @($outlines.Keys | Where-Object { $_ -like 'Layer8Collections*' })[0]
    if (-not $device -or -not $collection) { return }
    $groupsOf = { param($lines) @($lines | Where-Object { $_ -like '* > *' } | ForEach-Object { ($_ -split ' > ')[0] } | Select-Object -Unique) }
    $collectionGroups = & $groupsOf $outlines[$collection]
    $shared = @(& $groupsOf $outlines[$device] | Where-Object { $collectionGroups -contains $_ })
    $itemsIn = { param($lines, $group) @($lines | Where-Object { $_.StartsWith("$group > ") } | ForEach-Object { $_.Substring($group.Length + 3) } | Where-Object { $oneMenuOnly -notcontains $_ }) }
    $differences = @(foreach ($group in $shared) {
        $onDevices = & $itemsIn $outlines[$device] $group
        $onCollections = & $itemsIn $outlines[$collection] $group
        if (($onDevices -join '|') -cne ($onCollections -join '|')) {
            $devicesOnly = @($onDevices | Where-Object { $onCollections -notcontains $_ })
            $collectionsOnly = @($onCollections | Where-Object { $onDevices -notcontains $_ })
            $sides = @()
            if ($devicesOnly) { $sides += "only on devices: $($devicesOnly -join ', ')" }
            if ($collectionsOnly) { $sides += "only on collections: $($collectionsOnly -join ', ')" }
            if ($sides) { "$group`: $($sides -join ', ')" }
            else { "$group`: the same items in a different order" }
        }
    })
    if ($differences) { Add-Result FAIL 'Device and collection menus agree' ($differences -join '; ') }
    else { Add-Result PASS 'Device and collection menus agree' ("{0}: the same items in the same order, apart from {1}" -f ($shared -join ', '), ($oneMenuOnly -join ' and ')) }
}

# --- Library --------------------------------------------------------------------------------------------------------

# Layer8's DLLs reference the console's own (the wizard pages' and dialogs' base classes, the SMS Provider's
# classes), which are in the console's bin folder, not next to Layer8's. The 32-bit jobs register this first.
$resolverSource = @'
using System;
using System.IO;
using System.Reflection;
public static class Layer8RegressionResolver
{
    static string[] folders;
    public static void Register(string[] searchFolders)
    {
        folders = searchFolders;
        AppDomain.CurrentDomain.AssemblyResolve += Resolve;
    }
    static Assembly Resolve(object sender, ResolveEventArgs e)
    {
        string name = new AssemblyName(e.Name).Name;
        foreach (string folder in folders)
        {
            string path = Path.Combine(folder, name + ".dll");
            if (File.Exists(path)) return Assembly.LoadFrom(path);
        }
        return null;
    }
}
'@

# Runs in a 32-bit PowerShell job: Layer8's DLLs are built for x86, like the console. It returns its checks as objects.
$libraryChecks = {
    param([string]$BuildDir, [string]$ConsoleBin, [string]$Catalog, [string]$Work, [string]$ResolverSource)
    $ErrorActionPreference = 'Stop'
    $out = New-Object System.Collections.Generic.List[object]
    function Add-Check([string]$Result, [string]$Check, [string]$Detail = '') { $out.Add([pscustomobject]@{ Result = $Result; Check = $Check; Detail = $Detail }) }
    # What a method called by reflection threw, without the wrappers reflection and PowerShell put round it.
    function Get-Message($Exception) {
        while ($Exception.InnerException -and ($Exception -is [Management.Automation.MethodInvocationException] -or $Exception -is [Reflection.TargetInvocationException])) { $Exception = $Exception.InnerException }
        $Exception.Message
    }
    function Test-Text([string]$Check, [string]$Actual, [string]$Expected) {
        if (-not $Actual) { Add-Check FAIL $Check "expected '$Expected', got nothing (for a refusal: it was accepted)" }
        elseif ($Actual -like "*$Expected*") { Add-Check PASS $Check $Actual }
        else { Add-Check FAIL $Check "expected '$Expected', got '$Actual'" }
    }

    try {
        if ([IntPtr]::Size -ne 4) { throw 'this has to run in 32-bit PowerShell' }
        Add-Type -TypeDefinition $ResolverSource
        [Layer8RegressionResolver]::Register([string[]]@($BuildDir, $ConsoleBin))
        $flags = [Reflection.BindingFlags]'Static, Public, NonPublic'
        $device = [Reflection.Assembly]::LoadFrom((Join-Path $BuildDir 'Layer8.Device.dll'))
        $driver = [Reflection.Assembly]::LoadFrom((Join-Path $BuildDir 'Layer8.DriverManager.dll'))
        function Get-Method($Type, [string]$Name) {
            $method = $Type.GetMethod($Name, $flags)
            if (-not $method) { throw "$($Type.FullName).$Name isn't there (renamed?)" }
            $method
        }

        # Error Lookup: a code however it was copied (the Error Lookup row in STATUS.md).
        $codes = $device.GetType('Layer8.Device.ErrorCodes', $true)
        $tryParse = Get-Method $codes 'TryParse'
        $describe = Get-Method $codes 'Describe'
        $formatAndDescribe = Get-Method $codes 'FormatAndDescribe'
        $code = [Convert]::ToUInt32('87D00668', 16)
        $signed = [BitConverter]::ToInt32([BitConverter]::GetBytes($code), 0)
        $cases = @(
            @('0x87D00668', $code, 'hex'),
            @('87D00668', $code, 'bare hex'),
            @([string]$signed, $code, 'a signed HRESULT'),
            @([string]$code, $code, 'decimal'),
            @('1603', [uint32]1603, 'an installer code'),
            @(' 0x643 ', [uint32]1603, 'hex with spaces round it'),
            @('not a code', $null, 'junk text'),
            @('', $null, 'nothing')
        )
        foreach ($case in $cases) {
            [object[]]$arguments = @($case[0], [uint32]0)
            $parsed = $tryParse.Invoke($null, $arguments)
            $label = "Error Lookup reads $($case[2]) ('$($case[0])')"
            if ($null -eq $case[1]) {
                if ($parsed) { Add-Check FAIL $label ('took it as 0x{0:X8}' -f $arguments[1]) } else { Add-Check PASS $label 'not a code' }
            }
            elseif ($parsed -and [uint32]$arguments[1] -eq $case[1]) { Add-Check PASS $label ('0x{0:X8}' -f $arguments[1]) }
            else {
                $got = 'not a code'
                if ($parsed) { $got = '0x{0:X8}' -f $arguments[1] }
                Add-Check FAIL $label ('expected 0x{0:X8}, got {1}' -f $case[1], $got)
            }
        }
        # 0x87D00668's text is only in the console's catalog (not in Layer8's own list, and Windows has none).
        Test-Text 'Error text from the console''s catalog (0x87D00668)' ($describe.Invoke($null, @([Convert]::ToUInt32('87D00668', 16)))) 'still detected as actionable after apply'
        Test-Text 'Error text for a Windows Update code (0x80240022)' ($describe.Invoke($null, @([Convert]::ToUInt32('80240022', 16)))) 'Operation failed for all the updates'
        Test-Text 'Error text for an application code (0x87D00324)' ($describe.Invoke($null, @([Convert]::ToUInt32('87D00324', 16)))) 'not detected after installation completed'
        # As Copy Failed Devices and Install Application show it.
        $copied = $formatAndDescribe.Invoke($null, @([uint32]1603))
        if ($copied -eq '1603 (0x643): Fatal error during installation') { Add-Check PASS 'An installer code as the lists show it' $copied }
        else { Add-Check FAIL 'An installer code as the lists show it' "expected '1603 (0x643): Fatal error during installation', got '$copied'" }

        # The signature check on downloaded HP SoftPaqs and Lenovo packs, on a file Microsoft signed.
        $authenticode = $driver.GetType('Layer8.DriverManager.Authenticode', $true)
        $require = Get-Method $authenticode 'RequireSignedBy'
        $lenovoSigner = $authenticode.GetField('LenovoSigner', $flags).GetValue($null)
        $hpSigner = $authenticode.GetField('HPSigner', $flags).GetValue($null)
        function Test-Signed([string]$Path, $Signer, [string]$Vendor) {
            # Every parameter, the optional refusal text too: reflection doesn't fill in defaults.
            try { [void]$require.Invoke($null, @($Path, $Signer, $Vendor, 'run it')); $null } catch { Get-Message $_.Exception }
        }
        $signedFile = Join-Path $ConsoleBin 'Microsoft.ConfigurationManagement.exe'
        $signature = Get-AuthenticodeSignature -LiteralPath $signedFile
        if ($signature.Status -ne 'Valid' -or $signature.SignatureType -ne 'Authenticode') {
            Add-Check SKIP 'Download signature check' "$signedFile has no signature of its own to test with"
        }
        else {
            $problem = Test-Signed $signedFile ([regex]'^Microsoft Corporation$') 'Microsoft'
            if ($null -eq $problem) { Add-Check PASS 'Download signature check: the right signer passes' 'Microsoft.ConfigurationManagement.exe, signed by Microsoft' }
            else { Add-Check FAIL 'Download signature check: the right signer passes' $problem }
            Test-Text 'Download signature check: another signer is refused (Lenovo)' (Test-Signed $signedFile $lenovoSigner 'Lenovo') 'is signed by "Microsoft Corporation", not Lenovo'
            Test-Text 'Download signature check: another signer is refused (HP)' (Test-Signed $signedFile $hpSigner 'HP') 'not HP'
            # One byte changed in the middle, well clear of the signature at the end of the file.
            $bytes = [IO.File]::ReadAllBytes($signedFile)
            $middle = [int]($bytes.Length / 2)
            $bytes[$middle] = [byte]($bytes[$middle] -bxor 0xFF)
            $changed = Join-Path $Work 'changed.exe'
            [IO.File]::WriteAllBytes($changed, $bytes)
            Test-Text 'Download signature check: a changed file is refused' (Test-Signed $changed $lenovoSigner 'Lenovo') "isn't validly signed (WinVerifyTrust 0x"
            Test-Text 'Download signature check: an unsigned file is refused' (Test-Signed (Join-Path $BuildDir 'Layer8.IniFileParser.dll') $lenovoSigner 'Lenovo') "isn't validly signed"
        }

        # Signer names (finding 34): the vendor's own names in full, not anything that starts like one.
        $dellSignerName = $authenticode.GetField('DellSigner', $flags).GetValue($null)
        foreach ($case in @(
                @($dellSignerName, 'Dell Technologies Inc.', $true), @($dellSignerName, 'Dell Inc', $true), @($dellSignerName, 'Dell Inc.', $true),
                @($dellSignerName, 'Dell Parts LLC', $false), @($dellSignerName, 'Dell Inc Fake', $false), @($dellSignerName, "Dell Inc`n", $false),
                @($hpSigner, 'HP Inc.', $true), @($hpSigner, 'Hewlett-Packard Company', $true),
                @($hpSigner, 'HP Development Company Fake', $false), @($hpSigner, 'Hewlett Packard Fan Club', $false),
                @($lenovoSigner, 'Lenovo', $true), @($lenovoSigner, 'Lenovo (United States) Inc.', $true),
                @($lenovoSigner, 'Lenovo Fans Ltd', $false), @($lenovoSigner, 'LenovoX', $false))) {
            $label = "Signer name: '$($case[1] -replace "`n", '\n')' $(if ($case[2]) { 'passes' } else { 'is refused' })"
            if ($case[0].IsMatch($case[1]) -eq $case[2]) { Add-Check PASS $label '' } else { Add-Check FAIL $label "IsMatch gave $(-not $case[2])" }
        }

        # Revocation (finding 33): checked over the whole chain. Only "couldn't find out" falls back to no revocation
        # check (logged); revoked never does. The Microsoft-signed file above passed with revocation on.
        $revocationUnknown = Get-Method $authenticode 'RevocationUnknown'
        foreach ($case in @(
                @('800B010E', $true, 'CERT_E_REVOCATION_FAILURE'), @('80092013', $true, 'CRYPT_E_REVOCATION_OFFLINE'),
                @('80092012', $true, 'CRYPT_E_NO_REVOCATION_CHECK'), @('800B010C', $false, 'CERT_E_REVOKED'),
                @('800B0100', $false, 'TRUST_E_NOSIGNATURE'), @('00000000', $false, 'valid'))) {
            $code = [BitConverter]::ToInt32([BitConverter]::GetBytes([Convert]::ToUInt32($case[0], 16)), 0)
            $label = "Revocation: $($case[2]) counts as $(if ($case[1]) { 'couldn''t check' } else { 'an answer' })"
            $got = $revocationUnknown.Invoke($null, @($code))
            if ($got -eq $case[1]) { Add-Check PASS $label "0x$($case[0])" } else { Add-Check FAIL $label "expected $($case[1]), got $got" }
        }

        # Lenovo's catalog: signed by Lenovo as a whole, or not used (the Lenovo row in STATUS.md).
        if (-not $Catalog -or -not (Test-Path -LiteralPath $Catalog)) {
            Add-Check SKIP 'Lenovo catalog checks' "no copy at $Catalog`: open the Lenovo Driver Pack wizard once, or pass -LenovoCatalog"
        }
        else {
            $page = $driver.GetType('Layer8.DriverManager.LenovoDriverPackGeneralPage', $true)
            $load = Get-Method $page 'LoadCatalog'
            function Test-Catalog([string]$Path) { try { [void]$load.Invoke($null, @($Path)); $null } catch { Get-Message $_.Exception } }

            $raw = [IO.File]::ReadAllBytes($Catalog)
            $bom = $raw.Length -ge 3 -and $raw[0] -eq 0xEF -and $raw[1] -eq 0xBB -and $raw[2] -eq 0xBF
            $skip = 0
            if ($bom) { $skip = 3 }
            $text = [Text.Encoding]::UTF8.GetString($raw, $skip, $raw.Length - $skip)
            $encoding = New-Object Text.UTF8Encoding($bom)
            function Save-Variant([string]$Name, [string]$Content) { $path = Join-Path $Work $Name; [IO.File]::WriteAllText($path, $Content, $encoding); $path }
            function Test-Refused([string]$Check, [string]$Content, [string]$Expected) {
                if ($Content -ceq $text) { Add-Check SKIP $Check 'couldn''t make the change: the catalog''s layout is different'; return }
                Test-Text $Check (Test-Catalog (Save-Variant (($Check -replace '\W', '') + '.xml') $Content)) $Expected
            }

            $problem = Test-Catalog $Catalog
            $copyDate = (Get-Item -LiteralPath $Catalog).LastWriteTime.ToString('g')
            if ($null -eq $problem) { Add-Check PASS 'Lenovo catalog: Lenovo''s copy passes' "downloaded $copyDate" }
            else { Add-Check FAIL 'Lenovo catalog: Lenovo''s copy passes' "$problem (downloaded $copyDate)" }

            # Every pack needs a SHA-256 in the catalog now (finding 35): one without is refused before it runs.
            $crcs = @([regex]::Matches($text, '<SCCM\b[^>]*\bcrc="([^"]*)"') | ForEach-Object { $_.Groups[1].Value })
            $packs = [regex]::Matches($text, '<SCCM\b').Count
            $short = @($crcs | Where-Object { $_ -notmatch '^[0-9A-Fa-f]{64}$' }).Count
            if ($packs -gt 0 -and $crcs.Count -eq $packs -and $short -eq 0) { Add-Check PASS 'Lenovo catalog: every pack has a SHA-256' "$packs packs" }
            else { Add-Check FAIL 'Lenovo catalog: every pack has a SHA-256' "$packs packs, $($crcs.Count) with a crc, $short of those not 64 hex digits: those packs would be refused" }

            $link = ([regex]'(<SCCM\b[^>]*>)https://download\.lenovo\.com/').Replace($text, '${1}https://download.example.com/', 1)
            Test-Refused 'Lenovo catalog: a changed download link is refused' $link 'has been changed since Lenovo signed it'
            $hash = ([regex]'(<SCCM\b[^>]*\bcrc=")([0-9a-fA-F])').Replace($text, [Text.RegularExpressions.MatchEvaluator]{
                param($match)
                $digit = '0'
                if ($match.Groups[2].Value -eq '0') { $digit = '1' }
                $match.Groups[1].Value + $digit
            }, 1)
            Test-Refused 'Lenovo catalog: a changed hash is refused' $hash 'has been changed since Lenovo signed it'
            $spaced = $text
            $firstModel = $text.IndexOf('<Model ')
            if ($firstModel -ge 0) { $spaced = $text.Insert($firstModel, ' ') }
            Test-Refused 'Lenovo catalog: extra white space is refused' $spaced 'has been changed since Lenovo signed it'
            $unsigned = ([regex]'<Signature\b[\s\S]*?</Signature>').Replace($text, '', 1)
            Test-Refused 'Lenovo catalog: no signature is refused' $unsigned "isn't signed"

            # Signed again with a certificate made here and kept in memory only: one named Lenovo that Windows doesn't
            # trust, and one from another company.
            function Save-Resigned([string]$Name, [string]$Subject) {
                Add-Type -AssemblyName System.Security
                $document = New-Object Xml.XmlDocument
                $document.PreserveWhitespace = $true
                $document.LoadXml($unsigned)
                $key = [Security.Cryptography.RSACng]::new(2048)
                $request = [Security.Cryptography.X509Certificates.CertificateRequest]::new($Subject, $key, [Security.Cryptography.HashAlgorithmName]::SHA256, [Security.Cryptography.RSASignaturePadding]::Pkcs1)
                $usage = New-Object Security.Cryptography.OidCollection
                [void]$usage.Add([Security.Cryptography.Oid]::new('1.3.6.1.5.5.7.3.3'))
                $request.CertificateExtensions.Add([Security.Cryptography.X509Certificates.X509EnhancedKeyUsageExtension]::new($usage, $false))
                $certificate = $request.CreateSelfSigned([DateTimeOffset]::Now.AddDays(-1), [DateTimeOffset]::Now.AddDays(1))
                $signedXml = [Security.Cryptography.Xml.SignedXml]::new($document)
                $signedXml.SigningKey = $key
                $signedXml.SignedInfo.SignatureMethod = 'http://www.w3.org/2001/04/xmldsig-more#rsa-sha256'
                $reference = [Security.Cryptography.Xml.Reference]::new('')
                $reference.DigestMethod = 'http://www.w3.org/2001/04/xmlenc#sha256'
                $reference.AddTransform([Security.Cryptography.Xml.XmlDsigEnvelopedSignatureTransform]::new())
                $signedXml.AddReference($reference)
                $keyInfo = [Security.Cryptography.Xml.KeyInfo]::new()
                $keyInfo.AddClause([Security.Cryptography.Xml.KeyInfoX509Data]::new([Security.Cryptography.X509Certificates.X509Certificate]$certificate))
                $signedXml.KeyInfo = $keyInfo
                $signedXml.ComputeSignature()
                [void]$document.DocumentElement.AppendChild($document.ImportNode($signedXml.GetXml(), $true))
                $path = Join-Path $Work $Name
                $document.Save($path)
                $path
            }
            foreach ($resign in @(
                    @('Lenovo catalog: a forged Lenovo certificate is refused', 'CN=Lenovo', "certificate Windows doesn't trust"),
                    @('Lenovo catalog: another company''s signature is refused', 'CN=Contoso Ltd', 'is signed by "Contoso Ltd", not Lenovo'))) {
                # Without Lenovo's signature taken off first, the copy would carry two and fail for that instead.
                if ($unsigned -ceq $text) { Add-Check SKIP $resign[0] 'couldn''t take Lenovo''s signature off: the catalog''s layout is different'; continue }
                try { $path = Save-Resigned (($resign[0] -replace '\W', '') + '.xml') $resign[1] }
                catch { Add-Check SKIP $resign[0] "couldn't sign the test copy: $(Get-Message $_.Exception)"; continue }
                Test-Text $resign[0] (Test-Catalog $path) $resign[2]
            }
        }

        # The checks behind every delete or write whose path comes from a device, a vendor's catalog or a setting
        # (the deletes and overwrites scan, 1.1.1.20): Client Cache, Driver Grabber, the driver packs, legacy packages.
        $layer8 = [Reflection.Assembly]::LoadFrom((Join-Path $BuildDir 'Layer8.dll'))
        $utility = $layer8.GetType('Layer8.Utility', $true)
        function Test-Same([string]$Check, $Expected, $Actual) {
            if ("$Expected" -ceq "$Actual") { Add-Check PASS $Check $(if ($null -eq $Actual) { '(none)' } else { "$Actual" }) }
            else { Add-Check FAIL $Check "expected '$Expected', got '$Actual'" }
        }

        $isInside = Get-Method $utility 'IsInside'
        foreach ($case in @(
                @('C:\Windows\ccmcache', 'C:\Windows\ccmcache\1a', $false, $true, 'a folder in it'),
                @('C:\Windows\ccmcache', 'C:\Windows\ccmcache\', $false, $false, 'the folder itself'),
                @('C:\Windows\ccmcache', 'C:\Windows\ccmcache', $true, $true, 'the folder itself, when allowed'),
                @('C:\Windows\ccmcache', 'C:\Windows\ccmcache\..\System32', $false, $false, 'climbing out with ..'),
                @('C:\Windows\ccmcache', 'C:\Windows\ccmcacheOld\1a', $false, $false, 'a folder whose name starts the same'),
                @('\\CM01\Drivers', '\\cm01\drivers\Dell\Latitude', $false, $true, 'a share, in another case'),
                @('\\CM01\Drivers', 'D:\Drivers', $false, $false, 'another drive'),
                @('\\CM01\Drivers', 'Dell\Latitude', $false, $false, 'a relative path'),
                @('\\CM01\Drivers', 'C:\Bad:Name', $false, $false, 'a path Windows refuses'))) {
            Test-Same "Path check: $($case[4])" $case[3] $isInside.Invoke($null, [object[]]@($case[0], $case[1], $case[2]))
        }

        $safeName = Get-Method $utility 'SafeName'
        foreach ($case in @(
                @('Latitude 7450', 'Latitude 7450', 'a plain name stays'),
                @('..\..\Windows', '..-..-Windows', 'separators become dashes'),
                @('C:\Users\Public', 'C--Users-Public', 'a rooted name becomes one name'),
                @('..', '-', '".." becomes a dash'),
                @('EliteBook 840 G7 / 850 G7', 'EliteBook 840 G7 - 850 G7', 'a slash in a model name'),
                @('Name. ', 'Name', 'trailing dots and spaces go'),
                @($null, '-', 'nothing becomes a dash'))) {
            Test-Same "Folder name: $($case[2])" $case[1] $safeName.Invoke($null, [object[]]@($case[0]))
        }

        $plainFile = Get-Method $utility 'IsPlainFileName'
        foreach ($case in @(
                @('oem12.inf', $true, 'an INF name'),
                @('..\..\evil.dll', $false, 'a name with ..'),
                @('C:\Users\Public\x.bat', $false, 'a rooted name'),
                @('*.cat', $false, 'a wildcard'),
                @('..', $false, '".."'),
                @('', $false, 'nothing'))) {
            Test-Same "Plain file name: $($case[2])" $case[1] $plainFile.Invoke($null, [object[]]@($case[0]))
        }

        # Maintenance Windows tab's next start (audit U2): counted from the schedule's own start, last week of the month
        # works, hourly windows work, and a date already gone this month moves to the next one. "Now" is Monday
        # 2026-12-07 10:00.
        $nextStart = Get-Method ($device.GetType('Layer8.Device.PropertiesDialog.ResultMaintenanceWindowsControl', $true)) 'NextStart'
        $now = New-Object DateTime 2026, 12, 7, 10, 0, 0
        $none = [TimeSpan]::Zero
        foreach ($case in @(
                @('a one-off ahead', 1, '2026-12-10 02:00', $none, 0, 0, 0, 0, 0, '2026-12-10 02:00'),
                @('a one-off gone', 1, '2026-12-01 02:00', $none, 0, 0, 0, 0, 0, ''),
                @('every day', 2, '2026-12-01 02:00', [TimeSpan]::FromDays(1), 0, 0, 0, 0, 0, '2026-12-08 02:00'),
                @('every 4 hours', 2, '2026-12-07 00:00', [TimeSpan]::FromHours(4), 0, 0, 0, 0, 0, '2026-12-07 12:00'),
                @('every Sunday', 3, '2026-11-01 03:00', $none, 1, 1, 0, 0, 0, '2026-12-13 03:00'),
                @('every other Sunday', 3, '2026-11-08 03:00', $none, 1, 2, 0, 0, 0, '2026-12-20 03:00'),
                @('the last Saturday', 4, '2026-01-01 22:00', $none, 7, 0, 0, 0, 1, '2026-12-26 22:00'),
                @('the second Tuesday', 4, '2026-01-01 22:00', $none, 3, 0, 2, 0, 1, '2026-12-08 22:00'),
                @('the 5th, gone this month', 5, '2026-01-01 01:00', $none, 0, 0, 0, 5, 1, '2027-01-05 01:00'),
                @('the last day', 5, '2026-01-01 01:00', $none, 0, 0, 0, 0, 1, '2026-12-31 01:00'))) {
            $start = [DateTime]::ParseExact($case[2], 'yyyy-MM-dd HH:mm', [Globalization.CultureInfo]::InvariantCulture)
            $got = $nextStart.Invoke($null, [object[]]@([int]$case[1], $start, $now, [TimeSpan]$case[3], [int]$case[4], [int]$case[5], [int]$case[6], [int]$case[7], [int]$case[8]))
            $shown = if ($null -eq $got) { '' } else { ([DateTime]$got).ToString('yyyy-MM-dd HH:mm', [Globalization.CultureInfo]::InvariantCulture) }
            if ($shown -eq $case[9]) { Add-Check PASS "Maintenance window next start: $($case[0])" $(if ($shown) { $shown } else { 'none ahead' }) }
            else { Add-Check FAIL "Maintenance window next start: $($case[0])" "expected '$($case[9])', got '$shown'" }
        }

        # Send Message (finding 38): msg.exe reads a leading / as an option and a leading @ as a file to send.
        $messageProblem = Get-Method ($device.GetType('Layer8.Device.ClientActions', $true)) 'MessageProblem'
        foreach ($case in @(
                @('Restarting at 5 PM, save your work', $true, 'a plain message'), @('/V hello', $false, 'a message starting with /'),
                @('  @C:\notes.txt', $false, 'a message starting with @'), @('   ', $false, 'only spaces'), @(('x' * 256), $false, 'over 255 characters'))) {
            Test-Same "Send Message: $($case[2]) $(if ($case[1]) { 'is sent' } else { 'is refused' })" $case[1] ($null -eq $messageProblem.Invoke($null, [object[]]@($case[0])))
        }

        $cacheShare = Get-Method ($device.GetType('Layer8.Device.ClientActions', $true)) 'CacheItemShare'
        foreach ($case in @(
                @('C:\Windows\ccmcache', 'C:\Windows\ccmcache\1a', '\\DEV02\C$\Windows\ccmcache\1a', 'an item in the cache'),
                @('D:\ccmcache', 'D:\ccmcache\b', '\\DEV02\D$\ccmcache\b', 'a cache on another drive'),
                @('C:\Windows\ccmcache', 'C:', $null, 'a Location of C: is refused'),
                @('C:\Windows\ccmcache', 'C:\', $null, 'the root of C: is refused'),
                @('C:\Windows\ccmcache', 'C:\Windows\ccmcache', $null, 'the cache folder itself is refused'),
                @('C:\Windows\ccmcache', 'C:\Windows\ccmcache\1a\sub', $null, 'a folder two down is refused'),
                @('C:\Windows\ccmcache', 'C:\Windows\ccmcache\..\System32', $null, 'climbing out with .. is refused'),
                @('C:\', 'C:\Users', $null, 'a cache folder at the root of a drive is refused'),
                @('C:\Windows\ccmcache', '\\CM01\Share\x', $null, 'a share is refused'),
                @($null, 'C:\Windows\ccmcache\1a', $null, 'no cache folder: refused'))) {
            Test-Same "Client Cache delete: $($case[3])" $case[2] $cacheShare.Invoke($null, [object[]]@('DEV02', $case[0], $case[1]))
        }

        $package = $driver.GetType('Layer8.DriverManager.Package', $true)
        $targetProblem = Get-Method $package 'TargetProblem'
        Test-Same 'Legacy package folder: a folder of its own passes' $null $targetProblem.Invoke($null, [object[]]@('\\CM01\Legacy', '\\CM01\Drivers\Dell-Latitude-x64', '\\CM01\Legacy\Dell-Latitude-x64'))
        Test-Text 'Legacy package folder: the same as the source is refused' $targetProblem.Invoke($null, [object[]]@('\\CM01\Drivers', '\\CM01\Drivers\Dell-Latitude-x64', '\\CM01\Drivers\Dell-Latitude-x64')) 'overlap'
        Test-Text 'Legacy package folder: outside the setting is refused' $targetProblem.Invoke($null, [object[]]@('\\CM01\Legacy', '\\CM01\Drivers\x', '\\CM01\Other\x')) "isn't inside the package folder"
        $pack = [Activator]::CreateInstance($package, $true)
        $package.GetProperty('Vendor').SetValue($pack, 'Dell')
        $package.GetProperty('Model').GetSetMethod($true).Invoke($pack, [object[]]@('..\..\Windows')) | Out-Null
        Test-Same 'Driver pack folder: a catalog name with ..\ stays one folder' 'Dell\..-..-Windows\Windows 11' $package.GetMethod('GenerateModelFolderName').Invoke($pack, [object[]]@('Windows 11', 'True'))

        # The hash the driver importers compare: a file that changes size changes it, and it no longer goes through %TEMP%.
        # [string]: a cmdlet's output is a PSObject, and reflection's Invoke won't turn that into a string.
        [string]$hashFolder = Join-Path $Work 'hash'
        New-Item -ItemType Directory -Path $hashFolder | Out-Null
        [string]$hashFile = Join-Path $hashFolder 'driver.inf'
        $hash = Get-Method $utility 'CreateHashForFolder'
        Test-Same 'Folder hash: an empty folder has none' $null $hash.Invoke($null, [object[]]@($hashFolder))
        [IO.File]::WriteAllText($hashFile, 'DriverVer=1')
        [IO.File]::SetLastWriteTimeUtc($hashFile, [datetime]'2026-01-01')
        $first = $hash.Invoke($null, [object[]]@($hashFolder))
        [IO.File]::WriteAllText($hashFile, 'DriverVer=1.2')
        [IO.File]::SetLastWriteTimeUtc($hashFile, [datetime]'2026-01-01')
        $second = $hash.Invoke($null, [object[]]@($hashFolder))
        if ($first -and $second -and $first -ne $second) { Add-Check PASS 'Folder hash: a file that changed size changes it' "$($first.Substring(0, 12))... to $($second.Substring(0, 12))..." }
        else { Add-Check FAIL 'Folder hash: a file that changed size changes it' "the same hash before and after: $first" }
        [IO.File]::WriteAllText((Join-Path $hashFolder 'version.version'), '')
        Test-Same 'Folder hash: .version files are left out' $second $hash.Invoke($null, [object[]]@($hashFolder))

        # A pack that fails deletes its temp folder, but only inside the download folder's extract folder.
        $deleteTemp = Get-Method $utility 'DeleteTempFolder'
        [string]$extract = Join-Path $Work 'extract'
        [string]$inside = Join-Path $extract 'Dell-Latitude-Windows 11'
        [string]$outside = Join-Path $Work 'not-temp'
        New-Item -ItemType Directory -Path $inside, $outside | Out-Null
        [void]$deleteTemp.Invoke($null, [object[]]@($extract, $outside))
        if (Test-Path -LiteralPath $outside) { Add-Check PASS 'Temp cleanup: a folder outside the extract folder stays' $outside }
        else { Add-Check FAIL 'Temp cleanup: a folder outside the extract folder stays' "$outside was deleted" }
        [void]$deleteTemp.Invoke($null, [object[]]@($extract, $inside))
        if (-not (Test-Path -LiteralPath $inside)) { Add-Check PASS 'Temp cleanup: a pack''s temp folder goes' $inside }
        else { Add-Check FAIL 'Temp cleanup: a pack''s temp folder goes' "$inside is still there" }

        # A pack that succeeded deletes its download (1.2.0.38), but only inside the download folder, and keeps one in
        # use. DriverPackDownload.Delete is the part that logs nothing, so these leave no warnings for the Log section.
        $deleteDownload = Get-Method ($driver.GetType('Layer8.DriverManager.DriverPackDownload', $true)) 'Delete'
        [string]$downloads = Join-Path $Work 'downloads'
        [string]$packFile = Join-Path $downloads 'Latitude-3300-win11-A00.cab'
        [string]$elsewhere = Join-Path $outside 'Latitude-3300-win11-A00.cab'
        New-Item -ItemType Directory -Path $downloads | Out-Null
        [IO.File]::WriteAllBytes($packFile, (New-Object byte[] (2MB + 1)))
        [IO.File]::WriteAllText($elsewhere, 'pack')
        $callArgs = [object[]]@($downloads, $elsewhere, [long]0)
        $kept = $deleteDownload.Invoke($null, $callArgs)
        if ($kept -and (Test-Path -LiteralPath $elsewhere)) { Add-Check PASS 'Download cleanup: a file outside the download folder stays' $kept }
        else { Add-Check FAIL 'Download cleanup: a file outside the download folder stays' "kept: '$kept', still there: $(Test-Path -LiteralPath $elsewhere)" }
        $lock = [IO.File]::Open($packFile, 'Open', 'Read', 'None')
        try { $callArgs = [object[]]@($downloads, $packFile, [long]0); $kept = $deleteDownload.Invoke($null, $callArgs) } finally { $lock.Dispose() }
        if ($kept -and (Test-Path -LiteralPath $packFile)) { Add-Check PASS 'Download cleanup: a download in use is kept, with the reason' $kept }
        else { Add-Check FAIL 'Download cleanup: a download in use is kept, with the reason' "kept: '$kept', still there: $(Test-Path -LiteralPath $packFile)" }
        $callArgs = [object[]]@($downloads, $packFile, [long]0)
        $kept = $deleteDownload.Invoke($null, $callArgs)
        if ($null -eq $kept -and -not (Test-Path -LiteralPath $packFile) -and $callArgs[2] -eq 2) { Add-Check PASS 'Download cleanup: a finished pack''s download goes' "$($callArgs[2]) MB freed" }
        else { Add-Check FAIL 'Download cleanup: a finished pack''s download goes' "kept: '$kept', still there: $(Test-Path -LiteralPath $packFile), MB: $($callArgs[2])" }
        $callArgs = [object[]]@($downloads, $packFile, [long]0)
        $kept = $deleteDownload.Invoke($null, $callArgs)
        if ($null -eq $kept -and $callArgs[2] -eq -1) { Add-Check PASS 'Download cleanup: a download already gone is fine' 'nothing to delete' }
        else { Add-Check FAIL 'Download cleanup: a download already gone is fine' "kept: '$kept', MB: $($callArgs[2])" }

        # Two models can share one download (Lenovo's M70a, M90a and M90a Pro Gen 6 are one 2 GB file): it stays until
        # the run is done, then goes once, unless a pack that used it failed (1.2.0.39). Deletable decides and logs
        # nothing, so no made-up models reach the Layer8 log; the checks above cover the delete itself.
        $instance = [Reflection.BindingFlags]'Instance, Public, NonPublic'
        $runType = $driver.GetType('Layer8.DriverManager.DriverPackDownloads', $true)
        $run = [Activator]::CreateInstance($runType, $true)
        $imported = $runType.GetMethod('Imported', $instance)
        $failed = $runType.GetMethod('Failed', $instance)
        [string]$shared = Join-Path $downloads 'tc_m90a_gen6-m90a_pro_gen6-m70a_gen6_w11_24_25_202603.exe'
        [string]$retry = Join-Path $downloads 'Latitude-5x40-win11-A05.cab'
        [string]$own = Join-Path $downloads 'OptiPlex-7010-win11-A01.cab'
        [IO.File]::WriteAllText($shared, 'pack')
        [void]$imported.Invoke($run, [object[]]@($shared, 'M70a Gen 6'))
        if (Test-Path -LiteralPath $shared) { Add-Check PASS 'Shared download: still there after the first model''s import' $shared }
        else { Add-Check FAIL 'Shared download: still there after the first model''s import' "$shared was deleted" }
        [void]$imported.Invoke($run, [object[]]@($shared, 'M90a Gen 6'))
        [void]$imported.Invoke($run, [object[]]@($retry, 'Latitude 5440'))
        [void]$failed.Invoke($run, [object[]]@($retry, 'Latitude 5540'))
        [void]$imported.Invoke($run, [object[]]@($own, 'OptiPlex 7010'))
        $deletable = @($runType.GetMethod('Deletable', $instance).Invoke($run, $null))
        Test-Same 'Shared download: goes once, for both models' 'M70a Gen 6, M90a Gen 6' (@($deletable | Where-Object { $_.Key -eq $shared } | ForEach-Object { $_.Value }) -join ' | ')
        Test-Same 'Shared download: kept when a pack that used it failed' '' (@($deletable | Where-Object { $_.Key -eq $retry } | ForEach-Object { $_.Value }) -join ' | ')
        Test-Same 'Shared download: a download of its own still goes' 'OptiPlex 7010' (@($deletable | Where-Object { $_.Key -eq $own } | ForEach-Object { $_.Value }) -join ' | ')
        Remove-Item -LiteralPath $shared

        $csvField = Get-Method ($device.GetType('Layer8.Device.DeviceProgressDialog', $true)) 'CsvField'
        foreach ($case in @(
                @('=1+2', "'=1+2", 'a formula becomes text'),
                @('@SUM(A1)', "'@SUM(A1)", 'an @ formula becomes text'),
                @('-2+3', "'-2+3", 'a minus formula becomes text'),
                @('=HYPERLINK("x")', '"''=HYPERLINK(""x"")"', 'a formula with quotes'),
                @('-5', '-5', 'a negative number stays'),
                @('Notepad++', 'Notepad++', 'a plus at the end stays'),
                @('a,b', '"a,b"', 'a comma is quoted'))) {
            Test-Same "Export field: $($case[2])" $case[1] $csvField.Invoke($null, [object[]]@($case[0]))
        }

        # Secrets on the clipboard (the secrets pass, 1.1.2.23): a copied LAPS or BitLocker password carries the
        # formats that keep it out of clipboard history and the cloud clipboard, and BitLocker passwords are hidden.
        $secret = '111111-222222'
        $secretData = (Get-Method $utility 'SecretDataObject').Invoke($null, [object[]]@($secret))
        Test-Same 'Copied secret: the text is the secret' $secret $secretData.GetData('UnicodeText')
        foreach ($format in 'ExcludeClipboardContentFromMonitorProcessing', 'CanIncludeInClipboardHistory', 'CanUploadToCloudClipboard') {
            Test-Same "Copied secret: marked $format" $true $secretData.GetDataPresent($format)
        }
        foreach ($format in 'CanIncludeInClipboardHistory', 'CanUploadToCloudClipboard') {
            Test-Same "Copied secret: $format is 0 (no)" 0 ([BitConverter]::ToInt32($secretData.GetData($format).ToArray(), 0))
        }
        $mask = Get-Method ($device.GetType('Layer8.Device.BitLockerKeys+KeyDialog', $true)) 'Mask'
        $dots = ([string][char]0x25CF) * 6
        Test-Same 'BitLocker password hidden: digits become dots, the groups stay' "$dots-$dots" $mask.Invoke($null, [object[]]@($secret))

        # The security pass (1.1.2.24). WQL text, as every query with a name in it escapes it. The SMS Provider
        # side is checked in the Devices section, with the same escaping.
        $wqlText = Get-Method $utility 'WqlText'
        foreach ($case in @(
                @("O'Brien", "O\'Brien", 'a quote'),
                @('C:\Drivers', 'C:\\Drivers', 'a backslash'),
                @("x' OR Name LIKE '%", "x\' OR Name LIKE \'%", 'a name built to change the query'),
                @('Layer8_Test', 'Layer8_Test', 'an underscore stays as it is'))) {
            Test-Same "WQL text: $($case[2])" $case[1] $wqlText.Invoke($null, [object[]]@($case[0]))
        }
        Test-Same 'WQL text: nothing' '' $wqlText.Invoke($null, [object[]]@($null))
        $wqlLike = Get-Method $utility 'WqlEscapeString'
        foreach ($case in @(
                @('50%_[x]', '50[%][_][[]x]', 'wildcards and a bracket taken literally'),
                @("O'Brien\", "O\'Brien\\", 'a quote and a backslash'))) {
            Test-Same "WQL LIKE text: $($case[2])" $case[1] $wqlLike.Invoke($null, [object[]]@($case[0]))
        }

        # Device names before a \\name path or a WMI connection.
        $isComputer = Get-Method $utility 'IsComputerName'
        foreach ($case in @(
                @('DEV02', $true, 'a NetBIOS name'),
                @('dev02.lab.local', $true, 'an FQDN'),
                @('..\evil', $false, 'a name with ..\'),
                @('\\CM01\Share', $false, 'a share'),
                @('x64 Unknown Computer (x64 Unknown Computer)', $false, 'an unknown computer record'),
                @("DEV02`n", $false, 'a name with a newline after it'),
                @($null, $false, 'nothing'))) {
            Test-Same "Computer name: $($case[2])" $case[1] $isComputer.Invoke($null, [object[]]@($case[0]))
        }
        # Catalog download times in the registry (audit C2): round-trip format, old region-format values still read,
        # and anything unreadable means "long ago" (download again) instead of an error opening the HP wizard.
        $parseSaved = Get-Method $utility 'ParseSavedTime'
        $sample = New-Object DateTime 2026, 12, 6, 19, 30, 5
        Test-Same 'Saved time: round-trip format reads back' $sample ($parseSaved.Invoke($null, [object[]]@($sample.ToString('o', [Globalization.CultureInfo]::InvariantCulture))))
        Test-Same 'Saved time: the old region format still reads' $sample ($parseSaved.Invoke($null, [object[]]@($sample.ToString())))
        Test-Same 'Saved time: something unreadable is long ago' ([DateTime]::MinValue) ($parseSaved.Invoke($null, [object[]]@('31.31.2026 99:99')))

        # Driver Manager's folder checks (December 6, 2026): a folder that isn't there says so, not "Access denied".
        $folderProblem = Get-Method $utility 'FolderProblem'
        $missingFolder = [string](Join-Path $Work 'no-such-folder')
        Test-Text 'Driver folder check: a missing folder says it doesn''t exist' ($folderProblem.Invoke($null, [object[]]@('source folder', $missingFolder))) "The source folder $missingFolder doesn't exist or can't be reached"
        Test-Same 'Driver folder check: a folder you can write to passes' '' ($folderProblem.Invoke($null, [object[]]@('source folder', [string]$Work)))

        $getWmiScope = Get-Method $utility 'GetWMIScope'
        try { [void]$getWmiScope.Invoke($null, [object[]]@('..\..\evil', 'cimv2', $null, $null)); $refused = $null } catch { $refused = Get-Message $_.Exception }
        Test-Text 'WMI connection: a name that isn''t a computer name is refused' $refused "isn't a computer name"

        # LAPS and BitLocker: which of the computer objects found is the device.
        $matching = Get-Method ($device.GetType('Layer8.Device.BitLockerKeys', $true)) 'Matching'
        foreach ($case in @(
                @([string[]]@('DEV02$'), '0', 'one object'),
                @([string[]]@('DEV02-OLD$', 'DEV02$'), '1', 'the one whose account name is the name'),
                @([string[]]@('DEV02$', 'dev02$'), '0,1', 'two with the account name: both, so neither is shown'),
                @([string[]]@('PC1$', 'PC2$'), '0,1', 'two named it, neither by account: both, so neither is shown'),
                @([string[]]@(), '', 'none'))) {
            Test-Same "Computer object: $($case[2])" $case[1] (@($matching.Invoke($null, [object[]]@($case[0].PSObject.BaseObject, 'DEV02'))) -join ',')
        }

        # XML from vendors and devices: no DTDs.
        $loadXml = $utility.GetMethod('LoadXml', [Type[]]@([string]))
        [string]$plainXml = Join-Path $Work 'plain.xml'
        [IO.File]::WriteAllText($plainXml, '<Report><Check Description="x">Passed</Check></Report>')
        Test-Same 'XML: a plain file is read' 'Passed' ($loadXml.Invoke($null, [object[]]@($plainXml))).Value
        [string]$dtdXml = Join-Path $Work 'dtd.xml'
        [IO.File]::WriteAllText($dtdXml, '<?xml version="1.0"?><!DOCTYPE r [<!ENTITY e "expanded">]><r>&e;</r>')
        try { [void]$loadXml.Invoke($null, [object[]]@($dtdXml)); $refused = $null } catch { $refused = Get-Message $_.Exception }
        Test-Text 'XML: a file with a DTD is refused' $refused 'DTD'

        # The hash a Dell pack (and a Lenovo pack) has to match.
        $requireHash = Get-Method $authenticode 'RequireHash'
        function Test-Hash([string]$Path, [string]$Expected, [bool]$Required) {
            try { [void]$requireHash.Invoke($null, [object[]]@($Path, $Expected, 'Dell', $Required)); $null } catch { Get-Message $_.Exception }
        }
        # The MD5 a catalog could list, to show that even the right one is refused.
        function Get-Md5 {
            [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingBrokenHashAlgorithms', '', Justification = 'Computes the MD5 a catalog could list, to check that Layer8 refuses it.')]
            param([string]$Path)
            (Get-FileHash -LiteralPath $Path -Algorithm MD5).Hash
        }
        [string]$hashed = Join-Path $Work 'pack.cab'
        [IO.File]::WriteAllText($hashed, 'not really a pack')
        $sha256 = (Get-FileHash -LiteralPath $hashed -Algorithm SHA256).Hash
        Test-Same 'Pack hash: the right SHA-256 passes' $null (Test-Hash $hashed $sha256 $true)
        Test-Same 'Pack hash: the right SHA-256 passes, in lower case' $null (Test-Hash $hashed $sha256.ToLowerInvariant() $true)
        Test-Text 'Pack hash: the right MD5 is refused' (Test-Hash $hashed (Get-Md5 $hashed) $true) 'has no SHA-256'
        Test-Text 'Pack hash: another hash is refused' (Test-Hash $hashed ('0' * 64) $true) 'doesn''t match the hash in Dell''s catalog'
        Test-Text 'Pack hash: no hash, where one is needed, is refused' (Test-Hash $hashed '' $true) 'has no SHA-256'
        Test-Same 'Pack hash: no hash, where the signature checks it (Lenovo), passes' $null (Test-Hash $hashed '' $false)

        # The cab extract checks a cab's own signature first (1.2.0.33): expand.exe copies a file that isn't a cab
        # and exits 0, so a Dell .exe pack "extracted" to a folder holding only the .exe (November 29, 2026).
        $extractCab = Get-Method $utility 'ExtractCab'
        [string]$notCab = Join-Path $Work 'pack.exe'
        Copy-Item -LiteralPath (Join-Path ([Environment]::SystemDirectory) 'hostname.exe') -Destination $notCab
        [string]$notCabOut = Join-Path $Work 'not-a-cab'
        try { [void]$extractCab.Invoke($null, [object[]]@($notCab, $notCabOut, $true)); $refused = $null } catch { $refused = Get-Message $_.Exception }
        Test-Text 'Cab extract: a file that isn''t a cab is refused' $refused 'isn''t a cab file'
        Test-Same 'Cab extract: nothing comes out of it' 0 @(Get-ChildItem -LiteralPath $notCabOut -Recurse -File -ErrorAction SilentlyContinue).Count
        [string]$cabSource = Join-Path $Work 'in-a-cab.txt'
        [IO.File]::WriteAllText($cabSource, 'packed by makecab')
        [string]$realCab = Join-Path $Work 'real.cab'
        $null = & (Join-Path ([Environment]::SystemDirectory) 'makecab.exe') $cabSource $realCab
        [string]$realCabOut = Join-Path $Work 'real-cab'
        try { $cabFiles = @($extractCab.Invoke($null, [object[]]@($realCab, $realCabOut, $true))); $problem = $null } catch { $cabFiles = @(); $problem = Get-Message $_.Exception }
        if ($problem) { Add-Check FAIL 'Cab extract: a cab still extracts' $problem }
        else { Test-Same 'Cab extract: a cab still extracts' 'packed by makecab' ([IO.File]::ReadAllText([string]$cabFiles[0])) }

        # Dell's .exe packs are refused before their download, its .cab packs aren't (1.2.0.33).
        Add-Type -AssemblyName System.Xml.Linq
        $dellPackType = $driver.GetType('Layer8.DriverManager.DellDriverPackage', $true)
        function New-DellPack([string]$Format) {
            $formatAttribute = if ($Format) { " format=""$Format""" } else { '' }
            $node = [Xml.Linq.XElement]::Parse("<DriverPackage xmlns=""openmanage/cm/dm""$formatAttribute size=""1000"" dellVersion=""A01"" path=""FOLDER1/1/Made-Up-1.$Format""><SupportedSystems><Brand><Model name=""Made Up 1"" /></Brand></SupportedSystems><ImportantInfo URL=""https://example.invalid/"" /></DriverPackage>")
            [Activator]::CreateInstance($dellPackType, [object[]]@($node))
        }
        $unsupported = $dellPackType.GetProperty('Unsupported')
        Test-Same 'Dell pack: a .cab pack is downloaded' $null $unsupported.GetValue((New-DellPack 'cab'))
        # Since 1.4.0 the .exe packs are unpacked too: Dell's /s /e= after the catalog hash and Dell's signature.
        Test-Same 'Dell pack: an .exe pack is downloaded' $null $unsupported.GetValue((New-DellPack 'exe'))
        Test-Same 'Dell pack: an .exe pack is told it''s one' $true $dellPackType.GetProperty('IsExe').GetValue((New-DellPack 'exe'))
        Test-Text 'Dell pack: a pack of another format is refused' $unsupported.GetValue((New-DellPack 'zip')) 'Dell ships this pack as an .zip'
        Test-Text 'Dell pack: a pack with no format is refused' $unsupported.GetValue((New-DellPack '')) 'a file of no stated format'
        $dellExtract = Get-Method $dellPackType 'ExtractArguments'
        Test-Same 'Dell pack: the .exe is told to unpack, silently, into the folder' '/s /e="C:\Temp\extract\Dell-Made Up 1-Windows 11"' $dellExtract.Invoke($null, [object[]]@('C:\Temp\extract\Dell-Made Up 1-Windows 11\'))

        # HP's SoftPaq Wrapper unpacks with /s /e /f (its own usage text). Given the older -pdf -f -s -e, sp113140
        # and sp152173 ran, unpacked nothing and exited (November 29, 2026; 1.2.0.34).
        $hpExtract = Get-Method ($driver.GetType('Layer8.DriverManager.HPDriverPackage', $true)) 'ExtractArguments'
        Test-Same 'HP pack: the SoftPaq is told to unpack, silently, into the folder' '/s /e /f "C:\Temp\extract\HP-Made Up G2-Win11-x64"' $hpExtract.Invoke($null, [object[]]@('C:\Temp\extract\HP-Made Up G2-Win11-x64\'))

        # A vendor's pack runs from a copy in a new folder of its own under this user's temp folder (1.4.0), so a DLL
        # left beside the download can't load with it. The check sees the copy, and the folder is gone afterwards.
        $runCopy = Get-Method $authenticode 'RunCopy'
        [string]$plantedFolder = Join-Path $Work 'download'
        [void](New-Item -ItemType Directory -Path $plantedFolder -Force)
        [string]$plantedPack = Join-Path $plantedFolder 'pack.exe'
        Copy-Item -LiteralPath (Join-Path ([Environment]::SystemDirectory) 'hostname.exe') -Destination $plantedPack
        [IO.File]::WriteAllText((Join-Path $plantedFolder 'version.dll'), 'not a DLL: one planted beside the download')
        $script:checkedCopy = $null
        try {
            $exit = $runCopy.Invoke($null, [object[]]@($plantedPack, [Action[string]]{ param($copy) $script:checkedCopy = $copy }, '', $false, [TimeSpan]::FromMinutes(1)))
            $copyFolder = Split-Path -Parent $script:checkedCopy
            Test-Same 'Pack run: it runs from a copy, not the download' $true ($script:checkedCopy -ne $plantedPack -and (Split-Path -Leaf $script:checkedCopy) -eq 'pack.exe')
            Test-Same 'Pack run: the copy''s folder is new, under this user''s temp folder' $true ($copyFolder.StartsWith([IO.Path]::GetTempPath().TrimEnd('\'), [StringComparison]::OrdinalIgnoreCase) -and (Split-Path -Leaf $copyFolder) -like 'Layer8-run-*')
            Test-Same 'Pack run: the copy ran (exit code)' 0 $exit
            Test-Same 'Pack run: its folder is gone afterwards' $false (Test-Path -LiteralPath $copyFolder)
        }
        catch { Add-Check FAIL 'Pack run' "it threw: $(Get-Message $_.Exception)" }
        $script:checkedCopy = $null
        try { [void]$runCopy.Invoke($null, [object[]]@($plantedPack, [Action[string]]{ param($copy) $script:checkedCopy = $copy; throw 'refused by the check' }, '', $false, [TimeSpan]::FromMinutes(1))); $refused = $null } catch { $refused = Get-Message $_.Exception }
        Test-Text 'Pack run: a copy that fails its check doesn''t run' $refused 'refused by the check'
        if ($script:checkedCopy) { Test-Same 'Pack run: a refused copy''s folder is gone too' $false (Test-Path -LiteralPath (Split-Path -Parent $script:checkedCopy)) }

        # A pack is locked from its checks until it has run: still readable and runnable, not changeable.
        $lock = Get-Method $authenticode 'Lock'
        [string]$lockedExe = Join-Path $Work 'locked.exe'
        Copy-Item -LiteralPath (Join-Path ([Environment]::SystemDirectory) 'hostname.exe') -Destination $lockedExe
        $held = $lock.Invoke($null, [object[]]@($lockedExe))
        try {
            try { $writer = [IO.File]::Open($lockedExe, 'Open', 'Write', 'ReadWrite'); $writer.Dispose(); $opened = 'it opened for writing' } catch { $opened = $null }
            Test-Same 'Locked pack: it can''t be written' $null $opened
            try { [IO.File]::Move($lockedExe, (Join-Path $Work 'moved.exe')); $moved = 'it was renamed' } catch { $moved = $null }
            Test-Same 'Locked pack: it can''t be renamed or replaced' $null $moved
            $start = New-Object Diagnostics.ProcessStartInfo $lockedExe
            $start.UseShellExecute = $true
            $start.WindowStyle = 'Hidden'
            $ran = [Diagnostics.Process]::Start($start)
            if ($ran.WaitForExit(30000) -and $ran.ExitCode -eq 0) { Add-Check PASS 'Locked pack: it still runs (the way the packs start)' 'hostname.exe copy, exit code 0' }
            else { Add-Check FAIL 'Locked pack: it still runs (the way the packs start)' 'it didn''t finish with exit code 0' }
            $ran.Dispose()
        }
        finally { $held.Dispose() }
        if ($signature.Status -eq 'Valid') {
            [string]$lockedSigned = Join-Path $Work 'locked-signed.exe'
            Copy-Item -LiteralPath $signedFile -Destination $lockedSigned
            $held = $lock.Invoke($null, [object[]]@($lockedSigned))
            try { Test-Same 'Locked pack: the signature check still reads it' $null (Test-Signed $lockedSigned ([regex]'^Microsoft Corporation$') 'Microsoft') }
            finally { $held.Dispose() }
        }

        # Dell's and HP's catalogs, the copies their wizards keep: signed by the vendor, and every Dell pack has a hash.
        $extractSigned = Get-Method $authenticode 'ExtractSignedCab'
        $dellSigner = $authenticode.GetField('DellSigner', $flags).GetValue($null)
        foreach ($vendor in @(
                @('Dell', 'DriverPackCatalog.cab', $dellSigner, 'the Dell Driver Packs wizard'),
                @('HP', 'HPClientDriverPackCatalog.cab', $hpSigner, 'the HP Driver Packs wizard'))) {
            [string]$catalogCab = Join-Path ([IO.Path]::GetTempPath()) $vendor[1]
            if (-not (Test-Path -LiteralPath $catalogCab)) { Add-Check SKIP "$($vendor[0]) catalog checks" "no copy at $catalogCab`: open $($vendor[3]) once"; continue }
            $copyDate = '{0:yyyy-MM-dd HH:mm}' -f (Get-Item -LiteralPath $catalogCab).LastWriteTime
            [string]$catalogFolder = Join-Path $Work "$($vendor[0])-catalog"
            try { $files = @($extractSigned.Invoke($null, [object[]]@($catalogCab, $catalogFolder, $vendor[2], $vendor[0]))); $problem = $null } catch { $files = @(); $problem = Get-Message $_.Exception }
            $signer = (Get-AuthenticodeSignature -LiteralPath $catalogCab).SignerCertificate
            $signerName = if ($signer) { $signer.GetNameInfo('SimpleName', $false) } else { 'no signature' }
            if ($null -eq $problem) { Add-Check PASS "$($vendor[0]) catalog: $($vendor[0])'s copy passes" "signed by $signerName, downloaded $copyDate" }
            else { Add-Check FAIL "$($vendor[0]) catalog: $($vendor[0])'s copy passes" "$problem (signer: $signerName, downloaded $copyDate)" }
            $bytes = [IO.File]::ReadAllBytes($catalogCab)
            $middle = [int]($bytes.Length / 2)
            $bytes[$middle] = [byte]($bytes[$middle] -bxor 0xFF)
            [string]$changedCab = Join-Path $Work "changed-$($vendor[1])"
            [IO.File]::WriteAllBytes($changedCab, $bytes)
            [string]$changedFolder = Join-Path $Work "$($vendor[0])-changed"
            try { [void]$extractSigned.Invoke($null, [object[]]@($changedCab, $changedFolder, $vendor[2], $vendor[0])); $refused = $null } catch { $refused = Get-Message $_.Exception }
            Test-Text "$($vendor[0]) catalog: a changed copy is refused" $refused "isn't validly signed (WinVerifyTrust 0x"
            if ($vendor[0] -eq 'Dell' -and $files) {
                $packageType = $driver.GetType('Layer8.DriverManager.DellDriverPackage', $true)
                $xml = $utility.GetMethod('LoadXml', [Type[]]@([string])).Invoke($null, [object[]]@([string]$files[0]))
                $read = 0; $unread = 0; $sha = 0; $noHash = New-Object System.Collections.Generic.List[string]; $formats = @{}
                foreach ($node in @($xml.Elements() | Where-Object { $_.Name.LocalName -eq 'DriverPackage' })) {
                    try { $pack = [Activator]::CreateInstance($packageType, [object[]]@($node.PSObject.BaseObject)) } catch { $unread++; continue }
                    $read++
                    $hash = $packageType.GetProperty('CatalogHash').GetValue($pack)
                    if ($hash.Length -eq 64) { $sha++ } else { $noHash.Add($packageType.GetProperty('Model').GetValue($pack)) }
                    $format = [string]$packageType.GetProperty('Format').GetValue($pack)
                    $formats[$format] = 1 + [int]$formats[$format]
                }
                if ($read -eq 0) { Add-Check FAIL 'Dell catalog: every pack has a SHA-256' "no packs read from $($files[0]) ($unread couldn't be)" }
                elseif ($noHash.Count -eq 0) { Add-Check PASS 'Dell catalog: every pack has a SHA-256' "$read packs, $sha with a SHA-256" }
                else { Add-Check FAIL 'Dell catalog: every pack has a SHA-256' "$($noHash.Count) of $read have none, so they'd be refused: $(@($noHash | Select-Object -First 5) -join ', ')" }
                if ($read) { Add-Check INFO 'Dell catalog: packs by format' ((@($formats.Keys | Sort-Object | ForEach-Object { "$(if ($_) { $_ } else { 'none' }) $($formats[$_])" }) -join ', ') + ': Layer8 downloads the cab ones only') }
            }
        }

        # AD Cleanup Report (1.1.3.29): the only attributes its AD search loads, FILETIMEs, and every tile and
        # matching rule on made-up computer objects and site records, so each has a case the lab doesn't.
        $cleanup = $device.GetType('Layer8.Device.ADCleanup', $true)
        Test-Same 'AD Cleanup: the AD search loads only these attributes, none of them secret' 'name, sAMAccountName, distinguishedName, objectSid, userAccountControl, lastLogonTimestamp, pwdLastSet, whenCreated, operatingSystem' (@($cleanup.GetField('Attributes', $flags).GetValue($null)) -join ', ')
        $fileTime = Get-Method $cleanup 'FileTime'
        Test-Same 'AD Cleanup: a FILETIME of 0 is never' $null $fileTime.Invoke($null, [object[]]@([long]0))
        Test-Same 'AD Cleanup: the largest FILETIME is never' $null $fileTime.Invoke($null, [object[]]@([long]::MaxValue))
        $sample = [datetime]::new(2026, 11, 16, 14, 19, 0, [DateTimeKind]::Utc)
        Test-Same 'AD Cleanup: a FILETIME reads as UTC' $sample.ToString('u') $fileTime.Invoke($null, [object[]]@($sample.ToFileTimeUtc())).ToString('u')

        $computerType = $device.GetType('Layer8.Device.ADComputer', $true)
        $recordType = $device.GetType('Layer8.Device.SiteRecord', $true)
        function New-Fake($Type, [hashtable]$Values) {
            $fake = [Activator]::CreateInstance($Type)
            foreach ($name in $Values.Keys) { $Type.GetField($name).SetValue($fake, $Values[$name]) }
            $fake
        }
        function New-FakeList($Type, $Items) {
            $list = [Activator]::CreateInstance([Collections.Generic.List`1].MakeGenericType($Type))
            $add = $list.GetType().GetMethod('Add')
            foreach ($item in $Items) { [void]$add.Invoke($list, [object[]]@($item)) }
            , $list
        }
        $now = [datetime]::new(2026, 11, 25, 12, 0, 0, [DateTimeKind]::Utc)
        function Get-Ago([double]$Days) { $now.AddDays(-$Days) }
        $sid = 'S-1-5-21-100-200-300-'
        function New-Computer([string]$Name, [string]$Id, [double]$SeenDaysAgo, [hashtable]$More = @{}) {
            $values = @{ Name = $Name; AccountName = "$Name$"; Sid = "$sid$Id"; PasswordSet = (Get-Ago $SeenDaysAgo); Created = (Get-Ago 400); DistinguishedName = "CN=$Name,CN=Computers,DC=lab,DC=test" }
            foreach ($key in $More.Keys) { $values[$key] = $More[$key] }
            New-Fake $computerType $values
        }
        function New-Record([string]$Name, [string]$Id, $ContactDaysAgo, [hashtable]$More = @{}) {
            $values = @{ ResourceId = $(if ($Id) { 16777000 + [int]$Id.Substring($Id.Length - 2) } else { 0 }); Name = $Name; Sid = $(if ($Id) { "$sid$Id" } else { $null }); Domain = 'LAB'; Client = $null -ne $ContactDaysAgo; LastContact = $(if ($null -ne $ContactDaysAgo) { Get-Ago $ContactDaysAgo } else { $null }) }
            foreach ($key in $More.Keys) { $values[$key] = $More[$key] }
            New-Fake $recordType $values
        }
        $computers = @(
            New-Computer 'OK1' '1001' 10 @{ LastLogon = (Get-Ago 3) }
            New-Computer 'NEWNAME' '1002' 5
            New-Computer 'DISABLED1' '1003' 2 @{ Disabled = $true }
            New-Computer 'STALE1' '1004' 200 @{ LastLogon = (Get-Ago 200) }
            New-Computer 'STALE2' '1005' 120
            New-Computer 'UNUSED1' '1006' 100
            New-Computer 'SILENT1' '1007' 5
            New-Computer 'SILENT2' '1008' 5
            New-Computer 'NOREC1' '1009' 1
            New-Computer 'NOCLIENT1' '1010' 1
            New-Computer 'NEWOBJ' '1011' 0 @{ PasswordSet = $null; Created = (Get-Ago 1) }
            New-Computer 'EDGE90' '1012' 90
            New-Computer 'EDGE89' '1013' 89.99
            New-Computer 'TWIN' '1014' 1 @{ AccountName = 'TWINA$'; DistinguishedName = 'CN=TWIN,OU=A,DC=lab,DC=test' }
            New-Computer 'TWIN' '1015' 1 @{ AccountName = 'TWINB$'; DistinguishedName = 'CN=TWIN,OU=B,DC=lab,DC=test' }
            New-Computer 'REUSED' '1016' 1
            New-Computer 'SERVER1' '1017' 1 @{ OperatingSystem = 'Windows Server 2025 Standard' }
        )
        $records = @(
            New-Record 'OK1' '1001' 0.05
            New-Record 'OLDNAME' '1002' 0.05
            New-Record 'STALE2' '1005' 120
            New-Record 'UNUSED1' '1006' 0.1
            New-Record 'SILENT1' '1007' 95
            New-Record 'SILENT2' '1008' $null @{ Client = $true }
            New-Record 'NOCLIENT1' '' $null @{ ResourceId = 16777110 }
            New-Record 'TWIN' '' 0.1 @{ ResourceId = 16777114 }
            New-Record 'REUSED' '1099' 0.1
            New-Record 'GONE1' '1098' 0.1
            New-Record 'NOSIDGONE' '' 0.1 @{ ResourceId = 16777197 }
            New-Record 'OTHERDOM' '1096' 0.1 @{ Domain = 'CONTOSO' }
            New-Record 'WORKGRP' '' $null @{ ResourceId = 16777195; Domain = $null }
            New-Record 'SRVREC' '1094' $null @{ OperatingSystem = 'Microsoft Windows NT Server 10.0' }
        )
        $entries = (Get-Method $cleanup 'Compare').Invoke($null, [object[]]@((New-FakeList $computerType $computers), (New-FakeList $recordType $records), 'LAB', 90, $now))
        # Each entry by its record's name and its computer object's, either side empty when there's none.
        $found = @{}
        foreach ($entry in $entries) {
            $key = '{0}/{1}' -f $(if ($entry.Record) { $entry.Record.Name }), $(if ($entry.Computer) { $entry.Computer.Name })
            if (-not $found.ContainsKey($key)) { $found[$key] = New-Object System.Collections.Generic.List[object] }
            $found[$key].Add($entry)
        }
        $cases = @(
            @('OK1/OK1', 'OK', '', 'matched by SID, seen by both'),
            @('OLDNAME/NEWNAME', 'OK', '', 'renamed: the SID still matches'),
            @('/DISABLED1', 'Disabled', '', 'disabled, even though it was just seen'),
            @('/STALE1', 'Stale', '', 'not seen in 200 days, no record'),
            @('STALE2/STALE2', 'Stale', '', 'not seen in 120 days, nor its client'),
            @('UNUSED1/UNUSED1', 'ADUnused', '', 'AD not used in 100 days while the client reports'),
            @('SILENT1/SILENT1', 'ClientSilent', '', 'seen by AD, client silent 95 days'),
            @('SILENT2/SILENT2', 'ClientSilent', '', 'seen by AD, client never heard from'),
            @('/NOREC1', 'NoClient', 'The site has no record of it', 'seen by AD, no record'),
            @('NOCLIENT1/NOCLIENT1', 'NoClient', 'Matched by name', 'a record without a SID or a client, matched by name'),
            @('/NEWOBJ', 'NoClient', '', 'made a day ago, never logged on: not stale yet'),
            @('/EDGE90', 'Stale', '', 'seen exactly 90 days ago counts as 90 days or more'),
            @('/EDGE89', 'NoClient', '', 'seen just under 90 days ago'),
            @('TWIN/', 'NotChecked', '2 computer objects could be it', 'two objects named alike, and no SID on the record: flagged, not guessed'),
            @('/TWIN', 'NoClient,NoClient', '', 'the two objects named alike, each on its own'),
            @('REUSED/', 'NotInAD', 'the name was used again', 'a SID no object has, its name on another object'),
            @('/REUSED', 'NoClient', '', 'the object that has the name now'),
            @('GONE1/', 'NotInAD', 'No computer object has its SID or its name', 'a SID and a name no object has'),
            @('NOSIDGONE/', 'NotInAD', 'has no SID, and no computer object has its name', 'no SID, and a name no object has'),
            @('OTHERDOM/', 'NotChecked', 'In CONTOSO', 'another domain'),
            @('WORKGRP/', 'NotChecked', 'names no domain', 'no domain on the record'),
            @('SRVREC/', 'NotInAD', '', 'a server record from this domain'),
            @('/SERVER1', 'NoClient', '', 'a server object without a client')
        )
        foreach ($case in $cases) {
            $check = "AD Cleanup: $($case[3])"
            if (-not $found.ContainsKey($case[0])) { Add-Check FAIL $check "no entry $($case[0]); entries: $(@($found.Keys | Sort-Object) -join ', ')"; continue }
            $actual = @($found[$case[0]] | ForEach-Object { [string]$_.Finding }) -join ','
            $note = @($found[$case[0]] | ForEach-Object { $_.Note }) -join '; '
            if ($actual -ne $case[1]) { Add-Check FAIL $check "$($case[0]): expected $($case[1]), got $actual ($note)" }
            elseif ($case[2] -and $note -notlike "*$($case[2])*") { Add-Check FAIL $check "$($case[0]): $actual, but the note is '$note', not '$($case[2])'" }
            else { Add-Check PASS $check "$($case[0]): $actual$(if ($note) { " ($note)" })" }
        }
        $expectedKeys = @($cases | ForEach-Object { $_[0] })
        $extra = @($found.Keys | Where-Object { $expectedKeys -notcontains $_ })
        if ($extra) { Add-Check FAIL 'AD Cleanup: every computer object and record once' "unexpected: $($extra -join ', ')" }
        else { Add-Check PASS 'AD Cleanup: every computer object and record once' "$($computers.Count) computer objects and $($records.Count) records, $(@($entries).Count) entries" }
        $servers = @($entries | Where-Object { $_.IsServer } | ForEach-Object { '{0}/{1}' -f $(if ($_.Record) { $_.Record.Name }), $(if ($_.Computer) { $_.Computer.Name }) } | Sort-Object)
        Test-Same 'AD Cleanup: servers by the operating system AD or the site has' '/SERVER1, SRVREC/' ($servers -join ', ')

        # AD Cleanup fixes (1.1.3.30): which tile offers what, the objects no fix touches, the second read's rules,
        # the questions' text and the typed count, AD's refusals in words, and protection from accidental deletion.
        $findingType = $device.GetType('Layer8.Device.CleanupFinding', $true)
        $fixType = $device.GetType('Layer8.Device.CleanupFix', $true)
        $skipType = $device.GetType('Layer8.Device.CleanupSkip', $true)
        $entryType = $device.GetType('Layer8.Device.CleanupEntry', $true)
        $stateType = $device.GetType('Layer8.Device.ADObjectState', $true)
        $deletedType = $device.GetType('Layer8.Device.DeletedObjects', $true)
        function Get-Enum($Type, [string]$Name) { [Enum]::Parse($Type, $Name) }
        $fixName = $cleanup.GetMethod('Name', $flags, $null, [Type[]]@($fixType), $null)
        $fixesFor = Get-Method $cleanup 'FixesFor'
        foreach ($finding in [Enum]::GetNames($findingType)) {
            $expected = switch ($finding) { 'Stale' { 'Disable, Move to OU, Delete' } 'Disabled' { 'Enable, Move to OU, Delete' } default { '' } }
            # A foreach, not the pipeline: ForEach-Object hands each value on wrapped, and reflection won't take the wrapper.
            $offered = @(foreach ($each in $fixesFor.Invoke($null, [object[]]@((Get-Enum $findingType $finding)))) { $fixName.Invoke($null, [object[]]@($each)) }) -join ', '
            Test-Same "AD Cleanup fixes: $finding offers $(if ($expected) { $expected } else { 'none' })" $expected $offered
        }
        Test-Same 'AD Cleanup fixes: the second read loads only these, none of them secret' 'name, sAMAccountName, distinguishedName, objectSid, userAccountControl, lastLogonTimestamp, pwdLastSet, whenCreated, operatingSystem, allowedAttributesEffective, nTSecurityDescriptor' (@($cleanup.GetField('StateAttributes', $flags).GetValue($null)) -join ', ')
        Test-Same 'AD Cleanup fixes: Delete runs on 50 at most' '50' ([string]$cleanup.GetField('DeleteCap', $flags).GetValue($null))

        $domainPath = 'DC=lab,DC=test'
        $siteSystems = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
        [void]$siteSystems.Add('CMSITE')
        [void]$siteSystems.Add('DPACCOUNT')
        $guard = Get-Method $cleanup 'Guard'
        $guardCases = @(
            @('a domain controller, by its flags (DC01''s 0x82000)', @{ Flags = 0x82000 }, 'DomainController'),
            @('a read-only domain controller, by its flags', @{ Flags = 0x4001000 }, 'DomainController'),
            @('anything in the Domain Controllers OU (AzureADKerberos)', @{ Name = 'AzureADKerberos'; Flags = 0x1000; DistinguishedName = "CN=AzureADKerberos,OU=Domain Controllers,$domainPath" }, 'DomainController'),
            @('the console''s own computer', @{ Name = $env:COMPUTERNAME; AccountName = "$env:COMPUTERNAME$" }, 'ThisComputer'),
            @('a site system, by name', @{ Name = 'CMSITE'; AccountName = 'CMSITE$' }, 'SiteSystem'),
            @('a site system, by its account name', @{ Name = 'DP-RENAMED'; AccountName = 'DPACCOUNT$' }, 'SiteSystem'),
            @('one with no SID', @{ Sid = $null }, 'NoSid'),
            @('an ordinary workstation', @{ Flags = 0x1000 }, '')
        )
        foreach ($case in $guardCases) {
            $computer = New-Computer 'PLAIN1' '2001' 200 $case[1]
            Test-Same "AD Cleanup fixes: never touched: $($case[0])" $case[2] ([string]$guard.Invoke($null, [object[]]@($computer, $domainPath, $siteSystems)))
        }

        # The second read: an entry as the report saw it, and the object as AD has it now.
        $checkMethod = Get-Method $cleanup 'Check'
        $target = "OU=Disabled,OU=Old,$domainPath"
        function New-Entry([string]$Finding, $Computer) { New-Fake $entryType @{ Computer = $Computer; Finding = (Get-Enum $findingType $Finding) } }
        function New-State($Computer, [hashtable]$More = @{}) {
            $values = @{ Computer = $Computer; MayWriteFlags = $true }
            foreach ($key in $More.Keys) { $values[$key] = $More[$key] }
            New-Fake $stateType $values
        }
        $staleNow = New-Computer 'STALEFIX' '2002' 200 @{ Flags = 0x1000; DistinguishedName = "CN=STALEFIX,OU=Old,$domainPath" }
        $disabledNow = New-Computer 'OFFFIX' '2003' 200 @{ Flags = 0x1002; Disabled = $true; DistinguishedName = "CN=OFFFIX,OU=Old,$domainPath" }
        $seenSince = New-Computer 'STALEFIX' '2002' 0.5 @{ Flags = 0x1000; DistinguishedName = "CN=STALEFIX,OU=Old,$domainPath" }
        $disabledSince = New-Computer 'STALEFIX' '2002' 200 @{ Flags = 0x1002; Disabled = $true; DistinguishedName = "CN=STALEFIX,OU=Old,$domainPath" }
        $inTarget = New-Computer 'STALEFIX' '2002' 200 @{ Flags = 0x1000; DistinguishedName = "CN=STALEFIX,$target" }
        $checkCases = @(
            @('gone from AD since', 'Disable', 'Stale', (New-State $null), 'Gone'),
            @('signed in since: changed', 'Disable', 'Stale', (New-State $seenSince), 'Changed'),
            @('disabled in ADUC since: changed', 'Disable', 'Stale', (New-State $disabledSince), 'Changed'),
            @('Enable isn''t a Stale fix', 'Enable', 'Stale', (New-State $staleNow), 'Changed'),
            @('Disable, allowed', 'Disable', 'Stale', (New-State $staleNow), ''),
            @('Disable, not allowed to write userAccountControl', 'Disable', 'Stale', (New-State $staleNow @{ MayWriteFlags = $false }), 'NotAllowed'),
            @('Enable, still disabled', 'Enable', 'Disabled', (New-State $disabledNow), ''),
            @('Move, protected from accidental deletion', 'Move', 'Stale', (New-State $staleNow @{ Protected = $true }), 'Protected'),
            @('Move, already in that OU', 'Move', 'Stale', (New-State $inTarget), 'AlreadyThere'),
            @('Move, allowed', 'Move', 'Disabled', (New-State $disabledNow), ''),
            @('Delete, a BitLocker recovery key under it', 'Delete', 'Stale', (New-State $staleNow @{ BitLockerKeys = 1; Children = 1 }), 'BitLockerKeys'),
            @('Delete, protected', 'Delete', 'Disabled', (New-State $disabledNow @{ Protected = $true }), 'Protected'),
            @('Delete, something else under it', 'Delete', 'Stale', (New-State $staleNow @{ Children = 2 }), ''),
            @('a domain controller is never touched, even if read again', 'Disable', 'Stale', (New-State (New-Computer 'DCFIX' '2004' 200 @{ Flags = 0x82000 })), 'DomainController')
        )
        foreach ($case in $checkCases) {
            $state = $case[3]
            $original = $(if ($state.Computer) { $state.Computer } else { $staleNow })
            $entry = New-Entry $case[2] $original
            $got = [string]$checkMethod.Invoke($null, [object[]]@((Get-Enum $fixType $case[1]), $entry, $state, $target, $domainPath, $siteSystems, 90, $now))
            Test-Same "AD Cleanup fixes: second read, $($case[0])" $case[4] $got
        }

        $skipText = Get-Method $cleanup 'SkipText'
        Test-Same 'AD Cleanup fixes: one domain controller left out' '1 domain controller' $skipText.Invoke($null, [object[]]@((Get-Enum $skipType 'DomainController'), 1))
        Test-Same 'AD Cleanup fixes: two domain controllers left out' '2 domain controllers' $skipText.Invoke($null, [object[]]@((Get-Enum $skipType 'DomainController'), 2))
        Test-Same 'AD Cleanup fixes: one changed since' '1 changed since the report read it' $skipText.Invoke($null, [object[]]@((Get-Enum $skipType 'Changed'), 1))
        $counts = [Activator]::CreateInstance([Collections.Generic.Dictionary`2].MakeGenericType($skipType, [int]))
        $counts.Add((Get-Enum $skipType 'BitLockerKeys'), 2)
        $counts.Add((Get-Enum $skipType 'DomainController'), 1)
        $counts.Add((Get-Enum $skipType 'Gone'), 0)
        Test-Same 'AD Cleanup fixes: left out, in the reasons'' order, none for a count of 0' '1 domain controller, 2 with BitLocker recovery keys in AD' (Get-Method $cleanup 'LeftOut').Invoke($null, [object[]]@($counts))
        $countTyped = Get-Method $cleanup 'CountTyped'
        Test-Same 'AD Cleanup fixes: Delete asks for the count even for one' 'True' ([string]$countTyped.Invoke($null, [object[]]@((Get-Enum $fixType 'Delete'), 1)))
        Test-Same 'AD Cleanup fixes: Disable on one doesn''t' 'False' ([string]$countTyped.Invoke($null, [object[]]@((Get-Enum $fixType 'Disable'), 1)))
        Test-Same 'AD Cleanup fixes: Move on two does' 'True' ([string]$countTyped.Invoke($null, [object[]]@((Get-Enum $fixType 'Move'), 2)))
        $daysMethod = Get-Method $cleanup 'Days'
        Test-Same 'AD Cleanup: 1 day, not 1 days' '1 day' $daysMethod.Invoke($null, [object[]]@(1))
        Test-Same 'AD Cleanup: 90 days' '90 days' $daysMethod.Invoke($null, [object[]]@(90))
        # The settings pages' log lines: every days setting can be 1 ("not seen in 1 days" was logged, November 27).
        $utilityDays = Get-Method $utility 'Days'
        Test-Same 'Settings pages: 1 day, not 1 days' '1 day' $utilityDays.Invoke($null, [object[]]@(1))
        Test-Same 'Settings pages: 14 days, plain digits' '14 days' $utilityDays.Invoke($null, [object[]]@(14))
        Test-Same 'Settings pages: 3650 days, no thousands separator' '3650 days' $utilityDays.Invoke($null, [object[]]@(3650))

        $parentOf = Get-Method $cleanup 'ParentOf'
        Test-Same 'AD Cleanup fixes: the OU above, past an escaped comma' "OU=Old,$domainPath" $parentOf.Invoke($null, [object[]]@("CN=Smith\, J,OU=Old,$domainPath"))
        Test-Same 'AD Cleanup fixes: nothing above the top' $null $parentOf.Invoke($null, [object[]]@('DC=test'))
        $displayPath = Get-Method $cleanup 'DisplayPath'
        Test-Same 'AD Cleanup fixes: an OU''s path, top down' 'Layer8 Test / Disabled' $displayPath.Invoke($null, [object[]]@("OU=Disabled,OU=Layer8 Test,$domainPath", $domainPath))
        Test-Same 'AD Cleanup fixes: the computers container''s path' 'Computers' $displayPath.Invoke($null, [object[]]@("CN=Computers,$domainPath", $domainPath))
        Test-Same 'AD Cleanup fixes: escapes undone, \, and \2C' 'A,B / C,D' $displayPath.Invoke($null, [object[]]@("OU=C\2CD,OU=A\,B,$domainPath", $domainPath))

        # The questions: twelve computer objects in two OUs, as a Move and as a Delete with the Recycle Bin off and on.
        $twelve = New-FakeList $computerType @(foreach ($n in 1..12) { New-Computer ('PC{0:00}' -f $n) ('3{0:000}' -f $n) 200 @{ DistinguishedName = $(if ($n -le 9) { "CN=PC$n,CN=Computers,$domainPath" } else { "CN=PC$n,OU=Old,$domainPath" }) } })
        $question = Get-Method $cleanup 'Question'
        $off = New-Fake $deletedType @{ RecycleBin = $false; Days = 180 }
        $on = New-Fake $deletedType @{ RecycleBin = $true; Days = 180 }
        $deleteOff = $question.Invoke($null, [object[]]@((Get-Enum $fixType 'Delete'), 'Stale', 'LAB', $domainPath, $twelve, '1 domain controller', $null, $off, 'DC01.lab.test', 'LAB\tester'))
        $deleteOn = $question.Invoke($null, [object[]]@((Get-Enum $fixType 'Delete'), 'Stale', 'LAB', $domainPath, $twelve, $null, $null, $on, 'DC01.lab.test', 'LAB\tester'))
        $move = $question.Invoke($null, [object[]]@((Get-Enum $fixType 'Move'), 'Disabled', 'LAB', $domainPath, $twelve, $null, $target, $null, 'DC01.lab.test', 'LAB\tester'))
        $questionCases = @(
            @('Delete asks "for good"', $deleteOff, 'Delete 12 computer objects from LAB for good?'),
            @('ten names, then how many more', $deleteOff, 'PC01, PC02, PC03, PC04, PC05, PC06, PC07, PC08, PC09, PC10 and 2 more'),
            @('where they are, most first', $deleteOff, 'From: Computers (9), Old (3)'),
            @('what''s left out', $deleteOff, 'Left out: 1 domain controller.'),
            @('Recycle Bin off: no way back from Layer8, a stripped tombstone', $deleteOff, 'The AD Recycle Bin is off in LAB: Layer8 can''t undo this, and AD keeps only a tombstone, stripped of most attributes, for 180 days.'),
            @('Recycle Bin on: AD can restore them', $deleteOn, 'The AD Recycle Bin is on: AD can restore them whole for 180 days (Restore-ADObject). Layer8 can''t undo this.'),
            @('the domain controller and the account', $deleteOff, 'Writes to DC01.lab.test as LAB\tester.'),
            @('Move names the OU by path and DN', $move, "Move 12 computer objects to Old / Disabled?`r`n$target"),
            @('Move says how it''s undone', $move, 'Moving them back undoes it: Layer8''s log keeps where each one was.')
        )
        foreach ($case in $questionCases) {
            if ([string]$case[1] -like "*$($case[2])*") { Add-Check PASS "AD Cleanup fixes: question: $($case[0])" ($case[2] -replace "`r`n", ' / ') }
            else { Add-Check FAIL "AD Cleanup fixes: question: $($case[0])" "no '$($case[2])' in: $($case[1] -replace "`r`n", ' / ')" }
        }
        $one = New-FakeList $computerType @((New-Computer 'SOLO' '2009' 200))
        $disableOne = $question.Invoke($null, [object[]]@((Get-Enum $fixType 'Disable'), 'Stale', 'LAB', $domainPath, $one, $null, $null, $null, 'DC01.lab.test', 'LAB\tester'))
        Test-Same 'AD Cleanup fixes: question: Disable on one, by name, no list' "Disable SOLO in LAB (tile Stale)?`r`n`r`nA disabled computer can't sign in to the domain. Enable, on the Disabled tile, undoes it.`r`n`r`nWrites to DC01.lab.test as LAB\tester." $disableOne

        $explain = Get-Method $cleanup 'Explain'
        $unreachable = Get-Method $cleanup 'IsUnreachable'
        function New-ComError([string]$Hex) { [Runtime.InteropServices.COMException]::new('from AD', [Convert]::ToInt32($Hex, 16)) }
        $explainCases = @(
            @('access denied', [UnauthorizedAccessException]::new('Access is denied.'), 'Disable', 'this account isn''t allowed to disable it'),
            @('insufficient rights, as the directory says it', (New-ComError '80072098'), 'Delete', 'this account isn''t allowed to delete it'),
            @('no such object', (New-ComError '80072030'), 'Move', 'it''s gone from AD'),
            @('a name already in the OU', (New-ComError '80071392'), 'Move', 'that OU already has an object with its name'),
            @('the domain controller down', (New-ComError '8007203A'), 'Enable', 'the domain controller didn''t answer'),
            @('anything else, its own words', [InvalidOperationException]::new('The server is unwilling to process the request.'), 'Delete', 'The server is unwilling to process the request.')
        )
        foreach ($case in $explainCases) {
            Test-Same "AD Cleanup fixes: AD's refusal in words: $($case[0])" $case[3] $explain.Invoke($null, [object[]]@($case[1], (Get-Enum $fixType $case[2])))
        }
        Test-Same 'AD Cleanup fixes: a domain controller that stops answering stops the run' 'True' ([string]$unreachable.Invoke($null, [object[]]@((New-ComError '8007203A'))))
        Test-Same 'AD Cleanup fixes: access denied doesn''t stop it' 'False' ([string]$unreachable.Invoke($null, [object[]]@([UnauthorizedAccessException]::new('Access is denied.'))))

        # Protected from accidental deletion: Everyone denied Delete and Delete subtree, as ADUC's box sets it.
        $deniesDelete = Get-Method $cleanup 'DeniesDelete'
        $everyone = New-Object Security.Principal.SecurityIdentifier([Security.Principal.WellKnownSidType]::WorldSid, $null)
        $users = New-Object Security.Principal.SecurityIdentifier([Security.Principal.WellKnownSidType]::AuthenticatedUserSid, $null)
        function Get-Descriptor($Sid, [string]$Rights, [string]$Type) {
            $security = New-Object DirectoryServices.ActiveDirectorySecurity
            if ($Sid) { $security.AddAccessRule((New-Object DirectoryServices.ActiveDirectoryAccessRule($Sid, [DirectoryServices.ActiveDirectoryRights]$Rights, [Security.AccessControl.AccessControlType]$Type))) }
            $security.GetSecurityDescriptorBinaryForm()
        }
        $protectionCases = @(
            @('Everyone denied Delete and Delete subtree: protected', (Get-Descriptor $everyone 'Delete, DeleteTree' 'Deny'), 'True'),
            @('Everyone denied Write: not protected', (Get-Descriptor $everyone 'WriteProperty' 'Deny'), 'False'),
            @('Authenticated Users denied Delete: not ADUC''s box', (Get-Descriptor $users 'Delete' 'Deny'), 'False'),
            @('Everyone allowed Delete: not protected', (Get-Descriptor $everyone 'Delete' 'Allow'), 'False'),
            @('no rules: not protected', (Get-Descriptor $null '' ''), 'False')
        )
        foreach ($case in $protectionCases) {
            Test-Same "AD Cleanup fixes: $($case[0])" $case[2] ([string]$deniesDelete.Invoke($null, [object[]]@(, [byte[]]$case[1])))
        }

        # Admin quick wins (1.5). Scheduled restart: the task Layer8 registers, its trigger in UTC (the time zone trap),
        # the device's clock read from WMI's text, the dialog's default time and the message shutdown.exe gets.
        $restart = $device.GetType('Layer8.Device.RestartSchedule', $true)
        $utc = [datetime]::SpecifyKind([datetime]'2026-12-07 04:00:00', 'Utc')
        $xmlText = [string](Get-Method $restart 'TaskXml').Invoke($null, [object[]]@($utc, 'Save "now", please', 'LAB\l8admin'))
        Test-Same 'Scheduled restart: the trigger is in UTC' 'True' ($xmlText.Contains('<StartBoundary>2026-12-07T04:00:00Z</StartBoundary>'))
        Test-Same 'Scheduled restart: a device that was off isn''t restarted later' 'True' ($xmlText.Contains('<StartWhenAvailable>false</StartWhenAvailable>'))
        Test-Same 'Scheduled restart: runs as SYSTEM' 'True' ($xmlText.Contains('<UserId>S-1-5-18</UserId>'))
        Test-Same 'Scheduled restart: the task removes itself an hour after' 'True' ($xmlText.Contains('<EndBoundary>2026-12-07T05:00:00Z</EndBoundary>') -and $xmlText.Contains('<DeleteExpiredTaskAfter>PT1H</DeleteExpiredTaskAfter>'))
        try {
            $taskXml = [xml]$xmlText
            $exec = @($taskXml.Task.Actions.Exec)
            Test-Same 'Scheduled restart: shutdown.exe first, then msg.exe' 'shutdown.exe msg.exe' (($exec | ForEach-Object { Split-Path $_.Command -Leaf }) -join ' ')
            Test-Same 'Scheduled restart: shutdown.exe''s arguments, quotes in the message made safe' '/r /f /t 300 /d p:4:1 /c "Save ''now'', please"' $exec[0].Arguments
            Test-Same 'Scheduled restart: the message on every signed-in screen for the 5 minutes' '* /TIME:300 Save ''now'', please' $exec[1].Arguments
        }
        catch { Add-Check FAIL 'Scheduled restart: the task XML parses' $_.Exception.Message }
        $clean = Get-Method $restart 'CleanMessage'
        Test-Same 'Scheduled restart: an empty message gets the usual one' 'IT is restarting this computer in 5 minutes. Save your work now.' ([string]$clean.Invoke($null, [object[]]@('  ')))
        Test-Same 'Scheduled restart: a message is cut at 255 characters, on one line' '255 False' ('{0} {1}' -f ([string]$clean.Invoke($null, [object[]]@(('x' * 300) + "`r`ny"))).Length, ([string]$clean.Invoke($null, [object[]]@("a`r`nb"))).Contains("`n"))
        $parseClock = Get-Method $restart 'ParseClock'
        $clock = $parseClock.Invoke($null, [object[]]@('20261206220000.000000-360', $utc))
        Test-Same 'Scheduled restart: a device 6 hours behind UTC, clock right' '-06:00:00 00:00:00' ('{0} {1}' -f $clock.Offset, $clock.Skew)
        $clock = $parseClock.Invoke($null, [object[]]@('20261207051000.000000+060', $utc))
        Test-Same 'Scheduled restart: a device an hour ahead of UTC, clock 10 minutes fast' '01:00:00 00:10:00' ('{0} {1}' -f $clock.Offset, $clock.Skew)
        Test-Same 'Scheduled restart: WMI text without an offset is no clock' '' ($parseClock.Invoke($null, [object[]]@('20261206220000.000000', $utc)))
        $whenText = Get-Method $restart 'WhenText'
        $clockType = $device.GetType('Layer8.Device.RestartSchedule+DeviceClock', $true)
        $mine = [TimeZoneInfo]::Local.GetUtcOffset($utc)
        $same = [Activator]::CreateInstance($clockType); $same.Offset = $mine; $same.Skew = [TimeSpan]::Zero
        $other = [Activator]::CreateInstance($clockType); $other.Offset = $mine.Add([TimeSpan]::FromHours(1)); $other.Skew = [TimeSpan]::FromMinutes(12)
        $sameText = [string]$whenText.Invoke($null, [object[]]@('DEV02', $utc, $same))
        $otherText = [string]$whenText.Invoke($null, [object[]]@('DEV02', $utc, $other))
        Test-Same 'Scheduled restart: same time zone, one time' 'True False' ('{0} {1}' -f $sameText.StartsWith('Restart at '), $sameText.Contains('clock'))
        Test-Same 'Scheduled restart: another time zone shows its clock too, and a fast clock is called out' 'True True' ('{0} {1}' -f $otherText.Contains("on DEV02's clock"), $otherText.Contains("DEV02's clock is 12m fast"))
        $defaultTime = Get-Method $device.GetType('Layer8.Device.RestartDialog', $true) 'DefaultTime'
        Test-Same 'Scheduled restart: the dialog offers 10 PM tonight' '2026-12-06 22:00' ($defaultTime.Invoke($null, [object[]]@([datetime]'2026-12-06 20:07')).ToString('yyyy-MM-dd HH:mm'))
        Test-Same 'Scheduled restart: late in the evening, 10 PM tomorrow' '2026-12-07 22:00' ($defaultTime.Invoke($null, [object[]]@([datetime]'2026-12-06 21:30')).ToString('yyyy-MM-dd HH:mm'))

        # Online Status's What to fix (Reachability), on made-up answers: the first blocker wins, in a fix's order.
        $reach = $device.GetType('Layer8.Device.Reachability', $true)
        $resultType = $device.GetType('Layer8.Device.Reachability+Result', $true)
        $wmiType = $device.GetType('Layer8.Device.Reachability+WmiAnswer', $true)
        $whatToFix = Get-Method $reach 'WhatToFix'
        function New-Reach([int[]]$Open, [string]$Wmi = 'Ok', $Share = $true, [string]$Actual = 'PC1', [string]$Reverse = 'PC1') {
            $r = [Activator]::CreateInstance($resultType)
            $r.Host = 'PC1'; $r.Address = [Net.IPAddress]::Parse('10.0.0.5'); $r.PingMs = $null
            foreach ($port in $Open) { [void]$r.OpenPorts.Add($port) }
            $r.Wmi = [Enum]::Parse($wmiType, $Wmi); $r.WmiError = 'The RPC server is unavailable'
            if ($Wmi -eq 'Ok') { $r.ActualName = $Actual }
            $r.AdminShare = $Share; $r.ReverseName = $Reverse
            $r
        }
        $all = 135, 445, 3389, 5985, 2701
        foreach ($case in @(
                @((New-Reach $all), 'Nothing to fix', 'everything answers'),
                @((New-Reach 135, 445, 3389, 2701), 'Nothing to fix; closed: PowerShell (5985)', 'only WinRM is off'),
                @((New-Reach $all -Actual 'DEV07'), 'Wrong computer: DNS sends PC1 to 10.0.0.5, which is DEV07.', 'stale DNS sends it to another PC'),
                @((New-Reach 445, 3389 -Wmi 'NotChecked'), 'Port 135 doesn''t answer', 'port 135 closed'),
                @((New-Reach $all -Wmi 'Blocked'), 'Port 135 answers but WMI doesn''t', 'WMI''s dynamic ports blocked'),
                @((New-Reach $all -Wmi 'Denied'), 'Access denied: ', 'not a local administrator'),
                @((New-Reach $all -Wmi 'Blocked' -Reverse 'DEV07'), 'Port 135 answers but WMI doesn''t', 'a firewall before stale reverse DNS'),
                @((New-Reach 135, 3389 -Share $null), 'Port 445 doesn''t answer', 'port 445 closed'),
                @((New-Reach $all -Share $false), 'C$ refused', 'C$ refused'))) {
            $text = [string]$whatToFix.Invoke($null, [object[]]@($case[0]))
            if ($text.StartsWith($case[1])) { Add-Check PASS "Online Status: What to fix when $($case[2])" $text } else { Add-Check FAIL "Online Status: What to fix when $($case[2])" "expected '$($case[1])...', got '$text'" }
        }
        $columns = (Get-Method $reach 'Columns').Invoke($null, [object[]]@((New-Reach $all)))
        Test-Same 'Online Status: the columns, in order' 'Answered|Ping (ms)|IP address|DNS|WMI|Files (C$)|Remote Desktop|PowerShell|Remote Control|What to fix' (@($columns.Cells | ForEach-Object Column) -join '|')
        Test-Same 'Online Status: ping blocked, the log line keeps its old start' 'Online: ping blocked, port 445 answers (10.0.0.5). Nothing to fix' $columns.Summary

        # Processes: End Process refuses Windows' core processes and CcmExec, and nothing else.
        $protected = $device.GetType('Layer8.Device.ProcessReader', $true).GetField('Protected', $flags).GetValue($null)
        Test-Same 'End Process: refuses lsass, csrss, svchost and CcmExec' 'True' (@('lsass.exe', 'CSRSS.EXE', 'svchost.exe', 'CcmExec.exe' | Where-Object { $protected.Contains($_) }).Count -eq 4)
        Test-Same 'End Process: a normal app can be ended' 'False' ($protected.Contains('notepad.exe'))

        # Registry tab: the paths it takes, and values shown as regedit shows them.
        $registry = $device.GetType('Layer8.Device.RegistryBrowser', $true)
        $normalize = Get-Method $registry 'Normalize'
        foreach ($case in @(
                @('HKLM\SOFTWARE\Microsoft', 'HKLM\SOFTWARE\Microsoft'), @('HKEY_LOCAL_MACHINE\SOFTWARE\', 'HKLM\SOFTWARE'),
                @('Computer\HKEY_USERS\S-1-5-18', 'HKU\S-1-5-18'), @('hklm\\software', 'HKLM\software'),
                @('HKCU\Software', ''), @('SOFTWARE\Microsoft', ''), @('', ''))) {
            Test-Same "Registry: '$($case[0])' opens as '$($case[1])'" $case[1] ([string]$normalize.Invoke($null, [object[]]@($case[0])))
        }
        $formatData = Get-Method $registry 'FormatData'
        Test-Same 'Registry: a DWORD in hex and decimal' '0x00000001 (1)' ([string]$formatData.Invoke($null, [object[]]@(4, [uint32]1)))
        Test-Same 'Registry: a multi-string joined' 'a | b' ([string]$formatData.Invoke($null, [object[]]@(7, [string[]]@('a', 'b'))))
        Test-Same 'Registry: a long binary value is cut at 64 bytes' 'True' (([string]$formatData.Invoke($null, [object[]]@(3, [byte[]](1..70)))).EndsWith('... (70 bytes)'))

        # System Information's Startup, Events and Client Settings tabs (1.5): their rules on made-up answers.
        $startupType = $device.GetType('Layer8.Device.StartupReader', $true)
        Test-Same 'Startup: \Microsoft\Windows\ tasks are Windows'' own' 'True' ([string](Get-Method $startupType 'IsWindowsOwn').Invoke($null, [object[]]@('\Microsoft\Windows\UpdateOrchestrator\')))
        Test-Same 'Startup: \Layer8\ and \ tasks aren''t Windows'' own, so they show' 'False False' ('{0} {1}' -f (Get-Method $startupType 'IsWindowsOwn').Invoke($null, [object[]]@('\Layer8\')), (Get-Method $startupType 'IsWindowsOwn').Invoke($null, [object[]]@('\')))
        Test-Same 'Startup: weekdays in short' 'Mon, Tue, Wed, Thu, Fri' ([string](Get-Method $startupType 'Days').Invoke($null, [object[]]@([int]62)))
        $resultCell = Get-Method $startupType 'ResultCell'
        Test-Same 'Startup: a running task''s result in words' '0x41301: running now' ($resultCell.Invoke($null, [object[]]@([uint32]0x41301))).Text
        Test-Same 'Startup: success' '0: success' ($resultCell.Invoke($null, [object[]]@([uint32]0))).Text
        Test-Same 'Startup: a task state' 'Ready Disabled Running' ('{0} {1} {2}' -f (Get-Method $startupType 'State').Invoke($null, [object[]]@([uint32]3)), (Get-Method $startupType 'State').Invoke($null, [object[]]@([uint32]1)), (Get-Method $startupType 'State').Invoke($null, [object[]]@([uint32]4)))

        $eventType = $device.GetType('Layer8.Device.EventReader', $true)
        $xpath = Get-Method $eventType 'XPath'
        Test-Same 'Events: errors and warnings in the last 24 hours, filtered on the device' '*[System[(Level=1 or Level=2 or Level=3) and TimeCreated[timediff(@SystemTime) <= 86400000]]]' ([string]$xpath.Invoke($null, [object[]]@(24, $false)))
        Test-Same 'Events: Critical only asks for Kernel-Power 41 and BugCheck 1001' 'True' ([string]((([string]$xpath.Invoke($null, [object[]]@(168, $true))).Contains("(Provider[@Name='Microsoft-Windows-Kernel-Power'] and EventID=41)")) -and ([string]$xpath.Invoke($null, [object[]]@(168, $true))).Contains("(Provider[@Name='BugCheck'] and EventID=1001)") -and ([string]$xpath.Invoke($null, [object[]]@(168, $true))).Contains('<= 604800000')))
        $isCritical = Get-Method $eventType 'IsCritical'
        foreach ($case in @(@(1, 'Anything', 99, 'True', 'a Critical event'), @(2, 'disk', 7, 'True', 'a bad block'), @(2, 'EventLog', 6008, 'True', 'an unexpected shutdown'),
                @(3, 'Microsoft-Windows-DistributedCOM', 10016, 'False', 'DCOM 10016'), @(2, 'Service Control Manager', 7000, 'False', 'a service that didn''t start'))) {
            Test-Same "Events: Critical only and $($case[4])" $case[3] ([string]$isCritical.Invoke($null, [object[]]@([int]$case[0], [string]$case[1], [long]$case[2])))
        }
        $infoCell = $device.GetType('Layer8.Device.InfoCell', $true)
        $long = (Get-Method $infoCell 'Long').Invoke($null, [object[]]@("First line`r`nSecond line"))
        Test-Same 'Events: a message shows its first line, and Copy gets all of it' "First line|First line`r`nSecond line" ('{0}|{1}' -f $long.Text, $long.Full)
        # A null passed straight to InfoTable.Add (Startup's Run at sign-in rows do) is an empty cell, so the filter can't crash on it (1.4.0.65 closed the console).
        $infoTable = [Activator]::CreateInstance($device.GetType('Layer8.Device.InfoTable', $true), [object[]]@(, [string[]]@('A', 'B')))
        $nullRow = $infoTable.GetType().GetMethod('Add').Invoke($infoTable, [object[]]@(, [Array]::CreateInstance($infoCell, 2)))
        Test-Same 'System Information: a null cell becomes an empty one' 'True True' ('{0} {1}' -f ($null -ne $nullRow[0] -and $nullRow[0].Text -eq ''), ($null -ne $nullRow[1] -and $nullRow[1].Text -eq ''))

        $settingsType = $device.GetType('Layer8.Device.ClientSettingsReader', $true)
        $scheduleToken = Get-Method $settingsType 'ScheduleToken'
        Test-Same 'Client Settings: a 7-day schedule token' 'Every 7 days' ([string]$scheduleToken.Invoke($null, [object[]]@('0001200000100038')))
        Test-Same 'Client Settings: a one-time schedule token' 'Once' ([string]$scheduleToken.Invoke($null, [object[]]@('91EFBE0000080001')))
        Test-Same 'Client Settings: the policy polling schedule' 'Every 1 hour' ([string](Get-Method $settingsType 'ScheduleText').Invoke($null, [object[]]@(, [string[]]@('SimpleInterval;Minutes=60;MaxRandomDelayMinutes=60'))))
        $secondsText = Get-Method $settingsType 'Seconds'
        Test-Same 'Client Settings: the restart countdown in words' '90 minutes 15 minutes 2 days' ('{0} {1} {2}' -f $secondsText.Invoke($null, [object[]]@([uint32]5400)), $secondsText.Invoke($null, [object[]]@([uint32]900)), $secondsText.Invoke($null, [object[]]@([uint32]172800)))
        # Which setting wins: the lowest priority number that configures the area, else Default Client Settings.
        $answerType = $device.GetType('Layer8.Device.ClientSettingsReader+SiteAnswer', $true)
        $deployedType = $device.GetType('Layer8.Device.ClientSettingsReader+Deployed', $true)
        $siteAnswer = [Activator]::CreateInstance($answerType)
        foreach ($made in @(@('Lab workstations', 5, 'SMS_PolicyAgentConfig', 'SMS_ClientRestartAgentConfig'), @('Pilot', 2, 'SMS_PolicyAgentConfig'), @('Users', 1, 'SMS_SoftwareCenterConfig'))) {
            $deployed = [Activator]::CreateInstance($deployedType)
            $deployed.Name = $made[0]; $deployed.Priority = [uint32]$made[1]
            foreach ($class in $made[2..($made.Count - 1)]) { [void]$deployed.Areas.Add($class) }
            $siteAnswer.Settings.Add($deployed)
        }
        $winner = { param($field) [string]$siteAnswer.Winner($settingsType.GetField($field, $flags).GetValue($null)) }
        Test-Same 'Client Settings: two settings configure Client Policy, priority 2 beats 5' 'Pilot' (& $winner 'ClientPolicy')
        Test-Same 'Client Settings: only one configures Computer Restart' 'Lab workstations' (& $winner 'Restart')
        Test-Same 'Client Settings: nobody configures Hardware Inventory' 'Default Client Settings' (& $winner 'Hardware')

        # Warranty's rules (WarrantyReader, 1.4.0): which vendor a manufacturer name means, which serials are real enough
        # to look up, each vendor's page, and the columns for a device. Nothing here calls a vendor.
        $warranty = $device.GetType('Layer8.Device.WarrantyReader', $true)
        $vendorType = $device.GetType('Layer8.Device.WarrantyVendor', $true)
        $factsType = $device.GetType('Layer8.Device.WarrantyFacts', $true)
        $vendorOf = Get-Method $warranty 'VendorOf'
        foreach ($case in @(
                @('Dell Inc.', 'Dell'), @('LENOVO', 'Lenovo'), @('HP', 'HP'), @('Hewlett-Packard', 'HP'), @('HP Inc.', 'HP'),
                @('HPE', 'Other'), @('QEMU', 'Other'), @('Microsoft Corporation', 'Other'), @('', 'Other'))) {
            Test-Same "Warranty: '$($case[0])' is $($case[1])" $case[1] ([string]$vendorOf.Invoke($null, [object[]]@($case[0])))
        }
        $usable = Get-Method $warranty 'IsUsableSerial'
        foreach ($case in @(
                @('5CD1234XYZ', 'True', 'an HP serial'), @('PF3ABCDE', 'True', 'a Lenovo serial'), @('ABC1234', 'True', 'a Dell service tag'),
                @(' ABC1234 ', 'True', 'with spaces around it'), @('To be filled by O.E.M.', 'False', 'the firmware placeholder'),
                @('Default string', 'False', 'Default string'), @('System Serial Number', 'False', 'System Serial Number'),
                @('0', 'False', 'a zero'), @('00000000', 'False', 'all zeros'), @('FFFFFFFF', 'False', 'all one character'),
                @('VMware-56 4d 12 34', 'False', 'a VMware serial'), @('ABC', 'False', 'too short'), @('ABC1234/../x', 'False', 'a path'),
                @('ABC1234?x=1', 'False', 'a query string'), @('', 'False', 'empty'))) {
            Test-Same "Warranty: serial $($case[2])" $case[1] ([string]$usable.Invoke($null, [object[]]@($case[0])))
        }
        # Copy Serials: usable serials only, trimmed, each once (any case), in the list's order.
        $serialsToCopy = Get-Method $warranty 'SerialsToCopy'
        $copyInput = [string[]]@(' ABC1234 ', 'To be filled by O.E.M.', $null, 'abc1234', 'VMware-56 4d 12 34', 'PF3ABCDE', 'Default string', '')
        Test-Same 'Warranty: Copy Serials leaves out placeholders and repeats' 'ABC1234,PF3ABCDE' (@($serialsToCopy.Invoke($null, [object[]]@(, $copyInput))) -join ',')
        Test-Same 'Warranty: Copy Serials with only placeholders copies nothing' '0' ([string]@($serialsToCopy.Invoke($null, [object[]]@(, [string[]]@('To be filled by O.E.M.', 'System Serial Number')))).Count)
        $vendorPage = Get-Method $warranty 'VendorPage'
        foreach ($case in @(
                @('Dell', 'abc1234', 'https://www.dell.com/support/home/en-us/product-support/servicetag/ABC1234/overview', 'False'),
                @('Lenovo', 'pf3abcde', 'https://pcsupport.lenovo.com/us/en/products/PF3ABCDE/warranty', 'False'),
                @('HP', '5CD1234XYZ', 'https://support.hp.com/us-en/check-warranty', 'True'),
                @('Other', 'ABC1234', '', 'False'),
                @('Dell', 'To be filled by O.E.M.', '', 'False'))) {
            $arguments = [object[]]@((Get-Enum $vendorType $case[0]), $case[1], $false)
            $page = [string]$vendorPage.Invoke($null, $arguments)
            Test-Same "Warranty: $($case[0]) page for '$($case[1])'" "$($case[2])|$($case[3])" "$page|$($arguments[2])"
        }
        $warrantyColumns = Get-Method $warranty 'Columns'
        function New-WarrantyFacts([string]$Manufacturer, [string]$Serial, [bool]$Inventory) {
            $facts = [Activator]::CreateInstance($factsType)
            $facts.Manufacturer = $Manufacturer
            $facts.Model = 'Model'
            $facts.Serial = $Serial
            $facts.Vendor = $vendorOf.Invoke($null, [object[]]@($Manufacturer))
            $facts.SerialUsable = [bool]$usable.Invoke($null, [object[]]@($Serial))
            $facts.HasInventory = $Inventory
            $facts
        }
        foreach ($case in @(
                @('Dell Inc.', 'ABC1234', $true, 'Completed', "Check on the vendor's page"),
                @('HP', '5CD1234XYZ', $true, 'Completed', 'Check on HP''s page (the serial is copied for you)'),
                @('QEMU', 'ABC1234', $true, 'Completed', 'No warranty page for this manufacturer'),
                @('Dell Inc.', 'To be filled by O.E.M.', $true, 'Completed', 'No usable serial in inventory'),
                @($null, $null, $false, 'No hardware inventory yet', 'No hardware inventory yet'))) {
            $answer = $warrantyColumns.Invoke($null, [object[]]@((New-WarrantyFacts $case[0] $case[1] $case[2])))
            $text = @($answer.Cells | Where-Object Column -eq 'Warranty' | ForEach-Object Text) -join ''
            $columns = @($answer.Cells | ForEach-Object Column) -join ','
            Test-Same "Warranty: columns for $(if ($case[0]) { $case[0] } else { 'no inventory' }), serial '$($case[1])'" "$($case[3])|$($case[4])|Manufacturer,Model,Serial,Warranty" "$($answer.Status)|$text|$columns"
        }
        Test-Same 'Warranty: no vendor lookups in 1.4.0 (nothing calls a vendor)' 0 $warranty.GetField('Lookups', $flags).GetValue($null).Count

        # Recent Sign-ins' rules (SignInReader), on made-up events: a 4624's fields at both versions, which logons are
        # people, the pairs counted once, a sign-in with no session behind it, each person's figures, and the columns
        # and the tab for a device's answer, the site's and an empty one. The times are the lab's (Nov 30 findings).
        $signIns = $device.GetType('Layer8.Device.SignInReader', $true)
        $logonType = $device.GetType('Layer8.Device.LogonRecord', $true)
        $signInEventType = $device.GetType('Layer8.Device.SignInEvent', $true)
        $personType = $device.GetType('Layer8.Device.SignInPerson', $true)
        $answerType = $device.GetType('Layer8.Device.SignInAnswer', $true)
        # The WMI route reads the Security log's last 14 days (1.2.0.38), as the docs and the Tools section's own read say.
        Test-Same 'Recent sign-ins: days read over WMI' 14 $signIns.GetField('WmiDays', $flags).GetValue($null)
        Test-Same 'Recent sign-ins: the WMI note' 'the last 14 days of the Security log came over WMI, without the session log' $signIns.GetField('OverWmi', $flags).GetValue($null)
        $invariant = [Globalization.CultureInfo]::InvariantCulture
        function Get-Time([string]$Text) { [datetime]::ParseExact($Text, 'yyyy-MM-dd HH:mm:ss', $invariant) }
        # A list's Add by reflection: PowerShell won't hand an object of an internal type to a typed list's Add.
        function Add-ToList($List, $Item) { [void]$List.GetType().GetMethod('Add').Invoke($List, [object[]]@($Item)) }

        # A 4624's fields as the event log reader or WMI gives them. Positions 0 to 21 never move; version 3 (28
        # fields) adds RemoteCredentialGuard at 22, which moves VirtualAccount and TargetLinkedLogonId from 24 and 25
        # (version 2, 27 fields) to 25 and 26.
        function New-4624Fields([int]$Version, [hashtable]$Values) {
            $count = $(if ($Version -ge 3) { 28 } else { 27 })
            $tail = $(if ($Version -ge 3) { 25 } else { 24 })
            # ::new, not New-Object: New-Object wraps what it makes for PowerShell, and reflection won't take the wrapper.
            $fields = [object[]]::new($count)
            for ($i = 0; $i -lt $count; $i++) { $fields[$i] = '-' }
            $at = @{ Sid = 4; Name = 5; Domain = 6; LogonId = 7; Type = 8; Process = 9; Address = 18; Virtual = $tail; Linked = $tail + 1 }
            foreach ($key in $Values.Keys) { $fields[$at[$key]] = $Values[$key] }
            , $fields
        }
        function Format-Logon($Record) {
            if ($null -eq $Record) { return '' }
            '{0}|{1}|{2}|{3}|{4}|{5}|{6}|{7}' -f $Record.Sid, $Record.User, $Record.LogonId, $Record.LogonType, $Record.LogonProcess, $Record.Address, $Record.VirtualAccount, $Record.LinkedLogonId
        }
        $from4624 = Get-Method $logonType 'From4624'
        $logonAt = Get-Time '2026-11-20 15:19:32'
        $overWmi = New-4624Fields 3 @{ Sid = 'S-1-5-21-1-2-3-1001'; Name = 'labadmin'; Domain = 'DEV02'; LogonId = '0x5825a5'; Type = '2'; Process = 'User32 '; Address = '127.0.0.1'; Virtual = '%%1843'; Linked = '0x5825c0' }
        Test-Same 'Recent sign-ins: a 4624 over WMI, version 3 (28 fields), the logon process''s padding trimmed' 'S-1-5-21-1-2-3-1001|DEV02\labadmin|5776805|2|User32|127.0.0.1|%%1843|5776832' (Format-Logon $from4624.Invoke($null, [object[]]@($logonAt, $overWmi)))
        $fromReader = New-4624Fields 2 @{ Sid = [Security.Principal.SecurityIdentifier]'S-1-5-21-1-2-3-500'; Name = 'Administrator'; Domain = 'LAB'; LogonId = [uint64]4096; Type = [uint32]10; Process = 'User32'; Address = '192.168.12.42'; Virtual = '%%1843'; Linked = [uint64]0 }
        Test-Same 'Recent sign-ins: a 4624 from the event log reader, version 2 (27 fields), the SID an object' 'S-1-5-21-1-2-3-500|LAB\Administrator|4096|10|User32|192.168.12.42|%%1843|0' (Format-Logon $from4624.Invoke($null, [object[]]@($logonAt, $fromReader)))
        Test-Same 'Recent sign-ins: a 4624 from before Windows 10 (21 fields) isn''t read' '' (Format-Logon $from4624.Invoke($null, [object[]]@($logonAt, [object[]]::new(21))))
        $idMethod = Get-Method $logonType 'Id'
        foreach ($case in @(
                @('0x5825a5', '5776805', 'hex, as WMI gives a logon ID'),
                @(' 0x1F ', '31', 'hex with spaces round it'),
                @('4096', '4096', 'decimal text'),
                @([uint64]4096, '4096', 'a number, as the event log reader gives it'),
                @('0xZZ', '0', 'hex that isn''t'),
                @($null, '0', 'nothing'))) {
            Test-Same "Recent sign-ins: logon ID from $($case[2])" $case[1] ([string]$idMethod.Invoke($null, [object[]]@($case[0])))
        }
        $textMethod = Get-Method $logonType 'Text'
        Test-Same 'Recent sign-ins: a field of spaces is no value' '' $textMethod.Invoke($null, [object[]]@('   '))

        # The Security log's rules (FromSecurityLog). Each case is one or two logons; the answer is its events in order.
        $fromSecurityLog = Get-Method $signIns 'FromSecurityLog'
        function New-Logon([string]$Time, [string]$User, [int]$Type, [uint64]$Id, [hashtable]$More = @{}) {
            $values = @{ Time = (Get-Time $Time); Sid = 'S-1-5-21-1-2-3-1001'; User = $User; LogonType = $Type; LogonId = $Id; LogonProcess = 'User32'; VirtualAccount = '%%1843'; Address = '127.0.0.1' }
            foreach ($key in $More.Keys) { $values[$key] = $More[$key] }
            New-Fake $logonType $values
        }
        function Format-SignInEvent($Item) {
            $how = 'how not said'
            if ($Item.Remote -eq $true) { $how = 'Remote Desktop' } elseif ($Item.Remote -eq $false) { $how = 'keyboard' }
            '{0:HH:mm:ss} {1} {2}, {3}{4}' -f $Item.Time, $(if ($Item.SignIn) { 'sign-in' } else { 'seen' }), $Item.User, $how, $(if ($Item.Address) { ' from ' + $Item.Address } else { '' })
        }
        function Get-SecurityEvents($Logons, [bool]$SignInsToo = $true, [hashtable]$Logoffs = @{}) {
            $offs = [Collections.Generic.Dictionary[uint64, datetime]]::new()
            foreach ($key in $Logoffs.Keys) { $offs[[uint64]$key] = $Logoffs[$key] }
            $names = [Collections.Generic.Dictionary[string, string]]::new()
            $found = $fromSecurityLog.Invoke($null, [object[]]@((New-FakeList $logonType $Logons), $offs, $SignInsToo, $names, 'Security log'))
            [pscustomobject]@{ Text = (@(foreach ($item in $found) { Format-SignInEvent $item }) -join '; '); Names = $names }
        }
        $securityCases = @(
            @('a sign-in at the keyboard (type 2)', @((New-Logon '2026-11-20 14:48:49' 'DEV02\labadmin' 2 100)), '14:48:49 sign-in DEV02\labadmin, keyboard'),
            @('cached credentials at the keyboard (type 11)', @((New-Logon '2026-11-20 14:48:49' 'LAB\jdoe' 11 100)), '14:48:49 sign-in LAB\jdoe, keyboard'),
            @('Remote Desktop, with the client''s address (type 10)', @((New-Logon '2026-11-29 16:16:05' 'LAB\Administrator' 10 100 @{ Address = '192.168.12.42' })), '16:16:05 sign-in LAB\Administrator, Remote Desktop from 192.168.12.42'),
            @('Remote Desktop without an address', @((New-Logon '2026-11-29 16:16:05' 'LAB\Administrator' 10 100 @{ Address = '-' })), '16:16:05 sign-in LAB\Administrator, Remote Desktop'),
            @('an unlock (type 7) says they were there, and isn''t a sign-in', @((New-Logon '2026-11-25 08:01:10' 'LAB\Administrator' 7 100)), '08:01:10 seen LAB\Administrator, how not said'),
            @('an unlock logged by User32 and by lsass ("Negotiat"): once', @((New-Logon '2026-11-25 08:01:10' 'LAB\Administrator' 7 100), (New-Logon '2026-11-25 08:01:10' 'LAB\Administrator' 7 101 @{ LogonProcess = 'Negotiat'; Address = '-' })), '08:01:10 seen LAB\Administrator, how not said'),
            @('UAC''s split token, two logons linked to each other: once', @((New-Logon '2026-11-20 15:04:44' 'DEV02\labadmin' 2 100 @{ LinkedLogonId = [uint64]101 }), (New-Logon '2026-11-20 15:04:44' 'DEV02\labadmin' 2 101 @{ LinkedLogonId = [uint64]100 })), '15:04:44 sign-in DEV02\labadmin, keyboard'),
            @('Windows'' own DWM-1, a virtual account with an S-1-5-90 SID: left out', @((New-Logon '2026-11-23 17:30:00' 'Window Manager\DWM-1' 2 100 @{ Sid = 'S-1-5-90-0-1'; VirtualAccount = '%%1842' })), ''),
            @('a virtual account with an account SID: left out', @((New-Logon '2026-11-23 17:30:00' 'LAB\svc' 2 100 @{ VirtualAccount = '%%1842' })), ''),
            @('SYSTEM (S-1-5-18): left out', @((New-Logon '2026-11-23 17:30:00' 'NT AUTHORITY\SYSTEM' 2 100 @{ Sid = 'S-1-5-18' })), ''),
            @('a computer account (name$): left out', @((New-Logon '2026-11-23 17:30:00' 'LAB\DEV01$' 2 100)), ''),
            @('setup''s defaultuser0: left out', @((New-Logon '2026-11-08 13:11:00' 'DESKTOP-VK8SRNF\defaultuser0' 2 100)), '')
        )
        foreach ($case in $securityCases) { Test-Same "Recent sign-ins: Security log, $($case[0])" $case[2] (Get-SecurityEvents $case[1]).Text }
        $pair = @((New-Logon '2026-11-20 15:15:37' 'DEV02\labadmin' 2 100 @{ LinkedLogonId = [uint64]101 }), (New-Logon '2026-11-20 15:15:37' 'DEV02\labadmin' 2 101 @{ LinkedLogonId = [uint64]100 }))
        $pairAt = Get-Time '2026-11-20 15:15:37'
        Test-Same 'Recent sign-ins: Security log, both halves signed out within a second (DEV02''s 15:15:37): no session, left out' '' (Get-SecurityEvents $pair $true @{ 100 = $pairAt.AddMilliseconds(9); 101 = $pairAt.AddMilliseconds(9) }).Text
        Test-Same 'Recent sign-ins: Security log, one half signed out at once, the other stayed: kept' '15:15:37 sign-in DEV02\labadmin, keyboard' (Get-SecurityEvents $pair $true @{ 100 = $pairAt.AddMilliseconds(9); 101 = $pairAt.AddSeconds(5) }).Text
        Test-Same 'Recent sign-ins: Security log, signed out 2 seconds later: kept' '15:15:37 sign-in LAB\Administrator, keyboard' (Get-SecurityEvents @((New-Logon '2026-11-20 15:15:37' 'LAB\Administrator' 2 100)) $true @{ 100 = $pairAt.AddSeconds(2) }).Text
        $both = @((New-Logon '2026-11-20 14:48:49' 'DEV02\labadmin' 2 100), (New-Logon '2026-11-25 08:01:10' 'DEV02\labadmin' 7 200))
        $withSession = Get-SecurityEvents $both $false
        Test-Same 'Recent sign-ins: Security log, with the session log read: its unlocks only, no sign-ins counted twice' '08:01:10 seen DEV02\labadmin, how not said' $withSession.Text
        Test-Same 'Recent sign-ins: Security log, each person''s SID named for ProfileList' 'DEV02\labadmin' $withSession.Names['S-1-5-21-1-2-3-1001']
        $endedAtOnce = Get-Method $signIns 'EndedAtOnce'
        Test-Same 'Recent sign-ins: no sign-outs read: every sign-in kept' 'False' ([string]$endedAtOnce.Invoke($null, [object[]]@((New-Logon '2026-11-20 15:15:37' 'LAB\Administrator' 2 100), $null)))
        $addLogoff = Get-Method $signIns 'AddLogoff'
        $offs = [Collections.Generic.Dictionary[uint64, datetime]]::new()
        foreach ($case in @(@('-', '-', '-', '0x10', 0), @('-', '-', '-', '0x10', 5), @('-', '-', '-', 0), @('-', '-', '-', '0x0', 0))) {
            [void]$addLogoff.Invoke($null, [object[]]@($offs, [object[]]@($case[0..($case.Count - 2)]), $logonAt.AddMinutes($case[-1])))
        }
        Test-Same 'Recent sign-ins: sign-outs by logon ID, the first kept, a short one and ID 0 ignored' ('1|' + $logonAt.ToString('HH:mm:ss')) ('{0}|{1:HH:mm:ss}' -f $offs.Count, $offs[[uint64]16])

        # Each person's figures (Summarize), on the session log's and the Security log's events for one device.
        $summarize = Get-Method $signIns 'Summarize'
        function New-SignInEvent([string]$Time, [string]$User, [bool]$SignIn, $Address, [string]$Log = 'Session log') {
            [Activator]::CreateInstance($signInEventType, [object[]]@((Get-Time $Time), $User, $SignIn, $Address, $Log))
        }
        $sessionEvents = New-FakeList $signInEventType @(
            New-SignInEvent '2026-11-20 08:00:00' 'LAB\jdoe' $true 'LOCAL'
            New-SignInEvent '2026-11-21 09:00:00' 'lab\JDOE' $false '192.168.12.42'
            New-SignInEvent '2026-11-22 10:00:00' 'LAB\jdoe' $false $null 'Security log'
            New-SignInEvent '2026-11-22 12:00:00' 'LAB\jdoe' $true '192.168.12.181'
            New-SignInEvent '2026-11-21 23:59:00' 'LAB\night' $true 'LOCAL'
            New-SignInEvent '2026-11-22 00:01:00' 'LAB\night' $false $null
            New-SignInEvent '2026-11-10 17:00:00' 'LAB\carol' $false $null
            New-SignInEvent '2026-10-28 19:20:00' 'DEV01\labadmin' $true 'LOCAL'
            New-SignInEvent '2026-10-28 20:08:00' 'DEV01\labadmin' $false $null
        )
        $people = @($summarize.Invoke($null, [object[]]@('DEV01.lab.test', $sessionEvents)))
        function Format-Person($Person) {
            '{0}|{1}|{2}|{3}|{4:yyyy-MM-dd HH:mm}|{5:yyyy-MM-dd HH:mm}|{6}|{7}|{8}' -f $Person.User, $Person.How, ($Person.Addresses -join ', '), $Person.SignIns, $Person.LastSignIn, $Person.LastSeen, $Person.DaysActive, $(if ($Person.LocalAccount) { 'local' } else { 'domain' }), $Person.Source
        }
        Test-Same 'Recent sign-ins: people, the most recently seen first' 'LAB\jdoe, LAB\night, LAB\carol, DEV01\labadmin' (@(foreach ($person in $people) { $person.User }) -join ', ')
        $summaryCases = @(
            @('keyboard and Remote Desktop, addresses newest first, names in either case one person, 3 days', 'LAB\jdoe|Keyboard and Remote Desktop|192.168.12.181, 192.168.12.42|2|2026-11-22 12:00|2026-11-22 12:00|3|domain|Security log, Session log'),
            @('a session over midnight is active on 2 days', 'LAB\night|Keyboard||1|2026-11-21 23:59|2026-11-22 00:01|2|domain|Session log'),
            @('a session that began before the logs reach: no sign-in, no how', 'LAB\carol|||0||2026-11-10 17:00|1|domain|Session log'),
            @('the device''s own account is local, by its short name', 'DEV01\labadmin|Keyboard||1|2026-10-28 19:20|2026-10-28 20:08|1|local|Session log')
        )
        for ($i = 0; $i -lt $summaryCases.Count; $i++) {
            $got = $(if ($i -lt $people.Count) { Format-Person $people[$i] } else { '(missing)' })
            Test-Same "Recent sign-ins: figures, $($summaryCases[$i][0])" $summaryCases[$i][1] $got
        }

        $isPerson = Get-Method $signIns 'IsPerson'
        $notPeople = @(foreach ($name in 'LAB\DEV01$', 'DESKTOP-VK8SRNF\defaultuser0', 'defaultuser12', 'LAB\', '', $null) { if ($isPerson.Invoke($null, [object[]]@($name))) { "'$name'" } })
        $missedPeople = @(foreach ($name in 'LAB\jdoe', 'jdoe', 'LAB\defaultuserX') { if (-not $isPerson.Invoke($null, [object[]]@($name))) { "'$name'" } })
        Test-Same 'Recent sign-ins: not people: name$, defaultuser0, defaultuser12, no name' '' ($notPeople -join ', ')
        Test-Same 'Recent sign-ins: people: LAB\jdoe, jdoe, LAB\defaultuserX' '' ($missedPeople -join ', ')
        $isAccountSid = Get-Method $signIns 'IsAccountSid'
        Test-Same 'Recent sign-ins: account SIDs are S-1-5-21-, digits only (ProfileList''s SIDs go into a WMI path)' 'True|False|False|False|False|False' (@(foreach ($sid in 'S-1-5-21-1-2-3-1001', 'S-1-5-90-0-1', 'S-1-5-96-0-0', 'S-1-5-18', "S-1-5-21-1-2-3-1001' OR 1=1", $null) { [string]$isAccountSid.Invoke($null, [object[]]@($sid)) }) -join '|')
        $isLocal = Get-Method $signIns 'IsLocalAccount'
        Test-Same 'Recent sign-ins: local accounts: by name, by FQDN; not a domain account, a bare name or none' 'True|True|False|False|False' (@(foreach ($case in @(@('DEV02', 'DEV02\labadmin'), @('dev02.lab.test', 'DEV02\labadmin'), @('DEV02', 'LAB\labadmin'), @('DEV02', 'labadmin'), @('DEV02', $null))) { [string]$isLocal.Invoke($null, [object[]]@($case[0], $case[1])) }) -join '|')
        $profileTime = Get-Method $signIns 'FileTime'
        $loadedAt = Get-Time '2026-11-20 15:19:32'
        # ToFileTime: the time is local, and ProfileList keeps it as UTC ticks.
        $ticks = $loadedAt.ToFileTime()
        $high = [uint32]($ticks -shr 32)
        $low = [uint32]($ticks - ([long]$high -shl 32))
        Test-Same 'Recent sign-ins: a profile load time from its two DWORDs, in local time' '2026-11-20 15:19:32' ('{0:yyyy-MM-dd HH:mm:ss}' -f $profileTime.Invoke($null, [object[]]@($high, $low)))
        Test-Same 'Recent sign-ins: a profile load time: half missing, 0 or past the last date is none' '|||' (@(foreach ($case in @(@($null, $low), @([uint32]0, [uint32]0), @([uint32]::MaxValue, [uint32]::MaxValue), @($high, $null))) { [string]$profileTime.Invoke($null, [object[]]@($case[0], $case[1])) }) -join '|')

        # The columns and the tab, from made-up answers.
        function New-Person([hashtable]$Values) {
            $person = [Activator]::CreateInstance($personType)
            foreach ($name in $Values.Keys) {
                if ($name -eq 'Addresses') { foreach ($address in $Values[$name]) { Add-ToList $person.Addresses $address } }
                else { $personType.GetField($name).SetValue($person, $Values[$name]) }
            }
            $person
        }
        function New-SignInAnswer([hashtable]$Values, $Who, [string[]]$Notes = @()) {
            $made = [Activator]::CreateInstance($answerType)
            foreach ($name in $Values.Keys) { $answerType.GetField($name).SetValue($made, $Values[$name]) }
            foreach ($person in $Who) { Add-ToList $made.People $person }
            foreach ($note in $Notes) { Add-ToList $made.Notes $note }
            $made
        }
        function Format-Columns($Columns) { 'Status: ' + $Columns.Status + ' | ' + (@(foreach ($cell in $Columns.Cells) { '{0}: {1}' -f $cell.Column, $cell.Text }) -join ' | ') }
        $columnsMethod = Get-Method $signIns 'Columns'
        $tableMethod = Get-Method $signIns 'Table'
        $since = Get-Time '2026-10-28 18:51:00'
        $seen = Get-Time '2026-11-30 07:20:22'
        $profileLoaded = Get-Time '2026-09-01 08:30:00'
        $jdoe = New-Person @{ User = 'LAB\jdoe'; Keyboard = $true; RemoteDesktop = $true; Addresses = @('192.168.12.181', '192.168.12.42'); LastSignIn = (Get-Time '2026-11-29 16:16:05'); LastSeen = $seen; SignIns = 21; DaysActive = 30; Source = 'Security log, Session log' }
        $labadmin = New-Person @{ User = 'DEV01\labadmin'; LocalAccount = $true; Keyboard = $true; LastSignIn = (Get-Time '2026-10-28 19:20:00'); LastSeen = (Get-Time '2026-10-28 20:08:00'); SignIns = 1; DaysActive = 1; Source = 'Session log' }
        $old = New-Person @{ User = 'LAB\l8admin'; ProfileLoaded = $profileLoaded; Source = 'Profile' }
        $deviceAnswer = New-SignInAnswer @{ Source = 'Device'; Since = $since } @($jdoe, $labadmin, $old)
        $columns = $columnsMethod.Invoke($null, [object[]]@($deviceAnswer))
        Test-Same 'Recent sign-ins: columns, a device''s answer: the last person seen, the others tagged' ("Status: Online | Last person: LAB\jdoe | Last seen: {0} | How: Keyboard and Remote Desktop from 192.168.12.181, 192.168.12.42 | Others: DEV01\labadmin (local account), LAB\l8admin (profile loaded {1}) | Since: {2} | Source: Device" -f $seen.ToString('g'), $profileLoaded.ToString('d'), $since.ToString('d')) (Format-Columns $columns)
        $dateKeys = @(foreach ($cell in $columns.Cells) { if ($cell.Column -in 'Last seen', 'Since') { $cell.SortKey.GetType().Name } }) -join ', '
        Test-Same 'Recent sign-ins: columns, Last seen and Since sort as dates' 'DateTime, DateTime' $dateKeys
        $wmiAnswer = New-SignInAnswer @{ Source = 'Device (WMI)'; Since = $since } @($old) @('the event log service didn''t answer (The RPC server is unavailable), so the Security log came over WMI, without the session log')
        Test-Same 'Recent sign-ins: columns, nobody in the logs: a profile load is never the last person, and the notes go in Source' ("Status: Online | Last person: Nobody | Last seen:  | How:  | Others: LAB\l8admin (profile loaded {0}) | Since: {1} | Source: Device (WMI); the event log service didn't answer (The RPC server is unavailable), so the Security log came over WMI, without the session log" -f $profileLoaded.ToString('d'), $since.ToString('d')) (Format-Columns $columnsMethod.Invoke($null, [object[]]@($wmiAnswer)))
        $asOf = Get-Time '2026-11-29 11:30:49'
        $siteAnswer = New-SignInAnswer @{ Source = 'Site'; AsOf = $asOf; Offline = 'Not found in DNS' } @(
            (New-Person @{ User = 'DEV02\labadmin'; LocalAccount = $true; Keyboard = $true; Source = 'Site: last keyboard sign-in' }),
            (New-Person @{ User = 'Local accounts'; Affinity = $true; Source = 'Site: user device affinity' }))
        Test-Same 'Recent sign-ins: columns, the site''s answer: the offline reason, keyboard only, as of its last heartbeat' ("Status: Not found in DNS | Last person: DEV02\labadmin (local account) | Last seen:  | How: Keyboard (the site can't see Remote Desktop) | Others: Local accounts (user device affinity) | Since:  | Source: Site as of {0}" -f $asOf.ToString('g')) (Format-Columns $columnsMethod.Invoke($null, [object[]]@($siteAnswer)))
        Test-Same 'Recent sign-ins: columns, the site''s answer with no reason or heartbeat' 'Status: Offline | Last person: Nobody | Last seen:  | How:  | Others:  | Since:  | Source: Site' (Format-Columns $columnsMethod.Invoke($null, [object[]]@((New-SignInAnswer @{ Source = 'Site' } @()))))
        $many = New-SignInAnswer @{ Source = 'Device'; Since = $since } @(foreach ($n in 1..7) { New-Person @{ User = "LAB\user$n"; Keyboard = $true; LastSeen = $seen.AddHours(-$n); SignIns = 1; DaysActive = 1; Source = 'Session log' } })
        $others = @($columnsMethod.Invoke($null, [object[]]@($many)).Cells | Where-Object Column -eq 'Others')[0].Text
        Test-Same 'Recent sign-ins: columns, Others shows five and counts the rest' 'LAB\user2, LAB\user3, LAB\user4, LAB\user5, LAB\user6 (+1 more)' $others

        function Format-Row($Row) { (@(foreach ($cell in $Row) { "$($cell.Text)" }) -join ' | ') }
        $table = $tableMethod.Invoke($null, [object[]]@($deviceAnswer))
        Test-Same 'Recent sign-ins: tab, its columns' 'User, How, Last sign-in, Last seen, Sign-ins, Days active, From, Source' ($table.Columns -join ', ')
        Test-Same 'Recent sign-ins: tab, a person from the logs' ('LAB\jdoe | Keyboard and Remote Desktop from 192.168.12.181, 192.168.12.42 | {0} | {1} | 21 | 30 | 192.168.12.181, 192.168.12.42 | Security log, Session log' -f (Get-Time '2026-11-29 16:16:05').ToString('g'), $seen.ToString('g')) (Format-Row $table.Rows[0])
        Test-Same 'Recent sign-ins: tab, sign-ins and days active sort as numbers' 'Int32, Int32' ('{0}, {1}' -f $table.Rows[0][4].Key.GetType().Name, $table.Rows[0][5].Key.GetType().Name)
        Test-Same 'Recent sign-ins: tab, a profile load: no counts' ('LAB\l8admin | Profile loaded {0} |  |  |  |  |  | Profile' -f $profileLoaded.ToString('g')) (Format-Row $table.Rows[2])
        Test-Same 'Recent sign-ins: tab, the status line says how far back' ("back to {0}, as far as the device's logs reach" -f $since.ToString('g')) $table.Note
        $siteTable = $tableMethod.Invoke($null, [object[]]@($siteAnswer))
        Test-Same 'Recent sign-ins: tab, the site''s answer: no counts' 'DEV02\labadmin (local account) | Keyboard (the site can''t see Remote Desktop) |  |  |  |  |  | Site: last keyboard sign-in' (Format-Row $siteTable.Rows[0])
        Test-Same 'Recent sign-ins: tab, the site''s status line' ("Not found in DNS. Site as of {0}, which sees the keyboard only" -f $asOf.ToString('g')) $siteTable.Note
        Test-Same 'Recent sign-ins: tab, empty logs, and what couldn''t be read' 'the device''s logs are empty; profile list: access denied' ($tableMethod.Invoke($null, [object[]]@((New-SignInAnswer @{ Source = 'Device' } @() @('profile list: access denied'))))).Note

        # Why Isn't It Patched?'s rules (PatchReader.Judge and JudgeSite, 1.2.0.40), on made-up devices: every verdict
        # and their order, "(+N more)", one KB under two IDs, the device's clock, a scan's error, and the site's answer.
        $patchReader = $device.GetType('Layer8.Device.PatchReader', $true)
        $judge = Get-Method $patchReader 'Judge'
        $judgeSite = Get-Method $patchReader 'JudgeSite'
        $patchColumns = Get-Method $patchReader 'Columns'
        # The comma keeps a list a list: PowerShell unrolls one a function returns, and an empty one comes back as nothing.
        function Get-PatchField($Object, [string]$Name) { $Object = $Object.PSObject.BaseObject; , $Object.GetType().GetField($Name).GetValue($Object) }
        function New-PatchObject([string]$TypeName, [hashtable]$Fields) {
            $type = $device.GetType("Layer8.Device.$TypeName", $true)
            $object = [Activator]::CreateInstance($type, $true)
            # BaseObject: a value that came out of a PowerShell function can be wrapped, and reflection wants the value.
            foreach ($name in $Fields.Keys) { $value = $Fields[$name]; if ($null -ne $value) { $value = $value.PSObject.BaseObject }; $type.GetField($name).SetValue($object, $value) }
            $object
        }
        function ConvertTo-Code([string]$Hex) { [Convert]::ToUInt32($Hex, 16) }
        $patchNow = [datetime]'2026-11-30 12:00'
        $id1 = '00000000-0000-4000-8000-000000000001'
        $id2 = '00000000-0000-4000-8000-000000000002'
        $id3 = '00000000-0000-4000-8000-000000000003'
        $dep1 = '00000000-0000-4000-8000-0000000000d1'
        # One made-up device. Missing: @(id, KB) pairs; Agent: hashtables of AgentUpdate's fields plus Assignments;
        # Deployments: hashtables of Deployment's; Windows: @(start, end) pairs; Site: id to SiteUpdate's fields.
        function New-PatchFacts([hashtable]$Spec) {
            # BaseObject: the function's output comes back wrapped, and SetValue on the wrapper fails ("Object does not match target type").
            $facts = (New-PatchObject 'PatchFacts' @{ Now = $patchNow; DeviceNow = $patchNow; LastScan = $patchNow.AddDays(-1); NotScanningDays = [int]14; LowDiskGB = [int]10 }).PSObject.BaseObject
            foreach ($key in $Spec.Keys) {
                $value = $Spec[$key]
                switch ($key) {
                    'Missing' { foreach ($pair in $value) { (Get-PatchField $facts 'Missing').Add((New-PatchObject 'NeededUpdate' @{ Id = $pair[0]; Kb = $pair[1] })) } }
                    'Agent' {
                        foreach ($fields in $value) {
                            $copy = @{} + $fields
                            $assignments = $copy['Assignments']; $copy.Remove('Assignments')
                            $agent = (New-PatchObject 'AgentUpdate' $copy).PSObject.BaseObject
                            foreach ($assignment in @($assignments)) { if ($assignment) { (Get-PatchField $agent 'Assignments').Add($assignment) } }
                            (Get-PatchField $facts 'Agent').Add($fields.Id, $agent)
                        }
                    }
                    'Deployments' { foreach ($fields in $value) { (Get-PatchField $facts 'Deployments').Add($fields.Id, (New-PatchObject 'Deployment' $fields)) } }
                    'Windows' { foreach ($pair in $value) { (Get-PatchField $facts 'Windows').Add((New-PatchObject 'ServiceWindow' @{ Start = $pair[0]; End = $pair[1] })) } }
                    'Site' { foreach ($siteId in $value.Keys) { (Get-PatchField $facts 'Site').Add($siteId, (New-PatchObject 'SiteUpdate' $value[$siteId])) } }
                    'InstalledKbs' {
                        $kbs = New-Object 'System.Collections.Generic.Dictionary[string,string]' ([StringComparer]::OrdinalIgnoreCase)
                        foreach ($kb in $value.Keys) { $kbs.Add($kb, $value[$kb]) }
                        $facts.GetType().GetField('InstalledKbs').SetValue($facts, $kbs)
                    }
                    default { if ($null -ne $value) { $value = $value.PSObject.BaseObject }; $facts.GetType().GetField($key).SetValue($facts, $value) }
                }
            }
            $facts
        }
        # The answer's verdict, Why and Missing column for one made-up device, against what they should be.
        function Test-Patch([string]$Check, [hashtable]$Spec, [string]$Verdict, [string[]]$WhyHas, [string]$Missing) {
            try {
                $facts = New-PatchFacts $Spec
                $answer = $judge.Invoke($null, [object[]]@($facts.PSObject.BaseObject))
                $columns = $patchColumns.Invoke($null, [object[]]@($answer.PSObject.BaseObject))
                $why = [string](Get-PatchField $answer 'Why')
                $name = [string](Get-PatchField $answer 'VerdictName')
                $missingText = "$(@($columns.Cells | Where-Object Column -eq 'Missing' | ForEach-Object Text))"
                $wrong = New-Object System.Collections.Generic.List[string]
                if ($name -cne $Verdict) { $wrong.Add("verdict '$name', expected '$Verdict'") }
                foreach ($part in $WhyHas) { if (-not $why.Contains($part)) { $wrong.Add("Why doesn't say '$part'") } }
                if ($Missing -and $missingText -cne $Missing) { $wrong.Add("Missing '$missingText', expected '$Missing'") }
                if ($wrong.Count) { Add-Check FAIL "Why isn't it patched: $Check" (($wrong -join '; ') + " (Why: $why)") }
                else { Add-Check PASS "Why isn't it patched: $Check" "$name`: $why" }
                $answer
            }
            catch { Add-Check FAIL "Why isn't it patched: $Check" "it threw: $(Get-Message $_.Exception)" }
        }
        $required = { param($state, [uint32]$code = 0, $percent = 0) @{ Id = $id1; Kb = 'KB1000001'; Missing = $true; State = [int]$state; Error = $code; Percent = [int]$percent; Assignments = @($dep1) } }
        $deployment = { param($deadline, $start = $null, $override = $false) $fields = @{ Id = $dep1; Name = 'Patch Tuesday'; OverrideWindows = [bool]$override }; if ($deadline) { $fields.Deadline = [datetime]$deadline }; if ($start) { $fields.Start = [datetime]$start }; $fields }

        [void](Test-Patch 'no client' @{ NoClient = $true } 'No client' @('No ConfigMgr client'))
        [void](Test-Patch 'client service stopped' @{ ClientService = 'Stopped'; ClientServiceStart = 'Auto' } 'No client' @('(SMS Agent Host) is stopped', 'Fix > Restart SMS Agent Host Service', 'starts late on purpose'))
        [void](Test-Patch 'client service stopped and disabled' @{ ClientService = 'Stopped'; ClientServiceStart = 'Disabled' } 'No client' @('stopped and disabled', 'Automatic (Delayed Start)'))
        [void](Test-Patch 'client service still starting' @{ ClientService = 'Start Pending'; ClientServiceStart = 'Auto' } 'No client' @('still starting'))
        [void](Test-Patch 'client service paused: no fix it would ignore' @{ ClientService = 'Paused'; ClientServiceStart = 'Auto' } 'No client' @("isn't running (Paused)"))
        [void](Test-Patch 'software updates turned off' @{ UpdatesOff = $true } 'Updates turned off' @('turn software updates off'))
        [void](Test-Patch 'never scanned' @{ LastScan = $null } 'Not scanning' @('never finished', 'Software Updates Scan Cycle'))
        [void](Test-Patch 'last scan 20 days ago, at 14' @{ LastScan = $patchNow.AddDays(-20) } 'Not scanning' @('20 days ago'))
        [void](Test-Patch 'last scan failed, with its code' @{ ScanState = [int]5; ScanStateTime = $patchNow.AddHours(-1); ScanError = (ConvertTo-Code '80244022') } 'Not scanning' @('failed', '0x80244022', 'WUAHandler.log'))
        [void](Test-Patch 'a failure older than the last scan doesn''t count' @{ ScanState = [int]5; ScanStateTime = $patchNow.AddDays(-3) } 'Patched' @('found nothing'))
        [void](Test-Patch 'restart pending, over a not deployed update' @{ Restart = 'ConfigMgr'; Missing = @(, @($id1, 'KB1000001')) } 'Restart pending' @('ConfigMgr', 'Restart Computer', 'also: Not deployed'))
        [void](Test-Patch 'scan disagrees: Windows has the KB' @{ Missing = @(, @($id1, 'KB1000001')); InstalledKbs = @{ 'KB1000001' = '11/14/2026' } } 'Scan disagrees with Windows' @('KB1000001', 'installed on 11/14/2026'))
        [void](Test-Patch 'scan disagrees: the agent installed it' @{ Missing = @(, @($id1, 'KB1000001')); Agent = @((& $required 12)) } 'Scan disagrees with Windows' @('the client installed it'))
        [void](Test-Patch 'install failed, with its code' @{ Agent = @((& $required 13 (ConvertTo-Code '80070643'))) } 'Install failed' @('KB1000001', '0x80070643'))
        [void](Test-Patch 'failed and retrying' @{ Agent = @((& $required 21 (ConvertTo-Code '80070643'))) } 'Install failed' @('will retry'))
        [void](Test-Patch 'content not found is Content, not a failure' @{ Agent = @((& $required 13 (ConvertTo-Code '87D00607'))) } 'Content' @('0x87D00607'))
        [void](Test-Patch 'cache too small is Content' @{ Agent = @((& $required 13 (ConvertTo-Code '87D01201'))) } 'Content' @('0x87D01201'))
        [void](Test-Patch 'waiting for a maintenance window (client state)' @{ Agent = @((& $required 14)); Windows = @(, @($patchNow.AddHours(10), $patchNow.AddHours(12))) } 'Waiting for a maintenance window' @('next window'))
        [void](Test-Patch 'past its deadline, outside every window' @{ Agent = @((& $required 0)); Deployments = @((& $deployment $patchNow.AddDays(-1))); Windows = @(, @($patchNow.AddHours(10), $patchNow.AddHours(12))) } 'Waiting for a maintenance window' @('deadline passed', 'next window'))
        [void](Test-Patch 'past its deadline, inside a window: overdue' @{ Agent = @((& $required 0)); Deployments = @((& $deployment $patchNow.AddDays(-1))); Windows = @(, @($patchNow.AddHours(-1), $patchNow.AddHours(1))) } 'Overdue, not started' @('Deployment Evaluation Cycle'))
        [void](Test-Patch 'a deployment that overrides windows: overdue' @{ Agent = @((& $required 0)); Deployments = @((& $deployment $patchNow.AddDays(-1) $null $true)); Windows = @(, @($patchNow.AddHours(10), $patchNow.AddHours(12))) } 'Overdue, not started' @('deadline passed'))
        [void](Test-Patch 'past its deadline, no windows: overdue' @{ Agent = @((& $required 0)); Deployments = @((& $deployment $patchNow.AddDays(-1))) } 'Overdue, not started' @('hasn''t started it'))
        [void](Test-Patch 'downloading' @{ Agent = @((& $required 5 0 40)) } 'Content' @('downloading, 40%'))
        [void](Test-Patch 'content in no package' @{ Agent = @((& $required 0)); Deployments = @((& $deployment $patchNow.AddDays(-1))); Site = @{ $id1 = @{ Kb = 'KB1000001'; ContentProvisioned = $false } } } 'Content' @('isn''t in any deployment package'))
        $lowDisk = Test-Patch 'downloading with C: below low disk' @{ Agent = @((& $required 5 0 10)); FreeGB = [double]2 } 'Content' @('(+1 more)')
        if ($lowDisk) { Test-Text 'Why isn''t it patched: low disk named among the reasons' (@(foreach ($reason in (Get-PatchField $lowDisk 'Reasons')) { Get-PatchField $reason 'Text' }) -join ' | ') 'C: has 2.0 GB free' }
        [void](Test-Patch 'installing' @{ Agent = @((& $required 7)) } 'In progress' @('installing'))
        [void](Test-Patch 'waiting for the user to sign off' @{ Agent = @((& $required 16)) } 'In progress' @('sign off'))
        [void](Test-Patch 'deadline ahead' @{ Agent = @((& $required 0)); Deployments = @((& $deployment $patchNow.AddDays(2))) } 'Not due yet' @('deadline', 'device time'))
        [void](Test-Patch 'deployment not started yet' @{ Agent = @((& $required 0)); Deployments = @((& $deployment $null $patchNow.AddDays(1))) } 'Not due yet' @('starts'))
        [void](Test-Patch 'available, no deadline' @{ Agent = @((& $required 0)); Deployments = @((& $deployment $null)) } 'Available only' @('Software Center'))
        [void](Test-Patch 'needed, not deployed' @{ Missing = @(, @($id1, 'KB1000001')) } 'Not deployed' @('no deployment targets it') '0 deployed, 1 not deployed')
        [void](Test-Patch 'superseded and not deployed: left out' @{ Missing = @(, @($id1, 'KB1000001')); Site = @{ $id1 = @{ Kb = 'KB1000001'; Superseded = $true; ContentProvisioned = $true } } } 'Patched' @() 'None (+1 superseded or expired, left out)')
        [void](Test-Patch 'nothing missing' @{} 'Patched' @('found nothing') 'None')
        [void](Test-Patch 'the order: failed beats not due and not deployed' @{ Missing = @(@($id2, 'KB1000002'), @($id3, 'KB1000003')); Agent = @((& $required 13 (ConvertTo-Code '80070643')), @{ Id = $id2; Kb = 'KB1000002'; Missing = $true; State = [int]0; Assignments = @($dep1) }); Deployments = @((& $deployment $patchNow.AddDays(2))) } 'Install failed' @('KB1000001', 'also: Not due yet, Not deployed') '2 deployed, 1 not deployed')
        [void](Test-Patch 'two of one verdict' @{ Missing = @(@($id1, 'KB1000001'), @($id2, 'KB1000002')) } 'Not deployed' @('(+1 more)') '0 deployed, 2 not deployed')
        [void](Test-Patch 'one KB under two IDs counts once, as deployed' @{ Missing = @(@($id1, 'KB5132061'), @($id2, 'KB5132061')); Agent = @(@{ Id = $id1; Kb = 'KB5132061'; State = [int]0; Assignments = @($dep1) }); Deployments = @((& $deployment $null)) } 'Available only' @('KB5132061') '1 deployed, 0 not deployed')

        $clock = Get-Method $patchReader 'DeviceClock'
        Test-Same 'Why isn''t it patched: a client time marked +000 is the device''s clock' '2026-11-30 22:00' ($clock.Invoke($null, [object[]]@('20261130220000.000000+000'))).ToString('yyyy-MM-dd HH:mm')
        Test-Same 'Why isn''t it patched: a client time marked +*** too' '2026-11-14 14:38' ($clock.Invoke($null, [object[]]@('20261114143800.000000+***'))).ToString('yyyy-MM-dd HH:mm')
        Test-Same 'Why isn''t it patched: the agent''s "no deadline" is none' $null $clock.Invoke($null, [object[]]@('19691231180000.000000+000'))
        $scanError = Get-Method $patchReader 'ScanErrorIn'
        Test-Same 'Why isn''t it patched: a completed scan''s parameters carry no error' '0' $scanError.Invoke($null, [object[]]@(, [string[]]@('1', 'http://CM01.lab.internal:8530')))
        Test-Same 'Why isn''t it patched: a scan error in hex' ((ConvertTo-Code '80244022').ToString()) $scanError.Invoke($null, [object[]]@(, [string[]]@('0x80244022', 'x')))
        Test-Same 'Why isn''t it patched: a scan error as a negative number' ((ConvertTo-Code '80244022').ToString()) $scanError.Invoke($null, [object[]]@('-2145107934'))
        $missingText = Get-Method $patchReader 'MissingText'
        Test-Same 'Why isn''t it patched: Missing, every part' '1 deployed, 2 not deployed (+3 superseded or expired, left out)' $missingText.Invoke($null, [object[]]@([int]1, [int]2, [int]3))

        # The site's answer for an offline device: always Can't reach, with the site's best reason in Why.
        function Test-PatchSite([string]$Check, [hashtable]$Fields, $Required, [string[]]$WhyHas) {
            try {
                $all = @{ Found = $true; IsClient = $true; Now = $patchNow; LastPolicyRequest = $patchNow.AddHours(-3) }
                foreach ($key in $Fields.Keys) { $all[$key] = $Fields[$key] }
                $facts = (New-PatchObject 'SitePatchFacts' $all).PSObject.BaseObject
                foreach ($fields in @($Required)) { if ($fields) { (Get-PatchField $facts 'Required').Add((New-PatchObject 'SiteRequired' $fields).PSObject.BaseObject) } }
                $answer = $judgeSite.Invoke($null, [object[]]@($facts.PSObject.BaseObject))
                $columns = $patchColumns.Invoke($null, [object[]]@($answer.PSObject.BaseObject))
                $cells = @{}
                foreach ($cell in $columns.Cells) { $cells[$cell.Column] = $cell.Text }
                $wrong = New-Object System.Collections.Generic.List[string]
                if ($cells['Verdict'] -cne "Can't reach") { $wrong.Add("verdict '$($cells['Verdict'])'") }
                foreach ($part in $WhyHas) { if (-not $cells['Why'].Contains($part)) { $wrong.Add("Why doesn't say '$part'") } }
                if ($cells['Last scan'] -cne 'Unknown (offline)') { $wrong.Add("Last scan '$($cells['Last scan'])'") }
                if ($cells['Source'] -cne ('Site as of ' + $patchNow.AddHours(-3).ToString('g'))) { $wrong.Add("Source '$($cells['Source'])'") }
                if ($wrong.Count) { Add-Check FAIL "Why isn't it patched, offline: $Check" (($wrong -join '; ') + " (Why: $($cells['Why']))") }
                else { Add-Check PASS "Why isn't it patched, offline: $Check" $cells['Why'] }
            }
            catch { Add-Check FAIL "Why isn't it patched, offline: $Check" "it threw: $(Get-Message $_.Exception)" }
        }
        Test-PatchSite 'no client record' @{ IsClient = $false } $null @("The site's last word", 'No client')
        Test-PatchSite 'its client check failed' @{ CheckPass = [int]2 } $null @('Client check failed')
        Test-PatchSite 'nothing required' @{} $null @('Patched')
        Test-PatchSite 'failed to install, with the deployment''s code' @{} @{ CiId = [int]1; Kb = 'KB1000001'; Enforcement = [int]11; Error = (ConvertTo-Code '80070643'); Deployed = $true } @('Install failed', 'KB1000001', '0x80070643')
        Test-PatchSite 'installed, but required: as DEV01' @{} @{ CiId = [int]1; Kb = 'KB5132061'; Enforcement = [int]10; Deployed = $true } @('Scan disagrees with Windows', 'KB5132061')
        Test-PatchSite 'waiting for content' @{} @{ CiId = [int]1; Kb = 'KB1000001'; Enforcement = [int]2; Deployed = $true } @('Content', 'waiting for its content')
        Test-PatchSite 'past its deadline, nothing started' @{} @{ CiId = [int]1; Kb = 'KB1000001'; Deployed = $true; Deadline = $patchNow.AddDays(-2); ContentProvisioned = $true } @('Overdue, not started')
        Test-PatchSite 'required, superseded and not deployed: left out' @{} @{ CiId = [int]1; Kb = 'KB1000001'; Superseded = $true } @('Patched')
        Test-PatchSite 'a deadline in the device''s local time says so' @{} @{ CiId = [int]1; Kb = 'KB1000001'; Deployed = $true; Deadline = $patchNow.AddDays(2); DeadlineDeviceTime = $true; ContentProvisioned = $true } @('Not due yet', "the device's local time")
        Test-PatchSite 'a start in the device''s local time says so' @{} @{ CiId = [int]1; Kb = 'KB1000001'; Deployed = $true; Started = $false; StartDeviceTime = $true; ContentProvisioned = $true } @("hasn't started yet", "the device's local time")
        # A deployment's times from the site (1.4.0): UTC ones onto this computer's clock, local ones as typed.
        $siteTime = Get-Method $patchReader 'SiteDeploymentTime'
        $typed = [datetime]::SpecifyKind([datetime]'2026-12-05 03:00', 'Unspecified')
        Test-Same 'Why isn''t it patched, offline: a UTC deployment time goes onto this computer''s clock' ([datetime]::SpecifyKind($typed, 'Utc').ToLocalTime().ToString('o')) ($siteTime.Invoke($null, [object[]]@([Nullable[datetime]]$typed, $true))).ToString('o')
        Test-Same 'Why isn''t it patched, offline: a local-time deployment time stays as typed' '2026-12-05 03:00' ($siteTime.Invoke($null, [object[]]@([Nullable[datetime]]$typed, $false))).ToString('yyyy-MM-dd HH:mm')
        Test-Same 'Why isn''t it patched, offline: an empty deployment time (1970) is none' '' ([string]$siteTime.Invoke($null, [object[]]@([Nullable[datetime]][datetime]'1970-01-01', $true)))
        # Check Pending Restart (1.5): the file rename count, the next window, the site's answer.
        $restartReader = $device.GetType('Layer8.Device.RestartReader', $true)
        $countRenames = Get-Method $restartReader 'CountRenames'
        Test-Same 'Check pending restart: file renames count the sources' '2' $countRenames.Invoke($null, [object[]]@(, [string[]]@('\??\C:\a.tmp', '', '\??\C:\b.tmp', '\??\C:\c.dll')))
        Test-Same 'Check pending restart: no rename list is none' '0' $countRenames.Invoke($null, [object[]]@($null))
        $windowText = Get-Method $restartReader 'WindowText'
        $windows = New-Object 'System.Collections.Generic.List[System.Collections.Generic.KeyValuePair[datetime,datetime]]'
        Test-Same 'Check pending restart: no maintenance windows' 'Any time (no maintenance windows)' $windowText.Invoke($null, [object[]]@($windows.PSObject.BaseObject, $patchNow))
        $windows.Add((New-Object 'System.Collections.Generic.KeyValuePair[datetime,datetime]' $patchNow.AddHours(-1), $patchNow.AddHours(2)))
        Test-Same 'Check pending restart: a window open now' ('Open now, until ' + $patchNow.AddHours(2).ToString('g')) $windowText.Invoke($null, [object[]]@($windows.PSObject.BaseObject, $patchNow))
        $windows.Clear()
        $windows.Add((New-Object 'System.Collections.Generic.KeyValuePair[datetime,datetime]' $patchNow.AddDays(1), $patchNow.AddDays(1).AddHours(3)))
        $windows.Add((New-Object 'System.Collections.Generic.KeyValuePair[datetime,datetime]' $patchNow.AddDays(3), $patchNow.AddDays(3).AddHours(3)))
        Test-Same 'Check pending restart: the next window' $patchNow.AddDays(1).ToString('g') $windowText.Invoke($null, [object[]]@($windows.PSObject.BaseObject, $patchNow))
        $windows.Clear()
        $windows.Add((New-Object 'System.Collections.Generic.KeyValuePair[datetime,datetime]' $patchNow.AddDays(-2), $patchNow.AddDays(-2).AddHours(3)))
        Test-Same 'Check pending restart: only past windows' 'None ahead' $windowText.Invoke($null, [object[]]@($windows.PSObject.BaseObject, $patchNow))
        $siteAnswer = Get-Method $restartReader 'SiteAnswer'
        $restartColumns = Get-Method $restartReader 'Columns'
        function Get-RestartSiteCells($Contact) {
            $columns = $restartColumns.Invoke($null, [object[]]@($siteAnswer.Invoke($null, [object[]]@($Contact)).PSObject.BaseObject))
            $cells = @{}
            foreach ($cell in $columns.Cells) { $cells[$cell.Column] = $cell.Text }
            $cells
        }
        try {
            $seen = [datetime]::SpecifyKind($patchNow, 'Utc')
            $cells = Get-RestartSiteCells (New-PatchObject 'SiteContact' @{ RestartFlags = [int]5; LastSeen = $seen }).PSObject.BaseObject
            Test-Same 'Check pending restart, offline: the site''s flags name each reason' ('Yes | ConfigMgr; Windows Update | Site as of ' + $seen.ToLocalTime().ToString('g')) ($cells['Pending'] + ' | ' + $cells['Reasons'] + ' | ' + $cells['Source'])
            $cells = Get-RestartSiteCells (New-PatchObject 'SiteContact' @{ RestartFlags = [int]0; LastSeen = $seen }).PSObject.BaseObject
            Test-Same 'Check pending restart, offline: flags 0 is nothing pending' 'No | None' ($cells['Pending'] + ' | ' + $cells['Reasons'])
            $cells = Get-RestartSiteCells (New-PatchObject 'SiteContact' @{ LastSeen = $seen }).PSObject.BaseObject
            Test-Same 'Check pending restart, offline: no flags is unknown' 'Unknown | The site doesn''t know' ($cells['Pending'] + ' | ' + $cells['Reasons'])
            $cells = Get-RestartSiteCells $null
            Test-Same 'Check pending restart, offline: no site record' 'Unknown | The site has no record of it | Site' ($cells['Pending'] + ' | ' + $cells['Reasons'] + ' | ' + $cells['Source'])
        }
        catch { Add-Check FAIL 'Check pending restart, offline: the site''s answer' "it threw: $(Get-Message $_.Exception)" }

        # Share your settings (1.4.0): an export imports back with nothing changed, a value that can't be read and a
        # name Layer8 doesn't know are left alone, and a file with a DTD is refused. Nothing here changes a setting.
        $settingsType = $utility.Assembly.GetType('Layer8.Layer8Settings', $true)
        [string]$settingsFile = Join-Path $Work 'Layer8 Settings.xml'
        try {
            [void](Get-Method $settingsType 'Export').Invoke($null, [object[]]@($settingsFile))
            $import = Get-Method $settingsType 'Import'
            $lines = @($import.Invoke($null, [object[]]@($settingsFile)))
            $changed = @($lines | Where-Object { $_ -notmatch ': already ' })
            if ($lines.Count -lt 12) { Add-Check FAIL 'Settings file: an export imports back unchanged' "only $($lines.Count) settings in it: $($lines -join '; ')" }
            elseif ($changed) { Add-Check FAIL 'Settings file: an export imports back unchanged' ($changed -join '; ') }
            else { Add-Check PASS 'Settings file: an export imports back unchanged' "$($lines.Count) settings" }
            Test-Text 'Settings file: the log level isn''t in it' ([string](-not ([IO.File]::ReadAllText($settingsFile) -match 'LogLevel'))) 'True'
            [IO.File]::WriteAllText($settingsFile, '<Layer8Settings version="1"><Setting name="WindowsBuild">not a build</Setting><Setting name="MadeUp">1</Setting></Layer8Settings>')
            $lines = @($import.Invoke($null, [object[]]@($settingsFile)))
            Test-Text 'Settings file: a value that can''t be read is kept as it was' ($lines -join '; ') 'isn''t a Windows build, kept'
            Test-Text 'Settings file: a name Layer8 doesn''t know is left out' ($lines -join '; ') 'MadeUp: not a setting this version of Layer8 knows'
            [IO.File]::WriteAllText($settingsFile, '<!DOCTYPE Layer8Settings [<!ENTITY a "x">]><Layer8Settings version="1"><Setting name="DevicesAtOnce">&a;</Setting></Layer8Settings>')
            try { [void]$import.Invoke($null, [object[]]@($settingsFile)); $refused = $null } catch { $refused = Get-Message $_.Exception }
            Test-Text 'Settings file: a DTD is refused' $refused 'DTD'
        }
        catch { Add-Check FAIL 'Settings file' "it threw: $(Get-Message $_.Exception)" }

        # Ctrl+C in a list, and a failure with no message.
        Add-Type -AssemblyName System.Windows.Forms
        $list = New-Object Windows.Forms.ListView
        # Selection is only kept once the list has a window handle, as it always has in the console.
        [void]$list.Handle
        foreach ($row in @(@('Contoso', 'Driver A', '1.0'), @('Fabrikam', 'Driver B', '2.0'))) { [void]$list.Items.Add((New-Object Windows.Forms.ListViewItem -ArgumentList (, [string[]]$row))) }
        $rowsText = Get-Method $utility 'SelectedRowsText'
        Test-Same 'List copy: nothing selected copies nothing' '' $rowsText.Invoke($null, [object[]]@($list.PSObject.BaseObject))
        $list.Items[0].Selected = $true
        $list.Items[1].Selected = $true
        Test-Same 'List copy: rows by line, columns by tab' "Contoso`tDriver A`t1.0`r`nFabrikam`tDriver B`t2.0" $rowsText.Invoke($null, [object[]]@($list.PSObject.BaseObject))
        $list.Dispose()
        $describeFailure = Get-Method ($device.GetType('Layer8.Device.DeviceProgressDialog', $true)) 'DescribeFailure'
        [object[]]$failure = @('DEV02', [Exception]::new(''), $false)
        Test-Same 'Progress dialog: a failure with no message names what failed' 'Error: Exception' $describeFailure.Invoke($null, $failure)

        # Layer8 > Reports (1.6.0): the address each menu entry opens. Only the device name or collection ID goes on
        # it, escaped; the role-based parameters never do (the report server applies the admin's own access).
        $reportUrl = $device.GetType('Layer8.Device.ReportUrl', $true)
        $buildUrl = Get-Method $reportUrl 'Build'
        Test-Same 'Reports: device address' 'http://cm01/ReportServer?/ConfigMgr_LAB/Layer8/Device%20one-pager&rs:Command=Render&DeviceName=DEV%2002' $buildUrl.Invoke($null, [object[]]@('http://cm01/ReportServer/', 'ConfigMgr_LAB', 'Device one-pager', 'DEV 02', 0))
        Test-Same 'Reports: collection address' 'https://rs.contoso.com/ReportServer?/ConfigMgr_ABC/Layer8/Executive%20summary&rs:Command=Render&CollID=SMS00001' $buildUrl.Invoke($null, [object[]]@('https://rs.contoso.com/ReportServer', 'ConfigMgr_ABC', 'Executive summary', 'SMS00001', 16777220))
        Test-Same 'Reports: a value with & or = stays one value' 'http://cm01/ReportServer?/ConfigMgr_LAB/Layer8/Client%20health&rs:Command=Render&CollID=A%26UserSIDs%3Ddisabled' $buildUrl.Invoke($null, [object[]]@('http://cm01/ReportServer', 'ConfigMgr_LAB', 'Client health', 'A&UserSIDs=disabled', 0))
        $refused = try { [void]$buildUrl.Invoke($null, [object[]]@('http://cm01/ReportServer', 'ConfigMgr_LAB', 'Some other report', 'X', 0)); 'opened' } catch { 'refused' }
        Test-Same 'Reports: only Layer8 reports' 'refused' $refused
        Test-Same 'Reports: a device report opens the record that was clicked' 'http://cm01/ReportServer?/ConfigMgr_LAB/Layer8/Device%20details&rs:Command=Render&DeviceName=DEV02&RecordID=16777220' $buildUrl.Invoke($null, [object[]]@('http://cm01/ReportServer', 'ConfigMgr_LAB', 'Device details', 'DEV02', 16777220))
        # 1.6.0's folder (no Dashboard, no Device details) beside a current one: which reports are there, and whether
        # the device reports take a record ID (1.6.0's refuse an address with one).
        $lists = Get-Method $reportUrl 'Lists'
        $takesId = Get-Method $reportUrl 'TakesRecordId'
        $old = '<A HREF="?x">Device one-pager</A> <A HREF="?y">Executive summary</A>'
        $new = "$old <A HREF=""?z"">Dashboard</A> <A HREF=""?w"">Device details</A>"
        Test-Same 'Reports: what a folder listing has' 'True|False|True|False' ((@(@($old, 'Device one-pager'), @($old, 'Dashboard'), @($new, 'Dashboard'), @('', 'Dashboard')) | ForEach-Object { $lists.Invoke($null, [object[]]@([string]$_[0], [string]$_[1])) }) -join '|')
        Test-Same 'Reports: a record ID only for reports that take one' 'False|True' ((@($old, $new) | ForEach-Object { $takesId.Invoke($null, [object[]]@([string]$_)) }) -join '|')
        $browse = Get-Method $reportUrl 'Browse'
        Test-Same 'Reports: All Layer8 reports opens the portal folder' 'http://cm01/Reports/browse/ConfigMgr_LAB/Layer8' $browse.Invoke($null, [object[]]@('http://cm01/Reports/', 'http://cm01/ReportServer', 'ConfigMgr_LAB'))
        Test-Same 'Reports: All Layer8 reports without a portal address lists the folder' 'http://cm01/ReportServer?/ConfigMgr_LAB/Layer8&rs:Command=ListChildren' $browse.Invoke($null, [object[]]@($null, 'http://cm01/ReportServer', 'ConfigMgr_LAB'))
        $portalFrom = Get-Method $reportUrl 'PortalFromServer'
        Test-Same 'Reports: portal address worked out from the report server' 'http://cm01/Reports|https://rs.contoso.com/Reports_SSRS|' ((@('http://cm01/ReportServer/', 'https://rs.contoso.com/ReportServer_SSRS', 'http://cm01/ReportServerX') | ForEach-Object { $portalFrom.Invoke($null, [object[]]@([string]$_)) }) -join '|')
        $isUrl = Get-Method ($layer8.GetType('Layer8.Layer8Settings', $true)) 'IsReportServerUrl'
        Test-Same 'Reports setting: takes an http or https address' 'True|True|False|False|False' ((@('http://cm01/ReportServer', 'https://rs.contoso.com/ReportServer', 'cm01', 'file://cm01/x', 'http://cm01/ReportServer?x=1') | ForEach-Object { $isUrl.Invoke($null, [object[]]@([string]$_)) }) -join '|')
    }
    catch {
        Add-Check FAIL 'The library checks stopped' "script error: $(Get-Message $_.Exception)"
    }
    $out
}

function Test-Library {
    if (-not $consoleBin) { Add-Result SKIP 'Library' 'no ConfigMgr console on this computer (SMS_ADMIN_UI_PATH)'; return }
    foreach ($dll in $dlls) { if (-not (Test-Path -LiteralPath (Join-Path $buildDir $dll))) { Add-Result FAIL 'Library' "$dll isn't in Build\Release: run tools\Build-Layer8Msi.ps1"; return } }
    $libraryWork = Join-Path $work 'library'
    New-Item -ItemType Directory -Path $libraryWork | Out-Null
    # A job's PowerShell process is a fresh one: -RunAs32 makes it 32-bit, and it loads no profile.
    $job = Start-Job -RunAs32 -ScriptBlock $libraryChecks -ArgumentList $buildDir, $consoleBin, $LenovoCatalog, $libraryWork, $resolverSource
    foreach ($check in @(Receive-Job -Job $job -Wait -AutoRemoveJob)) { Add-Result $check.Result $check.Check $check.Detail }
}

# --- Settings ---------------------------------------------------------------------------------------------------------

# Layer8 Settings as Layer8 reads them: its defaults and limits from Layer8Settings.cs, its values from HKCU.
function Get-Layer8Settings {
    $source = Get-Content -LiteralPath (Join-Path $repo 'Layer8\Layer8Settings.cs') -Raw
    $const = @{}
    foreach ($match in [regex]::Matches($source, 'public const int (\w+) = (\d+);')) { $const[$match.Groups[1].Value] = [int]$match.Groups[2].Value }
    $defaultBuild = [regex]::Match($source, 'DefaultWindowsBuild = "([0-9.]+)"').Groups[1].Value
    $defaultReachable = [regex]::Match($source, 'DefaultCheckReachable = (true|false)').Groups[1].Value -eq 'true'
    $key = Get-ItemProperty -LiteralPath 'HKCU:\SOFTWARE\Layer8' -ErrorAction SilentlyContinue

    $readInt = {
        param([string]$Name, [int]$Fallback, [int]$Min, [int]$Max)
        $value = $null
        if ($key) { $value = $key.$Name }
        $number = 0
        if ($value -is [int]) { $number = $value }
        elseif (-not ($value -is [string] -and [int]::TryParse($value.Trim(), [ref]$number))) { return $Fallback }
        [Math]::Max($Min, [Math]::Min($Max, $number))
    }
    $settings = [ordered]@{}
    foreach ($name in 'LowDiskGB', 'LongUptimeDays', 'NotReportingDays', 'BlueScreenDays', 'NotScanningDays', 'ADNotSeenDays', 'DevicesAtOnce', 'ConfirmAbove', 'ReachableSeconds', 'BatteryWornPercent', 'OldProfileDays') {
        $settings[$name] = & $readInt $name $const["Default$name"] $const["Min$name"] $const["Max$name"]
        $settings["Default$name"] = $const["Default$name"]
    }
    $reachableDefault = 0
    if ($defaultReachable) { $reachableDefault = 1 }
    $settings['CheckReachable'] = (& $readInt 'CheckReachable' $reachableDefault 0 1) -eq 1

    # A build alone or a build and revision ("26100", "26300.9999"), as Layer8Settings.TryParseWindowsBuild takes it.
    $buildText = $null
    if ($key) { $buildText = $key.WindowsBuild }
    $buildMatch = [regex]::Match([string]$buildText, '^\s*(\d{5})(?:\.(\d{1,6}))?\s*$')
    if (-not $buildMatch.Success -or [int]$buildMatch.Groups[1].Value -lt $const['MinWindowsBuild']) { $buildText = $defaultBuild; $buildMatch = [regex]::Match($defaultBuild, '^(\d{5})(?:\.(\d{1,6}))?$') }
    $revision = 0
    if ($buildMatch.Groups[2].Success) { $revision = [int]$buildMatch.Groups[2].Value }
    $settings['WindowsBuildText'] = $buildText.Trim()
    $settings['DefaultWindowsBuild'] = $defaultBuild
    $settings['WindowsBuild'] = New-Object Version([int]$buildMatch.Groups[1].Value, $revision)

    $level = 'Info'
    if ($key -and $key.LogLevel -and $key.LogLevel.Trim() -in 'Debug', 'Info', 'Warn', 'Error') { $level = $key.LogLevel.Trim() }
    $settings['LogLevel'] = $level
    [pscustomobject]$settings
}

function Test-Settings {
    $settings = Get-Layer8Settings
    $labels = [ordered]@{
        LowDiskGB        = 'Low disk under (GB)'
        LongUptimeDays   = 'Long uptime (days)'
        NotReportingDays = 'Not reporting after (days)'
        BlueScreenDays   = 'Blue screens in the last (days)'
        NotScanningDays  = 'Not scanning after (days)'
        BatteryWornPercent = 'Battery worn under (% of design)'
        OldProfileDays   = 'Free up space: profiles unused for (days)'
        ADNotSeenDays    = 'AD Cleanup: not seen in (days)'
    }
    # Several tested rows end "set back to ..."; a value left changed would skew the next dashboard run.
    foreach ($name in $labels.Keys) {
        $value = $settings.$name
        $default = $settings."Default$name"
        if ($value -eq $default) { Add-Result PASS $labels[$name] "$value (the default)" }
        else { Add-Result WARN $labels[$name] "$value, not the default $default`: set it back if a test changed it" }
    }
    if ($settings.WindowsBuildText -eq $settings.DefaultWindowsBuild) { Add-Result PASS 'Windows older than build' "$($settings.WindowsBuildText) (the default)" }
    else { Add-Result WARN 'Windows older than build' "$($settings.WindowsBuildText), not the default $($settings.DefaultWindowsBuild): set it back if a test changed it" }
    $reachable = 'off'
    if ($settings.CheckReachable) { $reachable = "on, $($settings.ReachableSeconds) s" }
    Add-Result INFO 'General' "$($settings.DevicesAtOnce) devices at once, ask above $($settings.ConfirmAbove), offline check $reachable, log level $($settings.LogLevel)"
    $reportServer = $null
    $layer8Key = Get-ItemProperty -LiteralPath 'HKCU:\SOFTWARE\Layer8' -ErrorAction SilentlyContinue
    if ($layer8Key) { $reportServer = $layer8Key.ReportServerUrl }
    if ($reportServer) { Add-Result WARN 'Reports: report server' "$reportServer, not the default (the site's own): clear it if a test set it" }
    else { Add-Result PASS 'Reports: report server' "the site's own (the default)" }
}

# --- Devices -----------------------------------------------------------------------------------------------------------

$healthIssues = $null
# The dashboard's issues, in its order, and their names, from HealthCheck.cs: a tile added there shows up here.
function Get-HealthIssues {
    if ($script:healthIssues) { return $script:healthIssues }
    $source = Get-Content -LiteralPath (Join-Path $repo 'Layer8.Device\HealthCheck.cs') -Raw
    $body = [regex]::Match($source, '(?s)internal enum HealthIssue\s*\{(.*?)\}').Groups[1].Value
    $body = [regex]::Replace($body, '(?m)^\s*///.*$', '')
    $order = @($body -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ -match '^\w+$' })
    $names = @{}
    foreach ($match in [regex]::Matches($source, 'case HealthIssue\.(\w+): return "([^"]+)";')) { $names[$match.Groups[1].Value] = $match.Groups[2].Value }
    $otherwise = [regex]::Match($source, 'default: return "([^"]+)";').Groups[1].Value
    foreach ($issue in $order) { if (-not $names.ContainsKey($issue)) { $names[$issue] = $otherwise } }
    $script:healthIssues = [pscustomobject]@{
        Order                 = $order
        Names                 = $names
        DefenderSignatureDays = [int][regex]::Match($source, 'DefenderSignatureDays = (\d+);').Groups[1].Value
    }
    $script:healthIssues
}
# The issues this script knows how to read. One the dashboard has and this doesn't gets "?" instead of a count.
$readableIssues = 'RestartPending', 'LowDisk', 'DiskHealth', 'BitLockerOff', 'Defender', 'BlueScreen', 'MissingUpdates', 'NotScanning', 'WindowsBehind', 'Client', 'NotReporting', 'LongUptime', 'BatteryWorn', 'CouldNotCheck'
# DiskHealth.BadStates: MSFT_PhysicalDisk.OperationalStatus values that mean trouble, as the Disk health column words them.
$diskStates = @{ 3 = 'degraded'; 5 = 'predictive failure'; 6 = 'error'; 7 = 'non-recoverable error'; 13 = 'lost communication'; 16 = 'a part it depends on is in error' }

# DiskHealth.SmartName: "SCSI\Disk&Ven_Samsung&Prod_SSD_860\4&..." is "Samsung SSD 860".
function Get-SmartName([string]$Instance) {
    if (-not $Instance.Trim()) { return 'A disk' }
    $parts = $Instance.Split('\')
    if ($parts.Count -lt 2) { return $Instance.Trim() }
    $words = @($parts[1].Split('&') | Where-Object { $_ -match '^(Ven|Prod)_' } | ForEach-Object { $_.Substring($_.IndexOf('_') + 1).Replace('_', ' ').Trim() } | Where-Object { $_ })
    if ($words.Count -eq 0) { return $Instance.Trim() }
    $words -join ' '
}

# RemoteTools.IsComputerName: placeholder records ("x64 Unknown Computer (x64 Unknown Computer)") aren't machines.
$computerName = '^[A-Za-z0-9][A-Za-z0-9.\-_]{0,254}$'
$currentVersionKey = 'SOFTWARE\Microsoft\Windows NT\CurrentVersion'
$conversionStates = 'fully decrypted', 'fully encrypted', 'encrypting', 'decrypting', 'encryption paused', 'decryption paused'

function Format-Bytes([double]$Bytes, [string]$Format) {
    $units = 'B', 'KB', 'MB', 'GB', 'TB', 'PB'
    $value = $Bytes
    $unit = 0
    while ([Math]::Abs($value) -ge 1024 -and $unit -lt $units.Count - 1) { $value /= 1024; $unit++ }
    $value.ToString($Format, [Globalization.CultureInfo]::CurrentCulture) + ' ' + $units[$unit]
}

# ClientActions.FormatUptime. [int] in PowerShell rounds where C# cuts off, so Floor.
function Format-Uptime([TimeSpan]$Uptime) {
    if ($Uptime.TotalDays -ge 1) { return '{0}d {1}h' -f [Math]::Floor($Uptime.TotalDays), $Uptime.Hours }
    if ($Uptime.TotalHours -ge 1) { return '{0}h {1}m' -f [Math]::Floor($Uptime.TotalHours), $Uptime.Minutes }
    '{0}m' -f [Math]::Max(0, [Math]::Floor($Uptime.TotalMinutes))
}

# HealthCheck.FormatAge.
function Format-Age([TimeSpan]$Age) {
    if ($Age -lt [TimeSpan]::Zero) { $Age = [TimeSpan]::Zero }
    if ($Age.TotalMinutes -lt 1) { return 'just now' }
    if ($Age.TotalHours -lt 1) { return '{0}m ago' -f [Math]::Floor($Age.TotalMinutes) }
    if ($Age.TotalHours -lt 48) { return '{0}h ago' -f [Math]::Floor($Age.TotalHours) }
    '{0}d ago' -f [Math]::Floor($Age.TotalDays)
}

# A site date: WMI text in UTC with no offset ("20261120155812.000000+***"). Null when blank (year 1 or 1970).
function ConvertFrom-SiteTime([string]$Text) {
    if (-not $Text -or $Text.Length -lt 14) { return $null }
    $styles = [Globalization.DateTimeStyles]'AssumeUniversal, AdjustToUniversal'
    $utc = [datetime]::MinValue
    if (-not [datetime]::TryParseExact($Text.Substring(0, 14), 'yyyyMMddHHmmss', [Globalization.CultureInfo]::InvariantCulture, $styles, [ref]$utc)) { return $null }
    if ($utc.Year -lt 2000) { return $null }
    $utc
}

function Test-AnyPort($Address, [int[]]$Ports, [int]$TimeoutMs) {
    foreach ($port in $Ports) {
        $client = New-Object Net.Sockets.TcpClient
        try { if ($client.ConnectAsync($Address, $port).Wait($TimeoutMs) -and $client.Connected) { return $true } }
        catch { }
        finally { $client.Dispose() }
    }
    $false
}

# Online Status (Ping) as Layer8 words it: two pings, then port 445 when ping is blocked.
function Get-OnlineStatus([string]$Name) {
    try { $address = [Net.Dns]::GetHostAddresses($Name) | Sort-Object { $_.AddressFamily -ne 'InterNetwork' } | Select-Object -First 1 }
    catch { return 'Not found in DNS' }
    if (-not $address) { return 'Not found in DNS' }
    $ping = New-Object Net.NetworkInformation.Ping
    try {
        for ($attempt = 0; $attempt -lt 2; $attempt++) {
            try {
                $reply = $ping.Send($address, 1000)
                if ($reply.Status -eq 'Success') { return "Online: ping $($reply.RoundtripTime) ms ($address)" }
            }
            catch { }
        }
    }
    finally { $ping.Dispose() }
    if (Test-AnyPort $address @(445) 1000) { return "Online: ping blocked, port 445 answers ($address)" }
    "Offline: no ping reply, port 445 closed ($address)"
}

# Online Status's checks since 1.5 (Reachability.cs), read again here: DNS both ways, ping, the ports Layer8 uses, the
# WMI sign-in and C$, and the What to fix line the same rules give. Returns the columns Online Status should show.
function Get-Reachability([string]$Name) {
    $want = [ordered]@{}
    try { $address = [Net.Dns]::GetHostAddresses($Name) | Sort-Object { $_.AddressFamily -ne 'InterNetwork' } | Select-Object -First 1 }
    catch { $address = $null }
    if (-not $address) { return $null }
    $reverse = $null
    try {
        $host_ = [Net.Dns]::GetHostEntry($address).HostName
        $parsed = $null
        if ($host_ -and -not [Net.IPAddress]::TryParse($host_, [ref]$parsed)) { $reverse = $host_.Split('.')[0] }
    }
    catch { }
    $open = @(foreach ($port in 135, 445, 3389, 5985, 2701) { if (Test-AnyPort $address @($port) 1000) { $port } })
    $wmi = 'NotChecked'; $wmiError = ''; $actual = $null
    if ($open -contains 135) {
        try {
            $session = New-CimSession -ComputerName $Name -SessionOption (New-CimSessionOption -Protocol Dcom) -OperationTimeoutSec 10
            try { $actual = (Get-CimInstance -CimSession $session -ClassName Win32_ComputerSystem -Property Name).Name; $wmi = 'Ok' }
            finally { Remove-CimSession $session }
        }
        catch {
            $e = $_.Exception
            if ($e -is [UnauthorizedAccessException] -or "$($e.NativeErrorCode)" -eq 'AccessDenied' -or $e.HResult -eq -2147024891) { $wmi = 'Denied' }
            elseif ("$($e.NativeErrorCode)" -in 'ServerUnavailable', 'Timeout' -or $e.HResult -eq -2147023174) { $wmi = 'Blocked' }
            else { $wmi = 'Failed' }
            $wmiError = $e.Message.Trim()
        }
    }
    $share = $null
    if ($open -contains 445) { $share = Test-Path -LiteralPath "FileSystem::\\$Name\C$\Windows" }
    $wrong = $actual -and $actual.Split('.')[0] -ne $Name.Split('.')[0]
    $mismatch = $reverse -and $reverse -ne $Name.Split('.')[0]
    $want['DNS'] = $(if ($wrong) { 'Wrong computer' } elseif ($mismatch) { "Reverse says $reverse" } elseif (-not $reverse) { 'OK (no reverse record)' } else { 'OK' })
    $want['WMI'] = $(if ($open -notcontains 135) { 'Port 135 closed' } else { @{ Ok = 'OK'; Blocked = 'Blocked'; Denied = 'Denied'; Failed = 'Error' }[$wmi] })
    $want['Files (C$)'] = $(if ($open -notcontains 445) { 'Port 445 closed' } elseif ($share) { 'OK' } else { 'Denied' })
    $want['Remote Desktop'] = $(if ($open -contains 3389) { 'Open' } else { 'Closed' })
    $want['PowerShell'] = $(if ($open -contains 5985) { 'Open' } else { 'Closed' })
    $want['Remote Control'] = $(if ($open -contains 2701) { 'Open' } else { 'Closed' })
    $closed = @(foreach ($tool in @(@(3389, 'Remote Desktop'), @(5985, 'PowerShell'), @(2701, 'Remote Control'))) { if ($open -notcontains $tool[0]) { "$($tool[1]) ($($tool[0]))" } })
    # The first word of What to fix is enough to tell the rules apart; the rest is wording the Library doesn't need to hold.
    $want['What to fix'] = $(
        if ($wrong) { 'Wrong computer:' }
        elseif ($open -notcontains 135) { 'Port 135 doesn''t answer' }
        elseif ($wmi -eq 'Blocked') { 'Port 135 answers but WMI doesn''t' }
        elseif ($wmi -eq 'Denied') { 'Access denied' }
        elseif ($wmi -eq 'Failed') { 'WMI on the device answered with an error' }
        elseif ($mismatch -and -not $actual) { 'DNS may be stale' }
        elseif ($open -notcontains 445) { 'Port 445 doesn''t answer' }
        elseif (-not $share) { 'C$ refused' }
        elseif ($closed.Count -eq 0) { 'Nothing to fix' }
        else { 'Nothing to fix; closed: ' + ($closed -join ', ') })
    [pscustomobject]@{ Columns = $want; WmiError = $wmiError }
}

function Get-RegistryValue($Session, [string]$Method, [string]$Key, [string]$Value) {
    $result = Invoke-CimMethod -CimSession $Session -Namespace 'root\default' -ClassName StdRegProv -MethodName $Method -Arguments @{ hDefKey = [uint32]2147483650; sSubKeyName = $Key; sValueName = $Value }
    if ($result.ReturnValue -ne 0) { return $null }
    if ($Method -eq 'GetDWORDValue') { return $result.uValue }
    $result.sValue
}

function Get-SubKeyNames($Session, [string]$Key) {
    $result = Invoke-CimMethod -CimSession $Session -Namespace 'root\default' -ClassName StdRegProv -MethodName EnumKey -Arguments @{ hDefKey = [uint32]2147483650; sSubKeyName = $Key }
    @($result.sNames | Where-Object { $_ })
}

function Test-SubKey($Session, [string]$Key, [string]$SubKey) {
    $result = Invoke-CimMethod -CimSession $Session -Namespace 'root\default' -ClassName StdRegProv -MethodName EnumKey -Arguments @{ hDefKey = [uint32]2147483650; sSubKeyName = $Key }
    @($result.sNames) -contains $SubKey
}

function Test-CimError($ErrorRecord, [string[]]$Codes) {
    $ErrorRecord.Exception -is [Microsoft.Management.Infrastructure.CimException] -and "$($ErrorRecord.Exception.NativeErrorCode)" -in $Codes
}

# HealthCheck.StopCode: the stop code from the System log's BugCheck event (1001) after the dump.
function Get-StopCode($Session, [datetime]$Written) {
    try {
        $from = [Management.ManagementDateTimeConverter]::ToDmtfDateTime($Written.AddMinutes(-10))
        foreach ($entry in Get-CimInstance -CimSession $Session -Query "SELECT InsertionStrings FROM Win32_NTLogEvent WHERE Logfile = 'System' AND EventCode = 1001 AND TimeGenerated >= '$from'") {
            $first = @($entry.InsertionStrings)[0]
            if ($first -match '^\s*0x([0-9A-Fa-f]{1,8})\b') { return '0x' + $Matches[1].ToUpperInvariant().PadLeft(8, '0') }
        }
    }
    catch { }
    $null
}

# One check, as HealthCheck.Read runs it: a check that can't be read shows "?" and is named under Couldn't check.
function Invoke-Check([string]$CheckName, $IssueSet, $UnreadList, [scriptblock]$Reader) {
    try { & $Reader }
    catch {
        $exception = $_.Exception
        $why = $exception.Message.Trim().TrimEnd('.').ToLowerInvariant()
        if ($exception -is [UnauthorizedAccessException] -or ($exception -is [Microsoft.Management.Infrastructure.CimException] -and "$($exception.NativeErrorCode)" -eq 'AccessDenied')) { $why = 'access denied' }
        $UnreadList.Add("$CheckName ($why)")
        [void]$IssueSet.Add('CouldNotCheck')
        '?'
    }
}

# One device, read the way HealthCheck.Check reads it, in the same order.
function Read-Device([string]$Name, $Settings) {
    $issues = New-Object 'System.Collections.Generic.HashSet[string]'
    $unread = New-Object System.Collections.Generic.List[string]
    $row = [ordered]@{
        Device = $Name; State = 'Checked'; Status = ''; Online = (Get-OnlineStatus $Name)
        'Signed in' = ''; Up = ''; 'C: free' = ''; 'Disk health' = ''; Battery = ''; 'Blue screen' = ''; Windows = ''; Client = ''
        Restart = ''; BitLocker = ''; Defender = ''; Updates = ''; 'Update scan' = ''; 'Policy request' = ''; Issues = ''
        IssueSet = $issues; Unread = $unread; NotReporting = $false
        # The values behind the text, for the Tools section: uptime, bytes, BitLocker's and Defender's own fields.
        Raw = @{ ClientSdk = $false }
    }
    $done = { [pscustomobject]$row }

    # The quick offline check Layer8 Settings turns on: port 135 or 445 within the set time.
    if ($Settings.CheckReachable -and -not (Test-AnyPort $Name @(135, 445) ($Settings.ReachableSeconds * 1000))) {
        $row.State = 'Offline'; $row.Status = "Offline: ports 135 and 445 don't answer"
        return & $done
    }
    try {
        $session = New-CimSession -ComputerName $Name -SessionOption (New-CimSessionOption -Protocol Dcom) -OperationTimeoutSec 60
        [void](Get-CimInstance -CimSession $session -ClassName Win32_OperatingSystem -Property BuildNumber)
    }
    catch {
        $row.State = 'Failed'; $row.Status = "Error: $($_.Exception.Message.Trim())"
        return & $done
    }

    try {
        $state = @{ ClientSdk = $false }
        $row['Signed in'] = Invoke-Check 'Signed in' $issues $unread {
            $users = New-Object System.Collections.Generic.List[string]
            foreach ($explorer in Get-CimInstance -CimSession $session -ClassName Win32_Process -Filter "Name = 'explorer.exe'") {
                $owner = Invoke-CimMethod -CimSession $session -InputObject $explorer -MethodName GetOwner
                if (-not $owner.User) { continue }
                $who = $owner.User
                if ($owner.Domain) { $who = "$($owner.Domain)\$($owner.User)" }
                if (-not ($users -contains $who)) { $users.Add($who) }
            }
            $row.Raw.SignedIn = @($users)
            if ($users.Count -eq 0) { 'No one' } else { $users -join ', ' }
        }

        $row.Up = Invoke-Check 'Uptime' $issues $unread {
            # The boot time first, as the dashboard reads it: the uptime counter's first read took 43 seconds on a server.
            $os = Get-CimInstance -CimSession $session -ClassName Win32_OperatingSystem -Property LastBootUpTime, LocalDateTime
            $uptime = $null
            if ($os.LastBootUpTime -and $os.LocalDateTime -and $os.LocalDateTime -ge $os.LastBootUpTime) { $uptime = $os.LocalDateTime - $os.LastBootUpTime }
            else {
                $counter = Get-CimInstance -CimSession $session -ClassName Win32_PerfFormattedData_PerfOS_System -Property SystemUpTime
                if ($counter.SystemUpTime -gt 0) { $uptime = [TimeSpan]::FromSeconds($counter.SystemUpTime) }
            }
            if ($null -eq $uptime) { throw 'no uptime counter or boot time' }
            $row.Raw.Uptime = $uptime
            if ($uptime.TotalDays -ge $Settings.LongUptimeDays) { [void]$issues.Add('LongUptime') }
            Format-Uptime $uptime
        }

        $row['C: free'] = Invoke-Check 'Disk' $issues $unread {
            $disk = Get-CimInstance -CimSession $session -ClassName Win32_LogicalDisk -Filter "DeviceID = 'C:'" -Property FreeSpace, Size
            if (-not $disk) { return 'No C: drive' }
            $free = [double]$disk.FreeSpace
            $size = [double]$disk.Size
            $row.Raw.FreeBytes = $free
            $row.Raw.SizeBytes = $size
            if ($free -lt $Settings.LowDiskGB * 1GB) { [void]$issues.Add('LowDisk') }
            $text = Format-Bytes $free '0.#'
            if ($size -gt 0) { $text += ' of ' + (Format-Bytes $size '0') }
            $text
        }

        # DiskHealth.Read: Storage's own verdict on each physical disk, then SMART's prediction where the disk reports it.
        $row['Disk health'] = Invoke-Check 'Disk health' $issues $unread {
            $disks = @(Get-CimInstance -CimSession $session -Namespace 'root\Microsoft\Windows\Storage' -ClassName MSFT_PhysicalDisk -Property FriendlyName, Model, HealthStatus, OperationalStatus)
            $problems = New-Object System.Collections.Generic.List[string]
            foreach ($disk in $disks) {
                $words = New-Object System.Collections.Generic.List[string]
                if ($disk.HealthStatus -eq 1) { $words.Add('warning') } elseif ($disk.HealthStatus -eq 2) { $words.Add('unhealthy') }
                foreach ($state in @($disk.OperationalStatus)) { $word = $diskStates[[int]$state]; if ($word -and -not $words.Contains($word)) { $words.Add($word) } }
                if ($words.Count -eq 0) { continue }
                $name = "$($disk.FriendlyName)".Trim()
                if (-not $name) { $name = "$($disk.Model)".Trim() }
                if (-not $name) { $name = 'A disk' }
                $problems.Add("${name}: " + ($words -join ', '))
            }
            try {
                foreach ($smart in Get-CimInstance -CimSession $session -Namespace 'root\wmi' -ClassName MSStorageDriver_FailurePredictStatus -Property InstanceName, PredictFailure) {
                    if ($smart.PredictFailure) { $problems.Add((Get-SmartName "$($smart.InstanceName)") + ': SMART predicts failure') }
                }
            }
            catch { }
            $row.Raw.Disks = $disks.Count
            if ($problems.Count) { [void]$issues.Add('DiskHealth'); return $problems -join '; ' }
            if ($disks.Count -eq 0) { return 'No disks listed' }
            if ($disks.Count -eq 1) { 'OK' } else { "OK ($($disks.Count) disks)" }
        }

        # BatteryHealth.Read and HealthCheck.BatteryCell: no battery is no issue; worn under Layer8 Settings' share.
        $row.Battery = Invoke-Check 'Battery' $issues $unread {
            $count = @(Get-CimInstance -CimSession $session -ClassName Win32_Battery -Property DeviceID).Count
            if ($count -eq 0) { return 'None' }
            $designed = 0.0; $full = 0.0
            try {
                foreach ($each in Get-CimInstance -CimSession $session -Namespace 'root\wmi' -ClassName BatteryStaticData -Property DesignedCapacity) { $designed += [double]$each.DesignedCapacity }
                foreach ($each in Get-CimInstance -CimSession $session -Namespace 'root\wmi' -ClassName BatteryFullChargedCapacity -Property FullChargedCapacity) { $full += [double]$each.FullChargedCapacity }
            }
            catch { $designed = 0.0; $full = 0.0 }
            if ($designed -le 0 -or $full -le 0) { return 'Capacity unknown' }
            $percent = [Math]::Floor($full * 100 / $designed)
            if ($percent -lt $Settings.BatteryWornPercent) { [void]$issues.Add('BatteryWorn') }
            "$percent%"
        }

        $row['Blue screen'] = Invoke-Check 'Blue screen' $issues $unread {
            $window = (Get-Date).AddDays(-$Settings.BlueScreenDays)
            $dumps = @(Get-CimInstance -CimSession $session -Query "SELECT LastModified FROM CIM_DataFile WHERE Drive = 'C:' AND Path = '\\Windows\\Minidump\\' AND Extension = 'dmp'" |
                ForEach-Object LastModified | Where-Object { $_ -ge $window })
            if ($dumps.Count -eq 0) { return 'None' }
            [void]$issues.Add('BlueScreen')
            $newest = $dumps | Sort-Object -Descending | Select-Object -First 1
            $code = Get-StopCode $session $newest
            $text = ''
            if ($dumps.Count -gt 1) { $text = "$($dumps.Count), last " }
            $text += $newest.ToString('g')
            if ($code) { $text += " ($code)" }
            $text
        }

        $row.Windows = Invoke-Check 'Windows' $issues $unread {
            $os = Get-CimInstance -CimSession $session -ClassName Win32_OperatingSystem -Property Caption, BuildNumber, ProductType
            $build = 0
            if (-not $os -or -not [int]::TryParse([string]$os.BuildNumber, [ref]$build)) { throw 'no Windows build number' }
            $revision = Get-RegistryValue $session 'GetDWORDValue' $currentVersionKey 'UBR'
            $revisionNumber = 0
            if ($null -ne $revision) { $revisionNumber = [int][uint32]$revision }
            $windows = New-Object Version($build, $revisionNumber)
            $buildText = "$build"
            if ($null -ne $revision) { $buildText = $windows.ToString() }
            $productType = 1
            if ($null -ne $os.ProductType) { $productType = [int]$os.ProductType }
            # Servers and domain controllers follow their own build line and aren't held to a workstation build.
            if ($productType -ne 1) {
                $server = [regex]::Match([string]$os.Caption, 'Server \d{4}( R2)?')
                $serverName = 'Server'
                if ($server.Success) { $serverName = $server.Value }
                return (@($serverName, $buildText) | Where-Object { $_ }) -join ', '
            }
            $release = Get-RegistryValue $session 'GetStringValue' $currentVersionKey 'DisplayVersion'
            if (-not $release) { $release = Get-RegistryValue $session 'GetStringValue' $currentVersionKey 'ReleaseId' }
            if ($windows -lt $Settings.WindowsBuild) { [void]$issues.Add('WindowsBehind') }
            (@($release, $buildText) | Where-Object { $_ }) -join ', '
        }

        $row.Client = Invoke-Check 'Client' $issues $unread {
            $service = Get-CimInstance -CimSession $session -ClassName Win32_Service -Filter "Name = 'CcmExec'" -Property State
            if (-not $service) { [void]$issues.Add('Client'); return 'Not installed' }
            $serviceState = 'in an unknown state'
            if ($service.State) { $serviceState = $service.State }
            if ($serviceState -ne 'Running') { [void]$issues.Add('Client'); return 'Service ' + $serviceState.ToLowerInvariant() }
            try { $client = Get-CimInstance -CimSession $session -Namespace 'root\ccm' -ClassName SMS_Client -Property ClientVersion }
            catch {
                # A site server's management point runs CcmExec too, with no client.
                if (Test-CimError $_ 'InvalidNamespace', 'InvalidClass') { [void]$issues.Add('Client'); return 'Not installed' }
                throw
            }
            $state.ClientSdk = $true
            $row.Raw.ClientSdk = $true
            if ((Get-RegistryValue $session 'GetStringValue' 'SOFTWARE\Microsoft\CCM\CcmExec' 'ProvisioningMode') -eq 'true') { [void]$issues.Add('Client'); return 'Provisioning mode' }
            if ($client.ClientVersion) { $client.ClientVersion } else { 'Running' }
        }

        $row.Restart = Invoke-Check 'Restart' $issues $unread {
            # $reasons is the dashboard's; $all is everything Check Pending Restart shows (RestartReader.WindowsReasons with
            # everything), in its order, for the Tools section.
            $reasons = New-Object System.Collections.Generic.List[string]
            $all = New-Object System.Collections.Generic.List[string]
            $row.Raw.RestartConfigMgr = $null
            if ($state.ClientSdk) {
                $pending = Invoke-CimMethod -CimSession $session -Namespace 'root\ccm\ClientSDK' -ClassName CCM_ClientUtilities -MethodName DetermineIfRebootPending
                if ($pending.RebootPending -or $pending.IsHardRebootPending) {
                    $reason = 'ConfigMgr'
                    if ($pending.IsHardRebootPending) { $reason = 'ConfigMgr (hard restart)' }
                    # CIM reads the deadline's "+000" as UTC and moves it onto this computer's clock; the digits are the
                    # device's clock (RestartReader.ReadConfigMgr: DEV02's 7:43 PM restart on Dec 5), so move it back to get them.
                    $deadline = $null
                    if ($pending.RebootDeadline -is [datetime] -and $pending.RebootDeadline.ToUniversalTime().Year -gt 2000) { $deadline = [datetime]::SpecifyKind($pending.RebootDeadline.ToUniversalTime(), 'Unspecified') }
                    $row.Raw.RestartConfigMgr = [pscustomobject]@{ Hard = [bool]$pending.IsHardRebootPending; Grace = [bool]$pending.InGracePeriod; Deadline = $deadline }
                    if ($deadline) { $reason += ', deadline ' + $deadline.ToString('g') }
                    if ($pending.InGracePeriod) { $reason += ', countdown running' }
                    $reasons.Add($reason)
                    $all.Add('ConfigMgr')
                }
            }
            $servicing = @(Get-SubKeyNames $session 'SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing')
            if ($servicing -contains 'RebootPending') { $reasons.Add('Windows servicing') }
            if ($servicing -contains 'RebootPending' -or $servicing -contains 'RebootInProgress' -or $servicing -contains 'PackagesPending') { $all.Add('Windows servicing') }
            if (Test-SubKey $session 'SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update' 'RebootRequired') { $reasons.Add('Windows Update'); $all.Add('Windows Update') }
            $renames = 0
            foreach ($value in 'PendingFileRenameOperations', 'PendingFileRenameOperations2') {
                $list = @(Get-RegistryValue $session 'GetMultiStringValue' 'SYSTEM\CurrentControlSet\Control\Session Manager' $value)
                for ($i = 0; $i -lt $list.Count; $i += 2) { if ("$($list[$i])".Trim()) { $renames++ } }
            }
            if ($renames) { $all.Add("Pending file renames ($renames)") }
            $active = Get-RegistryValue $session 'GetStringValue' 'SYSTEM\CurrentControlSet\Control\ComputerName\ActiveComputerName' 'ComputerName'
            $next = Get-RegistryValue $session 'GetStringValue' 'SYSTEM\CurrentControlSet\Control\ComputerName\ComputerName' 'ComputerName'
            if ($active -and $next -and $active -ne $next) { $all.Add("Computer rename ($active to $next)") }
            $netlogon = @(Get-SubKeyNames $session 'SYSTEM\CurrentControlSet\Services\Netlogon')
            if ($netlogon -contains 'JoinDomain' -or $netlogon -contains 'AvoidSpnSet') { $all.Add('Domain join') }
            $row.Raw.RestartAll = @($all)
            # What asked for the restart (RestartReader.WaitingUpdates and WaitingApps): updates in state 8, 9 or 10, apps in
            # 13 or 14 (the two classes number their states differently).
            $waiting = New-Object System.Collections.Generic.List[string]
            if ($all.Count -and $state.ClientSdk) {
                foreach ($update in Get-CimInstance -CimSession $session -Namespace 'root\ccm\ClientSDK' -Query 'SELECT ArticleID, Name, EvaluationState FROM CCM_SoftwareUpdate') {
                    if ([int]$update.EvaluationState -in 8, 9, 10) { $key = $(if ($update.ArticleID) { "KB$($update.ArticleID)" } else { $update.Name }); if ($waiting -notcontains $key) { $waiting.Add($key) } }
                }
                foreach ($app in Get-CimInstance -CimSession $session -Namespace 'root\ccm\ClientSDK' -Query 'SELECT * FROM CCM_Application') {
                    if ([int]$app.EvaluationState -in 13, 14 -and "$($app.Name)".Trim() -and $waiting -notcontains "$($app.Name)".Trim()) { $waiting.Add("$($app.Name)".Trim()) }
                }
            }
            $row.Raw.RestartWaiting = @($waiting)
            if ($reasons.Count -eq 0) { return 'No' }
            [void]$issues.Add('RestartPending')
            $reasons -join '; '
        }

        $row.BitLocker = Invoke-Check 'BitLocker' $issues $unread {
            # Read only, like BitLocker Status: protection and conversion, never a recovery password.
            try { $volume = Get-CimInstance -CimSession $session -Namespace 'root\cimv2\Security\MicrosoftVolumeEncryption' -ClassName Win32_EncryptableVolume -Filter "DriveLetter = 'C:'" }
            catch { if (Test-CimError $_ 'InvalidNamespace') { $row.Raw.BitLocker = 'NoNamespace'; return 'Not available' }; throw }
            if (-not $volume) { $row.Raw.BitLocker = 'NoVolume'; return 'C: not encryptable' }
            $protection = 2
            if ($null -ne $volume.ProtectionStatus) { $protection = [int]$volume.ProtectionStatus }
            $conversion = ''
            $status = Invoke-CimMethod -CimSession $session -InputObject $volume -MethodName GetConversionStatus
            if ($status -and $status.ReturnValue -eq 0) {
                $number = [int]$status.ConversionStatus
                $conversion = "conversion state $number"
                if ($number -lt $conversionStates.Count) { $conversion = $conversionStates[$number] }
                if ($number -ge 2 -and $number -le 5) { $conversion += " $($status.EncryptionPercentage)%" }
            }
            $row.Raw.BitLocker = @{ Protection = $protection; Conversion = $conversion }
            if ($protection -eq 0) {
                [void]$issues.Add('BitLockerOff')
                if ($conversion -eq 'fully encrypted') { return 'Suspended (encrypted)' }
                if ($conversion -eq '' -or $conversion -eq 'fully decrypted') { return 'Off' }
                return "Off, $conversion"
            }
            if ($protection -eq 1) {
                if ($conversion -eq '' -or $conversion -eq 'fully encrypted') { return 'On' }
                return "On, $conversion"
            }
            'Unknown (locked)'
        }

        $row.Defender = Invoke-Check 'Defender' $issues $unread {
            try { $status = Get-CimInstance -CimSession $session -Namespace 'root\Microsoft\Windows\Defender' -ClassName MSFT_MpComputerStatus }
            catch { if (Test-CimError $_ 'InvalidNamespace') { $row.Raw.Defender = 'NoNamespace'; return 'Not installed' }; throw }
            if (-not $status) { $row.Raw.Defender = 'NoStatus'; return 'No status' }
            $row.Raw.Defender = $status
            # Another antivirus is in charge and Defender stands back on purpose.
            if ($status.CimInstanceProperties['AMRunningMode'] -and "$($status.AMRunningMode)" -like '*Passive*') { return 'Passive' }
            $problems = New-Object System.Collections.Generic.List[string]
            if (-not $status.AntivirusEnabled) { $problems.Add('antivirus off') }
            if (-not $status.RealTimeProtectionEnabled) { $problems.Add('real-time off') }
            $days = (Get-HealthIssues).DefenderSignatureDays
            if ($null -ne $status.AntivirusSignatureAge -and $status.AntivirusSignatureAge -gt $days) { $problems.Add("signatures $($status.AntivirusSignatureAge) days old") }
            if ($problems.Count -eq 0) { return 'OK' }
            [void]$issues.Add('Defender')
            $text = $problems -join ', '
            $text.Substring(0, 1).ToUpperInvariant() + $text.Substring(1)
        }

        $row.Updates = Invoke-Check 'Updates' $issues $unread {
            if (-not $state.ClientSdk) { return 'No client' }
            # Counted by KB, as List Missing Updates counts them (a client's store can list one KB twice).
            $missing = New-Object System.Collections.Generic.List[string]
            foreach ($update in Get-CimInstance -CimSession $session -Namespace 'root\ccm\ClientSDK' -Query 'SELECT ArticleID, Name FROM CCM_SoftwareUpdate WHERE ComplianceState = 0') {
                $updateKey = '(unnamed update)'
                if ($update.ArticleID) { $updateKey = 'KB' + $update.ArticleID } elseif ($update.Name) { $updateKey = $update.Name }
                if (-not ($missing -contains $updateKey)) { $missing.Add($updateKey) }
            }
            if ($missing.Count -eq 0) { return 'None' }
            [void]$issues.Add('MissingUpdates')
            $text = "$($missing.Count): " + (($missing | Select-Object -First 3) -join ', ')
            if ($missing.Count -gt 3) { $text += ', ...' }
            $text
        }

        $row['Update scan'] = Invoke-Check 'Update scan' $issues $unread {
            if (-not $state.ClientSdk) { return 'No client' }
            # Client settings can turn software updates off: such a client never scans, on purpose.
            $config = Get-CimInstance -CimSession $session -Namespace 'root\ccm\Policy\Machine\ActualConfig' -ClassName CCM_SoftwareUpdatesClientConfig -Property Enabled | Select-Object -First 1
            if ($config -and $config.Enabled -eq $false) { return 'Turned off' }
            try { $history = @(Get-CimInstance -CimSession $session -Namespace 'root\ccm\ScanAgent' -ClassName CCM_ScanUpdateSourceHistory -Property LastCompletionTime) }
            catch { if (Test-CimError $_ 'InvalidNamespace', 'InvalidClass') { return 'Turned off' }; throw }
            # The newest completion over every update source; CIM hands it over in local time (it's stored as real UTC).
            $last = $history | ForEach-Object LastCompletionTime | Where-Object { $_ -is [datetime] -and $_.Year -gt 2000 } | Sort-Object -Descending | Select-Object -First 1
            if (-not $last) { [void]$issues.Add('NotScanning'); return 'Never' }
            $age = (Get-Date) - $last
            if ($age.TotalDays -ge $Settings.NotScanningDays) { [void]$issues.Add('NotScanning') }
            Format-Age $age
        }
    }
    finally {
        Remove-CimSession -CimSession $session -ErrorAction SilentlyContinue
    }
    & $done
}

# Each device's issues as HealthReport.IssueText words them, the text the dashboard logs for it.
function Get-IssueText($Row) {
    $health = Get-HealthIssues
    $parts = foreach ($issue in $health.Order) {
        if (-not $Row.IssueSet.Contains($issue)) { continue }
        if ($issue -eq 'CouldNotCheck') { $health.Names[$issue] + ': ' + ($Row.Unread -join ', ') } else { $health.Names[$issue] }
    }
    @($parts) -join ', '
}

# A device's issues as a kept dashboard run holds them (Row.IssueKeys): Offline or Couldn't check, then each issue by tile name.
function Get-IssueKeys($Row) {
    $health = Get-HealthIssues
    $keys = New-Object System.Collections.Generic.List[string]
    if ($Row.State -eq 'Offline') { $keys.Add('Offline') }
    elseif ($Row.State -eq 'Failed') { $keys.Add($health.Names['CouldNotCheck']) }
    foreach ($issue in $health.Order) {
        $name = $health.Names[$issue]
        if ((Test-RowHas $Row $issue) -and -not $keys.Contains($name)) { $keys.Add($name) }
    }
    $keys
}

# Row.Has: the site's Not reporting, or one of the device's own issues.
function Test-RowHas($Row, [string]$Issue) {
    if ($Issue -eq 'NotReporting') { return [bool]$Row.NotReporting }
    $Row.IssueSet.Contains($Issue)
}

# The site and the collection: the console's last connection unless told otherwise. Read once, for the Devices and
# Tools sections. Throws when there's no site to read or no such collection.
$siteInfo = $null
function Get-Site {
    if ($script:siteInfo) { return $script:siteInfo }
    $server = $SiteServer
    $code = $SiteCode
    if (-not $server -or -not $code) {
        $last = Get-ChildItem 'HKCU:\Software\Microsoft\ConfigMgr10\AdminUI\MRU' -ErrorAction SilentlyContinue | Sort-Object { [int]($_.PSChildName -replace '\D', '') } |
            ForEach-Object { Get-ItemProperty -LiteralPath $_.PSPath } | Where-Object { $_.ServerName } | Select-Object -First 1
        if (-not $server -and $last) { $server = $last.ServerName }
        if (-not $code -and $last) { $code = $last.SiteCode }
    }
    if (-not $server -or -not $code) { throw 'no -SiteServer and -SiteCode, and the console has no last connection' }
    $namespace = "root\sms\site_$code"
    $quoted = $Collection.Replace('\', '\\').Replace("'", "\'")
    $record = @(Get-WmiObject -ComputerName $server -Namespace $namespace -Query "SELECT CollectionID, Name FROM SMS_Collection WHERE Name = '$quoted'")
    if ($record.Count -ne 1) { throw "collection $Collection not found on $server" }
    $script:siteInfo = [pscustomobject]@{ Server = $server; Code = $code; Namespace = $namespace; CollectionId = $record[0].CollectionID }
    $script:siteInfo
}

$expected = $null
function Test-Devices {
    $settings = Get-Layer8Settings
    $health = Get-HealthIssues
    $unknown = @($health.Order | Where-Object { $readableIssues -notcontains $_ })
    foreach ($issue in $unknown) { Add-Result WARN "The $($health.Names[$issue]) tile" "this script doesn't read it yet, so its count shows ?" }

    try { $siteRead = Get-Site }
    catch { Add-Result FAIL 'Site' $_.Exception.Message; return }
    $server = $siteRead.Server
    $code = $siteRead.Code
    # Get-WmiObject, not CIM: it hands the site's dates over as the provider's own text, which is UTC with no offset.
    $namespace = $siteRead.Namespace

    # Names in queries (the security pass, 1.1.2.24): text escaped the way Utility.WqlText and WqlEscapeString escape
    # it (the Library section checks those) is read by the SMS Provider as the name, quotes and backslashes included.
    $odd = "Layer8 regression O'Brien \ [x] _%"
    $escaped = $odd.Replace('\', '\\').Replace("'", "\'")
    $likeEscaped = -join @($odd.ToCharArray() | ForEach-Object {
            $c = [string]$_
            switch ($c) { '[' { '[[]' } '%' { '[%]' } '_' { '[_]' } '\' { '\\' } "'" { "\'" } default { $c } }
        })
    foreach ($query in @(
            @('WQL text: the SMS Provider reads an escaped quote and backslash', "SELECT PackageID FROM SMS_Package WHERE Name = '$escaped'"),
            @('WQL LIKE text: the SMS Provider reads escaped wildcards', "SELECT ContainerNodeID FROM SMS_ObjectContainerNode WHERE Name LIKE '$likeEscaped'"))) {
        try {
            $found = @(Get-WmiObject -ComputerName $server -Namespace $namespace -Query $query[1])
            if ($found.Count -eq 0) { Add-Result PASS $query[0] "no match for $odd, as expected" }
            else { Add-Result FAIL $query[0] "$($found.Count) matches for $odd" }
        }
        catch { Add-Result FAIL $query[0] "$($_.Exception.Message) ($($query[1]))" }
    }
    $collectionId = $siteRead.CollectionId
    $members = @(Get-WmiObject -ComputerName $server -Namespace $namespace -Query "SELECT Name, ResourceID, SMSID FROM SMS_FullCollectionMembership WHERE CollectionID = '$collectionId'" | Sort-Object Name)
    Add-Result INFO 'Collection' "$Collection ($collectionId): $($members.Count) members, from site $code on $server"

    # When the site last heard from each client: SMS_CombinedDeviceResources, 300 at a time, as HealthCheck.ReadSiteContact.
    $contact = @{}
    $nowUtc = [datetime]::UtcNow
    for ($start = 0; $start -lt $members.Count; $start += 300) {
        $ids = ($members[$start..([Math]::Min($start + 299, $members.Count - 1))] | ForEach-Object ResourceID) -join ','
        foreach ($device in Get-WmiObject -ComputerName $server -Namespace $namespace -Query "SELECT ResourceID, IsClient, LastPolicyRequest FROM SMS_CombinedDeviceResources WHERE ResourceID IN ($ids)") {
            $lastRequest = ConvertFrom-SiteTime $device.LastPolicyRequest
            $isClient = [bool]$device.IsClient
            $contact[[int]$device.ResourceID] = [pscustomobject]@{
                LastPolicyRequest = $lastRequest
                NotReporting      = $isClient -and ($null -eq $lastRequest -or ($nowUtc - $lastRequest).TotalDays -ge $settings.NotReportingDays)
            }
        }
    }

    $rows = foreach ($member in $members) {
        if ($member.Name -notmatch $computerName) {
            $row = [pscustomobject]@{ Device = $member.Name; State = 'Skipped'; Status = 'Skipped: placeholder record, not a device'; IssueSet = (New-Object 'System.Collections.Generic.HashSet[string]'); Unread = @(); NotReporting = $false; 'Policy request' = ''; Issues = ''; Raw = @{} }
        }
        else {
            Write-Host "  ...  reading $($member.Name)" -ForegroundColor DarkGray
            $row = Read-Device $member.Name $settings
        }
        # The client's GUID as the site has it, which Client Info reads from the client.
        $row.Raw.SMSID = $member.SMSID
        $site = $contact[[int]$member.ResourceID]
        if ($site) {
            $row.NotReporting = $site.NotReporting
            if ($site.LastPolicyRequest) { $row.'Policy request' = Format-Age ($nowUtc - $site.LastPolicyRequest) }
        }
        # The Issues column: Offline or Couldn't check first, then each issue in the tiles' order.
        $names = New-Object System.Collections.Generic.List[string]
        if ($row.State -eq 'Offline') { $names.Add('Offline') }
        elseif ($row.State -eq 'Failed') { $names.Add($health.Names['CouldNotCheck']) }
        foreach ($issue in $health.Order) {
            if (-not (Test-RowHas $row $issue)) { continue }
            if ($issue -eq 'CouldNotCheck') { $names.Add($health.Names[$issue] + ': ' + ($row.Unread -join ', ')) } else { $names.Add($health.Names[$issue]) }
        }
        $row.Issues = $names -join ', '
        if ($row.State -eq 'Checked' -and -not $row.Status) {
            $row.Status = 'Healthy'
            if ($names.Count -gt 0) { $row.Status = "$($names.Count) issue" + $(if ($names.Count -gt 1) { 's' }) }
        }
        $row
    }
    $rows = @($rows)

    foreach ($row in $rows) {
        $detail = $row.Status
        if ($row.Issues) { $detail += ": $($row.Issues)" }
        Add-Result INFO $row.Device $detail
    }
    $shown = $rows | Where-Object State -ne 'Skipped'
    if ($shown) {
        Write-Host ''
        Write-Host '  What the dashboard should show (Up and Policy request move on with the clock):' -ForegroundColor Gray
        $shown | Format-List Device, Online, 'Signed in', Up, 'C: free', 'Disk health', Battery, 'Blue screen', Windows, Client, Restart, BitLocker, Defender, Updates, 'Update scan', 'Policy request', Issues |
            Out-String -Width 160 | ForEach-Object { $_.TrimEnd() } | Write-Host
    }

    # The tiles, as HealthDashboardDialog counts them.
    $tiles = [ordered]@{}
    $healthy = @($rows | Where-Object { $candidate = $_; $candidate.State -eq 'Checked' -and -not @($health.Order | Where-Object { Test-RowHas $candidate $_ }) }).Count
    if ($unknown) { $healthy = '?' }
    $tiles['healthy'] = $healthy
    $tiles['offline'] = @($rows | Where-Object State -eq 'Offline').Count
    foreach ($issue in $health.Order) {
        if ($issue -eq 'CouldNotCheck') { continue }
        $count = '?'
        if ($readableIssues -contains $issue) { $count = @($rows | Where-Object { Test-RowHas $_ $issue }).Count }
        $tiles[$health.Names[$issue].ToLowerInvariant()] = $count
    }
    $tiles[$health.Names['CouldNotCheck'].ToLowerInvariant()] = @($rows | Where-Object { $_.State -eq 'Failed' -or (Test-RowHas $_ 'CouldNotCheck') }).Count
    $tileText = ($tiles.Keys | ForEach-Object { "$_ $($tiles[$_])" }) -join ', '
    Add-Result INFO 'Tiles' "$($rows.Count) devices; $tileText"

    $script:expected = [pscustomobject]@{
        Server       = $server
        SiteCode     = $code
        CollectionId = $collectionId
        Rows         = $rows
        Tiles        = $tiles
        TileText     = $tileText
        Contacted    = $contact.Count
        NotReporting = @($rows | Where-Object NotReporting).Count
        Settings     = $settings
    }
}

# --- Tools ----------------------------------------------------------------------------------------------------------------

# The client tools this section runs, by the method name their menu XML gives as DialogId, in the order each device
# runs them. Quick Status and Recent Sign-ins last: Quick Status reads the uptime counter first, which took 43.1 s the
# first time on the site server, and Recent Sign-ins took 28.7 s there (Nov 30): its firewall drops the event log
# service's port, so after checking that port (2 s) it reads the Security log over WMI. Last, they hold up no other tool.
$clientTools = [ordered]@{
    OnlineStatus        = 'Online Status'
    ClientInfo          = 'Client Info'
    CheckPendingRestart = 'Check Pending Restart'
    BitLockerStatus     = 'BitLocker Status'
    DefenderStatus      = 'Defender Status'
    MissingUpdates      = 'List Missing Updates'
    WhyNotPatched       = 'Why Isn''t It Patched?'
    Warranty            = 'Warranty'
    QuickStatus         = 'Quick Status'
    RecentSignIns       = 'Recent Sign-ins'
}
# The dashboard logs a step over 10 seconds as slow, at any log level; a tool call over it gets the same flag here.
$slowSeconds = 10
# Calls still running after this are reported as unfinished, so one device that hangs can't hold up the run. The site
# server's longest chain: Quick Status's first uptime read and Recent Sign-ins over WMI, one after the other, 71.7 s
# in all on Nov 30 (42.7 s and 28.7 s).
$toolTimeoutSeconds = 100
# Recent Sign-ins' offline path: a name that isn't in DNS, which the job gives a real client's site record.
$signInOfflineName = 'L8-NOPE'
$sessionLogName = 'Microsoft-Windows-TerminalServices-LocalSessionManager/Operational'
$toolCalls = $null
# The job is started before the first section and collected in this one. Its longest call is Quick Status on the
# site server: Quick Status reads the uptime counter first, and that read took 43.1 s on the first run of this
# section (STATUS.md's step timing row measured the same on the dashboard). One WMI call can't be split, so the run
# waits it out alongside the other sections instead of after them.
$toolJob = $null
function Start-ToolJob {
    if ($script:toolJob -or -not $consoleBin) { return }
    foreach ($dll in 'Layer8.dll', 'Layer8.Device.dll') { if (-not (Test-Path -LiteralPath (Join-Path $buildDir $dll))) { return } }
    $siteRead = Get-Site
    $watch = [Diagnostics.Stopwatch]::StartNew()
    $job = Start-Job -RunAs32 -ScriptBlock $toolChecks -ArgumentList $buildDir, $consoleBin, $siteRead.Server, $siteRead.CollectionId, @($clientTools.Keys), $toolTimeoutSeconds, $resolverSource, $toolRunnerSource, $signInOfflineName
    $script:toolJob = [pscustomobject]@{ Job = $job; Watch = $watch }
}

# DeviceProgressDialog.RunAction, step for step, without the window: a placeholder name is skipped, the port check
# (Layer8 Settings' offline check) comes first except for Online Status and Recent Sign-ins (which runs it itself, so
# an offline device gets the site's answer), then the tool, and a failure is unwrapped and worded by
# DeviceProgressDialog.DescribeFailure. Devices run at once on the thread pool, as the window runs
# them; each device's tools run one after another, as someone working down the Client Tools menu runs them.
$toolRunnerSource = @'
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Reflection;
using System.Threading.Tasks;

public sealed class Layer8ToolCall
{
    public string Tool;
    public string Device;
    // Completed, Failed, Offline, Skipped, or Unfinished when it was still running at the time limit.
    public string State = "Unfinished";
    // What the progress window's Status column shows.
    public string Text;
    // The tool's own answer, for Quick Status's columns.
    public object Result;
    // A failure's exception, unwrapped as the window unwraps it.
    public string Error;
    public double Seconds;
    // When it finished: what happened on the device after this isn't in its answer.
    public DateTime Finished;

    public Layer8ToolCall Copy() { return (Layer8ToolCall)MemberwiseClone(); }
}

public static class Layer8ToolRunner
{
    public static Layer8ToolCall[] Run(object[] records, string[] names, string[] tools, Delegate[] runs, bool checkReachable, int reachableMs,
        MethodInfo isComputerName, MethodInfo ensureReachable, MethodInfo waitForResult, MethodInfo describeFailure, MethodInfo unwrap, int timeoutSeconds)
    {
        Layer8ToolCall[] calls = new Layer8ToolCall[records.Length * tools.Length];
        for (int d = 0; d < records.Length; d++)
            for (int t = 0; t < tools.Length; t++)
                calls[d * tools.Length + t] = new Layer8ToolCall { Tool = tools[t], Device = names[d] };

        List<Task> devices = new List<Task>();
        for (int d = 0; d < records.Length; d++)
        {
            int device = d;
            devices.Add(Task.Run(() =>
            {
                for (int t = 0; t < tools.Length; t++)
                {
                    // As DeviceProgressDialog's constructor decides it.
                    RunOne(calls[device * tools.Length + t], records[device], runs[t], checkReachable && tools[t] != "OnlineStatus" && tools[t] != "RecentSignIns" && tools[t] != "WhyNotPatched" && tools[t] != "Warranty" && tools[t] != "CheckPendingRestart", reachableMs,
                        isComputerName, ensureReachable, waitForResult, describeFailure, unwrap);
                }
            }));
        }
        Task.WaitAll(devices.ToArray(), TimeSpan.FromSeconds(timeoutSeconds));

        // Copies, so a call that finishes after the time limit doesn't change what's being handed back.
        Layer8ToolCall[] copies = new Layer8ToolCall[calls.Length];
        for (int i = 0; i < calls.Length; i++) lock (calls[i]) copies[i] = calls[i].Copy();
        return copies;
    }

    // Two devices read at once, the second started delayMs after the first, as a collection run overlaps them. Each
    // gives "seconds|error", the error empty when it answered.
    public static string[] Overlap(MethodInfo read, string first, string second, int delayMs)
    {
        Func<string, string> one = host =>
        {
            Stopwatch watch = Stopwatch.StartNew();
            string error = "";
            try { read.Invoke(null, new object[] { host }); }
            catch (TargetInvocationException ex) { error = ex.InnerException.GetType().Name + ": " + ex.InnerException.Message; }
            return watch.Elapsed.TotalSeconds.ToString("0.0", System.Globalization.CultureInfo.InvariantCulture) + "|" + error;
        };
        Task<string> a = Task.Run(() => one(first));
        System.Threading.Thread.Sleep(delayMs);
        Task<string> b = Task.Run(() => one(second));
        return new[] { a.Result, b.Result };
    }

    static void RunOne(Layer8ToolCall call, object record, Delegate run, bool checkReachable, int reachableMs,
        MethodInfo isComputerName, MethodInfo ensureReachable, MethodInfo waitForResult, MethodInfo describeFailure, MethodInfo unwrap)
    {
        string state, text, error = null;
        object result = null;
        Stopwatch watch = Stopwatch.StartNew();
        if (!(bool)isComputerName.Invoke(null, new object[] { call.Device }))
        {
            state = "Skipped";
            text = "Skipped: placeholder record, not a device";
        }
        else
        {
            try
            {
                if (checkReachable) ensureReachable.Invoke(null, new object[] { call.Device, reachableMs });
                result = run.DynamicInvoke(record);
                string outcome = result != null && result.GetType().Name == "DeviceColumns"
                    ? (string)result.GetType().GetProperty("Status").GetValue(result, null)
                    : (string)waitForResult.Invoke(null, new object[] { result });
                state = "Completed";
                text = string.IsNullOrEmpty(outcome) ? "Completed" : outcome;
            }
            catch (Exception ex)
            {
                Exception root = (Exception)unwrap.Invoke(null, new object[] { ex });
                error = root.GetType().FullName + ": " + root.Message;
                try
                {
                    object[] arguments = { call.Device, root, false };
                    text = (string)describeFailure.Invoke(null, arguments);
                    state = (bool)arguments[2] ? "Offline" : "Failed";
                }
                catch (Exception describing)
                {
                    state = "Failed";
                    text = "DescribeFailure threw " + describing.GetType().Name + " on: " + root.Message;
                }
            }
        }
        watch.Stop();
        lock (call)
        {
            call.State = state;
            call.Text = text;
            call.Result = result;
            call.Error = error;
            call.Seconds = watch.Elapsed.TotalSeconds;
            call.Finished = DateTime.Now;
        }
    }
}
'@

# Runs in a 32-bit PowerShell job, as the console runs: the tools' WMI calls get the providers the console's calls
# get. Returns one object: every call, the registry views, how long each part took, or what stopped it.
$toolChecks = {
    param([string]$BuildDir, [string]$ConsoleBin, [string]$Server, [string]$CollectionId, [string[]]$Tools, [int]$TimeoutSeconds, [string]$ResolverSource, [string]$RunnerSource, [string]$OfflineName)
    $ErrorActionPreference = 'Stop'
    $watch = [Diagnostics.Stopwatch]::StartNew()
    $answer = [pscustomobject]@{ Calls = @(); Registry = @(); Values = @(); SysInfoTabs = @(); SignInTabs = @(); SignInOffline = $null; SignInOverlap = $null; PatchOffline = $null; RestartOffline = $null; Error = $null; ReadySeconds = 0; Seconds = 0; Reachable = '' }
    function Get-Message($Exception) {
        while ($Exception.InnerException -and ($Exception -is [Management.Automation.MethodInvocationException] -or $Exception -is [Reflection.TargetInvocationException])) { $Exception = $Exception.InnerException }
        $Exception.Message
    }
    try {
        if ([IntPtr]::Size -ne 4) { throw 'this has to run in 32-bit PowerShell' }
        Add-Type -TypeDefinition $ResolverSource
        [Layer8RegressionResolver]::Register([string[]]@($BuildDir, $ConsoleBin))
        Add-Type -TypeDefinition $RunnerSource
        $flags = [Reflection.BindingFlags]'Static, Public, NonPublic'
        $layer8 = [Reflection.Assembly]::LoadFrom((Join-Path $BuildDir 'Layer8.dll'))
        $device = [Reflection.Assembly]::LoadFrom((Join-Path $BuildDir 'Layer8.Device.dll'))
        function Get-Method($Type, [string]$Name) {
            $method = $Type.GetMethod($Name, $flags)
            if (-not $method) { throw "$($Type.FullName).$Name isn't there (renamed?)" }
            $method
        }
        $actions = $device.GetType('Layer8.Device.ClientActions', $true)
        $settings = $layer8.GetType('Layer8.Layer8Settings', $true)
        $checkReachable = [bool]$settings.GetProperty('CheckReachable').GetValue($null)
        $reachableMs = [int]$settings.GetProperty('ReachableSeconds').GetValue($null) * 1000
        $answer.Reachable = if ($checkReachable) { "port check first, $($reachableMs / 1000) s" } else { 'no port check (Layer8 Settings)' }

        # Each tool as the menus and the dashboard get it ready to run on a device.
        $prepare = Get-Method $actions 'PrepareClientTool'
        $runs = New-Object System.Collections.Generic.List[Delegate]
        foreach ($tool in $Tools) {
            [object[]]$arguments = @($tool, $null, $null, $null)
            if (-not $prepare.Invoke($null, $arguments)) { throw "PrepareClientTool didn't get $tool ready" }
            $runs.Add($arguments[1])
        }

        # The collection's members as a collection run gets them (ClientActions.ProcessAction): SMS_FullCollectionMembership
        # records, through the console's own connection to the SMS Provider.
        [void][Reflection.Assembly]::LoadFrom((Join-Path $ConsoleBin 'Microsoft.ConfigurationManagement.ManagementProvider.dll'))
        [void][Reflection.Assembly]::LoadFrom((Join-Path $ConsoleBin 'AdminUI.WqlQueryEngine.dll'))
        $connection = New-Object Microsoft.ConfigurationManagement.ManagementProvider.WqlQueryEngine.WqlConnectionManager (New-Object Microsoft.ConfigurationManagement.ManagementProvider.SmsNamedValuesDictionary)
        try {
            if (-not $connection.Connect($Server)) { throw "couldn't connect to the SMS Provider on $Server" }
            $records = New-Object System.Collections.Generic.List[object]
            $names = New-Object System.Collections.Generic.List[string]
            $clientRecords = New-Object System.Collections.Generic.List[object]
            $members = $connection.QueryProcessor.ExecuteQuery("SELECT * FROM SMS_FullCollectionMembership WHERE CollectionID = '$CollectionId'")
            # IResultObject works with C#'s foreach but isn't an IEnumerable, so PowerShell walks its enumerator.
            $each = $members.GetEnumerator()
            while ($each.MoveNext()) {
                $records.Add($each.Current)
                $names.Add($each.Current['Name'].StringValue)
                if ($each.Current['IsClient'].BooleanValue) { $clientRecords.Add([pscustomobject]@{ Name = $each.Current['Name'].StringValue; ResourceId = $each.Current['ResourceID'].IntegerValue }) }
            }
            $answer.ReadySeconds = $watch.Elapsed.TotalSeconds

            $remoteTools = $device.GetType('Layer8.Device.RemoteTools', $true)
            $dialog = $device.GetType('Layer8.Device.DeviceProgressDialog', $true)
            $safeAction = $layer8.GetType('Layer8.SafeAction', $true)
            $calls = [Layer8ToolRunner]::Run($records.ToArray(), $names.ToArray(), $Tools, $runs.ToArray(), $checkReachable, $reachableMs,
                (Get-Method $remoteTools 'IsComputerName'), (Get-Method $actions 'EnsureReachable'), (Get-Method $actions 'WaitForResult'),
                (Get-Method $dialog 'DescribeFailure'), (Get-Method $safeAction 'Unwrap'), $TimeoutSeconds)

            # Recent Sign-ins' offline path, as an offline device in a collection run takes it (SignInReader.Read with the
            # quick check): a name that isn't in DNS, with a real client's record, so the check fails and the site's record
            # answers. The first client by name lends its ResourceID.
            $lender = $clientRecords | Sort-Object Name | Select-Object -First 1
            if ($Tools -contains 'RecentSignIns' -and $lender) {
                $signInReader = $device.GetType('Layer8.Device.SignInReader', $true)
                $offlineWatch = [Diagnostics.Stopwatch]::StartNew()
                $offline = [pscustomobject]@{ Name = $OfflineName; Lender = $lender.Name; ResourceId = $lender.ResourceId; Status = $null; Cells = @(); Seconds = 0; Error = $null }
                try {
                    $quickCheckMs = $(if ($checkReachable) { $reachableMs } else { 0 })
                    # BaseObject: New-Object wrapped the connection, and reflection wants the object itself.
                    $siteAnswer = (Get-Method $signInReader 'Read').Invoke($null, [object[]]@($OfflineName, $connection.PSObject.BaseObject, [int]$lender.ResourceId, [int]$quickCheckMs))
                    $siteColumns = (Get-Method $signInReader 'Columns').Invoke($null, [object[]]@($siteAnswer))
                    $offline.Status = $siteColumns.Status
                    $offline.Cells = @(foreach ($cell in $siteColumns.Cells) { [pscustomobject]@{ Column = $cell.Column; Text = $cell.Text } })
                }
                catch { $offline.Error = Get-Message $_.Exception }
                $offline.Seconds = $offlineWatch.Elapsed.TotalSeconds
                $answer.SignInOffline = $offline
            }
            # Why Isn't It Patched?'s offline path, the same way: PatchReader.Read with the quick check, the site answering.
            if ($Tools -contains 'WhyNotPatched' -and $lender) {
                $patchReader = $device.GetType('Layer8.Device.PatchReader', $true)
                $offlineWatch = [Diagnostics.Stopwatch]::StartNew()
                $offline = [pscustomobject]@{ Name = $OfflineName; Lender = $lender.Name; ResourceId = $lender.ResourceId; Status = $null; Cells = @(); Seconds = 0; Error = $null }
                try {
                    $quickCheckMs = $(if ($checkReachable) { $reachableMs } else { 0 })
                    $siteAnswer = (Get-Method $patchReader 'Read').Invoke($null, [object[]]@($OfflineName, $connection.PSObject.BaseObject, [int]$lender.ResourceId, [int]$quickCheckMs))
                    $siteColumns = (Get-Method $patchReader 'Columns').Invoke($null, [object[]]@($siteAnswer))
                    $offline.Status = $siteColumns.Status
                    $offline.Cells = @(foreach ($cell in $siteColumns.Cells) { [pscustomobject]@{ Column = $cell.Column; Text = $cell.Text } })
                }
                catch { $offline.Error = Get-Message $_.Exception }
                $offline.Seconds = $offlineWatch.Elapsed.TotalSeconds
                $answer.PatchOffline = $offline
            }
            # Check Pending Restart's offline path, the same way: RestartReader.Read with the quick check, the site answering.
            if ($Tools -contains 'CheckPendingRestart' -and $lender) {
                $restartReader = $device.GetType('Layer8.Device.RestartReader', $true)
                $offlineWatch = [Diagnostics.Stopwatch]::StartNew()
                $offline = [pscustomobject]@{ Name = $OfflineName; Lender = $lender.Name; ResourceId = $lender.ResourceId; Status = $null; Cells = @(); Seconds = 0; Error = $null }
                try {
                    $quickCheckMs = $(if ($checkReachable) { $reachableMs } else { 0 })
                    $siteAnswer = (Get-Method $restartReader 'Read').Invoke($null, [object[]]@($OfflineName, $connection.PSObject.BaseObject, [int]$lender.ResourceId, [int]$quickCheckMs))
                    $siteColumns = (Get-Method $restartReader 'Columns').Invoke($null, [object[]]@($siteAnswer))
                    $offline.Status = $siteColumns.Status
                    $offline.Cells = @(foreach ($cell in $siteColumns.Cells) { [pscustomobject]@{ Column = $cell.Column; Text = $cell.Text } })
                }
                catch { $offline.Error = Get-Message $_.Exception }
                $offline.Seconds = $offlineWatch.Elapsed.TotalSeconds
                $answer.RestartOffline = $offline
            }
        }
        finally {
            if ($connection -is [IDisposable]) { $connection.Dispose() }
        }

        # Plain objects, so they come back from the job as they are: Quick Status's and Recent Sign-ins' columns with the
        # values they sort by.
        $answer.Calls = @(foreach ($call in $calls) {
            $cells = @()
            $summary = $null
            if ($null -ne $call.Result -and $call.Result.GetType().Name -eq 'DeviceColumns') {
                $summary = $call.Result.Summary
                $cells = @(foreach ($cell in $call.Result.Cells) {
                    $key = $cell.SortKey
                    if ($key -is [TimeSpan]) { $key = $key.TotalSeconds }
                    elseif ($null -ne $key -and -not ($key -is [double] -or $key -is [long] -or $key -is [datetime])) { $key = "$key" }
                    [pscustomobject]@{ Column = $cell.Column; Text = $cell.Text; Key = $key }
                })
            }
            [pscustomobject]@{ Tool = $call.Tool; Device = $call.Device; State = $call.State; Text = $call.Text; Error = $call.Error; Seconds = $call.Seconds; Finished = $call.Finished; Cells = $cells; Summary = $summary }
        })

        # System Information's Sign-ins tab (SystemInfoReader.SignIns) on each device whose Recent Sign-ins came through its
        # event log service, a second or less each. Not where it came over WMI: 45 s more on the site server, for the
        # same reader. Each row as one line, its cells' text split by tabs.
        if ($Tools -contains 'RecentSignIns') {
            $tabOf = Get-Method ($device.GetType('Layer8.Device.SystemInfoReader', $true)) 'SignIns'
            $answer.SignInTabs = @(foreach ($call in $answer.Calls | Where-Object { $_.Tool -eq 'RecentSignIns' -and $_.State -eq 'Completed' }) {
                if (-not @($call.Cells | Where-Object { $_.Column -eq 'Source' -and $_.Text -cmatch '^Device(;|$)' }).Count) { continue }
                try {
                    $tab = $tabOf.Invoke($null, [object[]]@([string]$call.Device))
                    [pscustomobject]@{ Device = $call.Device; Finished = Get-Date; Columns = @($tab.Columns); Rows = @(foreach ($row in $tab.Rows) { (@(foreach ($cell in $row) { "$($cell.Text)" }) -join "`t") }); Note = $tab.Note; Error = $null }
                }
                catch { [pscustomobject]@{ Device = $call.Device; Finished = Get-Date; Columns = @(); Rows = @(); Note = $null; Error = (Get-Message $_.Exception) } }
            })

            # A device whose event log port is blocked, and one whose port answers started 3 s later, as a collection run
            # overlaps them. Before 1.2.0.36 the second waited out the first's 21 s event log connection: Windows' event
            # log API makes every remote read in the process wait behind one that hangs (probe, Nov 30). 3 s is past
            # the first's port check, so a check that stopped working would show as the same wait.
            $blocked = $null
            $open = $null
            foreach ($call in $answer.Calls | Where-Object { $_.Tool -eq 'RecentSignIns' -and $_.State -eq 'Completed' }) {
                $source = "$(@($call.Cells | Where-Object Column -eq 'Source' | ForEach-Object Text) -join '')"
                if (-not $blocked -and $source -like 'Device (WMI)*') { $blocked = $call.Device }
                elseif (-not $open -and $source -cmatch '^Device(;|$)') { $open = $call.Device }
            }
            if ($blocked -and $open) {
                $times = [Layer8ToolRunner]::Overlap((Get-Method ($device.GetType('Layer8.Device.SignInReader', $true)) 'ReadDevice'), $blocked, $open, 3000)
                $answer.SignInOverlap = [pscustomobject]@{ Blocked = $blocked; Open = $open; BlockedResult = $times[0]; OpenResult = $times[1] }
            }
        }

        # Check Pending Restart's registry reads (RestartReader.WindowsReasons): its own HasSubKey, on the registry
        # class made as it makes it, asked about every subkey Windows has under the two keys it looks in. Windows' list
        # comes from the 64-bit provider. A HasSubKey that reads another view (the 32-bit one, as the console is) misses
        # some, and would miss the restart flag too. Nothing on the lab's devices is waiting for a restart, so the flags
        # themselves can't be the test.
        $hasSubKey = Get-Method ($device.GetType('Layer8.Device.RestartReader', $true)) 'HasSubKey'
        $utility = $layer8.GetType('Layer8.Utility', $true)
        $getScope = $utility.GetMethod('GetWMIScope')
        $context64 = $utility.GetMethod('Provider64Context').Invoke($null, $null)
        $restartKeys = 'SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing', 'SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update'
        function Get-SubKeys($Registry, [string]$Key, $Context) {
            $in = $Registry.GetMethodParameters('EnumKey')
            $in['hDefKey'] = [uint32]2147483650
            $in['sSubKeyName'] = $Key
            $options = $null
            if ($Context) { $options = New-Object Management.InvokeMethodOptions; $options.Context = $Context }
            $out = $Registry.InvokeMethod('EnumKey', $in, $options)
            [pscustomobject]@{ Found = [uint32]$out['ReturnValue'] -eq 0; Names = @(@($out['sNames']) | Where-Object { $_ } | Sort-Object) -join '|' }
        }
        $reached = @($answer.Calls | Where-Object { $_.Tool -eq 'OnlineStatus' -and $_.State -eq 'Completed' } | ForEach-Object Device)
        $answer.Registry = @(foreach ($name in $reached) {
            try {
                # [string]: the name comes out of a PowerShell object, and reflection won't take the wrapper for a string.
                $scope = $getScope.Invoke($null, @([string]$name, 'default', $null, $null))
                $registry = New-Object Management.ManagementClass($scope, (New-Object Management.ManagementPath('StdRegProv')), $null)
                foreach ($key in $restartKeys) {
                    $windows = Get-SubKeys $registry $key $context64
                    $subKeys = @($windows.Names -split '\|' | Where-Object { $_ })
                    # BaseObject: New-Object wraps what it makes for PowerShell, and reflection wants the object itself.
                    $missed = @(foreach ($subKey in $subKeys) { if (-not $hasSubKey.Invoke($null, @($registry.PSObject.BaseObject, [string]$key, [string]$subKey))) { $subKey } })
                    [pscustomobject]@{ Device = $name; Key = $key; WindowsFound = $windows.Found; SubKeys = $subKeys.Count; Missed = @($missed); Error = $null }
                }
            }
            catch { [pscustomobject]@{ Device = $name; Key = $null; WindowsFound = $false; SubKeys = 0; Missed = @(); Error = (Get-Message $_.Exception) } }
        })

        # Registry values as Layer8 reads them, against what the 64-bit provider gives for the same value:
        #   Provisioning mode: ClientActions.ProvisioningModeValue, behind the dashboard's Client column and Turn Off
        #     Provisioning Mode. Every lab machine has it, "false"; a read from another view comes back with none.
        #   Registry values: SystemInfoReader.RegistryValue, behind Windows Security's Defender for Endpoint line and
        #     the Windows version on System Information and the dashboard. Defender for Endpoint's key isn't in the
        #     32-bit view at all, but its value is missing in both on the lab's devices (not onboarded), so it can't
        #     tell them apart; ProgramFilesDir can: "C:\Program Files" in the 64-bit view, "C:\Program Files (x86)"
        #     in the 32-bit one.
        function Get-StringValue64($Scope, [string]$Key, [string]$Name) {
            $registry = New-Object Management.ManagementClass($Scope, (New-Object Management.ManagementPath('StdRegProv')), $null)
            $in = $registry.GetMethodParameters('GetStringValue')
            $in['hDefKey'] = [uint32]2147483650
            $in['sSubKeyName'] = $Key
            $in['sValueName'] = $Name
            $options = New-Object Management.InvokeMethodOptions
            $options.Context = $context64
            $registry.InvokeMethod('GetStringValue', $in, $options)['sValue']
        }
        $reader = $device.GetType('Layer8.Device.SystemInfoReader', $true)
        $valueReads = @(
            [pscustomobject]@{
                Check = 'Provisioning mode as Layer8 reads it'; Method = 'ClientActions.ProvisioningModeValue'
                Info = $actions.GetMethod('ProvisioningModeValue', $flags); Key = 'SOFTWARE\Microsoft\CCM\CcmExec'; Name = 'ProvisioningMode'
                Arguments = { param($scope) , @($scope) }
                Means = "the dashboard's Client column and Turn Off Provisioning Mode can't see a client in provisioning mode"
            }
            [pscustomobject]@{
                Check = 'Registry values as Layer8 reads them'; Method = 'SystemInfoReader.RegistryValue'
                Info = $reader.GetMethod('RegistryValue', $flags, $null, [Type[]]@([Management.ManagementScope], [string], [string], [string]), $null)
                Key = 'SOFTWARE\Microsoft\Windows\CurrentVersion'; Name = 'ProgramFilesDir'
                Arguments = { param($scope) , @($scope, 'GetStringValue', 'SOFTWARE\Microsoft\Windows\CurrentVersion', 'ProgramFilesDir') }
                Means = "Windows Security says Not onboarded on a device onboarded to Defender for Endpoint, whose key isn't in that view"
            }
        )
        $answer.Values = @(foreach ($read in $valueReads) {
            if (-not $read.Info) { [pscustomobject]@{ Check = $read.Check; Method = $read.Method; Means = $read.Means; Device = $null; Layer8 = $null; Windows = $null; Error = 'missing' }; continue }
            foreach ($name in $reached) {
                try {
                    # BaseObject, as for HasSubKey: reflection wants the scope itself, not PowerShell's wrapper round it.
                    $scope = ($getScope.Invoke($null, @([string]$name, 'default', $null, $null))).PSObject.BaseObject
                    $layer8Value = $read.Info.Invoke($null, [object[]](& $read.Arguments $scope))
                    [pscustomobject]@{ Check = $read.Check; Method = $read.Method; Means = $read.Means; Device = $name; Layer8 = $layer8Value; Windows = (Get-StringValue64 $scope $read.Key $read.Name); Error = $null }
                }
                catch { [pscustomobject]@{ Check = $read.Check; Method = $read.Method; Means = $read.Means; Device = $name; Layer8 = $null; Windows = $null; Error = (Get-Message $_.Exception) } }
            }
        })

        # System Information's Startup, Events and Client Settings tabs (1.5), read as the window reads them, on each
        # device Online Status reached: each reader's Read(host), with the Client Settings tab given this run's site
        # connection and the device's ResourceID for its From column. First a known event goes into one device's
        # Application log (eventcreate: a warning from source Layer8Test, ID 999; Windows can't delete one event, and
        # it's harmless), so the Events tab has something to find. DEV02 when the run reaches it. eventcreate runs on
        # the device itself, started over WMI: its /S switch needs Remote Registry, which is off on DEV02 (as on most
        # PCs). A write that fails only leaves the test event out; the check says so.
        $startupType = $device.GetType('Layer8.Device.StartupReader', $true)
        $eventType = $device.GetType('Layer8.Device.EventReader', $true)
        $settingsType = $device.GetType('Layer8.Device.ClientSettingsReader', $true)
        $instanceFlags = [Reflection.BindingFlags]'Instance, Public, NonPublic'
        $eventDevice = if ($reached -contains 'DEV02') { 'DEV02' } else { @($reached | Where-Object { $_ -ne ($Server -split '\.')[0] }) | Select-Object -First 1 }
        $eventWritten = $null
        if ($eventDevice) {
            $eventText = "Layer8 regression: System Information's Events tab test event, $(Get-Date -Format s)"
            try {
                $eventCim = New-CimSession -ComputerName $eventDevice -SessionOption (New-CimSessionOption -Protocol Dcom) -OperationTimeoutSec 30
                try {
                    $started = Invoke-CimMethod -CimSession $eventCim -ClassName Win32_Process -MethodName Create -Arguments @{ CommandLine = "eventcreate.exe /ID 999 /L APPLICATION /T WARNING /SO Layer8Test /D `"$eventText`"" }
                    if ($started.ReturnValue -eq 0) {
                        # Wait for it to finish (a second or two), so the tab reads after the event is there.
                        $until = (Get-Date).AddSeconds(20)
                        while ((Get-Date) -lt $until -and @(Get-CimInstance -CimSession $eventCim -ClassName Win32_Process -Filter "ProcessId = $($started.ProcessId)").Count) { Start-Sleep -Milliseconds 500 }
                        $eventWritten = $eventText
                    }
                }
                finally { Remove-CimSession $eventCim }
            }
            catch { $eventWritten = $null }
        }
        function Read-Tab([string]$Name, [string]$Tab, $Reader, $Type) {
            $tabWatch = [Diagnostics.Stopwatch]::StartNew()
            try {
                $table = $Type.GetMethod('Read', $instanceFlags).Invoke($Reader, [object[]]@($Name))
                [pscustomobject]@{ Device = $Name; Tab = $Tab; Columns = @($table.Columns); Rows = @(foreach ($row in $table.Rows) { (@(foreach ($cell in $row) { if ($cell.Full) { $cell.Full -replace '\s+', ' ' } else { "$($cell.Text)" } }) -join "`t") }); Note = $table.Note; Error = $null; Seconds = $tabWatch.Elapsed.TotalSeconds; Finished = Get-Date; EventDevice = $eventDevice; EventText = $eventWritten }
            }
            catch { [pscustomobject]@{ Device = $Name; Tab = $Tab; Columns = @(); Rows = @(); Note = $null; Error = (Get-Message $_.Exception); Seconds = $tabWatch.Elapsed.TotalSeconds; Finished = Get-Date; EventDevice = $eventDevice; EventText = $eventWritten } }
        }
        $resourceIds = @{}
        foreach ($record in $clientRecords) { $resourceIds[$record.Name] = $record.ResourceId }
        # Its own connection to the SMS Provider: the tool run's is closed by now.
        $site = New-Object Microsoft.ConfigurationManagement.ManagementProvider.WqlQueryEngine.WqlConnectionManager (New-Object Microsoft.ConfigurationManagement.ManagementProvider.SmsNamedValuesDictionary)
        if (-not $site.Connect($Server)) { $site = $null }
        $answer.SysInfoTabs = @(foreach ($name in $reached) {
            $startup = [Activator]::CreateInstance($startupType)
            Read-Tab $name 'Startup' $startup $startupType
            $startupType.GetField('ShowWindowsOwn', $instanceFlags).SetValue($startup, $true)
            Read-Tab $name 'Startup, Windows'' own shown' $startup $startupType
            $events = [Activator]::CreateInstance($eventType)
            Read-Tab $name 'Events' $events $eventType
            $eventType.GetField('CriticalOnly', $instanceFlags).SetValue($events, $true)
            $eventType.GetField('Hours', $instanceFlags).SetValue($events, 168)
            Read-Tab $name 'Events, critical only, 7 days' $events $eventType
            $id = 0
            if ($resourceIds.ContainsKey($name)) { $id = [int]$resourceIds[$name] }
            $siteObject = $null
            if ($site) { $siteObject = $site.PSObject.BaseObject }
            $settingsReader = $settingsType.GetConstructors($instanceFlags)[0].Invoke(@($siteObject, $id))
            $settingsTab = Read-Tab $name 'Client Settings' $settingsReader $settingsType
            $settingsTab | Add-Member -NotePropertyName ResourceId -NotePropertyValue $id
            $settingsTab
        })
        if ($site -is [IDisposable]) { $site.Dispose() }
    }
    catch {
        $answer.Error = "script error at line {0}: {1}" -f $_.InvocationInfo.ScriptLineNumber, (Get-Message $_.Exception)
    }
    $answer.Seconds = $watch.Elapsed.TotalSeconds
    $answer
}

# List Missing Updates' answer, worked out again from the client's own classes as ClientActions.MissingUpdates works
# it out: what's deployed and missing (CCM_SoftwareUpdate), and what the last scan says it needs that no deployment
# covers (CCM_UpdateStatus), each by KB, five shown and the rest counted.
function Get-MissingUpdatesText([string]$Name) {
    $session = New-CimSession -ComputerName $Name -SessionOption (New-CimSessionOption -Protocol Dcom) -OperationTimeoutSec 60
    try {
        $keyOf = { param($article, $title) if ($article) { "KB$article" } elseif ($title) { $title } else { '(unnamed update)' } }
        $guidOf = {
            param($id)
            $found = [regex]::Matches([string]$id, '[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}')
            if ($found.Count) { $found[$found.Count - 1].Value.ToLowerInvariant() }
        }
        $deployed = New-Object System.Collections.Generic.List[string]
        $deployedIds = New-Object 'System.Collections.Generic.HashSet[string]'
        foreach ($update in Get-CimInstance -CimSession $session -Namespace 'root\ccm\ClientSDK' -Query 'SELECT * FROM CCM_SoftwareUpdate WHERE ComplianceState = 0') {
            $updateKey = & $keyOf $update.ArticleID $update.Name
            if (-not $deployed.Contains($updateKey)) { $deployed.Add($updateKey) }
            if ($update.CimInstanceProperties['UpdateID']) { $id = & $guidOf $update.UpdateID; if ($id) { [void]$deployedIds.Add($id) } }
        }
        $needed = New-Object System.Collections.Generic.List[string]
        $note = $null
        try {
            $scans = @(Get-CimInstance -CimSession $session -Namespace 'root\ccm\ScanAgent' -Query 'SELECT LastCompletionTime FROM CCM_ScanUpdateSourceHistory' |
                Where-Object { $_.LastCompletionTime -is [datetime] -and $_.LastCompletionTime.Year -gt 2000 })
            if (-not $scans) { $note = 'No update scan yet' }
            else {
                # What a deployment targets (1.2.0.40): a scanned-missing update in it is deployed, even when
                # CCM_SoftwareUpdate leaves it out, as DEV01's KB5132061 on Nov 30.
                $targeted = New-Object 'System.Collections.Generic.HashSet[string]'
                foreach ($update in Get-CimInstance -CimSession $session -Namespace 'root\ccm\SoftwareUpdates\DeploymentAgent' -Query 'SELECT UpdateId FROM CCM_TargetedUpdateEx1') {
                    $id = & $guidOf $update.UpdateId
                    if ($id) { [void]$targeted.Add($id) }
                }
                foreach ($update in Get-CimInstance -CimSession $session -Namespace 'root\ccm\SoftwareUpdates\UpdatesStore' -Query "SELECT Article, Title, UniqueId FROM CCM_UpdateStatus WHERE Status = 'Missing'") {
                    $updateKey = & $keyOf $update.Article $update.Title
                    $id = & $guidOf $update.UniqueId
                    if ($deployed.Contains($updateKey) -or ($id -and $deployedIds.Contains($id))) { continue }
                    if ($id -and $targeted.Contains($id)) { $deployed.Add($updateKey); [void]$needed.Remove($updateKey); continue }
                    if (-not $needed.Contains($updateKey)) { $needed.Add($updateKey) }
                }
            }
        }
        catch {
            if (Test-CimError $_ 'InvalidNamespace', 'InvalidClass') { $note = 'No update scan results' } else { throw }
        }
        if ($deployed.Count -eq 0 -and $needed.Count -eq 0 -and -not $note) { return 'No missing updates' }
        $summarize = { param($items) if ($items.Count -le 5) { $items -join ', ' } else { (@($items)[0..4] -join ', ') + " (+$($items.Count - 5) more)" } }
        $deployedPart = 'Deployed: none missing'
        if ($deployed.Count) { $deployedPart = 'Deployed, missing: ' + (& $summarize $deployed) }
        $neededPart = $note
        if (-not $neededPart) { $neededPart = 'Nothing else needed'; if ($needed.Count) { $neededPart = 'Needed, not deployed: ' + (& $summarize $needed) } }
        "$deployedPart. $neededPart"
    }
    finally {
        Remove-CimSession -CimSession $session -ErrorAction SilentlyContinue
    }
}

# Recent Sign-ins, read again by this script from the device's own records: the session log and the Security log
# through Get-WinEvent, or the Security log over WMI (DCOM) where the device's event log service doesn't answer, and
# ProfileList for people the logs don't reach. The rules are SignInReader's, written apart from it: fields by name
# from each event's XML where Layer8 takes them by position, Windows' own sessions dropped here rather than in the
# query, a split-token pair found from either half, local accounts named through Win32_UserAccount where Layer8 uses
# Win32_SID. So it catches Layer8 drifting from the logs, not a mistake made the same way in both. Every event is kept
# with its time, so each comparison can leave out what happened after Layer8's own read.
function Test-SignInPerson([string]$User) {
    if (-not $User) { return $false }
    $name = ($User -split '\\', 2)[-1].Trim()
    [bool]$name -and -not $name.EndsWith('$') -and $name -notmatch '^defaultuser\d+$'
}

function Test-SignInLocal([string]$Device, [string]$User) {
    $slash = "$User".IndexOf('\')
    $slash -gt 0 -and $User.Substring(0, $slash) -eq $Device.Split('.')[0]
}

function Convert-LogonId([string]$Text) {
    $Text = "$Text".Trim()
    if ($Text -match '^0x([0-9a-fA-F]+)$') { return [Convert]::ToUInt64($Matches[1], 16) }
    if ($Text -match '^\d+$') { return [uint64]$Text }
    [uint64]0
}

# The Security log's people, from logons as { Time, Sid, User, Type, Process, Virtual, LogonId, Linked, Address }:
# each unlock (7) as a sign they were there, and with $SignInsToo each sign-in (2, 10, 11), a split-token pair once and
# none whose every half signed out within a second. $Logoffs holds each logon ID's first sign-out, by the ID as text.
function Add-SecurityLogEvents($Events, $Logons, [hashtable]$Logoffs, [bool]$SignInsToo, [string]$Log, [hashtable]$Names) {
    $people = @($Logons | Where-Object { $_.Virtual -eq '%%1843' -and $_.Sid -match '^S-1-5-21-' -and "$($_.Process)".Trim() -eq 'User32' -and (Test-SignInPerson $_.User) })
    foreach ($logon in $people) { $Names[$logon.Sid] = $logon.User }
    foreach ($logon in $people | Where-Object Type -eq 7) { $Events.Add([pscustomobject]@{ Time = $logon.Time; User = $logon.User; SignIn = $false; Address = $null; Log = $Log }) }
    if (-not $SignInsToo) { return }
    $pairs = $people | Where-Object { $_.Type -in 2, 10, 11 } | Group-Object { if ($_.Linked) { '{0}-{1}' -f [Math]::Min($_.LogonId, $_.Linked), [Math]::Max($_.LogonId, $_.Linked) } else { "$($_.LogonId)" } }
    foreach ($pair in $pairs) {
        $halves = @($pair.Group | Sort-Object Time)
        $first = $halves[0]
        $ids = @(@($halves | ForEach-Object { $_.LogonId; $_.Linked }) | Where-Object { $_ } | Sort-Object -Unique)
        $open = @($ids | Where-Object { -not ($Logoffs.ContainsKey("$_") -and [Math]::Abs(($Logoffs["$_"] - $first.Time).TotalSeconds) -le 1) })
        if (-not $open.Count) { continue }
        $address = 'LOCAL'
        if ($first.Type -eq 10) { $address = $(if ($first.Address -and $first.Address -ne '-') { $first.Address } else { '-' }) }
        $Events.Add([pscustomobject]@{ Time = $first.Time; User = $first.User; SignIn = $true; Address = $address; Log = $Log })
    }
}

function Read-SignIns([string]$Name) {
    $read = [pscustomobject]@{ Device = $Name; Route = $null; Since = $null; Events = (New-Object System.Collections.Generic.List[object]); Profiles = @(); Error = $null; Seconds = 0 }
    $watch = [Diagnostics.Stopwatch]::StartNew()
    $names = @{}
    $cim = $null
    $noEvents = 'NoMatchingEventsFound*'
    try {
        $sessionEvents = @()
        try {
            $sessionEvents = @(Get-WinEvent -ComputerName $Name -LogName $sessionLogName -ErrorAction Stop)
            $read.Route = 'Device'
        }
        catch {
            # A plain EventLogException is the event log service not answering at all (RPC server unavailable).
            if ($_.FullyQualifiedErrorId -like $noEvents) { $read.Route = 'Device' }
            elseif ($_.Exception.GetType() -eq [Diagnostics.Eventing.Reader.EventLogException]) { $read.Route = 'Device (WMI)' }
            else { throw }
        }

        if ($read.Route -eq 'Device') {
            $sessionSince = $null
            foreach ($record in $sessionEvents) {
                if (-not $sessionSince -or $record.TimeCreated -lt $sessionSince) { $sessionSince = $record.TimeCreated }
                if ($record.Id -notin 21, 23, 24, 25) { continue }
                $data = ([xml]$record.ToXml()).Event.UserData.EventXML
                $user = "$($data.User)".Trim()
                if (-not (Test-SignInPerson $user)) { continue }
                $address = $null
                if ($record.Id -in 21, 25) { $address = "$($data.Address)".Trim() }
                $read.Events.Add([pscustomobject]@{ Time = $record.TimeCreated; User = $user; SignIn = ($record.Id -eq 21); Address = $address; Log = 'Session log' })
            }
            # Every keyboard and Remote Desktop logon and unlock, Windows' own included: they're left out by name below.
            $xpath = "*[System[EventID=4624]] and *[EventData[Data[@Name='LogonType']='2' or Data[@Name='LogonType']='7' or Data[@Name='LogonType']='10' or Data[@Name='LogonType']='11']]"
            $logons = @()
            try {
                $logons = @(foreach ($record in Get-WinEvent -ComputerName $Name -LogName Security -FilterXPath $xpath -ErrorAction Stop) {
                    $fields = @{}
                    foreach ($field in ([xml]$record.ToXml()).Event.EventData.Data) { $fields[$field.Name] = $field.'#text' }
                    $domain = "$($fields.TargetDomainName)".Trim()
                    $user = "$($fields.TargetUserName)".Trim()
                    if ($domain) { $user = "$domain\$user" }
                    [pscustomobject]@{ Time = $record.TimeCreated; Sid = $fields.TargetUserSid; User = $user; Type = [int]$fields.LogonType; Process = $fields.LogonProcessName; Virtual = $fields.VirtualAccount
                        LogonId = (Convert-LogonId $fields.TargetLogonId); Linked = (Convert-LogonId $fields.TargetLinkedLogonId); Address = $fields.IpAddress }
                })
            }
            catch { if ($_.FullyQualifiedErrorId -notlike $noEvents) { throw } }
            $logoffs = @{}
            $securitySince = $null
            if ($null -eq $sessionSince) {
                # No session log: the sign-ins are the Security log's, so its sign-outs and its reach are needed too.
                $outs = "*[System[EventID=4634]] and *[EventData[Data[@Name='LogonType']='2' or Data[@Name='LogonType']='10' or Data[@Name='LogonType']='11']]"
                try {
                    foreach ($record in Get-WinEvent -ComputerName $Name -LogName Security -FilterXPath $outs -ErrorAction Stop) {
                        $id = "$(Convert-LogonId ([string]$record.Properties[3].Value))"
                        if ($id -ne '0' -and -not $logoffs.ContainsKey($id)) { $logoffs[$id] = $record.TimeCreated }
                    }
                }
                catch { if ($_.FullyQualifiedErrorId -notlike $noEvents) { throw } }
                $securitySince = @(Get-WinEvent -ComputerName $Name -LogName Security -Oldest -MaxEvents 1 -ErrorAction SilentlyContinue)[0].TimeCreated
                foreach ($logon in $logons) { if (-not $securitySince -or $logon.Time -lt $securitySince) { $securitySince = $logon.Time } }
            }
            Add-SecurityLogEvents $read.Events $logons $logoffs ($null -eq $sessionSince) 'Security log' $names
            $read.Since = $(if ($null -ne $sessionSince) { $sessionSince } else { $securitySince })
        }
        else {
            $cim = New-CimSession -ComputerName $Name -SessionOption (New-CimSessionOption -Protocol Dcom) -OperationTimeoutSec 120
            $logons = New-Object System.Collections.Generic.List[object]
            $logoffs = @{}
            # The same 14 days Layer8 reads over WMI (RecentSignIns.WmiDays, 1.2.0.38). On a device whose log reaches
            # further, the two cutoffs are the seconds apart that the two reads are.
            $from = [Management.ManagementDateTimeConverter]::ToDmtfDateTime((Get-Date).AddDays(-14))
            foreach ($entry in Get-CimInstance -CimSession $cim -Query "SELECT EventCode, InsertionStrings, TimeGenerated FROM Win32_NTLogEvent WHERE Logfile = 'Security' AND (EventCode = 4624 OR EventCode = 4634) AND TimeGenerated >= '$from'") {
                $time = $entry.TimeGenerated
                $fields = @($entry.InsertionStrings)
                if (-not $read.Since -or $time -lt $read.Since) { $read.Since = $time }
                if ($entry.EventCode -eq 4634) {
                    if ($fields.Count -ge 4) {
                        $id = "$(Convert-LogonId $fields[3])"
                        if ($id -ne '0' -and -not $logoffs.ContainsKey($id)) { $logoffs[$id] = $time }
                    }
                    continue
                }
                # WMI gives no names, so by position: VirtualAccount and TargetLinkedLogonId at 25 and 26 in version 3
                # (28 fields), 24 and 25 in version 2 (27).
                if ($fields.Count -lt 27) { continue }
                $tail = $(if ($fields.Count -ge 28) { 25 } else { 24 })
                $domain = "$($fields[6])".Trim()
                $user = "$($fields[5])".Trim()
                if ($domain) { $user = "$domain\$user" }
                $logons.Add([pscustomobject]@{ Time = $time; Sid = $fields[4]; User = $user; Type = [int]$fields[8]; Process = $fields[9]; Virtual = $fields[$tail]
                    LogonId = (Convert-LogonId $fields[7]); Linked = (Convert-LogonId $fields[$tail + 1]); Address = "$($fields[18])".Trim() })
            }
            Add-SecurityLogEvents $read.Events $logons $logoffs $true 'Security log over WMI' $names
        }

        # ProfileList: people whose last profile load is older than the logs reach, named by the device for its own
        # accounts, by this computer for domain accounts, or by the profile's folder.
        if ($read.Since) {
            if (-not $cim) { $cim = New-CimSession -ComputerName $Name -SessionOption (New-CimSessionOption -Protocol Dcom) -OperationTimeoutSec 60 }
            $hklm = [uint32]2147483650
            $listKey = 'SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList'
            $registry = @{ CimSession = $cim; Namespace = 'root\default'; ClassName = 'StdRegProv' }
            $sids = @((Invoke-CimMethod @registry -MethodName EnumKey -Arguments @{ hDefKey = $hklm; sSubKeyName = $listKey }).sNames)
            $read.Profiles = @(foreach ($sid in $sids | Where-Object { $_ -match '^S-1-5-21(-\d+)+$' }) {
                $key = "$listKey\$sid"
                $high = (Invoke-CimMethod @registry -MethodName GetDWORDValue -Arguments @{ hDefKey = $hklm; sSubKeyName = $key; sValueName = 'LocalProfileLoadTimeHigh' }).uValue
                $low = (Invoke-CimMethod @registry -MethodName GetDWORDValue -Arguments @{ hDefKey = $hklm; sSubKeyName = $key; sValueName = 'LocalProfileLoadTimeLow' }).uValue
                if ($null -eq $high -or $null -eq $low) { continue }
                $fileTime = ([long]$high -shl 32) -bor [long]$low
                if ($fileTime -le 0) { continue }
                $loaded = [datetime]::FromFileTimeUtc($fileTime).ToLocalTime()
                if ($loaded -ge $read.Since) { continue }
                $user = $names[$sid]
                if (-not $user) {
                    $account = @(Get-CimInstance -CimSession $cim -ClassName Win32_UserAccount -Filter "LocalAccount = TRUE AND SID = '$sid'")
                    if ($account) { $user = "$($account[0].Domain)\$($account[0].Name)" }
                    else {
                        try { $user = ([Security.Principal.SecurityIdentifier]$sid).Translate([Security.Principal.NTAccount]).Value }
                        catch { $user = Split-Path -Leaf "$((Invoke-CimMethod @registry -MethodName GetExpandedStringValue -Arguments @{ hDefKey = $hklm; sSubKeyName = $key; sValueName = 'ProfileImagePath' }).sValue)".TrimEnd('\') }
                    }
                }
                [pscustomobject]@{ Sid = $sid; User = $user; Loaded = $loaded }
            })
        }
    }
    catch { $read.Error = $_.Exception.Message.Trim() }
    finally { if ($cim) { Remove-CimSession -CimSession $cim } }
    $read.Seconds = $watch.Elapsed.TotalSeconds
    $read
}

# Each person, as Recent Sign-ins sums them up from the events up to $Until: the most recently seen first, then the
# profile loads the logs don't cover.
function Get-SignInPeople($Read, [datetime]$Until) {
    $events = @($Read.Events | Where-Object { $_.Time -le $Until })
    $people = @(@(foreach ($group in $events | Group-Object User) {
        $mine = @($group.Group | Sort-Object Time)
        $signIns = @($mine | Where-Object SignIn)
        $remote = @($mine | Where-Object { $_.Address -and $_.Address -ne 'LOCAL' })
        $addresses = @($remote | Where-Object { $_.Address -ne '-' } | Group-Object Address | Sort-Object { @($_.Group | Sort-Object Time)[-1].Time } -Descending | ForEach-Object Name)
        $user = $mine[-1].User
        [pscustomobject]@{
            User = $user; Local = (Test-SignInLocal $Read.Device $user); Keyboard = [bool]@($mine | Where-Object { $_.Address -eq 'LOCAL' }).Count; Remote = [bool]$remote.Count
            Addresses = ($addresses -join ', '); SignIns = $signIns.Count; LastSignIn = $(if ($signIns) { $signIns[-1].Time } else { $null }); LastSeen = $mine[-1].Time
            DaysActive = @($mine | ForEach-Object { $_.Time.Date } | Sort-Object -Unique).Count; Source = (@($mine | ForEach-Object Log | Sort-Object -Unique) -join ', '); ProfileLoaded = $null
        }
    }) | Sort-Object LastSeen -Descending)
    $named = New-Object System.Collections.Generic.List[string]
    foreach ($person in $people) { $named.Add($person.User) }
    $profiles = @(foreach ($profile in $Read.Profiles) {
        if (-not (Test-SignInPerson $profile.User) -or @($named | Where-Object { $_ -eq $profile.User }).Count) { continue }
        $named.Add($profile.User)
        [pscustomobject]@{ User = $profile.User; Local = (Test-SignInLocal $Read.Device $profile.User); Keyboard = $false; Remote = $false; Addresses = ''; SignIns = 0; LastSignIn = $null; LastSeen = $null; DaysActive = 0; Source = 'Profile'; ProfileLoaded = $profile.Loaded }
    })
    @($people) + @($profiles)
}

# SignInReader's labels: the name with "(local account)", how they came in, and the name tagged for the Others column.
function Get-SignInLabel($Person) { if ($Person.Local) { "$($Person.User) (local account)" } else { $Person.User } }
function Get-SignInHow($Person) {
    if ($Person.ProfileLoaded) { return 'Profile loaded ' + $Person.ProfileLoaded.ToString('g') }
    $how = ''
    if ($Person.Keyboard -and $Person.Remote) { $how = 'Keyboard and Remote Desktop' } elseif ($Person.Keyboard) { $how = 'Keyboard' } elseif ($Person.Remote) { $how = 'Remote Desktop' }
    if ($how -and $Person.Addresses) { "$how from $($Person.Addresses)" } else { $how }
}
function Get-SignInTagged($Person) {
    $tags = @()
    if ($Person.Local) { $tags += 'local account' }
    if ($Person.ProfileLoaded) { $tags += 'profile loaded ' + $Person.ProfileLoaded.ToString('d') }
    if ($tags) { "$($Person.User) ($($tags -join ', '))" } else { $Person.User }
}
# ClientActions.Summarize: five, then how many more.
function Join-Shown([string[]]$Items) {
    if ($Items.Count -le 5) { return $Items -join ', ' }
    ($Items[0..4] -join ', ') + " (+$($Items.Count - 5) more)"
}
function Format-SignInDate($Value) { if ($Value) { $Value.ToString('g') } else { '' } }

# Recent Sign-ins' columns on one device against this script's read of it.
function Test-SignInColumns([string]$Check, $Call, $Read) {
    if ($Call.State -ne 'Completed') { Add-Result FAIL $Check "expected 'Online' and its columns, got '$($Call.Text)'"; return }
    $cell = @{}
    foreach ($entry in $Call.Cells) { $cell[$entry.Column] = $entry }
    $wrong = New-Object System.Collections.Generic.List[string]
    if ($Call.Text -cne 'Online') { $wrong.Add("Status '$($Call.Text)', not 'Online'") }
    foreach ($column in 'Last person', 'Last seen', 'How', 'Others', 'Since', 'Source') { if (-not $cell.ContainsKey($column)) { $wrong.Add("no $column column") } }
    if ($wrong.Count) { Add-Result FAIL $Check ($wrong -join '; '); return }

    $people = @(Get-SignInPeople $Read $Call.Finished)
    # The last person is the one seen last; a profile load has no "last seen" and comes after everyone the logs have.
    $last = $null
    $others = $people
    if ($people.Count -and $people[0].LastSeen) { $last = $people[0]; $others = @($people | Select-Object -Skip 1) }
    $want = [ordered]@{
        'Last person' = $(if ($last) { Get-SignInLabel $last } else { 'Nobody' })
        'Last seen'   = $(if ($last) { $last.LastSeen.ToString('g') } else { '' })
        'How'         = $(if ($last) { Get-SignInHow $last } else { '' })
        'Others'      = (Join-Shown @($others | ForEach-Object { Get-SignInTagged $_ }))
    }
    foreach ($column in $want.Keys) { if ("$($cell[$column].Text)" -ne $want[$column]) { $wrong.Add("$column '$($cell[$column].Text)', the script reads '$($want[$column])'") } }
    $seenKey = $cell['Last seen'].Key
    if ($last -and $seenKey -is [datetime] -and $seenKey.ToString('yyyy-MM-dd HH:mm:ss') -ne $last.LastSeen.ToString('yyyy-MM-dd HH:mm:ss')) { $wrong.Add(("Last seen {0:yyyy-MM-dd HH:mm:ss}, the script reads {1:yyyy-MM-dd HH:mm:ss}" -f $seenKey, $last.LastSeen)) }
    # Since: the device's oldest event, so it matches to the second unless the log is full. A full Security log
    # overwrites its oldest events all the time, and then this script's read, a little later, starts a little later:
    # the site server's reached 3 days over WMI (Nov 30), and on Dec 5 it was full at 20 MB, losing about 8 events a
    # second, so its oldest event moved 32 minutes between the dashboard's read and this script's (event log service).
    # Later by up to an hour fits; earlier, or a time zone's hours later, doesn't.
    $sinceKey = $cell['Since'].Key
    if ($Read.Since -and $sinceKey -is [datetime]) {
        $apart = ($Read.Since - $sinceKey).TotalSeconds
        $fits = [Math]::Abs($apart) -lt 1 -or ($apart -ge 0 -and $apart -le 3600)
        if (-not $fits) { $wrong.Add(("Since {0:yyyy-MM-dd HH:mm:ss}, the script reads {1:yyyy-MM-dd HH:mm:ss}" -f $sinceKey, $Read.Since)) }
    }
    elseif ([bool]$Read.Since -ne ($sinceKey -is [datetime])) { $wrong.Add("Since '$($cell['Since'].Text)', the script reads '$(Format-SignInDate $Read.Since)'") }
    $source = "$($cell['Source'].Text)"
    if ($Read.Route -eq 'Device' -and $source -cne 'Device') { $wrong.Add("Source '$source', expected 'Device': this script read both logs through the event log service") }
    if ($Read.Route -eq 'Device (WMI)' -and -not $source.StartsWith('Device (WMI); the event log service didn''t answer', [StringComparison]::Ordinal)) { $wrong.Add("Source '$source', expected the WMI route: the event log service didn't answer this script either") }
    if ($wrong.Count) { Add-Result FAIL $Check ($wrong -join '; ') } else { Add-Result PASS $Check $Call.Summary }
}

# System Information's Sign-ins tab on one device against this script's read of it, row for row.
function Test-SignInTab([string]$Check, $Tab, $Read) {
    if ($Tab.Error) { Add-Result FAIL $Check "it couldn't read the device: $($Tab.Error)"; return }
    $people = @(Get-SignInPeople $Read $Tab.Finished)
    $want = @(foreach ($person in $people) {
        $counted = -not $person.ProfileLoaded
        @((Get-SignInLabel $person), (Get-SignInHow $person), (Format-SignInDate $person.LastSignIn), (Format-SignInDate $person.LastSeen),
            $(if ($counted) { "$($person.SignIns)" } else { '' }), $(if ($counted) { "$($person.DaysActive)" } else { '' }), $person.Addresses, $person.Source) -join "`t"
    })
    $got = @($Tab.Rows)
    $wrong = New-Object System.Collections.Generic.List[string]
    if ($got.Count -ne $want.Count) { $wrong.Add("$($got.Count) rows, the script reads $($want.Count) people") }
    for ($i = 0; $i -lt [Math]::Max($got.Count, $want.Count); $i++) {
        $have = $(if ($i -lt $got.Count) { $got[$i] } else { '(none)' })
        $should = $(if ($i -lt $want.Count) { $want[$i] } else { '(none)' })
        if ($have -ne $should) { $wrong.Add("row $($i + 1) '$($have -replace "`t", ' | ')', the script reads '$($should -replace "`t", ' | ')'") }
    }
    $note = $(if ($Read.Since) { "back to $($Read.Since.ToString('g')), as far as the device's logs reach" } else { "the device's logs are empty" })
    if (-not "$($Tab.Note)".StartsWith($note, [StringComparison]::Ordinal)) { $wrong.Add("status line '$($Tab.Note)', expected '$note'") }
    if ($wrong.Count) { Add-Result FAIL $Check (($wrong | Select-Object -First 4) -join '; ') } else { Add-Result PASS $Check ('{0} rows; {1}' -f $want.Count, $Tab.Note) }
}

# The offline path: a name that isn't in DNS with a real client's ResourceID, against the site's record of that client.
function Test-SignInOffline($Offline) {
    $check = "Recent Sign-ins on an offline device ($($Offline.Name), with $($Offline.Lender)'s site record)"
    $inDns = $true
    try { [void][Net.Dns]::GetHostAddresses($Offline.Name) } catch { $inDns = $false }
    if ($inDns) { Add-Result SKIP $check "$($Offline.Name) is in DNS, so it isn't an offline device"; return }
    if ($Offline.Error) { Add-Result FAIL $check "it threw: $($Offline.Error)"; return }
    $site = Get-Site
    $id = [int]$Offline.ResourceId
    $last = $null
    $asOf = $null
    foreach ($row in Get-WmiObject -ComputerName $site.Server -Namespace $site.Namespace -Query "SELECT UserName, UserDomainName, LastLogonUser, LastDDR FROM SMS_CombinedDeviceResources WHERE ResourceID = $id") {
        $asOf = ConvertFrom-SiteTime $row.LastDDR
        $name = $(if ("$($row.LastLogonUser)".Trim()) { "$($row.LastLogonUser)".Trim() } else { "$($row.UserName)".Trim() })
        if ($name) { $last = $(if ("$($row.UserDomainName)".Trim() -and $name -notlike '*\*') { "$("$($row.UserDomainName)".Trim())\$name" } else { $name }) }
    }
    $others = @(foreach ($user in @(Get-WmiObject -ComputerName $site.Server -Namespace $site.Namespace -Query "SELECT UniqueUserName FROM SMS_UserMachineRelationship WHERE ResourceID = $id AND IsActive = 1" | ForEach-Object UniqueUserName)) {
        if (-not $user -or ($last -and $user -eq $last)) { continue }
        if ($user -like '*\local_users') { 'Local accounts (user device affinity)' } else { "$user (user device affinity)" }
    })
    # A local account is told by the device's name, and this one is made up: so no "(local account)" here.
    $want = [ordered]@{
        'Last person' = $(if (-not $last) { 'Nobody' } elseif (Test-SignInLocal $Offline.Name $last) { "$last (local account)" } else { $last })
        'Last seen'   = ''
        'How'         = $(if ($last) { 'Keyboard (the site can''t see Remote Desktop)' } else { '' })
        'Others'      = (Join-Shown $others)
        'Since'       = ''
        'Source'      = $(if ($asOf) { 'Site as of ' + $asOf.ToLocalTime().ToString('g') } else { 'Site' })
    }
    $cell = @{}
    foreach ($entry in $Offline.Cells) { $cell[$entry.Column] = "$($entry.Text)" }
    $wrong = New-Object System.Collections.Generic.List[string]
    if (-not $Offline.Status -or $Offline.Status -eq 'Online') { $wrong.Add("Status '$($Offline.Status)', expected why it's offline") }
    foreach ($column in $want.Keys) { if ($cell[$column] -ne $want[$column]) { $wrong.Add("$column '$($cell[$column])', the site has '$($want[$column])'") } }
    if ($wrong.Count) { Add-Result FAIL $check ($wrong -join '; ') }
    else { Add-Result PASS $check ('{0:0.0} s: {1}; {2}' -f $Offline.Seconds, $Offline.Status, (@(foreach ($column in $want.Keys) { if ($want[$column]) { "${column}: $($want[$column])" } }) -join '; ')) }
}

# Why Isn't It Patched?, read again by this script from the client's own classes: enough to say the verdict when the
# device's state settles it (no client, updates off, not scanning, a restart, a scan Windows disagrees with, nothing
# missing). The verdicts that hang on a deployment's state (failed, windows, content, deadlines) are the Library's.
function Read-PatchState([string]$Name, [string]$Restart) {
    $state = [pscustomobject]@{ Expected = $null; Why = $null; LastScan = $null; Missing = 0; Error = $null }
    $session = $null
    try {
        $session = New-CimSession -ComputerName $Name -SessionOption (New-CimSessionOption -Protocol Dcom) -OperationTimeoutSec 60
        # The service first, as Layer8 reads it: a stopped CcmExec leaves the client's classes in place (DEV02, December 1).
        $service = @(Get-CimInstance -CimSession $session -ClassName Win32_Service -Filter "Name = 'CcmExec'")
        if (-not $service.Count) { $state.Expected = 'No client'; $state.Why = 'no CcmExec service'; return $state }
        if ($service[0].State -ne 'Running') { $state.Expected = 'No client'; $state.Why = "CcmExec $($service[0].State), start mode $($service[0].StartMode)"; return $state }
        try {
            $config = @(Get-CimInstance -CimSession $session -Namespace 'root\ccm\Policy\Machine\ActualConfig' -Query 'SELECT Enabled FROM CCM_SoftwareUpdatesClientConfig')
            $scans = @(Get-CimInstance -CimSession $session -Namespace 'root\ccm\ScanAgent' -Query 'SELECT LastCompletionTime FROM CCM_ScanUpdateSourceHistory' |
                Where-Object { $_.LastCompletionTime -is [datetime] -and $_.LastCompletionTime.Year -gt 2000 })
        }
        catch {
            if (Test-CimError $_ 'InvalidNamespace', 'InvalidClass') { $state.Expected = 'No client'; $state.Why = 'no client classes'; return $state }
            throw
        }
        if ($config.Count -and $config[0].Enabled -eq $false) { $state.Expected = 'Updates turned off'; $state.Why = 'Enabled false'; return $state }
        if ($scans) { $state.LastScan = ($scans | Sort-Object LastCompletionTime -Descending | Select-Object -First 1).LastCompletionTime }
        $days = 14
        $setting = Get-ItemProperty -LiteralPath 'HKCU:\SOFTWARE\Layer8' -Name NotScanningDays -ErrorAction SilentlyContinue
        if ($setting -and $setting.NotScanningDays -is [int]) { $days = $setting.NotScanningDays }
        $guidOf = { param($id) $found = [regex]::Matches([string]$id, '[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}'); if ($found.Count) { $found[$found.Count - 1].Value.ToLowerInvariant() } }
        $missing = @{}
        foreach ($update in Get-CimInstance -CimSession $session -Namespace 'root\ccm\SoftwareUpdates\UpdatesStore' -Query "SELECT Article, UniqueId FROM CCM_UpdateStatus WHERE Status = 'Missing'") {
            $missing[(& $guidOf $update.UniqueId)] = "KB$($update.Article)"
        }
        $finished = @{}
        foreach ($update in Get-CimInstance -CimSession $session -Namespace 'root\ccm\SoftwareUpdates\DeploymentAgent' -Query 'SELECT UpdateId, UpdateStatus FROM CCM_TargetedUpdateEx1') {
            if ([int]$update.UpdateStatus -eq 12) { $finished[(& $guidOf $update.UpdateId)] = $true }
        }
        foreach ($update in Get-CimInstance -CimSession $session -Namespace 'root\ccm\ClientSDK' -Query 'SELECT UpdateID, ArticleID FROM CCM_SoftwareUpdate WHERE ComplianceState = 0') {
            $id = & $guidOf $update.UpdateID
            if (-not $missing.ContainsKey($id)) { $missing[$id] = "KB$($update.ArticleID)" }
        }
        $state.Missing = @($missing.Values | Sort-Object -Unique).Count
        if (-not $state.LastScan) { $state.Expected = 'Not scanning'; $state.Why = 'no finished scan'; return $state }
        if (((Get-Date) - $state.LastScan).TotalDays -ge $days) { $state.Expected = 'Not scanning'; $state.Why = "last scan over $days days ago"; return $state }
        if ($Restart -and $Restart -ne 'No') { $state.Expected = 'Restart pending'; $state.Why = $Restart; return $state }
        if ($missing.Count -eq 0) { $state.Expected = 'Patched'; $state.Why = 'nothing missing'; return $state }
        $installed = @(Get-CimInstance -CimSession $session -Namespace 'root\cimv2' -Query 'SELECT HotFixID FROM Win32_QuickFixEngineering' | ForEach-Object { "$($_.HotFixID)".Trim() })
        $behind = @($missing.Keys | Where-Object { $finished.ContainsKey($_) -or $installed -contains $missing[$_] } | ForEach-Object { $missing[$_] } | Sort-Object -Unique)
        if ($behind) { $state.Expected = "Scan disagrees with Windows"; $state.Why = "$($behind -join ', ') missing per the scan, installed per Windows or the agent" }
        else { $state.Why = "$($missing.Count) missing, verdict hangs on deployment states (the Library's)" }
    }
    catch { $state.Error = $_.Exception.Message.Trim() }
    finally { if ($session) { Remove-CimSession -CimSession $session -ErrorAction SilentlyContinue } }
    $state
}

# Why Isn't It Patched?'s columns on one device against this script's read of it.
function Test-PatchColumns([string]$Check, $Call, $Read) {
    if ($Call.State -ne 'Completed') { Add-Result FAIL $Check "expected a verdict, got '$($Call.Text)'"; return }
    $cell = @{}
    foreach ($entry in $Call.Cells) { $cell[$entry.Column] = "$($entry.Text)" }
    $wrong = New-Object System.Collections.Generic.List[string]
    foreach ($column in 'Verdict', 'Why', 'Missing', 'Deadline (device time)', 'Last scan', 'Source') { if (-not $cell.ContainsKey($column)) { $wrong.Add("no $column column") } }
    if ($Read.Expected -and $cell['Verdict'] -cne $Read.Expected) { $wrong.Add("Verdict '$($cell['Verdict'])', the script expects '$($Read.Expected)' ($($Read.Why))") }
    if ($Read.LastScan -and $cell['Last scan'] -cne $Read.LastScan.ToString('g')) { $wrong.Add("Last scan '$($cell['Last scan'])', the script reads '$($Read.LastScan.ToString('g'))'") }
    if ($Read.Expected -eq 'Patched' -and $cell['Missing'] -cne 'None') { $wrong.Add("Missing '$($cell['Missing'])', the script finds none") }
    if ($cell['Source'] -notlike 'Device*') { $wrong.Add("Source '$($cell['Source'])', expected the device") }
    if ($wrong.Count) { Add-Result FAIL $Check ($wrong -join '; ') }
    elseif (-not $Read.Expected) { Add-Result INFO $Check "$($cell['Verdict']): $($cell['Why']) (this script: $($Read.Why))" }
    else { Add-Result PASS $Check "$($cell['Verdict']): $($cell['Why'])" }
}

# Check Pending Restart's columns on one device against the Devices section's read of it: every reason, ConfigMgr's
# restart type and deadline, the uptime and who's signed in.
function Test-RestartColumns([string]$Check, $Row, $Call) {
    $raw = $Row.Raw
    if ($Call.State -ne 'Completed') { Add-Result FAIL $Check "expected 'Online' and its columns, got '$($Call.Text)'"; return }
    $cell = @{}
    foreach ($entry in $Call.Cells) { $cell[$entry.Column] = $entry }
    $wrong = New-Object System.Collections.Generic.List[string]
    foreach ($column in 'Pending', 'Reasons', 'Type', 'Deadline (device time)', 'Waiting on', 'Up', 'Signed in', 'Next window', 'Source') { if (-not $cell.ContainsKey($column)) { $wrong.Add("no $column column") } }
    if ($wrong.Count -eq 0) {
        if ($Call.Text -cne 'Online') { $wrong.Add("Status '$($Call.Text)', not 'Online'") }
        if ($cell['Source'].Text -cne 'Device') { $wrong.Add("Source '$($cell['Source'].Text)', not Device") }
        $all = @($raw.RestartAll)
        # Pending file renames on their own are often an installer's leftovers (DEV01 had 9,155 on Dec 5), so they say so.
        $wantPending = $(if (-not $all.Count) { 'No' } elseif (@($all | Where-Object { $_ -notlike 'Pending file renames*' }).Count) { 'Yes' } else { 'File renames only' })
        if ($cell['Pending'].Text -cne $wantPending) { $wrong.Add("Pending '$($cell['Pending'].Text)', the script reads '$wantPending'") }
        $wantReasons = $(if ($all.Count) { $all -join '; ' } else { 'None' })
        if ($cell['Reasons'].Text -cne $wantReasons) { $wrong.Add("Reasons '$($cell['Reasons'].Text)', the script reads '$wantReasons'") }
        $configMgr = $raw.RestartConfigMgr
        $wantType = ''
        $wantDeadline = ''
        if ($configMgr) {
            $wantType = $(if ($configMgr.Hard) { 'Hard' } else { 'Soft' })
            if ($configMgr.Deadline) { $wantDeadline = $configMgr.Deadline.ToString('g') }
            if ($configMgr.Grace) { $wantDeadline = $(if ($wantDeadline) { "$wantDeadline (countdown running)" } else { 'Countdown running' }) }
        }
        if ($cell['Type'].Text -cne $wantType) { $wrong.Add("Type '$($cell['Type'].Text)', the script reads '$wantType'") }
        if ($cell['Deadline (device time)'].Text -cne $wantDeadline) { $wrong.Add("Deadline '$($cell['Deadline (device time)'].Text)', the script reads '$wantDeadline'") }
        # The boot time, as the dashboard reads it: 30 minutes allows for a clock set after boot (STATUS.md's step timing row).
        if ($raw.Uptime -is [TimeSpan] -and $cell['Up'].Key -is [double]) {
            $minutes = [Math]::Abs($cell['Up'].Key - $raw.Uptime.TotalSeconds) / 60
            if ($minutes -gt 30) { $wrong.Add(("Up '{0}', the script reads '{1}' ({2:0} minutes apart)" -f $cell['Up'].Text, $Row.Up, $minutes)) }
        }
        elseif ($raw.Uptime -is [TimeSpan]) { $wrong.Add("Up '$($cell['Up'].Text)', the script reads '$($Row.Up)'") }
        $want = @($raw.SignedIn | Sort-Object) -join ', '
        $got = @($cell['Signed in'].Text -split ', ' | Where-Object { $_ -and $_ -cne 'Nobody' } | Sort-Object) -join ', '
        if ($want -ne $got) { $wrong.Add("Signed in '$($cell['Signed in'].Text)', the script reads '$($Row.'Signed in')'") }
        $wantWaiting = @($raw.RestartWaiting | Sort-Object) -join ', '
        $gotWaiting = @($cell['Waiting on'].Text -split ', ' | Where-Object { $_ } | Sort-Object) -join ', '
        if ($wantWaiting -ne $gotWaiting) { $wrong.Add("Waiting on '$($cell['Waiting on'].Text)', the script reads '$wantWaiting'") }
        if ($all.Count -and -not $cell['Next window'].Text) { $wrong.Add('no Next window, and a restart is pending') }
        if (-not $all.Count -and ($cell['Next window'].Text -or $cell['Waiting on'].Text)) { $wrong.Add("Next window '$($cell['Next window'].Text)' or Waiting on '$($cell['Waiting on'].Text)' with nothing pending") }
    }
    if ($wrong.Count) { Add-Result FAIL $Check ($wrong -join '; ') } else { Add-Result PASS $Check $Call.Summary }
}

# Check Pending Restart's offline path: a name that isn't in DNS with a real client's ResourceID. The site's flags
# (ClientState, the console's own Pending Restart column) answer, labelled as the site's, and nothing the site can't know.
function Test-RestartOffline($Offline) {
    $check = "Check Pending Restart on an offline device ($($Offline.Name), with $($Offline.Lender)'s site record)"
    $inDns = $true
    try { [void][Net.Dns]::GetHostAddresses($Offline.Name) } catch { $inDns = $false }
    if ($inDns) { Add-Result SKIP $check "$($Offline.Name) is in DNS, so it isn't an offline device"; return }
    if ($Offline.Error) { Add-Result FAIL $check "it threw: $($Offline.Error)"; return }
    $site = Get-Site
    $record = @(Get-WmiObject -ComputerName $site.Server -Namespace $site.Namespace -Query "SELECT ClientState FROM SMS_CombinedDeviceResources WHERE ResourceID = $([int]$Offline.ResourceId)")
    $want = @{ Pending = 'Unknown'; Reasons = "The site doesn't know" }
    if ($record.Count -and $null -ne $record[0].ClientState) {
        $flags = [int]$record[0].ClientState
        $names = @(foreach ($flag in @(@(1, 'ConfigMgr'), @(2, 'File rename'), @(4, 'Windows Update'), @(8, 'Windows feature'))) { if ($flags -band $flag[0]) { $flag[1] } })
        if ($flags -eq 0) { $want = @{ Pending = 'No'; Reasons = 'None' } }
        elseif ($names) { $want = @{ Pending = 'Yes'; Reasons = $names -join '; ' } }
        else { $want = @{ Pending = 'Yes'; Reasons = 'Pending' } }
    }
    $cell = @{}
    foreach ($entry in $Offline.Cells) { $cell[$entry.Column] = "$($entry.Text)" }
    $wrong = New-Object System.Collections.Generic.List[string]
    if (-not $Offline.Status -or $Offline.Status -eq 'Online') { $wrong.Add("Status '$($Offline.Status)', expected why it's offline") }
    foreach ($column in 'Pending', 'Reasons') { if ($cell[$column] -cne $want[$column]) { $wrong.Add("$column '$($cell[$column])', the site has '$($want[$column])'") } }
    foreach ($column in 'Type', 'Deadline (device time)', 'Waiting on', 'Up', 'Signed in', 'Next window') { if ($cell[$column]) { $wrong.Add("$column '$($cell[$column])', which the site can't know") } }
    if ($cell['Source'] -notlike 'Site*') { $wrong.Add("Source '$($cell['Source'])', expected the site") }
    if ($wrong.Count) { Add-Result FAIL $check ($wrong -join '; ') }
    else { Add-Result PASS $check ('{0:0.0} s: {1}; Pending: {2}; Reasons: {3}; {4}' -f $Offline.Seconds, $Offline.Status, $cell['Pending'], $cell['Reasons'], $cell['Source']) }
}

# The offline path: a name that isn't in DNS with a real client's ResourceID. The site answers, labelled as the site's,
# and Why names one of the updates the site's last report calls required (or says nothing is).
function Test-PatchOffline($Offline) {
    $check = "Why Isn't It Patched? on an offline device ($($Offline.Name), with $($Offline.Lender)'s site record)"
    $inDns = $true
    try { [void][Net.Dns]::GetHostAddresses($Offline.Name) } catch { $inDns = $false }
    if ($inDns) { Add-Result SKIP $check "$($Offline.Name) is in DNS, so it isn't an offline device"; return }
    if ($Offline.Error) { Add-Result FAIL $check "it threw: $($Offline.Error)"; return }
    $site = Get-Site
    $required = @(Get-WmiObject -ComputerName $site.Server -Namespace $site.Namespace -Query "SELECT CI_ID, ArticleID FROM SMS_UpdateComplianceStatus WHERE MachineID = $([int]$Offline.ResourceId) AND Status = 2" |
        ForEach-Object { if ($_.ArticleID) { "KB$($_.ArticleID)" } else { "CI $($_.CI_ID)" } })
    $cell = @{}
    foreach ($entry in $Offline.Cells) { $cell[$entry.Column] = "$($entry.Text)" }
    $wrong = New-Object System.Collections.Generic.List[string]
    if (-not $Offline.Status -or $Offline.Status -eq 'Online') { $wrong.Add("Status '$($Offline.Status)', expected why it's offline") }
    if ($cell['Verdict'] -cne "Can't reach") { $wrong.Add("Verdict '$($cell['Verdict'])', expected Can't reach") }
    if ($cell['Why'] -notlike "The site's last word*") { $wrong.Add("Why '$($cell['Why'])', expected the site's last word") }
    if ($required -and -not @($required | Where-Object { $cell['Why'].Contains($_) }).Count) { $wrong.Add("Why names none of the site's required updates ($($required -join ', '))") }
    if (-not $required -and $cell['Why'] -notlike '*Patched*') { $wrong.Add("Why '$($cell['Why'])', the site has nothing required") }
    if ($cell['Last scan'] -cne 'Unknown (offline)') { $wrong.Add("Last scan '$($cell['Last scan'])', expected Unknown (offline)") }
    if ($cell['Source'] -notlike 'Site*') { $wrong.Add("Source '$($cell['Source'])', expected the site") }
    if ($wrong.Count) { Add-Result FAIL $check ($wrong -join '; ') }
    else { Add-Result PASS $check ('{0:0.0} s: {1}; {2}; Missing: {3}' -f $Offline.Seconds, $Offline.Status, $cell['Why'], $cell['Missing']) }
}

# Warranty's columns on one device against this script's own read of the site's hardware inventory: the same
# manufacturer, a serial the site holds (the enclosure's or the BIOS's), and words for the Warranty column that fit
# the manufacturer. The rules for serials and pages are checked on made-up devices in the Rules section.
function Test-WarrantyColumns([string]$Check, [string]$Device, $Call) {
    if ($Call.State -ne 'Completed') { Add-Result FAIL $Check "expected the site's answer, got '$($Call.Text)'"; return }
    $cell = @{}
    foreach ($entry in $Call.Cells) { $cell[$entry.Column] = "$($entry.Text)" }
    $site = Get-Site
    $quoted = $Device.Replace("'", "\'")
    $ids = @(Get-WmiObject -ComputerName $site.Server -Namespace $site.Namespace -Query "SELECT ResourceID FROM SMS_R_System WHERE Name = '$quoted'" | ForEach-Object ResourceID)
    if ($ids.Count -ne 1) { Add-Result INFO $Check "answered '$($Call.Summary)'; this script found $($ids.Count) site records named $Device"; return }
    $id = [int]$ids[0]
    $system = @(Get-WmiObject -ComputerName $site.Server -Namespace $site.Namespace -Query "SELECT Manufacturer FROM SMS_G_System_COMPUTER_SYSTEM WHERE ResourceID = $id")
    $serials = @(foreach ($class in 'SMS_G_System_SYSTEM_ENCLOSURE', 'SMS_G_System_PC_BIOS') {
            Get-WmiObject -ComputerName $site.Server -Namespace $site.Namespace -Query "SELECT SerialNumber FROM $class WHERE ResourceID = $id" -ErrorAction SilentlyContinue |
                ForEach-Object { "$($_.SerialNumber)".Trim() } | Where-Object { $_ }
        })
    $wrong = New-Object System.Collections.Generic.List[string]
    foreach ($column in 'Manufacturer', 'Model', 'Serial', 'Warranty') { if (-not $cell.ContainsKey($column)) { $wrong.Add("no $column column") } }
    $manufacturer = "$(@($system | ForEach-Object Manufacturer | Select-Object -First 1))".Trim()
    if (-not $system) {
        if ($cell['Warranty'] -cne 'No hardware inventory yet' -and -not $serials) { $wrong.Add("Warranty '$($cell['Warranty'])', but the site has no hardware inventory for it") }
    }
    elseif ($cell['Manufacturer'] -cne $manufacturer) { $wrong.Add("Manufacturer '$($cell['Manufacturer'])', the site says '$manufacturer'") }
    if ($cell['Serial'] -and $serials -cnotcontains $cell['Serial']) { $wrong.Add("Serial '$($cell['Serial'])' isn't one the site holds ($($serials -join ', '))") }
    if ($serials -and -not $cell['Serial']) { $wrong.Add("no Serial, the site holds $($serials -join ', ')") }
    $known = 'Dell|Lenovo|HP$|HP |Hewlett'
    if ($system -and $manufacturer -notmatch "^($known)" -and $cell['Warranty'] -notin 'No warranty page for this manufacturer', 'No usable serial in inventory') {
        $wrong.Add("Warranty '$($cell['Warranty'])' for $manufacturer, which has no vendor page")
    }
    if ($wrong.Count) { Add-Result FAIL $Check ($wrong -join '; ') }
    else { Add-Result PASS $Check $Call.Summary }
}

# A tool's answer against the text it should be. $Normalize takes out what changes from one read to the next.
function Test-Answer([string]$Check, [string]$Expected, $Call, [scriptblock]$Normalize) {
    $got = [string]$Call.Text
    $want = $Expected
    $have = $got
    if ($Normalize) { $want = & $Normalize $want; $have = & $Normalize $have }
    if ($want -ceq $have) { Add-Result PASS $Check $got } else { Add-Result FAIL $Check "expected '$Expected', got '$got'" }
}

# One tool on one device the Devices section read, against what that reading says the tool should answer.
function Test-ToolAnswer([string]$Tool, $Row, $Call, [string]$Check, $Reads) {
    $raw = $Row.Raw
    # Online Status, BitLocker Status, Defender Status and Client Info answer in columns since 1.4.0, like Quick Status:
    # the whole answer, the text they gave before, is the log line (Summary). A failure has none and keeps its text.
    if ($Tool -in 'OnlineStatus', 'BitLockerStatus', 'DefenderStatus', 'ClientInfo') {
        if ($Call.State -eq 'Completed' -and -not $Call.Cells) { Add-Result FAIL $Check "answered '$($Call.Text)' without columns"; return }
        if ($Call.Summary) { $Call = $Call | Select-Object *; $Call.Text = $Call.Summary }
    }
    # The progress window's words for a WMI namespace or class that isn't there (DeviceProgressDialog.DescribeFailure).
    $noClient = 'No ConfigMgr client found'
    # A client whose service isn't running (the Devices section's Client says 'Service stopped' and so on): the tools
    # that need the client say so in Why Isn't It Patched?'s words, not a raw WMI error (DeviceProgressDialog.DescribeFailure).
    $serviceDown = 'Its ConfigMgr client service (SMS Agent Host) '
    if ($Tool -in 'CheckPendingRestart', 'MissingUpdates' -and [string]$Row.Client -like 'Service *') {
        if (([string]$Call.Text).StartsWith($serviceDown)) { Add-Result PASS $Check $Call.Text } else { Add-Result FAIL $Check "the client's service is $(([string]$Row.Client).Substring(8)), expected '$serviceDown...', got '$($Call.Text)'" }
        return
    }
    switch ($Tool) {
        'OnlineStatus' {
            # Since 1.5 the log line is what it always said, then the What to fix line; an offline device says why.
            if (([string]$Row.Online).StartsWith('Offline')) {
                $address = [regex]::Match([string]$Row.Online, '\(([^)]+)\)$').Groups[1].Value
                $want = "Offline: no ping reply and no port answers ($address). It's off, asleep or off this network"
                if (([string]$Call.Text).StartsWith($want)) { Add-Result PASS $Check $Call.Text } else { Add-Result FAIL $Check "expected '$want...', got '$($Call.Text)'" }
                return
            }
            if ([string]$Row.Online -eq 'Not found in DNS') {
                if (([string]$Call.Text).StartsWith('Not found in DNS: ')) { Add-Result PASS $Check $Call.Text } else { Add-Result FAIL $Check "expected 'Not found in DNS: ...', got '$($Call.Text)'" }
                return
            }
            # Two pings don't take the same time.
            $first = ([string]$Call.Text) -replace '^(Online: [^)]*\)).*$', '$1'
            $wrong = New-Object System.Collections.Generic.List[string]
            if (($first -replace 'ping \d+ ms', 'ping # ms') -cne (([string]$Row.Online) -replace 'ping \d+ ms', 'ping # ms')) { $wrong.Add("said '$first', the script reads '$($Row.Online)'") }
            $read = Get-Reachability $Row.Device
            $cell = @{}
            foreach ($entry in $Call.Cells) { $cell[$entry.Column] = "$($entry.Text)" }
            if ($read) {
                foreach ($column in $read.Columns.Keys) {
                    $have = $cell[$column]
                    $fits = if ($column -eq 'What to fix') { $have -and $have.StartsWith($read.Columns[$column]) } else { $have -ceq $read.Columns[$column] }
                    if (-not $fits) { $wrong.Add("$column '$have', the script reads '$($read.Columns[$column])'") }
                }
                if (-not ([string]$Call.Text).EndsWith('. ' + $cell['What to fix'])) { $wrong.Add("the log line doesn't end with What to fix") }
            }
            else { $wrong.Add("the script couldn't look $($Row.Device) up in DNS") }
            if ($wrong.Count) { Add-Result FAIL $Check ($wrong -join '; ') } else { Add-Result PASS $Check $Call.Text }
            return
        }
        'QuickStatus' {
            if ($Call.State -ne 'Completed') { Add-Result FAIL $Check "expected 'Online' and its columns, got '$($Call.Text)'"; return }
            $cell = @{}
            foreach ($entry in $Call.Cells) { $cell[$entry.Column] = $entry }
            $wrong = New-Object System.Collections.Generic.List[string]
            if ($Call.Text -cne 'Online') { $wrong.Add("Status '$($Call.Text)', not 'Online'") }
            foreach ($column in 'Signed in', 'Up', 'C: free', 'C: size', 'IP address', 'Client') { if (-not $cell.ContainsKey($column)) { $wrong.Add("no $column column") } }
            if ($wrong.Count -eq 0) {
                # The same accounts. Quick Status says Nobody where the dashboard says No one.
                $want = @($raw.SignedIn | Sort-Object) -join ', '
                $got = @($cell['Signed in'].Text -split ', ' | Where-Object { $_ -and $_ -cne 'Nobody' } | Sort-Object) -join ', '
                if ($want -ne $got) { $wrong.Add("Signed in '$($cell['Signed in'].Text)', the script reads '$($Row.'Signed in')'") }
                # Quick Status reads the uptime counter first, the dashboard the boot time. On the second client the two are
                # about 10 minutes apart, because its clock was set after it booted (STATUS.md, the step timing row); 30
                # minutes allows for that and catches a wrong unit or a wrong device.
                if ($raw.Uptime -is [TimeSpan] -and $cell['Up'].Key -is [double]) {
                    $minutes = [Math]::Abs($cell['Up'].Key - $raw.Uptime.TotalSeconds) / 60
                    if ($minutes -gt 30) { $wrong.Add(("Up '{0}', the script reads '{1}' ({2:0} minutes apart)" -f $cell['Up'].Text, $Row.Up, $minutes)) }
                }
                else { $wrong.Add("Up '$($cell['Up'].Text)', the script reads '$($Row.Up)'") }
                # Free space moves while it's read, so within 1 GB; the drive's size doesn't move.
                if ($null -ne $raw.FreeBytes -and $cell['C: free'].Key -is [double]) {
                    if ([Math]::Abs($cell['C: free'].Key - $raw.FreeBytes) -ge 1GB) { $wrong.Add("C: free '$($cell['C: free'].Text)', the script reads '$(Format-Bytes $raw.FreeBytes '0.#')'") }
                }
                else { $wrong.Add("C: free '$($cell['C: free'].Text)', the script reads '$($Row.'C: free')'") }
                if ($null -eq $raw.SizeBytes -or $cell['C: size'].Text -cne (Format-Bytes $raw.SizeBytes '0')) { $wrong.Add("C: size '$($cell['C: size'].Text)', the script reads '$($Row.'C: free')'") }
                # The device's own addresses, the one DNS gives among them.
                $dnsAddress = [regex]::Match([string]$Row.Online, '\(([^)]+)\)$').Groups[1].Value
                if ($dnsAddress -and @($cell['IP address'].Text -split ', ') -notcontains $dnsAddress) { $wrong.Add("IP address '$($cell['IP address'].Text)' doesn't include $dnsAddress, its address in DNS") }
                if ($raw.ClientSdk -and $Row.Client -match '^\d' -and $cell['Client'].Text -cne $Row.Client) { $wrong.Add("Client '$($cell['Client'].Text)', the script reads '$($Row.Client)'") }
                if (-not $raw.ClientSdk -and $Row.Client -eq 'Not installed' -and $cell['Client'].Text -cne 'None') { $wrong.Add("Client '$($cell['Client'].Text)', expected None (the script: $($Row.Client))") }
            }
            if ($wrong.Count) { Add-Result FAIL $Check ($wrong -join '; ') } else { Add-Result PASS $Check $Call.Summary }
        }
        'ClientInfo' {
            # A stopped client service leaves the client's stored classes readable, so Client Info still answers
            # (DEV02, December 4): checked against the site like a running one, less the version this script couldn't read.
            if (-not $raw.ClientSdk -and [string]$Row.Client -notlike 'Service *') { Test-Answer $Check $noClient $Call; return }
            $parts = [regex]::Match([string]$Call.Text, '^site (\S+) via (\S+); client (\S+); (\S+)$')
            if (-not $parts.Success) { Add-Result FAIL $Check "expected 'site <code> via <management point>; client <version>; <GUID>', got '$($Call.Text)'"; return }
            $wrong = New-Object System.Collections.Generic.List[string]
            if ($parts.Groups[1].Value -ne $Reads.SiteCode) { $wrong.Add("site $($parts.Groups[1].Value), not $($Reads.SiteCode)") }
            if ($Reads.ManagementPoints.Count -and $Reads.ManagementPoints -notcontains $parts.Groups[2].Value) { $wrong.Add("$($parts.Groups[2].Value) isn't one of the site's management points ($($Reads.ManagementPoints -join ', '))") }
            if ($Row.Client -match '^\d' -and $parts.Groups[3].Value -cne $Row.Client) { $wrong.Add("client $($parts.Groups[3].Value), the script reads $($Row.Client)") }
            if ($parts.Groups[4].Value -ne $raw.SMSID) { $wrong.Add("GUID $($parts.Groups[4].Value), the site has $($raw.SMSID)") }
            if ($wrong.Count) { Add-Result FAIL $Check (($wrong -join '; ') + " (it said '$($Call.Text)')") } else { Add-Result PASS $Check $Call.Text }
        }
        'CheckPendingRestart' {
            if (-not $raw.ClientSdk) { Test-Answer $Check $noClient $Call; return }
            Test-RestartColumns $Check $Row $Call
        }
        'BitLockerStatus' {
            $state = $raw.BitLocker
            if ($null -eq $state) { Add-Result INFO $Check "answered '$($Call.Text)'; this script couldn't read BitLocker ($($Row.BitLocker))"; return }
            if ($state -eq 'NoNamespace') {
                # No BitLocker WMI namespace (a server without the BitLocker feature): the dashboard says Not available.
                Test-Answer $Check 'Not available (no BitLocker WMI namespace)' $Call
                return
            }
            if ($state -eq 'NoVolume') { Test-Answer $Check "C: isn't an encryptable volume" $Call; return }
            $protection = switch ([int]$state.Protection) { 1 { 'protected' } 0 { 'not protected' } default { 'protection unknown' } }
            $want = "C: $protection"
            if ($state.Conversion) { $want += ", $($state.Conversion)" }
            Test-Answer $Check $want $Call
        }
        'DefenderStatus' {
            $status = $raw.Defender
            if ($null -eq $status) { Add-Result INFO $Check "answered '$($Call.Text)'; this script couldn't read Defender ($($Row.Defender))"; return }
            if ($status -eq 'NoNamespace') { Test-Answer $Check 'No Microsoft Defender on this device' $Call; return }
            if ($status -eq 'NoStatus') { Test-Answer $Check 'Defender reports no status (another antivirus may be in charge)' $Call; return }
            $parts = @('AV OFF', 'real-time OFF')
            if ($status.AntivirusEnabled -eq $true) { $parts[0] = 'AV on' }
            if ($status.RealTimeProtectionEnabled -eq $true) { $parts[1] = 'real-time on' }
            $updated = ''
            if ($status.AntivirusSignatureLastUpdated -is [datetime] -and $status.AntivirusSignatureLastUpdated.Year -gt 2000) { $updated = ' (' + $status.AntivirusSignatureLastUpdated.ToString('g') + ')' }
            $parts += "signatures $($status.AntivirusSignatureAge) day(s) old$updated"
            if ($null -eq $status.QuickScanAge -or [int64]$status.QuickScanAge -ge [uint32]::MaxValue) { $parts += 'no quick scan yet' } else { $parts += "last quick scan $($status.QuickScanAge) day(s) ago" }
            Test-Answer $Check ($parts -join ', ') $Call
        }
        'MissingUpdates' {
            if (-not $raw.ClientSdk) { Test-Answer $Check $noClient $Call; return }
            $read = $Reads.Updates[$Row.Device]
            if (-not $read -or $read.Error) { Add-Result INFO $Check "answered '$($Call.Text)'; this script couldn't read the client's updates: $($read.Error)"; return }
            Test-Answer $Check $read.Text $Call
        }
        'RecentSignIns' {
            $read = $Reads.SignIns[$Row.Device]
            if (-not $read -or $read.Error) { Add-Result INFO $Check "answered '$($Call.Summary)'; this script couldn't read the device's sign-ins: $($read.Error)"; return }
            Test-SignInColumns $Check $Call $read
        }
        'WhyNotPatched' {
            $read = $Reads.Patch[$Row.Device]
            if (-not $read -or $read.Error) { Add-Result INFO $Check "answered '$($Call.Summary)'; this script couldn't read the client's updates: $($read.Error)"; return }
            Test-PatchColumns $Check $Call $read
        }
        default { Add-Result WARN $Check "this script doesn't know what $Tool should answer: '$($Call.Text)'" }
    }
}

function Test-Tools {
    if (-not $consoleBin) { Add-Result SKIP 'Tools' 'no ConfigMgr console on this computer (SMS_ADMIN_UI_PATH)'; return }
    foreach ($dll in 'Layer8.dll', 'Layer8.Device.dll') { if (-not (Test-Path -LiteralPath (Join-Path $buildDir $dll))) { Add-Result FAIL 'Tools' "$dll isn't in Build\Release: run tools\Build-Layer8Msi.ps1"; return } }
    if (-not $script:expected) { Add-Result SKIP 'Tools' 'the Devices section didn''t run, and it says what each tool should answer'; return }
    $tools = @($clientTools.Keys)
    Start-ToolJob
    $running = $script:toolJob
    if (-not $running) { Add-Result FAIL 'The tool run' 'the 32-bit job didn''t start'; return }

    # The reads the Devices section doesn't make: the site's management points, for Client Info, each client's
    # missing updates, for List Missing Updates, and each device's sign-ins, for Recent Sign-ins.
    $reads = [pscustomobject]@{ SiteCode = $script:expected.SiteCode; ManagementPoints = @(); Updates = @{}; SignIns = @{}; Patch = @{} }
    try {
        # The provider refuses NetworkOSPath in a select list ("Generic failure"); ServerRemoteName is the server's FQDN.
        $reads.ManagementPoints = @(Get-WmiObject -ComputerName $script:expected.Server -Namespace "root\sms\site_$($script:expected.SiteCode)" -Query "SELECT ServerRemoteName FROM SMS_SystemResourceList WHERE RoleName = 'SMS Management Point'" |
            ForEach-Object ServerRemoteName)
    }
    catch { Add-Result WARN 'Management points' "couldn't read them from the site, so Client Info's isn't checked: $($_.Exception.Message)" }
    foreach ($row in $script:expected.Rows | Where-Object { $_.State -eq 'Checked' -and $_.Raw.ClientSdk }) {
        try { $reads.Updates[$row.Device] = [pscustomobject]@{ Text = (Get-MissingUpdatesText $row.Device); Error = $null } }
        catch { $reads.Updates[$row.Device] = [pscustomobject]@{ Text = $null; Error = $_.Exception.Message.Trim() } }
    }
    if ($tools -contains 'WhyNotPatched') {
        foreach ($row in $script:expected.Rows | Where-Object State -eq 'Checked') { $reads.Patch[$row.Device] = Read-PatchState $row.Device $row.Restart }
    }
    # Each device's sign-ins, while the job runs: on a device whose event log service doesn't answer, this read waits
    # for it too, then reads the Security log over WMI, about as long as Layer8 takes (45 s on the site server).
    $signInDevices = @($script:expected.Rows | Where-Object State -eq 'Checked' | ForEach-Object Device)
    if ($tools -contains 'RecentSignIns') { foreach ($name in $signInDevices) { $reads.SignIns[$name] = Read-SignIns $name } }

    $waited = [Diagnostics.Stopwatch]::StartNew()
    $answer = @(Receive-Job -Job $running.Job -Wait -AutoRemoveJob) | Where-Object { $_.PSObject.Properties['Calls'] } | Select-Object -Last 1
    $script:toolJob = $null
    if (-not $answer) { Add-Result FAIL 'The tool run' 'the 32-bit job gave nothing back'; return }
    if ($answer.Error) { Add-Result FAIL 'The tool run stopped' $answer.Error; return }
    # Through the event log service a read takes a second, so those devices are read again now: the job read the
    # Sign-ins tab after the columns, and this read has to cover both. Each comparison then leaves out what came after.
    foreach ($name in $signInDevices) {
        if ($reads.SignIns[$name] -and $reads.SignIns[$name].Route -eq 'Device') { $reads.SignIns[$name] = Read-SignIns $name }
        $read = $reads.SignIns[$name]
        if ($read) {
            $detail = $(if ($read.Error) { "couldn't: $($read.Error)" } else { '{0}: {1} events, {2} profile loads before {3}' -f $read.Route, $read.Events.Count, @($read.Profiles).Count, (Format-SignInDate $read.Since) })
            Add-Result INFO "Sign-ins read by this script on $name" ('{0}, {1:0.0} s' -f $detail, $read.Seconds)
        }
    }
    $calls = @($answer.Calls)
    $script:toolCalls = $calls
    $devices = @($calls | Group-Object Device)
    Add-Result INFO 'Run' ("{0} tools on {1} records in 32-bit PowerShell, {2}: {3:0.0} s, {4:0.0} s of it starting PowerShell and loading Layer8 and the collection; started with the run, so this section waited {5:0.0} s for it" -f
        $tools.Count, $devices.Count, $answer.Reachable, $answer.Seconds, $answer.ReadySeconds, $waited.Elapsed.TotalSeconds)

    $byKey = @{}
    foreach ($call in $calls) { $byKey["$($call.Device)|$($call.Tool)"] = $call }

    # Placeholder records: every tool skips them by name, as the progress window does.
    $placeholders = @($script:expected.Rows | Where-Object State -eq 'Skipped')
    if ($placeholders) {
        $ran = @(foreach ($row in $placeholders) {
            foreach ($tool in $tools) {
                $call = $byKey["$($row.Device)|$tool"]
                if (-not $call) { "$($clientTools[$tool]) never saw $($row.Device)" }
                elseif ($call.State -ne 'Skipped') { "$($clientTools[$tool]) on $($row.Device): '$($call.Text)'" }
            }
        })
        if ($ran) { Add-Result FAIL 'Placeholder records skipped by name' (($ran | Select-Object -First 3) -join '; ') }
        else { Add-Result PASS 'Placeholder records skipped by name' "$($placeholders.Count) records, by all $($tools.Count) tools" }
    }

    foreach ($row in $script:expected.Rows | Where-Object State -ne 'Skipped') {
        foreach ($tool in $tools) {
            $check = "$($clientTools[$tool]) on $($row.Device)"
            $call = $byKey["$($row.Device)|$tool"]
            if (-not $call) { Add-Result FAIL $check 'the collection record the console gets has no such device'; continue }
            if ($call.State -eq 'Unfinished') { Add-Result FAIL $check "still running after $toolTimeoutSeconds s"; continue }
            if ($call.State -eq 'Skipped') { Add-Result FAIL $check 'skipped as not a computer name'; continue }
            # Warranty reads only the site, so an offline device answers like any other.
            if ($tool -eq 'Warranty') { Test-WarrantyColumns $check $row.Device $call; continue }
            if (($tool -eq 'RecentSignIns' -or $tool -eq 'WhyNotPatched' -or $tool -eq 'CheckPendingRestart') -and $row.State -eq 'Offline') {
                # An offline device gets the site's answer, labelled as the site's, not just "Offline" (Check Pending
                # Restart since 1.5.0: the site's restart flags from ClientState).
                $source = "$(@($call.Cells | Where-Object Column -eq 'Source' | ForEach-Object Text) -join '')"
                if ($call.State -in 'Completed', 'Offline' -and $call.Text -ne 'Online' -and $source -like 'Site*') { Add-Result PASS $check "$($call.Text); $source" }
                else { Add-Result FAIL $check "expected why it's offline and the site's answer, got '$($call.Text)', Source '$source'" }
                continue
            }
            if ($row.State -eq 'Offline') {
                if ($call.State -eq 'Offline') { Add-Result PASS $check $call.Text } else { Add-Result FAIL $check "expected it offline, got '$($call.Text)'" }
                continue
            }
            if ($row.State -eq 'Failed') { Add-Result INFO $check "answered '$($call.Text)'; this script couldn't connect: $($row.Status)"; continue }
            Test-ToolAnswer $tool $row $call $check $reads
        }
    }

    # Recent Sign-ins: System Information's tab where the job read it, and the offline path.
    foreach ($tab in $answer.SignInTabs) {
        $check = "System Information's Sign-ins tab on $($tab.Device)"
        $read = $reads.SignIns[$tab.Device]
        if (-not $read -or $read.Error) { Add-Result INFO $check "this script couldn't read the device's sign-ins: $($read.Error)"; continue }
        Test-SignInTab $check $tab $read
    }
    if ($answer.SignInOffline) { Test-SignInOffline $answer.SignInOffline }
    elseif ($tools -contains 'RecentSignIns') { Add-Result WARN 'Recent Sign-ins on an offline device' 'not run: the collection has no client to lend its site record' }
    if ($answer.PatchOffline) { Test-PatchOffline $answer.PatchOffline }
    if ($answer.RestartOffline) { Test-RestartOffline $answer.RestartOffline }
    elseif ($tools -contains 'WhyNotPatched') { Add-Result WARN 'Why Isn''t It Patched? on an offline device' 'not run: the collection has no client to lend its site record' }
    if ($answer.SignInOverlap) {
        $overlap = $answer.SignInOverlap
        $first = $overlap.BlockedResult -split '\|', 2
        $second = $overlap.OpenResult -split '\|', 2
        $check = "Recent Sign-ins on $($overlap.Open) while $($overlap.Blocked)'s event log port is blocked"
        $context = "started 3 s into $($overlap.Blocked)'s, which took $($first[0]) s$(if ($first[1]) { " ($($first[1]))" })"
        if ($second[1]) { Add-Result FAIL $check "it threw: $($second[1]); $context" }
        elseif ([double]$second[0] -lt 5) { Add-Result PASS $check "$($second[0]) s, $context" }
        else { Add-Result FAIL $check "$($second[0]) s, $context`: it waited behind $($overlap.Blocked)'s event log connection, as every device in a collection run would" }
    }
    elseif ($tools -contains 'RecentSignIns') { Add-Result INFO "Recent Sign-ins next to a blocked event log port" 'not run: the collection has no device on each route' }

    # The keys Check Pending Restart looks under for Windows' own restart flags: does its HasSubKey see what Windows has?
    foreach ($group in $answer.Registry | Group-Object Device) {
        $check = "Check Pending Restart's registry view on $($group.Name)"
        $failed = @($group.Group | Where-Object Error)
        if ($failed) { Add-Result WARN $check "couldn't read it: $($failed[0].Error)"; continue }
        $missing = @($group.Group | Where-Object { -not $_.WindowsFound } | ForEach-Object { Split-Path $_.Key -Leaf })
        $different = @(foreach ($view in $group.Group | Where-Object { @($_.Missed).Count }) {
            "{0}: {1} of the {2} subkeys Windows has, such as {3}" -f (Split-Path $view.Key -Leaf), @($view.Missed).Count, $view.SubKeys, @($view.Missed)[0]
        })
        if ($different) { Add-Result FAIL $check ("RestartReader.HasSubKey doesn't see {0}. It's reading another registry view than Windows' own (the 32-bit one, from the 32-bit console), so a restart that Windows servicing or Windows Update is waiting for doesn't show, there or on the dashboard" -f ($different -join '; ')) }
        else {
            $seen = (@($group.Group | Where-Object WindowsFound | ForEach-Object { '{0} ({1})' -f (Split-Path $_.Key -Leaf), $_.SubKeys }) -join ' and ')
            $detail = "HasSubKey sees every subkey Windows has under $seen"
            if ($missing) { $detail += "; Windows has no $($missing -join ' or ') key" }
            Add-Result PASS $check $detail
        }
    }

    # Registry values: does Layer8 read the value Windows has?
    foreach ($read in $answer.Values) {
        if ($read.Error -eq 'missing') { Add-Result FAIL $read.Check "$($read.Method) isn't there (renamed?)"; continue }
        $check = "$($read.Check) on $($read.Device)"
        if ($read.Error) { Add-Result WARN $check "couldn't read it: $($read.Error)"; continue }
        $layer8Text = 'no value'
        if ($null -ne $read.Layer8) { $layer8Text = "'$($read.Layer8)'" }
        $windowsText = 'none'
        if ($null -ne $read.Windows) { $windowsText = "'$($read.Windows)'" }
        if ("$($read.Layer8)" -ceq "$($read.Windows)" -and ($null -eq $read.Layer8) -eq ($null -eq $read.Windows)) { Add-Result PASS $check "$layer8Text, as Windows has it" }
        else { Add-Result FAIL $check "$($read.Method) reads $layer8Text where Windows has $windowsText. It's reading another registry view (the 32-bit one, from the 32-bit console), so $($read.Means)" }
    }

    # System Information's Startup, Events and Client Settings tabs (1.5).
    if ($answer.SysInfoTabs) { Test-SysInfoTabs $answer.SysInfoTabs }
    else { Add-Result WARN "System Information's Startup, Events and Client Settings tabs" 'not run: the run reached no device' }

    # Time per device, and any call the dashboard would call slow. Recent Sign-ins over WMI is always slow: it waits out
    # an event log service that doesn't answer, then reads the whole Security log (a known limit, STATUS.md).
    foreach ($call in $calls | Where-Object { $_.Seconds -ge $slowSeconds }) {
        $source = "$(@($call.Cells | Where-Object Column -eq 'Source' | ForEach-Object Text) -join '')"
        if ($call.Tool -eq 'RecentSignIns' -and $source -like 'Device (WMI)*') { Add-Result INFO "Slow: $($clientTools[$call.Tool]) on $($call.Device)" ("{0:0.0} s: its event log service doesn't answer from here, so it came over WMI (a known limit)" -f $call.Seconds); continue }
        Add-Result WARN "Slow: $($clientTools[$call.Tool]) on $($call.Device)" ("{0:0.0} s" -f $call.Seconds)
    }
    foreach ($group in $devices | Where-Object { @($_.Group | Where-Object State -ne 'Skipped').Count }) {
        $slowest = $group.Group | Sort-Object Seconds -Descending | Select-Object -First 1
        Add-Result INFO "Time on $($group.Name)" ("{0:0.0} s for the {1} tools; the longest {2}, {3:0.0} s" -f ($group.Group | Measure-Object Seconds -Sum).Sum, $group.Count, $clientTools[$slowest.Tool], $slowest.Seconds)
    }
}

# --- System Information tabs ---------------------------------------------------------------------------------------

# Startup, Events and Client Settings (1.5) as the tool job read them, each against this script's own read of the
# same device: Task Scheduler and Win32_StartupCommand, the event logs, and the client's policy and the site.

# ClientSettingsReader.Span: "1 hour", "90 minutes", "7 days".
function Format-SettingSpan([double]$Minutes) {
    $plural = { param($n, $noun) if ($n -eq 1) { "$n $noun" } else { '{0:N0} {1}s' -f $n, $noun } }
    if ($Minutes -lt 1) { return (& $plural ([int]($Minutes * 60)) 'second') }
    if ($Minutes -ge 1440 -and $Minutes % 1440 -eq 0) { return (& $plural ($Minutes / 1440) 'day') }
    if ($Minutes -ge 60 -and $Minutes % 60 -eq 0) { return (& $plural ($Minutes / 60) 'hour') }
    & $plural ([int][Math]::Floor($Minutes)) 'minute'
}

# The area each custom setting's AgentConfigurations class configures, as ClientSettingsReader has it.
$settingAreas = [ordered]@{
    'Client Policy' = 'SMS_PolicyAgentConfig'; 'Computer Agent' = 'SMS_ConfigMgrClientAgentConfig'; 'Computer Restart' = 'SMS_ClientRestartAgentConfig'
    'Software Updates' = 'SMS_SoftwareUpdatesAgentConfig'; 'Software Center' = 'SMS_SoftwareCenterConfig'; 'Hardware Inventory' = 'SMS_HardwareInventoryAgentConfig'
    'Software Inventory' = 'SMS_SoftwareInventoryAgentConfig'; 'Remote Tools' = 'SMS_RemoteToolsAgentConfig'; 'Power Management' = 'SMS_PowerAgentConfig'
    'Client Cache Settings' = 'SMS_WinPEPeerCacheConfig'; 'Endpoint Protection' = 'SMS_EndpointProtectionAgentConfig'
    'Background Intelligent Transfer' = 'SMS_BITS2Config'; 'Compliance Settings' = 'SMS_DCMAgentConfig'; 'Software Metering' = 'SMS_SoftwareMeteringAgentConfig'
}

# Which client setting should win each area on a device: the custom device settings deployed to its collections, the
# lowest priority number that configures the area, otherwise Default Client Settings. Read straight from the site.
function Get-ExpectedSettingSources([int]$ResourceId) {
    $siteRead = Get-Site
    $namespace = $siteRead.Namespace
    $cim = New-CimSession -ComputerName $siteRead.Server -SessionOption (New-CimSessionOption -Protocol Dcom) -OperationTimeoutSec 60
    try {
        $collections = @(Get-CimInstance -CimSession $cim -Namespace $namespace -Query "SELECT CollectionID FROM SMS_FullCollectionMembership WHERE ResourceID = $ResourceId" | ForEach-Object CollectionID)
        $ids = @(Get-CimInstance -CimSession $cim -Namespace $namespace -ClassName SMS_ClientSettingsAssignment | Where-Object { $collections -contains $_.CollectionID } | ForEach-Object ClientSettingsID | Sort-Object -Unique)
        $custom = @(foreach ($id in $ids) {
            $setting = Get-CimInstance -CimSession $cim -Namespace $namespace -Query "SELECT * FROM SMS_ClientSettings WHERE SettingsID = $([uint32]$id)" | Get-CimInstance
            if (-not $setting -or $setting.Type -ne 1 -or $setting.Enabled -eq $false) { continue }
            [pscustomobject]@{ Name = $setting.Name; Priority = [uint32]$setting.Priority; Classes = @($setting.AgentConfigurations | ForEach-Object { $_.CimClass.CimClassName }) }
        })
        $sources = @{}
        foreach ($area in $settingAreas.Keys) {
            $winner = $custom | Where-Object { $_.Classes -contains $settingAreas[$area] } | Sort-Object Priority | Select-Object -First 1
            $sources[$area] = if ($winner) { $winner.Name } else { 'Default Client Settings' }
        }
        [pscustomobject]@{ Sources = $sources; Custom = $custom.Count }
    }
    finally { Remove-CimSession $cim }
}

function Test-SysInfoTabs($Tabs) {
    foreach ($tab in $Tabs) {
        $check = "System Information's $($tab.Tab) tab on $($tab.Device)"
        if ($tab.Error) { Add-Result FAIL $check "it threw: $($tab.Error)"; continue }
        $rows = @($tab.Rows | ForEach-Object { , ($_ -split "`t") })
        try {
            $cim = New-CimSession -ComputerName $tab.Device -SessionOption (New-CimSessionOption -Protocol Dcom) -OperationTimeoutSec 60
            try {
                switch -Wildcard ($tab.Tab) {
                    'Startup*' {
                        Test-Equal "$check, its columns" 'Name|Kind|Folder or location|Runs|When|State|Run as|Last run|Last result|Next run' ($tab.Columns -join '|')
                        $all = @(Get-CimInstance -CimSession $cim -Namespace root/Microsoft/Windows/TaskScheduler -ClassName MSFT_ScheduledTask)
                        $windowsOwn = $tab.Tab -like '*shown'
                        $expected = @($all | Where-Object { $windowsOwn -or $_.TaskPath -notlike '\Microsoft\*' } | ForEach-Object { $_.TaskPath + $_.TaskName } | Sort-Object)
                        $tasks = @($rows | Where-Object { $_[1] -eq 'Scheduled task' })
                        $shown = @($tasks | ForEach-Object { $_[2] + $_[0] } | Sort-Object)
                        $missing = @($expected | Where-Object { $shown -notcontains $_ })
                        $extra = @($shown | Where-Object { $expected -notcontains $_ })
                        if ($missing.Count -le 2 -and $extra.Count -le 2 -and $shown.Count -gt 0 -and ($missing.Count + $extra.Count) -eq 0) { Add-Result PASS "$check, its scheduled tasks" "$($shown.Count) tasks, the same as Task Scheduler lists" }
                        elseif (($missing.Count + $extra.Count) -le 2 -and $shown.Count -gt 0) { Add-Result WARN "$check, its scheduled tasks" "$($shown.Count) shown; Task Scheduler has $($expected.Count) (missing: $($missing -join ', '); extra: $($extra -join ', ')): a task that came or went between the reads?" }
                        else { Add-Result FAIL "$check, its scheduled tasks" "$($shown.Count) shown where Task Scheduler has $($expected.Count). Missing: $(@($missing | Select-Object -First 5) -join ', '); extra: $(@($extra | Select-Object -First 5) -join ', ')" }
                        if (-not $windowsOwn) {
                            $hidden = $all.Count - $expected.Count
                            if ($hidden -gt 0) { Test-Equal "$check, the hidden count" "$hidden of Windows' own tasks hidden" (@($tab.Note -split '; ' | Where-Object { $_ -like "*of Windows' own tasks hidden" }) -join '') }
                            $restartTask = $all | Where-Object { $_.TaskPath -eq '\Layer8\' -and $_.TaskName -eq 'Restart' }
                            if ($restartTask) { Test-Equal "$check, Layer8's scheduled restart shows" 'True' ([string]($shown -contains '\Layer8\Restart')) }
                            else { Add-Result INFO "$check, Layer8's scheduled restart" 'none scheduled on the device, so nothing to find' }
                            $startupCommands = @(Get-CimInstance -CimSession $cim -ClassName Win32_StartupCommand)
                            Test-Equal "$check, its Run at sign-in rows" "$($startupCommands.Count)" "$(@($rows | Where-Object { $_[1] -eq 'Run at sign-in' }).Count)"
                            # Last run as Task Scheduler gives it: Never only for a task that hasn't run.
                            $wrong = @(foreach ($task in $all | Where-Object { $_.TaskPath -notlike '\Microsoft\*' }) {
                                $info = Get-ScheduledTaskInfo -CimSession $cim -TaskPath $task.TaskPath -TaskName $task.TaskName -ErrorAction SilentlyContinue
                                if (-not $info) { continue }
                                $row = $tasks | Where-Object { ($_[2] + $_[0]) -eq ($task.TaskPath + $task.TaskName) } | Select-Object -First 1
                                if (-not $row) { continue }
                                $ran = $info.LastRunTime -and $info.LastRunTime.Year -gt 2000
                                if ($ran -eq ($row[7] -eq 'Never' -or -not $row[7])) { "$($task.TaskName): Last run '$($row[7])' where Task Scheduler says $($info.LastRunTime)" }
                                elseif ($ran -and $info.LastTaskResult -eq 0 -and $row[8] -ne '0: success') { "$($task.TaskName): Last result '$($row[8])' where Task Scheduler says 0" }
                            })
                            if ($wrong) { Add-Result FAIL "$check, last run and result" ($wrong -join '; ') } else { Add-Result PASS "$check, last run and result" 'each task''s as Task Scheduler gives it' }
                        }
                    }
                    'Events*' {
                        Test-Equal "$check, its columns" 'Time|Level|Log|Source|Event ID|Message' ($tab.Columns -join '|')
                        $critical = $tab.Tab -like '*critical*'
                        if ($critical) {
                            $odd = @($rows | Where-Object { $_[1] -ne 'Critical' -and -not ((@('Microsoft-Windows-Kernel-Power|41', 'BugCheck|1001', 'Microsoft-Windows-WER-SystemErrorReporting|1001', 'EventLog|6008', 'disk|7', 'disk|11', 'disk|51', 'disk|153', 'Ntfs|55', 'Microsoft-Windows-Ntfs|55')) -contains "$($_[3])|$($_[4])") })
                            if ($odd) { Add-Result FAIL "$check, only crash events" "$($odd.Count) other row(s), such as $($odd[0][3]) $($odd[0][4])" } else { Add-Result PASS "$check, only crash events" "$($rows.Count) row(s) in 7 days, each Critical or a known crash event" }
                            continue
                        }
                        $since = $tab.Finished.AddHours(-24).AddMinutes(1)
                        $count = 0
                        if ($tab.Note -like '*over WMI*') {
                            Add-Result INFO "$check, the route" $tab.Note
                            # The same filter over WMI (errors and warnings; WMI has no Critical), each log cut at its newest 500 as the tab does.
                            $route = ' over WMI'
                            $from = [Management.ManagementDateTimeConverter]::ToDmtfDateTime($since)
                            foreach ($log in 'System', 'Application') {
                                $inLog = @(Get-CimInstance -CimSession $cim -Query "SELECT RecordNumber, TimeGenerated FROM Win32_NTLogEvent WHERE Logfile = '$log' AND (EventType = 1 OR EventType = 2) AND TimeGenerated >= '$from'" | Where-Object { $_.TimeGenerated -le $tab.Finished }).Count
                                $count += [Math]::Min($inLog, 500)
                            }
                        }
                        else {
                            # The same filter through the event log service, up to when the tab finished reading.
                            $route = ''
                            $xpath = '*[System[(Level=1 or Level=2 or Level=3) and TimeCreated[timediff(@SystemTime) <= 86400000]]]'
                            foreach ($log in 'System', 'Application') {
                                try { $count += @(Get-WinEvent -ComputerName $tab.Device -LogName $log -FilterXPath $xpath -ErrorAction Stop | Where-Object { $_.TimeCreated -le $tab.Finished -and $_.TimeCreated -ge $since }).Count }
                                catch { if ($_.FullyQualifiedErrorId -notlike 'NoMatchingEventsFound*') { throw } }
                            }
                        }
                        $shownCount = $rows.Count
                        if ($shownCount -eq [Math]::Min($count, 2000)) { Add-Result PASS "$check, its errors and warnings" "$shownCount in the last 24 hours, as the event logs have them$route" }
                        elseif ([Math]::Abs($shownCount - $count) -le 2) { Add-Result WARN "$check, its errors and warnings" "$shownCount shown, the logs have ${count}${route}: events at the edge of the 24 hours?" }
                        else { Add-Result FAIL "$check, its errors and warnings" "$shownCount shown, the logs have $count$route in the same 24 hours" }
                        if ($tab.Device -eq $tab.EventDevice) {
                            if (-not $tab.EventText) { Add-Result WARN "$check, the test event" "eventcreate couldn't write it on $($tab.Device)" }
                            else {
                                $found = @($rows | Where-Object { $_[2] -eq 'Application' -and $_[3] -eq 'Layer8Test' -and $_[4] -eq '999' -and $_[1] -eq 'Warning' -and $_[5] -like "*$($tab.EventText)*" })
                                if ($found) { Add-Result PASS "$check, the test event" "Layer8Test 999, a warning in Application, with its message" } else { Add-Result FAIL "$check, the test event" "the warning this run wrote (Layer8Test, ID 999) isn't on the tab" }
                            }
                        }
                    }
                    'Client Settings' {
                        Test-Equal "$check, its columns" 'Area|Setting|Value|From' ($tab.Columns -join '|')
                        # A site server has part of root\ccm from its management point, but no client (no SMS_Client).
                        $hasClient = $true
                        try { $null = Get-CimInstance -CimSession $cim -Namespace root/ccm -ClassName SMS_Client -ErrorAction Stop }
                        catch { if ($_.Exception.Message -match 'Invalid (class|namespace)') { $hasClient = $false } else { throw } }
                        if (-not $hasClient) {
                            Test-Equal "$check, a device without the client" "this device doesn't have the ConfigMgr client, 0 rows" "$($tab.Note), $(@($tab.Rows | Where-Object { $_ }).Count) rows"
                            break
                        }
                        $value = { param($area, $setting) @($rows | Where-Object { $_[0] -eq $area -and $_[1] -eq $setting } | ForEach-Object { $_[2] }) -join '' }
                        $policy = 'root/ccm/Policy/Machine/ActualConfig'
                        $triggers = (Get-CimInstance -CimSession $cim -Namespace $policy -Query "SELECT Triggers FROM CCM_Scheduler_ScheduledMessage WHERE ScheduledMessageID = '{00000000-0000-0000-0000-000000000021}'").Triggers -join ';'
                        if ($triggers -match 'SimpleInterval;Minutes=(\d+)') { Test-Equal "$check, Client Policy polling interval" ('Every ' + (Format-SettingSpan ([int]$Matches[1]))) (& $value 'Client Policy' 'Polling interval') }
                        else { Add-Result INFO "$check, Client Policy polling interval" "the client's schedule is '$triggers'" }
                        $reboot = Get-CimInstance -CimSession $cim -Namespace $policy -ClassName CCM_RebootSettings | Select-Object -First 1
                        if ($reboot) { Test-Equal "$check, restart countdown" (Format-SettingSpan ($reboot.RebootCountdown / 60)) (& $value 'Computer Restart' 'Restart countdown') }
                        $cache = Get-CimInstance -CimSession $cim -Namespace root/ccm/SoftMgmtAgent -ClassName CacheConfig | Select-Object -First 1
                        if ($cache) { Test-Equal "$check, cache size" ('{0:N0} MB' -f [double]$cache.Size) (& $value 'Client Cache Settings' 'Cache size') }
                        # With Configure client cache size off, the size is the client's own, not any client setting's.
                        $clientsOwn = 'The client (not set by client settings)'
                        $peer = Get-CimInstance -CimSession $cim -Namespace $policy -ClassName CCM_SuperPeerClientConfig | Select-Object -First 1
                        $cacheFrom = @($rows | Where-Object { $_[0] -eq 'Client Cache Settings' -and $_[1] -eq 'Cache size' } | ForEach-Object { $_[3] }) -join ''
                        if ($peer -and -not $peer.ConfigureCacheSize) { Test-Equal "$check, cache size's From with Configure client cache size off" $clientsOwn $cacheFrom }
                        $rows = @($rows | Where-Object { $_[3] -ne $clientsOwn })
                        $updates = Get-CimInstance -CimSession $cim -Namespace $policy -ClassName CCM_SoftwareUpdatesClientConfig | Select-Object -First 1
                        if ($updates) { Test-Equal "$check, software updates enabled" $(if ($updates.Enabled) { 'Yes' } else { 'No' }) (& $value 'Software Updates' 'Enabled') }
                        if ($tab.ResourceId -le 0) { Test-Equal "$check, From without a site record" '-' (@($rows | ForEach-Object { $_[3] } | Sort-Object -Unique) -join ',') }
                        else {
                            $expectedSources = Get-ExpectedSettingSources $tab.ResourceId
                            $wrong = @(@(foreach ($row in $rows) { if ($expectedSources.Sources[$row[0]] -ne $row[3]) { "$($row[0]) from '$($row[3])', the site says '$($expectedSources.Sources[$row[0]])'" } }) | Sort-Object -Unique)
                            if ($wrong) { Add-Result FAIL "$check, From" ($wrong -join '; ') }
                            else { Add-Result PASS "$check, From" ("each area from the setting that wins it ({0} custom device setting(s) deployed to its collections)" -f $expectedSources.Custom) }
                        }
                    }
                }
            }
            finally { Remove-CimSession $cim }
        }
        catch { Add-Result WARN $check "this script couldn't read the device to compare: $($_.Exception.Message)" }
        if ($tab.Seconds -ge $slowSeconds) { Add-Result INFO "Slow: $check" ('{0:0.0} s' -f $tab.Seconds) }
    }
}

# --- ADCleanup ------------------------------------------------------------------------------------------------------------

# Runs in a 32-bit PowerShell job, as the console runs: the AD Cleanup Report's own reads of AD and the site
# (ADCleanup.ReadComputers and ReadRecords) and its comparison, at each number of days given. Returns plain objects,
# with times in UTC to the second.
$cleanupChecks = {
    param([string]$BuildDir, [string]$ConsoleBin, [string]$Server, [int[]]$DaysList, [long]$NowTicks, [string]$ResolverSource)
    $ErrorActionPreference = 'Stop'
    $answer = [pscustomobject]@{ Server = $null; Domain = $null; DomainPath = $null; Computers = @(); Records = @(); Obsolete = 0; Entries = @(); ADSeconds = 0; SiteSeconds = 0
        SiteSystems = @(); RecycleBin = $null; DeletedDays = 0; Containers = @(); States = @(); StateSeconds = 0; Error = $null }
    function Get-Message($Exception) {
        while ($Exception.InnerException -and ($Exception -is [Management.Automation.MethodInvocationException] -or $Exception -is [Reflection.TargetInvocationException])) { $Exception = $Exception.InnerException }
        $Exception.Message
    }
    function Format-Utc($Time) { if ($null -eq $Time) { '' } else { ([datetime]$Time).ToString('yyyy-MM-dd HH:mm:ss') } }
    try {
        if ([IntPtr]::Size -ne 4) { throw 'this has to run in 32-bit PowerShell' }
        Add-Type -TypeDefinition $ResolverSource
        [Layer8RegressionResolver]::Register([string[]]@($BuildDir, $ConsoleBin))
        $flags = [Reflection.BindingFlags]'Static, Public, NonPublic'
        $device = [Reflection.Assembly]::LoadFrom((Join-Path $BuildDir 'Layer8.Device.dll'))
        $cleanup = $device.GetType('Layer8.Device.ADCleanup', $true)
        $token = [Threading.CancellationToken]::None
        $watch = [Diagnostics.Stopwatch]::StartNew()
        # The server goes in empty, and comes back as the domain controller that answered.
        [object[]]$arguments = @($null, $token, $null, $null)
        $computers = $cleanup.GetMethod('ReadComputers', $flags).Invoke($null, $arguments)
        $answer.ADSeconds = $watch.Elapsed.TotalSeconds
        $answer.Server = $arguments[0]
        $answer.Domain = $arguments[2]
        $answer.DomainPath = $arguments[3]

        # The console's own connection to the SMS Provider, as the Tools section makes it.
        [void][Reflection.Assembly]::LoadFrom((Join-Path $ConsoleBin 'Microsoft.ConfigurationManagement.ManagementProvider.dll'))
        [void][Reflection.Assembly]::LoadFrom((Join-Path $ConsoleBin 'AdminUI.WqlQueryEngine.dll'))
        $connection = New-Object Microsoft.ConfigurationManagement.ManagementProvider.WqlQueryEngine.WqlConnectionManager (New-Object Microsoft.ConfigurationManagement.ManagementProvider.SmsNamedValuesDictionary)
        try {
            if (-not $connection.Connect($Server)) { throw "couldn't connect to the SMS Provider on $Server" }
            $watch.Restart()
            # The connection itself: New-Object hands back PowerShell's wrapper, which reflection won't take.
            [object[]]$arguments = @($connection.PSObject.BaseObject, $token, 0)
            $records = $cleanup.GetMethod('ReadRecords', $flags).Invoke($null, $arguments)
            $siteSystems = $cleanup.GetMethod('ReadSiteSystems', $flags).Invoke($null, [object[]]@($connection.PSObject.BaseObject))
            $answer.SiteSeconds = $watch.Elapsed.TotalSeconds
            $answer.Obsolete = $arguments[2]
            $answer.SiteSystems = @($siteSystems | Sort-Object)
        }
        finally {
            if ($connection -is [IDisposable]) { $connection.Dispose() }
        }

        # The fixes' reads, all read-only: what AD keeps of a deleted object, the OUs a move can use, and each
        # computer object read again by its SID, as a fix reads it, with the guard's answer for it.
        $deleted = $cleanup.GetMethod('ReadDeletedObjects', $flags).Invoke($null, [object[]]@($answer.Server))
        $answer.RecycleBin = $deleted.RecycleBin
        $answer.DeletedDays = $deleted.Days
        $mayCreate = $cleanup.GetMethod('MayCreateComputers', $flags)
        $answer.Containers = @(foreach ($container in $cleanup.GetMethod('ReadContainers', $flags).Invoke($null, [object[]]@($answer.Server, $answer.DomainPath, $token))) {
            [pscustomobject]@{ DistinguishedName = $container.DistinguishedName; Path = $container.Path; MayCreate = [bool]$mayCreate.Invoke($null, [object[]]@($answer.Server, $container.DistinguishedName)) }
        })
        $readState = $cleanup.GetMethod('ReadState', $flags)
        $guard = $cleanup.GetMethod('Guard', $flags)
        $watch.Restart()
        $answer.States = @(foreach ($computer in $computers) {
            $state = $readState.Invoke($null, [object[]]@($answer.Server, $computer.Sid, $true))
            [pscustomobject]@{
                Sid           = $computer.Sid
                Name          = $computer.Name
                Found         = $null -ne $state.Computer
                Flags         = $(if ($state.Computer) { $state.Computer.Flags })
                Protected     = $state.Protected
                Children      = $state.Children
                BitLockerKeys = $state.BitLockerKeys
                MayWriteFlags = $state.MayWriteFlags
                Guard         = [string]$guard.Invoke($null, [object[]]@($computer, $answer.DomainPath, $siteSystems))
            }
        })
        $answer.StateSeconds = $watch.Elapsed.TotalSeconds

        $answer.Computers = @(foreach ($computer in $computers) {
            [pscustomobject]@{ Name = $computer.Name; Sid = $computer.Sid; Disabled = $computer.Disabled; LastLogon = Format-Utc $computer.LastLogon; PasswordSet = Format-Utc $computer.PasswordSet; Created = Format-Utc $computer.Created }
        })
        $answer.Records = @(foreach ($record in $records) {
            [pscustomobject]@{ ResourceId = $record.ResourceId; Name = $record.Name; Sid = $record.Sid; Domain = $record.Domain; Client = $record.Client; LastContact = Format-Utc $record.LastContact }
        })
        $compare = $cleanup.GetMethod('Compare', $flags)
        $now = [datetime]::new($NowTicks, [DateTimeKind]::Utc)
        $answer.Entries = @(foreach ($days in $DaysList) {
            foreach ($entry in $compare.Invoke($null, [object[]]@($computers, $records, $answer.Domain, $days, $now))) {
                [pscustomobject]@{
                    Days    = $days
                    Key     = '{0}|{1}' -f $(if ($entry.Record) { $entry.Record.ResourceId }), $(if ($entry.Computer) { $entry.Computer.Sid })
                    Name    = $entry.Name
                    Finding = [string]$entry.Finding
                    Note    = $entry.Note
                }
            }
        })
    }
    catch { $answer.Error = Get-Message $_.Exception }
    $answer
}

# The report's tile for a computer object, with or without a site record: this script's own copy of the rules in
# ADCleanup.Classify, the first that fits from the top.
function Get-CleanupFinding($Computer, $Record, [datetime]$Cutoff) {
    $seen = $null -ne $Computer.LastSeen -and $Computer.LastSeen -gt $Cutoff
    $client = $null -ne $Record -and $Record.Client
    $alive = $client -and $null -ne $Record.LastContact -and $Record.LastContact -gt $Cutoff
    if ($Computer.Disabled) { 'Disabled' }
    elseif (-not $seen -and -not $alive) { 'Stale' }
    elseif (-not $seen) { 'ADUnused' }
    elseif ($client -and -not $alive) { 'ClientSilent' }
    elseif (-not $client) { 'NoClient' }
    else { 'OK' }
}

function Test-ADCleanup {
    if (-not $consoleBin) { Add-Result SKIP 'ADCleanup' 'no ConfigMgr console on this computer (SMS_ADMIN_UI_PATH)'; return }
    if (-not (Test-Path -LiteralPath (Join-Path $buildDir 'Layer8.Device.dll'))) { Add-Result FAIL 'ADCleanup' "Layer8.Device.dll isn't in Build\Release: run tools\Build-Layer8Msi.ps1"; return }
    $site = Get-Site
    $settingDays = (Get-Layer8Settings).ADNotSeenDays
    # Layer8 Settings' number, and 1 day, which puts every computer the lab has on Stale or AD unused.
    $daysList = @(@($settingDays, 1) | Select-Object -Unique)
    $now = [datetime]::UtcNow
    $job = Start-Job -RunAs32 -ScriptBlock $cleanupChecks -ArgumentList $buildDir, $consoleBin, $site.Server, $daysList, $now.Ticks, $resolverSource

    # This script's own reading meanwhile, in 64-bit PowerShell: AD through its own search, the site through
    # Get-WmiObject. whenCreated comes back in UTC, unmarked (DEV02's said 19:11 where its pwdLastSet said 13:11 CST).
    $format = { param($Time) if ($null -eq $Time) { '' } else { $Time.ToString('yyyy-MM-dd HH:mm:ss') } }
    $domainPath = [string]([ADSI]'LDAP://RootDSE').defaultNamingContext
    $search = New-Object DirectoryServices.DirectorySearcher([ADSI]"LDAP://$domainPath", '(&(objectCategory=computer)(objectClass=computer))')
    $search.PageSize = 1000
    foreach ($name in 'name', 'sAMAccountName', 'distinguishedName', 'objectSid', 'userAccountControl', 'lastLogonTimestamp', 'pwdLastSet', 'whenCreated') { [void]$search.PropertiesToLoad.Add($name) }
    $fromFileTime = {
        param($Result, [string]$Name)
        if ($Result.Properties[$Name].Count) {
            $value = [long]$Result.Properties[$Name][0]
            if ($value -gt 0 -and $value -lt [datetime]::MaxValue.ToFileTimeUtc()) { return [datetime]::FromFileTimeUtc($value) }
        }
        $null
    }
    # Not $results: Add-Result adds to the script's $results, and would find this one first.
    $searchResults = $search.FindAll()
    $mine = @(foreach ($result in $searchResults) {
        $created = $null
        if ($result.Properties['whencreated'].Count) { $created = [datetime]::SpecifyKind($result.Properties['whencreated'][0], [DateTimeKind]::Utc) }
        $logon = & $fromFileTime $result 'lastlogontimestamp'
        $password = & $fromFileTime $result 'pwdlastset'
        [pscustomobject]@{
            Name        = [string]$result.Properties['name'][0]
            Account     = [string]$result.Properties['samaccountname'][0]
            Dn          = [string]$result.Properties['distinguishedname'][0]
            Sid         = (New-Object Security.Principal.SecurityIdentifier($result.Properties['objectsid'][0], 0)).Value
            Flags       = [int]$result.Properties['useraccountcontrol'][0]
            Disabled    = [bool]([int]$result.Properties['useraccountcontrol'][0] -band 2)
            LastLogon   = $logon
            PasswordSet = $password
            Created     = $created
            LastSeen    = @($logon, $password, $created | Where-Object { $_ } | Sort-Object -Descending)[0]
        }
    })
    $searchResults.Dispose()

    $all = @(Get-WmiObject -ComputerName $site.Server -Namespace $site.Namespace -Query 'SELECT ResourceID, Name, SID, Client, Obsolete, ResourceDomainORWorkgroup FROM SMS_R_System')
    $obsolete = @($all | Where-Object { $_.Obsolete -eq 1 }).Count
    $siteRecords = @($all | Where-Object { $_.Obsolete -ne 1 } | ForEach-Object {
        [pscustomobject]@{ ResourceId = [int]$_.ResourceID; Name = $_.Name; Sid = $(if ($_.SID) { $_.SID } else { $null }); Domain = $_.ResourceDomainORWorkgroup; Client = $_.Client -eq 1; LastContact = $null }
    })
    # When the site last heard from each client, from the same six times HealthCheck.ReadSiteContact takes the latest of.
    $clients = @{}
    foreach ($record in $siteRecords | Where-Object Client) { $clients[$record.ResourceId] = $record }
    $ids = @($clients.Keys)
    for ($start = 0; $start -lt $ids.Count; $start += 300) {
        $idList = $ids[$start..([Math]::Min($start + 299, $ids.Count - 1))] -join ','
        foreach ($row in Get-WmiObject -ComputerName $site.Server -Namespace $site.Namespace -Query "SELECT ResourceID, LastPolicyRequest, LastDDR, LastClientCheckTime, LastActiveTime, CNLastOnlineTime, CNLastOfflineTime FROM SMS_CombinedDeviceResources WHERE ResourceID IN ($idList)") {
            $times = @(foreach ($property in 'LastPolicyRequest', 'LastDDR', 'LastClientCheckTime', 'LastActiveTime', 'CNLastOnlineTime', 'CNLastOfflineTime') { ConvertFrom-SiteTime $row.$property }) | Where-Object { $_ }
            if ($times) { $clients[[int]$row.ResourceID].LastContact = @($times | Sort-Object -Descending)[0] }
        }
    }

    $answer = @(Receive-Job -Job $job -Wait -AutoRemoveJob) | Where-Object { $_.PSObject.Properties['Entries'] } | Select-Object -Last 1
    if (-not $answer) { Add-Result FAIL 'The AD Cleanup run' 'the 32-bit job gave nothing back'; return }
    if ($answer.Error) { Add-Result FAIL 'The AD Cleanup run stopped' $answer.Error; return }
    Add-Result INFO 'Run' ("Layer8's reads in 32-bit PowerShell: AD {0:0.0} s, the site {1:0.0} s; searched {2}" -f $answer.ADSeconds, $answer.SiteSeconds, $answer.DomainPath)
    if ($answer.Domain -eq $env:USERDOMAIN) { Add-Result PASS 'Domain' "$($answer.Domain), the domain this account signed in to" }
    else { Add-Result FAIL 'Domain' "Layer8 read $($answer.Domain); this account signed in to $env:USERDOMAIN" }
    if ($answer.DomainPath -eq $domainPath) { Add-Result PASS 'Where the search starts' $domainPath }
    else { Add-Result FAIL 'Where the search starts' "Layer8 searched $($answer.DomainPath); RootDSE says $domainPath" }

    $layer8Computers = @{}
    foreach ($computer in $answer.Computers) { $layer8Computers[$computer.Sid] = $computer }
    $differ = @(foreach ($computer in $mine) {
        $read = $layer8Computers[$computer.Sid]
        if (-not $read) { "$($computer.Name) isn't in Layer8's read"; continue }
        foreach ($property in 'LastLogon', 'PasswordSet', 'Created') {
            $theirs = & $format $computer.$property
            if ($read.$property -ne $theirs) { "$($computer.Name)'s $property is '$($read.$property)' where AD has '$theirs'" }
        }
        if ([bool]$read.Disabled -ne $computer.Disabled) { "$($computer.Name) disabled: $($read.Disabled) where AD has $($computer.Disabled)" }
    })
    if (@($answer.Computers).Count -ne $mine.Count) { $differ += "Layer8 read $(@($answer.Computers).Count) computer objects, AD has $($mine.Count)" }
    if ($differ) { Add-Result FAIL 'Computer objects, as AD has them' (($differ | Select-Object -First 3) -join '; ') }
    else { Add-Result PASS 'Computer objects, as AD has them' "$($mine.Count) in $($answer.Domain): each one's last logon, password change, creation and enabled state the same, to the second (UTC)" }

    $layer8Records = @{}
    foreach ($record in $answer.Records) { $layer8Records[[int]$record.ResourceId] = $record }
    $differ = @(foreach ($record in $siteRecords) {
        $read = $layer8Records[$record.ResourceId]
        if (-not $read) { "$($record.Name) ($($record.ResourceId)) isn't in Layer8's read"; continue }
        if ("$($read.Sid)" -ne "$($record.Sid)" -or "$($read.Domain)" -ne "$($record.Domain)" -or [bool]$read.Client -ne $record.Client) { "$($record.Name): SID, domain or client isn't what the site has" }
        $theirs = & $format $record.LastContact
        if ($read.LastContact -ne $theirs) { "$($record.Name) last heard from '$($read.LastContact)' where the site has '$theirs'" }
    })
    if (@($answer.Records).Count -ne $siteRecords.Count) { $differ += "Layer8 read $(@($answer.Records).Count) records, the site has $($siteRecords.Count)" }
    if ([int]$answer.Obsolete -ne $obsolete) { $differ += "Layer8 left out $($answer.Obsolete) obsolete records, the site has $obsolete" }
    if ($differ) { Add-Result FAIL 'Device records, as the site has them' (($differ | Select-Object -First 3) -join '; ') }
    else { Add-Result PASS 'Device records, as the site has them' "$($siteRecords.Count) ($obsolete obsolete left out): each one's SID, domain, client and when its client was last heard from the same, to the second (UTC)" }

    $bySid = @{}
    foreach ($computer in $mine) { $bySid[$computer.Sid] = $computer }
    foreach ($days in $daysList) {
        $cutoff = $now.AddDays(-$days)
        $expected = @{}
        $matched = @{}
        foreach ($record in $siteRecords) {
            if ($record.Domain -ne $answer.Domain) { $expected["$($record.ResourceId)|"] = 'NotChecked'; continue }
            $computer = $null
            if ($record.Sid) {
                $computer = $bySid[$record.Sid]
                if (-not $computer) { $expected["$($record.ResourceId)|"] = 'NotInAD'; continue }
            }
            else {
                $named = @($mine | Where-Object { $_.Account -eq "$($record.Name)$" })
                if (-not $named) { $named = @($mine | Where-Object { $_.Name -eq $record.Name }) }
                if ($named.Count -ne 1) { $expected["$($record.ResourceId)|"] = $(if ($named.Count) { 'NotChecked' } else { 'NotInAD' }); continue }
                $computer = $named[0]
            }
            $matched[$computer.Sid] = $true
            $expected["$($record.ResourceId)|$($computer.Sid)"] = Get-CleanupFinding $computer $record $cutoff
        }
        foreach ($computer in $mine | Where-Object { -not $matched[$_.Sid] }) { $expected["|$($computer.Sid)"] = Get-CleanupFinding $computer $null $cutoff }

        $actual = @{}
        foreach ($entry in @($answer.Entries | Where-Object Days -eq $days)) { $actual[$entry.Key] = $entry }
        foreach ($key in @(@($expected.Keys) + @($actual.Keys) | Select-Object -Unique | Sort-Object)) {
            $entry = $actual[$key]
            $check = "At $days day$(if ($days -ne 1) { 's' }): $(if ($entry) { $entry.Name } else { $key })"
            if (-not $entry) { Add-Result FAIL $check "Layer8 has no entry for it; this script has $($expected[$key])" }
            elseif (-not $expected.ContainsKey($key)) { Add-Result FAIL $check "Layer8 has $($entry.Finding) ($($entry.Note)), but this script matched it with another record or object" }
            elseif ($entry.Finding -ne $expected[$key]) { Add-Result FAIL $check "Layer8 has $($entry.Finding) ($($entry.Note)); this script has $($expected[$key])" }
            else { Add-Result PASS $check "$($entry.Finding)$(if ($entry.Note) { " ($($entry.Note))" })" }
        }
    }

    Test-ADFixReads $answer $mine $site $domainPath
}

# The fixes' reads (1.1.3.30), against this script's own, all read-only: the domain controller, the site's servers,
# what AD keeps of a deleted object, the OUs a move can use and whether this account may create computers there, and
# each computer object as a fix reads it again: protection, what's under it, the right to write userAccountControl,
# and whether the guard leaves it alone (DC01 as a domain controller, CM01 as a site system, DEV01 as this computer).
function Test-ADFixReads($Answer, $Mine, $Site, [string]$DomainPath) {
    $server = $Answer.Server
    $located = [string]([ADSI]'LDAP://RootDSE').dnsHostName
    if ($server -eq $located) { Add-Result PASS 'Fixes: the domain controller' "$server, the one that answers this script too: every read and change in a report window goes to it" }
    else { Add-Result INFO 'Fixes: the domain controller' "Layer8 got $server, this script ${located}: with several, either can answer first" }

    $mySystems = @(Get-WmiObject -ComputerName $Site.Server -Namespace $Site.Namespace -Class SMS_SystemResourceList |
        ForEach-Object { ([string]$_.ServerName).TrimStart('\').Split('.')[0] } | Where-Object { $_ } | Sort-Object -Unique)
    if ((@($Answer.SiteSystems) -join ', ') -eq ($mySystems -join ', ')) { Add-Result PASS 'Fixes: the site''s servers, never touched' ($mySystems -join ', ') }
    else { Add-Result FAIL 'Fixes: the site''s servers, never touched' "Layer8 read $(@($Answer.SiteSystems) -join ', '); the site has $($mySystems -join ', ')" }

    $config = [string]([ADSI]"LDAP://$server/RootDSE").configurationNamingContext
    $service = "CN=Directory Service,CN=Windows NT,CN=Services,$config"
    $recycleBin = ([ADSI]"LDAP://$server/CN=Recycle Bin Feature,CN=Optional Features,$service").Properties['msDS-EnabledFeatureBL'].Count -gt 0
    $directory = [ADSI]"LDAP://$server/$service"
    $tombstone = 60
    if ($directory.Properties['tombstoneLifetime'].Count) { $tombstone = [int]$directory.Properties['tombstoneLifetime'][0] }
    $kept = $tombstone
    if ($directory.Properties['msDS-deletedObjectLifetime'].Count) { $kept = [int]$directory.Properties['msDS-deletedObjectLifetime'][0] }
    $days = $(if ($recycleBin) { $kept } else { $tombstone })
    $said = "Recycle Bin $(if ($recycleBin) { 'on' } else { 'off' }), $days days"
    if ([bool]$Answer.RecycleBin -eq $recycleBin -and [int]$Answer.DeletedDays -eq $days) { Add-Result PASS 'Fixes: what AD keeps of a deleted object' "$said, as Delete's question says it" }
    else { Add-Result FAIL 'Fixes: what AD keeps of a deleted object' "Layer8 read Recycle Bin $($Answer.RecycleBin), $($Answer.DeletedDays) days; AD says $said" }

    # The OUs, and the computers container found by its well-known GUID; the Domain Controllers OU and what's under it left out.
    $wellKnown = { param([string]$Guid) [string]([ADSI]"LDAP://$server/<WKGUID=$Guid,$DomainPath>").distinguishedName }
    $computersContainer = & $wellKnown 'AA312825768811D1ADED00C04FD8D5CD'
    $controllers = & $wellKnown 'A361B2FFFFD211D1AA4B00C04FD7D83A'
    $ouSearch = New-Object DirectoryServices.DirectorySearcher([ADSI]"LDAP://$server/$DomainPath", '(objectClass=organizationalUnit)', [string[]]@('distinguishedName'))
    $ouSearch.PageSize = 1000
    $found = $ouSearch.FindAll()
    $myContainers = @(@($computersContainer) + @($found | ForEach-Object { [string]$_.Properties['distinguishedname'][0] }) |
        Where-Object { $_ -and $_ -ne $controllers -and $_ -notlike "*,$controllers" } | Sort-Object -Unique)
    $found.Dispose()
    $theirs = @($Answer.Containers | ForEach-Object { $_.DistinguishedName } | Sort-Object -Unique)
    if (($theirs -join '; ') -eq ($myContainers -join '; ')) { Add-Result PASS 'Fixes: the OUs Move to OU offers' "$($myContainers.Count): $(@($Answer.Containers | ForEach-Object { $_.Path }) -join ', '); not $controllers" }
    else { Add-Result FAIL 'Fixes: the OUs Move to OU offers' "Layer8 offers $($theirs -join '; '); AD has $($myContainers -join '; ')" }
    foreach ($container in $Answer.Containers) {
        $entry = [ADSI]"LDAP://$server/$($container.DistinguishedName)"
        $entry.RefreshCache([string[]]@('allowedChildClassesEffective'))
        $may = @($entry.Properties['allowedChildClassesEffective']) -contains 'computer'
        $label = "Fixes: may create computers in $($container.Path)"
        if ([bool]$container.MayCreate -eq $may) { Add-Result PASS $label "$may, as AD says for this account" }
        else { Add-Result FAIL $label "Layer8 says $($container.MayCreate); AD says $may" }
    }

    # Each computer object read again, as a fix does.
    $everyone = New-Object Security.Principal.SecurityIdentifier([Security.Principal.WellKnownSidType]::WorldSid, $null)
    $states = @{}
    foreach ($state in $Answer.States) { $states[$state.Sid] = $state }
    foreach ($computer in $Mine) {
        $theirs = $states[$computer.Sid]
        $label = "Fixes: second read of $($computer.Name)"
        if (-not $theirs) { Add-Result FAIL $label "Layer8 didn't read it again"; continue }
        $entry = [ADSI]"LDAP://$server/<SID=$($computer.Sid)>"
        $entry.RefreshCache([string[]]@('allowedAttributesEffective'))
        $mayWrite = @($entry.Properties['allowedAttributesEffective']) -contains 'userAccountControl'
        $protected = @($entry.ObjectSecurity.GetAccessRules($true, $false, [Security.Principal.SecurityIdentifier]) | Where-Object {
            $_.AccessControlType -eq 'Deny' -and $_.IdentityReference -eq $everyone -and ($_.ActiveDirectoryRights -band ([DirectoryServices.ActiveDirectoryRights]'Delete, DeleteTree'))
        }).Count -gt 0
        $childSearch = New-Object DirectoryServices.DirectorySearcher($entry, '(objectClass=*)', [string[]]@('objectClass'), [DirectoryServices.SearchScope]::OneLevel)
        $children = $childSearch.FindAll()
        $under = $children.Count
        $keys = @(foreach ($child in $children) { if (@($child.Properties['objectclass']) -contains 'msFVE-RecoveryInformation') { 1 } }).Count
        $children.Dispose()
        $guard = ''
        if (($computer.Flags -band 0x2000) -or ($computer.Flags -band 0x4000000) -or $computer.Dn -like "*,OU=Domain Controllers,$DomainPath") { $guard = 'DomainController' }
        elseif ($computer.Name -eq $env:COMPUTERNAME -or $computer.Account -eq "$env:COMPUTERNAME$") { $guard = 'ThisComputer' }
        elseif ($mySystems -contains $computer.Name -or $mySystems -contains ($computer.Account -replace '\$$', '')) { $guard = 'SiteSystem' }

        $differ = @()
        if (-not $theirs.Found) { $differ += 'Layer8 found nothing by its SID' }
        if ([bool]$theirs.Protected -ne $protected) { $differ += "protected: Layer8 $($theirs.Protected), AD $protected" }
        if ([int]$theirs.Children -ne $under) { $differ += "objects under it: Layer8 $($theirs.Children), AD $under" }
        if ([int]$theirs.BitLockerKeys -ne $keys) { $differ += "BitLocker recovery objects: Layer8 $($theirs.BitLockerKeys), AD $keys" }
        if ([bool]$theirs.MayWriteFlags -ne $mayWrite) { $differ += "may write userAccountControl: Layer8 $($theirs.MayWriteFlags), AD $mayWrite" }
        if ([int]$theirs.Flags -ne $computer.Flags) { $differ += ("userAccountControl: Layer8 0x{0:X}, AD 0x{1:X}" -f [int]$theirs.Flags, $computer.Flags) }
        if ($theirs.Guard -ne $guard) { $differ += "left alone as: Layer8 '$($theirs.Guard)', this script '$guard'" }
        if ($differ) { Add-Result FAIL $label ($differ -join '; ') }
        else {
            $what = @($(if ($guard) { "never touched ($guard)" } else { 'a fix may touch it' }),
                "$under under it$(if ($keys) { " ($keys BitLocker)" })",
                $(if ($protected) { 'protected' } else { 'not protected' }),
                $(if ($mayWrite) { 'may write userAccountControl' } else { 'may not write userAccountControl' }))
            Add-Result PASS $label ($what -join ', ')
        }
    }
    if (@($Answer.States).Count) { Add-Result INFO 'Fixes: time to read each one again' ("{0:0} ms each, {1} computer objects" -f (1000 * $Answer.StateSeconds / @($Answer.States).Count), @($Answer.States).Count) }
}

# --- Deployments ----------------------------------------------------------------------------------------------------------

# Deployment Status and Why Isn't It Installed? (1.5, feature/deployments-next). The SMS Provider classes and columns they
# read, checked on the site first (the Dec 7 lesson: a five-minute check catches a wrong name before the console does);
# then, in a 32-bit job as the console runs: Why Isn't It Installed?'s rules on made-up devices, Deployment Status's rows
# for every deployment of the kinds it reads against the console's own counts, and Why Isn't It Installed? on the lab's
# application deployments, from each device and from the site for an offline one. Last, that neither window's code calls
# anything that writes.

# Each class, the columns Layer8 can't do without, and the ones it uses when the site has them.
$deploymentClasses = [ordered]@{
    SMS_DeploymentSummary                   = @{ Need = 'FeatureType', 'AssignmentID', 'DeploymentID', 'SoftwareName', 'CollectionName', 'CollectionID', 'ModelName', 'DeploymentIntent', 'SummarizationTime', 'NumberTargeted', 'NumberSuccess', 'NumberInProgress', 'NumberErrors', 'NumberOther', 'NumberUnknown'; Use = 'DesiredConfigType' }
    SMS_AppDeploymentAssetDetails           = @{ Need = 'AssignmentID', 'MachineID', 'MachineName', 'UserName', 'AppStatusType', 'EnforcementState', 'DTName'; Use = 'LastStatusTime', 'StatusTime' }
    SMS_AppDeploymentErrorAssetDetails      = @{ Need = 'AssignmentID', 'MachineID', 'MachineName', 'UserName', 'ErrorCode'; Use = @() }
    SMS_CIDeploymentUnknownAssetDetails     = @{ Need = 'AssignmentID', 'MachineID', 'MachineName', 'UserName'; Use = @() }
    SMS_SUMDeploymentAssetDetails           = @{ Need = 'AssignmentID', 'ResourceID', 'DeviceName', 'StatusType', 'StatusErrorCode', 'StatusDescription', 'StatusTime'; Use = @() }
    SMS_DCMDeploymentCompliantAssetDetails  = @{ Need = 'AssignmentID', 'AssetID', 'AssetName'; Use = 'CIName', 'BLName' }
    SMS_DCMDeploymentNonCompliantAssetDetails = @{ Need = 'AssignmentID', 'AssetID', 'AssetName'; Use = 'CIName', 'BLName' }
    SMS_DCMDeploymentErrorAssetDetails      = @{ Need = 'AssignmentID', 'AssetID', 'AssetName', 'ErrorCode'; Use = 'CIName', 'BLName', 'ErrorDescription' }
    SMS_ClassicDeploymentAssetDetails       = @{ Need = 'DeploymentID', 'DeviceName', 'StatusType'; Use = 'DeviceID', 'ResourceID', 'LastStatusTime', 'StatusTime', 'LastExitCode', 'ExitCode', 'LastStatusErrorCode', 'LastStatusMessageIDName', 'StatusDescription', 'LastStatusMessageDesc' }
    SMS_Collection                          = @{ Need = 'CollectionID', 'CollectionType'; Use = @() }
    SMS_CombinedDeviceResources             = @{ Need = 'ResourceID', 'IsClient', 'ClientActiveStatus', 'ClientCheckPass', 'LastPolicyRequest'; Use = @() }
}

# Runs in a 32-bit PowerShell job, as the console runs. Returns its checks as objects, like the Library job.
$deploymentChecks = {
    param([string]$BuildDir, [string]$ConsoleBin, [string]$Server, [string]$OfflineName, [string]$ResolverSource)
    $ErrorActionPreference = 'Stop'
    $out = New-Object System.Collections.Generic.List[object]
    function Add-Check([string]$Result, [string]$Check, [string]$Detail = '') { $out.Add([pscustomobject]@{ Result = $Result; Check = $Check; Detail = $Detail }) }
    function Get-Message($Exception) {
        while ($Exception.InnerException -and ($Exception -is [Management.Automation.MethodInvocationException] -or $Exception -is [Reflection.TargetInvocationException])) { $Exception = $Exception.InnerException }
        $Exception.Message
    }
    function Test-Same([string]$Check, $Expected, $Actual) {
        if ("$Expected" -ceq "$Actual") { Add-Check PASS $Check $(if ($null -eq $Actual) { '(none)' } else { "$Actual" }) }
        else { Add-Check FAIL $Check "expected '$Expected', got '$Actual'" }
    }
    function Test-Like([string]$Check, [string]$Actual, [string]$Pattern) {
        if ($Actual -like $Pattern) { Add-Check PASS $Check $Actual } else { Add-Check FAIL $Check "expected like '$Pattern', got '$Actual'" }
    }
    try {
        if ([IntPtr]::Size -ne 4) { throw 'this has to run in 32-bit PowerShell' }
        Add-Type -TypeDefinition $ResolverSource
        [Layer8RegressionResolver]::Register([string[]]@($BuildDir, $ConsoleBin))
        $flags = [Reflection.BindingFlags]'Static, Public, NonPublic'
        $layer8 = [Reflection.Assembly]::LoadFrom((Join-Path $BuildDir 'Layer8.dll'))
        $device = [Reflection.Assembly]::LoadFrom((Join-Path $BuildDir 'Layer8.Device.dll'))
        function Get-Method($Type, [string]$Name) {
            $method = $Type.GetMethod($Name, $flags)
            if (-not $method) { throw "$($Type.FullName).$Name isn't there (renamed?)" }
            $method
        }
        # The reads' types are internal, so their fields are read by reflection, as the Library job reads PatchReader's.
        function F($Object, [string]$Name) { $Object = $Object.PSObject.BaseObject; , $Object.GetType().GetField($Name).GetValue($Object) }
        function New-Object8([string]$TypeName, [hashtable]$Fields) {
            $type = $device.GetType("Layer8.Device.$TypeName", $true)
            $object = [Activator]::CreateInstance($type, $true)
            foreach ($name in $Fields.Keys) { $value = $Fields[$name]; if ($null -ne $value) { $value = $value.PSObject.BaseObject }; $type.GetField($name).SetValue($object, $value) }
            $object
        }
        $diagnosis = $device.GetType('Layer8.Device.AppDiagnosis', $true)
        $judge = Get-Method $diagnosis 'Judge'
        $judgeSite = Get-Method $diagnosis 'JudgeSite'
        $offlineAnswer = Get-Method $diagnosis 'Offline'
        $columns = Get-Method $diagnosis 'Columns'
        $verdictType = $device.GetType('Layer8.Device.AppVerdict', $true)

        # Why Isn't It Installed?'s rules, on made-up devices: every verdict in the approved order, the rest under Why.
        $now = [datetime]'2026-12-10 12:00'
        $appFacts = $device.GetType('Layer8.Device.AppFacts', $true)
        function New-AppFacts([hashtable]$Spec) {
            $facts = [Activator]::CreateInstance($appFacts, $true)
            $appFacts.GetField('Now').SetValue($facts, $now)
            $appFacts.GetField('DeviceNow').SetValue($facts, [Nullable[datetime]]$now)
            foreach ($name in $Spec.Keys) {
                if ($name -eq 'Windows') {
                    $list = $appFacts.GetField('Windows').GetValue($facts)
                    foreach ($pair in $Spec.Windows) { [void]$list.Add((New-Object8 'ServiceWindow' @{ Start = [datetime]$pair[0]; End = [datetime]$pair[1] })) }
                    continue
                }
                $value = $Spec[$name]
                if ($name -eq 'ErrorCode') { $value = [uint32]$value }
                if ($name -eq 'Deadline') { $value = [Nullable[datetime]]$value }
                $appFacts.GetField($name).SetValue($facts, $value)
            }
            $facts
        }
        function Get-Answer($Facts) { $judge.Invoke($null, [object[]]@($Facts)) }
        $found = @{ Found = $true; InstallState = 'NotInstalled'; ApplicabilityState = 'Applicable' }
        function With([hashtable]$Extra) { $spec = $found.Clone(); foreach ($k in $Extra.Keys) { $spec[$k] = $Extra[$k] }; $spec }
        $cases = @(
            @('no client', @{ NoClient = $true }, 'NoClient', 'No client', '*No ConfigMgr client*'),
            @('CcmExec stopped', @{ ClientService = 'Stopped'; ClientServiceStart = 'Auto' }, 'NoClient', 'No client', '*is stopped, so it can''t install*Restart SMS Agent Host Service*'),
            @('provisioning mode', @{ Provisioning = $true }, 'NoClient', 'Provisioning mode', '*Turn Off Provisioning Mode*'),
            @('no policy yet', @{}, 'NoPolicy', 'No policy yet', '*Machine Policy Retrieval Cycle*'),
            @('requirements not met', (With @{ ApplicabilityState = 'NotApplicable' }), 'RequirementsNotMet', 'Requirements not met', '*not applicable*AppIntentEval.log*'),
            @('a dependency downloading', (With @{ EvaluationState = 23 }), 'Dependency', 'Waiting on a dependency', '*downloading dependencies*'),
            @('downloading content', (With @{ EvaluationState = 22; PercentComplete = 40 }), 'Content', 'Content', '*downloading content, 40%*'),
            @('a failed download', (With @{ EvaluationState = 24; ErrorCode = [Convert]::ToUInt32('87D00607', 16) }), 'Content', 'Content', '*download failed: 0x87D00607*'),
            @('a maintenance window', (With @{ EvaluationState = 8; Required = $true; Deadline = $now.AddHours(-1); Windows = @(, @($now.AddHours(3), $now.AddHours(5))) }), 'Waiting', 'Waiting for a maintenance window', ('*next window ' + $now.AddHours(3).ToString('g') + '*')),
            @('a deadline ahead', (With @{ EvaluationState = 0; Required = $true; Deadline = $now.AddDays(1) }), 'Waiting', 'Not due yet', ('*deadline is ' + $now.AddDays(1).ToString('g') + ' (device time)*')),
            @('a 1603', (With @{ EvaluationState = 4; ErrorCode = 1603 }), 'InstallFailed', 'Install failed', '*1603 (0x643)*AppEnforce.log*'),
            @('not detected after install', (With @{ EvaluationState = 4; ErrorCode = [Convert]::ToUInt32('87D00324', 16) }), 'InstallFailed', 'Install failed', '*detection method didn''t find*detection rule*'),
            @('an error the state doesn''t explain', (With @{ EvaluationState = 3; ErrorCode = 1603 }), 'InstallFailed', 'Install failed', '*1603*'),
            @('installing', (With @{ EvaluationState = 12 }), 'InProgress', 'In progress', '*installing*'),
            @('a restart after install', (@{ Found = $true; InstallState = 'Installed'; ApplicabilityState = 'Applicable'; EvaluationState = 13 }), 'InProgress', 'Restart pending', '*waiting for a restart*Restart Computer*'),
            @('a deadline passed, nothing started', (With @{ EvaluationState = 0; Required = $true; Deadline = $now.AddDays(-1) }), 'NotStarted', 'Overdue, not started', '*Application Deployment Evaluation Cycle*'),
            @('a deadline passed, outside every window', (With @{ EvaluationState = 0; Required = $true; Deadline = $now.AddDays(-1); Windows = @(, @($now.AddHours(2), $now.AddHours(4))) }), 'Waiting', 'Waiting for a maintenance window', '*outside a maintenance window*'),
            @('available, nobody clicked', (With @{ EvaluationState = 3 }), 'AvailableOnly', 'Available only', '*Install Application installs it now*'),
            @('installed', @{ Found = $true; InstallState = 'Installed'; EvaluationState = 1 }, 'Installed', 'Installed', 'Installed: nothing to fix')
        )
        foreach ($case in $cases) {
            try {
                $answer = Get-Answer (New-AppFacts $case[1])
                Test-Same "Why isn't it installed: $($case[0]) is $($case[3])" "$($case[2]) / $($case[3])" "$(F $answer Verdict) / $(F $answer VerdictName)"
                Test-Like "Why isn't it installed: $($case[0]), why" (F $answer 'Why') $case[4]
            }
            catch { Add-Check FAIL "Why isn't it installed: $($case[0])" "it threw: $(Get-Message $_.Exception)" }
        }
        # Order: a restart pending and requirements not met at once is Requirements not met, with the restart under Why.
        $both = Get-Answer (New-AppFacts (With @{ ApplicabilityState = 'NotApplicable'; EvaluationState = 9 }))
        Test-Same 'Why isn''t it installed: the higher verdict wins' 'RequirementsNotMet' "$(F $both 'Verdict')"
        Test-Like 'Why isn''t it installed: the other verdict is listed under Why' (F $both 'Why') '*; also: Restart pending'
        $odd = Get-Answer (New-AppFacts (With @{ EvaluationState = 40 }))
        Test-Same 'Why isn''t it installed: an undocumented state shows its number, not a guess' 'state 40' (F $odd 'ClientState')
        $installedColumns = $columns.Invoke($null, [object[]]@((Get-Answer (New-AppFacts @{ Found = $true; InstallState = 'Installed'; EvaluationState = 1 }))))
        Test-Same 'Why isn''t it installed: the columns' 'Verdict | Why | Install state | Client state | Deadline (device time) | Source' (($installedColumns.Cells | ForEach-Object Column) -join ' | ')

        # The site's answer: per row, the worst first, and for an offline device Can't reach with the site's word in Why.
        $siteFacts = $device.GetType('Layer8.Device.SiteAppFacts', $true)
        function New-SiteFacts([object[]]$Rows, [hashtable]$Record = @{ Found = $true; IsClient = $true; ActiveStatus = 1 }) {
            $facts = [Activator]::CreateInstance($siteFacts, $true)
            foreach ($name in $Record.Keys) {
                $value = $Record[$name]
                if ($name -in 'ActiveStatus', 'CheckPass') { $value = [Nullable[int]]$value }
                $siteFacts.GetField($name).SetValue($facts, $value)
            }
            $list = $siteFacts.GetField('Rows').GetValue($facts)
            foreach ($row in $Rows) { [void]$list.Add((New-Object8 'SiteAppRow' @{ Status = [int]$row[0]; Enforcement = [int]$row[1]; Error = [uint32]$row[2]; User = $row[3] })) }
            $facts
        }
        $siteCases = @(
            @('the site: failed with 1603', @(, @(5, 5000, 1603, $null)), 'InstallFailed', '*Deployment failed: 1603 (0x643)*Retry Failed Devices*'),
            @('the site: failed to locate content', @(, @(5, 5003, 0, $null)), 'Content', 'Failed to locate content'),
            @('the site: waiting for a window', @(, @(2, 2004, 0, $null)), 'Waiting', 'Waiting for maintenance window'),
            @('the site: requirements not met', @(, @(3, 3000, 0, $null)), 'RequirementsNotMet', '*Requirements not met*'),
            @('the site: two users, one failed', @(@(1, 1000, 0, 'LAB\one'), @(5, 5000, 1603, 'LAB\two')), 'InstallFailed', '*(LAB\two)*'),
            @('the site: an unknown enforcement code', @(, @(2, 2999, 0, $null)), 'InProgress', 'State 2999'),
            @('the site: no rows', @(), 'NoPolicy', '*no status from it*'),
            @('the site: installed', @(, @(1, 1000, 0, $null)), 'Installed', 'Installed')
        )
        foreach ($case in $siteCases) {
            try {
                $answer = $judgeSite.Invoke($null, [object[]]@((New-SiteFacts $case[1])))
                Test-Same "Why isn't it installed: $($case[0])" $case[2] "$(F $answer 'Verdict')"
                Test-Like "Why isn't it installed: $($case[0]), why" (F $answer 'Why') $case[3]
            }
            catch { Add-Check FAIL "Why isn't it installed: $($case[0])" "it threw: $(Get-Message $_.Exception)" }
        }
        $noClient = $judgeSite.Invoke($null, [object[]]@((New-SiteFacts @() @{ Found = $true; IsClient = $true; CheckPass = 2 })))
        Test-Same 'Why isn''t it installed: the site: a failed client check' 'Client check failed' (F $noClient 'VerdictName')
        $asOf = [datetime]'2026-12-09 08:30'
        $offlineFacts = New-SiteFacts @(, @(5, 5000, 1603, $null))
        $siteFacts.GetField('LastPolicyRequest').SetValue($offlineFacts, [Nullable[datetime]]$asOf)
        $offline = $offlineAnswer.Invoke($null, [object[]]@($judgeSite.Invoke($null, [object[]]@($offlineFacts))))
        Test-Same 'Why isn''t it installed: offline is Can''t reach' 'CantReach' "$(F $offline 'Verdict')"
        Test-Like 'Why isn''t it installed: offline, the site''s last word in Why' (F $offline 'Why') ("The site's last word (as of " + $asOf.ToString('g') + '): Install failed, *1603*')

        # The live reads, through the console's own connection to the SMS Provider.
        [void][Reflection.Assembly]::LoadFrom((Join-Path $ConsoleBin 'Microsoft.ConfigurationManagement.ManagementProvider.dll'))
        [void][Reflection.Assembly]::LoadFrom((Join-Path $ConsoleBin 'AdminUI.WqlQueryEngine.dll'))
        $connection = New-Object Microsoft.ConfigurationManagement.ManagementProvider.WqlQueryEngine.WqlConnectionManager (New-Object Microsoft.ConfigurationManagement.ManagementProvider.SmsNamedValuesDictionary)
        try {
            if (-not $connection.Connect($Server)) { throw "couldn't connect to the SMS Provider on $Server" }
            $statusType = $device.GetType('Layer8.Device.DeploymentStatus', $true)
            $infoType = $device.GetType('Layer8.Device.DeploymentInfo', $true)
            $from = Get-Method $infoType 'From'
            $read = Get-Method $statusType 'Read'
            $userCollection = $infoType.GetMethod('UserCollection', [Reflection.BindingFlags]'Instance, Public, NonPublic')
            $settings = $layer8.GetType('Layer8.Layer8Settings', $true)
            $quickMs = 0
            if ([bool]$settings.GetProperty('CheckReachable').GetValue($null)) { $quickMs = [int]$settings.GetProperty('ReachableSeconds').GetValue($null) * 1000 }
            $diagnosisRead = Get-Method $diagnosis 'Read'

            $summaries = $connection.QueryProcessor.ExecuteQuery('SELECT * FROM SMS_DeploymentSummary WHERE FeatureType IN (1, 2, 5, 6, 7)')
            $each = $summaries.GetEnumerator()
            $deployments = New-Object System.Collections.Generic.List[object]
            while ($each.MoveNext()) { $deployments.Add($from.Invoke($null, [object[]]@($each.Current))) }
            if ($deployments.Count -eq 0) { Add-Check WARN 'Deployment Status' 'the site has no application, update, baseline, package or task sequence deployments' }
            $kinds = @{ 1 = 'app'; 2 = 'package'; 5 = 'updates'; 6 = 'baseline'; 7 = 'task sequence' }
            $tested = 0
            $appRows = New-Object System.Collections.Generic.List[object]
            foreach ($info in $deployments | Sort-Object { [int](F $_ 'FeatureType') }, { F $_ 'Software' } | Select-Object -First 25) {
                # Sort-Object hands back PowerShell's wrapper; reflection wants the object itself.
                $info = $info.PSObject.BaseObject
                $label = "Deployment Status: $($kinds[[int](F $info 'FeatureType')]) '$(F $info 'Software')' to $(F $info 'Collection')"
                try {
                    $watch = [Diagnostics.Stopwatch]::StartNew()
                    $rows = @($read.Invoke($null, [object[]]@($connection.PSObject.BaseObject, $info, $null, [Threading.CancellationToken]::None)))
                    $tested++
                    $count = @{}
                    foreach ($name in 'Success', 'InProgress', 'Error', 'RequirementsNotMet', 'NonCompliant', 'Unknown') { $count[$name] = @($rows | Where-Object { "$(F $_ 'State')" -eq $name }).Count }
                    $user = $userCollection.Invoke($info, [object[]]@($connection.PSObject.BaseObject))
                    $mine = 'success {0}, in progress {1}, error {2}, other and unknown {3}' -f $count.Success, $count.InProgress, $count.Error, ($count.RequirementsNotMet + $count.NonCompliant + $count.Unknown)
                    # For an Available app the site counts the targeted devices but leaves Other and Unknown at 0 (List App 01:
                    # Targeted 2, everything else 0, Dec 10), so the rest of Targeted stands in for them.
                    $counted = [int](F $info 'Success') + [int](F $info 'InProgress') + [int](F $info 'Errors')
                    $rest = [Math]::Max([int](F $info 'Other') + [int](F $info 'Unknown'), [int](F $info 'Targeted') - $counted)
                    $theirs = 'success {0}, in progress {1}, error {2}, other and unknown {3}' -f (F $info 'Success'), (F $info 'InProgress'), (F $info 'Errors'), $rest
                    $detail = "$($rows.Count) rows in $([Math]::Round($watch.Elapsed.TotalSeconds, 1)) s; Layer8 $mine; the console $theirs"
                    # A device deployment's every row names its device (1.4.0.71's baseline rows put it under User).
                    $nameless = @($rows | Where-Object { -not (F $_ 'Device') }).Count
                    if (-not $user) {
                        if ($nameless) { Add-Check FAIL "$label names each device" "$nameless of $($rows.Count) rows have no device name" }
                        elseif ($rows.Count) { Add-Check PASS "$label names each device" "$($rows.Count) rows" }
                    }
                    if ($user) { Add-Check INFO $label "a user deployment, one row per user and device: $detail" }
                    elseif ($mine -eq $theirs) { Add-Check PASS "$label matches the console's counts" $detail }
                    else { Add-Check FAIL "$label matches the console's counts" $detail }
                    if ([int](F $info 'FeatureType') -eq 1 -and -not (F $info 'Uninstall') -and -not $user) { foreach ($row in $rows) { $appRows.Add([pscustomobject]@{ Info = $info; Row = $row }) } }
                }
                catch { Add-Check FAIL $label "it threw: $(Get-Message $_.Exception)" }
            }
            if ($deployments.Count -gt 25) { Add-Check INFO 'Deployment Status' "checked 25 of $($deployments.Count) deployments" }

            # The Deployments tabs of a software update group and of a software update list assignments, not summary rows:
            # the menu there finds the deployment's summary row by AssignmentID (DeploymentStatus.SummaryOf).
            $summaryOf = Get-Method $statusType 'SummaryOf'
            foreach ($class in 'SMS_UpdateGroupAssignment', 'SMS_UpdatesAssignment') {
                $assignments = $connection.QueryProcessor.ExecuteQuery("SELECT * FROM $class")
                $each = $assignments.GetEnumerator()
                $seen = 0
                while ($each.MoveNext() -and $seen -lt 5) {
                    $seen++
                    $assignment = $each.Current
                    $id = $assignment['AssignmentID'].IntegerValue
                    $check = "Deployment Status from a Deployments tab: $class $id ('$($assignment['AssignmentName'].StringValue)')"
                    try {
                        $summary = $summaryOf.Invoke($null, [object[]]@($assignment))
                        if ($null -eq $summary) { Add-Check WARN $check 'the site has no summary row for it (not summarized yet?): the menu says so' }
                        elseif ($summary['AssignmentID'].IntegerValue -eq $id -and $summary['FeatureType'].IntegerValue -eq 5) { Add-Check PASS $check "summary row '$($summary['SoftwareName'].StringValue)' to $($summary['CollectionName'].StringValue)" }
                        else { Add-Check FAIL $check "got AssignmentID $($summary['AssignmentID'].IntegerValue), FeatureType $($summary['FeatureType'].IntegerValue)" }
                    }
                    catch { Add-Check FAIL $check "it threw: $(Get-Message $_.Exception)" }
                }
                if ($seen -eq 0) { Add-Check SKIP "Deployment Status from a Deployments tab: $class" 'the site has none' }
            }
            # A summary row (Monitoring > Deployments, the baseline and task sequence tabs) is its own summary.
            if ($deployments.Count -gt 0) {
                $each = $connection.QueryProcessor.ExecuteQuery('SELECT * FROM SMS_DeploymentSummary WHERE FeatureType IN (6, 7)').GetEnumerator()
                if ($each.MoveNext()) {
                    $row = $each.Current
                    $back = $summaryOf.Invoke($null, [object[]]@($row))
                    if ($null -ne $back -and $back['DeploymentID'].StringValue -eq $row['DeploymentID'].StringValue) { Add-Check PASS 'Deployment Status from a Deployments tab: a summary row is used as it is' "$($row['SoftwareName'].StringValue)" }
                    else { Add-Check FAIL 'Deployment Status from a Deployments tab: a summary row is used as it is' 'it came back as another row or none' }
                }
            }

            # Why Isn't It Installed? on every device of the lab's application deployments, as the window runs it.
            $targetType = $device.GetType('Layer8.Device.AppTarget', $true)
            foreach ($pair in $appRows | Where-Object { (F $_.Row 'Id') -gt 0 -and (F $_.Row 'Device') }) {
                $info = $pair.Info; $row = $pair.Row
                $target = New-Object8 'AppTarget' @{ AssignmentId = [int](F $info 'AssignmentId'); AppId = (F $info 'ModelName'); Name = (F $info 'Software'); Required = [bool](F $info 'Required'); UserTargeted = $false }
                $state = "$(F $row 'State')"
                $check = "Why isn't it installed: '$(F $info 'Software')' on $(F $row 'Device') (site: $state$(if (F $row 'Error') { ', error ' + (F $row 'Error') }))"
                try {
                    $answer = $diagnosisRead.Invoke($null, [object[]]@((F $row 'Device'), $connection.PSObject.BaseObject, [int](F $row 'Id'), $target, [int]$quickMs))
                    $text = "$(F $answer 'VerdictName'): $(F $answer 'Why') [$(F $answer 'Source')]"
                    $verdict = "$(F $answer 'Verdict')"
                    if ($verdict -eq 'CantReach' -or $verdict -eq 'NoClient') { Add-Check INFO $check $text }
                    elseif ($state -eq 'Success' -and $verdict -ne 'Installed' -and $verdict -ne 'InProgress') { Add-Check WARN $check "the site says Success: $text" }
                    elseif ($state -eq 'Error' -and $verdict -notin 'InstallFailed', 'Content', 'Dependency', 'InProgress', 'Installed') { Add-Check WARN $check "the site says Error: $text" }
                    else { Add-Check PASS $check $text }
                }
                catch { Add-Check FAIL $check "it threw: $(Get-Message $_.Exception)" }
            }
            # The offline path: a name not in DNS lent a device's ResourceID, so the quick check fails and the site answers.
            $lender = $appRows | Where-Object { (F $_.Row 'Id') -gt 0 } | Sort-Object { [int](F $_.Row 'State') } | Select-Object -First 1
            if ($lender) {
                $info = $lender.Info
                $target = New-Object8 'AppTarget' @{ AssignmentId = [int](F $info 'AssignmentId'); AppId = (F $info 'ModelName'); Name = (F $info 'Software'); Required = [bool](F $info 'Required'); UserTargeted = $false }
                $check = "Why isn't it installed: offline ($OfflineName, with $(F $lender.Row 'Device')'s site record)"
                try {
                    # The quick check runs even when Layer8 Settings has it off, as Recent Sign-ins' offline check does here.
                    $answer = $diagnosisRead.Invoke($null, [object[]]@($OfflineName, $connection.PSObject.BaseObject, [int](F $lender.Row 'Id'), $target, [int]([Math]::Max($quickMs, 2000))))
                    $why = F $answer 'Why'
                    if ("$(F $answer 'Verdict')" -eq 'CantReach' -and $why -like "The site's last word*" -and (F $answer 'Source') -eq 'Site') { Add-Check PASS $check "$(F $answer 'Offline'). $why" }
                    else { Add-Check FAIL $check "expected Can't reach with the site's last word, got $(F $answer 'VerdictName'): $why [$(F $answer 'Source')]" }
                }
                catch { Add-Check FAIL $check "it threw: $(Get-Message $_.Exception)" }
            }
            else { Add-Check SKIP 'Why isn''t it installed: live' 'no device-targeted application deployment with device status on the site' }
        }
        finally {
            if ($connection -is [IDisposable]) { $connection.Dispose() }
        }
    }
    catch {
        Add-Check FAIL 'The deployment checks stopped' "script error: $(Get-Message $_.Exception)"
    }
    $out
}

function Test-Deployments {
    # The classes and columns, read from the site's own class definitions.
    $site = Get-Site
    foreach ($class in $deploymentClasses.Keys) {
        try {
            $definition = Get-CimClass -ComputerName $site.Server -Namespace $site.Namespace -ClassName $class -ErrorAction Stop
            $have = @($definition.CimClassProperties | ForEach-Object Name)
            $missing = @($deploymentClasses[$class].Need | Where-Object { $have -notcontains $_ })
            $using = @($deploymentClasses[$class].Use | Where-Object { $have -contains $_ })
            $detail = "$($have.Count) columns; also uses: $(if ($using) { $using -join ', ' } else { 'none of its optional ones' })"
            if ($missing) { Add-Result FAIL "Site class $class has the columns Layer8 reads" "missing: $($missing -join ', '). It has: $($have -join ', ')" }
            else { Add-Result PASS "Site class $class has the columns Layer8 reads" $detail }
            if ($class -eq 'SMS_ClassicDeploymentAssetDetails' -or ($class -eq 'SMS_AppDeploymentAssetDetails' -and -not $using)) { Add-Result INFO "Site class $class, every column" ($have -join ', ') }
        }
        catch { Add-Result FAIL "Site class $class has the columns Layer8 reads" $_.Exception.Message }
    }

    # Neither window's code calls anything that writes. Deployment Status's only way to change anything is Retry Failed
    # Devices (DeploymentRetry.Retry, which asks first).
    foreach ($file in 'Layer8.Device\DeploymentStatus.cs', 'Layer8.Device\AppDiagnosis.cs') {
        $path = Join-Path $repo $file
        if (-not (Test-Path -LiteralPath $path)) { Add-Result FAIL "$file only reads" 'the file isn''t there'; continue }
        $code = @(Get-Content -LiteralPath $path | Where-Object { $_ -notmatch '^\s*//' })
        $writes = @($code | Select-String -Pattern 'InvokeMethod|ExecuteMethod|\.Put\(|\.Delete\(|\bInstall\(|InstallById|Enforce\(|TriggerSchedule|RetryApplication|RetryUpdates|EvaluateBaseline|SetClientProvisioningMode' | ForEach-Object { $_.Line.Trim() })
        $retries = @($code | Select-String -SimpleMatch 'DeploymentRetry.Retry(').Count
        if ($writes) { Add-Result FAIL "$file only reads" ($writes -join ' | ') }
        elseif ($file -like '*DeploymentStatus.cs' -and $retries -ne 1) { Add-Result FAIL "$file only reads" "expected one call to DeploymentRetry.Retry (the Retry Failed button), found $retries" }
        else { Add-Result PASS "$file only reads" $(if ($retries) { 'its one change is Retry Failed Devices, which asks first' } else { 'no method that writes' }) }
    }

    if (-not $consoleBin) { Add-Result SKIP 'Deployments: rules and live reads' 'no ConfigMgr console on this computer (SMS_ADMIN_UI_PATH)'; return }
    foreach ($dll in 'Layer8.dll', 'Layer8.Device.dll') { if (-not (Test-Path -LiteralPath (Join-Path $buildDir $dll))) { Add-Result FAIL 'Deployments' "$dll isn't in Build\Release: run tools\Build-Layer8Msi.ps1"; return } }
    $job = Start-Job -RunAs32 -ScriptBlock $deploymentChecks -ArgumentList $buildDir, $consoleBin, $site.Server, $signInOfflineName, $resolverSource
    foreach ($check in @(Receive-Job -Job $job -Wait -AutoRemoveJob)) { Add-Result $check.Result $check.Check $check.Detail }
}

# --- DashboardNext ----------------------------------------------------------------------------------------------------

# Free up space and the Disk health and Battery worn tiles (1.5, thread D). In 32-bit PowerShell, as the console runs
# them: the never-list on made-up profiles, the sign-out time, the disk and battery rules on made-up values, and each
# online device's plan as Layer8 reads it (ProfileCleanup.Plan, read only: Free up space's own first step). Nothing
# here deletes anything.
$dashboardNextChecks = {
    param([string]$BuildDir, [string]$ConsoleBin, [string]$ResolverSource, [string[]]$Hosts, [int]$Days)
    $ErrorActionPreference = 'Stop'
    $out = New-Object System.Collections.Generic.List[object]
    function Add-Check([string]$Result, [string]$Check, [string]$Detail = '') { $out.Add([pscustomobject]@{ Kind = 'Check'; Result = $Result; Check = $Check; Detail = $Detail }) }
    function Get-Message($Exception) {
        while ($Exception.InnerException -and ($Exception -is [Management.Automation.MethodInvocationException] -or $Exception -is [Reflection.TargetInvocationException])) { $Exception = $Exception.InnerException }
        $Exception.Message
    }
    function Test-Same([string]$Check, $Expected, $Actual) {
        if ("$Expected" -ceq "$Actual") { Add-Check PASS $Check $(if ("$Actual" -eq '') { '(none)' } else { "$Actual" }) }
        else { Add-Check FAIL $Check "expected '$Expected', got '$Actual'" }
    }

    try {
        if ([IntPtr]::Size -ne 4) { throw 'this has to run in 32-bit PowerShell' }
        Add-Type -TypeDefinition $ResolverSource
        [Layer8RegressionResolver]::Register([string[]]@($BuildDir, $ConsoleBin))
        $flags = [Reflection.BindingFlags]'Static, Public, NonPublic'
        $device = [Reflection.Assembly]::LoadFrom((Join-Path $BuildDir 'Layer8.Device.dll'))
        function Get-Method($Type, [string]$Name) {
            $method = $Type.GetMethod($Name, $flags)
            if (-not $method) { throw "$($Type.FullName).$Name isn't there (renamed?)" }
            $method
        }

        # The never-list (ProfileCleanup.WhyKept), first reason wins. Empty means Free up space may delete it.
        $cleanup = $device.GetType('Layer8.Device.ProfileCleanup', $true)
        $profileType = $device.GetType('Layer8.Device.DeviceProfile', $true)
        $whyKept = Get-Method $cleanup 'WhyKept'
        $now = [datetime]::SpecifyKind([datetime]'2026-12-10 12:00:00', 'Utc')
        $domain = 'S-1-5-21-1004336348-1177238915-682003330'
        function New-Profile([string]$Sid, [bool]$Loaded = $false, [bool]$Special = $false, $DaysAgo = 200) {
            $p = [Activator]::CreateInstance($profileType)
            $p.Sid = $Sid; $p.User = 'LAB\someone'; $p.Folder = 'C:\Users\someone'; $p.Loaded = $Loaded; $p.Special = $Special
            if ($null -ne $DaysAgo) { $p.LastSignOut = $now.AddDays(-$DaysAgo); $p.SignOutFrom = 'sign-out' }
            $p
        }
        # ::new(), not New-Object: New-Object wraps the set in a PSObject, which MethodInfo.Invoke can't pass on.
        $nobody = [System.Collections.Generic.HashSet[string]]::new()
        $signedIn = [System.Collections.Generic.HashSet[string]]::new()
        [void]$signedIn.Add("$domain-1107")
        foreach ($case in @(
                @('a domain user gone 200 days', (New-Profile "$domain-1105"), $nobody, $false, ''),
                @('an Entra ID user gone 200 days', (New-Profile 'S-1-12-1-1234567-2345678-3456789-4567890'), $nobody, $false, ''),
                @('gone exactly 90 days', (New-Profile "$domain-1105" -DaysAgo 90), $nobody, $false, ''),
                @('used 10 days ago', (New-Profile "$domain-1105" -DaysAgo 10), $nobody, $false, 'used 10 days ago'),
                @('used today', (New-Profile "$domain-1105" -DaysAgo 0.2), $nobody, $false, 'used today'),
                @('loaded', (New-Profile "$domain-1105" -Loaded $true), $nobody, $false, 'loaded (signed in, or a service is using it)'),
                @('signed in now, though not loaded', (New-Profile "$domain-1107"), $signedIn, $false, 'signed in now'),
                @('special', (New-Profile "$domain-1105" -Special $true), $nobody, $false, "Windows' own profile"),
                @('SYSTEM without the special flag', (New-Profile 'S-1-5-18'), $nobody, $false, "Windows' own profile"),
                @('a service account', (New-Profile 'S-1-5-80-3139157870-2983391045-3678747466-658725712-1809340420'), $nobody, $false, "Windows' own profile"),
                @('the built-in Administrator', (New-Profile "$domain-500"), $nobody, $false, 'the built-in Administrator'),
                @('no sign-out time', (New-Profile "$domain-1105" -DaysAgo $null), $nobody, $false, 'last sign-out unknown'),
                @('on a server', (New-Profile "$domain-1105"), $nobody, $true, 'a server'),
                @('where it couldn''t tell if it''s a server', (New-Profile "$domain-1105"), $nobody, $null, 'couldn''t tell if it''s a server'),
                @('a SID that isn''t one', (New-Profile "S-1-5-21-1'; x"), $nobody, $false, "Windows' own profile"))) {
            Test-Same "Free up space: $($case[0])" $case[4] ([string]$whyKept.Invoke($null, [object[]]@($case[1].PSObject.BaseObject, 90, $now, $case[2].PSObject.BaseObject, $case[3])))
        }

        # The sign-out time: LocalProfileUnloadTimeHigh and Low make one FILETIME, in UTC.
        $fromFileTime = Get-Method $cleanup 'FromFileTime'
        $fileTime = $now.ToFileTimeUtc()
        Test-Same 'Free up space: the sign-out time from its two DWORDs' $now.ToString('u') ($fromFileTime.Invoke($null, [object[]]@([uint32]($fileTime -shr 32), [uint32]($fileTime -band 0xFFFFFFFFL)))).ToString('u')
        Test-Same 'Free up space: a sign-out time of 0 is none' '' ([string]$fromFileTime.Invoke($null, [object[]]@([uint32]0, [uint32]0)))

        # Disk health's rules on made-up disks.
        $disk = $device.GetType('Layer8.Device.DiskHealth', $true)
        $problem = Get-Method $disk 'Problem'
        foreach ($case in @(
                @('Healthy and OK', 0, @(2), ''), @('Warning', 1, @(2), 'warning'), @('Unhealthy, degraded, predictive failure', 2, @(3, 5), 'unhealthy, degraded, predictive failure'),
                @('no health, predictive failure', $null, @(5), 'predictive failure'), @('Unknown is no problem', 5, @(2), ''), @('Storage''s own code (0xD00D) adds nothing', 0, @(53261), ''))) {
            Test-Same "Disk health: $($case[0])" $case[3] ([string]$problem.Invoke($null, [object[]]@($case[1], [int[]]$case[2])))
        }
        $smartName = Get-Method $disk 'SmartName'
        Test-Same 'Disk health: a SMART instance name as a model' 'Samsung SSD 860' ([string]$smartName.Invoke($null, [object[]]@('SCSI\Disk&Ven_Samsung&Prod_SSD_860\4&2c1a&0&000000_0')))
        Test-Same 'Disk health: no SMART instance name' 'A disk' ([string]$smartName.Invoke($null, [object[]]@('')))

        # Battery worn's rule, and the column, on made-up batteries.
        $batteryType = $device.GetType('Layer8.Device.BatteryHealth', $true)
        $isWorn = Get-Method $batteryType 'IsWorn'
        Test-Same 'Battery worn: 58% of design is worn at 60' 'True' ([string]$isWorn.Invoke($null, [object[]]@([double]50000, [double]29000, 60)))
        Test-Same 'Battery worn: exactly 60% isn''t' 'False' ([string]$isWorn.Invoke($null, [object[]]@([double]50000, [double]30000, 60)))
        Test-Same 'Battery worn: no design figure isn''t counted' 'False' ([string]$isWorn.Invoke($null, [object[]]@([double]0, [double]30000, 60)))
        $batteryCell = Get-Method $device.GetType('Layer8.Device.HealthCheck', $true) 'BatteryCell'
        $reportType = $device.GetType('Layer8.Device.HealthReport', $true)
        foreach ($case in @(@(1, 50000, 25000, '50% True', 'a worn battery'), @(1, 50000, 45000, '90% False', 'a good one'), @(0, 0, 0, 'None False', 'no battery'), @(1, 0, 0, 'Capacity unknown False', 'one without figures'))) {
            $battery = [Activator]::CreateInstance($batteryType)
            $battery.Count = $case[0]; $battery.Designed = [double]$case[1]; $battery.Full = [double]$case[2]
            $report = [Activator]::CreateInstance($reportType)
            $cell = $batteryCell.Invoke($null, [object[]]@($battery.PSObject.BaseObject, 60, $report.PSObject.BaseObject))
            Test-Same "Battery column: $($case[4])" $case[3] ('{0} {1}' -f $cell.Text, (@($report.Issues | ForEach-Object { "$_" }) -contains 'BatteryWorn'))
        }

        # Each online device's plan, as Free up space reads it before its question. Read only.
        $plan = Get-Method $cleanup 'Plan'
        foreach ($name in $Hosts) {
            $read = $plan.Invoke($null, [object[]]@($name, $Days))
            $profiles = @()
            # Times as round-trip text, so the job's hand-over can't shift a UTC time by this computer's offset.
            $when = { param($time) if ($null -ne $time) { ([datetime]$time).ToString('o') } else { '' } }
            foreach ($each in $read.Delete) { $profiles += [pscustomobject]@{ Sid = $each.Sid; User = $each.User; Loaded = $each.Loaded; LastSignOut = (& $when $each.LastSignOut); From = $each.SignOutFrom; Kept = '' } }
            foreach ($each in $read.Kept) { $profiles += [pscustomobject]@{ Sid = $each.Key.Sid; User = $each.Key.User; Loaded = $each.Key.Loaded; LastSignOut = (& $when $each.Key.LastSignOut); From = $each.Key.SignOutFrom; Kept = $each.Value } }
            $out.Add([pscustomobject]@{ Kind = 'Plan'; Host = $name; Error = $read.Error; Profiles = $profiles })
        }
    }
    catch {
        Add-Check FAIL 'The Dashboard next checks stopped' "script error: $(Get-Message $_.Exception)"
    }
    $out
}

# Delete() is only reachable through a question: one call to it in all of Layer8, in ProfileCleanup.DeleteProfile,
# which only FreeUpSpace (the dashboard, after a Yes/No and the typed count) and DeleteSelected (the Profiles tab, after
# its Yes/No) call.
function Test-ProfileDeleteGuard {
    $source = Get-Content -LiteralPath (Join-Path $repo 'Layer8.Device\ProfileCleanup.cs') -Raw
    $deletes = [regex]::Matches($source, '\.Delete\(\)').Count
    $deleteProfile = [regex]::Matches($source, '\bDeleteProfile\(').Count
    # Two callers: FreeUpSpace (the dashboard) and DeleteSelected (the Profiles tab), then its own definition.
    # A method's body: from its signature to the next member at the same indent.
    $body = { param($signature) [regex]::Match($source, '(?s)' + $signature + '.*?(?=\n        (?:internal|private|public) )').Value }
    $callers = @((& $body 'internal static DeviceColumns FreeUpSpace\('), (& $body 'internal static string DeleteSelected\(') | Where-Object { $_ -match '\bDeleteProfile\(cimv2' })
    if ($deletes -eq 1 -and $deleteProfile -eq 3 -and $callers.Count -eq 2 -and (& $body 'private static string DeleteProfile\(') -match '\.Delete\(\)') {
        Add-Result PASS 'Profile delete: one Delete(), reached only through FreeUpSpace and DeleteSelected' 'ProfileCleanup.cs'
    }
    else { Add-Result FAIL 'Profile delete: one Delete(), reached only through FreeUpSpace and DeleteSelected' "ProfileCleanup.cs has $deletes Delete() call(s) and $deleteProfile DeleteProfile( mention(s): read it" }
    # The Profiles tab's Delete: DeleteSelected is called once, from PrepareDelete, after its Yes/No.
    $prepare = [regex]::Match($source, '(?s)internal static Func<string> PrepareDelete\(.*?return \(\) => DeleteSelected\(')
    $selectedCalls = [regex]::Matches($source, '\bDeleteSelected\(').Count
    if ($prepare.Success -and $prepare.Value -match 'MessageBoxButtons\.YesNo' -and $selectedCalls -eq 2) { Add-Result PASS 'Profile delete: the Profiles tab asks before DeleteSelected' 'a Yes/No question first, No the default' }
    else { Add-Result FAIL 'Profile delete: the Profiles tab asks before DeleteSelected' "PrepareDelete doesn't ask before DeleteSelected, or DeleteSelected is called $($selectedCalls - 1) times" }
    $callers = @(Get-ChildItem -LiteralPath $repo -Recurse -Filter '*.cs' | Where-Object { $_.FullName -notmatch '\\(Build|obj|bin)\\' } |
        Where-Object { (Get-Content -LiteralPath $_.FullName -Raw) -match 'ProfileCleanup\.FreeUpSpace\(' })
    foreach ($file in $callers) {
        $text = Get-Content -LiteralPath $file.FullName -Raw
        $at = $text.IndexOf('ProfileCleanup.FreeUpSpace(')
        $before = $text.Substring(0, $at)
        $method = $before.LastIndexOf('private void ')
        $asked = $method -ge 0 -and $before.Substring($method) -match 'MessageBoxButtons\.YesNo' -and $before.Substring($method) -match 'InputPrompt\.Ask'
        if ($asked) { Add-Result PASS "Profile delete: $($file.Name) asks before FreeUpSpace" 'a Yes/No question and the typed count first' }
        else { Add-Result FAIL "Profile delete: $($file.Name) asks before FreeUpSpace" 'no Yes/No question and typed count before it in the same method' }
    }
    if (-not $callers) { Add-Result FAIL 'Profile delete: who calls FreeUpSpace' 'nothing does: the Low disk tile''s fix is gone?' }
    $others = @(Get-ChildItem -LiteralPath $repo -Recurse -Filter '*.cs' | Where-Object { $_.Name -ne 'ProfileCleanup.cs' -and $_.FullName -notmatch '\\(Build|obj|bin)\\' } |
        Where-Object { (Get-Content -LiteralPath $_.FullName -Raw) -match 'Win32_UserProfile[^\r\n]*Delete|DeleteProfile\(|DeleteSelected\(' })
    if ($others) { Add-Result FAIL 'Profile delete: nowhere else' "also in $(@($others | ForEach-Object Name) -join ', ')" }
    else { Add-Result PASS 'Profile delete: nowhere else' 'no other file deletes a Win32_UserProfile' }
}

# The lab's test users from "3 Make old profiles on DEV02": two gone 200 days, one recent.
$labOldProfiles = 'L8Old1', 'L8Old2'
$labNewProfile = 'L8New'

function Test-DashboardNext {
    Test-ProfileDeleteGuard
    if (-not $consoleBin) { Add-Result SKIP 'Dashboard next' 'no ConfigMgr console on this computer (SMS_ADMIN_UI_PATH)'; return }
    if (-not (Test-Path -LiteralPath (Join-Path $buildDir 'Layer8.Device.dll'))) { Add-Result FAIL 'Dashboard next' "Layer8.Device.dll isn't in Build\Release: run tools\Build-Layer8Msi.ps1"; return }
    $settings = Get-Layer8Settings
    # The devices that answered the Devices section; workstations and servers alike (a server's plan keeps everything).
    $hosts = @()
    if ($script:expected) { $hosts = @($script:expected.Rows | Where-Object State -eq 'Checked' | ForEach-Object Device | Select-Object -First 50) }
    else { Add-Result SKIP 'Free up space: each device''s plan' 'the Devices section didn''t run' }
    $job = Start-Job -RunAs32 -ScriptBlock $dashboardNextChecks -ArgumentList $buildDir, $consoleBin, $resolverSource, ([string[]]$hosts), $settings.OldProfileDays
    $answers = @(Receive-Job -Job $job -Wait -AutoRemoveJob)
    foreach ($check in @($answers | Where-Object Kind -eq 'Check')) { Add-Result $check.Result $check.Check $check.Detail }

    $labSeen = $false
    foreach ($plan in @($answers | Where-Object Kind -eq 'Plan')) {
        $name = $plan.Host
        if ($plan.Error) { Add-Result FAIL "Free up space on $name" "couldn't read its profiles: $($plan.Error)"; continue }
        $profiles = @($plan.Profiles)
        $deletes = @($profiles | Where-Object { -not $_.Kept })
        # What Layer8 would delete must pass the rules read again here, independently of WhyKept.
        $utc = { param($text) [datetime]::Parse($text, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::RoundtripKind).ToUniversalTime() }
        $wrong = @($deletes | Where-Object { $_.Loaded -or $_.Sid -notmatch '^S-1-(5-21|12-1)-' -or $_.Sid -match '-500$' -or -not $_.LastSignOut -or ((Get-Date).ToUniversalTime() - (& $utc $_.LastSignOut)).TotalDays -lt $settings.OldProfileDays })
        if ($wrong) { Add-Result FAIL "Free up space on $name" "would delete one it must keep: $(@($wrong | ForEach-Object User) -join ', ')" }
        else {
            $kept = @($profiles | Where-Object Kept | Group-Object { if ($_.Kept -like 'used *') { 'used recently' } else { $_.Kept } } | ForEach-Object { "$($_.Count) $($_.Name)" })
            Add-Result PASS "Free up space on $name" ("would delete {0}; keeps {1}" -f $(if ($deletes) { @($deletes | ForEach-Object User) -join ', ' } else { 'none' }), $(if ($kept) { $kept -join ', ' } else { 'none' }))
        }

        # The sign-out time Layer8 read, against the ProfileList key read here in 64-bit.
        try {
            $session = New-CimSession -ComputerName $name -SessionOption (New-CimSessionOption -Protocol Dcom) -OperationTimeoutSec 60
            try {
                $differ = @()
                foreach ($profile in @($profiles | Where-Object From -eq 'sign-out')) {
                    $key = "SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList\$($profile.Sid)"
                    $high = Get-RegistryValue $session 'GetDWORDValue' $key 'LocalProfileUnloadTimeHigh'
                    $low = Get-RegistryValue $session 'GetDWORDValue' $key 'LocalProfileUnloadTimeLow'
                    $want = [datetime]::MinValue
                    if ($null -ne $high -and $null -ne $low) { $want = [datetime]::FromFileTimeUtc(([int64][uint32]$high -shl 32) -bor [int64][uint32]$low) }
                    if ($null -eq $high -or $null -eq $low -or [math]::Abs(((& $utc $profile.LastSignOut) - $want).TotalSeconds) -gt 1) { $differ += "$($profile.User) (Layer8 $($profile.LastSignOut), ProfileList $($want.ToString('u')))" }
                }
                if ($differ) { Add-Result FAIL "Free up space on ${name}: last sign-out" ($differ -join '; ') }
                else { Add-Result PASS "Free up space on ${name}: last sign-out" ("{0} from ProfileList, {1} from NTUSER.DAT, {2} unknown" -f @($profiles | Where-Object From -eq 'sign-out').Count, @($profiles | Where-Object From -eq 'NTUSER.DAT').Count, @($profiles | Where-Object { -not $_.From -and $_.Kept -ne "Windows' own profile" }).Count) }
            }
            finally { Remove-CimSession -CimSession $session -ErrorAction SilentlyContinue }
        }
        catch { Add-Result WARN "Free up space on ${name}: last sign-out" "couldn't read ProfileList here: $($_.Exception.Message)" }

        # The lab's test profiles, where the setup launcher made them.
        $leaf = { param($user) ($user -split '\\')[-1] }
        $old = @($profiles | Where-Object { $labOldProfiles -contains (& $leaf $_.User) })
        $new = @($profiles | Where-Object { (& $leaf $_.User) -eq $labNewProfile })
        if (-not $old -and -not $new) { continue }
        $labSeen = $true
        $oldKept = @($old | Where-Object Kept)
        if ($old.Count -eq 2 -and -not $oldKept) { Add-Result PASS "Free up space on ${name}: the lab's old profiles" 'L8Old1 and L8Old2 would be deleted' }
        elseif ($old.Count -eq 0) { Add-Result INFO "Free up space on ${name}: the lab's old profiles" 'gone (deleted by the console step, or not made)' }
        else { Add-Result FAIL "Free up space on ${name}: the lab's old profiles" ("expected L8Old1 and L8Old2 to be deleted: {0}" -f (@($old | ForEach-Object { "$($_.User) $(if ($_.Kept) { "kept, $($_.Kept)" } else { 'deleted' })" }) -join '; ')) }
        if ($new.Count -eq 1 -and $new[0].Kept -like 'used *') { Add-Result PASS "Free up space on ${name}: the lab's recent profile" "L8New kept: $($new[0].Kept)" }
        elseif ($new.Count -eq 0) { Add-Result FAIL "Free up space on ${name}: the lab's recent profile" 'L8New is gone: it must never be deleted' }
        else { Add-Result FAIL "Free up space on ${name}: the lab's recent profile" "expected L8New kept as recently used, got '$($new[0].Kept)'" }
    }
    if ($hosts -and -not $labSeen) { Add-Result SKIP 'Free up space: the lab''s test profiles' 'none on any device: run "3 Make old profiles on DEV02" first' }
}

# --- InstallMany ----------------------------------------------------------------------------------------------------------

# Install Application on many devices (AppInstallMany.cs). Runs in a 32-bit PowerShell job, as the console runs:
# the picker's read of the site's deployments and of which reach the test device, each Available task sequence's
# wipe check, and on the test device the app and task sequence lookups a run starts with. All read-only: nothing is
# installed or run. Then the rules on made-up input: the wipe-step check on task sequence XML, the typed count and
# name, and the devices a wiping task sequence leaves out.
$installManyChecks = {
    param([string]$BuildDir, [string]$ConsoleBin, [string]$Server, [string]$Device, [int]$DeviceId, [string]$ResolverSource)
    $ErrorActionPreference = 'Stop'
    $answer = [pscustomobject]@{ Deployments = @(); Reach = @{}; Apps = @(); Programs = @(); Rules = @(); Error = $null }
    function Get-Message($Exception) {
        while ($Exception.InnerException -and ($Exception -is [Management.Automation.MethodInvocationException] -or $Exception -is [Reflection.TargetInvocationException])) { $Exception = $Exception.InnerException }
        $Exception.Message
    }
    try {
        if ([IntPtr]::Size -ne 4) { throw 'this has to run in 32-bit PowerShell' }
        Add-Type -TypeDefinition $ResolverSource
        [Layer8RegressionResolver]::Register([string[]]@($BuildDir, $ConsoleBin))
        $flags = [Reflection.BindingFlags]'Static, Public, NonPublic'
        $assembly = [Reflection.Assembly]::LoadFrom((Join-Path $BuildDir 'Layer8.Device.dll'))
        $many = $assembly.GetType('Layer8.Device.AppInstallMany', $true)
        $install = $assembly.GetType('Layer8.Device.ApplicationInstall', $true)
        function Get-Method($Type, [string]$Name) {
            $method = $Type.GetMethod($Name, $flags)
            if (-not $method) { throw "$($Type.FullName).$Name isn't there (renamed?)" }
            $method
        }
        function Add-Rule([string]$Check, $Expected, $Actual) { $answer.Rules += [pscustomobject]@{ Check = $Check; Expected = $Expected; Actual = $Actual } }

        # The rules, on made-up input.
        $wipeStep = Get-Method $many 'WipeStep'
        $unreadable = [string]$many.GetField('UnreadableSteps', $flags).GetValue($null)
        $runCommand = '<sequence version="3.10"><step type="SMS_TaskSequence_RunCommandLineAction" name="Echo" runIn="FullOS"><action>cmd /c echo hi</action></step></sequence>'
        $applyOs = '<sequence version="3.10"><group name="Install"><step type="SMS_TaskSequence_RunCommandLineAction" name="Echo"><action>cmd</action></step><group name="OS"><step type="SMS_TaskSequence_ApplyOperatingSystemAction" name="Apply OS"><action>osdapplyos.exe</action></step></group></group></sequence>'
        $partition = '<sequence version="3.10"><step type="SMS_TaskSequence_PartitionDiskAction" name="Format" disable="true"><action>osddiskpart.exe</action></step></sequence>'
        $settings = '<sequence version="3.10"><step type="SMS_TaskSequence_ApplyWindowsSettingsAction" name="Settings"><action>osdwinsettings.exe</action></step></sequence>'
        $upgrade = '<sequence version="3.10"><step type="SMS_TaskSequence_UpgradeOperatingSystemAction" name="Upgrade"><action>tsupgradeos.exe</action></step></sequence>'
        $dtd = '<?xml version="1.0"?><!DOCTYPE sequence [<!ENTITY a "aaaa">]><sequence><step type="SMS_TaskSequence_RunCommandLineAction" name="&a;"/></sequence>'
        Add-Rule 'Wipe check: a Run Command Line task sequence (the lab''s harmless one)' '' ([string]$wipeStep.Invoke($null, @($runCommand)))
        Add-Rule 'Wipe check: Apply Operating System inside nested groups' 'Apply Operating System' ([string]$wipeStep.Invoke($null, @($applyOs)))
        Add-Rule 'Wipe check: a disabled Format and Partition Disk step still counts' 'Format and Partition Disk' ([string]$wipeStep.Invoke($null, @($partition)))
        Add-Rule 'Wipe check: Apply Windows Settings' 'Apply Windows Settings' ([string]$wipeStep.Invoke($null, @($settings)))
        Add-Rule 'Wipe check: Upgrade Operating System' 'Upgrade Operating System' ([string]$wipeStep.Invoke($null, @($upgrade)))
        Add-Rule 'Wipe check: no steps read counts as a possible wipe' $unreadable ([string]$wipeStep.Invoke($null, @([string]'')))
        Add-Rule 'Wipe check: XML that doesn''t parse counts as a possible wipe' $unreadable ([string]$wipeStep.Invoke($null, @('<sequence><step')))
        Add-Rule 'Wipe check: XML with a DTD is refused and counts as a possible wipe' $unreadable ([string]$wipeStep.Invoke($null, @($dtd)))

        $nameMatches = Get-Method $many 'NameMatches'
        Add-Rule 'Typed name: exact' 'True' ([string]$nameMatches.Invoke($null, @('Lab Wipe TS', 'Lab Wipe TS')))
        Add-Rule 'Typed name: other case, spaces round it' 'True' ([string]$nameMatches.Invoke($null, @('  lab wipe ts ', 'Lab Wipe TS')))
        Add-Rule 'Typed name: part of it is refused' 'False' ([string]$nameMatches.Invoke($null, @('Lab Wipe', 'Lab Wipe TS')))
        Add-Rule 'Typed name: nothing typed is refused' 'False' ([string]$nameMatches.Invoke($null, @($null, 'Lab Wipe TS')))
        Add-Rule 'Typed name: a blank name never matches' 'False' ([string]$nameMatches.Invoke($null, @('', '')))
        $countTyped = Get-Method $many 'CountTyped'
        $countMatches = Get-Method $many 'CountMatches'
        Add-Rule 'Typed count: one device doesn''t ask for it' 'False' ([string]$countTyped.Invoke($null, @([int]1)))
        Add-Rule 'Typed count: two devices ask for it' 'True' ([string]$countTyped.Invoke($null, @([int]2)))
        Add-Rule 'Typed count: 37 for 37' 'True' ([string]$countMatches.Invoke($null, @(' 37 ', [int]37)))
        Add-Rule 'Typed count: 36 for 37 is refused' 'False' ([string]$countMatches.Invoke($null, @('36', [int]37)))
        $refusal = Get-Method $many 'IsNoUserRefusal'
        Add-Rule 'Nobody signed in: FileNotFoundException (0x80070002, DEV02 signed out) is the client''s refusal' 'True' ([string]$refusal.Invoke($null, [object[]]@([IO.FileNotFoundException]::new())))
        Add-Rule 'Nobody signed in: a COMException 0x80070002 is the refusal' 'True' ([string]$refusal.Invoke($null, [object[]]@([Runtime.InteropServices.COMException]::new('x', [int]0x80070002))))
        Add-Rule 'Nobody signed in: RPC server unavailable isn''t' 'False' ([string]$refusal.Invoke($null, [object[]]@([Runtime.InteropServices.COMException]::new('x', [int]0x800706BA))))
        Add-Rule 'Nobody signed in: any other error isn''t' 'False' ([string]$refusal.Invoke($null, [object[]]@([InvalidOperationException]::new('x'))))
        $guard = Get-Method $many 'GuardReason'
        # ::new(), not New-Object: New-Object wraps a collection in a PSObject, which MethodInfo.Invoke can't pass on.
        $systems = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
        [void]$systems.Add('CM01')
        Add-Rule 'Wiping task sequence: the console''s own computer is left out' 'Skipped: this is the computer the console runs on' ([string]$guard.Invoke($null, [object[]]@($env:COMPUTERNAME, $systems.PSObject.BaseObject)))
        Add-Rule 'Wiping task sequence: a site system is left out (by its full name too)' 'Skipped: a site system (CM01)' ([string]$guard.Invoke($null, [object[]]@('cm01.lab.internal', $systems.PSObject.BaseObject)))
        Add-Rule 'Wiping task sequence: another device may run it' '' ([string]$guard.Invoke($null, [object[]]@('DEV02-NOT-A-SITE-SYSTEM', $systems.PSObject.BaseObject)))

        # The site, through the console's own connection.
        [void][Reflection.Assembly]::LoadFrom((Join-Path $ConsoleBin 'Microsoft.ConfigurationManagement.ManagementProvider.dll'))
        [void][Reflection.Assembly]::LoadFrom((Join-Path $ConsoleBin 'AdminUI.WqlQueryEngine.dll'))
        $connection = New-Object Microsoft.ConfigurationManagement.ManagementProvider.WqlQueryEngine.WqlConnectionManager (New-Object Microsoft.ConfigurationManagement.ManagementProvider.SmsNamedValuesDictionary)
        try {
            if (-not $connection.Connect($Server)) { throw "couldn't connect to the SMS Provider on $Server" }
            $base = $connection.PSObject.BaseObject
            $deployments = @((Get-Method $many 'ReadDeployments').Invoke($null, [object[]]@($base)))
            $collections = [System.Collections.Generic.List[string]]::new()
            foreach ($d in $deployments) { $collections.Add($d.CollectionId) }
            $ids = [System.Collections.Generic.List[int]]::new()
            if ($DeviceId) { $ids.Add($DeviceId) }
            $reach = (Get-Method $many 'CountReach').Invoke($null, [object[]]@($base, $ids.PSObject.BaseObject, $collections.PSObject.BaseObject))
            foreach ($key in $reach.Keys) { $answer.Reach[$key] = $reach[$key] }
            $readSequence = Get-Method $many 'ReadSequence'
            $answer.Deployments = @(foreach ($d in $deployments) {
                $wipe = $null
                if ($d.FeatureType -eq 7 -and $d.Intent -eq 2) { $wipe = [string]$wipeStep.Invoke($null, @([string]$readSequence.Invoke($null, [object[]]@($base, $d.PackageId)))) }
                [pscustomobject]@{ Name = $d.Name; FeatureType = $d.FeatureType; Intent = $d.Intent; CollectionId = $d.CollectionId; AppId = $d.AppId; PackageId = $d.PackageId; Wipe = $wipe }
            })
        }
        finally {
            if ($connection -is [IDisposable]) { $connection.Dispose() }
        }

        # The test device: each deployment that reaches it, looked up as a run's row starts (nothing is installed or run).
        if ($Device) {
            $findById = Get-Method $install 'FindById'
            $findTaskSequence = Get-Method $many 'FindTaskSequence'
            foreach ($d in $answer.Deployments | Where-Object { $answer.Reach[$_.CollectionId] -gt 0 }) {
                if ($d.FeatureType -eq 1) {
                    try {
                        $app = $findById.Invoke($null, @($Device, $d.AppId))
                        $answer.Apps += [pscustomobject]@{ Name = $d.Name; AppId = $d.AppId; Found = $null -ne $app; Machine = $app.IsMachineTarget; Installed = $app.Installed; State = $app.State; Error = $null }
                    }
                    catch { $answer.Apps += [pscustomobject]@{ Name = $d.Name; AppId = $d.AppId; Found = $false; Error = Get-Message $_.Exception } }
                }
                elseif ($d.FeatureType -eq 7 -and $d.Intent -eq 2) {
                    try {
                        $program = $findTaskSequence.Invoke($null, @($Device, $d.PackageId))
                        $answer.Programs += [pscustomobject]@{ Name = $d.Name; PackageId = $d.PackageId; Found = $null -ne $program; ProgramId = $(if ($program) { $program.ProgramId }); State = $(if ($program) { $program.State }); FromPolicy = $(if ($program) { $program.FromPolicy }); Error = $null }
                    }
                    catch { $answer.Programs += [pscustomobject]@{ Name = $d.Name; PackageId = $d.PackageId; Found = $false; Error = Get-Message $_.Exception } }
                }
            }
        }
    }
    catch { $answer.Error = Get-Message $_.Exception }
    $answer
}

function Test-InstallMany {
    if (-not $consoleBin) { Add-Result SKIP 'InstallMany' 'no ConfigMgr console on this computer (SMS_ADMIN_UI_PATH)'; return }
    if (-not (Test-Path -LiteralPath (Join-Path $buildDir 'Layer8.Device.dll'))) { Add-Result FAIL 'InstallMany' "Layer8.Device.dll isn't in Build\Release: run tools\Build-Layer8Msi.ps1"; return }
    $site = Get-Site
    $quoted = $InstallDevice.Replace('\', '\\').Replace("'", "\'")
    $record = @(Get-WmiObject -ComputerName $site.Server -Namespace $site.Namespace -Query "SELECT ResourceID FROM SMS_R_System WHERE Name = '$quoted' AND Obsolete = 0")
    $deviceId = 0
    if ($record.Count -eq 1) { $deviceId = [int]$record[0].ResourceID } else { Add-Result WARN "Install many: $InstallDevice" "not one site record ($($record.Count)): the device checks are skipped" }
    $device = $(if ($deviceId) { $InstallDevice } else { '' })
    # An offline device would cost minutes of DCOM timeouts (about 9 in the 1.5.0 run with DEV02 off): look first, and
    # skip the checks that read the device itself. The site-side checks still run.
    $reachable = $false
    if ($deviceId) {
        $tcp = New-Object System.Net.Sockets.TcpClient
        try { $reachable = $tcp.BeginConnect($InstallDevice, 135, $null, $null).AsyncWaitHandle.WaitOne(3000) -and $tcp.Connected } catch { $reachable = $false } finally { $tcp.Close() }
        if (-not $reachable) { Add-Result SKIP "Install many: $InstallDevice" 'offline (port 135 doesn''t answer): the checks that read the device are skipped'; $device = '' }
    }

    # Security: ExecuteProgram, which starts a task sequence on a device, is only called from the run, and the run
    # only after the questions; a wiping one's question is the typed name (read from the code, nothing run).
    $source = Get-Content -LiteralPath (Join-Path $repo 'Layer8.Device\AppInstallMany.cs') -Raw
    # -Filter, not -Include: Windows PowerShell's -Include does nothing with -LiteralPath, so it read every file. Build
    # output (bin, obj, Build) holds compiled copies of the same code.
    $others = @(Get-ChildItem -LiteralPath $repo -Recurse -Filter *.cs | Where-Object { $_.Name -ne 'AppInstallMany.cs' -and $_.FullName -notmatch '\\(bin|obj|Build)\\' } |
        Select-String -Pattern 'ExecuteProgram|RunTaskSequenceOnDevice' -SimpleMatch:$false | ForEach-Object { "$($_.Filename):$($_.LineNumber)" })
    if ($others) { Add-Result FAIL 'Install many: ExecuteProgram only in AppInstallMany.cs' ($others -join ', ') } else { Add-Result PASS 'Install many: ExecuteProgram only in AppInstallMany.cs' 'no other file calls it' }
    $invokes = [regex]::Matches($source, 'InvokeMethod\("ExecuteProgram"').Count
    $calls = [regex]::Matches($source, '(?<!string )RunTaskSequenceOnDevice\(host').Count
    $confirm = $source.IndexOf('if (!Confirm(picked')
    $runCall = $source.IndexOf('RunTaskSequenceOnDevice(host')
    $askName = [regex]::IsMatch($source, 'if \(wipeStep != null\)\s*\{\s*if \(!AskForName\(')
    if ($invokes -eq 1 -and $calls -eq 1 -and $confirm -gt 0 -and $runCall -gt $confirm -and $askName) {
        Add-Result PASS 'Install many: a task sequence runs only behind the questions' 'one ExecuteProgram call, from the run that follows Confirm; a wiping one asks for its name typed'
    }
    else { Add-Result FAIL 'Install many: a task sequence runs only behind the questions' ("ExecuteProgram calls {0}, run calls {1}, Confirm at {2}, run at {3}, typed name asked {4}" -f $invokes, $calls, $confirm, $runCall, $askName) }

    $job = Start-Job -RunAs32 -ScriptBlock $installManyChecks -ArgumentList $buildDir, $consoleBin, $site.Server, $device, $deviceId, $resolverSource
    # This script's own reading meanwhile, in 64-bit PowerShell.
    $mine = @(Get-WmiObject -ComputerName $site.Server -Namespace $site.Namespace -Query 'SELECT SoftwareName, FeatureType, DeploymentIntent, CollectionID, ModelName, PackageID FROM SMS_DeploymentSummary WHERE FeatureType = 1 OR FeatureType = 7')
    $myCollections = @{}
    if ($deviceId) { foreach ($m in Get-WmiObject -ComputerName $site.Server -Namespace $site.Namespace -Query "SELECT CollectionID FROM SMS_FullCollectionMembership WHERE ResourceID = $deviceId") { $myCollections[$m.CollectionID] = $true } }
    $myApps = @{}
    $myPrograms = @{}
    $programSource = ''
    if ($deviceId -and $reachable) {
        $session = $null
        try {
            $session = New-CimSession -ComputerName $InstallDevice -SessionOption (New-CimSessionOption -Protocol Dcom) -OperationTimeoutSec 60
            foreach ($app in Get-CimInstance -CimSession $session -Namespace 'root\ccm\ClientSDK' -ClassName CCM_Application -ErrorAction Stop) {
                if ($app.IsMachineTarget) { $myApps[$app.Id] = $app.InstallState }
            }
            # CCM_Program fails, or lists nothing, while nobody is signed in; the machine policy says what's deployed either
            # way, so a task sequence is on the device when either has it.
            $programSource = 'CCM_Program and the machine policy'
            try { foreach ($program in Get-CimInstance -CimSession $session -Namespace 'root\ccm\ClientSDK' -ClassName CCM_Program -ErrorAction Stop) { $myPrograms[$program.PackageID] = $program.ProgramID } }
            catch { $programSource = 'the machine policy (CCM_Program didn''t answer: nobody signed in?)' }
            foreach ($program in Get-CimInstance -CimSession $session -Namespace 'root\ccm\Policy\Machine\ActualConfig' -ClassName CCM_TaskSequence -ErrorAction Stop) { $myPrograms[$program.PKG_PackageID] = $program.PRG_ProgramID }
        }
        catch { Add-Result WARN "Install many: this script's read of $InstallDevice" $_.Exception.Message }
        finally { if ($session) { Remove-CimSession -CimSession $session } }
    }
    $answer = $job | Wait-Job -Timeout 600 | Receive-Job
    Remove-Job -Job $job -Force
    if (-not $answer) { Add-Result FAIL 'Install many' 'the 32-bit job gave no answer in 10 minutes'; return }
    if ($answer.Error) { Add-Result FAIL 'Install many' $answer.Error; return }

    foreach ($rule in $answer.Rules) {
        if ([string]$rule.Actual -eq [string]$rule.Expected) { Add-Result PASS "Install many: $($rule.Check)" $(if ($rule.Actual) { $rule.Actual } else { '(none)' }) }
        else { Add-Result FAIL "Install many: $($rule.Check)" "expected '$($rule.Expected)', got '$($rule.Actual)'" }
    }

    $apps = @($answer.Deployments | Where-Object FeatureType -eq 1)
    $sequences = @($answer.Deployments | Where-Object FeatureType -eq 7)
    $mineApps = @($mine | Where-Object FeatureType -eq 1).Count
    $mineSequences = @($mine | Where-Object FeatureType -eq 7).Count
    if ($apps.Count -eq $mineApps -and $sequences.Count -eq $mineSequences) { Add-Result PASS 'Install many: the site''s deployments' "$($apps.Count) application, $($sequences.Count) task sequence, as this script reads them" }
    else { Add-Result FAIL 'Install many: the site''s deployments' "Layer8 read $($apps.Count) application and $($sequences.Count) task sequence; this script $mineApps and $mineSequences" }
    if ($apps.Count) { Add-Result PASS 'Install many: application deployments listed' (($apps | Select-Object -First 5 | ForEach-Object Name) -join ', ') } else { Add-Result FAIL 'Install many: application deployments listed' 'none: the lab''s test apps should show' }
    if ($sequences.Count) { Add-Result PASS 'Install many: task sequence deployments listed' (($sequences | ForEach-Object { '{0} ({1})' -f $_.Name, $_.PackageId }) -join ', ') }
    else { Add-Result FAIL 'Install many: task sequence deployments listed' "none: the lab needs the harmless task sequence deployed Available to $InstallDevice's collection" }
    $noPackage = @($sequences | Where-Object { -not $_.PackageId })
    if ($noPackage) { Add-Result FAIL 'Install many: every task sequence deployment has its package ID' (($noPackage | ForEach-Object Name) -join ', ') }
    foreach ($s in $sequences | Where-Object Intent -eq 2) {
        Add-Result INFO "Install many: $($s.Name)'s wipe check" $(if ($s.Wipe) { "asks for its name: a $($s.Wipe) step" } else { 'no wiping step: the plain question' })
    }

    if (-not $deviceId) { return }
    $wrong = @(foreach ($key in $answer.Reach.Keys) { if (([bool]$answer.Reach[$key]) -ne [bool]$myCollections[$key]) { "$key (Layer8 $($answer.Reach[$key]))" } })
    if ($wrong) { Add-Result FAIL "Install many: which deployments reach $InstallDevice" ($wrong -join ', ') }
    else { Add-Result PASS "Install many: which deployments reach $InstallDevice" ("{0} of {1} deployment collections, as its memberships say" -f @($answer.Reach.Values | Where-Object { $_ -gt 0 }).Count, $answer.Reach.Count) }

    foreach ($app in $answer.Apps) {
        $check = "Install many: $($app.Name) on $InstallDevice"
        if ($app.Error) { Add-Result FAIL $check $app.Error; continue }
        $there = $myApps.ContainsKey($app.AppId)
        if ($app.Found -and $app.Machine -and $there) {
            $installed = $myApps[$app.AppId] -eq 'Installed'
            if ([bool]$app.Installed -eq $installed) { Add-Result PASS $check "found by its ID: $($app.State)" } else { Add-Result FAIL $check "Layer8 says installed $($app.Installed), the device says $($myApps[$app.AppId])" }
        }
        elseif (-not $there -and (-not $app.Found -or -not $app.Machine)) { Add-Result INFO $check 'not on the device for the device (a run''s row says so): policy may not have arrived, or it''s user-targeted' }
        else { Add-Result FAIL $check "Layer8 found $($app.Found) (device-targeted $($app.Machine)); the device lists it $there" }
    }
    foreach ($program in $answer.Programs) {
        $check = "Install many: task sequence $($program.Name) on $InstallDevice"
        if ($program.Error) { Add-Result FAIL $check $program.Error; continue }
        $there = $myPrograms.ContainsKey($program.PackageId)
        $where = $(if ($program.FromPolicy) { 'in the machine policy (CCM_Program didn''t answer or list it)' } else { "in CCM_Program, state $($program.State)" })
        if ($program.Found -and $there) { Add-Result PASS $check ("found {0}, program {1}; this script read {2}" -f $where, $program.ProgramId, $programSource) }
        elseif (-not $program.Found -and -not $there) { Add-Result WARN $check 'deployed to its collection but not on the device yet: run Machine Policy on it before the console step' }
        else { Add-Result FAIL $check "Layer8 found $($program.Found); the device lists it $there" }
    }
}

# --- Log ------------------------------------------------------------------------------------------------------------------

# Each Health Dashboard tile's fix, as HealthDashboardDialog wires them: the Fix button runs only these, and the
# Why? button (1.4.0) Why Isn't It Patched? on the update tiles.
$tileFixes = @{
    'Not scanning'    = @('Software Updates Scan Cycle', 'Why Isn''t It Patched?')
    'Missing updates' = @('Why Isn''t It Patched?')
    'Client'          = @('Run Client Health Check', 'Repair Client')
    'Restart pending' = @('Restart Computer')
    'BitLocker off'   = @('Windows Security')
    'Defender'        = @('Windows Security')
    'Not reporting'   = @('Machine Policy Retrieval and Evaluation Cycle')
    'Low disk'        = @('Free Up Space')
}
$restartCap = 50

# The fixes run from dashboard tiles since -Since, from their log lines:
#   Health Dashboard on <scope>: tile <tile>: <action> on <device, or N devices>[ (left out: ...)][: <why it didn't run>]
function Test-TileFixes($Entries) {
    $pattern = '^Health Dashboard on (?<scope>.+?): tile (?<tile>.+?): (?<action>.+?) on (?<target>.+?)(?: \(left out: (?<left>.+?)\))?(?:: (?<stopped>canceled at the question|the count wasn''t typed, not run|more than \d+, not run|nothing to delete|canceled while reading the profiles))?$'
    $fixes = @($Entries | Where-Object { $_.Text -match $pattern } | ForEach-Object {
        $null = $_.Text -match $pattern
        [pscustomobject]@{ Time = $_.Time; Tile = $Matches.tile; Action = $Matches.action; Target = $Matches.target; Left = $Matches.left; Stopped = $Matches.stopped; Text = $_.Text }
    })
    if (-not $fixes) { Add-Result INFO 'Fixes from dashboard tiles' 'none logged: section A''s Fix steps weren''t run'; return }
    foreach ($fix in $fixes) {
        $label = "Tile fix at {0:T}" -f $fix.Time
        if (-not $tileFixes.ContainsKey($fix.Tile)) { Add-Result FAIL $label "'$($fix.Tile)' has no fix: $($fix.Text)"; continue }
        if ($tileFixes[$fix.Tile] -notcontains $fix.Action) { Add-Result FAIL $label "$($fix.Action) isn't $($fix.Tile)'s fix ($($tileFixes[$fix.Tile] -join ' or '))"; continue }
        $outcome = 'ran'
        if ($fix.Stopped) { $outcome = $fix.Stopped }
        $detail = "$($fix.Tile): $($fix.Action) on $($fix.Target), $outcome"
        if ($fix.Left) { $detail += " (left out: $($fix.Left))" }

        if ($fix.Action -eq 'Restart Computer' -and -not $fix.Stopped) {
            $count = 1
            if ($fix.Target -match '^(\d+) devices$') { $count = [int]$Matches[1] }
            if ($count -gt $restartCap) { Add-Result FAIL $label "a restart from a tile ran on $count devices, over $restartCap"; continue }
            if ($count -eq 1 -and ($fix.Target -split '\.')[0] -eq $env:COMPUTERNAME) { Add-Result FAIL $label "a restart from a tile ran on $($fix.Target), the computer the console runs on"; continue }
            if ($count -eq 1 -and $script:expected) {
                $row = $script:expected.Rows | Where-Object Device -eq $fix.Target | Select-Object -First 1
                if ($row -and [string]$row.Windows -like 'Server*') { Add-Result FAIL $label "a restart from a tile ran on $($fix.Target), a server ($($row.Windows))"; continue }
            }
        }
        # Free Up Space leaves servers out (1.5): one named device must not be a server.
        if ($fix.Action -eq 'Free Up Space' -and -not $fix.Stopped -and $script:expected -and $fix.Target -notmatch '^\d+ devices$') {
            $row = $script:expected.Rows | Where-Object Device -eq $fix.Target | Select-Object -First 1
            if ($row -and [string]$row.Windows -like 'Server*') { Add-Result FAIL $label "Free Up Space ran on $($fix.Target), a server ($($row.Windows))"; continue }
        }
        Add-Result PASS $label $detail
    }
}

# The AD Cleanup Report's fixes since -Since, from their log lines (ADCleanupDialog.RunLine and ChangeLine):
#   AD Cleanup Report: tile <tile>: <fix> on <name, or N computer objects>[ to <OU>][ (left out: ...)][: <outcome>]
#   AD Cleanup Report: <disabled|enabled|moved|deleted> <DN> (<SID>)[ to <OU>][, with N object(s) under it,] on <DC> by <user>
# Each run is checked against its tile's fixes and Delete's cap. Each changed object is looked up in AD now, by its SID
# and read-only: the last change logged for it is what AD should show.
$adFixes = @{ 'Stale' = @('Disable', 'Move to OU', 'Delete'); 'Disabled' = @('Enable', 'Move to OU', 'Delete') }
$deleteCap = 50
function Test-ADFixes($Entries) {
    $runPattern = '^AD Cleanup Report: tile (?<tile>.+?): (?<fix>Disable|Enable|Move to OU|Delete) on (?<target>.+?)(?: to (?<to>(?:OU|CN)=.+?))?(?: \(left out: (?<left>.+?)\))?(?:: (?<outcome>[^()]+))?$'
    $changePattern = '^AD Cleanup Report: (?<done>disabled|enabled|moved|deleted) (?<dn>.+?) \((?<sid>S-1-[0-9-]+)\)(?: to (?<to>.+?))?(?:, with (?<under>\d+) objects? under it,)? on (?<server>\S+) by (?<user>.+)$'
    $runs = @($Entries | Where-Object { $_.Text -match $runPattern })
    $changes = @($Entries | Where-Object { $_.Text -match $changePattern })
    if (-not $runs -and -not $changes) { Add-Result INFO 'AD Cleanup fixes' 'none logged: section R''s fix steps weren''t run'; return }
    foreach ($run in $runs) {
        $null = $run.Text -match $runPattern
        $tile = $Matches.tile; $fix = $Matches.fix; $target = $Matches.target; $to = $Matches.to; $left = $Matches.left; $outcome = $Matches.outcome
        $label = "AD fix at {0:T}" -f $run.Time
        $detail = "$tile`: $fix on $target$(if ($to) { " to $to" })$(if ($left) { " (left out: $left)" }): $(if ($outcome) { $outcome } else { 'asked, and went ahead' })"
        $count = 1
        if ($target -match '^([0-9,]+) computer objects$') { $count = [int]($Matches[1] -replace ',', '') }
        if (-not $adFixes.ContainsKey($tile)) { Add-Result FAIL $label "'$tile' has no fixes: $($run.Text)" }
        elseif ($adFixes[$tile] -notcontains $fix) { Add-Result FAIL $label "$fix isn't a fix on $tile ($($adFixes[$tile] -join ', '))" }
        elseif ($fix -eq 'Delete' -and $count -gt $deleteCap -and $outcome -notmatch '^more than \d+, not run$') { Add-Result FAIL $label "Delete went ahead on $count, over $deleteCap" }
        else { Add-Result PASS $label $detail }
    }
    foreach ($entry in $Entries | Where-Object { $_.Text -match '^AD Cleanup Report: left .+ alone: ' }) { Add-Result INFO ("AD fix left one alone at {0:T}" -f $entry.Time) $entry.Text }

    $last = @{}
    foreach ($change in $changes) {
        $null = $change.Text -match $changePattern
        $item = [pscustomobject]@{ Time = $change.Time; Done = $Matches.done; Dn = $Matches.dn; Sid = $Matches.sid; To = $Matches.to; Server = $Matches.server }
        $name = $item.Dn -replace '^CN=((?:[^,\\]|\\.)*),.*$', '$1'
        if ($item.Dn -like '*,OU=Domain Controllers,*' -or $name -eq $env:COMPUTERNAME) { Add-Result FAIL ("AD change at {0:T}" -f $item.Time) "$($item.Done) $($item.Dn): a fix must never touch it" }
        $last[$item.Sid] = $item
    }
    $noSuchObject = [Convert]::ToInt32('80072030', 16)
    foreach ($item in $last.Values | Sort-Object Time) {
        $label = "AD now, after $($item.Done) at {0:T}" -f $item.Time
        $entry = [ADSI]"LDAP://$($item.Server)/<SID=$($item.Sid)>"
        $exists = $true
        $why = $null
        try { $entry.RefreshCache([string[]]@('distinguishedName', 'userAccountControl')) }
        catch {
            $exists = $false
            $failure = $_.Exception
            while ($failure.InnerException) { $failure = $failure.InnerException }
            if ($failure.HResult -ne $noSuchObject) { $why = $failure.Message }
        }
        if ($why) { Add-Result FAIL $label "couldn't read $($item.Sid) from $($item.Server): $why"; continue }
        $dn = $(if ($exists) { [string]$entry.Properties['distinguishedName'].Value })
        $disabled = $exists -and ([int]$entry.Properties['userAccountControl'].Value -band 2)
        switch ($item.Done) {
            'deleted' { if ($exists) { Add-Result FAIL $label "logged as deleted, but AD still has it at $dn" } else { Add-Result PASS $label "$($item.Dn): gone from AD, as logged" } }
            'disabled' { if (-not $exists) { Add-Result FAIL $label "$($item.Dn) is gone from AD" } elseif ($disabled) { Add-Result PASS $label "$dn is disabled" } else { Add-Result FAIL $label "$dn is enabled: changed by hand since?" } }
            'enabled' { if (-not $exists) { Add-Result FAIL $label "$($item.Dn) is gone from AD" } elseif (-not $disabled) { Add-Result PASS $label "$dn is enabled" } else { Add-Result FAIL $label "$dn is disabled: changed by hand since?" } }
            'moved' {
                $parent = $(if ($dn) { $dn -replace '^(?:[^,\\]|\\.)*,', '' })
                if (-not $exists) { Add-Result FAIL $label "$($item.Dn) is gone from AD" }
                elseif ($parent -eq $item.To) { Add-Result PASS $label "$dn, in $($item.To) as logged (it was $($item.Dn))" }
                else { Add-Result FAIL $label "$dn isn't in $($item.To)" }
            }
        }
    }
}

function Test-Log {
    $entries = @(Get-LogEntries | Where-Object { $_.Time -ge $Since })
    Add-Result INFO 'Entries' ("{0} since {1:g}, in {2}" -f $entries.Count, $Since, $logFolder)
    if (-not $entries) { Add-Result FAIL 'Log' "nothing logged since $($Since.ToString('g')): was the console used?"; return }

    # An entry from before the console loaded this build belongs to the build before: worth seeing, not this one's failure.
    $loadedLine = $entries | Where-Object { $_.Text -match ('^Layer8 ' + [regex]::Escape("$version") + ' loaded in console 5\.') } | Select-Object -First 1
    $loadedAt = $null
    $earlier = ''
    if ($loadedLine) { $loadedAt = $loadedLine.Time; $earlier = " (before Layer8 $version loaded at $($loadedAt.ToString('T')))" }
    elseif (Get-LogEntries | Where-Object { $_.Text -match ('^Layer8 ' + [regex]::Escape("$version") + ' loaded in console 5\.') }) { $loadedAt = $Since }

    $errors = @($entries | Where-Object Type -eq 3)
    foreach ($entry in $errors | Select-Object -First 15) {
        $result = 'FAIL'
        $note = ''
        if ($null -eq $loadedAt -or $entry.Time -lt $loadedAt) { $result = 'WARN'; $note = $earlier }
        if ($null -eq $loadedAt) { $note = " (the console hasn't loaded Layer8 $version)" }
        Add-Result $result ("Error at {0:T}{1}" -f $entry.Time, $note) "$($entry.Component): $(Get-FirstLine $entry.Text)"
    }
    if (-not $errors) { Add-Result PASS 'No errors logged' '' }
    if ($errors.Count -gt 15) { Add-Result INFO 'More errors' "$($errors.Count - 15) more in the log" }

    $warnings = @($entries | Where-Object Type -eq 2)
    foreach ($entry in $warnings | Select-Object -First 15) {
        $note = ''
        if ($loadedAt -and $entry.Time -lt $loadedAt) { $note = $earlier }
        Add-Result WARN ("Warning at {0:T}{1}" -f $entry.Time, $note) "$($entry.Component): $(Get-FirstLine $entry.Text)"
    }
    if ($warnings.Count -gt 15) { Add-Result INFO 'More warnings' "$($warnings.Count - 15) more in the log" }

    # A step over 10 seconds is logged at Info with its time, whatever the log level. Recent Sign-ins on a device whose
    # event log service doesn't answer from here (the site server) logs two every time: about 21 s waiting for that
    # service ("Session log"), then about 24 s reading the Security log over WMI. A known limit (STATUS.md), told by the
    # line saying the service didn't answer, logged between the two. Any other slow step is a warning.
    $slow = @($entries | Where-Object { $_.Text -match ' took [0-9.]+ seconds$' })
    $blocked = @(foreach ($entry in $entries) { if ($entry.Text -match '^Recent sign-ins on (\S+): the event log service didn''t answer') { [pscustomobject]@{ Device = $Matches[1]; Time = $entry.Time } } })
    $slowWarned = 0
    foreach ($entry in $slow) {
        $known = $false
        if ($entry.Text -match '^Recent sign-ins on (\S+): (Session log|Security log over WMI) took ') {
            $name = $Matches[1]
            $known = [bool]@($blocked | Where-Object { $_.Device -eq $name -and [Math]::Abs(($_.Time - $entry.Time).TotalSeconds) -le 120 }).Count
        }
        if ($known) { Add-Result INFO ("Slow step at {0:T}" -f $entry.Time) "$($entry.Text) (its event log service doesn't answer from here: a known limit)" }
        else { Add-Result WARN ("Slow step at {0:T}" -f $entry.Time) $entry.Text; $slowWarned++ }
    }
    if (-not $slowWarned) { Add-Result PASS 'No step took 10 seconds or more' $(if ($slow) { 'apart from the known ones above' } else { '' }) }

    foreach ($entry in $entries | Where-Object { $_.Text -like '*settings saved*' }) { Add-Result INFO ("Settings saved at {0:T}" -f $entry.Time) $entry.Text }

    Test-TileFixes $entries
    Test-ADFixes $entries

    # The last Health Dashboard run on the collection: every build runs one, and the Devices section says what it should find.
    $scope = [regex]::Escape("Health Dashboard on $Collection")
    # The last full run: Check Again on a few devices logs a run on the same collection too.
    $startIndex = -1
    $fullCount = $null
    if ($script:expected) { $fullCount = $script:expected.Rows.Count }
    for ($i = $entries.Count - 1; $i -ge 0; $i--) {
        if ($entries[$i].Text -match "^$scope`: checking (\d+) device\(s\)" -and ($null -eq $fullCount -or [int]$Matches[1] -eq $fullCount)) { $startIndex = $i; break }
    }
    if ($startIndex -lt 0) { Add-Result FAIL "A Health Dashboard run on $Collection" "none since $($Since.ToString('g')): every build runs one"; return }
    $null = $entries[$startIndex].Text -match "^$scope`: checking (\d+) device\(s\)"
    $checked = [int]$Matches[1]
    $finishIndex = -1
    for ($i = $startIndex + 1; $i -lt $entries.Count; $i++) { if ($entries[$i].Text -match "^$scope finished: ") { $finishIndex = $i; break } }
    if ($finishIndex -lt 0) { Add-Result FAIL "The Health Dashboard run at $($entries[$startIndex].Time.ToString('T'))" "it didn't finish (closed or stopped before the end?)"; return }
    $finished = $entries[$finishIndex]
    $null = $finished.Text -match "^$scope finished: (\d+) device\(s\) in ([^;]+); (.*)$"
    Add-Result INFO 'Last dashboard run' ("{0:T}: {1} devices in {2}" -f $entries[$startIndex].Time, $Matches[1], $Matches[2])
    $loggedTiles = [ordered]@{}
    foreach ($pair in $Matches[3] -split ', ') { if ($pair -match '^(.*) (\d+)$') { $loggedTiles[$Matches[1]] = $Matches[2] } }

    if (-not $script:expected) { Add-Result SKIP 'Against the Devices section' 'the Devices section didn''t run'; return }

    # The Devices section reads with the current settings. A run made with others (a threshold being tested, not yet
    # set back) can't match it, so say so before the mismatches. HealthDashboardOptionsControl logs every save this way.
    $current = $script:expected.Settings
    # Utility.Days's wording: "1 day", "14 days".
    $dayText = { param($n) if ([int]$n -eq 1) { '1 day' } else { "$n days" } }
    $currentText = 'Health Dashboard settings saved: low disk under {0} GB; long uptime {1} or more; not reporting after {2}; blue screens in the last {3}; not scanning after {4}; Windows older than build {5}; battery worn under {6}%; old profiles after {7}' -f
        $current.LowDiskGB, (& $dayText $current.LongUptimeDays), (& $dayText $current.NotReportingDays), (& $dayText $current.BlueScreenDays), (& $dayText $current.NotScanningDays), $current.WindowsBuildText,
        $current.BatteryWornPercent, (& $dayText $current.OldProfileDays)
    $usedLine = Get-LogEntries | Where-Object { $_.Text -like 'Health Dashboard settings saved:*' -and $_.Time -le $entries[$startIndex].Time } | Select-Object -Last 1
    if ($usedLine -and $usedLine.Text -ne $currentText) {
        Add-Result WARN 'Settings the run used' ("other than the current ones, saved {0:T}: {1}. Run the dashboard again at the current settings" -f $usedLine.Time, $usedLine.Text.Substring('Health Dashboard settings saved: '.Length))
    }
    else { Add-Result PASS 'Settings the run used' 'the current ones' }

    Test-Equal 'Devices checked' $script:expected.Rows.Count $checked

    foreach ($name in $loggedTiles.Keys) {
        # Changed depends on the run before this one, which the dashboard has just replaced: checked further down.
        if ($name -eq 'changed') { continue }
        if (-not $script:expected.Tiles.Contains($name)) { Add-Result WARN "Tile '$name'" "logged $($loggedTiles[$name]); this script doesn't know the tile"; continue }
        $want = $script:expected.Tiles[$name]
        if ("$want" -eq '?') { Add-Result SKIP "Tile '$name'" "logged $($loggedTiles[$name]); this script doesn't read it yet" }
        else { Test-Equal "Tile '$name'" $want $loggedTiles[$name] }
    }
    foreach ($name in $script:expected.Tiles.Keys) { if (-not $loggedTiles.Contains($name)) { Add-Result FAIL "Tile '$name'" 'not in the logged run' } }

    # Each device's line: its issues as HealthReport.IssueText words them, "healthy", or the reason it's offline.
    $run = @($entries[$startIndex..$finishIndex])
    foreach ($row in $script:expected.Rows) {
        if ($row.State -eq 'Skipped') { continue }
        $pattern = '^' + [regex]::Escape("Health Dashboard on $($row.Device): ")
        $line = $run | Where-Object { $_.Text -match $pattern } | Select-Object -Last 1
        if (-not $line) { Add-Result FAIL "$($row.Device) in the run" 'no line for it'; continue }
        $logged = $line.Text.Substring($line.Text.IndexOf(': ') + 2)
        switch ($row.State) {
            # A device with no DNS record counts as offline too, and its line says that instead.
            'Offline' { if ($logged -like 'Offline*' -or $logged -like 'Not found in DNS*') { Add-Result PASS "$($row.Device) in the run" $logged } else { Add-Result FAIL "$($row.Device) in the run" "expected it offline, got '$logged'" } }
            'Failed' { Add-Result INFO "$($row.Device) in the run" "logged '$logged'; this script couldn't connect: $($row.Status)" }
            default {
                $want = Get-IssueText $row
                if (-not $want) { $want = 'healthy' }
                if ($row.IssueSet.Contains('CouldNotCheck')) {
                    # Why a check couldn't be read is worded by WMI in the console and by CIM here: the names have to match, not the reasons.
                    $cut = { param($text) [regex]::Replace($text, ' \([^)]*\)', '') }
                    if ((& $cut $want) -eq (& $cut $logged)) { Add-Result PASS "$($row.Device) in the run" $logged } else { Add-Result FAIL "$($row.Device) in the run" "expected '$want', got '$logged'" }
                }
                else { Test-Equal "$($row.Device) in the run" $want $logged }
            }
        }
    }

    $policy = $run | Where-Object { $_.Text -match "^$scope`: the site's last policy request read for (\d+) device\(s\); (\d+) not reporting" } | Select-Object -Last 1
    if ($policy) {
        $null = $policy.Text -match "read for (\d+) device\(s\); (\d+) not reporting"
        Test-Equal 'Policy requests read from the site' $script:expected.Contacted $Matches[1]
        Test-Equal 'Not reporting, from the site' $script:expected.NotReporting $Matches[2]
    }
    else { Add-Result WARN 'Policy requests read from the site' 'no line for it in the run' }

    # Since the last run: the Changed tile against the run's own list of what changed (the run before it is gone now:
    # the dashboard has kept this one in its place).
    $after = @($entries[$startIndex..($entries.Count - 1)])

    # Devices that didn't answer: once the run ends, the dashboard reads what ConfigMgr last had on them (C: from the
    # last hardware inventory, the Windows build) and shows it in grey. It logs one line for that, after the run's own.
    $offlineCount = if ($loggedTiles.Contains('offline')) { [int]$loggedTiles['offline'] } else { 0 }
    $lastKnown = $after | Where-Object { $_.Text -match "^$scope`: ConfigMgr's last inventory read for (\d+) offline device\(s\)" } | Select-Object -First 1
    if ($offlineCount -eq 0) { Add-Result INFO 'Last known values for offline devices' 'no device was offline in this run' }
    elseif ($lastKnown) {
        $null = $lastKnown.Text -match 'read for (\d+) offline'
        Add-Result PASS 'Last known values for offline devices' "ConfigMgr's last inventory read for $($Matches[1]) of the $offlineCount offline"
    }
    else { Add-Result FAIL 'Last known values for offline devices' "$offlineCount offline, but no line says ConfigMgr's last inventory was read for them" }
    if ($loggedTiles.Contains('changed')) {
        $changes = $after | Where-Object { $_.Text -match "^$scope`: (since the run at .*?, (\d+) changed|no earlier run to compare with)" } | Select-Object -First 1
        if (-not $changes) { Add-Result FAIL "Tile 'changed'" "logged $($loggedTiles['changed']), but no line says what changed" }
        else {
            $null = $changes.Text -match "^$scope`: (since the run at .*?, (\d+) changed|no earlier run to compare with)"
            $count = '0'
            if ($Matches[2]) { $count = $Matches[2] }
            Test-Equal "Tile 'changed'" $count $loggedTiles['changed']
            Add-Result INFO 'Since the last run' $changes.Text.Substring($changes.Text.IndexOf(': ') + 2)
        }
    }
    else { Add-Result WARN "Tile 'changed'" 'not in the logged run: a build from before the since-last-run tile?' }

    # The run the dashboard kept to compare the next one with: each device's issues, as the Devices section reads them.
    $keptLine = $after | Where-Object { $_.Text -like "Health Dashboard on $Collection`: kept this run*" } | Select-Object -First 1
    $keptPath = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) ('Layer8\Dashboard\{0}.txt' -f $script:expected.CollectionId)
    if (-not $keptLine) { Add-Result FAIL 'Run kept to compare with' 'no "kept this run" line after the last run' }
    elseif (-not (Test-Path -LiteralPath $keptPath)) { Add-Result FAIL 'Run kept to compare with' "$keptPath isn't there" }
    else {
        $kept = @{}
        foreach ($line in Get-Content -LiteralPath $keptPath -Encoding UTF8) {
            $fields = $line -split "`t"
            if ($fields[0] -eq 'device' -and $fields.Count -ge 4) { $kept[$fields[2]] = @($fields[3] -split '\|' | Where-Object { $_ } | Sort-Object) -join '|' }
        }
        $wrong = @(foreach ($row in $script:expected.Rows | Where-Object State -ne 'Skipped') {
            $want = @(Get-IssueKeys $row | Sort-Object) -join '|'
            if (-not $kept.ContainsKey($row.Device)) { "$($row.Device) missing" }
            elseif ($kept[$row.Device] -ne $want) { "$($row.Device): kept '$($kept[$row.Device])', expected '$want'" }
        })
        if ($wrong) { Add-Result FAIL 'Run kept to compare with' (($wrong | Select-Object -First 5) -join '; ') }
        else { Add-Result PASS 'Run kept to compare with' "$($kept.Count) devices in $keptPath, each with the issues the Devices section reads" }
    }
}

# --- Changes --------------------------------------------------------------------------------------------------------------

function Test-Changes {
    $checklist = Join-Path $repo 'docs\REGRESSION.md'
    if (-not (Test-Path -LiteralPath $checklist)) { Add-Result FAIL 'Checklist' 'docs\REGRESSION.md is missing'; return }

    # docs\STATUS.md gets each run's results before its commit, so the last commit that changed it is the last tested code.
    $base = @(& git -C $repo log -1 --format=%h -- docs/STATUS.md)[0]
    if (-not $base) { Add-Result WARN 'Changes' 'no commit has changed docs/STATUS.md'; return }
    $changed = @(@(& git -C $repo -c core.safecrlf=false diff --name-only $base) + @(& git -C $repo ls-files --others --exclude-standard) | Where-Object { $_ } | Sort-Object -Unique)
    Add-Result INFO 'Changed files' "$($changed.Count) since $base, the last commit that changed docs/STATUS.md (uncommitted work included)"
    if (-not $changed) { Add-Result INFO 'Checklist sections' 'nothing changed: the every-build steps only'; return }

    # Sections are "### X. Title" (or "### AD. Title", "### X1. Title") headings with a "Files:" line of backquoted
    # patterns (* matches across folders). Before 1.6.0 a two-letter heading didn't count, so AD's Files line replaced W's.
    $sections = New-Object System.Collections.Generic.List[object]
    $current = $null
    foreach ($line in Get-Content -LiteralPath $checklist) {
        if ($line -match '^### ([A-Z]{1,2}[0-9]*)\. (.+)$') {
            $current = [pscustomobject]@{ Id = $Matches[1]; Title = $Matches[2]; Patterns = @(); Files = New-Object System.Collections.Generic.List[string] }
            $sections.Add($current)
        }
        elseif ($line -match '^## ') { $current = $null }
        elseif ($current -and $line -match '^Files: ') { $current.Patterns = @([regex]::Matches($line, '`([^`]+)`') | ForEach-Object { $_.Groups[1].Value }) }
    }

    foreach ($file in $changed) {
        $hit = @($sections | Where-Object { $candidate = $_; @($candidate.Patterns | Where-Object { $file -like $_ }).Count -gt 0 })
        if (-not $hit) { Add-Result WARN $file 'no checklist section names it: add it to a Files line in docs\REGRESSION.md' }
        foreach ($entry in $hit) { $entry.Files.Add($file) }
    }
    foreach ($entry in $sections | Where-Object { $_.Files.Count -gt 0 }) {
        # Six names keep the line readable; the count says the list goes on (1.2.0.37's W hid its seventh file).
        $shown = ($entry.Files | Select-Object -First 6) -join ', '
        if ($entry.Files.Count -gt 6) { $shown += " (+$($entry.Files.Count - 6) more)" }
        Add-Result INFO "Run $($entry.Id). $($entry.Title)" $shown
    }
}

# --- The report ------------------------------------------------------------------------------------------------------------

function Write-Report {
    $folder = Join-Path $repo 'Build\Regression'
    New-Item -ItemType Directory -Force -Path $folder | Out-Null
    $kind = 'before'
    if ($sinceGiven) { $kind = 'after' }
    $file = Join-Path $folder ('Layer8-{0}-{1:yyyyMMdd-HHmmss}-{2}.md' -f $version, $started, $kind)
    $cell = { param($text) ([string]$text).Replace('|', '\|').Replace("`r", ' ').Replace("`n", ' ') }

    $commit = (& git -C $repo rev-parse --short HEAD)
    $branch = (& git -C $repo rev-parse --abbrev-ref HEAD)
    $dirty = @(& git -C $repo status --porcelain).Count
    $lines = New-Object System.Collections.Generic.List[string]
    $lines.Add("# Layer8 $version regression run ($kind the console steps)")
    $lines.Add('')
    $lines.Add(("{0:yyyy-MM-dd HH:mm} on {1}. Commit {2} on {3}, {4} uncommitted change(s)." -f $started, $env:COMPUTERNAME, $commit, $branch, $dirty))
    if ($sinceGiven) { $lines.Add(("Log checked from {0:yyyy-MM-dd HH:mm:ss}." -f $Since)) }
    $lines.Add('')
    $counts = ($results | Group-Object Result | Sort-Object Name | ForEach-Object { "$($_.Count) $($_.Name)" }) -join ', '
    $lines.Add(("Results: {0}, in {1:0} s." -f $counts, ((Get-Date) - $started).TotalSeconds))
    $lines.Add('')
    $lines.Add('| Section | Result | Check | Detail |')
    $lines.Add('|---|---|---|---|')
    foreach ($result in $results) { $lines.Add(('| {0} | {1} | {2} | {3} |' -f $result.Section, $result.Result, (& $cell $result.Check), (& $cell $result.Detail))) }

    if ($script:expected) {
        $columns = 'Device', 'Status', 'Online', 'Signed in', 'Up', 'C: free', 'Blue screen', 'Windows', 'Client', 'Restart', 'BitLocker', 'Defender', 'Updates', 'Update scan', 'Policy request', 'Issues'
        $lines.Add('')
        $lines.Add("## What the Health Dashboard should show on $Collection")
        $lines.Add('')
        $lines.Add('Tiles: ' + $script:expected.TileText)
        $lines.Add('')
        $lines.Add('| ' + ($columns -join ' | ') + ' |')
        $lines.Add('|' + (($columns | ForEach-Object { '---' }) -join '|') + '|')
        foreach ($row in $script:expected.Rows) {
            $values = foreach ($column in $columns) { & $cell $row.$column }
            $lines.Add('| ' + ($values -join ' | ') + ' |')
        }
    }
    if ($script:toolCalls) {
        $lines.Add('')
        $lines.Add("## What the client tools answered on $Collection")
        $lines.Add('')
        $lines.Add('| Device | Tool | Answer | Seconds |')
        $lines.Add('|---|---|---|---|')
        foreach ($call in $script:toolCalls | Where-Object State -ne 'Skipped') {
            $text = $call.Text
            if ($call.Summary) { $text += ': ' + $call.Summary }
            $lines.Add(('| {0} | {1} | {2} | {3:0.0} |' -f (& $cell $call.Device), $clientTools[$call.Tool], (& $cell $text), $call.Seconds))
        }
    }
    [IO.File]::WriteAllLines($file, $lines, (New-Object Text.UTF8Encoding($false)))
    $file
}

# --- Run ------------------------------------------------------------------------------------------------------------------

Write-Host "Layer8 $version regression checks, $($started.ToString('g'))" -ForegroundColor Cyan
New-Item -ItemType Directory -Path $work | Out-Null
$report = $null
try {
    # The Tools section's 32-bit job, started now so its slowest device overlaps the sections before it. A problem
    # starting it is reported in that section.
    if ($Skip -notcontains 'Tools' -and $Skip -notcontains 'Devices') { try { Start-ToolJob } catch { } }
    foreach ($name in 'Build', 'Menus', 'Security', 'Installed', 'Customize', 'Library', 'Settings', 'Devices', 'Tools', 'ADCleanup', 'Deployments', 'DashboardNext', 'InstallMany', 'Log', 'Changes') {
        $section = $name
        Write-Host ''
        Write-Host $name -ForegroundColor Cyan
        if ($name -eq 'Log' -and -not $sinceGiven) { Add-Result SKIP 'Log' 'runs with -Since, after the console steps'; continue }
        if ($Skip -contains $name) { Add-Result SKIP $name 'skipped'; continue }
        try { & "Test-$name" }
        catch { Add-Result FAIL 'The section stopped' ("script error at line {0}: {1}" -f $_.InvocationInfo.ScriptLineNumber, $_.Exception.Message) }
    }
}
finally {
    # A job the Tools section didn't collect (it stopped, or was skipped after the start).
    if ($toolJob) { Remove-Job -Job $toolJob.Job -Force -ErrorAction SilentlyContinue }
    Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
    $section = 'Run'
    $report = Write-Report
}

$failures = @($results | Where-Object Result -eq 'FAIL').Count
Write-Host ''
Write-Host ("{0}, in {1:0} s" -f (($results | Group-Object Result | Sort-Object Name | ForEach-Object { "$($_.Count) $($_.Name)" }) -join ', '), ((Get-Date) - $started).TotalSeconds) -ForegroundColor Cyan
Write-Host "Report: $report"
if (-not $sinceGiven) {
    Write-Host ''
    Write-Host 'After the console steps in docs\REGRESSION.md, run:'
    Write-Host ("  .\tools\Test-Layer8Regression.ps1 -Since '{0:yyyy-MM-dd HH:mm:ss}'" -f $started)
}
exit $failures
