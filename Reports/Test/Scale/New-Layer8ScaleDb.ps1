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
    For M3: scan status, 15 application deployments with a status row per member, Windows' upgrade verdicts,
    sign-ins, 16 weeks of disk history, Lenovo-style model names, and the optional boot collector's rows
    (15 boots on 60% of devices), so all 15 reports time at full size.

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
    'GS_SYSTEM_CONSOLE_USAGE', 'UserMachineRelationship', 'Add_Remove_Programs', 'GS_LOGICAL_DISK',
    'GS_COMPUTER_SYSTEM_PRODUCT', 'GS_X86_PC_MEMORY', 'GS_BITLOCKER_DETAILS', 'GS_SYSTEM_CONSOLE_USER', 'GS_UPGRADE_EXPERIENCE_INDICATORS',
    'UpdateScanStatus', 'LocalizedCIProperties_SiteLoc', 'CombinedDeviceResources', 'DeploymentSummary', 'AppDeploymentAssetDetails',
    'AppDeploymentErrorAssetDetails', 'HS_LOGICAL_DISK', 'LAYER8_BOOT', 'LAYER8_CRASH',
    'GS_SYSTEM_ENCLOSURE', 'GS_BATTERY', 'BATTERY_HEALTH_STATIC', 'BATTERY_HEALTH_FULL_CHARGE', 'BATTERY_HEALTH_CYCLES', 'HS_BATTERY_HEALTH_FULL_CHARGE'
