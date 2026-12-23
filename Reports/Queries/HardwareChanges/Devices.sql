/*
Purpose:    One row per memory or disk change seen on the valid client devices in the collection in the last @Days days:
            what it had before and what it has now. A device with no change gets one row with no change.
Parameters: @UserSIDs, @CollID, @Days
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001', @Days nvarchar(5) = N'90';
Times:      SeenAt = the inventory row's TimeStamp, the site server's local time, compared with GETDATE(): when inventory
            noticed the change (for a disk that went away, the last time inventory still had it), not when it was made.
Tier:       default (the Memory and Physical Disk classes and their history)
Notes:      Compares inventory with its own history, which the site keeps for 90 days by default (Delete Aged Inventory
            History). Memory: Windows' total changed by 1 GB or more between two inventories; smaller moves are the
            firmware taking more or less. Disks: matched on serial number, because Windows can give the same disk a new
            ID. A new disk only counts when the device had an older disk row before it, so a first inventory isn't a
            change, and a device that reports no disks at all now isn't counted as losing one. USB sticks, SD cards and image files (BusType0 7, 12, 14, 15) are left out.
Speed:      Members first, then each ConfigMgr function read once into a temp table (members only).
*/
SET NOCOUNT ON;
DROP TABLE IF EXISTS #Members, #Models, #Mem, #DiskNow, #DiskOld, #Usage;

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

