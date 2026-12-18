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
Speed:      Everything starts from the collection's valid clients (Members), and each device's history is read
            with that device's ID (an index seek per device) instead of scanning the whole site's history. At a
            25,000-device site the old shape ran past the 5-minute report timeout for a 900-device collection
            (Dec 2026). Same rows and values as before.
*/
WITH
--#include ModelNames
, Settings AS (
    SELECT CAST(ISNULL(NULLIF(TRY_CAST(@LowGB AS decimal(9, 1)), 0), 10) AS decimal(9, 1)) AS LowGB,
           ISNULL(NULLIF(TRY_CAST(@Days AS int), 0), 30) AS Days,
           DATEADD(DAY, -ISNULL(NULLIF(TRY_CAST(@Days AS int), 0), 30), GETDATE()) AS Since
),
Members AS (
    -- The collection's valid clients: every other step works from these, never from the whole site.
    SELECT sys.ResourceID, sys.Name0 AS Device
    FROM dbo.fn_rbac_FullCollectionMembership(@UserSIDs) AS fcm
    INNER JOIN dbo.fn_rbac_R_System(@UserSIDs) AS sys
        ON sys.ResourceID = fcm.ResourceID
    WHERE fcm.CollectionID = @CollID
      AND sys.Client0 = 1
      AND ISNULL(sys.Obsolete0, 0) = 0
      AND ISNULL(sys.Decommissioned0, 0) = 0
),
Base AS (
    SELECT
        m.ResourceID,
        m.Device,
        ISNULL(mn.Manufacturer, N'Unknown') AS Manufacturer,
        ISNULL(mn.Model, N'Unknown') AS Model,
        ISNULL(mn.Family, N'Unknown') AS Family,
        ISNULL(mn.Generation, N'') AS Generation,
        NULLIF(LTRIM(RTRIM(cu.TopConsoleUser0)), N'') AS TopUser,
        disk.Size0 / 1024.0 AS SizeGB,
        disk.FreeSpace0 / 1024.0 AS FreeGB,
        disk.TimeStamp AS InventoryAt,
        t.GBPerDay
    FROM Members AS m
    CROSS JOIN Settings AS s
    LEFT JOIN ModelNames AS mn
        ON mn.ResourceID = m.ResourceID
    LEFT JOIN dbo.fn_rbac_GS_LOGICAL_DISK(@UserSIDs) AS disk
        ON disk.ResourceID = m.ResourceID AND disk.DeviceID0 = N'C:'
    LEFT JOIN dbo.fn_rbac_GS_SYSTEM_CONSOLE_USAGE(@UserSIDs) AS cu
        ON cu.ResourceID = m.ResourceID
    OUTER APPLY (
        -- GB per day, negative when C: is filling up: the least-squares slope through this device's free space on
        -- C: over the window (each change inventory recorded, the value held when the window began, and now).
        -- x is days since the window began. Only with 3 or more figures spread over at least a week.
        SELECT
            CASE WHEN COUNT(*) >= 3 AND MAX(p.x) - MIN(p.x) >= 7
                 THEN (COUNT(*) * SUM(p.x * p.FreeGB) - SUM(p.x) * SUM(p.FreeGB)) / NULLIF(COUNT(*) * SUM(p.x * p.x) - SUM(p.x) * SUM(p.x), 0)
            END AS GBPerDay
        FROM (
            SELECT DATEDIFF(MINUTE, s.Since, q.At) / 1440.0 AS x, q.FreeGB
            FROM (
            SELECT h.TimeStamp AS At, h.FreeSpace0 / 1024.0 AS FreeGB
            FROM dbo.v_HS_LOGICAL_DISK AS h
            WHERE h.ResourceID = m.ResourceID AND h.DeviceID0 = N'C:' AND h.TimeStamp >= s.Since
            UNION ALL
            SELECT s.Since, b.FreeSpace0 / 1024.0
            FROM (SELECT TOP (1) h.FreeSpace0
                  FROM dbo.v_HS_LOGICAL_DISK AS h
                  WHERE h.ResourceID = m.ResourceID AND h.DeviceID0 = N'C:' AND h.TimeStamp < s.Since
                  ORDER BY h.TimeStamp DESC) AS b
            UNION ALL
            SELECT disk.TimeStamp, disk.FreeSpace0 / 1024.0
            WHERE disk.TimeStamp >= s.Since
            ) AS q
        ) AS p
    ) AS t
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
-- The newer row estimates, whatever the site database is set to. With the legacy estimator (a database option some
-- sites turn on) this query's plan for the ConfigMgr security functions took minutes even for 600 devices; with
-- this hint, under a second (Dec 2026). A hint only: the rows are the same.
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'))
