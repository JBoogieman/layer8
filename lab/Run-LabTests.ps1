<#
    Runs the report server tests one at a time, asking for the limited user's password once. Read-only on the site.
    Deploy both folders first (steps 3 and 4). Each test runs in its own PowerShell, so no sign-in is mixed up.
    Writes lab-tests-summary.md in -OutDir as it goes; its last line is DONE.
    Usage: powershell -ExecutionPolicy Bypass -File Run-LabTests.ps1 -SiteServer cm01.lab.internal -Repo C:\...\repo -PackRdl C:\...\pack\Reports\Rdl -OutDir C:\...
#>
param(
    [Parameter(Mandatory)][string]$SiteServer,
    [Parameter(Mandatory)][string]$Repo,
    [Parameter(Mandatory)][string]$PackRdl,
    [Parameter(Mandatory)][string]$OutDir,
    [string]$AnalystCollection = 'Layer8 RBAC Test',
    [int[]]$Step,
    [string]$Only   # just these reports (comma separated), after a fix; leaves the console links out
)
$ErrorActionPreference = 'Stop'
$test = Join-Path $Repo 'Reports\Test'
. (Join-Path $Repo 'Reports\Layer8Reports.Common.ps1')
$site = Get-Layer8Site -SiteServer $SiteServer
$coll = Get-WmiObject -ComputerName $site.Provider -Namespace $site.Namespace -Class SMS_Collection -Filter "Name = '$AnalystCollection'"
if (-not $coll) { throw "No collection named $AnalystCollection." }
if (-not (Test-Path -LiteralPath $PackRdl)) { throw "No such folder: $PackRdl" }
$null = New-Item -ItemType Directory -Path $OutDir -Force
$summary = Join-Path $OutDir 'lab-tests-summary.md'

Add-Type -AssemblyName System.DirectoryServices.AccountManagement
$cred = $null
foreach ($try in 1..3) {
    $pw = Read-Host 'Password for LAB\l8analyst' -AsSecureString
    $c = New-Object System.Management.Automation.PSCredential 'LAB\l8analyst', $pw
    $domain = New-Object System.DirectoryServices.AccountManagement.PrincipalContext ([System.DirectoryServices.AccountManagement.ContextType]::Domain), 'LAB'
    if ($domain.ValidateCredentials('l8analyst', $c.GetNetworkCredential().Password)) { $cred = $c; break }
    Write-Host 'That password was not accepted.' -ForegroundColor Yellow
}
if (-not $cred) { throw 'No working password for LAB\l8analyst. Nothing was tested.' }
Write-Host 'Password accepted. That is all this window needs from you; leave it open.' -ForegroundColor Green

$steps = @(
    @{ Name = 'Render, Layer8 folder, you and the limited user'; File = 'Test-Layer8ReportsRender.ps1'; Args = @{}; Cred = 'AnalystCredential' }
    @{ Name = 'Clicks, Layer8 folder, as you'; File = 'Test-Layer8ReportsClicks.ps1'; Args = @{}; Cred = '' }
    @{ Name = 'Clicks, Layer8 folder, as the limited user'; File = 'Test-Layer8ReportsClicks.ps1'; Args = @{ CollectionId = [string]$coll.CollectionID }; Cred = 'Credential' }
    @{ Name = 'Console links'; File = 'Test-Layer8ReportLinks.ps1'; Args = @{}; Cred = '' }
    @{ Name = 'Render, Custom Reports folder, you and the limited user'; File = 'Test-Layer8ReportsRender.ps1'; Args = @{ FolderName = 'Custom Reports' }; Cred = 'AnalystCredential' }
    @{ Name = 'Clicks, Custom Reports folder, as you'; File = 'Test-Layer8ReportsClicks.ps1'; Args = @{ FolderName = 'Custom Reports'; RdlFolder = $PackRdl }; Cred = '' }
)
if ($Only) {
    foreach ($s in $steps) { if ($s.File -like '*Render.ps1') { $s.Args['Only'] = $Only } elseif ($s.File -like '*Clicks.ps1') { $s.Args['Report'] = $Only } }
    $Step = 1, 2, 3, 5, 6
}
Set-Content -LiteralPath $summary -Encoding UTF8 -Value @("# Lab tests, $(Get-Date -Format 'yyyy-MM-dd HH:mm')", '', '| Step | Result | Minutes |', '|---|---|---|')
$bad = 0
for ($i = 0; $i -lt $steps.Count; $i++) {
    if ($Step -and $Step -notcontains ($i + 1)) { continue }
    $s = $steps[$i]
    Write-Host "`n=== $($i + 1) of $($steps.Count): $($s.Name)" -ForegroundColor Cyan
    $clock = [System.Diagnostics.Stopwatch]::StartNew()
    $before = @(Get-ChildItem -LiteralPath (Join-Path $test 'Results') -Filter '*.md' -ErrorAction SilentlyContinue | ForEach-Object { $_.Name })
    $job = Start-Job -ArgumentList (Join-Path $test $s.File), $SiteServer, $s.Args, $s.Cred, $cred -ScriptBlock {
        param($File, $Server, $More, $CredName, $Cred)
        $a = @{ SiteServer = $Server }
        foreach ($k in $More.Keys) { $a[$k] = $More[$k] }
        if ($CredName) { $a[$CredName] = $Cred }
        # Stop: without it a test that crashes only writes its error, and the next line still says 0.
        $ErrorActionPreference = 'Stop'
        $global:LASTEXITCODE = 0
        & $File @a
        "EXIT:$LASTEXITCODE"
    }
    $exit = $null; $why = ''
    try {
        Receive-Job -Job $job -Wait -ErrorAction Continue -ErrorVariable oops | ForEach-Object { if ("$_" -match '^EXIT:(-?\d+)$') { $exit = [int]$Matches[1] } else { $_ } }
        if ($oops) { $why = "$($oops[0])" }
    } catch { $why = $_.Exception.Message }
    if ($job.State -eq 'Failed') { $exit = $null; if (-not $why) { $why = "$($job.ChildJobs[0].JobStateInfo.Reason)" } }
    Remove-Job -Job $job -Force
    # A test that finished leaves a result file with its counts. No file, or not one PASS in it, means nothing was tested.
    $file = Get-ChildItem -LiteralPath (Join-Path $test 'Results') -Filter '*.md' -ErrorAction SilentlyContinue | Where-Object { $before -notcontains $_.Name } | Sort-Object LastWriteTime | Select-Object -Last 1
    $pass = 0
    if ($file -and [System.IO.File]::ReadAllText($file.FullName) -match '(\d+) PASS, \d+ FAIL') { $pass = [int]$Matches[1] }
    $why = $why -replace '[\r\n|]+', ' '
    $result = if ($null -eq $exit) { "STOPPED: $why" } elseif (-not $file) { "STOPPED: no result file. $why" } elseif (-not $pass -and -not $exit) { "STOPPED: nothing was tested. $why" } else { "$pass PASS, $exit FAIL" }
    if ($result -notmatch '^\d+ PASS, 0 FAIL$') { $bad++ }
    Add-Content -LiteralPath $summary -Encoding UTF8 -Value "| $($i + 1). $($s.Name) | $result | $([math]::Round($clock.Elapsed.TotalMinutes, 1)) |"
}
Add-Content -LiteralPath $summary -Encoding UTF8 -Value @('', "Details: the newest files in $(Join-Path $test 'Results').", 'DONE')
Write-Host "`nAll done, $bad step(s) with something to look at. Summary: $summary" -ForegroundColor $(if ($bad) { 'Red' } else { 'Green' })
