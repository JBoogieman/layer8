/*
Purpose:    The worn batteries in the collection, worst first: devices whose battery health is under the worn line,
            with enough to order a replacement (the battery's maker and serial number).
Parameters: @UserSIDs, @CollID, @WornBelow (text; health under this percent counts as worn, 60 if blank)
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001', @WornBelow nvarchar(5) = N'60';
Times:      Inventoried = the inventory row's TimeStamp, the site server's local time. Shown as is.
Tier:       collector (see Devices.sql). Without it the query returns no rows.
Notes:      One row per battery, so a laptop with two shows both. Health per battery: full charge over design
            capacity. The collector's view is read directly, joined to the device list, which the reader's
            scopes already limit (see lint-allow.txt).
*/
IF OBJECT_ID(N'dbo.v_GS_LAYER8_BATTERY') IS NOT NULL
BEGIN
    WITH
    --#include ModelNames
    , Settings AS (
        SELECT ISNULL(NULLIF(TRY_CAST(@WornBelow AS int), 0), 60) AS WornBelow
    ),
    Devices AS (
        SELECT sys.ResourceID, sys.Name0 AS Device, ISNULL(mn.Model, N'Unknown') AS Model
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
    Rated AS (
        SELECT b.ResourceID, b.DeviceName0 AS BatteryName, b.Manufacturer0 AS BatteryMaker, b.SerialNumber0 AS BatterySerial,
            b.CycleCount0 AS Cycles, b.TimeStamp AS Inventoried,
            CAST(b.DesignedCapacity0 / 1000.0 AS decimal(9, 1)) AS DesignWh,
            CAST(b.FullChargedCapacity0 / 1000.0 AS decimal(9, 1)) AS FullWh,
            CAST(ROUND(100.0 * b.FullChargedCapacity0 / b.DesignedCapacity0, 0) AS int) AS Health
        FROM dbo.v_GS_LAYER8_BATTERY AS b
        WHERE b.DesignedCapacity0 > 0 AND b.FullChargedCapacity0 > 0
          AND b.ResourceID IN (SELECT ResourceID FROM Devices)
    )
    SELECT TOP (500)
        d.Device, d.Model, r.Health, r.FullWh, r.DesignWh, r.Cycles, r.BatteryName, r.BatteryMaker, r.BatterySerial, r.Inventoried
    FROM Devices AS d
    INNER JOIN Rated AS r
        ON r.ResourceID = d.ResourceID
    CROSS JOIN Settings AS s
    WHERE r.Health < s.WornBelow
    ORDER BY r.Health, d.Device;
END
ELSE
BEGIN
    SELECT TOP (0)
        CAST(NULL AS nvarchar(256)) AS Device, CAST(NULL AS nvarchar(256)) AS Model, CAST(NULL AS int) AS Health,
        CAST(NULL AS decimal(9, 1)) AS FullWh, CAST(NULL AS decimal(9, 1)) AS DesignWh, CAST(NULL AS int) AS Cycles,
        CAST(NULL AS nvarchar(255)) AS BatteryName, CAST(NULL AS nvarchar(255)) AS BatteryMaker,
        CAST(NULL AS nvarchar(255)) AS BatterySerial, CAST(NULL AS datetime) AS Inventoried;
END
