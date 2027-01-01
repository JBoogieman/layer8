/*
Purpose:    The monthly Windows updates from the last 90 days side by side. Part = Month: one row per month with its
            figures, newest first. Part = Line: the share of devices that had it, every third day after the release.
Parameters: @UserSIDs, @CollID, @Goal (text; days to patch to aim for, 14 if blank)
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001', @Goal nvarchar(5) = N'14';
Times:      dates only; the age of a month is counted with GETDATE()
Tier:       extra (the Quick Fix Engineering class, see Devices.sql)
Notes:      Same groups and figures as Devices.sql (_Shared\PatchSteps.cte.sql). A line stops at today: no point for days
            that haven't come yet.
Speed:      Each source read once for the members, then temp tables only.
*/
SET NOCOUNT ON;
--#include PatchSteps

DROP TABLE IF EXISTS #Months, #Sums;

WITH
--#include PatchMonths
SELECT pm.MonthStart, pm.Released, pm.MonthName, pm.Nr, ISNULL(NULLIF(TRY_CAST(@Goal AS int), 0), 14) AS Goal,
       DATEDIFF(DAY, pm.Released, GETDATE()) AS Age
INTO #Months
FROM PatchMonths AS pm;

WITH Numbered AS (
    SELECT d.MonthStart, d.Days, d.Status, d.Estimated, mo.Goal,
           SUM(CASE WHEN d.Status IN (N'Patched', N'Not patched yet') THEN 1 ELSE 0 END) OVER (PARTITION BY d.MonthStart) AS Counted,
           ROW_NUMBER() OVER (PARTITION BY d.MonthStart ORDER BY CASE WHEN d.Days IS NULL THEN 1 ELSE 0 END, d.Days) AS Place
    FROM #DeviceMonths AS d
    INNER JOIN #Months AS mo ON mo.MonthStart = d.MonthStart
)
SELECT n.MonthStart, MAX(n.Counted) AS Counted, MAX(n.Estimated) AS Estimated, COUNT(*) AS Devices,
       SUM(CASE WHEN n.Status = N'Patched' THEN 1 ELSE 0 END) AS Patched,
       SUM(CASE WHEN n.Status = N'Not patched yet' THEN 1 ELSE 0 END) AS Waiting,
       SUM(CASE WHEN n.Days <= n.Goal THEN 1 ELSE 0 END) AS InGoal,
       MAX(CASE WHEN n.Place = CEILING(n.Counted * 0.5) THEN n.Days END) AS HalfDays,
       MAX(CASE WHEN n.Place = CEILING(n.Counted * 0.9) THEN n.Days END) AS NinetyDays
INTO #Sums
FROM Numbered AS n
GROUP BY n.MonthStart;

SELECT N'Month' AS Part, CAST(mo.Nr AS nvarchar(5)) AS MonthNr, mo.MonthName + CASE WHEN s.Estimated = 1 THEN N' (estimated)' ELSE N'' END AS MonthName,
       mo.Released, mo.Nr, CAST(NULL AS int) AS Day, CAST(NULL AS decimal(9, 1)) AS SharePercent,
       s.HalfDays, s.NinetyDays,
       CASE WHEN mo.Age >= mo.Goal THEN CAST(s.InGoal * 1.0 / NULLIF(s.Counted, 0) AS decimal(9, 4)) END AS InGoalShare,
       CAST(s.Patched * 1.0 / NULLIF(s.Counted, 0) AS decimal(9, 4)) AS PatchedShare,
       s.Patched, s.Waiting, s.Devices - s.Counted AS NotCounted
FROM #Months AS mo
INNER JOIN #Sums AS s ON s.MonthStart = mo.MonthStart
UNION ALL
SELECT N'Line', CAST(mo.Nr AS nvarchar(5)), mo.MonthName, mo.Released, mo.Nr, dy.Day,
       CAST(100.0 * (SELECT COUNT(*) FROM #DeviceMonths AS d WHERE d.MonthStart = mo.MonthStart AND d.Days <= dy.Day) / s.Counted AS decimal(9, 1)),
       NULL, NULL, NULL, NULL, NULL, NULL, NULL
FROM #Months AS mo
INNER JOIN #Sums AS s ON s.MonthStart = mo.MonthStart AND s.Counted > 0
INNER JOIN (VALUES (0), (3), (6), (9), (12), (15), (18), (21), (24), (27), (30), (33), (36), (39), (42), (45)) AS dy (Day)
    ON dy.Day <= mo.Age
ORDER BY Part DESC, Nr, Day;

DROP TABLE IF EXISTS #Months, #Sums, #List, #Families, #Calendar, #Members, #OS, #Scan, #Rows, #Fixes, #First, #Early, #Common, #CommonFixes, #Pairs, #Learned, #Updates, #Targets, #Hits, #Newer, #DeviceMonths;
