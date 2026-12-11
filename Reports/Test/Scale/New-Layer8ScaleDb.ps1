<#
.SYNOPSIS
    Lab only: builds a separate fake "large site" database so the report queries can be timed at 25k or 100k devices.

.DESCRIPTION
    Writing test rows into a real ConfigMgr site database is unsupported, so this makes its own database
    (default Layer8Scale) next to it. Inside are plain tables with made-up devices and, over them, functions with
    the same names and columns as the ConfigMgr ones the Layer8 queries read (dbo.fn_rbac_R_System and so on).
    The same .sql files then run unchanged against it with Invoke-Layer8Queries.ps1.

    The data has realistic skew: 7 Windows builds weighted like a real fleet, about 4% non-client records,
    3% obsolete and 1% decommissioned, 90% of clients active, inventory spread over 120 days, a few percent
    with no health or inventory row, and 30 collections from 2% to 40% of the fleet plus All Systems.

    Limits: no real ConfigMgr indexes, and the functions ignore @UserSIDs, so this times the query shape, not
    role-based access. A real site has the last word.

    Safety: only touches a database this script created (it marks it with the extended property Layer8Scale).
    It refuses a name starting with CM_ and any existing database without that mark. Asks y/n first.
    Undo: Remove-Layer8ScaleDb.ps1.

.PARAMETER SqlServer
    The SQL Server (in the lab, the site database server).

.PARAMETER Devices
    How many fake devices. Default 25000.

.PARAMETER Database
    Default Layer8Scale.

.PARAMETER CompatibilityLevel
    The query optimizer level to time under. Default 140 (SQL Server 2017, the oldest ConfigMgr 2609 supports),
    so the numbers are the slow end; a new database would otherwise get the server's newest level. Use your site
    database's level to match it (the lab's CM_LAB is 150).

.EXAMPLE
    .\Reports\Test\Scale\New-Layer8ScaleDb.ps1 -SqlServer cm01 -Devices 100000
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$SqlServer,
    [ValidateRange(100, 500000)][int]$Devices = 25000,
    [ValidatePattern('^[A-Za-z][A-Za-z0-9_]{0,63}$')][string]$Database = 'Layer8Scale',
    [ValidateSet(130, 140, 150, 160, 170)][int]$CompatibilityLevel = 140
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
        $cmd = $c.CreateCommand(); $cmd.CommandTimeout = 3600; $cmd.CommandText = $Sql
        foreach ($k in $Params.Keys) { $null = $cmd.Parameters.AddWithValue($k, $Params[$k]) }
        $t = New-Object System.Data.DataTable; $t.Load($cmd.ExecuteReader()); ,$t
    } finally { $c.Close() }
}

$exists = (Invoke-Sql master 'SELECT COUNT(*) AS n FROM sys.databases WHERE name = @db' @{ '@db' = $Database }).Rows[0].n
if ($exists) {
    $mark = (Invoke-Sql $Database "SELECT COUNT(*) AS n FROM sys.extended_properties WHERE class = 0 AND name = 'Layer8Scale'").Rows[0].n
    if (-not $mark) { throw "$Database exists and wasn't made by this script. Refusing to touch it." }
    Write-Host "$Database exists (made by this script). Its tables will be emptied and filled with $Devices devices." -ForegroundColor Yellow
} else {
    Write-Host "Will create database $Database on $SqlServer and fill it with $Devices fake devices (well under 1 GB)." -ForegroundColor Yellow
}
if ((Read-Host 'Go ahead? y/n') -ne 'y') { Write-Host 'Nothing changed.'; return }

$watch = [System.Diagnostics.Stopwatch]::StartNew()
if (-not $exists) {
    $null = Invoke-Sql master "CREATE DATABASE [$Database]"
    $null = Invoke-Sql master "ALTER DATABASE [$Database] SET RECOVERY SIMPLE"
    $null = Invoke-Sql $Database "EXEC sys.sp_addextendedproperty @name = N'Layer8Scale', @value = N'Made by New-Layer8ScaleDb.ps1. Safe to delete.'"
}

