/*
Purpose:    Shared CTE, pasted in by "--#include BatteryRows": the battery reports' device rows. One per laptop in
            Members, and per other device that reported a battery, with model names, status, the reason when
            there's no figure, and 0/1 flags the report counts.
Parameters: none of its own. Needs CTEs ModelNames, BatterySettings, Members, Laptops, DeviceBattery and
            BatteryBranch (NoDataWhy, NoFiguresWhy) before it.
SSMS:       Run a report's query, not this file: it's a CTE, not a whole SELECT.
Times:      as BatteryVerdict
Tier:       default
Notes:      HP's Battery Health Manager can hold a full charge at about 80% on purpose, which reads like wear: HP
            laptops from 75% to 85% get a note to check it before ordering a battery.
*/
BatteryRows AS (
    SELECT m.Device, m.LastUser,
        ISNULL(mn.Manufacturer, N'Unknown') AS Manufacturer,
        ISNULL(mn.Family, N'Unknown') AS Family, ISNULL(mn.Generation, N'') AS Generation, ISNULL(mn.Model, N'Unknown') AS Model,
        ISNULL(db.Status, N'No wear data') AS Status,
        CASE ISNULL(db.Status, N'No wear data') WHEN N'Worn' THEN 1 WHEN N'Watch' THEN 2 WHEN N'Bad reading' THEN 3 WHEN N'Good' THEN 4 ELSE 5 END AS StatusOrder,
        CASE
            WHEN db.ResourceID IS NULL THEN br.NoDataWhy
            WHEN db.Status = N'No wear data' AND db.NoDesign = 1 THEN N'The battery gives its full charge but not its design capacity, so there''s no health figure.'
            WHEN db.Status = N'No wear data' THEN br.NoFiguresWhy
            WHEN db.Status = N'Bad reading' THEN N'The battery''s figures don''t add up (no design capacity, relative units, or over 110%).'
            WHEN mn.Manufacturer = N'HP' AND db.Health >= 75 AND db.Health < 85 THEN N'HP: check Battery Health Manager in the BIOS; it can hold the charge at 80%.'
        END AS Note,
        db.Batteries, db.DesignWh, db.FullWh, db.Health, db.Lost, db.SpanDays, db.CrossBy, db.Cycles,
        db.BatteryMaker, db.BatterySerial, db.Chemistry, db.Inventoried, db.Source,
        CASE WHEN db.Status = N'Worn' THEN 1 ELSE 0 END AS IsWorn,
        CASE WHEN db.Status = N'Watch' THEN 1 ELSE 0 END AS IsWatch,
        CASE WHEN db.Status = N'Good' THEN 1 ELSE 0 END AS IsGood,
        CASE WHEN db.Status = N'Bad reading' THEN 1 ELSE 0 END AS IsBadReading,
        CASE WHEN db.Health IS NULL THEN 1 ELSE 0 END AS IsNoFigure,
        CASE WHEN db.Health IS NOT NULL THEN 1 ELSE 0 END AS HasHealth,
        CASE WHEN db.Status IN (N'Worn', N'Watch', N'Bad reading') THEN 1 ELSE 0 END AS IsListed,
        bs.WornBelow, bs.Days AS DaysUsed
    FROM Members AS m
    LEFT JOIN DeviceBattery AS db
        ON db.ResourceID = m.ResourceID
    LEFT JOIN ModelNames AS mn
        ON mn.ResourceID = m.ResourceID
    CROSS JOIN BatterySettings AS bs
    CROSS JOIN BatteryBranch AS br
    WHERE db.ResourceID IS NOT NULL
       OR m.ResourceID IN (SELECT ResourceID FROM Laptops)
)
