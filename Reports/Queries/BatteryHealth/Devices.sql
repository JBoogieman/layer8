/*
Purpose:    One row per valid client device in the collection that reported a battery: how much of its design
            capacity it still holds, its cycle count and the battery's maker. The report groups the rows by model
            family and generation, so a model that wears its batteries out early stands out.
Parameters: @UserSIDs, @CollID, @WornBelow (text; health under this percent counts as worn, 60 if blank or not a
            number: the same line as the Health Dashboard's Battery worn tile)
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001', @WornBelow nvarchar(5) = N'60';
Times:      Inventoried = the inventory row's TimeStamp, the site server's local time. Shown as is.
Tier:       collector (Reports\Collector\Layer8-Battery.ps1 and its Layer8_Battery class in hardware inventory).
            Without it the query returns no rows and the report says so.
Notes:      Health is the device's whole capacity: the sum of its batteries' full charge over the sum of their design
            capacity, so a laptop with two batteries gets one figure. Capacities are mWh, shown as Wh. A battery
            that gives no design capacity has no health figure and doesn't count as worn. The collector's view is
            read directly, joined to the device list, which the reader's scopes already limit (see lint-allow.txt).
*/
IF OBJECT_ID(N'dbo.v_GS_LAYER8_BATTERY') IS NOT NULL
BEGIN
    WITH
    --#include ModelNames
    , Settings AS (
        SELECT ISNULL(NULLIF(TRY_CAST(@WornBelow AS int), 0), 60) AS WornBelow
    ),
    Devices AS (
        SELECT sys.ResourceID, sys.Name0 AS Device,
            ISNULL(mn.Family, N'Unknown') AS Family, ISNULL(mn.Generation, N'') AS Generation, ISNULL(mn.Model, N'Unknown') AS Model
        FROM dbo.fn_rbac_FullCollectionMembership(@UserSIDs) AS fcm
        INNER JOIN dbo.fn_rbac_R_System(@UserSIDs) AS sys
            ON sys.ResourceID = fcm.ResourceID
        LEFT JOIN ModelNames AS mn
            ON mn.ResourceID = sys.ResourceID
        WHERE fcm.CollectionID = @CollID
          AND sys.Client0 = 1
          AND ISNULL(sys.Obsolete0, 0) = 0
          AND ISNULL(sys.Decommissioned0, 0) = 0
    ),
    -- One row per device: its batteries added up.
    Batteries AS (
        SELECT b.ResourceID,
            COUNT(*) AS Batteries,
            SUM(CAST(b.DesignedCapacity0 AS bigint)) AS DesignedMWh,
            SUM(CAST(b.FullChargedCapacity0 AS bigint)) AS FullMWh,
            -- Health only over batteries that give both figures, so one silent battery doesn't drag it down.
            SUM(CASE WHEN b.DesignedCapacity0 > 0 AND b.FullChargedCapacity0 > 0 THEN CAST(b.DesignedCapacity0 AS bigint) END) AS RatedMWh,
            SUM(CASE WHEN b.DesignedCapacity0 > 0 AND b.FullChargedCapacity0 > 0 THEN CAST(b.FullChargedCapacity0 AS bigint) END) AS RatedFullMWh,
            MAX(b.CycleCount0) AS Cycles,
            MAX(b.Manufacturer0) AS BatteryMaker,
            MAX(b.Chemistry0) AS Chemistry,
            MAX(b.SerialNumber0) AS BatterySerial,
            MAX(b.TimeStamp) AS Inventoried
        FROM dbo.v_GS_LAYER8_BATTERY AS b
        WHERE b.ResourceID IN (SELECT ResourceID FROM Devices)
        GROUP BY b.ResourceID
    ),
    DeviceRows AS (
        SELECT d.Device, d.Family, d.Generation, d.Model,
            bt.Batteries, bt.Cycles, bt.BatteryMaker, bt.Chemistry, bt.BatterySerial, bt.Inventoried,
            CAST(bt.DesignedMWh / 1000.0 AS decimal(9, 1)) AS DesignWh,
            CAST(bt.FullMWh / 1000.0 AS decimal(9, 1)) AS FullWh,
            CASE WHEN bt.RatedMWh > 0 THEN CAST(ROUND(100.0 * bt.RatedFullMWh / bt.RatedMWh, 0) AS int) END AS Health
        FROM Devices AS d
        INNER JOIN Batteries AS bt
            ON bt.ResourceID = d.ResourceID
    )
    SELECT r.Device, r.Family, r.Generation, r.Model, r.Batteries, r.DesignWh, r.FullWh, r.Health, r.Cycles,
        r.BatteryMaker, r.Chemistry, r.BatterySerial, r.Inventoried,
        CASE WHEN r.Health < s.WornBelow THEN 1 ELSE 0 END AS IsWorn,
        CASE WHEN r.Health IS NOT NULL THEN 1 ELSE 0 END AS HasHealth,
        s.WornBelow,
        -- The fleet's median health, for the tile: the report server has no median of its own.
        PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY r.Health) OVER () AS FleetMedian
    FROM DeviceRows AS r
    CROSS JOIN Settings AS s
    ORDER BY r.Family, r.Generation, r.Device;
END
ELSE
BEGIN
    SELECT TOP (0)
        CAST(NULL AS nvarchar(256)) AS Device, CAST(NULL AS nvarchar(256)) AS Family, CAST(NULL AS nvarchar(64)) AS Generation,
        CAST(NULL AS nvarchar(256)) AS Model, CAST(NULL AS int) AS Batteries, CAST(NULL AS decimal(9, 1)) AS DesignWh,
        CAST(NULL AS decimal(9, 1)) AS FullWh, CAST(NULL AS int) AS Health, CAST(NULL AS int) AS Cycles,
        CAST(NULL AS nvarchar(255)) AS BatteryMaker, CAST(NULL AS nvarchar(255)) AS Chemistry, CAST(NULL AS nvarchar(255)) AS BatterySerial,
        CAST(NULL AS datetime) AS Inventoried, CAST(NULL AS int) AS IsWorn, CAST(NULL AS int) AS HasHealth,
        CAST(NULL AS int) AS WornBelow, CAST(NULL AS float) AS FleetMedian;
END
