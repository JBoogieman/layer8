/*
Purpose:    Shared CTE, pasted in by "--#include BatteryVerdict": one row per device in the query's Packs CTE with its
            battery health, the points it lost over the look-back, when it will cross the worn line at that rate,
            and a status: Worn, Watch, Good or Bad reading.
Parameters: none of its own. Needs CTEs Packs (the columns of BatteryWmiPacks/BatteryStockPacks) and
            BatterySettings (WornBelow, Days) before it.
SSMS:       Run a report's query, not this file: it's a CTE, not a whole SELECT.
Times:      Inventoried, ThenAt: the site server's local time. CrossBy: a date worked out from them.
Tier:       default (the figures it gets decide what it can say)
Notes:      A battery's reading counts when its design capacity is 1,000 or more (smaller means the battery reports
            relative units, not mWh) and its full charge is above 0 and at most 110% of design (a new battery can
            read a little over 100%). Health = sum of full charge over sum of design capacity of the device's
            batteries that count, so two batteries give one figure weighted by size. Watch is under 80%, the line
            Microsoft calls a battery's usual end of life. The trend needs a reading at least 30 days before the
            newest one; CrossBy is left empty past 10 years.
*/
PackRated AS (
    SELECT p.ResourceID, p.PackID, p.DesignMWh, p.FullMWh, p.Cycles, p.BatteryMaker, p.BatterySerial, p.Chemistry,
        p.Inventoried, p.ThenFullMWh, p.ThenAt, p.Source,
        CASE WHEN p.DesignMWh >= 1000 AND p.FullMWh > 0 AND p.FullMWh <= p.DesignMWh * 11 / 10 THEN 1 ELSE 0 END AS Counts,
        CASE WHEN p.DesignMWh >= 1000 AND p.FullMWh > 0 AND p.FullMWh <= p.DesignMWh * 11 / 10
                  AND p.ThenFullMWh > 0 AND p.ThenFullMWh <= p.DesignMWh * 11 / 10 THEN 1 ELSE 0 END AS HasThen,
        CASE WHEN p.DesignMWh > 0 AND p.FullMWh > 0 THEN 1 ELSE 0 END AS HasNumbers
    FROM Packs AS p
),
DeviceSums AS (
    SELECT ResourceID,
        COUNT(*) AS Batteries,
        SUM(CASE WHEN Counts = 1 THEN DesignMWh END) AS DesignMWh,
        SUM(CASE WHEN Counts = 1 THEN FullMWh END) AS FullMWh,
        SUM(CASE WHEN HasThen = 1 THEN DesignMWh END) AS ThenDesignMWh,
        SUM(CASE WHEN HasThen = 1 THEN ThenFullMWh - FullMWh END) AS ThenLostMWh,
        DATEDIFF(DAY, MIN(CASE WHEN HasThen = 1 THEN ThenAt END), MAX(CASE WHEN HasThen = 1 THEN Inventoried END)) AS SpanDays,
        MAX(HasNumbers) AS HasNumbers,
        SUM(CASE WHEN FullMWh > 0 THEN FullMWh END) AS AnyFullMWh,
        MAX(CASE WHEN ISNULL(DesignMWh, 0) = 0 AND FullMWh > 0 THEN 1 ELSE 0 END) AS NoDesign,
        MAX(Cycles) AS Cycles,
        MAX(BatteryMaker) AS BatteryMaker,
        MAX(BatterySerial) AS BatterySerial,
        MAX(Chemistry) AS Chemistry,
        MAX(Inventoried) AS Inventoried,
        MAX(Source) AS Source
    FROM PackRated
    GROUP BY ResourceID
),
DeviceBattery AS (
    SELECT ds.ResourceID, ds.Batteries, ds.Cycles, ds.BatteryMaker, ds.BatterySerial, ds.Chemistry, ds.Inventoried, ds.Source,
        CAST(ds.DesignMWh / 1000.0 AS decimal(9, 1)) AS DesignWh,
        CAST(ISNULL(ds.FullMWh, ds.AnyFullMWh) / 1000.0 AS decimal(9, 1)) AS FullWh, ds.NoDesign,
        hv.Health, lv.Lost, ds.SpanDays,
        CASE WHEN hv.Health >= bs.WornBelow AND lv.Lost > 0 AND ds.SpanDays >= 30
                  AND (hv.Health - bs.WornBelow) * ds.SpanDays / lv.Lost <= 3650
             THEN CAST(DATEADD(DAY, CAST((hv.Health - bs.WornBelow) * ds.SpanDays / lv.Lost AS int), ds.Inventoried) AS date) END AS CrossBy,
        CASE WHEN hv.Health IS NULL THEN CASE WHEN ds.HasNumbers = 1 THEN N'Bad reading' ELSE N'No wear data' END
             WHEN hv.Health < bs.WornBelow THEN N'Worn'
             WHEN hv.Health < 80 THEN N'Watch'
             ELSE N'Good' END AS Status
    FROM DeviceSums AS ds
    CROSS JOIN BatterySettings AS bs
    CROSS APPLY (SELECT CASE WHEN ds.DesignMWh > 0 THEN CAST(100.0 * ds.FullMWh / ds.DesignMWh AS decimal(5, 1)) END AS Health) AS hv
    CROSS APPLY (SELECT CASE WHEN ds.ThenDesignMWh > 0 AND ds.SpanDays >= 30 THEN CAST(100.0 * ds.ThenLostMWh / ds.ThenDesignMWh AS decimal(5, 1)) END AS Lost) AS lv
)
