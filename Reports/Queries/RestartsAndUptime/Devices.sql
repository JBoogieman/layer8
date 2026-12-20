/*
Purpose:    One row per valid client device in the collection: when Windows last started, how many days it has
            been up, and how many restarts inventory saw in the last 90 days. Longest up first.
Parameters: @UserSIDs, @CollID, @UpDays (text; days up from which a device counts as "up too long", 7 if blank)
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001', @UpDays nvarchar(5) = N'7';
Times:      LastBoot = OPERATING_SYSTEM.LastBootUpTime0, the device's own local time, as of its last hardware
            inventory; DaysUp compares it with GETDATE() (a few hours either way across time zones), as Pending
            restarts does. The history's TimeStamp is the site server's local time. LastActive =
            CH_ClientSummary.LastActiveTime (UTC), shown in the database server's time zone.
Tier:       default (history needs nothing extra: inventory keeps it until Delete Aged Inventory History, 90 days)
Notes:      ConfigMgr never records how long a boot takes (that is in the event log, which only the Layer8 collector
            reads). What inventory does keep is LastBootUpTime: every distinct value in the current row and the
            history (v_HS_OPERATING_SYSTEM) from the last 90 days is a restart. It undercounts: two restarts between
            hardware inventory runs look like one. Values within 5 minutes of each other count once (a time zone
            or clock change can move the reported boot time slightly). History is read for the collection's
            members only, which the reader's scopes already limit (see lint-allow.txt).
            Pending = CombinedDeviceResources.ClientState other than 0, as Pending restarts.
Speed:      Members first, then each ConfigMgr function and the OS history read once into a temp table
            (members only), then the last step joins the temp tables.
*/
SET NOCOUNT ON;
DROP TABLE IF EXISTS #Settings, #Members, #Models, #OS, #Boots, #Health, #Usage, #Restart;

SELECT ISNULL(NULLIF(TRY_CAST(@UpDays AS int), 0), 7) AS UpDays,
       DATEADD(DAY, -90, GETDATE()) AS Since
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

