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
    For the M2a reports: 80 update CIs with a status row each on 95% of clients (a few still required), BitLocker
    volumes on 85%, disks, hardware, firmware, TPM, primary users and 30 programs per device.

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
    Write-Host "Will create database $Database on $SqlServer and fill it with $Devices fake devices (about 1 GB at 100,000)." -ForegroundColor Yellow
}
if ((Read-Host 'Go ahead? y/n') -ne 'y') { Write-Host 'Nothing changed.'; return }

$watch = [System.Diagnostics.Stopwatch]::StartNew()
if (-not $exists) {
    $null = Invoke-Sql master "CREATE DATABASE [$Database]"
    $null = Invoke-Sql master "ALTER DATABASE [$Database] SET RECOVERY SIMPLE"
    $null = Invoke-Sql $Database "EXEC sys.sp_addextendedproperty @name = N'Layer8Scale', @value = N'Made by New-Layer8ScaleDb.ps1. Safe to delete.'"
}

$tables = 'R_System', 'FullCollectionMembership', 'Collections', 'CH_ClientSummary', 'GS_WORKSTATION_STATUS', 'GS_OPERATING_SYSTEM',
    'UpdateComplianceStatus', 'UpdateCIs', 'GS_ENCRYPTABLE_VOLUME', 'GS_COMPUTER_SYSTEM', 'GS_PC_BIOS', 'GS_FIRMWARE', 'GS_TPM',
    'GS_SYSTEM_CONSOLE_USAGE', 'UserMachineRelationship', 'Add_Remove_Programs', 'GS_LOGICAL_DISK'