SELECT x.ResourceID, x.TimeStamp, x.TotalPhysicalMemory0 AS TotalKB
INTO #Mem
FROM dbo.fn_rbac_GS_X86_PC_MEMORY(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
  AND x.TotalPhysicalMemory0 > 0
UNION
SELECT h.ResourceID, h.TimeStamp, h.TotalPhysicalMemory0
FROM dbo.v_HS_X86_PC_MEMORY AS h
WHERE h.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
  AND h.TotalPhysicalMemory0 > 0
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Mem ON #Mem (ResourceID, TimeStamp);

SELECT x.ResourceID, UPPER(LTRIM(RTRIM(x.SerialNumber0))) AS Serial,
       MAX(COALESCE(NULLIF(LTRIM(RTRIM(x.Model0)), N''), x.FriendlyName0, N'Unknown disk')) AS DiskModel,
       MAX(x.Size0) AS Size, MIN(x.TimeStamp) AS SeenAt
INTO #DiskNow
FROM dbo.fn_rbac_GS_PHYSICAL_DISK(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
  AND ISNULL(x.BusType0, 0) NOT IN (7, 12, 14, 15)
  AND NULLIF(LTRIM(RTRIM(x.SerialNumber0)), N'') IS NOT NULL
GROUP BY x.ResourceID, UPPER(LTRIM(RTRIM(x.SerialNumber0)))
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_DiskNow ON #DiskNow (ResourceID, Serial);

SELECT h.ResourceID, UPPER(LTRIM(RTRIM(h.SerialNumber0))) AS Serial,
       MAX(COALESCE(NULLIF(LTRIM(RTRIM(h.Model0)), N''), h.FriendlyName0, N'Unknown disk')) AS DiskModel,
       MAX(h.Size0) AS Size, MIN(h.TimeStamp) AS FirstSeen, MAX(h.TimeStamp) AS LastSeen
INTO #DiskOld
FROM dbo.v_HS_PHYSICAL_DISK AS h
WHERE h.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
  AND ISNULL(h.BusType0, 0) NOT IN (7, 12, 14, 15)
  AND NULLIF(LTRIM(RTRIM(h.SerialNumber0)), N'') IS NOT NULL
GROUP BY h.ResourceID, UPPER(LTRIM(RTRIM(h.SerialNumber0)))
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_DiskOld ON #DiskOld (ResourceID, Serial);

SELECT x.ResourceID, x.TopConsoleUser0
INTO #Usage
FROM dbo.fn_rbac_GS_SYSTEM_CONSOLE_USAGE(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Usage ON #Usage (ResourceID);

WITH cut AS (
    SELECT DATEADD(DAY, -ISNULL(TRY_CAST(@Days AS int), 90), GETDATE()) AS Since
),
Mem_steps AS (
    SELECT s.ResourceID, s.TimeStamp, s.TotalKB, LAG(s.TotalKB) OVER (PARTITION BY s.ResourceID ORDER BY s.TimeStamp) AS BeforeKB
    FROM #Mem AS s
),
Mem_changes AS (
    SELECT s.ResourceID, N'Memory' AS Part, CASE WHEN s.TotalKB < s.BeforeKB THEN N'Less memory' ELSE N'More memory' END AS Change,
           s.TimeStamp AS SeenAt,
           CONCAT(CAST(CEILING(s.BeforeKB / 1048576.0) AS int), N' GB') AS Before,
           CONCAT(CAST(CEILING(s.TotalKB / 1048576.0) AS int), N' GB') AS Now
    FROM Mem_steps AS s
    CROSS JOIN cut
    WHERE ABS(s.TotalKB - s.BeforeKB) >= 1048576
      AND s.TimeStamp >= cut.Since
),
Gone AS (
    SELECT o.ResourceID, MAX(o.LastSeen) AS SeenAt,
           STRING_AGG(CONCAT(o.DiskModel, N' (', CAST(ROUND(o.Size / 1000000000.0, 0) AS int), N' GB, ', o.Serial, N')'), N'; ') AS Disks
    FROM #DiskOld AS o
    CROSS JOIN cut
    WHERE o.LastSeen >= cut.Since
      AND NOT EXISTS (SELECT 1 FROM #DiskNow AS n WHERE n.ResourceID = o.ResourceID AND n.Serial = o.Serial)
      AND EXISTS (SELECT 1 FROM #DiskNow AS n WHERE n.ResourceID = o.ResourceID)
    GROUP BY o.ResourceID
),
Older AS (
    -- The oldest disk row each device has, now or in history: a disk seen later than this one came later.
    SELECT a.ResourceID, MIN(a.SeenAt) AS FirstSeen
    FROM (SELECT n.ResourceID, n.SeenAt FROM #DiskNow AS n UNION ALL SELECT o.ResourceID, o.FirstSeen FROM #DiskOld AS o) AS a
    GROUP BY a.ResourceID
),
Came AS (
    SELECT n.ResourceID, MAX(n.SeenAt) AS SeenAt,
           STRING_AGG(CONCAT(n.DiskModel, N' (', CAST(ROUND(n.Size / 1000000000.0, 0) AS int), N' GB, ', n.Serial, N')'), N'; ') AS Disks
    FROM #DiskNow AS n
    INNER JOIN Older AS f ON f.ResourceID = n.ResourceID
    CROSS JOIN cut
    WHERE n.SeenAt >= cut.Since
      AND n.SeenAt > f.FirstSeen
      AND NOT EXISTS (SELECT 1 FROM #DiskOld AS o WHERE o.ResourceID = n.ResourceID AND o.Serial = n.Serial)
    GROUP BY n.ResourceID
),
Disk_changes AS (
    SELECT ISNULL(c.ResourceID, g.ResourceID) AS ResourceID, N'Disk' AS Part,
           CASE WHEN c.ResourceID IS NULL THEN N'Disk removed' WHEN g.ResourceID IS NULL THEN N'Disk added' ELSE N'Disk replaced' END AS Change,
           ISNULL(c.SeenAt, g.SeenAt) AS SeenAt,
           ISNULL(g.Disks, N'') AS Before,
           ISNULL(c.Disks, N'') AS Now
    FROM Came AS c
    FULL OUTER JOIN Gone AS g ON g.ResourceID = c.ResourceID
),
Changes AS (
    SELECT x.ResourceID, x.Part, x.Change, x.SeenAt, x.Before, x.Now FROM Mem_changes AS x
    UNION ALL
    SELECT y.ResourceID, y.Part, y.Change, y.SeenAt, y.Before, y.Now FROM Disk_changes AS y
)
SELECT
    m.Device,
    ISNULL(mn.Model, N'Unknown') AS Model,
    NULLIF(LTRIM(RTRIM(u.TopConsoleUser0)), N'') AS TopUser,
    c.Part, c.Change, c.SeenAt, c.Before, c.Now,
    CASE WHEN ROW_NUMBER() OVER (PARTITION BY m.ResourceID ORDER BY c.SeenAt DESC) = 1 THEN 1 ELSE 0 END AS IsDevice,
    CASE WHEN c.ResourceID IS NOT NULL THEN 1 ELSE 0 END AS IsChange,
    CASE WHEN c.Change = N'Less memory' THEN 1 ELSE 0 END AS IsLess,
    CASE WHEN c.Change = N'More memory' THEN 1 ELSE 0 END AS IsMore,
    CASE WHEN c.Change = N'Disk replaced' THEN 1 ELSE 0 END AS IsReplaced,
    CASE WHEN c.Change IN (N'Disk removed', N'Disk added') THEN 1 ELSE 0 END AS IsAddedOrRemoved
FROM #Members AS m
LEFT JOIN Changes AS c ON c.ResourceID = m.ResourceID
LEFT JOIN #Models AS mn ON mn.ResourceID = m.ResourceID
LEFT JOIN #Usage AS u ON u.ResourceID = m.ResourceID
ORDER BY CASE c.Change WHEN N'Less memory' THEN 0 WHEN N'Disk removed' THEN 1 WHEN N'Disk replaced' THEN 2 WHEN N'Disk added' THEN 3 WHEN N'More memory' THEN 4 ELSE 5 END,
         c.SeenAt DESC, m.Device;

DROP TABLE IF EXISTS #Members, #Models, #Mem, #DiskNow, #DiskOld, #Usage;