SELECT x.ResourceID, x.Caption0, x.LastBootUpTime0, x.TimeStamp
INTO #OS
FROM dbo.fn_rbac_GS_OPERATING_SYSTEM(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_OS ON #OS (ResourceID);

-- Every boot time inventory reported in the last 90 days: the history plus the current row.
SELECT b.ResourceID, b.BootAt, b.TimeStamp
INTO #Boots
FROM (
    SELECT h.ResourceID, h.LastBootUpTime0 AS BootAt, h.TimeStamp
    FROM dbo.v_HS_OPERATING_SYSTEM AS h
    WHERE h.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
      AND h.TimeStamp >= DATEADD(DAY, -100, GETDATE())
    UNION ALL
    SELECT o.ResourceID, o.LastBootUpTime0, o.TimeStamp
    FROM #OS AS o
) AS b
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Boots ON #Boots (ResourceID, BootAt);

SELECT x.ResourceID, x.LastActiveTime
INTO #Health
FROM dbo.fn_rbac_CH_ClientSummary(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Health ON #Health (ResourceID);

SELECT x.ResourceID, x.TopConsoleUser0
INTO #Usage
FROM dbo.fn_rbac_GS_SYSTEM_CONSOLE_USAGE(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Usage ON #Usage (ResourceID);

SELECT x.MachineID AS ResourceID, x.ClientState
INTO #Restart
FROM dbo.fn_rbac_CombinedDeviceResources(@UserSIDs) AS x
WHERE x.MachineID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Restart ON #Restart (ResourceID);

WITH Ordered AS (
    -- A boot time counts when it is more than 5 minutes after the one before it.
    SELECT b.ResourceID, b.BootAt, b.TimeStamp,
           LAG(b.BootAt) OVER (PARTITION BY b.ResourceID ORDER BY b.BootAt) AS PrevBoot
    FROM #Boots AS b
    WHERE b.BootAt IS NOT NULL
),
BootStats AS (
    SELECT o.ResourceID,
           SUM(CASE WHEN o.BootAt >= s.Since AND (o.PrevBoot IS NULL OR DATEDIFF(MINUTE, o.PrevBoot, o.BootAt) > 5) THEN 1 ELSE 0 END) AS Restarts90,
           MIN(o.TimeStamp) AS HistoryFrom
    FROM Ordered AS o
    CROSS JOIN #Settings AS s
    GROUP BY o.ResourceID
),
Device_rows AS (
    SELECT
        m.Device,
        ISNULL(mn.Model, N'Unknown') AS Model,
        ISNULL(mn.Family, N'Unknown') AS Family,
        ISNULL(mn.Generation, N'') AS Generation,
        NULLIF(LTRIM(RTRIM(u.TopConsoleUser0)), N'') AS TopUser,
        REPLACE(os.Caption0, N'Microsoft ', N'') AS OperatingSystem,
        os.LastBootUpTime0 AS LastBoot,
        CASE WHEN os.LastBootUpTime0 IS NOT NULL THEN DATEDIFF(HOUR, os.LastBootUpTime0, GETDATE()) / 24 END AS DaysUp,
        bs.Restarts90,
        CASE WHEN bs.HistoryFrom < s.Since THEN 90 ELSE DATEDIFF(DAY, bs.HistoryFrom, GETDATE()) END AS HistoryDays,
        DATEADD(MINUTE, DATEDIFF(MINUTE, GETUTCDATE(), GETDATE()), h.LastActiveTime) AS LastActive,
        r.ClientState,
        s.UpDays
    FROM #Members AS m
    CROSS JOIN #Settings AS s
    LEFT JOIN #Models AS mn ON mn.ResourceID = m.ResourceID
    LEFT JOIN #OS AS os ON os.ResourceID = m.ResourceID
    LEFT JOIN BootStats AS bs ON bs.ResourceID = m.ResourceID
    LEFT JOIN #Health AS h ON h.ResourceID = m.ResourceID
    LEFT JOIN #Usage AS u ON u.ResourceID = m.ResourceID
    LEFT JOIN #Restart AS r ON r.ResourceID = m.ResourceID
)
SELECT
    x.Device, x.Model, x.Family, x.Generation, x.TopUser, x.OperatingSystem, x.LastBoot, x.DaysUp,
    x.Restarts90, x.HistoryDays, x.LastActive,
    CASE WHEN x.ClientState IS NULL THEN N'' WHEN x.ClientState = 0 THEN N'No' ELSE N'Yes' END AS PendingRestart,
    CASE
        WHEN x.DaysUp IS NULL       THEN N'No data'
        WHEN x.DaysUp >= 30         THEN N'Up 30 days or more'
        WHEN x.DaysUp >= x.UpDays   THEN CONCAT(N'Up ', x.UpDays, N' to 29 days')
        ELSE CONCAT(N'Up under ', x.UpDays, N' days')
    END AS Status,
    CASE WHEN x.DaysUp IS NULL THEN 3 WHEN x.DaysUp >= 30 THEN 0 WHEN x.DaysUp >= x.UpDays THEN 1 ELSE 2 END AS StatusSort,
    CASE WHEN x.DaysUp >= x.UpDays THEN 1 ELSE 0 END AS IsUpLong,
    CASE WHEN x.DaysUp >= 30 THEN 1 ELSE 0 END AS IsUp30,
    CASE WHEN x.DaysUp >= x.UpDays AND x.ClientState <> 0 THEN 1 ELSE 0 END AS IsUpLongPending,
    CASE WHEN x.DaysUp IS NULL THEN 1 ELSE 0 END AS IsNoData,
    x.UpDays AS UpDaysUsed,
    CAST(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY x.DaysUp) OVER () AS decimal(9, 1)) AS AllMedianDaysUp,
    CAST(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY x.DaysUp) OVER (PARTITION BY x.Family, x.Generation) AS decimal(9, 1)) AS GenMedianDaysUp
FROM Device_rows AS x
ORDER BY CASE WHEN x.DaysUp IS NULL THEN 1 ELSE 0 END, x.DaysUp DESC, x.Device;

DROP TABLE IF EXISTS #Settings, #Members, #Models, #OS, #Boots, #Health, #Usage, #Restart;
