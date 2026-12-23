/*
Purpose:    One row per valid client device in the collection: over the chosen days, how many hours a day it was
            on, in use and had its monitor on, and how many nights it stayed on. Most hours on first.
Parameters: @UserSIDs, @CollID, @Days (text; how many days back, 30 if blank)
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001', @Days nvarchar(5) = N'30';
Times:      POWER_MANAGEMENT_DAY.Date0 is the device's own calendar day; the window compares it with GETDATE() as
            whole days.
Tier:       default (power management is allowed in Default Client Settings, and the client reports these daily
            minutes through hardware inventory; lab, Dec 2026: 31 days kept per device)
Notes:      One row per device, day and TypeOfEvent0: ComputerOn, ComputerActive (someone using it) and MonitorOn,
            each with minutes in every hour (hr0_10 = midnight to 1 AM ... hr23_00 = 11 PM to midnight). On all
            night = on for at least 330 of the 360 minutes from midnight to 6 AM. Days reported counts the days
            with a ComputerOn row. A device with power management off, or one that has not sent a hardware
            inventory, has no rows ("No data").
Speed:      Members first, then each ConfigMgr function read once into a temp table (members only).
*/
SET NOCOUNT ON;
DROP TABLE IF EXISTS #Settings, #Members, #Models, #PowerRaw, #Power, #Usage;

SELECT ISNULL(NULLIF(TRY_CAST(@Days AS int), 0), 30) AS Days,
       CAST(DATEADD(DAY, -ISNULL(NULLIF(TRY_CAST(@Days AS int), 0), 30), CAST(GETDATE() AS date)) AS datetime) AS Since
INTO #Settings;

SELECT sys.ResourceID, sys.Name0 AS Device
INTO #Members
FROM dbo.fn_rbac_FullCollectionMembership(@UserSIDs) AS fcm
INNER JOIN dbo.fn_rbac_R_System(@UserSIDs) AS sys
    ON sys.ResourceID = fcm.ResourceID
WHERE fcm.CollectionID = @CollID
  AND sys.Client0 = 1
  AND ISNULL(sys.Obsolete0, 0) = 0
  AND ISNULL(sys.Decommissioned0, 0) = 0
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Members ON #Members (ResourceID);

WITH
--#include ModelNames
SELECT mn.ResourceID, mn.Model, mn.Family, mn.Generation
INTO #Models
FROM ModelNames AS mn
WHERE mn.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Models ON #Models (ResourceID);

-- The window's rows for the members, as they are. Grouping straight from the ConfigMgr function took over a
-- minute at 25,000 devices on compatibility level 110 (Dec 2026); reading first and grouping the temp table
-- takes seconds.
SELECT x.ResourceID, x.Date0, x.TypeOfEvent0, x.minutesTotal0,
       ISNULL(x.hr0_10, 0) + ISNULL(x.hr1_20, 0) + ISNULL(x.hr2_30, 0) + ISNULL(x.hr3_40, 0) + ISNULL(x.hr4_50, 0) + ISNULL(x.hr5_60, 0) AS MinNight
INTO #PowerRaw
FROM dbo.fn_rbac_GS_POWER_MANAGEMENT_DAY(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
  AND x.Date0 >= (SELECT s.Since FROM #Settings AS s)
  AND x.TypeOfEvent0 IN (N'ComputerOn', N'ComputerActive', N'MonitorOn')
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));

-- One row per device and day: minutes on, in use and monitor on, and minutes on between midnight and 6 AM.
SELECT
    r.ResourceID,
    r.Date0,
    SUM(CASE WHEN r.TypeOfEvent0 = N'ComputerOn' THEN 1 ELSE 0 END) AS HasOn,
    SUM(CASE WHEN r.TypeOfEvent0 = N'ComputerOn' THEN r.minutesTotal0 ELSE 0 END) AS MinOn,
    SUM(CASE WHEN r.TypeOfEvent0 = N'ComputerActive' THEN r.minutesTotal0 ELSE 0 END) AS MinActive,
    SUM(CASE WHEN r.TypeOfEvent0 = N'MonitorOn' THEN r.minutesTotal0 ELSE 0 END) AS MinMonitor,
    SUM(CASE WHEN r.TypeOfEvent0 = N'ComputerOn' THEN r.MinNight ELSE 0 END) AS MinOnNight
