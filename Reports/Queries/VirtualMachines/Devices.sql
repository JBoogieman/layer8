/*
Purpose:    Every virtual machine in the collection: what it runs on, the host it last reported, Windows, processors,
            memory, and whether it still checks in.
Parameters: @UserSIDs, @CollID, @IdleDays (text; days without contact before a virtual machine counts as quiet, 30 if blank)
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001', @IdleDays nvarchar(5) = N'30';
Times:      LastActive = CH_ClientSummary.LastActiveTime (UTC), compared with GETUTCDATE() and shown in the database
            server's time zone.
Tier:       default
Notes:      Virtual = the site's own flag, or a hardware name a hypervisor uses (some, Proxmox/KVM for one, aren't
            flagged). Platform comes from the maker and model; a Hyper-V machine with Azure's fixed chassis asset
            tag is Azure. Host name: only Hyper-V tells its guests which host they are on (the Virtual Machine
            inventory classes, or discovery), so other platforms say "not reported". Processors = logical ones.
Speed:      Members first, then each ConfigMgr function read once into a temp table (virtual machines only).
*/
SET NOCOUNT ON;
DROP TABLE IF EXISTS #All, #Hw, #Tags, #Members, #Hosts, #Os, #Cpu, #Mem, #Health;

SELECT sys.ResourceID, sys.Name0 AS Device, sys.Is_Virtual_Machine0 AS Flag, sys.Virtual_Machine_Host_Name0 AS DiscHost
INTO #All
FROM dbo.fn_rbac_FullCollectionMembership(@UserSIDs) AS fcm
INNER JOIN dbo.fn_rbac_R_System(@UserSIDs) AS sys
    ON sys.ResourceID = fcm.ResourceID
WHERE fcm.CollectionID = @CollID
  AND sys.Client0 = 1
  AND ISNULL(sys.Obsolete0, 0) = 0
  AND ISNULL(sys.Decommissioned0, 0) = 0
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_All ON #All (ResourceID);