# Each fake function: the ConfigMgr name, and the columns the Layer8 queries read from its table.
$functions = [ordered]@{
    'R_System'                 = 'ResourceID, Name0, Client0, Obsolete0, Decommissioned0, Build01, Operating_System_Name_and0, Client_Version0, Full_Domain_Name0, Resource_Domain_OR_Workgr0, User_Name0, User_Domain0'
    'Collection'               = 'CollectionID, Name, MemberCount, CollectionType FROM dbo.Collections'
    'FullCollectionMembership' = 'CollectionID, ResourceID'
    'CH_ClientSummary'         = 'ResourceID, ClientActiveStatus, ClientStateDescription, LastActiveTime, LastPolicyRequest, LastHW, LastSW, LastDDR, LastHealthEvaluation'
    'GS_WORKSTATION_STATUS'    = 'ResourceID, LastHWScan'
    'GS_OPERATING_SYSTEM'      = 'ResourceID, Caption0, WindowsDirectory0, InstallDate0, LastBootUpTime0'
    'UpdateComplianceStatus'   = 'CI_ID, ResourceID, Status'
    'UpdateCIs'                = 'CI_ID, CIType_ID, IsDeployed, IsExpired'
    'GS_ENCRYPTABLE_VOLUME'    = 'ResourceID, DriveLetter0, ProtectionStatus0'
    'GS_COMPUTER_SYSTEM'       = 'ResourceID, Manufacturer0, Model0, TotalPhysicalMemory0'
    'GS_PC_BIOS'               = 'ResourceID, SerialNumber0'
    'GS_FIRMWARE'              = 'ResourceID, UEFI0, SecureBoot0'
    'GS_TPM'                   = 'ResourceID, SpecVersion0'
    'GS_SYSTEM_CONSOLE_USAGE'  = 'ResourceID, TopConsoleUser0'
    'UserMachineRelationship'  = 'MachineResourceID, UniqueUserName, RelationActive, CreationTime'
    'Add_Remove_Programs'      = 'ResourceID, DisplayName0'
    'GS_LOGICAL_DISK'          = 'ResourceID, DeviceID0, VolumeName0, FileSystem0, Size0, FreeSpace0, DriveType0'
}
$batches = @(
    ('DROP FUNCTION IF EXISTS ' + (($functions.Keys | ForEach-Object { "dbo.fn_rbac_$_" }) -join ', ') + ';' +
     ' DROP TABLE IF EXISTS ' + (($tables | ForEach-Object { "dbo.$_" }) -join ', ') + ';')
@'
CREATE TABLE dbo.R_System (ResourceID int NOT NULL PRIMARY KEY, Name0 nvarchar(256) NULL, Client0 int NULL,
    Obsolete0 int NULL, Decommissioned0 int NULL, Build01 nvarchar(256) NULL, Operating_System_Name_and0 nvarchar(256) NULL,
    Client_Version0 nvarchar(256) NULL, Full_Domain_Name0 nvarchar(256) NULL, Resource_Domain_OR_Workgr0 nvarchar(256) NULL,
    User_Name0 nvarchar(256) NULL, User_Domain0 nvarchar(256) NULL);
CREATE INDEX IX_R_System_Name0 ON dbo.R_System (Name0);
CREATE TABLE dbo.Collections (CollectionID nvarchar(8) NOT NULL PRIMARY KEY, Name nvarchar(255) NOT NULL,
    MemberCount int NOT NULL, CollectionType int NOT NULL);
CREATE TABLE dbo.FullCollectionMembership (CollectionID nvarchar(8) NOT NULL, ResourceID int NOT NULL,
    CONSTRAINT PK_FCM PRIMARY KEY (CollectionID, ResourceID));
CREATE INDEX IX_FCM_ResourceID ON dbo.FullCollectionMembership (ResourceID);
CREATE TABLE dbo.CH_ClientSummary (ResourceID int NOT NULL PRIMARY KEY, ClientActiveStatus int NULL,
    ClientStateDescription nvarchar(255) NULL, LastActiveTime datetime NULL, LastPolicyRequest datetime NULL,
    LastHW datetime NULL, LastSW datetime NULL, LastDDR datetime NULL, LastHealthEvaluation datetime NULL);
CREATE TABLE dbo.GS_WORKSTATION_STATUS (ResourceID int NOT NULL PRIMARY KEY, LastHWScan datetime NULL);
CREATE TABLE dbo.GS_OPERATING_SYSTEM (ResourceID int NOT NULL PRIMARY KEY, Caption0 nvarchar(255) NULL,
    WindowsDirectory0 nvarchar(255) NULL, InstallDate0 datetime NULL, LastBootUpTime0 datetime NULL);
CREATE TABLE dbo.UpdateCIs (CI_ID int NOT NULL PRIMARY KEY, CIType_ID int NOT NULL, IsDeployed int NOT NULL, IsExpired bit NOT NULL);
CREATE TABLE dbo.UpdateComplianceStatus (CI_ID int NOT NULL, ResourceID int NOT NULL, Status tinyint NOT NULL,
    CONSTRAINT PK_UCS PRIMARY KEY (ResourceID, CI_ID));
CREATE TABLE dbo.GS_ENCRYPTABLE_VOLUME (ResourceID int NOT NULL, DriveLetter0 nvarchar(255) NOT NULL, ProtectionStatus0 int NULL,
    CONSTRAINT PK_EV PRIMARY KEY (ResourceID, DriveLetter0));
CREATE TABLE dbo.GS_COMPUTER_SYSTEM (ResourceID int NOT NULL PRIMARY KEY, Manufacturer0 nvarchar(255) NULL, Model0 nvarchar(255) NULL, TotalPhysicalMemory0 bigint NULL);
CREATE TABLE dbo.GS_PC_BIOS (ResourceID int NOT NULL PRIMARY KEY, SerialNumber0 nvarchar(255) NULL);
CREATE TABLE dbo.GS_FIRMWARE (ResourceID int NOT NULL PRIMARY KEY, UEFI0 int NULL, SecureBoot0 int NULL);
CREATE TABLE dbo.GS_TPM (ResourceID int NOT NULL PRIMARY KEY, SpecVersion0 nvarchar(255) NULL);
CREATE TABLE dbo.GS_SYSTEM_CONSOLE_USAGE (ResourceID int NOT NULL PRIMARY KEY, TopConsoleUser0 nvarchar(255) NULL);
CREATE TABLE dbo.UserMachineRelationship (MachineResourceID int NOT NULL, UniqueUserName nvarchar(255) NOT NULL,
    RelationActive int NOT NULL, CreationTime datetime NOT NULL, CONSTRAINT PK_UMR PRIMARY KEY (MachineResourceID, UniqueUserName));
CREATE TABLE dbo.Add_Remove_Programs (ResourceID int NOT NULL, ProgramNo int NOT NULL, DisplayName0 nvarchar(255) NULL,
    CONSTRAINT PK_ARP PRIMARY KEY (ResourceID, ProgramNo));
CREATE TABLE dbo.GS_LOGICAL_DISK (ResourceID int NOT NULL, DeviceID0 nvarchar(255) NOT NULL, VolumeName0 nvarchar(255) NULL,
    FileSystem0 nvarchar(255) NULL, Size0 bigint NULL, FreeSpace0 bigint NULL, DriveType0 int NULL, CONSTRAINT PK_LD PRIMARY KEY (ResourceID, DeviceID0));
'@
)
foreach ($f in $functions.Keys) {
    $cols = $functions[$f]
    $from = if ($cols -match ' FROM ') { '' } else { " FROM dbo.$f" }
    $batches += "CREATE FUNCTION dbo.fn_rbac_$f(@UserSIDs varchar(max)) RETURNS TABLE AS RETURN SELECT $cols$from;"
}
$batches += @(
@'
SET NOCOUNT ON;
WITH n AS (SELECT TOP (@Devices) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS i
           FROM sys.all_objects AS a CROSS JOIN sys.all_objects AS b CROSS JOIN sys.all_objects AS c),
h AS (SELECT i, ABS(CHECKSUM(i * 7919 + 17)) % 100 AS p, ABS(CHECKSUM(i * 104729 + 3)) % 100 AS q FROM n)
INSERT dbo.R_System (ResourceID, Name0, Client0, Obsolete0, Decommissioned0, Build01, Operating_System_Name_and0,
    Client_Version0, Full_Domain_Name0, Resource_Domain_OR_Workgr0, User_Name0, User_Domain0)
SELECT 16777216 + i, CONCAT(N'L8S', RIGHT(CONCAT(N'000000', i), 6)),
       CASE WHEN q < 4 THEN NULL ELSE 1 END,
       CASE WHEN q BETWEEN 4 AND 6 THEN 1 ELSE 0 END,
       CASE WHEN q = 7 THEN 1 ELSE 0 END,
       CASE WHEN p < 40 THEN N'10.0.26100' WHEN p < 65 THEN N'10.0.22631' WHEN p < 75 THEN N'10.0.22621'
            WHEN p < 85 THEN N'10.0.26200' WHEN p < 95 THEN N'10.0.19045' WHEN p < 98 THEN N'10.0.22000'
            ELSE N'10.0.17763' END,
       CASE WHEN p >= 98 THEN N'Microsoft Windows NT Server 10.0' ELSE N'Microsoft Windows NT Workstation 10.0' END,
       N'5.00.9135.1000', N'scale.example', N'SCALE', CONCAT(N'user', i % 20000), N'SCALE'
FROM h;
'@
@'
SET NOCOUNT ON;
INSERT dbo.GS_OPERATING_SYSTEM (ResourceID, Caption0, WindowsDirectory0, InstallDate0, LastBootUpTime0)
SELECT ResourceID, CASE WHEN Build01 = N'10.0.17763' THEN N'Microsoft Windows Server 2019 Standard'
                        WHEN Build01 = N'10.0.19045' THEN N'Microsoft Windows 10 Enterprise'
                        ELSE N'Microsoft Windows 11 Enterprise' END,
       N'C:\Windows', DATEADD(DAY, -(ResourceID % 900), GETDATE()), DATEADD(HOUR, -(ResourceID % 400), GETDATE())
FROM dbo.R_System WHERE ABS(CHECKSUM(ResourceID * 31)) % 100 >= 2;

INSERT dbo.CH_ClientSummary (ResourceID, ClientActiveStatus, ClientStateDescription, LastActiveTime, LastPolicyRequest, LastHW, LastSW, LastDDR, LastHealthEvaluation)
SELECT ResourceID, a, CASE WHEN a = 1 AND f = 0 THEN N'Active/Fail' WHEN a = 1 THEN N'Active/Pass' ELSE N'Inactive/Unknown' END,
       t, t, DATEADD(DAY, -1, t), DATEADD(DAY, -3, t), DATEADD(DAY, -2, t), DATEADD(HOUR, -5, t)
FROM (SELECT ResourceID,
             CASE WHEN ABS(CHECKSUM(ResourceID * 13)) % 100 < 90 THEN 1 ELSE 0 END AS a,
             ABS(CHECKSUM(ResourceID * 17)) % 50 AS f,
             DATEADD(MINUTE, -(CASE WHEN ABS(CHECKSUM(ResourceID * 13)) % 100 < 90 THEN ABS(CHECKSUM(ResourceID * 19)) % 4320
                                    ELSE 10080 + ABS(CHECKSUM(ResourceID * 19)) % 172800 END), GETUTCDATE()) AS t
      FROM dbo.R_System WHERE Client0 = 1 AND ABS(CHECKSUM(ResourceID * 37)) % 100 >= 3) AS x;

INSERT dbo.GS_WORKSTATION_STATUS (ResourceID, LastHWScan)
SELECT ResourceID, DATEADD(MINUTE, -(ABS(CHECKSUM(ResourceID * 41)) % (120 * 1440)), GETDATE())
FROM dbo.R_System WHERE Client0 = 1 AND ABS(CHECKSUM(ResourceID * 43)) % 100 >= 4;

INSERT dbo.GS_COMPUTER_SYSTEM (ResourceID, Manufacturer0, Model0, TotalPhysicalMemory0)
SELECT ResourceID, CASE ResourceID % 3 WHEN 0 THEN N'Dell Inc.' WHEN 1 THEN N'LENOVO' ELSE N'HP' END,
       CONCAT(N'Model ', ResourceID % 25), 16 * 1048576 FROM dbo.GS_OPERATING_SYSTEM;
INSERT dbo.GS_PC_BIOS (ResourceID, SerialNumber0) SELECT ResourceID, CONCAT(N'SN', ResourceID) FROM dbo.GS_OPERATING_SYSTEM;
INSERT dbo.GS_FIRMWARE (ResourceID, UEFI0, SecureBoot0) SELECT ResourceID, 1, CASE WHEN ResourceID % 10 = 0 THEN 0 ELSE 1 END FROM dbo.GS_OPERATING_SYSTEM;
INSERT dbo.GS_TPM (ResourceID, SpecVersion0) SELECT ResourceID, N'2.0, 0, 1.59' FROM dbo.GS_OPERATING_SYSTEM;
INSERT dbo.GS_SYSTEM_CONSOLE_USAGE (ResourceID, TopConsoleUser0) SELECT ResourceID, CONCAT(N'SCALE\user', ResourceID % 20000) FROM dbo.GS_OPERATING_SYSTEM;
INSERT dbo.UserMachineRelationship (MachineResourceID, UniqueUserName, RelationActive, CreationTime)
SELECT ResourceID, CONCAT(N'scale\user', ResourceID % 20000), 1, DATEADD(DAY, -(ResourceID % 300), GETDATE()) FROM dbo.GS_OPERATING_SYSTEM WHERE ResourceID % 5 <> 0;

INSERT dbo.GS_LOGICAL_DISK (ResourceID, DeviceID0, VolumeName0, FileSystem0, Size0, FreeSpace0, DriveType0)
SELECT ResourceID, N'C:', N'OS', N'NTFS', 476000, 20000 + ABS(CHECKSUM(ResourceID * 47)) % 300000, 3 FROM dbo.GS_OPERATING_SYSTEM;
INSERT dbo.GS_LOGICAL_DISK (ResourceID, DeviceID0, VolumeName0, FileSystem0, Size0, FreeSpace0, DriveType0)
SELECT ResourceID, N'D:', N'Data', N'NTFS', 953000, 500000, 3 FROM dbo.GS_OPERATING_SYSTEM WHERE ResourceID % 8 = 0;

-- About 85% report volumes; of those about 90% have the Windows drive protected.
INSERT dbo.GS_ENCRYPTABLE_VOLUME (ResourceID, DriveLetter0, ProtectionStatus0)
SELECT ResourceID, N'C:', CASE WHEN ABS(CHECKSUM(ResourceID * 53)) % 100 < 90 THEN 1 ELSE 0 END
FROM dbo.GS_OPERATING_SYSTEM WHERE ABS(CHECKSUM(ResourceID * 59)) % 100 < 85;

-- 30 programs per device with inventory.
WITH k AS (SELECT TOP (30) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS k FROM sys.all_objects)
INSERT dbo.Add_Remove_Programs (ResourceID, ProgramNo, DisplayName0)
SELECT o.ResourceID, k.k, CONCAT(N'Program ', (o.ResourceID + k.k * 7) % 400) FROM dbo.GS_OPERATING_SYSTEM AS o CROSS JOIN k;
'@
@'
SET NOCOUNT ON;
-- 80 update CIs (60 deployed, 5 expired, 3 bundles); a status row for each on 95% of clients.
WITH k AS (SELECT TOP (80) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS k FROM sys.all_objects)
INSERT dbo.UpdateCIs (CI_ID, CIType_ID, IsDeployed, IsExpired)
SELECT 16000000 + k, CASE WHEN k <= 3 THEN 8 ELSE 1 END, CASE WHEN k <= 60 THEN 1 ELSE 0 END, CASE WHEN k > 75 THEN 1 ELSE 0 END FROM k;

INSERT dbo.UpdateComplianceStatus (CI_ID, ResourceID, Status)
SELECT ci.CI_ID, s.ResourceID,
       CASE WHEN ABS(CHECKSUM(s.ResourceID * 61 + ci.CI_ID)) % 1000 < 3 THEN 2
            WHEN ABS(CHECKSUM(s.ResourceID * 67 + ci.CI_ID)) % 100 < 40 THEN 1 ELSE 3 END
FROM dbo.R_System AS s CROSS JOIN dbo.UpdateCIs AS ci
WHERE s.Client0 = 1 AND ABS(CHECKSUM(s.ResourceID * 71)) % 100 < 95;
'@
@'
SET NOCOUNT ON;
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

EXEC sys.sp_updatestats;

SELECT (SELECT COUNT(*) FROM dbo.R_System) AS Devices,
       (SELECT COUNT(*) FROM dbo.FullCollectionMembership) AS MembershipRows,
       (SELECT COUNT(*) FROM dbo.Collections) AS Collections,
       (SELECT COUNT_BIG(*) FROM dbo.UpdateComplianceStatus) AS UpdateRows;
'@
)
$last = $null
$null = Invoke-Sql master "ALTER DATABASE [$Database] SET COMPATIBILITY_LEVEL = $CompatibilityLevel"
foreach ($b in $batches) {
    $p = if ($b.Contains('@Devices')) { @{ '@Devices' = $Devices } } else { @{} }
    $last = Invoke-Sql $Database $b $p
}
$row = $last.Rows[0]
Write-Host ("Done in {0:N0} s: {1:N0} devices, {2:N0} collections, {3:N0} membership rows, {4:N0} update status rows in {5} (compatibility level {6})." -f $watch.Elapsed.TotalSeconds, $row.Devices, $row.Collections, $row.MembershipRows, $row.UpdateRows, $Database, $CompatibilityLevel) -ForegroundColor Green
Write-Host "Time the queries: .\Reports\Test\Invoke-Layer8Queries.ps1 -SqlServer $SqlServer -Database $Database"
