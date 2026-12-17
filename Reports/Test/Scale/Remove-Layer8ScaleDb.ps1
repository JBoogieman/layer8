<#
.SYNOPSIS
    Lab only: deletes the fake large-site database made by New-Layer8ScaleDb.ps1. Undo for that script.

.DESCRIPTION
    Drops the database only if it carries the Layer8Scale mark New-Layer8ScaleDb.ps1 puts on it, so it can't
    remove anything else. Asks y/n first.

.EXAMPLE
    .\Reports\Test\Scale\Remove-Layer8ScaleDb.ps1 -SqlServer cm01
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$SqlServer,
    [ValidatePattern('^[A-Za-z][A-Za-z0-9_]{0,63}$')][string]$Database = 'Layer8Scale'
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2.0
if ($Database -like 'CM_*') { throw "Refusing $($Database): that looks like a ConfigMgr site database." }

function Invoke-Sql([string]$Db, [string]$Sql, [hashtable]$Params = @{}) {
    $b = New-Object System.Data.SqlClient.SqlConnectionStringBuilder
    $b['Data Source'] = $SqlServer; $b['Initial Catalog'] = $Db; $b['Integrated Security'] = $true; $b['Application Name'] = 'Layer8 scale test'
    $c = New-Object System.Data.SqlClient.SqlConnection $b.ConnectionString
    $c.Open()
    try {
        $cmd = $c.CreateCommand(); $cmd.CommandTimeout = 600; $cmd.CommandText = $Sql
        foreach ($k in $Params.Keys) { $null = $cmd.Parameters.AddWithValue($k, $Params[$k]) }
        $t = New-Object System.Data.DataTable; $t.Load($cmd.ExecuteReader()); ,$t
    } finally { $c.Close() }
}

if (-not (Invoke-Sql master 'SELECT COUNT(*) AS n FROM sys.databases WHERE name = @db' @{ '@db' = $Database }).Rows[0].n) {
    Write-Host "$Database isn't there. Nothing to remove." -ForegroundColor Green; return
}
if (-not (Invoke-Sql $Database "SELECT COUNT(*) AS n FROM sys.extended_properties WHERE class = 0 AND name = 'Layer8Scale'").Rows[0].n) {
    throw "$Database wasn't made by New-Layer8ScaleDb.ps1. Refusing to delete it."
}
Write-Host "Will delete database $Database on $SqlServer (fake test data only)." -ForegroundColor Yellow
if ((Read-Host 'Go ahead? y/n') -ne 'y') { Write-Host 'Nothing changed.'; return }
$null = Invoke-Sql master "ALTER DATABASE [$Database] SET SINGLE_USER WITH ROLLBACK IMMEDIATE; DROP DATABASE [$Database];"
Write-Host "Deleted $Database." -ForegroundColor Green