INTO #Power
FROM #PowerRaw AS r
GROUP BY r.ResourceID, r.Date0;
CREATE CLUSTERED INDEX IX_Power ON #Power (ResourceID);

SELECT x.ResourceID, x.TopConsoleUser0
INTO #Usage
FROM dbo.fn_rbac_GS_SYSTEM_CONSOLE_USAGE(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Usage ON #Usage (ResourceID);

WITH Per_device AS (
    SELECT
        p.ResourceID,
        SUM(CASE WHEN p.HasOn > 0 THEN 1 ELSE 0 END) AS DaysReported,
        SUM(p.MinOn) AS MinOn,
        SUM(p.MinActive) AS MinActive,
        SUM(p.MinMonitor) AS MinMonitor,
        SUM(CASE WHEN p.HasOn > 0 AND p.MinOnNight >= 330 THEN 1 ELSE 0 END) AS NightsOn,
        MAX(p.Date0) AS LastDay
    FROM #Power AS p
    GROUP BY p.ResourceID
),
Device_rows AS (
    SELECT
        m.Device,
        ISNULL(mn.Model, N'Unknown') AS Model,
        ISNULL(mn.Family, N'Unknown') AS Family,
        ISNULL(mn.Generation, N'') AS Generation,
        NULLIF(LTRIM(RTRIM(u.TopConsoleUser0)), N'') AS TopUser,
        pd.DaysReported,
        CAST(pd.MinOn / 60.0 / NULLIF(pd.DaysReported, 0) AS decimal(5, 1)) AS HoursOn,
        CAST(pd.MinActive / 60.0 / NULLIF(pd.DaysReported, 0) AS decimal(5, 1)) AS HoursActive,
        CAST(pd.MinMonitor / 60.0 / NULLIF(pd.DaysReported, 0) AS decimal(5, 1)) AS HoursMonitor,
        CAST(1.0 - pd.MinActive * 1.0 / NULLIF(pd.MinOn, 0) AS decimal(5, 3)) AS IdleShare,
        pd.NightsOn,
        pd.LastDay,
        s.Days
    FROM #Members AS m
    CROSS JOIN #Settings AS s
    LEFT JOIN #Models AS mn ON mn.ResourceID = m.ResourceID
    LEFT JOIN #Usage AS u ON u.ResourceID = m.ResourceID
    LEFT JOIN Per_device AS pd ON pd.ResourceID = m.ResourceID AND pd.DaysReported > 0
)
SELECT
    d.Device, d.Model, d.Family, d.Generation, d.TopUser, d.DaysReported, d.HoursOn, d.HoursActive, d.HoursMonitor,
    d.IdleShare, d.NightsOn, d.LastDay,
    CASE
        WHEN d.DaysReported IS NULL                                    THEN N'No data'
        WHEN d.NightsOn * 2 >= d.DaysReported                          THEN N'On most nights'
        WHEN d.HoursActive < 0.5                                       THEN N'Hardly used'
        ELSE N'Normal'
    END AS Status,
    CASE WHEN d.DaysReported IS NOT NULL AND d.NightsOn * 2 >= d.DaysReported THEN 1 ELSE 0 END AS IsOnNights,
    CASE WHEN d.DaysReported IS NOT NULL AND d.NightsOn * 2 < d.DaysReported AND d.HoursActive < 0.5 THEN 1 ELSE 0 END AS IsHardlyUsed,
    CASE WHEN d.DaysReported IS NULL THEN 1 ELSE 0 END AS IsNoData,
    CASE WHEN d.DaysReported IS NOT NULL THEN 1 ELSE 0 END AS HasData,
    d.Days AS DaysUsed,
    CAST(AVG(d.HoursOn) OVER () AS decimal(5, 1)) AS AllHoursOn,
    CAST(AVG(d.HoursActive) OVER () AS decimal(5, 1)) AS AllHoursActive,
    CAST(AVG(d.HoursOn) OVER (PARTITION BY d.Family, d.Generation) AS decimal(5, 1)) AS GenHoursOn,
    CAST(AVG(d.HoursActive) OVER (PARTITION BY d.Family, d.Generation) AS decimal(5, 1)) AS GenHoursActive
FROM Device_rows AS d
ORDER BY CASE WHEN d.DaysReported IS NULL THEN 1 ELSE 0 END, d.NightsOn DESC, d.HoursOn DESC, d.Device;

DROP TABLE IF EXISTS #Settings, #Members, #Models, #PowerRaw, #Power, #Usage;
