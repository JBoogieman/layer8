/*
Purpose:    One row per laptop in the collection (and any other device that reported a battery): how much of its
            design capacity the battery still holds, how many points it lost over the look-back, when it will
            cross the worn line at that rate, and its status: Worn, Watch (under 80%), Good, Bad reading or No
            wear data with the reason. The report counts the statuses, lists the worn ones and groups by model.
Parameters: @UserSIDs, @CollID, @WornBelow (text; health under this percent is worn, 60 if blank: the Health
            Dashboard's Battery worn line), @Days (text; look-back for the trend, 90 if blank)
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001', @WornBelow nvarchar(5) = N'60', @Days nvarchar(5) = N'90';
Times:      Inventoried and the history: inventory TimeStamps, the site server's local time, compared with GETDATE()
            and shown as is. CrossBy: a date projected from them.
Tier:       extra for wear: the three root\wmi battery classes in Reports\Inventory\Battery-Health.mof (one import in
            Client Settings, nothing runs on devices). Without them the report still lists the laptops, uses the
            stock Battery class's figures where a laptop fills them in (most don't), and says how to turn wear on.
Notes:      Collection first (Members), then laptops by chassis type, then the battery rows for just those devices.
            Health, the trend and the statuses are worked out in the shared BatteryVerdict CTE, so the report and
            the Device one-pager say the same thing. A laptop with root\wmi rows never uses Win32_Battery's.
            No OPTION (RECOMPILE): with the real role-based functions it spent 3.3 s compiling and 0.03 s running
            (lab, Dec 18), and the work is small at any size, so a cached plan is the better deal.
*/
IF OBJECT_ID(N'dbo.fn_rbac_GS_CUSTOM_BATTERY_HEALTH_STATIC0') IS NOT NULL AND OBJECT_ID(N'dbo.fn_rbac_GS_CUSTOM_BATTERY_HEALTH_FULL_CHARGE0') IS NOT NULL
    AND OBJECT_ID(N'dbo.fn_rbac_GS_CUSTOM_BATTERY_HEALTH_CYCLES0') IS NOT NULL AND OBJECT_ID(N'dbo.v_HS_CUSTOM_BATTERY_HEALTH_FULL_CHARGE0') IS NOT NULL
BEGIN
    WITH
    --#include ModelNames
    ,
    --#include BatteryCollection
    ,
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
    BatteryBranch AS (
        SELECT N'No battery reported yet: hardware inventory hasn''t run since the battery classes were added, or it has no battery.' AS NoDataWhy,
               N'A battery is there but doesn''t give both capacity figures.' AS NoFiguresWhy
    ),
    --#include BatteryVerdict
    ,
    --#include BatteryRows
    SELECT r.Device, r.LastUser, r.Manufacturer, r.Family, r.Generation, r.Model, r.Status, r.StatusOrder, r.Note,
        r.Batteries, r.DesignWh, r.FullWh, r.Health, r.Lost, r.SpanDays, r.CrossBy, r.Cycles, r.BatteryMaker, r.BatterySerial,
        r.Chemistry, r.Inventoried, r.Source, r.IsWorn, r.IsWatch, r.IsGood, r.IsBadReading, r.IsNoFigure, r.HasHealth, r.IsListed,
        r.WornBelow, r.DaysUsed,
        -- The median health over the devices with a figure, for the tile: the report server has no median of its own.
        PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY r.Health) OVER () AS FleetMedian,
        CAST(1 AS int) AS WearClassesOn
    FROM BatteryRows AS r
    ORDER BY r.StatusOrder, r.Health, r.Device;
END
ELSE
BEGIN
    WITH
    --#include ModelNames
    ,
    --#include BatteryCollection
    ,
    --#include BatteryStockPacks
    , Packs AS (
        SELECT ResourceID, PackID, DesignMWh, FullMWh, Cycles, BatteryMaker, BatterySerial, Chemistry, Inventoried, ThenFullMWh, ThenAt, Source
        FROM StockPacks
    ),
    BatteryBranch AS (
        SELECT N'Battery wear isn''t collected: import Battery-Health.mof in Client Settings (see the reports'' README).' AS NoDataWhy,
               N'No capacity figures from the stock Battery class: import Battery-Health.mof for real ones.' AS NoFiguresWhy
    ),
    --#include BatteryVerdict
    ,
    --#include BatteryRows
    SELECT r.Device, r.LastUser, r.Manufacturer, r.Family, r.Generation, r.Model, r.Status, r.StatusOrder, r.Note,
        r.Batteries, r.DesignWh, r.FullWh, r.Health, r.Lost, r.SpanDays, r.CrossBy, r.Cycles, r.BatteryMaker, r.BatterySerial,
        r.Chemistry, r.Inventoried, r.Source, r.IsWorn, r.IsWatch, r.IsGood, r.IsBadReading, r.IsNoFigure, r.HasHealth, r.IsListed,
        r.WornBelow, r.DaysUsed,
        PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY r.Health) OVER () AS FleetMedian,
        CAST(0 AS int) AS WearClassesOn
    FROM BatteryRows AS r
    ORDER BY r.StatusOrder, r.Health, r.Device;
END
