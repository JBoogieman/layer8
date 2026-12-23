/*
Purpose:    Everything the Dashboard shows, in one result, so the page reads the site database once. The first
            row (Section 'Tiles') carries the tile figures; every other row belongs to a chart or list, named by
            Section: Build (devices per Windows build), Status (clients by health), Age (hardware age bands),
            Trend (Windows 11 share of workstations per week), FixHealth, FixDisk, FixRestart (10 devices each).
            The report shows each section through a filter on Section.
Parameters: @UserSIDs, @CollID
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001';
Times:      NewestHardwareInventory = WORKSTATION_STATUS.LastHWScan, the site server's local time. Health times
            (CH_ClientSummary.LastActiveTime) are UTC: compared with GETUTCDATE(), shown converted to the database
            server's time zone (At, FixHealth). LastBootUpTime0 (At, FixRestart) is the device's own local time.
            Trend weeks end at the database server's local time; OS inventory and its history (TimeStamp) are the
            site server's local time (as LOGICAL_DISK's, STYLE.md).
Tier:       default (BitLocker needs BitLocker management data or the Encryptable Volume class, V7; the trend
            needs hardware inventory history, which the site keeps for 90 days by default)
Notes:      The tiles use the same rules as the Executive summary (Devices, Client health, Patched, Windows 11,
            BitLocker, Not seen in 30 days) so the two pages agree, plus: Pending restart = CombinedDeviceResources.
            ClientState other than 0 (as Software updates); Low disk = under 10 GB free on C: (Disk space's
            default). Age = years since the device's serial number was first seen (Hardware lifecycle's rule).
            Trend: for each week, each workstation's Windows build from its newest OS inventory row (current or
            history) at or before that week's end; devices with no row that old aren't counted that week.
Speed:      Built in steps with temp tables, like Hardware lifecycle: the collection's valid clients first, then
            each ConfigMgr function read once into a small temp table (members only, except the serial-number
            step, which looks across the site), then the result from the temp tables. One dataset for the whole
            page, because SSRS runs each dataset on its own connection and temp tables don't cross connections.
*/
SET NOCOUNT ON;
DROP TABLE IF EXISTS #Members, #Health, #CIs, #Upd, #OS, #BLD, #EV, #Disk, #Restart, #WS, #Bios, #SysProduct, #SiteBios, #SiteSystems, #SiteSysProduct, #SiteSerials, #MemberSerials, #Serials, #Obs, #Base;

-- 1. The collection's valid clients (V1).
SELECT sys.ResourceID, sys.Name0 AS Device, sys.Build01, sys.Operating_System_Name_and0 AS OsName, sys.Creation_Date0 AS FirstSeen
INTO #Members
FROM dbo.fn_rbac_FullCollectionMembership(@UserSIDs) AS fcm
INNER JOIN dbo.fn_rbac_R_System(@UserSIDs) AS sys
    ON sys.ResourceID = fcm.ResourceID
WHERE fcm.CollectionID = @CollID
  AND sys.Client0 = 1
  AND ISNULL(sys.Obsolete0, 0) = 0
  AND ISNULL(sys.Decommissioned0, 0) = 0
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Members ON #Members (ResourceID);

