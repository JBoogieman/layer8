/*
Purpose:    Shared CTE, pasted in by "--#include BatteryStockPacks": one row per battery from the stock Battery class
            (Win32_Battery), for the devices in the query's Members CTE. Its capacity figures are empty on most
            laptops; the verdict uses them only when both are filled in.
Parameters: none of its own. Needs a Members CTE (ResourceID) before it.
SSMS:       Run a report's query, not this file: it's a CTE, not a whole SELECT.
Times:      TimeStamp: the site server's local time.
Tier:       default, where Battery is ticked in hardware inventory (often it isn't; then no rows).
Notes:      No history here: the trend needs the root\wmi classes (Reports\Inventory\Battery-Health.mof).
*/
StockPacks AS (
    SELECT b.ResourceID, b.DeviceID0 AS PackID,
        CAST(b.DesignCapacity0 AS bigint) AS DesignMWh,
        CAST(b.FullChargeCapacity0 AS bigint) AS FullMWh,
        CAST(NULL AS int) AS Cycles,
        CAST(NULL AS nvarchar(255)) AS BatteryMaker,
        CAST(NULL AS nvarchar(255)) AS BatterySerial,
        CASE b.Chemistry0 WHEN 3 THEN N'Lead-acid' WHEN 4 THEN N'Nickel-cadmium' WHEN 5 THEN N'Nickel-metal hydride'
            WHEN 6 THEN N'Lithium-ion' WHEN 8 THEN N'Lithium-polymer' END AS Chemistry,
        b.TimeStamp AS Inventoried,
        CAST(NULL AS bigint) AS ThenFullMWh,
        CAST(NULL AS datetime) AS ThenAt,
        N'Win32_Battery' AS Source
    FROM Members AS m
    INNER JOIN dbo.fn_rbac_GS_BATTERY(@UserSIDs) AS b
        ON b.ResourceID = m.ResourceID
)
