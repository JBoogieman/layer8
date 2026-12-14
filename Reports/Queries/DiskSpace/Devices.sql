/*
Purpose:    One row per valid client device in the collection: free space on C:, which way it's heading, and when
            it'll be low at that rate. The report groups the rows by model family and generation.
Parameters: @UserSIDs, @CollID, @LowGB (text; free GB on C: below which a device is low, 10 if blank),
            @Days (text; how much history the trend uses and how far ahead it looks, 30 if blank)
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001', @LowGB nvarchar(5) = N'10', @Days nvarchar(5) = N'30';
Times:      InventoryAt = LOGICAL_DISK.TimeStamp, when inventory recorded it, in the site server's local time;
            the history's TimeStamp is the same clock, so both are compared with GETDATE().
Tier:       default (history needs nothing extra: inventory keeps it until Delete Aged Inventory History, 90 days)
Notes:      Ported from layer8-reports' Disk space (Nov 2026), same logic. The trend is the least-squares slope
            through every free-space figure inventory recorded for C: in the last @Days days, plus the value held
            when the window began and now. It needs 3 or more figures spread over a week; with fewer, a device is
            only low or not. History comes from v_HS_LOGICAL_DISK for the collection's members, which the reader's
            scopes already limit (see lint-allow.txt).
*/
WITH
--#include ModelNames
, Settings AS (
    SELECT CAST(ISNULL(NULLIF(TRY_CAST(@LowGB AS decimal(9, 1)), 0), 10) AS decimal(9, 1)) AS LowGB,
           ISNULL(NULLIF(TRY_CAST(@Days AS int), 0), 30) AS Days
),
Members AS (
    SELECT fcm.ResourceID
    FROM dbo.fn_rbac_FullCollectionMembership(@UserSIDs) AS fcm
    WHERE fcm.CollectionID = @CollID
),
Points AS (
    -- Free space on C: over the window: each change inventory recorded, the value held when the window began (the
    -- last change before it), and now. x is days since the window began.
    SELECT p.ResourceID, p.FreeGB, DATEDIFF(MINUTE, DATEADD(DAY, -s.Days, GETDATE()), p.At) / 1440.0 AS x
    FROM (
        SELECT h.ResourceID, h.TimeStamp AS At, h.FreeSpace0 / 1024.0 AS FreeGB
        FROM dbo.v_HS_LOGICAL_DISK AS h
        CROSS JOIN Settings AS s
        WHERE h.DeviceID0 = N'C:' AND h.TimeStamp >= DATEADD(DAY, -s.Days, GETDATE())
          AND h.ResourceID IN (SELECT m.ResourceID FROM Members AS m)
        UNION ALL
        SELECT b.ResourceID, DATEADD(DAY, -s.Days, GETDATE()), b.FreeSpace0 / 1024.0
        FROM (SELECT h.ResourceID, h.FreeSpace0, ROW_NUMBER() OVER (PARTITION BY h.ResourceID ORDER BY h.TimeStamp DESC) AS Latest
              FROM dbo.v_HS_LOGICAL_DISK AS h
              CROSS JOIN Settings AS s
              WHERE h.DeviceID0 = N'C:' AND h.TimeStamp < DATEADD(DAY, -s.Days, GETDATE())
                AND h.ResourceID IN (SELECT m.ResourceID FROM Members AS m)) AS b
        CROSS JOIN Settings AS s
        WHERE b.Latest = 1
        UNION ALL
        SELECT d.ResourceID, d.TimeStamp, d.FreeSpace0 / 1024.0
        FROM dbo.fn_rbac_GS_LOGICAL_DISK(@UserSIDs) AS d
        CROSS JOIN Settings AS s
        WHERE d.DeviceID0 = N'C:' AND d.TimeStamp >= DATEADD(DAY, -s.Days, GETDATE())
          AND d.ResourceID IN (SELECT m.ResourceID FROM Members AS m)
    ) AS p
    CROSS JOIN Settings AS s
),
Trend AS (
    -- GB per day, negative when C: is filling up. Only with 3 or more figures spread over at least a week.
    SELECT pt.ResourceID,
        CASE WHEN COUNT(*) >= 3 AND MAX(pt.x) - MIN(pt.x) >= 7
             THEN (COUNT(*) * SUM(pt.x * pt.FreeGB) - SUM(pt.x) * SUM(pt.FreeGB)) / NULLIF(COUNT(*) * SUM(pt.x * pt.x) - SUM(pt.x) * SUM(pt.x), 0)
        END AS GBPerDay
    FROM Points AS pt
    GROUP BY pt.ResourceID
),
Base AS (
    SELECT
        sys.ResourceID,
        sys.Name0 AS Device,
        ISNULL(mn.Manufacturer, N'Unknown') AS Manufacturer,
        ISNULL(mn.Model, N'Unknown') AS Model,
        ISNULL(mn.Family, N'Unknown') AS Family,
        ISNULL(mn.Generation, N'') AS Generation,
        NULLIF(LTRIM(RTRIM(cu.TopConsoleUser0)), N'') AS TopUser,
        disk.Size0 / 1024.0 AS SizeGB,
        disk.FreeSpace0 / 1024.0 AS FreeGB,
        disk.TimeStamp AS InventoryAt,
        t.GBPerDay
    FROM dbo.fn_rbac_FullCollectionMembership(@UserSIDs) AS fcm
    INNER JOIN dbo.fn_rbac_R_System(@UserSIDs) AS sys
        ON sys.ResourceID = fcm.ResourceID
    LEFT JOIN ModelNames AS mn
        ON mn.ResourceID = sys.ResourceID
    LEFT JOIN dbo.fn_rbac_GS_LOGICAL_DISK(@UserSIDs) AS disk
        ON disk.ResourceID = sys.ResourceID AND disk.DeviceID0 = N'C:'
    LEFT JOIN dbo.fn_rbac_GS_SYSTEM_CONSOLE_USAGE(@UserSIDs) AS cu
        ON cu.ResourceID = sys.ResourceID
    LEFT JOIN Trend AS t
        ON t.ResourceID = sys.ResourceID
    WHERE fcm.CollectionID = @CollID
      AND sys.Client0 = 1
      AND ISNULL(sys.Obsolete0, 0) = 0
      AND ISNULL(sys.Decommissioned0, 0) = 0
),
Classified AS (
    SELECT
        b.Device, b.Manufacturer, b.Model, b.Family, b.Generation, b.TopUser, b.SizeGB, b.FreeGB, b.InventoryAt,
        b.GBPerDay, s.LowGB, s.Days,
        -- Days until it's below LowGB at its recent rate, for a device that isn't there yet and is filling up.
        CASE WHEN b.FreeGB >= s.LowGB AND b.GBPerDay < 0 THEN (b.FreeGB - s.LowGB) / -b.GBPerDay END AS DaysToLow,
        CASE
            WHEN b.FreeGB IS NULL     THEN N'No data'
            WHEN b.FreeGB < s.LowGB   THEN N'Low'
            WHEN b.GBPerDay < 0 AND (b.FreeGB - s.LowGB) / -b.GBPerDay <= s.Days THEN N'Running out'
            ELSE N'OK'
        END AS Status
    FROM Base AS b
    CROSS JOIN Settings AS s
)
SELECT
    c.Device,
    c.Manufacturer,
    c.Family,
    c.Generation,
    c.Model,
    c.TopUser,
    CAST(c.SizeGB AS decimal(9, 1)) AS SizeGB,
    CAST(c.FreeGB AS decimal(9, 1)) AS FreeGB,
    CAST(c.FreeGB / NULLIF(c.SizeGB, 0) AS decimal(5, 3)) AS FreeShare,
    CAST(c.GBPerDay * 7 AS decimal(9, 1)) AS GBPerWeek,
    CAST(FLOOR(c.DaysToLow) AS int) AS DaysToLow,
    c.InventoryAt,
    c.Status,
    CASE WHEN c.Status = N'Low' THEN 1 ELSE 0 END AS IsLow,
    CASE WHEN c.Status = N'Running out' THEN 1 ELSE 0 END AS IsRunningOut,
    CASE WHEN c.Status IN (N'Low', N'Running out') THEN 1 ELSE 0 END AS IsAtRisk,
    CASE WHEN c.Status = N'No data' THEN 1 ELSE 0 END AS IsNoData,
    c.LowGB AS LowGBUsed,
    c.Days AS DaysUsed,
    -- Medians, because the report server has none: for the generation and the whole collection.
    CAST(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY c.FreeGB) OVER (PARTITION BY c.Family, c.Generation) AS decimal(9, 1)) AS GenMedianFreeGB,
    CAST(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY c.FreeGB) OVER () AS decimal(9, 1)) AS AllMedianFreeGB
FROM Classified AS c
ORDER BY c.Family, c.Generation, c.Device