-- 2. One temp table per source, members only.
SELECT x.ResourceID, x.ClientActiveStatus, x.ClientStateDescription, x.LastActiveTime
INTO #Health
FROM dbo.fn_rbac_CH_ClientSummary(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Health ON #Health (ResourceID);

-- Updates (V5): the update CIs that count, then each member's required ones among them.
SELECT ci.CI_ID, CASE WHEN ci.IsDeployed = 1 AND ci.IsExpired = 0 THEN 1 ELSE 0 END AS Counts
INTO #CIs
FROM dbo.fn_rbac_UpdateCIs(@UserSIDs) AS ci
WHERE ci.CIType_ID IN (1, 8);
CREATE CLUSTERED INDEX IX_CIs ON #CIs (CI_ID);

SELECT ucs.ResourceID, SUM(CASE WHEN ucs.Status = 2 AND c.Counts = 1 THEN 1 ELSE 0 END) AS MissingDeployed
INTO #Upd
FROM dbo.fn_rbac_UpdateComplianceStatus(@UserSIDs) AS ucs
INNER JOIN #CIs AS c
    ON c.CI_ID = ucs.CI_ID
WHERE ucs.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
GROUP BY ucs.ResourceID
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Upd ON #Upd (ResourceID);

SELECT x.ResourceID, x.Caption0, x.BuildNumber0, x.WindowsDirectory0, x.LastBootUpTime0, x.TimeStamp
INTO #OS
FROM dbo.fn_rbac_GS_OPERATING_SYSTEM(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_OS ON #OS (ResourceID);

-- BitLocker (V7): both sources, members only; matched to the Windows drive below.
SELECT x.ResourceID, x.DriveLetter0, x.ProtectionStatus0
INTO #BLD
FROM dbo.fn_rbac_GS_BITLOCKER_DETAILS(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_BLD ON #BLD (ResourceID);

SELECT x.ResourceID, x.DriveLetter0, x.ProtectionStatus0
INTO #EV
FROM dbo.fn_rbac_GS_ENCRYPTABLE_VOLUME(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_EV ON #EV (ResourceID);

SELECT x.ResourceID, x.DeviceID0, x.FreeSpace0, x.Size0
INTO #Disk
FROM dbo.fn_rbac_GS_LOGICAL_DISK(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Disk ON #Disk (ResourceID);

SELECT x.MachineID AS ResourceID, x.ClientState
INTO #Restart
FROM dbo.fn_rbac_CombinedDeviceResources(@UserSIDs) AS x
WHERE x.MachineID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Restart ON #Restart (ResourceID);

SELECT x.ResourceID, x.LastHWScan
INTO #WS
FROM dbo.fn_rbac_GS_WORKSTATION_STATUS(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_WS ON #WS (ResourceID);

-- Serial numbers for the age bands (Hardware lifecycle's rule): members' serials, then every record in the site
-- with one of them, through indexed temp tables (fast at compatibility level 110).
SELECT x.ResourceID, x.SerialNumber0
INTO #Bios
FROM dbo.fn_rbac_GS_PC_BIOS(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Bios ON #Bios (ResourceID);

SELECT x.ResourceID, x.IdentifyingNumber0
INTO #SysProduct
FROM dbo.fn_rbac_GS_COMPUTER_SYSTEM_PRODUCT(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_SysProduct ON #SysProduct (ResourceID);

SELECT bi.ResourceID, bi.SerialNumber0
INTO #SiteBios
FROM dbo.fn_rbac_GS_PC_BIOS(@UserSIDs) AS bi
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_SiteBios ON #SiteBios (ResourceID);

SELECT r.ResourceID, r.Creation_Date0
INTO #SiteSystems
FROM dbo.fn_rbac_R_System(@UserSIDs) AS r
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_SiteSystems ON #SiteSystems (ResourceID);

SELECT p.ResourceID, p.IdentifyingNumber0
INTO #SiteSysProduct
FROM dbo.fn_rbac_GS_COMPUTER_SYSTEM_PRODUCT(@UserSIDs) AS p
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_SiteSysProduct ON #SiteSysProduct (ResourceID);

SELECT ISNULL(NULLIF(LTRIM(RTRIM(p.IdentifyingNumber0)), N''), bi.SerialNumber0) AS Serial, r.Creation_Date0
INTO #SiteSerials
FROM #SiteBios AS bi
INNER JOIN #SiteSystems AS r
    ON r.ResourceID = bi.ResourceID
LEFT JOIN #SiteSysProduct AS p
    ON p.ResourceID = bi.ResourceID;
CREATE CLUSTERED INDEX IX_SiteSerials ON #SiteSerials (Serial);

-- 3. One row per member with everything the page counts.
SELECT
    m.ResourceID,
    m.Device,
    m.FirstSeen,
    CASE WHEN m.OsName LIKE N'%Workstation%' THEN 1 ELSE 0 END AS IsWorkstation,
    CASE WHEN TRY_CAST(PARSENAME(m.Build01, 1) AS int) >= 22000 THEN 1 ELSE 0 END AS IsWindows11,
    REPLACE(ISNULL(os.Caption0, N'(no inventory)'), N'Microsoft ', N'') + CASE WHEN m.Build01 IS NULL THEN N'' ELSE N' ' + m.Build01 END AS BuildLabel,
    CASE WHEN h.ResourceID IS NULL THEN 3 WHEN h.ClientActiveStatus = 1 THEN 1 ELSE 2 END AS StatusOrder,
    h.ClientStateDescription,
    h.LastActiveTime,
    u.ResourceID AS UpdRow,
    u.MissingDeployed,
    COALESCE(
        (SELECT TOP (1) b.ProtectionStatus0 FROM #BLD AS b WHERE b.ResourceID = m.ResourceID AND b.DriveLetter0 = LEFT(os.WindowsDirectory0, 2)),
        (SELECT TOP (1) e.ProtectionStatus0 FROM #EV AS e WHERE e.ResourceID = m.ResourceID AND e.DriveLetter0 = LEFT(os.WindowsDirectory0, 2))) AS Protection,
    (SELECT TOP (1) d.FreeSpace0 / 1024.0 FROM #Disk AS d WHERE d.ResourceID = m.ResourceID AND d.DeviceID0 = N'C:') AS FreeGB,
    (SELECT TOP (1) d.Size0 / 1024.0 FROM #Disk AS d WHERE d.ResourceID = m.ResourceID AND d.DeviceID0 = N'C:') AS SizeGB,
    r.ClientState,
    os.LastBootUpTime0 AS LastBoot,
    ws.LastHWScan,
    (SELECT TOP (1) ISNULL(NULLIF(LTRIM(RTRIM(sp.IdentifyingNumber0)), N''), bi.SerialNumber0)
     FROM #Bios AS bi LEFT JOIN #SysProduct AS sp ON sp.ResourceID = bi.ResourceID
     WHERE bi.ResourceID = m.ResourceID) AS Serial
INTO #Base
FROM #Members AS m
LEFT JOIN #Health AS h
    ON h.ResourceID = m.ResourceID
LEFT JOIN #Upd AS u
    ON u.ResourceID = m.ResourceID
LEFT JOIN #OS AS os
    ON os.ResourceID = m.ResourceID
LEFT JOIN #Restart AS r
    ON r.ResourceID = m.ResourceID
LEFT JOIN #WS AS ws
    ON ws.ResourceID = m.ResourceID;
CREATE CLUSTERED INDEX IX_Base ON #Base (ResourceID);

SELECT DISTINCT b.Serial
INTO #MemberSerials
FROM #Base AS b
WHERE b.Serial IS NOT NULL;
CREATE CLUSTERED INDEX IX_MemberSerials ON #MemberSerials (Serial);

SELECT ss.Serial, MIN(ss.Creation_Date0) AS FirstSeenEver
INTO #Serials
FROM #SiteSerials AS ss
INNER JOIN #MemberSerials AS ms
    ON ms.Serial = ss.Serial
WHERE ss.Serial NOT IN (N'0', N'None', N'Default string', N'To be filled by O.E.M.', N'System Serial Number', N'Not Specified')
GROUP BY ss.Serial;
CREATE CLUSTERED INDEX IX_Serials ON #Serials (Serial);

-- OS inventory observations for the trend: current row and history, workstations only.
SELECT x.ResourceID, x.TimeStamp, x.BuildNumber0
INTO #Obs
FROM (
    SELECT o.ResourceID, o.TimeStamp, o.BuildNumber0
    FROM #OS AS o
    WHERE o.ResourceID IN (SELECT b.ResourceID FROM #Base AS b WHERE b.IsWorkstation = 1)
    UNION ALL
    SELECT h.ResourceID, h.TimeStamp, h.BuildNumber0
    FROM dbo.v_HS_OPERATING_SYSTEM AS h
    WHERE h.ResourceID IN (SELECT b.ResourceID FROM #Base AS b WHERE b.IsWorkstation = 1)
) AS x
WHERE x.TimeStamp IS NOT NULL
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Obs ON #Obs (ResourceID, TimeStamp);

-- 4. The page.
WITH
Weeks AS (
    SELECT w.k, DATEADD(DAY, -7 * w.k, GETDATE()) AS WeekEnd
    FROM (VALUES (0), (1), (2), (3), (4), (5), (6), (7), (8), (9), (10), (11), (12)) AS w (k)
),
Spans AS (
    SELECT o.ResourceID, o.TimeStamp AS ValidFrom, o.BuildNumber0,
           LEAD(o.TimeStamp) OVER (PARTITION BY o.ResourceID ORDER BY o.TimeStamp) AS ValidTo
    FROM #Obs AS o
),
Trend AS (
    SELECT w.k, w.WeekEnd,
           COUNT(*) AS Counted,
           SUM(CASE WHEN TRY_CAST(s.BuildNumber0 AS int) >= 22000 THEN 1 ELSE 0 END) AS OnWindows11
    FROM Weeks AS w
    INNER JOIN Spans AS s
        ON s.ValidFrom <= w.WeekEnd AND (s.ValidTo IS NULL OR s.ValidTo > w.WeekEnd)
    GROUP BY w.k, w.WeekEnd
),
Aged AS (
    SELECT CAST(DATEDIFF(DAY, ISNULL(sr.FirstSeenEver, b.FirstSeen), GETUTCDATE()) / 365.25 AS decimal(4, 1)) AS AgeYears
    FROM #Base AS b
    LEFT JOIN #Serials AS sr
        ON sr.Serial = b.Serial
),
Builds AS (
    SELECT b.BuildLabel, COUNT(*) AS Devices, ROW_NUMBER() OVER (ORDER BY COUNT(*) DESC, b.BuildLabel) AS Pos
    FROM #Base AS b
    GROUP BY b.BuildLabel
),
FixHealth AS (
    SELECT b.Device,
           CASE b.StatusOrder WHEN 3 THEN N'No health data' WHEN 2 THEN N'Inactive' ELSE N'Failing health checks' END AS Detail,
           DATEADD(MINUTE, DATEDIFF(MINUTE, GETUTCDATE(), GETDATE()), b.LastActiveTime) AS At,
           ROW_NUMBER() OVER (ORDER BY b.StatusOrder DESC, b.LastActiveTime, b.Device) AS Pos
    FROM #Base AS b
    WHERE b.StatusOrder <> 1 OR b.ClientStateDescription LIKE N'%/Fail%'
),
FixDisk AS (
    SELECT b.Device, CAST(b.FreeGB AS decimal(9, 1)) AS FreeGB,
           CONCAT(CAST(CAST(100.0 * b.FreeGB / NULLIF(b.SizeGB, 0) AS decimal(5, 1)) AS nvarchar(10)), N'% of ',
                  CAST(CAST(b.SizeGB AS decimal(9, 0)) AS nvarchar(10)), N' GB free') AS Detail,
           ROW_NUMBER() OVER (ORDER BY b.FreeGB, b.Device) AS Pos
    FROM #Base AS b
    WHERE b.FreeGB IS NOT NULL
),
FixRestart AS (
    SELECT b.Device, b.LastBoot,
           STUFF(CASE WHEN b.ClientState & 1 = 1 THEN N', ConfigMgr' ELSE N'' END
               + CASE WHEN b.ClientState & 2 = 2 THEN N', file rename' ELSE N'' END
               + CASE WHEN b.ClientState & 4 = 4 THEN N', Windows Update' ELSE N'' END
               + CASE WHEN b.ClientState & 8 = 8 THEN N', Windows feature' ELSE N'' END
               + CASE WHEN b.ClientState & 15 = 0 THEN N', other' ELSE N'' END, 1, 2, N'') AS Detail,
           ROW_NUMBER() OVER (ORDER BY CASE WHEN b.LastBoot IS NULL THEN 1 ELSE 0 END, b.LastBoot, b.Device) AS Pos
    FROM #Base AS b
    WHERE b.ClientState <> 0
),
PageRows AS (
    SELECT N'Tiles' AS Section, 0 AS SectionOrder, 0 AS Sort, CAST(NULL AS nvarchar(256)) AS Label, CAST(NULL AS decimal(9, 1)) AS Value,
           CAST(NULL AS int) AS Counted, CAST(NULL AS nvarchar(256)) AS Device, CAST(NULL AS nvarchar(256)) AS Detail,
           CAST(NULL AS datetime) AS At, CAST(NULL AS nvarchar(20)) AS DrillFilter,
           COUNT(*) AS Devices,
           CAST(100.0 * SUM(CASE WHEN b.StatusOrder = 1 THEN 1 ELSE 0 END) / NULLIF(COUNT(*), 0) AS decimal(5, 1)) AS HealthPercent,
           CAST(100.0 * SUM(CASE WHEN b.MissingDeployed = 0 THEN 1 ELSE 0 END) / NULLIF(COUNT(b.UpdRow), 0) AS decimal(5, 1)) AS PatchPercent,
           COUNT(b.UpdRow) AS PatchReporting,
           CAST(100.0 * SUM(CASE WHEN b.IsWorkstation = 1 AND b.IsWindows11 = 1 THEN 1 ELSE 0 END)
                / NULLIF(SUM(b.IsWorkstation), 0) AS decimal(5, 1)) AS Windows11Percent,
           SUM(b.IsWorkstation) AS Workstations,
           CAST(100.0 * SUM(CASE WHEN b.Protection = 1 THEN 1 ELSE 0 END) / NULLIF(COUNT(b.Protection), 0) AS decimal(5, 1)) AS BitLockerPercent,
           COUNT(b.Protection) AS BitLockerReporting,
           SUM(CASE WHEN b.ClientState <> 0 THEN 1 ELSE 0 END) AS PendingRestart,
           SUM(CASE WHEN b.FreeGB < 10 THEN 1 ELSE 0 END) AS LowDisk,
           SUM(CASE WHEN b.LastActiveTime < DATEADD(DAY, -30, GETUTCDATE()) THEN 1 ELSE 0 END) AS NotSeen30Days,
           MAX(b.LastHWScan) AS NewestHardwareInventory,
           (SELECT MIN(o.TimeStamp) FROM #Obs AS o) AS TrendFrom
    FROM #Base AS b
    UNION ALL
    SELECT N'Build', 1, bl.Pos, bl.BuildLabel, bl.Devices, NULL, NULL, NULL, NULL, NULL,
           NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL
    FROM Builds AS bl
    WHERE bl.Pos <= 9
    UNION ALL
    SELECT N'Build', 1, 10, N'Other builds', SUM(bl.Devices), NULL, NULL, NULL, NULL, NULL,
           NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL
    FROM Builds AS bl
    WHERE bl.Pos > 9
    HAVING COUNT(*) > 0
    UNION ALL
    SELECT N'Status', 2, s.StatusOrder, s.Status, COUNT(b.ResourceID), NULL, NULL, NULL, NULL, s.DrillFilter,
           NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL
    FROM (VALUES (1, N'Active', N'Active'), (2, N'Inactive', N'InactiveOnly'), (3, N'No health data', N'NoData')) AS s (StatusOrder, Status, DrillFilter)
    LEFT JOIN #Base AS b
        ON b.StatusOrder = s.StatusOrder
    GROUP BY s.StatusOrder, s.Status, s.DrillFilter
    UNION ALL
    SELECT N'Age', 3, a.BandOrder, a.Band, COUNT(g.AgeYears), NULL, NULL, NULL, NULL, NULL,
           NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL
    FROM (VALUES (1, N'Under 3 years', 0.0, 3.0), (2, N'3 to 4 years', 3.0, 4.0), (3, N'4 to 5 years', 4.0, 5.0), (4, N'5 years or more', 5.0, 999.0)) AS a (BandOrder, Band, FromYears, ToYears)
    LEFT JOIN Aged AS g
        ON g.AgeYears >= a.FromYears AND g.AgeYears < a.ToYears
    GROUP BY a.BandOrder, a.Band
    UNION ALL
    SELECT N'Trend', 4, 12 - t.k, NULL, CAST(100.0 * t.OnWindows11 / NULLIF(t.Counted, 0) AS decimal(9, 1)), t.Counted, NULL, NULL, t.WeekEnd, NULL,
           NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL
    FROM Trend AS t
    UNION ALL
    SELECT N'FixHealth', 5, fh.Pos, NULL, NULL, NULL, fh.Device, fh.Detail, fh.At, NULL,
           NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL
    FROM FixHealth AS fh
    WHERE fh.Pos <= 10
    UNION ALL
    SELECT N'FixDisk', 6, fd.Pos, NULL, fd.FreeGB, NULL, fd.Device, fd.Detail, NULL, NULL,
           NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL
    FROM FixDisk AS fd
    WHERE fd.Pos <= 10
    UNION ALL
    SELECT N'FixRestart', 7, fr.Pos, NULL, NULL, NULL, fr.Device, fr.Detail, fr.LastBoot, NULL,
           NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL
    FROM FixRestart AS fr
    WHERE fr.Pos <= 10
)
SELECT r.Section, r.Sort, r.Label, r.Value, r.Counted, r.Device, r.Detail, r.At, r.DrillFilter,
       r.Devices, r.HealthPercent, r.PatchPercent, r.PatchReporting, r.Windows11Percent, r.Workstations,
       r.BitLockerPercent, r.BitLockerReporting, r.PendingRestart, r.LowDisk, r.NotSeen30Days, r.NewestHardwareInventory, r.TrendFrom
FROM PageRows AS r
ORDER BY r.SectionOrder, r.Sort;

DROP TABLE IF EXISTS #Members, #Health, #CIs, #Upd, #OS, #BLD, #EV, #Disk, #Restart, #WS, #Bios, #SysProduct, #SiteBios, #SiteSystems, #SiteSysProduct, #SiteSerials, #MemberSerials, #Serials, #Obs, #Base;
