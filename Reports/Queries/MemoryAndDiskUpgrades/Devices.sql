/*
Purpose:    One row per physical valid client device in the collection: how much memory it has and how it's fitted,
            whether it runs on a spinning disk only, and which upgrade would help.
Parameters: @UserSIDs, @CollID, @MinRam (GB, less than this needs memory)
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001', @MinRam nvarchar(5) = N'16';
Times:      InventoryAt = WORKSTATION_STATUS.LastHWScan, the site server's local time, shown as is.
Tier:       default (the Memory, Physical Memory and Physical Disk classes)
Notes:      Memory is the size of the sticks added up (PHYSICAL_MEMORY.Capacity0, MB), else Windows' total
            (X86_PC_MEMORY.TotalPhysicalMemory0, KB) rounded up to a whole GB. Inventory doesn't hold free memory slots or
            whether the memory is soldered on, so check the model before buying. Spinning only = at least one internal
            spinning disk and no SSD; which disk Windows is on isn't in inventory, so a device with both isn't counted.
            Virtual machines are left out.
Speed:      Members first, then each ConfigMgr function read once into a temp table (members only).
*/
SET NOCOUNT ON;
DROP TABLE IF EXISTS #Members, #Models, #Sticks, #Total, #Disks, #Scan, #Usage;

SELECT sys.ResourceID, sys.Name0 AS Device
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

WITH
--#include ModelNames
SELECT mn.ResourceID, mn.Model, mn.IsVirtual
INTO #Models
FROM ModelNames AS mn
WHERE mn.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Models ON #Models (ResourceID);

