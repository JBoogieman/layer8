<#
.SYNOPSIS
    Lists the real columns of the ConfigMgr functions and views the reports use, from the site database's own catalog.

.DESCRIPTION
    So no query is written against a guessed column name. Writes Reports\Test\Results\Schema-<time>.md with:
      - every fn_rbac_* function in the database (names only),
      - the columns and types of each function in -Names (or the default list below),
      - how many rows each returns with @UserSIDs = 'disabled' (a count only, to see which inventory classes
        hold data at this site),
      - v_CH_Settings' columns, and every view or function whose name mentions servicing.
    No device data is written. Read-only: catalog queries and COUNT(*) only.

.PARAMETER SqlServer
    The site database server.

.PARAMETER Database
    The site database (CM_<site>).

.EXAMPLE
    .\Reports\Test\Get-Layer8SchemaFacts.ps1 -SqlServer cm01 -Database CM_LAB
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$SqlServer,
    [Parameter(Mandatory)][string]$Database,
    [string[]]$Names = @(
        'fn_rbac_R_System', 'fn_rbac_R_System_Valid', 'fn_rbac_CH_ClientSummary', 'fn_rbac_ClientHealthState',
        'fn_rbac_UpdateComplianceStatus', 'fn_rbac_UpdateInfo', 'fn_rbac_UpdateCIs',
        'fn_rbac_GS_OPERATING_SYSTEM', 'fn_rbac_GS_COMPUTER_SYSTEM', 'fn_rbac_GS_COMPUTER_SYSTEM_PRODUCT',
        'fn_rbac_GS_PC_BIOS', 'fn_rbac_GS_SYSTEM_ENCLOSURE', 'fn_rbac_GS_LOGICAL_DISK', 'fn_rbac_GS_DISK',
        'fn_rbac_GS_ENCRYPTABLE_VOLUME', 'fn_rbac_GS_BITLOCKER_DETAILS', 'fn_rbac_GS_TPM', 'fn_rbac_GS_FIRMWARE',
        'fn_rbac_GS_WORKSTATION_STATUS', 'fn_rbac_GS_SYSTEM_CONSOLE_USAGE', 'fn_rbac_GS_SYSTEM_CONSOLE_USER',
        'fn_rbac_UserMachineRelationship', 'fn_rbac_GS_BATTERY', 'fn_rbac_Add_Remove_Programs',
        'fn_rbac_FullCollectionMembership', 'fn_rbac_Collection', 'fn_rbac_GetAdminIDsfromUserSIDs'
    )
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2.0

$b = New-Object System.Data.SqlClient.SqlConnectionStringBuilder
$b['Data Source'] = $SqlServer; $b['Initial Catalog'] = $Database; $b['Integrated Security'] = $true
$b['Application Name'] = 'Layer8 schema facts'; $b['ApplicationIntent'] = 'ReadOnly'
$conn = New-Object System.Data.SqlClient.SqlConnection $b.ConnectionString
$conn.Open()
function Q([string]$Sql, [hashtable]$P = @{}) {
    $cmd = $conn.CreateCommand(); $cmd.CommandTimeout = 300; $cmd.CommandText = $Sql
    foreach ($k in $P.Keys) { $null = $cmd.Parameters.AddWithValue($k, $P[$k]) }
    $t = New-Object System.Data.DataTable; $t.Load($cmd.ExecuteReader()); ,$t
}

$md = New-Object System.Collections.Generic.List[string]
try {
    $ver = (Q "SELECT CAST(SERVERPROPERTY('ProductVersion') AS nvarchar(50)) AS v, (SELECT compatibility_level FROM sys.databases WHERE name = DB_NAME()) AS c").Rows[0]
    $md.Add("# Schema facts, $(Get-Date -Format 'yyyy-MM-dd HH:mm')"); $md.Add('')
    $md.Add("SQL Server $($ver.v), compatibility level $($ver.c). Column names and row counts only; no data."); $md.Add('')

    $all = (Q "SELECT name FROM sys.objects WHERE type IN ('IF','TF','FN') AND name LIKE 'fn[_]rbac[_]%' ORDER BY name").Rows | ForEach-Object { $_.name }
    $md.Add("## All fn_rbac_ functions ($(@($all).Count))"); $md.Add(''); $md.Add((@($all) -join ', ')); $md.Add('')

    $md.Add('## Columns'); $md.Add('')
    foreach ($n in $Names) {
        $type = (Q "SELECT type FROM sys.objects WHERE name = @n" @{ '@n' = $n }).Rows
        if (-not $type.Count) { $md.Add("### $n"); $md.Add(''); $md.Add('**Not in this database.**'); $md.Add(''); Write-Host "missing  $n" -ForegroundColor Yellow; continue }
        $cols = (Q "SELECT c.name AS col, t.name AS typ, c.max_length AS len FROM sys.columns AS c JOIN sys.types AS t ON t.user_type_id = c.user_type_id WHERE c.object_id = OBJECT_ID(@n) ORDER BY c.column_id" @{ '@n' = "dbo.$n" }).Rows
        $count = ''
        if ($type[0].type.Trim() -in 'IF', 'TF') {
            try { $count = (Q "SELECT COUNT(*) AS n FROM dbo.$n('disabled')").Rows[0].n } catch { $count = "count failed: $($_.Exception.Message)" }
        }
        $md.Add("### $n ($count rows)"); $md.Add('')
        $md.Add((@($cols | ForEach-Object { "$($_.col) ($($_.typ))" }) -join ', ')); $md.Add('')
        Write-Host ("ok       {0,-40} {1,4} columns  {2} rows" -f $n, @($cols).Count, $count)
    }

    $md.Add('## v_CH_Settings columns'); $md.Add('')
    $md.Add((@((Q "SELECT c.name FROM sys.columns AS c WHERE c.object_id = OBJECT_ID('dbo.v_CH_Settings') ORDER BY c.column_id").Rows | ForEach-Object { $_.name }) -join ', ')); $md.Add('')

    $md.Add('## Servicing-related views and functions'); $md.Add('')
    foreach ($r in (Q "SELECT name, type FROM sys.objects WHERE type IN ('V','IF','TF') AND (name LIKE '%Servicing%' OR name LIKE '%Lifecycle%') ORDER BY name").Rows) {
        $cols = (Q "SELECT name FROM sys.columns WHERE object_id = OBJECT_ID(@n) ORDER BY column_id" @{ '@n' = "dbo.$($r.name)" }).Rows | ForEach-Object { $_.name }
        $md.Add("- **$($r.name)** ($($r.type.Trim())): $(@($cols) -join ', ')")
    }
} finally { $conn.Close() }

$dir = Join-Path $PSScriptRoot 'Results'
if (-not (Test-Path -LiteralPath $dir)) { $null = New-Item -ItemType Directory -Path $dir }
$out = Join-Path $dir ("Schema-{0}.md" -f (Get-Date -Format 'yyyyMMdd-HHmmss'))
Set-Content -LiteralPath $out -Value $md -Encoding UTF8
Write-Host "Written: $out" -ForegroundColor Green
