/*
Purpose:    Shared steps, pasted in by "--#include PatchSteps" (Days to patch): fills #DeviceMonths with one row per valid
            client device in the collection and monthly update from the last 90 days, and which group it's in.
Parameters: @UserSIDs, @CollID
SSMS:       Run a report's query, not this file.
Times:      InstalledOn0 is a date without a time, and looks like UTC (lab, Dec 31, 2026: an install that ended at
            10:28 PM Central is dated the next day). Inventory TimeStamps are the site server's local time. Both are
            compared with GETDATE().
Tier:       extra (the Quick Fix Engineering class, off by default. No collector)
Notes:      Release day = the second Tuesday of the month. Patched = the first day the device listed that month's update
            or a newer one. Windows drops an update from its list when a newer one replaces it; inventory history keeps
            the row with its date for 90 days by default, counted from when it was first reported, so a month older than
            that would only show the slow devices and is left out.
            Groups: Patched, Not patched yet (inventory since the release, no sign of it), Date unknown (the Windows
            build says yes, no date), Not heard from (no inventory since the release), Not measured (see Reason).
            A month newer than WindowsUpdates is worked out from the devices (Estimated = 1). Each month brings two
            packages Windows lists as "Security Update": the update itself and its servicing stack, which is never
            installed later than the update. The month counts only when that picture is clear: two such packages,
            on 20 devices or more, and no month missing since the last one on the list (an update approved after the next
            one came out would otherwise get the wrong release day). If not: Reason = Needs a newer list.
            History rows with no HotFixID are ConfigMgr's "it went away" markers.
Speed:      Members first, then each source read once into a temp table (members only), then temp tables only.
*/
DROP TABLE IF EXISTS #List, #Families, #Calendar, #Members, #OS, #Scan, #Rows, #Fixes, #First, #Early, #Common, #CommonFixes, #Pairs, #Learned, #Updates, #Targets, #Hits, #Older, #Newer, #DeviceMonths;

WITH
--#include WindowsUpdates
SELECT wu.Build, wu.UBR, wu.KB, wu.Released
INTO #List
FROM WindowsUpdates AS wu;

-- Releases that share their updates (24H2, 25H2 and 26H2 do) are one family, named after the lowest build.
SELECT a.Build, MIN(b.Build) AS Family
INTO #Families
FROM #List AS a
INNER JOIN #List AS b ON b.KB = a.KB
GROUP BY a.Build;

-- The second Tuesday of this month and the twelve before it. Day 0 (Jan 1, 1900) was a Monday.
SELECT x.MonthStart, x.Released, LEAD(x.Released, 1, '9999-12-31') OVER (ORDER BY x.Released) AS NextReleased,
       CASE WHEN x.Released <= CAST(GETDATE() AS date) AND DATEDIFF(DAY, x.Released, GETDATE()) < 90 THEN 1 ELSE 0 END AS IsShown
INTO #Calendar
FROM (
    SELECT CAST(f.FirstDay AS date) AS MonthStart,
           CAST(DATEADD(DAY, (8 - DATEDIFF(DAY, 0, f.FirstDay) % 7) % 7 + 7, f.FirstDay) AS date) AS Released
    FROM (SELECT DATEADD(MONTH, DATEDIFF(MONTH, 0, GETDATE()) - n.n, 0) AS FirstDay
          FROM (VALUES (0), (1), (2), (3), (4), (5), (6), (7), (8), (9), (10), (11), (12)) AS n (n)) AS f
) AS x
WHERE x.Released <= CAST(GETDATE() AS date);

SELECT sys.ResourceID, sys.Name0 AS Device, TRY_CAST(PARSENAME(sys.BuildExt, 2) AS int) AS HeartbeatBuild, TRY_CAST(PARSENAME(sys.BuildExt, 1) AS int) AS UBR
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

SELECT x.ResourceID, MAX(TRY_CAST(x.BuildNumber0 AS int)) AS Build, MAX(CASE WHEN x.Caption0 LIKE N'%Server%' THEN 1 ELSE 0 END) AS IsServer,
       CAST(MAX(x.InstallDate0) AS date) AS WindowsInstalled