SELECT x.ResourceID, x.Capacity0, x.Speed0
INTO #Sticks
FROM dbo.fn_rbac_GS_PHYSICAL_MEMORY(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
  AND x.Capacity0 > 0
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Sticks ON #Sticks (ResourceID);

SELECT x.ResourceID, x.TotalPhysicalMemory0
INTO #Total
FROM dbo.fn_rbac_GS_X86_PC_MEMORY(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Total ON #Total (ResourceID);

SELECT x.ResourceID, x.MediaType0, x.Size0
INTO #Disks
FROM dbo.fn_rbac_GS_PHYSICAL_DISK(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
  AND ISNULL(x.BusType0, 0) NOT IN (7, 12, 14, 15)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Disks ON #Disks (ResourceID);

SELECT x.ResourceID, x.LastHWScan
INTO #Scan
FROM dbo.fn_rbac_GS_WORKSTATION_STATUS(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Scan ON #Scan (ResourceID);

SELECT x.ResourceID, x.TopConsoleUser0
INTO #Usage
FROM dbo.fn_rbac_GS_SYSTEM_CONSOLE_USAGE(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Usage ON #Usage (ResourceID);

WITH Stick_sizes AS (
    SELECT s.ResourceID, s.Capacity0, COUNT(*) AS Sticks, MAX(s.Speed0) AS Speed
    FROM #Sticks AS s
    GROUP BY s.ResourceID, s.Capacity0
),
Memory AS (
    SELECT z.ResourceID, SUM(z.Capacity0 * z.Sticks) / 1024.0 AS StickGB, SUM(z.Sticks) AS Sticks, MAX(z.Speed) AS Speed,
           STRING_AGG(CONCAT(z.Sticks, N' x ', CAST(ROUND(z.Capacity0 / 1024.0, 0) AS int), N' GB'), N' + ') WITHIN GROUP (ORDER BY z.Capacity0 DESC) AS Fitted
    FROM Stick_sizes AS z
    GROUP BY z.ResourceID
),
Disk_kinds AS (
    SELECT d.ResourceID,
           MAX(CASE WHEN d.MediaType0 = 3 THEN 1 ELSE 0 END) AS HasSpinning,
           MAX(CASE WHEN d.MediaType0 IN (4, 5) THEN 1 ELSE 0 END) AS HasSsd,
           MAX(CASE WHEN ISNULL(d.MediaType0, 0) NOT IN (3, 4, 5) THEN 1 ELSE 0 END) AS HasUnknown,
           SUM(d.Size0) / 1000000000.0 AS DiskGB
    FROM #Disks AS d
    GROUP BY d.ResourceID
),
Device_rows AS (
    SELECT
        m.Device,
        ISNULL(mn.Model, N'Unknown') AS Model,
        NULLIF(LTRIM(RTRIM(u.TopConsoleUser0)), N'') AS TopUser,
        COALESCE(mem.StickGB, CEILING(t.TotalKB / 1048576.0)) AS MemoryGB,
        mem.Fitted,
        mem.Speed AS MemorySpeed,
        CASE WHEN dk.ResourceID IS NULL THEN NULL WHEN dk.HasSpinning = 1 AND dk.HasSsd = 1 THEN N'SSD and spinning'
             WHEN dk.HasSsd = 1 THEN N'SSD' WHEN dk.HasSpinning = 1 AND dk.HasUnknown = 0 THEN N'Spinning only' ELSE N'Not reported' END AS Disks,
        dk.DiskGB,
        sc.LastHWScan AS InventoryAt
    FROM #Members AS m
    LEFT JOIN #Models AS mn ON mn.ResourceID = m.ResourceID
    LEFT JOIN #Usage AS u ON u.ResourceID = m.ResourceID
    LEFT JOIN Memory AS mem ON mem.ResourceID = m.ResourceID
    LEFT JOIN (SELECT x.ResourceID, MAX(x.TotalPhysicalMemory0) AS TotalKB FROM #Total AS x GROUP BY x.ResourceID) AS t ON t.ResourceID = m.ResourceID
    LEFT JOIN Disk_kinds AS dk ON dk.ResourceID = m.ResourceID
    LEFT JOIN #Scan AS sc ON sc.ResourceID = m.ResourceID
    WHERE ISNULL(mn.IsVirtual, 0) = 0
),
Flagged AS (
    SELECT
        d.Device, d.Model, d.TopUser, d.MemoryGB, d.Fitted, d.MemorySpeed, d.Disks, d.DiskGB, d.InventoryAt,
        CASE WHEN d.MemoryGB < ISNULL(TRY_CAST(@MinRam AS int), 16) THEN 1 ELSE 0 END AS NeedsMemory,
        CASE WHEN d.Disks = N'Spinning only' THEN 1 ELSE 0 END AS NeedsSsd,
        CASE WHEN d.MemoryGB IS NULL AND d.Disks IS NULL THEN 1 ELSE 0 END AS IsNoData
    FROM Device_rows AS d
)
SELECT
    f.Device, f.Model, f.TopUser, f.MemoryGB, f.Fitted, f.MemorySpeed, f.Disks, f.DiskGB, f.InventoryAt,
    CASE WHEN f.NeedsMemory = 1 AND f.NeedsSsd = 1 THEN N'Memory and SSD' WHEN f.NeedsSsd = 1 THEN N'SSD' WHEN f.NeedsMemory = 1 THEN N'Memory'
         WHEN f.IsNoData = 1 THEN N'No data' ELSE N'Nothing' END AS Upgrade,
    f.NeedsMemory, f.NeedsSsd, f.IsNoData,
    CASE WHEN f.NeedsMemory + f.NeedsSsd > 0 THEN 1 ELSE 0 END AS NeedsUpgrade,
    CASE WHEN f.NeedsMemory = 1 AND f.NeedsSsd = 1 THEN 1 ELSE 0 END AS NeedsBoth
FROM Flagged AS f
ORDER BY f.NeedsMemory + f.NeedsSsd DESC, f.NeedsSsd DESC, f.MemoryGB, f.Device;

DROP TABLE IF EXISTS #Members, #Models, #Sticks, #Total, #Disks, #Scan, #Usage;
