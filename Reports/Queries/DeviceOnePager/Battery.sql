/*
Purpose:    The device's battery on one line: status, health (full charge over design capacity), points lost in
            the last 90 days, cycles, maker and serial. No row for a device without a battery.
Parameters: @UserSIDs, @DeviceName
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @DeviceName nvarchar(256) = N'DEV02';
Times:      Inventoried: the inventory TimeStamp, the site server's local time, shown as is.
Tier:       extra for wear (Reports\Inventory\Battery-Health.mof), like Battery health; else the stock Battery class.
Notes:      Same verdict as the Battery health report (shared BatteryVerdict CTE), at its defaults: worn under 60%,
            90-day look-back. Same device pick as Identity.sql: the client record wins, then the newest.
*/
IF OBJECT_ID(N'dbo.fn_rbac_GS_CUSTOM_BATTERY_HEALTH_STATIC0') IS NOT NULL AND OBJECT_ID(N'dbo.fn_rbac_GS_CUSTOM_BATTERY_HEALTH_FULL_CHARGE0') IS NOT NULL
    AND OBJECT_ID(N'dbo.fn_rbac_GS_CUSTOM_BATTERY_HEALTH_CYCLES0') IS NOT NULL AND OBJECT_ID(N'dbo.v_HS_CUSTOM_BATTERY_HEALTH_FULL_CHARGE0') IS NOT NULL
BEGIN
    WITH BatterySettings AS (
        SELECT 60 AS WornBelow, 90 AS Days, DATEADD(DAY, -90, GETDATE()) AS Since
    ),
    Members AS (
        SELECT TOP (1) sys.ResourceID
        FROM dbo.fn_rbac_R_System(@UserSIDs) AS sys
        WHERE sys.Name0 = @DeviceName
          AND ISNULL(sys.Obsolete0, 0) = 0
          AND ISNULL(sys.Decommissioned0, 0) = 0
        ORDER BY ISNULL(sys.Client0, 0) DESC, sys.ResourceID DESC
    ),
    --#include BatteryWmiPacks
    ,
    --#include BatteryStockPacks
    , Packs AS (
        SELECT ResourceID, PackID, DesignMWh, FullMWh, Cycles, BatteryMaker, BatterySerial, Chemistry, Inventoried, ThenFullMWh, ThenAt, Source
        FROM WmiPacks
        UNION ALL
        SELECT sp.ResourceID, sp.PackID, sp.DesignMWh, sp.FullMWh, sp.Cycles, sp.BatteryMaker, sp.BatterySerial, sp.Chemistry, sp.Inventoried, sp.ThenFullMWh, sp.ThenAt, sp.Source
        FROM StockPacks AS sp
        WHERE NOT EXISTS (SELECT 1 FROM WmiPacks AS w WHERE w.ResourceID = sp.ResourceID)
    ),
    --#include BatteryVerdict
    SELECT db.Status, db.Health, db.FullWh, db.DesignWh, db.Lost, db.Cycles, db.Batteries, db.BatteryMaker, db.BatterySerial,
        db.Chemistry, db.Inventoried, db.Source
    FROM DeviceBattery AS db;
END
ELSE
BEGIN
    WITH BatterySettings AS (
        SELECT 60 AS WornBelow, 90 AS Days, DATEADD(DAY, -90, GETDATE()) AS Since
    ),
    Members AS (
        SELECT TOP (1) sys.ResourceID
        FROM dbo.fn_rbac_R_System(@UserSIDs) AS sys
        WHERE sys.Name0 = @DeviceName
          AND ISNULL(sys.Obsolete0, 0) = 0
          AND ISNULL(sys.Decommissioned0, 0) = 0
        ORDER BY ISNULL(sys.Client0, 0) DESC, sys.ResourceID DESC
    ),
    --#include BatteryStockPacks
    , Packs AS (
        SELECT ResourceID, PackID, DesignMWh, FullMWh, Cycles, BatteryMaker, BatterySerial, Chemistry, Inventoried, ThenFullMWh, ThenAt, Source
        FROM StockPacks
    ),
    --#include BatteryVerdict
    SELECT db.Status, db.Health, db.FullWh, db.DesignWh, db.Lost, db.Cycles, db.Batteries, db.BatteryMaker, db.BatterySerial,
        db.Chemistry, db.Inventoried, db.Source
    FROM DeviceBattery AS db;
END