INTO #OS
FROM dbo.fn_rbac_GS_OPERATING_SYSTEM(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
GROUP BY x.ResourceID
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_OS ON #OS (ResourceID);

SELECT x.ResourceID, MAX(x.LastHWScan) AS LastInventory
INTO #Scan
FROM dbo.fn_rbac_GS_WORKSTATION_STATUS(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
GROUP BY x.ResourceID
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Scan ON #Scan (ResourceID);

SELECT x.ResourceID, x.HotFixID0, x.Description0, x.InstalledOn0, x.TimeStamp, 1 AS IsCurrent
INTO #Rows
FROM dbo.fn_rbac_GS_QUICK_FIX_ENGINEERING(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
UNION ALL
SELECT h.ResourceID, h.HotFixID0, h.Description0, h.InstalledOn0, h.TimeStamp, 0
FROM dbo.v_HS_QUICK_FIX_ENGINEERING AS h
WHERE h.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Rows ON #Rows (ResourceID);

-- When the device first reported installed updates, as far as the site remembers.
SELECT r.ResourceID, MIN(r.TimeStamp) AS FirstReport
INTO #First
FROM #Rows AS r
GROUP BY r.ResourceID;
CREATE CLUSTERED INDEX IX_First ON #First (ResourceID);

-- One row per device and update: the earliest date it gave. A date before the update could exist or after today is a wrong clock.
SELECT r.ResourceID, k.KB, fam.Family, MIN(CASE WHEN k.InstalledOn <= DATEADD(DAY, 1, GETDATE()) THEN k.InstalledOn END) AS InstalledOn,
       MAX(CASE WHEN r.Description0 = N'Security Update' THEN 1 ELSE 0 END) AS IsSecurity, MAX(r.IsCurrent) AS IsCurrent
INTO #Fixes
FROM #Rows AS r
INNER JOIN #OS AS os ON os.ResourceID = r.ResourceID
INNER JOIN #Families AS fam ON fam.Build = os.Build
CROSS APPLY (
    SELECT TRY_CAST(SUBSTRING(LTRIM(RTRIM(r.HotFixID0)), 3, 10) AS int) AS KB,
           CASE WHEN r.InstalledOn0 LIKE N'%/%/%' THEN TRY_CONVERT(date, r.InstalledOn0, 101) ELSE TRY_CONVERT(date, r.InstalledOn0, 121) END AS InstalledOn
) AS k
WHERE r.HotFixID0 LIKE N'KB[0-9]%'
  AND os.IsServer = 0
GROUP BY r.ResourceID, k.KB, fam.Family;
CREATE CLUSTERED INDEX IX_Fixes ON #Fixes (KB, ResourceID);

-- Months after the list: the "Security Update" packages that showed up in each, by the day the first devices got them
-- (the third device, or the first half percent of them, so a few wrong clocks don't count).
SELECT e.Family, e.KB, e.Devices, c.Released
INTO #Early
FROM (
    SELECT d.Family, d.KB, d.Devices, MIN(d.InstalledOn) AS FirstInstalled
    FROM (
        SELECT f.Family, f.KB, f.InstalledOn, COUNT(*) OVER (PARTITION BY f.Family, f.KB) AS Devices,
               ROW_NUMBER() OVER (PARTITION BY f.Family, f.KB ORDER BY f.InstalledOn) AS Nr
        FROM #Fixes AS f
        WHERE f.IsSecurity = 1
          AND f.InstalledOn IS NOT NULL
          AND NOT EXISTS (SELECT 1 FROM #List AS l WHERE l.KB = f.KB)
    ) AS d
    WHERE d.Nr >= 3
      AND d.Nr >= d.Devices * 0.005
    GROUP BY d.Family, d.KB, d.Devices
) AS e
INNER JOIN #Calendar AS c ON e.FirstInstalled >= c.Released AND e.FirstInstalled < c.NextReleased
WHERE c.Released > (SELECT MAX(l.Released) FROM #List AS l);

SELECT x.Family, x.Released, x.KB, x.Devices, COUNT(*) OVER (PARTITION BY x.Family, x.Released) AS Packages
INTO #Common
FROM (SELECT e.Family, e.Released, e.KB, e.Devices, MAX(e.Devices) OVER (PARTITION BY e.Family, e.Released) AS Most FROM #Early AS e) AS x
WHERE x.Devices >= x.Most * 0.1;

-- Of a month's two packages, the update is the one that's never installed before the other. Packages far fewer devices
-- have (a preview's) don't count; a third common one means the picture isn't clear.
SELECT c.Family, c.Released, c.KB, c.Devices, c.Packages, f.ResourceID, f.InstalledOn
INTO #CommonFixes
FROM #Common AS c
INNER JOIN #Fixes AS f ON f.KB = c.KB AND f.Family = c.Family
WHERE c.Packages = 2
  AND f.InstalledOn IS NOT NULL;
CREATE CLUSTERED INDEX IX_CommonFixes ON #CommonFixes (ResourceID, Released);

SELECT d.Family, d.Released, d.KB, d.Devices,
       SUM(CASE WHEN d.InstalledOn = d.LastDate AND d.FirstDate < d.LastDate THEN 1 ELSE 0 END) AS Later,
       SUM(CASE WHEN d.InstalledOn = d.FirstDate AND d.FirstDate < d.LastDate THEN 1 ELSE 0 END) AS Earlier,
       COUNT(*) AS Both
INTO #Pairs
FROM (
    SELECT cf.Family, cf.Released, cf.KB, cf.Devices, cf.InstalledOn,
           MIN(cf.InstalledOn) OVER (PARTITION BY cf.ResourceID, cf.Released) AS FirstDate,
           MAX(cf.InstalledOn) OVER (PARTITION BY cf.ResourceID, cf.Released) AS LastDate,
           COUNT(*) OVER (PARTITION BY cf.ResourceID, cf.Released) AS Listed
    FROM #CommonFixes AS cf
) AS d
WHERE d.Listed = 2
GROUP BY d.Family, d.Released, d.KB, d.Devices;

WITH Picked AS (
    SELECT pr.Family, pr.Released, pr.KB
    FROM #Pairs AS pr
    WHERE pr.Devices >= 20
      AND pr.Both >= 20
      AND pr.Later >= 3
      AND pr.Later >= 10 * pr.Earlier
),
Levels AS (
    -- The patch level that goes with it: the one most of its devices report, above everything on the list.
    SELECT p.Family, p.Released, p.KB, m.UBR,
           ROW_NUMBER() OVER (PARTITION BY p.Family, p.Released ORDER BY COUNT(*) DESC, m.UBR) AS Nr
    FROM Picked AS p
    INNER JOIN #Fixes AS f ON f.KB = p.KB AND f.Family = p.Family AND f.IsCurrent = 1
    INNER JOIN #Members AS m ON m.ResourceID = f.ResourceID
    INNER JOIN #Families AS fam ON fam.Build = m.HeartbeatBuild AND fam.Family = p.Family
    WHERE m.UBR > (SELECT MAX(l.UBR) FROM #List AS l WHERE l.Build = p.Family)
    GROUP BY p.Family, p.Released, p.KB, m.UBR
),
Chain AS (
    -- Every month since the list's last one has to be there, and the patch levels have to go up.
    SELECT v.Family, v.Released, v.KB, v.UBR,
           ROW_NUMBER() OVER (PARTITION BY v.Family ORDER BY v.Released) AS Nr,
           LAG(v.UBR, 1, 0) OVER (PARTITION BY v.Family ORDER BY v.Released) AS UBRBefore,
           (SELECT COUNT(*) FROM #Calendar AS c WHERE c.Released <= v.Released AND c.Released > (SELECT MAX(l.Released) FROM #List AS l WHERE l.Build = v.Family)) AS MonthsSinceList
    FROM Levels AS v
    WHERE v.Nr = 1
)
SELECT ch.Family, ch.Released, ch.KB, ch.UBR
INTO #Learned
FROM Chain AS ch
WHERE ch.Nr = ch.MonthsSinceList
  AND ch.UBR > ch.UBRBefore;

-- Every update we can name, by family: the list, then the ones worked out.
SELECT fam.Family, l.KB, l.UBR, MIN(l.Released) AS Released, 0 AS Estimated
INTO #Updates
FROM #List AS l
INNER JOIN #Families AS fam ON fam.Build = l.Build
GROUP BY fam.Family, l.KB, l.UBR
UNION ALL
SELECT le.Family, le.KB, le.UBR, le.Released, 1
FROM #Learned AS le;

-- What a device needs for each month: the first patch level released that month (the monthly
-- update itself, or its hotpatch).
SELECT u.Family, c.MonthStart, c.Released, c.NextReleased, MIN(u.UBR) AS UBR, MAX(u.Estimated) AS Estimated
INTO #Targets
FROM #Updates AS u
INNER JOIN #Calendar AS c ON u.Released >= c.Released AND u.Released < c.NextReleased
WHERE c.IsShown = 1
GROUP BY u.Family, c.MonthStart, c.Released, c.NextReleased;

-- The first day a device listed that patch level or a newer one, and which update that was.
SELECT h.ResourceID, h.MonthStart, h.InstalledOn, h.KB, h.IsTheUpdate, h.NoDate
INTO #Hits
FROM (
    SELECT f.ResourceID, t.MonthStart, f.InstalledOn, f.KB, CASE WHEN u.Released = t.Released THEN 1 ELSE 0 END AS IsTheUpdate,
           CASE WHEN f.InstalledOn IS NULL OR f.InstalledOn < u.Released THEN 1 ELSE 0 END AS NoDate,
           ROW_NUMBER() OVER (PARTITION BY f.ResourceID, t.MonthStart
                              ORDER BY CASE WHEN f.InstalledOn IS NULL OR f.InstalledOn < u.Released THEN 1 ELSE 0 END, f.InstalledOn, u.UBR) AS Nr
    FROM #Fixes AS f
    INNER JOIN #Updates AS u ON u.KB = f.KB AND u.Family = f.Family
    INNER JOIN #Targets AS t ON t.Family = f.Family AND u.UBR >= t.UBR
) AS h
WHERE h.Nr = 1;
CREATE CLUSTERED INDEX IX_Hits ON #Hits (ResourceID, MonthStart);

-- Security packages the list doesn't name but that were already around when it ends: servicing stacks of the months it has.
SELECT f.Family, f.KB
INTO #Older
FROM #Fixes AS f
CROSS JOIN (SELECT MAX(l.Released) AS Ends FROM #List AS l) AS e
GROUP BY f.Family, f.KB
HAVING SUM(CASE WHEN f.InstalledOn <= e.Ends THEN 1.0 ELSE 0 END) >= 0.05 * COUNT(*);

-- Devices whose list has a security package newer than every update we can name, so their state can't be told from the list.
SELECT DISTINCT f.ResourceID
INTO #Newer
FROM #Fixes AS f
WHERE f.IsCurrent = 1
  AND f.IsSecurity = 1
  AND f.InstalledOn > (SELECT MAX(l.Released) FROM #List AS l)
  AND NOT EXISTS (SELECT 1 FROM #Updates AS u WHERE u.KB = f.KB)
  AND NOT EXISTS (SELECT 1 FROM #Older AS o WHERE o.KB = f.KB AND o.Family = f.Family)
  AND NOT EXISTS (SELECT 1 FROM #Common AS c INNER JOIN #Learned AS le ON le.Family = c.Family AND le.Released = c.Released WHERE c.KB = f.KB AND c.Family = f.Family);
CREATE CLUSTERED INDEX IX_Newer ON #Newer (ResourceID);

SELECT g.ResourceID, g.Device, g.Build, g.UBR, g.LastInventory, g.MonthStart, g.Released, g.Estimated,
       CASE WHEN g.Reason IS NOT NULL THEN N'Not measured' ELSE g.Outcome END AS Status, g.Reason,
       CASE WHEN g.Reason IS NULL AND g.Outcome = N'Patched' THEN g.InstalledOn END AS InstalledOn,
       CASE WHEN g.Reason IS NULL AND g.Outcome = N'Patched' THEN DATEDIFF(DAY, g.Released, g.InstalledOn) END AS Days,
       CASE WHEN g.Reason IS NULL AND g.Outcome = N'Patched' THEN g.KB END AS KB
INTO #DeviceMonths
FROM (
    SELECT m.ResourceID, m.Device, os.Build, CASE WHEN m.HeartbeatBuild = os.Build THEN m.UBR END AS UBR, s.LastInventory,
           c.MonthStart, c.Released, ISNULL(t.Estimated, 0) AS Estimated, h.InstalledOn, h.KB,
           CASE
               WHEN h.NoDate = 0 THEN N'Patched'
               WHEN h.NoDate = 1 OR (m.HeartbeatBuild = os.Build AND m.UBR >= t.UBR) THEN N'Date unknown'
               WHEN s.LastInventory >= c.Released THEN N'Not patched yet'
               ELSE N'Not heard from'
           END AS Outcome,
           CASE
               WHEN os.IsServer = 1 THEN N'Windows Server'
               WHEN os.Build IS NULL OR fr.ResourceID IS NULL THEN N'No installed updates reported'
               WHEN os.WindowsInstalled >= c.Released THEN N'Windows installed after the release'
               WHEN fam.Family IS NULL THEN N'No updates for this Windows version'
               -- Microsoft had stopped updating this version before the list ends, so a newer list wouldn't help.
               WHEN t.UBR IS NULL AND c.Released > (SELECT MAX(l.Released) FROM #List AS l)
                    AND EXISTS (SELECT 1 FROM #List AS l WHERE l.Build = os.Build AND l.Released >= (SELECT MAX(c2.Released) FROM #Calendar AS c2 WHERE c2.Released <= (SELECT MAX(l2.Released) FROM #List AS l2))) THEN N'Needs a newer list'
               WHEN t.UBR IS NULL THEN N'No updates for this Windows version'
               -- A month's update the device already had replaced before it reported for the first time: the date would be too late.
               WHEN h.IsTheUpdate = 0 AND h.NoDate = 0 AND fr.FirstReport >= h.InstalledOn THEN N'Started reporting too late'
               WHEN h.ResourceID IS NULL AND nw.ResourceID IS NOT NULL AND NOT (m.HeartbeatBuild = os.Build AND ISNULL(m.UBR, 0) >= t.UBR) THEN N'Needs a newer list'
               -- A patch level between the list's oldest and newest that isn't on it.
               WHEN h.ResourceID IS NULL AND m.HeartbeatBuild = os.Build
                    AND m.UBR > (SELECT MIN(l.UBR) FROM #List AS l WHERE l.Build = os.Build) AND m.UBR < (SELECT MAX(l.UBR) FROM #List AS l WHERE l.Build = os.Build)
                    AND NOT EXISTS (SELECT 1 FROM #Updates AS u WHERE u.Family = fam.Family AND u.UBR = m.UBR) THEN N'Windows build not on Microsoft''s list'
           END AS Reason
    FROM #Members AS m
    CROSS JOIN #Calendar AS c
    LEFT JOIN #OS AS os ON os.ResourceID = m.ResourceID
    LEFT JOIN #Scan AS s ON s.ResourceID = m.ResourceID
    LEFT JOIN #First AS fr ON fr.ResourceID = m.ResourceID
    LEFT JOIN #Families AS fam ON fam.Build = os.Build
    LEFT JOIN #Targets AS t ON t.Family = fam.Family AND t.MonthStart = c.MonthStart
    LEFT JOIN #Hits AS h ON h.ResourceID = m.ResourceID AND h.MonthStart = c.MonthStart
    LEFT JOIN #Newer AS nw ON nw.ResourceID = m.ResourceID
    WHERE c.IsShown = 1
) AS g;
CREATE CLUSTERED INDEX IX_DeviceMonths ON #DeviceMonths (MonthStart, ResourceID);