# Each fake function: the ConfigMgr name, and the columns the Layer8 queries read from its table.
$functions = [ordered]@{
    'R_System'                 = 'ResourceID, Name0, Client0, Obsolete0, Decommissioned0, Build01, Operating_System_Name_and0, Client_Version0, Full_Domain_Name0, Resource_Domain_OR_Workgr0, User_Name0, User_Domain0, Creation_Date0, Is_Virtual_Machine0, OSBranch01'
    'Collection'               = 'CollectionID, Name, MemberCount, CollectionType FROM dbo.Collections'
    'FullCollectionMembership' = 'CollectionID, ResourceID'
    'CH_ClientSummary'         = 'ResourceID, ClientActiveStatus, ClientStateDescription, LastActiveTime, LastPolicyRequest, LastHW, LastSW, LastDDR, LastHealthEvaluation'
    'GS_WORKSTATION_STATUS'    = 'ResourceID, LastHWScan'
    'GS_OPERATING_SYSTEM'      = 'ResourceID, Caption0, BuildNumber0, WindowsDirectory0, InstallDate0, LastBootUpTime0'
    'UpdateComplianceStatus'   = 'CI_ID, ResourceID, Status'
    'UpdateCIs'                = 'CI_ID, CIType_ID, IsDeployed, IsExpired, ArticleID, DatePosted, Severity'
    'GS_ENCRYPTABLE_VOLUME'    = 'ResourceID, DriveLetter0, ProtectionStatus0'
    'GS_COMPUTER_SYSTEM'       = 'ResourceID, Manufacturer0, Model0, TotalPhysicalMemory0'
    'GS_PC_BIOS'               = 'ResourceID, SerialNumber0, SMBIOSBIOSVersion0, ReleaseDate0'
    'GS_FIRMWARE'              = 'ResourceID, UEFI0, SecureBoot0'
    'GS_TPM'                   = 'ResourceID, SpecVersion0, IsActivated_InitialValue0, IsEnabled_InitialValue0'
    'GS_SYSTEM_CONSOLE_USAGE'  = 'ResourceID, TopConsoleUser0'
    'UserMachineRelationship'  = 'MachineResourceID, UniqueUserName, RelationActive, CreationTime'
    'Add_Remove_Programs'      = 'ResourceID, DisplayName0, Publisher0, Version0, InstallDate0'
    'GS_LOGICAL_DISK'          = 'ResourceID, DeviceID0, VolumeName0, FileSystem0, Size0, FreeSpace0, DriveType0, TimeStamp'
    'GS_COMPUTER_SYSTEM_PRODUCT' = 'ResourceID, IdentifyingNumber0, Version0'
    'GS_X86_PC_MEMORY'         = 'ResourceID, TotalPhysicalMemory0'
    'GS_BITLOCKER_DETAILS'     = 'ResourceID, DriveLetter0, ProtectionStatus0, EncryptionMethod0, ConversionStatus0, Compliant0'
    'GS_SYSTEM_CONSOLE_USER'   = 'ResourceID, SystemConsoleUser0, LastConsoleUse0'
    'GS_UPGRADE_EXPERIENCE_INDICATORS' = 'ResourceID, Version0, UpgExU0, Reason0'
    'UpdateScanStatus'         = 'ResourceID, LastScanTime, LastErrorCode'
    'LocalizedCIProperties_SiteLoc' = 'CI_ID, DisplayName'
    'CombinedDeviceResources'  = 'MachineID, ClientState'
    'GS_SYSTEM_ENCLOSURE'      = 'ResourceID, ChassisTypes0'
    'GS_BATTERY'               = 'ResourceID, DeviceID0, DesignCapacity0, FullChargeCapacity0, Chemistry0, TimeStamp'
    # The classes Reports\Inventory\Battery-Health.mof adds, named as the lab import made them (Dec 18).
    'GS_CUSTOM_BATTERY_HEALTH_STATIC0'      = 'ResourceID, InstanceName0, DesignedCapacity0, ManufactureName0, DeviceName0, SerialNumber0, Chemistry0, TimeStamp FROM dbo.BATTERY_HEALTH_STATIC'
    'GS_CUSTOM_BATTERY_HEALTH_FULL_CHARGE0' = 'ResourceID, InstanceName0, FullChargedCapacity0, TimeStamp FROM dbo.BATTERY_HEALTH_FULL_CHARGE'
    'GS_CUSTOM_BATTERY_HEALTH_CYCLES0'      = 'ResourceID, InstanceName0, CycleCount0, TimeStamp FROM dbo.BATTERY_HEALTH_CYCLES'
}
# These take a locale first, as ConfigMgr's do: fn_rbac_X(1033, @UserSIDs).
$localeFunctions = [ordered]@{
    'DeploymentSummary'              = 'AssignmentID, CollectionID, SoftwareName, FeatureType, DeploymentIntent, DeploymentTime, NumberTargeted'
    'AppDeploymentAssetDetails'      = 'AssignmentID, MachineID, MachineName, UserName, DTName, AppStatusType, StartTime'
    'AppDeploymentErrorAssetDetails' = 'AssignmentID, MachineID, UserName, ErrorCode'
}
# Plain views: hardware inventory history and the optional Layer8 boot collector's classes.
$views = [ordered]@{
    'v_HS_LOGICAL_DISK' = 'ResourceID, DeviceID0, FreeSpace0, Size0, TimeStamp FROM dbo.HS_LOGICAL_DISK'
    'v_GS_LAYER8_BOOT'  = 'ResourceID, BootStart0, BootTimeMs0, TimeStamp FROM dbo.LAYER8_BOOT'
    'v_GS_LAYER8_CRASH' = 'ResourceID, DetectedAt0, Kind0, BugcheckCode0, BugcheckParameters0 FROM dbo.LAYER8_CRASH'
    # History of a class Reports\Inventory\Battery-Health.mof adds (name as the lab import made it, Dec 18).
    'v_HS_CUSTOM_BATTERY_HEALTH_FULL_CHARGE0' = 'ResourceID, InstanceName0, FullChargedCapacity0, TimeStamp FROM dbo.HS_BATTERY_HEALTH_FULL_CHARGE'
}
$batches = @(
    ('DROP VIEW IF EXISTS ' + (($views.Keys | ForEach-Object { "dbo.$_" }) -join ', ') + ';' +
     ' DROP FUNCTION IF EXISTS ' + ((@($functions.Keys) + @($localeFunctions.Keys) | ForEach-Object { "dbo.fn_rbac_$_" }) -join ', ') + ';' +
     ' DROP TABLE IF EXISTS ' + (($tables | ForEach-Object { "dbo.$_" }) -join ', ') + ';')
@'
CREATE TABLE dbo.R_System (ResourceID int NOT NULL PRIMARY KEY, Name0 nvarchar(256) NULL, Client0 int NULL,
    Obsolete0 int NULL, Decommissioned0 int NULL, Build01 nvarchar(256) NULL, Operating_System_Name_and0 nvarchar(256) NULL,
    Client_Version0 nvarchar(256) NULL, Full_Domain_Name0 nvarchar(256) NULL, Resource_Domain_OR_Workgr0 nvarchar(256) NULL,
    User_Name0 nvarchar(256) NULL, User_Domain0 nvarchar(256) NULL, Creation_Date0 datetime NULL, Is_Virtual_Machine0 int NULL,
    OSBranch01 int NULL);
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
CREATE TABLE dbo.GS_OPERATING_SYSTEM (ResourceID int NOT NULL PRIMARY KEY, Caption0 nvarchar(255) NULL, BuildNumber0 nvarchar(255) NULL,
    WindowsDirectory0 nvarchar(255) NULL, InstallDate0 datetime NULL, LastBootUpTime0 datetime NULL);
CREATE TABLE dbo.UpdateCIs (CI_ID int NOT NULL PRIMARY KEY, CIType_ID int NOT NULL, IsDeployed int NOT NULL, IsExpired bit NOT NULL,
    ArticleID nvarchar(64) NULL, DatePosted datetime NULL, Severity int NULL);
CREATE TABLE dbo.UpdateComplianceStatus (CI_ID int NOT NULL, ResourceID int NOT NULL, Status tinyint NOT NULL,
    CONSTRAINT PK_UCS PRIMARY KEY (ResourceID, CI_ID));
CREATE TABLE dbo.GS_ENCRYPTABLE_VOLUME (ResourceID int NOT NULL, DriveLetter0 nvarchar(255) NOT NULL, ProtectionStatus0 int NULL,
    CONSTRAINT PK_EV PRIMARY KEY (ResourceID, DriveLetter0));
CREATE TABLE dbo.GS_COMPUTER_SYSTEM (ResourceID int NOT NULL PRIMARY KEY, Manufacturer0 nvarchar(255) NULL, Model0 nvarchar(255) NULL, TotalPhysicalMemory0 bigint NULL);
CREATE TABLE dbo.GS_PC_BIOS (ResourceID int NOT NULL PRIMARY KEY, SerialNumber0 nvarchar(255) NULL, SMBIOSBIOSVersion0 nvarchar(255) NULL, ReleaseDate0 datetime NULL);
CREATE TABLE dbo.GS_FIRMWARE (ResourceID int NOT NULL PRIMARY KEY, UEFI0 int NULL, SecureBoot0 int NULL);
CREATE TABLE dbo.GS_TPM (ResourceID int NOT NULL PRIMARY KEY, SpecVersion0 nvarchar(255) NULL, IsActivated_InitialValue0 int NULL, IsEnabled_InitialValue0 int NULL);
CREATE TABLE dbo.GS_SYSTEM_CONSOLE_USAGE (ResourceID int NOT NULL PRIMARY KEY, TopConsoleUser0 nvarchar(255) NULL);
CREATE TABLE dbo.UserMachineRelationship (MachineResourceID int NOT NULL, UniqueUserName nvarchar(255) NOT NULL,
    RelationActive int NOT NULL, CreationTime datetime NOT NULL, CONSTRAINT PK_UMR PRIMARY KEY (MachineResourceID, UniqueUserName));
CREATE TABLE dbo.Add_Remove_Programs (ResourceID int NOT NULL, ProgramNo int NOT NULL, DisplayName0 nvarchar(255) NULL,
    Publisher0 nvarchar(255) NULL, Version0 nvarchar(255) NULL, InstallDate0 nvarchar(255) NULL, CONSTRAINT PK_ARP PRIMARY KEY (ResourceID, ProgramNo));
CREATE TABLE dbo.GS_LOGICAL_DISK (ResourceID int NOT NULL, DeviceID0 nvarchar(255) NOT NULL, VolumeName0 nvarchar(255) NULL,
    FileSystem0 nvarchar(255) NULL, Size0 bigint NULL, FreeSpace0 bigint NULL, DriveType0 int NULL, TimeStamp datetime NULL,
    CONSTRAINT PK_LD PRIMARY KEY (ResourceID, DeviceID0));
CREATE TABLE dbo.GS_COMPUTER_SYSTEM_PRODUCT (ResourceID int NOT NULL PRIMARY KEY, IdentifyingNumber0 nvarchar(255) NULL, Version0 nvarchar(255) NULL);
CREATE TABLE dbo.GS_X86_PC_MEMORY (ResourceID int NOT NULL PRIMARY KEY, TotalPhysicalMemory0 int NULL);
CREATE TABLE dbo.GS_BITLOCKER_DETAILS (ResourceID int NOT NULL, DriveLetter0 nvarchar(255) NOT NULL, ProtectionStatus0 int NULL,
    EncryptionMethod0 int NULL, ConversionStatus0 int NULL, Compliant0 int NULL, CONSTRAINT PK_BD PRIMARY KEY (ResourceID, DriveLetter0));
CREATE TABLE dbo.GS_SYSTEM_CONSOLE_USER (ResourceID int NOT NULL, SystemConsoleUser0 nvarchar(255) NOT NULL, LastConsoleUse0 datetime NULL,
    CONSTRAINT PK_SCU PRIMARY KEY (ResourceID, SystemConsoleUser0));
CREATE TABLE dbo.GS_UPGRADE_EXPERIENCE_INDICATORS (ResourceID int NOT NULL, Version0 nvarchar(255) NOT NULL, UpgExU0 nvarchar(255) NULL,
    Reason0 nvarchar(255) NULL, CONSTRAINT PK_UEI PRIMARY KEY (ResourceID, Version0));
CREATE TABLE dbo.UpdateScanStatus (ResourceID int NOT NULL PRIMARY KEY, LastScanTime datetime NULL, LastErrorCode int NULL);
CREATE TABLE dbo.LocalizedCIProperties_SiteLoc (CI_ID int NOT NULL PRIMARY KEY, DisplayName nvarchar(512) NULL);
CREATE TABLE dbo.CombinedDeviceResources (MachineID int NOT NULL PRIMARY KEY, ClientState int NULL);
CREATE TABLE dbo.DeploymentSummary (AssignmentID int NOT NULL PRIMARY KEY, CollectionID nvarchar(8) NOT NULL, SoftwareName nvarchar(512) NULL,
    FeatureType int NOT NULL, DeploymentIntent int NOT NULL, DeploymentTime datetime NULL, NumberTargeted int NULL);
CREATE TABLE dbo.AppDeploymentAssetDetails (AssignmentID int NOT NULL, MachineID int NOT NULL, MachineName nvarchar(256) NULL,
    UserName nvarchar(256) NULL, DTName nvarchar(512) NULL, AppStatusType int NULL, StartTime datetime NULL,
    CONSTRAINT PK_ADAD PRIMARY KEY (AssignmentID, MachineID));
CREATE TABLE dbo.AppDeploymentErrorAssetDetails (AssignmentID int NOT NULL, MachineID int NOT NULL, UserName nvarchar(256) NULL, ErrorCode int NULL,
    CONSTRAINT PK_ADEAD PRIMARY KEY (AssignmentID, MachineID));
CREATE TABLE dbo.HS_LOGICAL_DISK (ResourceID int NOT NULL, DeviceID0 nvarchar(255) NOT NULL, TimeStamp datetime NOT NULL,
    FreeSpace0 bigint NULL, Size0 bigint NULL, CONSTRAINT PK_HSLD PRIMARY KEY (ResourceID, DeviceID0, TimeStamp));
CREATE TABLE dbo.LAYER8_BOOT (ResourceID int NOT NULL, BootStart0 datetime NOT NULL, BootTimeMs0 int NULL, TimeStamp datetime NULL,
    CONSTRAINT PK_L8B PRIMARY KEY (ResourceID, BootStart0));
CREATE TABLE dbo.LAYER8_CRASH (ResourceID int NOT NULL, DetectedAt0 datetime NOT NULL, Kind0 nvarchar(40) NULL, BugcheckCode0 nvarchar(20) NULL,
    BugcheckParameters0 nvarchar(256) NULL, CONSTRAINT PK_L8C PRIMARY KEY (ResourceID, DetectedAt0));
CREATE TABLE dbo.GS_SYSTEM_ENCLOSURE (ResourceID int NOT NULL, ChassisTypes0 int NOT NULL, CONSTRAINT PK_SE PRIMARY KEY (ResourceID, ChassisTypes0));
CREATE TABLE dbo.GS_BATTERY (ResourceID int NOT NULL, DeviceID0 nvarchar(255) NOT NULL, DesignCapacity0 int NULL, FullChargeCapacity0 int NULL,
    Chemistry0 int NULL, TimeStamp datetime NULL, CONSTRAINT PK_BAT PRIMARY KEY (ResourceID, DeviceID0));
CREATE TABLE dbo.BATTERY_HEALTH_STATIC (ResourceID int NOT NULL, InstanceName0 nvarchar(255) NOT NULL, DesignedCapacity0 int NULL,
    ManufactureName0 nvarchar(255) NULL, DeviceName0 nvarchar(255) NULL, SerialNumber0 nvarchar(255) NULL, Chemistry0 int NULL, TimeStamp datetime NULL,
    CONSTRAINT PK_BHS PRIMARY KEY (ResourceID, InstanceName0));
CREATE TABLE dbo.BATTERY_HEALTH_FULL_CHARGE (ResourceID int NOT NULL, InstanceName0 nvarchar(255) NOT NULL, FullChargedCapacity0 int NULL,
    TimeStamp datetime NULL, CONSTRAINT PK_BHF PRIMARY KEY (ResourceID, InstanceName0));
CREATE TABLE dbo.BATTERY_HEALTH_CYCLES (ResourceID int NOT NULL, InstanceName0 nvarchar(255) NOT NULL, CycleCount0 int NULL,
    TimeStamp datetime NULL, CONSTRAINT PK_BHC PRIMARY KEY (ResourceID, InstanceName0));
CREATE TABLE dbo.HS_BATTERY_HEALTH_FULL_CHARGE (ResourceID int NOT NULL, InstanceName0 nvarchar(255) NOT NULL, TimeStamp datetime NOT NULL,
    FullChargedCapacity0 int NULL, CONSTRAINT PK_HSBHF PRIMARY KEY (ResourceID, InstanceName0, TimeStamp));
'@
)
foreach ($f in $functions.Keys) {
    $cols = $functions[$f]
    $from = if ($cols -match ' FROM ') { '' } else { " FROM dbo.$f" }
    $batches += "CREATE FUNCTION dbo.fn_rbac_$f(@UserSIDs varchar(max)) RETURNS TABLE AS RETURN SELECT $cols$from;"
}
foreach ($f in $localeFunctions.Keys) {
    $batches += "CREATE FUNCTION dbo.fn_rbac_$f(@LocaleID int, @UserSIDs varchar(max)) RETURNS TABLE AS RETURN SELECT $($localeFunctions[$f]) FROM dbo.$f;"
}
foreach ($v in $views.Keys) { $batches += "CREATE VIEW dbo.$v AS SELECT $($views[$v]);" }
$batches += @(
@'
SET NOCOUNT ON;
WITH n AS (SELECT TOP (@Devices) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS i
           FROM sys.all_objects AS a CROSS JOIN sys.all_objects AS b CROSS JOIN sys.all_objects AS c),
h AS (SELECT i, ABS(CHECKSUM(i * 7919 + 17)) % 100 AS p, ABS(CHECKSUM(i * 104729 + 3)) % 100 AS q FROM n)
INSERT dbo.R_System (ResourceID, Name0, Client0, Obsolete0, Decommissioned0, Build01, Operating_System_Name_and0,
    Client_Version0, Full_Domain_Name0, Resource_Domain_OR_Workgr0, User_Name0, User_Domain0, Creation_Date0, Is_Virtual_Machine0, OSBranch01)
SELECT 16777216 + i, CONCAT(N'L8S', RIGHT(CONCAT(N'000000', i), 6)),
       CASE WHEN q < 4 THEN NULL ELSE 1 END,
       CASE WHEN q BETWEEN 4 AND 6 THEN 1 ELSE 0 END,
       CASE WHEN q = 7 THEN 1 ELSE 0 END,
       CASE WHEN p < 40 THEN N'10.0.26100' WHEN p < 65 THEN N'10.0.22631' WHEN p < 75 THEN N'10.0.22621'
            WHEN p < 85 THEN N'10.0.26200' WHEN p < 95 THEN N'10.0.19045' WHEN p < 98 THEN N'10.0.22000'
            ELSE N'10.0.17763' END,
       CASE WHEN p >= 98 THEN N'Microsoft Windows NT Server 10.0' ELSE N'Microsoft Windows NT Workstation 10.0' END,
       N'5.00.9135.1000', N'scale.example', N'SCALE', CONCAT(N'user', i % 20000), N'SCALE',
       DATEADD(DAY, -(ABS(CHECKSUM(i * 131)) % 1500), GETUTCDATE()), CASE WHEN p >= 98 THEN 1 ELSE 0 END,
       CASE WHEN p < 40 AND q % 50 = 0 THEN 2 WHEN p >= 98 THEN 2 ELSE 0 END
FROM h;
'@
@'
SET NOCOUNT ON;
INSERT dbo.GS_OPERATING_SYSTEM (ResourceID, Caption0, BuildNumber0, WindowsDirectory0, InstallDate0, LastBootUpTime0)
SELECT ResourceID, CASE WHEN Build01 = N'10.0.17763' THEN N'Microsoft Windows Server 2019 Standard'
                        WHEN Build01 = N'10.0.19045' THEN N'Microsoft Windows 10 Enterprise'
                        WHEN OSBranch01 = 2 THEN N'Microsoft Windows 11 Enterprise LTSC'
                        ELSE N'Microsoft Windows 11 Enterprise' END,
       SUBSTRING(Build01, 6, 10),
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

-- Makers and models named the way inventory names them: Lenovo's Model0 is a machine type, the name is in the
-- system product's Version0; HP and Dell put the name in Model0; servers are VMware virtual machines.
INSERT dbo.GS_COMPUTER_SYSTEM (ResourceID, Manufacturer0, Model0, TotalPhysicalMemory0)
SELECT o.ResourceID,
       CASE WHEN s.Is_Virtual_Machine0 = 1 THEN N'VMware, Inc.' WHEN o.ResourceID % 3 = 0 THEN N'Dell Inc.' WHEN o.ResourceID % 3 = 1 THEN N'LENOVO' ELSE N'HP' END,
       CASE WHEN s.Is_Virtual_Machine0 = 1 THEN N'VMware20,1'
            WHEN o.ResourceID % 3 = 0 THEN CONCAT(N'Latitude 5', 4 + o.ResourceID % 3, N'0')
            WHEN o.ResourceID % 3 = 1 THEN CONCAT(N'21', CHAR(65 + o.ResourceID % 6), N'5CTO1WW')
            ELSE CONCAT(N'HP EliteBook 840 G', 6 + o.ResourceID % 5, N' Notebook PC') END,
       CASE WHEN o.ResourceID % 4 = 0 THEN 8 ELSE 16 END * 1048576
FROM dbo.GS_OPERATING_SYSTEM AS o JOIN dbo.R_System AS s ON s.ResourceID = o.ResourceID;
INSERT dbo.GS_COMPUTER_SYSTEM_PRODUCT (ResourceID, IdentifyingNumber0, Version0)
SELECT ResourceID, CONCAT(N'SN', ResourceID),
       CASE WHEN Manufacturer0 = N'LENOVO' THEN CONCAT(N'ThinkPad L14 Gen ', 1 + ASCII(SUBSTRING(Model0, 3, 1)) - 65) ELSE N'' END
FROM dbo.GS_COMPUTER_SYSTEM;
INSERT dbo.GS_X86_PC_MEMORY (ResourceID, TotalPhysicalMemory0) SELECT ResourceID, TotalPhysicalMemory0 FROM dbo.GS_COMPUTER_SYSTEM;
INSERT dbo.GS_PC_BIOS (ResourceID, SerialNumber0, SMBIOSBIOSVersion0, ReleaseDate0)
SELECT ResourceID, CONCAT(N'SN', ResourceID), CONCAT(N'1.', ResourceID % 12, N'.0'), DATEADD(DAY, -(ResourceID % 12) * 60 - 30, CAST(GETDATE() AS date))
FROM dbo.GS_OPERATING_SYSTEM;
INSERT dbo.GS_FIRMWARE (ResourceID, UEFI0, SecureBoot0) SELECT ResourceID, 1, CASE WHEN ResourceID % 10 = 0 THEN 0 ELSE 1 END FROM dbo.GS_OPERATING_SYSTEM;
INSERT dbo.GS_TPM (ResourceID, SpecVersion0, IsActivated_InitialValue0, IsEnabled_InitialValue0)
SELECT ResourceID, N'2.0, 0, 1.59', CASE WHEN ResourceID % 40 = 0 THEN 0 ELSE 1 END, 1 FROM dbo.GS_OPERATING_SYSTEM;
-- About 1.7 devices per top user, so old and new laptops of one person can be paired (Hardware lifecycle).
INSERT dbo.GS_SYSTEM_CONSOLE_USAGE (ResourceID, TopConsoleUser0)
SELECT ResourceID, CONCAT(N'SCALE\user', ResourceID % (SELECT COUNT(*) * 6 / 10 + 7 FROM dbo.R_System)) FROM dbo.GS_OPERATING_SYSTEM;
INSERT dbo.UserMachineRelationship (MachineResourceID, UniqueUserName, RelationActive, CreationTime)
SELECT ResourceID, CONCAT(N'scale\user', ResourceID % 20000), 1, DATEADD(DAY, -(ResourceID % 300), GETDATE()) FROM dbo.GS_OPERATING_SYSTEM WHERE ResourceID % 5 <> 0;

INSERT dbo.GS_LOGICAL_DISK (ResourceID, DeviceID0, VolumeName0, FileSystem0, Size0, FreeSpace0, DriveType0, TimeStamp)
SELECT ResourceID, N'C:', N'OS', N'NTFS', 476000, 5000 + ABS(CHECKSUM(ResourceID * 47)) % 300000, 3, DATEADD(HOUR, -(ResourceID % 168), GETDATE()) FROM dbo.GS_OPERATING_SYSTEM;
INSERT dbo.GS_LOGICAL_DISK (ResourceID, DeviceID0, VolumeName0, FileSystem0, Size0, FreeSpace0, DriveType0, TimeStamp)
SELECT ResourceID, N'D:', N'Data', N'NTFS', 953000, 500000, 3, DATEADD(HOUR, -(ResourceID % 168), GETDATE()) FROM dbo.GS_OPERATING_SYSTEM WHERE ResourceID % 8 = 0;
-- Disk history: a C: row each week for 16 weeks, free space shrinking toward today's value.
WITH k AS (SELECT TOP (16) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS k FROM sys.all_objects)
INSERT dbo.HS_LOGICAL_DISK (ResourceID, DeviceID0, TimeStamp, FreeSpace0, Size0)
SELECT d.ResourceID, d.DeviceID0, DATEADD(DAY, -7 * k.k, d.TimeStamp), d.FreeSpace0 + k.k * (ABS(CHECKSUM(d.ResourceID * 73)) % 1500), d.Size0
FROM dbo.GS_LOGICAL_DISK AS d CROSS JOIN k WHERE d.DeviceID0 = N'C:';

-- About 85% report volumes; of those about 90% have the Windows drive protected.
INSERT dbo.GS_ENCRYPTABLE_VOLUME (ResourceID, DriveLetter0, ProtectionStatus0)
SELECT ResourceID, N'C:', CASE WHEN ABS(CHECKSUM(ResourceID * 53)) % 100 < 90 THEN 1 ELSE 0 END
FROM dbo.GS_OPERATING_SYSTEM WHERE ABS(CHECKSUM(ResourceID * 59)) % 100 < 85;

-- 30 programs per device with inventory.
WITH k AS (SELECT TOP (30) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS k FROM sys.all_objects)
INSERT dbo.Add_Remove_Programs (ResourceID, ProgramNo, DisplayName0, Publisher0, Version0, InstallDate0)
SELECT o.ResourceID, k.k, CONCAT(CASE WHEN k.k <= 5 THEN N'Microsoft Program ' ELSE N'Program ' END, (o.ResourceID + k.k * 7) % 400),
       CASE WHEN k.k <= 5 THEN N'Microsoft Corporation' ELSE CONCAT(N'Publisher ', k.k % 40) END,
       CONCAT(k.k % 9, N'.', o.ResourceID % 4, N'.0'), CONVERT(nvarchar(8), DATEADD(DAY, -((o.ResourceID + k.k) % 700), GETDATE()), 112)
FROM dbo.GS_OPERATING_SYSTEM AS o CROSS JOIN k;
'@
@'
SET NOCOUNT ON;
-- 80 update CIs (60 deployed, 5 expired, 3 bundles); a status row for each on 95% of clients.
WITH k AS (SELECT TOP (80) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS k FROM sys.all_objects)
INSERT dbo.UpdateCIs (CI_ID, CIType_ID, IsDeployed, IsExpired, ArticleID, DatePosted, Severity)
SELECT 16000000 + k, CASE WHEN k <= 3 THEN 8 ELSE 1 END, CASE WHEN k <= 60 THEN 1 ELSE 0 END, CASE WHEN k > 75 THEN 1 ELSE 0 END,
       CAST(5040000 + k AS nvarchar(64)), DATEADD(DAY, -3 * k, GETUTCDATE()),
       CASE k % 4 WHEN 0 THEN 10 WHEN 1 THEN 8 WHEN 2 THEN 6 ELSE NULL END FROM k;
INSERT dbo.LocalizedCIProperties_SiteLoc (CI_ID, DisplayName)
SELECT CI_ID, CONCAT(N'Scale update KB', ArticleID) FROM dbo.UpdateCIs;

-- A scan status row for the same clients, a few with an old scan or an error.
INSERT dbo.UpdateScanStatus (ResourceID, LastScanTime, LastErrorCode)
SELECT s.ResourceID, DATEADD(HOUR, -(CASE WHEN ABS(CHECKSUM(s.ResourceID * 79)) % 100 < 5 THEN 24 * 40 ELSE 0 END + s.ResourceID % 72), GETUTCDATE()),
       CASE WHEN ABS(CHECKSUM(s.ResourceID * 83)) % 100 < 2 THEN -2145124329 ELSE 0 END
FROM dbo.R_System AS s WHERE s.Client0 = 1 AND ABS(CHECKSUM(s.ResourceID * 71)) % 100 < 95;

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
'@
@'
SET NOCOUNT ON;
-- BitLocker details for the devices that report volumes (empty in many sites; filled here for the slow case).
INSERT dbo.GS_BITLOCKER_DETAILS (ResourceID, DriveLetter0, ProtectionStatus0, EncryptionMethod0, ConversionStatus0, Compliant0)
SELECT ResourceID, DriveLetter0, ProtectionStatus0, CASE WHEN ProtectionStatus0 = 1 THEN 7 ELSE 0 END,
       CASE WHEN ProtectionStatus0 = 1 THEN 1 ELSE 0 END, CASE WHEN ProtectionStatus0 = 1 THEN 1 ELSE 0 END
FROM dbo.GS_ENCRYPTABLE_VOLUME;

-- Up to three people signed in on each device, the newest within the last 60 days.
WITH k AS (SELECT TOP (3) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS k FROM sys.all_objects)
INSERT dbo.GS_SYSTEM_CONSOLE_USER (ResourceID, SystemConsoleUser0, LastConsoleUse0)
SELECT o.ResourceID, CONCAT(N'SCALE\user', (o.ResourceID + k.k * 7) % 20000),
       DATEADD(HOUR, -(k.k * 24 * 20 + ABS(CHECKSUM(o.ResourceID * 89)) % 1440), GETDATE())
FROM dbo.GS_OPERATING_SYSTEM AS o CROSS JOIN k WHERE k.k <= 1 + o.ResourceID % 3;

-- Windows' upgrade check: the UNV key plus verdicts for two releases; about 8% Red (processor).
INSERT dbo.GS_UPGRADE_EXPERIENCE_INDICATORS (ResourceID, Version0, UpgExU0, Reason0)
SELECT ResourceID, N'UNV', N'', N'' FROM dbo.GS_OPERATING_SYSTEM
UNION ALL
SELECT ResourceID, v.Version0, CASE WHEN ABS(CHECKSUM(ResourceID * 97)) % 100 < 8 THEN N'Red' ELSE N'Green' END,
       CASE WHEN ABS(CHECKSUM(ResourceID * 97)) % 100 < 8 THEN N'CpuFms,' ELSE N'None,' END
FROM dbo.GS_OPERATING_SYSTEM CROSS JOIN (VALUES (N'GE25H2'), (N'GE26H2')) AS v (Version0)
WHERE Caption0 NOT LIKE N'%Server%';

-- Pending restart flags: about 6% of clients.
INSERT dbo.CombinedDeviceResources (MachineID, ClientState)
SELECT ResourceID, CASE WHEN ABS(CHECKSUM(ResourceID * 101)) % 100 < 6 THEN 8 WHEN Client0 = 1 THEN 0 END FROM dbo.R_System;

-- 15 application deployments to the scale collections (the big ones get two) and 5 update groups.
WITH k AS (SELECT TOP (20) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS k FROM sys.all_objects)
INSERT dbo.DeploymentSummary (AssignmentID, CollectionID, SoftwareName, FeatureType, DeploymentIntent, DeploymentTime, NumberTargeted)
SELECT 16777300 + k.k, c.CollectionID,
       CASE WHEN k.k <= 15 THEN CONCAT(N'Scale App ', k.k) ELSE CONCAT(N'Scale updates ', k.k - 15) END,
       CASE WHEN k.k <= 15 THEN 1 ELSE 5 END, CASE WHEN k.k % 3 = 0 THEN 2 ELSE 1 END,
       DATEADD(DAY, -k.k * 5, GETUTCDATE()), c.MemberCount
FROM k JOIN dbo.Collections AS c ON c.CollectionID = CONCAT(N'L8S', RIGHT(CONCAT(N'00000', 31 - (k.k + 1) / 2 % 30), 5));

-- One status row per member client of each application deployment.
INSERT dbo.AppDeploymentAssetDetails (AssignmentID, MachineID, MachineName, UserName, DTName, AppStatusType, StartTime)
SELECT ds.AssignmentID, s.ResourceID, s.Name0, N'', CONCAT(ds.SoftwareName, N' - Windows Installer (*.msi file)'),
       CASE WHEN x.r < 85 THEN 1 WHEN x.r < 90 THEN 2 WHEN x.r < 93 THEN 3 WHEN x.r < 97 THEN 5 ELSE 4 END,
       DATEADD(MINUTE, -(ABS(CHECKSUM(s.ResourceID * 103 + ds.AssignmentID)) % 20000), GETUTCDATE())
FROM dbo.DeploymentSummary AS ds
JOIN dbo.FullCollectionMembership AS fcm ON fcm.CollectionID = ds.CollectionID
JOIN dbo.R_System AS s ON s.ResourceID = fcm.ResourceID AND s.Client0 = 1
CROSS APPLY (SELECT ABS(CHECKSUM(s.ResourceID * 107 + ds.AssignmentID)) % 100 AS r) AS x
WHERE ds.FeatureType = 1;
INSERT dbo.AppDeploymentErrorAssetDetails (AssignmentID, MachineID, UserName, ErrorCode)
SELECT AssignmentID, MachineID, UserName, CASE WHEN MachineID % 2 = 0 THEN 1603 ELSE -2016410860 END
FROM dbo.AppDeploymentAssetDetails WHERE AppStatusType = 5;

-- The optional boot collector on 60% of devices: a boot every two days for 30 days, 3% with a crash.
WITH k AS (SELECT TOP (15) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS k FROM sys.all_objects)
INSERT dbo.LAYER8_BOOT (ResourceID, BootStart0, BootTimeMs0, TimeStamp)
SELECT o.ResourceID, DATEADD(MINUTE, -(k.k * 2880 + o.ResourceID % 600), GETUTCDATE()),
       15000 + ABS(CHECKSUM(o.ResourceID * 109 + k.k)) % 90000, DATEADD(HOUR, -(o.ResourceID % 24), GETDATE())
FROM dbo.GS_OPERATING_SYSTEM AS o CROSS JOIN k WHERE ABS(CHECKSUM(o.ResourceID * 113)) % 100 < 60;
INSERT dbo.LAYER8_CRASH (ResourceID, DetectedAt0, Kind0, BugcheckCode0, BugcheckParameters0)
SELECT ResourceID, DATEADD(MINUTE, -(ResourceID % 40000), GETUTCDATE()),
       CASE WHEN ResourceID % 3 = 0 THEN N'Lost power or reset' ELSE N'Bugcheck' END,
       CASE WHEN ResourceID % 3 = 0 THEN NULL WHEN ResourceID % 2 = 0 THEN N'0x0000003B' ELSE N'0x0000009F' END,
       CASE WHEN ResourceID % 3 = 0 THEN NULL ELSE N'0x0000000000000003, 0xFFFFA00000000000, 0x0, 0x0' END
FROM (SELECT DISTINCT ResourceID FROM dbo.LAYER8_BOOT) AS b WHERE ABS(CHECKSUM(ResourceID * 127)) % 100 < 5;

-- Chassis: physical non-server devices are laptops (10) when ResourceID % 5 < 3 (60%), else desktops (3); VMs say 1.
INSERT dbo.GS_SYSTEM_ENCLOSURE (ResourceID, ChassisTypes0)
SELECT o.ResourceID, CASE WHEN s.Is_Virtual_Machine0 = 1 THEN 1 WHEN o.ResourceID % 5 < 3 THEN 10 ELSE 3 END
FROM dbo.GS_OPERATING_SYSTEM AS o JOIN dbo.R_System AS s ON s.ResourceID = o.ResourceID;
-- The stock Battery class on half the laptops, as most laptops fill it: design capacity sometimes, full charge
-- almost never (10% have both, which only counts where the root\wmi classes have no row).
INSERT dbo.GS_BATTERY (ResourceID, DeviceID0, DesignCapacity0, FullChargeCapacity0, Chemistry0, TimeStamp)
SELECT e.ResourceID, N'1 SMP 5B10W51867', CASE WHEN e.ResourceID % 7 < 3 THEN 57000 END,
       CASE WHEN e.ResourceID % 10 = 0 THEN 57000 * 70 / 100 END, 6, DATEADD(HOUR, -(e.ResourceID % 48), GETDATE())
FROM dbo.GS_SYSTEM_ENCLOSURE AS e WHERE e.ChassisTypes0 = 10 AND ABS(CHECKSUM(e.ResourceID, 149)) % 100 < 50;
-- The root\wmi battery classes (Battery-Health.mof) on 85% of laptops (the rest haven't inventoried since the
-- import). Health spread from 30% to 104%; 2% a second battery; 1% each: design 0, relative units (design 100),
-- full charge over 110%, no full charge row. 5% cycle count 0 (not reported). History: 70% have readings 200 and
-- 120 days ago (before a 90-day look-back), 10% only one 45 days ago (first seen after it), 20% none.
INSERT dbo.BATTERY_HEALTH_STATIC (ResourceID, InstanceName0, DesignedCapacity0, ManufactureName0, DeviceName0, SerialNumber0, Chemistry0, TimeStamp)
SELECT e.ResourceID, N'ACPI\PNP0C0A\1_0',
       CASE WHEN e.ResourceID % 100 = 1 THEN 0 WHEN e.ResourceID % 100 = 2 THEN 100 ELSE 57000 END,
       CASE e.ResourceID % 3 WHEN 0 THEN N'SMP' WHEN 1 THEN N'LGC' ELSE N'Celxpert' END, N'5B10W51867', CAST(1000 + e.ResourceID % 90000 AS nvarchar(20)),
       1313818956, DATEADD(HOUR, -(e.ResourceID % 48), GETDATE())
FROM dbo.GS_SYSTEM_ENCLOSURE AS e WHERE e.ChassisTypes0 = 10 AND ABS(CHECKSUM(e.ResourceID, 139)) % 100 < 85;
INSERT dbo.BATTERY_HEALTH_STATIC (ResourceID, InstanceName0, DesignedCapacity0, ManufactureName0, DeviceName0, Chemistry0, TimeStamp)
SELECT ResourceID, N'ACPI\PNP0C0A\2_0', 23000, N'SMP', N'Second', 542140748, TimeStamp
FROM dbo.BATTERY_HEALTH_STATIC WHERE ResourceID % 50 = 0;
INSERT dbo.BATTERY_HEALTH_FULL_CHARGE (ResourceID, InstanceName0, FullChargedCapacity0, TimeStamp)
SELECT ResourceID, InstanceName0,
       CASE WHEN ResourceID % 100 = 2 THEN 80 WHEN ResourceID % 100 = 3 THEN 57000 * 118 / 100
            WHEN InstanceName0 LIKE N'%2[_]0' THEN 23000 * (50 + ResourceID % 40) / 100
            ELSE 57000 * (30 + ABS(CHECKSUM(ResourceID, 131)) % 75) / 100 END, TimeStamp
FROM dbo.BATTERY_HEALTH_STATIC WHERE ResourceID % 100 <> 4;
INSERT dbo.BATTERY_HEALTH_CYCLES (ResourceID, InstanceName0, CycleCount0, TimeStamp)
SELECT ResourceID, InstanceName0, CASE WHEN ResourceID % 20 = 0 THEN 0 ELSE ABS(CHECKSUM(ResourceID, 137)) % 900 END, TimeStamp
FROM dbo.BATTERY_HEALTH_STATIC;
INSERT dbo.HS_BATTERY_HEALTH_FULL_CHARGE (ResourceID, InstanceName0, TimeStamp, FullChargedCapacity0)
SELECT f.ResourceID, f.InstanceName0, DATEADD(DAY, -d.d, f.TimeStamp), f.FullChargedCapacity0 + f.FullChargedCapacity0 * d.d / 2000
FROM dbo.BATTERY_HEALTH_FULL_CHARGE AS f CROSS JOIN (VALUES (200), (120)) AS d(d)
WHERE ABS(CHECKSUM(f.ResourceID, 151)) % 100 < 70;
INSERT dbo.HS_BATTERY_HEALTH_FULL_CHARGE (ResourceID, InstanceName0, TimeStamp, FullChargedCapacity0)
SELECT f.ResourceID, f.InstanceName0, DATEADD(DAY, -45, f.TimeStamp), f.FullChargedCapacity0 + f.FullChargedCapacity0 / 50
FROM dbo.BATTERY_HEALTH_FULL_CHARGE AS f
WHERE ABS(CHECKSUM(f.ResourceID, 151)) % 100 BETWEEN 70 AND 79;
-- 1% (ResourceID % 100 = 5) give no BatteryStaticData row but keep the full charge and cycles, as a Lenovo
-- did on Dec 19, 2026 when the class failed with "Generic failure".
DELETE FROM dbo.BATTERY_HEALTH_STATIC WHERE ResourceID % 100 = 5;

EXEC sys.sp_updatestats;

SELECT (SELECT COUNT(*) FROM dbo.R_System) AS Devices,
       (SELECT COUNT(*) FROM dbo.FullCollectionMembership) AS MembershipRows,
       (SELECT COUNT(*) FROM dbo.Collections) AS Collections,
       (SELECT COUNT_BIG(*) FROM dbo.UpdateComplianceStatus) AS UpdateRows,
       (SELECT COUNT_BIG(*) FROM dbo.AppDeploymentAssetDetails) AS AppRows;
'@
)
$last = $null
$null = Invoke-Sql master "ALTER DATABASE [$Database] SET COMPATIBILITY_LEVEL = $CompatibilityLevel"
foreach ($b in $batches) {
    $p = if ($b.Contains('@Devices')) { @{ '@Devices' = $Devices } } else { @{} }
    $last = Invoke-Sql $Database $b $p
}
$row = $last.Rows[0]
Write-Host ("Done in {0:N0} s: {1:N0} devices, {2:N0} collections, {3:N0} membership rows, {4:N0} update status rows, {5:N0} app status rows in {6} (compatibility level {7})." -f $watch.Elapsed.TotalSeconds, $row.Devices, $row.Collections, $row.MembershipRows, $row.UpdateRows, $row.AppRows, $Database, $CompatibilityLevel) -ForegroundColor Green
Write-Host "Time the queries: .\Reports\Test\Invoke-Layer8Queries.ps1 -SqlServer $SqlServer -Database $Database"
