/*
Purpose:    One row per valid client device in the collection for one monthly Windows update: how many days after its
            release the device had it, or why there's no number. Waiting devices first, then the slowest.
Parameters: @UserSIDs, @CollID, @Month (text; 0 = the newest monthly update, 1 = the one before, 2 = the one before that),
            @Goal (text; days to patch to aim for, 14 if blank)
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001', @Month nvarchar(5) = N'0', @Goal nvarchar(5) = N'14';
Times:      InstalledOn is the device's own date. LastInventory = WORKSTATION_STATUS.LastHWScan, the site server's local time.
Tier:       extra (the Quick Fix Engineering class, off by default: tick it in client settings, Hardware Inventory, Set
            Classes. No collector)
Notes:      How a device gets its group, and what's left out: _Shared\PatchSteps.cte.sql. Counted = patched with a date or
            still waiting. HalfDays and NinetyDays are the day on which half and 90% of the counted devices had it, waiting
            ones included, and empty while that many don't have it yet. InGoalShare is empty until the goal's days have passed.
            For a waiting device Days is how long it had been waiting at its last inventory.
Speed:      Each source read once for the members, then temp tables only.
*/
SET NOCOUNT ON;
--#include PatchSteps

DROP TABLE IF EXISTS #Models, #Usage, #Month;

WITH
--#include ModelNames
SELECT mn.ResourceID, mn.Model, mn.Family, mn.Generation
INTO #Models
FROM ModelNames AS mn
WHERE mn.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Models ON #Models (ResourceID);

SELECT x.ResourceID, x.TopConsoleUser0
INTO #Usage
FROM dbo.fn_rbac_GS_SYSTEM_CONSOLE_USAGE(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Usage ON #Usage (ResourceID);

WITH
--#include PatchMonths
SELECT pm.MonthStart, pm.Released, pm.MonthName, ISNULL(NULLIF(TRY_CAST(@Goal AS int), 0), 14) AS Goal,
       DATEDIFF(DAY, pm.Released, GETDATE()) AS Age
INTO #Month
FROM PatchMonths AS pm
WHERE pm.Nr = (SELECT MAX(p2.Nr) FROM PatchMonths AS p2 WHERE p2.Nr <= ISNULL(TRY_CAST(@Month AS int), 0));

WITH Ranked AS (
    SELECT d.ResourceID, d.Device, d.Build, d.UBR, d.LastInventory, d.Estimated, d.Status, d.Reason, d.InstalledOn, d.Days, d.KB,
           mo.Goal, mo.Age, mo.Released, mo.MonthName,
           ISNULL(mn.Model, N'Unknown') AS Model, ISNULL(mn.Family, N'Unknown') AS Family, ISNULL(mn.Generation, N'') AS Generation,
           CASE WHEN d.Status IN (N'Patched', N'Not patched yet') THEN 1 ELSE 0 END AS IsCounted
    FROM #DeviceMonths AS d
    INNER JOIN #Month AS mo ON mo.MonthStart = d.MonthStart
    LEFT JOIN #Models AS mn ON mn.ResourceID = d.ResourceID
),
Numbered AS (
    SELECT r.ResourceID, r.Device, r.Build, r.UBR, r.LastInventory, r.Estimated, r.Status, r.Reason, r.InstalledOn, r.Days, r.KB,
           r.Goal, r.Age, r.Released, r.MonthName, r.Model, r.Family, r.Generation, r.IsCounted,
           SUM(r.IsCounted) OVER () AS Counted,
           SUM(r.IsCounted) OVER (PARTITION BY r.Family, r.Generation) AS ModelCounted,
           ROW_NUMBER() OVER (ORDER BY CASE WHEN r.Days IS NULL THEN 1 ELSE 0 END, r.Days) AS Place,
           ROW_NUMBER() OVER (PARTITION BY r.Family, r.Generation ORDER BY CASE WHEN r.Days IS NULL THEN 1 ELSE 0 END, r.Days) AS ModelPlace
    FROM Ranked AS r
),
Figures AS (
    SELECT n.ResourceID, n.Device, n.Build, n.UBR, n.LastInventory, n.Estimated, n.Status, n.Reason, n.InstalledOn, n.Days, n.KB,
           n.Goal, n.Age, n.Released, n.MonthName, n.Model, n.Family, n.Generation, n.IsCounted, n.Counted,
           MAX(CASE WHEN n.Place = CEILING(n.Counted * 0.5) THEN n.Days END) OVER () AS HalfDays,
           MAX(CASE WHEN n.Place = CEILING(n.Counted * 0.9) THEN n.Days END) OVER () AS NinetyDays,
           MAX(CASE WHEN n.ModelPlace = CEILING(n.ModelCounted * 0.5) THEN n.Days END) OVER (PARTITION BY n.Family, n.Generation) AS ModelHalfDays,
           SUM(CASE WHEN n.Days <= n.Goal THEN 1 ELSE 0 END) OVER () AS InGoal
    FROM Numbered AS n
)
SELECT
    f.Device, f.Model, f.Family, f.Generation,
    f.Status, f.Reason,
    CASE WHEN f.Status = N'Patched' THEN f.Days
         WHEN f.Status = N'Not patched yet' THEN DATEDIFF(DAY, f.Released, f.LastInventory) END AS Days,
    f.InstalledOn,
    N'KB' + CAST(f.KB AS nvarchar(10)) AS KB,
    ISNULL(CAST(f.Build AS nvarchar(10)) + ISNULL(N'.' + CAST(f.UBR AS nvarchar(10)), N''), N'') AS Build,
    NULLIF(LTRIM(RTRIM(u.TopConsoleUser0)), N'') AS TopUser,
    f.LastInventory,
    f.MonthName, f.Released, f.Goal, f.Age,
    f.HalfDays, f.NinetyDays, f.ModelHalfDays,
    CASE WHEN f.Age >= f.Goal THEN CAST(f.InGoal * 1.0 / NULLIF(f.Counted, 0) AS decimal(9, 4)) END AS InGoalShare,
    f.IsCounted,
    CASE WHEN f.Status = N'Patched' THEN 1 ELSE 0 END AS IsPatched,
    CASE WHEN f.Days <= f.Goal THEN 1 ELSE 0 END AS IsInGoal,
    CASE WHEN f.Days > f.Goal THEN 1 ELSE 0 END AS IsOverGoal,
    CASE WHEN f.Status = N'Not patched yet' THEN 1 ELSE 0 END AS IsWaiting,
    1 - f.IsCounted AS IsNotCounted,
    MAX(f.Estimated) OVER () AS IsEstimated,
    MAX(CASE WHEN f.Reason = N'Needs a newer list' THEN 1 ELSE 0 END) OVER () AS NeedsList,
    CASE WHEN ISNULL(f.Reason, N'') = N'No installed updates reported' THEN 0 ELSE 1 END AS HasData
FROM Figures AS f
LEFT JOIN #Usage AS u ON u.ResourceID = f.ResourceID
ORDER BY CASE f.Status WHEN N'Not patched yet' THEN 0 WHEN N'Patched' THEN 1 WHEN N'Not heard from' THEN 2 WHEN N'Date unknown' THEN 3 ELSE 4 END,
         CASE WHEN f.Status = N'Patched' THEN f.Days ELSE 0 END DESC, f.LastInventory DESC, f.Device;

DROP TABLE IF EXISTS #Models, #Usage, #Month, #List, #Families, #Calendar, #Members, #OS, #Scan, #Rows, #Fixes, #First, #Early, #Common, #CommonFixes, #Pairs, #Learned, #Updates, #Targets, #Hits, #Newer, #DeviceMonths;
