/*
Purpose:    The device's battery as two short lines for the one-pager's properties: status and health (full charge
            over design capacity), then points lost in the last 90 days and cycles. One row whenever the device is
            found, saying so when it reports no battery (two lines, not a table, so the report prints on one page).
Parameters: @UserSIDs, @DeviceName, @RecordID (one record's ResourceID, or blank; used only if its name is @DeviceName)
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @DeviceName nvarchar(256) = N'DEV02', @RecordID nvarchar(20) = N'';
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
          AND ((ISNULL(sys.Obsolete0, 0) = 0 AND ISNULL(sys.Decommissioned0, 0) = 0) OR sys.ResourceID = TRY_CAST(@RecordID AS int))
        ORDER BY CASE WHEN sys.ResourceID = TRY_CAST(@RecordID AS int) THEN 0 ELSE 1 END, ISNULL(sys.Client0, 0) DESC, sys.ResourceID DESC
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
    SELECT
        CASE WHEN db.ResourceID IS NULL THEN N'No battery reported (desktop, VM, or no MOF)'
             WHEN db.Health IS NOT NULL THEN CONCAT(db.Status, N': ', db.Health, N'% (holds ', db.FullWh, N' of ', db.DesignWh, N' Wh)')
             WHEN db.Status = N'Bad reading' THEN N'Bad reading (the figures don''t add up)'
             WHEN db.FullWh IS NOT NULL THEN CONCAT(N'No health figure (holds ', db.FullWh, N' Wh)')
             ELSE N'No health figure reported' END AS Battery,
        NULLIF(CONCAT(
            CASE WHEN db.Lost IS NOT NULL THEN CONCAT(N'Lost ', db.Lost, N' pts in 90 days') END,
            CASE WHEN db.Lost IS NOT NULL AND db.Cycles IS NOT NULL THEN N', ' END,
            CASE WHEN db.Cycles IS NOT NULL THEN CONCAT(db.Cycles, N' cycles') END), N'') AS BatteryTrend,
        db.Status, db.Health, db.FullWh, db.DesignWh, db.Lost, db.Cycles
    FROM Members AS m
    LEFT JOIN DeviceBattery AS db
        ON db.ResourceID = m.ResourceID;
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
          AND ((ISNULL(sys.Obsolete0, 0) = 0 AND ISNULL(sys.Decommissioned0, 0) = 0) OR sys.ResourceID = TRY_CAST(@RecordID AS int))
        ORDER BY CASE WHEN sys.ResourceID = TRY_CAST(@RecordID AS int) THEN 0 ELSE 1 END, ISNULL(sys.Client0, 0) DESC, sys.ResourceID DESC
    ),
    --#include BatteryStockPacks
    , Packs AS (
        SELECT ResourceID, PackID, DesignMWh, FullMWh, Cycles, BatteryMaker, BatterySerial, Chemistry, Inventoried, ThenFullMWh, ThenAt, Source
        FROM StockPacks
    ),
    --#include BatteryVerdict
    SELECT
        CASE WHEN db.ResourceID IS NULL THEN N'No battery reported (desktop, VM, or no MOF)'
             WHEN db.Health IS NOT NULL THEN CONCAT(db.Status, N': ', db.Health, N'% (holds ', db.FullWh, N' of ', db.DesignWh, N' Wh)')
             WHEN db.Status = N'Bad reading' THEN N'Bad reading (the figures don''t add up)'
             WHEN db.FullWh IS NOT NULL THEN CONCAT(N'No health figure (holds ', db.FullWh, N' Wh)')
             ELSE N'No health figure reported' END AS Battery,
        NULLIF(CONCAT(
            CASE WHEN db.Lost IS NOT NULL THEN CONCAT(N'Lost ', db.Lost, N' pts in 90 days') END,
            CASE WHEN db.Lost IS NOT NULL AND db.Cycles IS NOT NULL THEN N', ' END,
            CASE WHEN db.Cycles IS NOT NULL THEN CONCAT(db.Cycles, N' cycles') END), N'') AS BatteryTrend,
        db.Status, db.Health, db.FullWh, db.DesignWh, db.Lost, db.Cycles
    FROM Members AS m
    LEFT JOIN DeviceBattery AS db
        ON db.ResourceID = m.ResourceID;
END
