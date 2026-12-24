<#
.SYNOPSIS
    Checks New-ScanPlan.ps1 with made-up scans and a made-up site. No site, no scanner, nothing real.

.DESCRIPTION
    Writes the same scan the way Nessus, Tenable Vulnerability Management and Security Center write it, and a CSV per
    SMS Provider class with devices in every situation: fixed since, failing, waiting, not targeted, own copy, no
    client. Runs the plan on each and checks every device's answer against the one worked out by hand below. Then a
    second week, files with something wrong, and (with -Scale) a big site.

.PARAMETER Scale
    Also time a scan of this many devices, e.g. 25000.

.PARAMETER Script
    Another copy of New-ScanPlan.ps1 to check, e.g. the unbranded pack's.

.PARAMETER Keep
    Leave the folder with the scans and plans, and say where it is.
#>
[CmdletBinding()]
param([int]$Scale, [switch]$Keep, [string]$Script)
$ErrorActionPreference = 'Stop'
if (-not $Script) { $Script = Join-Path (Split-Path $PSScriptRoot -Parent) 'New-ScanPlan.ps1' }
$root = Join-Path ([System.IO.Path]::GetTempPath()) ('scanplan-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$siteDir = Join-Path $root 'site'
$null = New-Item -ItemType Directory -Path $siteDir -Force
$script:passed = 0; $script:failed = 0
function Check([bool]$Ok, [string]$What) {
    if ($Ok) { $script:passed++; Write-Host "PASS  $What" -ForegroundColor Green } else { $script:failed++; Write-Host "FAIL  $What" -ForegroundColor Red }
}
function Write-Class([string]$Name, [object[]]$Rows) { $Rows | Export-Csv -LiteralPath (Join-Path $siteDir "$Name.csv") -NoTypeInformation -Encoding UTF8 }
function Row([string]$Keys, [object[]]$Values) { $o = [ordered]@{}; $i = 0; foreach ($k in $Keys -split ' ') { $o[$k] = $Values[$i++] }; [pscustomobject]$o }

# --- The site ---------------------------------------------------------------------------------------------------
$devices = @(
    # id, name, client, active, build
    @(1, 'PC001', 1, 1, '10.0.26100.7462'), @(2, 'PC002', 1, 1, '10.0.26100.7171'), @(3, 'PC003', 1, 1, '10.0.26200.7171'), @(4, 'PC004', 1, 1, '10.0.26200.7462'),
    @(5, 'PC005', 1, 0, '10.0.19045.6000'), @(6, 'PC006', 0, 0, ''), @(8, 'PC008', 1, 1, '10.0.26100.7462'), @(9, 'PC009', 1, 1, '10.0.26100.7462'),
    @(10, 'PC010', 1, 1, '10.0.26100.7462'), @(11, 'PC011', 1, 1, '10.0.26100.7462'), @(12, 'PC012', 1, 1, '10.0.26100.7462'),
    @(13, 'PC003', 0, 0, ''), @(14, 'ACCOUNTING-FRON', 1, 1, '10.0.26100.7462'))
Write-Class 'SMS_CombinedDeviceResources' ($devices | ForEach-Object { Row 'ResourceID Name IsClient ClientActiveStatus LastActiveTime' @($_[0], $_[1], $_[2], $_[3], '20261220101500.000000+***') })
Write-Class 'SMS_R_System' ($devices | Where-Object { $_[4] } | ForEach-Object { Row 'ResourceID BuildExt' @($_[0], $_[4]) })
$arp = @()
foreach ($id in 1, 2, 3, 5, 10, 11, 12) { $arp += , @($id, 'Google Chrome', '142.0.7444.176') }
$arp += , @(4, 'Google Chrome', '143.0.7499.110')
$arp += , @(1, 'Mozilla Firefox (x64 en-US)', '145.0.1')
$arp += , @(2, 'Mozilla Firefox 140.5.0 ESR (x64 en-US)', '140.5.0')
$arp += , @(3, 'Mozilla Firefox 115.31.0 ESR (x64 en-US)', '115.31.0')
$arp += , @(3, 'Microsoft .NET Runtime - 8.0.20 (x64)', '64.80.5316')
$arp += , @(3, 'Microsoft .NET Runtime - 9.0.11 (x64)', '72.44.5000')
$arp += , @(4, 'Microsoft Windows Desktop Runtime - 8.0.22 (x64)', '64.88.1')
$arp += , @(1, 'Java 8 Update 461 (64-bit)', '8.0.4610.11')
$arp += , @(2, 'Java 8 Update 471 (64-bit)', '8.0.4710.9')
$arp += , @(3, 'Contoso Viewer 4.1', '4.1.0')
$arp += , @(4, 'Contoso Viewer 4.2', '4.2.1')
$arp += , @(1, '7-Zip 24.09 (x64)', '24.09')
Write-Class 'SMS_G_System_ADD_REMOVE_PROGRAMS_64' ($arp | ForEach-Object { Row 'ResourceID DisplayName Version' $_ })
$app = 'ScopeId_X/Application_'
Write-Class 'SMS_ApplicationLatest' @(
    (Row 'LocalizedDisplayName SoftwareVersion ModelName IsDeployed IsExpired IsSuperseded' @('Google Chrome', '143.0.7499.110', "${app}1", 'True', 'False', 'False'))
    (Row 'LocalizedDisplayName SoftwareVersion ModelName IsDeployed IsExpired IsSuperseded' @('Google Chrome 150 (retired)', '150.0.1.1', "${app}2", 'True', 'True', 'False'))
    (Row 'LocalizedDisplayName SoftwareVersion ModelName IsDeployed IsExpired IsSuperseded' @('Mozilla Firefox', '145.0.1', "${app}3", 'True', 'False', 'False'))
    (Row 'LocalizedDisplayName SoftwareVersion ModelName IsDeployed IsExpired IsSuperseded' @('Microsoft .NET 9 Runtime', '9.0.12', "${app}4", 'False', 'False', 'False'))
    (Row 'LocalizedDisplayName SoftwareVersion ModelName IsDeployed IsExpired IsSuperseded' @('Firefox ESR 140', '', "${app}5", 'False', 'False', 'False')))
Write-Class 'SMS_Package' @((Row 'Name Version PackageID' @('Contoso Viewer', '4.2.1', 'ABC00001')))
Write-Class 'SMS_SoftwareUpdate' @(
    (Row 'LocalizedDisplayName ArticleID IsDeployed IsExpired IsSuperseded CI_UniqueID' @('7-Zip 25.01 (x64)', '', 'False', 'False', 'False', 'u1'))
    (Row 'LocalizedDisplayName ArticleID IsDeployed IsExpired IsSuperseded CI_UniqueID' @('2026-12 Cumulative Update for Windows 11 (KB5072033)', '5072033', 'True', 'False', 'False', 'u2')))
$dep = 'AssignmentID ModelName CollectionID CollectionName DeploymentIntent DesiredConfigType FeatureType'
Write-Class 'SMS_DeploymentSummary' @((Row $dep @(101, "${app}1", 'ABC00010', 'Chrome required', 1, 1, 1)), (Row $dep @(102, "${app}1", 'ABC00011', 'Chrome available', 2, 1, 1)), (Row $dep @(103, "${app}1", 'ABC00012', 'Chrome removal', 1, 2, 1)))
Write-Class 'SMS_FullCollectionMembership' (@(1, 2, 10, 12 | ForEach-Object { Row 'ResourceID CollectionID ResourceType' @($_, 'ABC00010', 5) }) + (Row 'ResourceID CollectionID ResourceType' @(11, 'ABC00011', 5)) + (Row 'ResourceID CollectionID ResourceType' @(3, 'ABC00012', 5)))
Write-Class 'SMS_AppDeploymentAssetDetails' @(@(1, 5), @(1, 2), @(10, 1), @(12, 3) | ForEach-Object { Row 'MachineID AppStatusType AssignmentID' @($_[0], $_[1], 101) })
# The error arrives signed from some sites: 0x80070643 is -2147023293.
Write-Class 'SMS_AppDeploymentErrorAssetDetails' @((Row 'MachineID ErrorCode AssignmentID' @(1, '-2147023293', 101)))

# --- The scan -----------------------------------------------------------------------------------------------------
$script:findings = @()
function Found([string]$Name, [string]$Severity, [string]$Cves, [string]$Solution, [string[]]$On, [string]$Output, [string]$State = 'Active') {
    foreach ($d in $On) { $script:findings += [pscustomobject]@{ Name = $Name; Severity = $Severity; Cves = $Cves; Solution = $Solution; Device = $d; Output = $Output; State = $State } }
}
function Out([string]$Path, [string]$Has, [string]$Needs) { "`n  Path              : $Path`n  Installed version : $Has`n  Fixed version     : $Needs`n" }
$pf = 'C:\Program Files\Google\Chrome\Application'
$old = 'PC001', 'PC002', 'PC003', 'PC004', 'PC005', 'PC006', 'PC007', 'PC009', 'PC010', 'PC011', 'PC012'
Found 'Google Chrome < 142.0.7444.200 Multiple Vulnerabilities' 'High' 'CVE-2025-13223' 'Upgrade to Google Chrome version 142.0.7444.200 or later.' $old (Out $pf '142.0.7444.176' '142.0.7444.200')
Found 'Google Chrome < 143.0.7499.109 Multiple Vulnerabilities' 'Critical' 'CVE-2025-14174 CVE-2025-14372' 'Upgrade to Google Chrome version 143.0.7499.109 or later.' $old (Out $pf '142.0.7444.176' '143.0.7499.109')
Found 'Google Chrome < 143.0.7499.109 Multiple Vulnerabilities' 'Critical' 'CVE-2025-14174' '' @('PC008') (Out 'C:\Users\someone\AppData\Local\Google\Chrome\Application' '142.0.7444.176' '143.0.7499.109')
Found 'Mozilla Firefox < 146.0' 'High' 'CVE-2025-99001' '' @('PC001') (Out 'C:\Program Files\Mozilla Firefox' '145.0.1' '146.0')
Found 'Mozilla Firefox ESR < 115.31 / 140.6' 'High' 'CVE-2025-99002' '' @('PC002') (Out 'C:\Program Files\Mozilla Firefox' '140.5.0' '115.31 / 140.6')
Found 'Mozilla Firefox ESR < 115.31 / 140.6' 'High' 'CVE-2025-99002' '' @('PC003') (Out 'C:\Program Files\Mozilla Firefox' '115.30.0' '115.31 / 140.6')
Found 'Security Update for Microsoft .NET Core (October 2025)' 'Critical' 'CVE-2025-55315' '' @('PC003', 'PC004') "`n  Path              : C:\Program Files\dotnet\`n  Installed version : 8.0.20`n  Fixed version     : 8.0.22`n"
Found 'Oracle Java SE Multiple Vulnerabilities (October 2025 CPU)' 'High' 'CVE-2025-99003' '' @('PC001', 'PC002') (Out 'C:\Program Files\Java\jre1.8.0_461\' '8.0.461' 'Upgrade to a version greater than 8.0.461')
Found 'KB5072033: Windows 11 24H2 / 25H2 Security Update (December 2025)' 'Critical' 'CVE-2025-62221' 'Apply Security Update 5072033' @('PC003', 'PC004') "`nThe remote host is missing one of the following rollup KBs :`n  - 5072033`n`n  - C:\WINDOWS\system32\ntoskrnl.exe has not been patched.`n    Remote version : 10.0.26100.7171`n    Should be      : 10.0.26100.7462`n"
Found 'KB5072033: Windows 11 24H2 / 25H2 Security Update (December 2025)' 'Critical' 'CVE-2025-62221' 'Apply Security Update 5072033' @('PC001', 'PC002') ''
Found 'Contoso Viewer < 4.2.1 Multiple Vulnerabilities' 'Medium' 'CVE-2025-99004' 'Upgrade to Contoso Viewer 4.2.1 or later.' @('PC003', 'PC004') ''
Found '7-Zip < 25.01' 'Low' 'CVE-2025-55188' '' @('PC001') ''
Found 'Adobe Flash Player Unsupported Version Detection' 'Critical' '' 'Remove Flash Player.' @('PC009') ''
Found 'Frobnicator 2.x SEoL' 'Critical' '' 'Upgrade to a supported version.' @('PC009') ''
Found 'SMB Signing not required' 'Medium' '' 'Enforce message signing in the host''s configuration.' @('PC001', 'accounting-frontdesk.corp.example', 'CORP\PC002', '10.1.2.3') ''
Found '=Odd "finding", with everything' 'Low' '' "Change the thing. Then`nthe other thing." @('PC001') "one`n""two"", three"
Found 'Host Fully Qualified Domain Name (FQDN) Resolution' 'Info' '' '' $old ''
Found 'Wireshark 4.4.x < 4.4.9' 'High' 'CVE-2025-99005' '' @('PC001') '' 'Fixed'

function Write-Scan([string]$Path, [string]$Layout, [object[]]$Rows) {
    $out = foreach ($f in $Rows) {
        $ip = '10.0.0.' + ([int]($f.Device -replace '\D', '0') % 250)
        $isIp = $f.Device -match '^\d+\.'
        if ($isIp) { $ip = $f.Device }
        switch ($Layout) {
            # Nessus: a row per CVE, "None" for information, no state.
            'Nessus' {
                if ($f.State -eq 'Fixed') { continue }
                $sev = $f.Severity -replace 'Info', 'None'
                foreach ($cve in $(if ($f.Cves) { $f.Cves -split ' ' } else { '' })) {
                    Row 'Plugin_ID CVE CVSS Risk Host Protocol Port Name Synopsis Description Solution See_Also Plugin_Output' @('1', $cve, '8.8', $sev, $f.Device, 'tcp', '445', $f.Name, 's', "d, with`r`na line break", $f.Solution, '', $f.Output)
                }
            }
            'Tenable' {
                Row 'asset.name asset.fqdn asset.display_ipv4_address definition.id definition.name definition.cve definition.solution output severity state last_seen' @($(if ($isIp) { '' } else { $f.Device }), '', $ip, '1', $f.Name, ($f.Cves -replace ' ', ','), $f.Solution, $f.Output, $f.Severity.ToLower(), $f.State.ToUpper(), '2026-12-20T04:00:00Z')
            }
            'SecurityCenter' {
                if ($f.State -eq 'Fixed') { continue }
                $net = if ($isIp) { '' } else { 'CORP\' + ($f.Device -replace '^CORP\\') }
                Row 'Plugin Plugin_Name Family Severity IP_Address DNS_Name NetBIOS_Name Plugin_Text Steps_to_Remediate CVE' @('1', $f.Name, 'Windows', $f.Severity, $ip, ($f.Device.ToLower() -replace '^corp\\'), $net, $f.Output, $f.Solution, ($f.Cves -replace ' ', ','))
            }
        }
    }
    $lines = @($out | ConvertTo-Csv -NoTypeInformation)
    $lines[0] = $lines[0].Replace('_', ' ').Replace('last seen', 'last_seen').Replace('ipv4 address', 'ipv4_address').Replace('display ipv4', 'display_ipv4')
    [System.IO.File]::WriteAllLines($Path, $lines)
}
function Invoke-Plan([string]$Csv, [string]$OutDir) {
    & $script -Csv $Csv -SiteData $siteDir -OutDir $OutDir -NoOpen 6>&1 | Out-String
}
function Get-LastPlan([string]$OutDir) {
    $dir = Get-ChildItem -LiteralPath $OutDir -Directory | Sort-Object Name | Select-Object -Last 1
    [pscustomobject]@{ Dir = $dir.FullName; Plan = @(Import-Csv -LiteralPath (Join-Path $dir.FullName 'plan.csv')); Devices = @(Import-Csv -LiteralPath (Join-Path $dir.FullName 'devices.csv')); Page = [System.IO.File]::ReadAllText((Join-Path $dir.FullName 'Scan action plan.html')) }
}

# What every device should come out as, worked out by hand from the data above.
$answers = [ordered]@{
    'Google Chrome'               = 'PC001=Install failed;PC002=Deployed, not installed yet;PC003=Needs it;PC004=Looks fixed;PC005=Client stopped reporting;PC006=No client;PC007=Not in ConfigMgr;PC008=In somebody''s own profile;PC009=Not in inventory;PC010=Reports it installed;PC011=Needs it;PC012=Install failed'
    'Mozilla Firefox'             = 'PC001=Needs it'
    'Mozilla Firefox ESR 140'     = 'PC002=Needs it'
    'Mozilla Firefox ESR 115'     = 'PC003=Looks fixed'
    'Microsoft .NET 8'            = 'PC003=Needs it;PC004=Looks fixed'
    'Oracle Java 8'               = 'PC001=Needs it;PC002=Looks fixed'
    'Windows updates'             = 'PC001=Looks fixed;PC002=Needs it;PC003=Needs it;PC004=Looks fixed'
    'Contoso Viewer'              = 'PC003=Needs it;PC004=Looks fixed'
    '7-Zip'                       = 'PC001=Needs it'
    'Adobe Flash Player'          = 'PC009=Needs it'
    'Frobnicator, no longer supported' = 'PC009=Needs it'
    'SMB signing not required'    = '10.1.2.3=Not in ConfigMgr;ACCOUNTING-FRON=Needs it;PC001=Needs it;PC002=Needs it'
    '''=Odd "finding", with everything' = 'PC001=Needs it'
}
$actions = @{
    'Google Chrome' = 'Deploy|Retry'; 'Mozilla Firefox' = 'Package it'; 'Mozilla Firefox ESR 140' = 'Package it'; 'Mozilla Firefox ESR 115' = 'Looks fixed'; 'Microsoft .NET 8' = 'Package it'
    'Oracle Java 8' = 'Package it'; 'Windows updates' = 'Windows update'; 'Contoso Viewer' = 'Deploy'; '7-Zip' = 'Deploy'; 'Adobe Flash Player' = 'Replace it'
    'Frobnicator, no longer supported' = 'Replace it'; 'SMB signing not required' = 'Setting'; '''=Odd "finding", with everything' = 'Setting'
}
try {
    foreach ($layout in 'Nessus', 'Tenable', 'SecurityCenter') {
        $csv = Join-Path $root "$layout.csv"
        Write-Scan $csv $layout $script:findings
        $said = Invoke-Plan $csv (Join-Path $root "out-$layout")
        $got = Get-LastPlan (Join-Path $root "out-$layout")
        $wrong = @()
        foreach ($fix in $answers.Keys) {
            $is = (@($got.Devices | Where-Object { $_.Fix -eq $fix } | Sort-Object Device | ForEach-Object { "$($_.Device)=$($_.State)" }) -join ';')
            if ($is -cne $answers[$fix]) { $wrong += "$fix`n        want $($answers[$fix])`n        got  $is" }
            $row = @($got.Plan | Where-Object { $_.Fix -eq $fix })
            if ($row.Count -ne 1 -or $row[0].Action -notmatch "^($($actions[$fix]))$") { $wrong += "$fix action: $($row.Action)" }
        }
        $extra = @($got.Plan | Where-Object { -not $answers.Contains($_.Fix) } | ForEach-Object { $_.Fix })
        if ($extra) { $wrong += "not expected: $($extra -join ', ')" }
        Check (-not $wrong) "$layout`: $($answers.Count) fixes, every device and action as worked out by hand"
        $wrong | ForEach-Object { Write-Host "      $_" }
    }
    $c = $got.Plan[0]
    Check ($c.Fix -match 'Chrome|Windows' -and $got.Plan[1].Fix -match 'Chrome|Windows|NET') 'known exploited and past date come first'
    Check ((@($got.Plan | Where-Object { $_.Fix -eq 'Mozilla Firefox ESR 115' }).Number) -eq $got.Plan.Count) 'a fix with nothing left open comes last'
    $c = $got.Plan | Where-Object { $_.Fix -eq 'Google Chrome' }
    Check ($c.Version -eq '143.0.7499.109' -and $c.'Known exploited' -eq 'Yes' -and $c.'Past date' -eq 'Yes') 'two Chrome findings are one fix to the higher version, known exploited, past its date'
    Check ($c.'What to do' -match '1 with 0x80070643 \(The installer failed \(MSI error 1603\)\)' -and $c.'What to do' -match 'requirements not met') 'failures say why'
    Check ($c.'What to do' -match "Deploy the application 'Google Chrome' \(143\.0\.7499\.110\) to 2 devices\. 1 of them has it only as Available") 'says what to deploy, and that Available is not enough'
    $f = $got.Plan | Where-Object { $_.Fix -eq 'Mozilla Firefox' }
    Check ($f.'What to do' -match "newest in ConfigMgr is the application 'Mozilla Firefox' \(145\.0\.1\)") 'an application that is too old is named'
    Check (($got.Plan | Where-Object { $_.Fix -eq 'Mozilla Firefox ESR 140' }).'What to do' -match "doesn't give its full version") 'an application with no full version is left to a person'
    Check (($got.Plan | Where-Object { $_.Fix -eq 'Microsoft .NET 8' }).'What to do' -notmatch '\.NET 9') '.NET 9 is not offered for .NET 8'
    Check (($got.Plan | Where-Object { $_.Fix -eq 'Oracle Java 8' }).Version -eq 'newer than 8.0.461') '"greater than" is kept'
    $list = @(Get-ChildItem -LiteralPath (Join-Path $got.Dir 'Device lists') -Filter '*Google Chrome - deploy.txt')
    Check ($list.Count -eq 1 -and (([System.IO.File]::ReadAllLines($list[0].FullName)) -join ',') -eq 'PC003,PC011') 'the deploy list has exactly the devices to deploy to'
    $links = [regex]::Matches($got.Page, 'href="Device%20lists/([^"]+)"') | ForEach-Object { [uri]::UnescapeDataString($_.Groups[1].Value) }
    Check (-not @($links | Where-Object { -not (Test-Path -LiteralPath (Join-Path (Join-Path $got.Dir 'Device lists') $_)) })) "every list link on the page works ($(@($links).Count))"
    Check ($got.Page -notmatch 'https?://' -and $got.Page.Contains('=Odd &quot;finding&quot;')) 'the page loads nothing from outside, and scan text is escaped'

    # A second week: Firefox is gone, PC011 has Chrome fixed, PC002 now has 7-Zip.
    $weekly = Join-Path $root 'weekly'; $weeklyOut = Join-Path $root 'weekly-out'
    $null = New-Item -ItemType Directory -Path $weekly
    $one = Join-Path $weekly 'scan 1.csv'; $two = Join-Path $weekly 'scan 2.csv'
    Write-Scan $one 'Tenable' $script:findings
    (Get-Item -LiteralPath $one).LastWriteTime = (Get-Date).AddDays(-20)
    $said = Invoke-Plan $weekly $weeklyOut
    Check ($said -match 'is 20 days old') 'an old file is called out'
    Start-Sleep -Milliseconds 1100
    $next = @($script:findings | Where-Object { $_.Name -ne 'Mozilla Firefox < 146.0' -and -not ($_.Name -like 'Google Chrome*' -and $_.Device -eq 'PC011') })
    $script:findings = @(); Found '7-Zip < 25.01' 'Low' 'CVE-2025-55188' '' @('PC002') ''
    Write-Scan $two 'Tenable' ($next + $script:findings)
    $said = Invoke-Plan $weekly $weeklyOut
    $got = Get-LastPlan $weeklyOut
    $z = $got.Plan | Where-Object { $_.Fix -eq '7-Zip' }; $c = $got.Plan | Where-Object { $_.Fix -eq 'Google Chrome' }
    Check ($z.New -eq '1' -and $z.'Still open' -eq '1' -and $c.Gone -eq '1' -and $c.New -eq '0' -and $got.Page -match '1 new, 2 gone') 'the newest file is taken and compared with last week: new, still open, gone'
    Check ($got.Page -match 'Gone since the last scan</h2><p>Mozilla Firefox \(1 device\)') 'a fix that is gone altogether is listed'
    Check (@($got.Devices | Where-Object { $_.'New this time' -eq 'Yes' }).Count -eq 1) 'the new device is marked'
    Start-Sleep -Milliseconds 1100
    $said = Invoke-Plan $weekly $weeklyOut
    $z = (Get-LastPlan $weeklyOut).Plan | Where-Object { $_.Fix -eq '7-Zip' }
    Check ($z.New -eq '1') 'running twice on one file still compares with the week before'

    $three = Join-Path $weekly 'scan 3.csv'
    Start-Sleep -Milliseconds 1100
    [System.IO.File]::WriteAllText($three, "Host,Name,Risk`nPC001,Host name,None`n")
    $said = Invoke-Plan $weekly $weeklyOut
    $got = Get-LastPlan $weeklyOut
    Check ($said -match 'Nothing left to fix' -and -not $got.Plan -and $got.Page -match '0 new, \d+ gone') 'a clean scan makes an empty plan, with everything gone'

    # Files with something wrong.
    $odd = Join-Path $root 'odd.csv'
    function Fails([string]$Text, [string]$Want, [string]$What, [hashtable]$More = @{}) {
        [System.IO.File]::WriteAllText($odd, $Text)
        $said = ''
        try { $said = & $script -Csv $odd -SiteData $siteDir -OutDir (Join-Path $root 'odd-out') -NoOpen @More 6>&1 | Out-String; $said += 'NO ERROR' } catch { $said = "$_" ; $script:shown = $said }
        Check ($said -match $Want) $What
    }
    Fails '' "Can't make a plan" 'an empty file is refused'
    Fails "Where,Name`nPC001,7-Zip < 25.01`n" "Can't make a plan" 'no device column is refused'
    Fails "Where,Name`nPC001,7-Zip < 25.01`n" 'NO ERROR' '-HostColumn names the device column' @{ HostColumn = 'Where' }
    Fails "Host,Colour`nPC001,Red`n" "Can't make a plan" 'no finding column is refused'
    Fails "Export of today`n`nHost;Name;Severity`nPC001;7-Zip < 25.01;4`n;x;3`n" '1 rows have no device' 'semicolons, a title line and a row with no device'
    Fails "`"Host`",`"CVE`"`r`n`"PC001`",`"CVE-2025-14174`"`r`n" 'NO ERROR' 'only a CVE column'

    if ($Scale) {
        $rand = New-Object System.Random 7
        $w = New-Object System.IO.StreamWriter (Join-Path $root 'big.csv')
        $w.WriteLine('"Host","Name","Risk","CVE","Solution","Plugin Output"')
        $d = New-Object System.IO.StreamWriter (Join-Path $siteDir 'SMS_CombinedDeviceResources.csv'); $d.WriteLine('ResourceID,Name,IsClient,ClientActiveStatus,LastActiveTime')
        $r = New-Object System.IO.StreamWriter (Join-Path $siteDir 'SMS_R_System.csv'); $r.WriteLine('ResourceID,BuildExt')
        $g = New-Object System.IO.StreamWriter (Join-Path $siteDir 'SMS_G_System_ADD_REMOVE_PROGRAMS_64.csv'); $g.WriteLine('ResourceID,DisplayName,Version')
        $m = New-Object System.IO.StreamWriter (Join-Path $siteDir 'SMS_FullCollectionMembership.csv'); $m.WriteLine('ResourceID,CollectionID,ResourceType')
        $long = 'The remote host is affected. ' * 20
        for ($i = 1; $i -le $Scale; $i++) {
            $name = 'WS{0:00000}' -f $i
            $d.WriteLine("$i,$name,1,$(if ($i % 9) { 1 } else { 0 }),20261220101500.000000+***"); $r.WriteLine("$i,10.0.26100.$(7000 + $rand.Next(600))")
            $g.WriteLine("$i,Google Chrome,14$($rand.Next(1, 4)).0.7499.110"); $m.WriteLine("$i,ABC00010,5")
            for ($v = 0; $v -lt 3; $v++) { foreach ($cve in 1..3) { $w.WriteLine("`"$name`",`"Google Chrome < 14$($v + 1).0.7499.109 Multiple Vulnerabilities`",`"High`",`"CVE-2026-$(1000 + $v * 10 + $cve)`",`"$long`",`"`n  Path              : C:\Program Files\Google\Chrome\Application`n  Installed version : 140.0.1.1`n  Fixed version     : 14$($v + 1).0.7499.109`n`"") } }
            $w.WriteLine("`"$name`",`"KB5072033: Windows 11 Security Update`",`"Critical`",`"CVE-2025-62221`",`"$long`",`"`n    Remote version : 10.0.26100.7171`n    Should be      : 10.0.26100.7462`n`"")
            for ($v = 0; $v -lt 10; $v++) { $w.WriteLine("`"$name`",`"Program $($rand.Next(150)) Tool < $($v + 1).2.3`",`"Medium`",`"`",`"$long`",`"`"") }
        }
        $w, $d, $r, $g, $m | ForEach-Object { $_.Dispose() }
        $size = (Get-Item -LiteralPath (Join-Path $root 'big.csv')).Length / 1MB
        $t = [System.Diagnostics.Stopwatch]::StartNew()
        $said = Invoke-Plan (Join-Path $root 'big.csv') (Join-Path $root 'big-out')
        Write-Host $said
        Check ($t.Elapsed.TotalSeconds -lt 180) ("{0:N0} devices, {1:N0} MB scan: {2:N0} s" -f $Scale, $size, $t.Elapsed.TotalSeconds)
    }
}
finally {
    if ($Keep) { Write-Host "Kept: $root" } else { Remove-Item -LiteralPath $root -Recurse -Force }
}
Write-Host "$($script:passed) PASS, $($script:failed) FAIL"
exit $(if ($script:failed) { 1 } else { 0 })