$batches = @(
@'
DROP FUNCTION IF EXISTS dbo.fn_rbac_R_System, dbo.fn_rbac_FullCollectionMembership, dbo.fn_rbac_Collection,
    dbo.fn_rbac_CH_ClientSummary, dbo.fn_rbac_GS_WORKSTATION_STATUS, dbo.fn_rbac_GS_OPERATING_SYSTEM;
DROP TABLE IF EXISTS dbo.R_System, dbo.FullCollectionMembership, dbo.Collections, dbo.CH_ClientSummary,
    dbo.GS_WORKSTATION_STATUS, dbo.GS_OPERATING_SYSTEM;
CREATE TABLE dbo.R_System (ResourceID int NOT NULL PRIMARY KEY, Name0 nvarchar(256) NULL, Client0 int NULL,
    Obsolete0 int NULL, Decommissioned0 int NULL, Build01 nvarchar(256) NULL);
CREATE TABLE dbo.Collections (CollectionID nvarchar(8) NOT NULL PRIMARY KEY, Name nvarchar(255) NOT NULL,
    MemberCount int NOT NULL, CollectionType int NOT NULL);
CREATE TABLE dbo.FullCollectionMembership (CollectionID nvarchar(8) NOT NULL, ResourceID int NOT NULL,
    CONSTRAINT PK_FCM PRIMARY KEY (CollectionID, ResourceID));
CREATE TABLE dbo.CH_ClientSummary (ResourceID int NOT NULL PRIMARY KEY, ClientActiveStatus int NULL,
    ClientStateDescription nvarchar(255) NULL);
CREATE TABLE dbo.GS_WORKSTATION_STATUS (ResourceID int NOT NULL PRIMARY KEY, LastHWScan datetime NULL);
CREATE TABLE dbo.GS_OPERATING_SYSTEM (ResourceID int NOT NULL PRIMARY KEY, Caption0 nvarchar(255) NULL);
'@
'CREATE FUNCTION dbo.fn_rbac_R_System(@UserSIDs varchar(max)) RETURNS TABLE AS RETURN SELECT ResourceID, Name0, Client0, Obsolete0, Decommissioned0, Build01 FROM dbo.R_System;'
'CREATE FUNCTION dbo.fn_rbac_Collection(@UserSIDs varchar(max)) RETURNS TABLE AS RETURN SELECT CollectionID, Name, MemberCount, CollectionType FROM dbo.Collections;'
'CREATE FUNCTION dbo.fn_rbac_FullCollectionMembership(@UserSIDs varchar(max)) RETURNS TABLE AS RETURN SELECT CollectionID, ResourceID FROM dbo.FullCollectionMembership;'
'CREATE FUNCTION dbo.fn_rbac_CH_ClientSummary(@UserSIDs varchar(max)) RETURNS TABLE AS RETURN SELECT ResourceID, ClientActiveStatus, ClientStateDescription FROM dbo.CH_ClientSummary;'
'CREATE FUNCTION dbo.fn_rbac_GS_WORKSTATION_STATUS(@UserSIDs varchar(max)) RETURNS TABLE AS RETURN SELECT ResourceID, LastHWScan FROM dbo.GS_WORKSTATION_STATUS;'
'CREATE FUNCTION dbo.fn_rbac_GS_OPERATING_SYSTEM(@UserSIDs varchar(max)) RETURNS TABLE AS RETURN SELECT ResourceID, Caption0 FROM dbo.GS_OPERATING_SYSTEM;'
@'
SET NOCOUNT ON;
WITH n AS (SELECT TOP (@Devices) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS i
           FROM sys.all_objects AS a CROSS JOIN sys.all_objects AS b CROSS JOIN sys.all_objects AS c),
h AS (SELECT i, ABS(CHECKSUM(i * 7919 + 17)) % 100 AS p, ABS(CHECKSUM(i * 104729 + 3)) % 100 AS q FROM n)
INSERT dbo.R_System (ResourceID, Name0, Client0, Obsolete0, Decommissioned0, Build01)
SELECT 16777216 + i, CONCAT(N'L8S', RIGHT(CONCAT(N'000000', i), 6)),
       CASE WHEN q < 4 THEN NULL ELSE 1 END,
       CASE WHEN q BETWEEN 4 AND 6 THEN 1 ELSE 0 END,
       CASE WHEN q = 7 THEN 1 ELSE 0 END,
       CASE WHEN p < 40 THEN N'10.0.26100' WHEN p < 65 THEN N'10.0.22631' WHEN p < 75 THEN N'10.0.22621'
            WHEN p < 85 THEN N'10.0.26200' WHEN p < 95 THEN N'10.0.19045' WHEN p < 98 THEN N'10.0.22000'
            ELSE N'10.0.17763' END
FROM h;

INSERT dbo.GS_OPERATING_SYSTEM (ResourceID, Caption0)
SELECT ResourceID, CASE WHEN Build01 IN (N'10.0.19045', N'10.0.17763') THEN N'Microsoft Windows 10 Enterprise'
                        ELSE N'Microsoft Windows 11 Enterprise' END
FROM dbo.R_System WHERE ABS(CHECKSUM(ResourceID * 31)) % 100 >= 2;

INSERT dbo.CH_ClientSummary (ResourceID, ClientActiveStatus, ClientStateDescription)
SELECT ResourceID, CASE WHEN ABS(CHECKSUM(ResourceID * 13)) % 100 < 90 THEN 1 ELSE 0 END,
       CASE WHEN ABS(CHECKSUM(ResourceID * 13)) % 100 < 90 THEN N'Active/Pass' ELSE N'Inactive/Unknown' END
FROM dbo.R_System WHERE Client0 = 1 AND ABS(CHECKSUM(ResourceID * 37)) % 100 >= 3;

INSERT dbo.GS_WORKSTATION_STATUS (ResourceID, LastHWScan)
SELECT ResourceID, DATEADD(MINUTE, -(ABS(CHECKSUM(ResourceID * 41)) % (120 * 1440)), GETDATE())
FROM dbo.R_System WHERE Client0 = 1 AND ABS(CHECKSUM(ResourceID * 43)) % 100 >= 4;

INSERT dbo.Collections (CollectionID, Name, MemberCount, CollectionType) VALUES (N'SMS00001', N'All Systems', 0, 2);
INSERT dbo.FullCollectionMembership (CollectionID, ResourceID) SELECT N'SMS00001', ResourceID FROM dbo.R_System;

WITH k AS (SELECT TOP (30) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS k FROM sys.all_objects)
INSERT dbo.Collections (CollectionID, Name, MemberCount, CollectionType)
SELECT CONCAT(N'L8S', RIGHT(CONCAT(N'00000', k), 5)), CONCAT(N'Scale collection ', k), 0, 2 FROM k;

INSERT dbo.FullCollectionMembership (CollectionID, ResourceID)
SELECT c.CollectionID, s.ResourceID
FROM dbo.Collections AS c
CROSS JOIN dbo.R_System AS s
WHERE c.CollectionID <> N'SMS00001'
  AND ABS(CHECKSUM(s.ResourceID * 7 + CAST(RIGHT(c.CollectionID, 5) AS int) * 1009)) % 100
      < 2 + (CAST(RIGHT(c.CollectionID, 5) AS int) * 38) / 30;

UPDATE c SET MemberCount = m.n
FROM dbo.Collections AS c
JOIN (SELECT CollectionID, COUNT(*) AS n FROM dbo.FullCollectionMembership GROUP BY CollectionID) AS m
  ON m.CollectionID = c.CollectionID;

UPDATE STATISTICS dbo.R_System; UPDATE STATISTICS dbo.FullCollectionMembership;

SELECT (SELECT COUNT(*) FROM dbo.R_System) AS Devices,
       (SELECT COUNT(*) FROM dbo.FullCollectionMembership) AS MembershipRows,
       (SELECT COUNT(*) FROM dbo.Collections) AS Collections;
'@
)
$last = $null
$null = Invoke-Sql master "ALTER DATABASE [$Database] SET COMPATIBILITY_LEVEL = $CompatibilityLevel"
foreach ($b in $batches) {
    $p = if ($b.Contains('@Devices')) { @{ '@Devices' = $Devices } } else { @{} }
    $last = Invoke-Sql $Database $b $p
}
$row = $last.Rows[0]
Write-Host ("Done in {0:N0} s: {1:N0} devices, {2:N0} collections, {3:N0} membership rows in {4} (compatibility level {5})." -f $watch.Elapsed.TotalSeconds, $row.Devices, $row.Collections, $row.MembershipRows, $Database, $CompatibilityLevel) -ForegroundColor Green
Write-Host "Time the queries: .\Reports\Test\Invoke-Layer8Queries.ps1 -SqlServer $SqlServer -Database $Database"