SELECT x.ResourceID, LTRIM(RTRIM(x.Manufacturer0)) AS Maker, LTRIM(RTRIM(x.Model0)) AS Model
INTO #Hw
FROM dbo.fn_rbac_GS_COMPUTER_SYSTEM(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT a.ResourceID FROM #All AS a)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Hw ON #Hw (ResourceID);

SELECT x.ResourceID, MAX(x.SMBIOSAssetTag0) AS AssetTag
INTO #Tags
FROM dbo.fn_rbac_GS_SYSTEM_ENCLOSURE(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT a.ResourceID FROM #All AS a)
GROUP BY x.ResourceID
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Tags ON #Tags (ResourceID);

-- The virtual ones, with their platform.
SELECT v.ResourceID, v.Device, v.DiscHost, v.Model, v.Platform
INTO #Members
FROM (
    SELECT
        a.ResourceID, a.Device, a.DiscHost, a.Flag, ISNULL(NULLIF(hw.Model, N''), N'Unknown') AS Model,
        CASE
            WHEN hw.Model LIKE N'Cloud PC%'                                                   THEN N'Windows 365'
            WHEN hw.Maker LIKE N'Microsoft%' AND hw.Model LIKE N'Virtual Machine%'
                 AND t.AssetTag = N'7783-7084-3265-9085-8269-3286-77'                         THEN N'Azure'
            WHEN hw.Maker LIKE N'Microsoft%' AND hw.Model LIKE N'Virtual Machine%'            THEN N'Hyper-V'
            WHEN hw.Maker LIKE N'VMware%' OR hw.Model LIKE N'VMware%'                         THEN N'VMware'
            WHEN hw.Maker LIKE N'innotek%' OR hw.Model LIKE N'VirtualBox%'                    THEN N'VirtualBox'
            WHEN hw.Maker LIKE N'Amazon EC2%'                                                 THEN N'Amazon EC2'
            WHEN hw.Maker LIKE N'Google%' AND hw.Model LIKE N'Google Compute%'                THEN N'Google Cloud'
            WHEN hw.Maker LIKE N'Nutanix%'                                                    THEN N'Nutanix'
            WHEN hw.Maker LIKE N'Xen%' OR hw.Model LIKE N'HVM domU%'                          THEN N'Xen'
            WHEN hw.Maker LIKE N'Parallels%'                                                  THEN N'Parallels'
            WHEN hw.Maker LIKE N'QEMU%' OR hw.Model LIKE N'KVM%' OR hw.Model LIKE N'Standard PC (%' THEN N'KVM / Proxmox'
        END AS Platform
    FROM #All AS a
    LEFT JOIN #Hw AS hw ON hw.ResourceID = a.ResourceID
    LEFT JOIN #Tags AS t ON t.ResourceID = a.ResourceID
) AS v
WHERE v.Flag = 1 OR v.Platform IS NOT NULL;
CREATE CLUSTERED INDEX IX_Members ON #Members (ResourceID);

SELECT h.ResourceID, MAX(NULLIF(LTRIM(RTRIM(h.HostName)), N'')) AS HostName
INTO #Hosts
FROM (
    SELECT x.ResourceID, x.PhysicalHostName0 AS HostName FROM dbo.fn_rbac_GS_VIRTUAL_MACHINE_64(@UserSIDs) AS x
    WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
    UNION ALL
    SELECT x.ResourceID, x.PhysicalHostName0 FROM dbo.fn_rbac_GS_VIRTUAL_MACHINE(@UserSIDs) AS x
    WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
) AS h
GROUP BY h.ResourceID
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Hosts ON #Hosts (ResourceID);

SELECT x.ResourceID, x.Caption0
INTO #Os
FROM dbo.fn_rbac_GS_OPERATING_SYSTEM(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Os ON #Os (ResourceID);

SELECT x.ResourceID, SUM(x.NumberOfLogicalProcessors0) AS Cpus
INTO #Cpu
FROM dbo.fn_rbac_GS_PROCESSOR(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
GROUP BY x.ResourceID
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Cpu ON #Cpu (ResourceID);

SELECT x.ResourceID, x.TotalPhysicalMemory0
INTO #Mem
FROM dbo.fn_rbac_GS_X86_PC_MEMORY(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Mem ON #Mem (ResourceID);

SELECT x.ResourceID, x.LastActiveTime, x.ClientActiveStatus
INTO #Health
FROM dbo.fn_rbac_CH_ClientSummary(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Health ON #Health (ResourceID);

SELECT
    m.Device,
    ISNULL(m.Platform, N'Other') AS Platform,
    COALESCE(h.HostName, NULLIF(LTRIM(RTRIM(m.DiscHost)), N''), N'(not reported)') AS HostName,
    REPLACE(o.Caption0, N'Microsoft ', N'') AS Windows,
    c.Cpus,
    CAST(ROUND(mem.TotalPhysicalMemory0 / 1048576.0, 0) AS int) AS RamGB,
    m.Model,
    DATEADD(MINUTE, DATEDIFF(MINUTE, GETUTCDATE(), GETDATE()), ch.LastActiveTime) AS LastActive,
    CASE WHEN ch.LastActiveTime >= DATEADD(DAY, -d.Days, GETUTCDATE()) THEN N'In use' WHEN ch.LastActiveTime IS NULL THEN N'No contact data' ELSE N'Quiet' END AS Status,
    CASE WHEN ch.LastActiveTime < DATEADD(DAY, -d.Days, GETUTCDATE()) THEN 1 ELSE 0 END AS IsQuiet,
    CASE WHEN o.Caption0 LIKE N'%Server%' THEN 1 ELSE 0 END AS IsServer,
    CASE WHEN o.Caption0 NOT LIKE N'%Server%' THEN 1 ELSE 0 END AS IsDesktop
FROM #Members AS m
CROSS JOIN (SELECT ISNULL(NULLIF(TRY_CAST(@IdleDays AS int), 0), 30) AS Days) AS d
LEFT JOIN #Hosts AS h ON h.ResourceID = m.ResourceID
LEFT JOIN #Os AS o ON o.ResourceID = m.ResourceID
LEFT JOIN #Cpu AS c ON c.ResourceID = m.ResourceID
LEFT JOIN #Mem AS mem ON mem.ResourceID = m.ResourceID
LEFT JOIN #Health AS ch ON ch.ResourceID = m.ResourceID
ORDER BY Platform, HostName, m.Device;

DROP TABLE IF EXISTS #All, #Hw, #Tags, #Members, #Hosts, #Os, #Cpu, #Mem, #Health;
