/*
Purpose:    Where the software estate is spreading, in three lists from Add/Remove Programs on the valid client devices
            in the collection: programs with the most versions side by side (top 100), programs on @Few devices or fewer
            (top 500) and programs first installed in the last 30 days (top 200). Always one Totals row for the tiles.
Parameters: @UserSIDs, @CollID, @Few (text; "only a few devices" means this many or fewer, 2 if blank)
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001', @Few nvarchar(5) = N'2';
Times:      FirstInstalled = the earliest InstallDate0 on any device: text the installer wrote (yyyymmdd), shown as a date.
Tier:       default
Notes:      A name often carries its own version (7-Zip 24.08 (x64)), so the first version number (digits, dot, digits) is taken
            out and the rest is the program: 7-Zip (x64), versions 24.08 and 26.06. New: the earliest install date is within
            30 days and every device gave a date, so a program with unknown dates is never called new.
            Add_Remove_Programs only (V3): it already holds 32 and 64-bit entries.
Speed:      Members first, grouped to one row per title, version and publisher, then only those few thousand rows are worked on.
*/
SET NOCOUNT ON;
DROP TABLE IF EXISTS #Members, #Arp, #Dates, #Titles, #Ids, #Named, #Programs;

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

-- Binary collation on purpose: grouping millions of names takes several times as long without it.
SELECT x.ResourceID, x.DisplayName0 COLLATE Latin1_General_BIN2 AS Title, ISNULL(x.Version0, N'') COLLATE Latin1_General_BIN2 AS Version,
       x.Publisher0 COLLATE Latin1_General_BIN2 AS Publisher, x.InstallDate0 COLLATE Latin1_General_BIN2 AS InstallDate
INTO #Arp
FROM dbo.fn_rbac_Add_Remove_Programs(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
  AND x.DisplayName0 > N''
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));

-- Install dates are text; only yyyymmdd that is a real date counts.
SELECT d.InstallDate, CASE WHEN d.InstallDate LIKE N'[12][0-9][0-9][0-9][01][0-9][0-3][0-9]' THEN TRY_CONVERT(date, d.InstallDate, 112) END AS InstalledOn
INTO #Dates
FROM (SELECT DISTINCT a.InstallDate FROM #Arp AS a) AS d;

-- Each title once, with its version number taken out of the name.
SELECT x.Title, x.Prefix, (CASE WHEN x.Program LIKE N'% -' THEN RTRIM(LEFT(x.Program, LEN(x.Program) - 1)) ELSE x.Program END) COLLATE DATABASE_DEFAULT AS Program
INTO #Titles
FROM (
SELECT t.Title, CASE WHEN p.At = 0 THEN t.Title ELSE RTRIM(LEFT(t.Title, p.At - 1)) END AS Prefix,
       LTRIM(RTRIM(CASE WHEN p.At = 0 THEN t.Title
            ELSE REPLACE(RTRIM(LEFT(t.Title, p.At - 1)) + N' ' + LTRIM(SUBSTRING(t.Title, p.At + CHARINDEX(N' ', SUBSTRING(t.Title, p.At + 1, 400) + N' '), 400)), N'  ', N' ') END)) AS Program
FROM (SELECT DISTINCT a.Title FROM #Arp AS a) AS t
CROSS APPLY (
    SELECT ISNULL(MIN(NULLIF(v.At, 0)), 0) AS At
    FROM (VALUES (PATINDEX(N'% [0-9].[0-9]%', t.Title)), (PATINDEX(N'% [0-9][0-9].[0-9]%', t.Title)),
                 (PATINDEX(N'% [0-9][0-9][0-9].[0-9]%', t.Title)), (PATINDEX(N'% [0-9][0-9][0-9][0-9].[0-9]%', t.Title)),
                 (PATINDEX(N'% v[0-9].[0-9]%', t.Title)), (PATINDEX(N'% v[0-9][0-9].[0-9]%', t.Title))) AS v (At)
) AS p
) AS x;
CREATE CLUSTERED INDEX IX_Titles ON #Titles (Title);

-- SearchText: the name up to its version, which finds every version in Installed software.
SELECT ROW_NUMBER() OVER (ORDER BY t.Program) AS ProgramID, t.Program, MIN(t.Prefix) AS SearchText
INTO #Ids
FROM #Titles AS t
GROUP BY t.Program;

-- One row per device, program, version and publisher, with a number for the program: numbers count much faster than names.
SELECT i.ProgramID, a.ResourceID, a.Version, MAX(a.Publisher) AS Publisher, MIN(d.InstalledOn) AS InstalledOn,
       COUNT(*) AS Entries, SUM(CASE WHEN d.InstalledOn IS NULL THEN 1 ELSE 0 END) AS NoDate
INTO #Named
FROM #Arp AS a
INNER JOIN #Titles AS t ON t.Title = a.Title
INNER JOIN #Ids AS i ON i.Program = t.Program
LEFT JOIN #Dates AS d ON d.InstallDate = a.InstallDate
GROUP BY i.ProgramID, a.ResourceID, a.Version;

SELECT i.Program, i.SearchText, g.Publisher, d.Devices, v.Versions, g.FirstInstalled, g.NoDate
INTO #Programs
FROM #Ids AS i
INNER JOIN (SELECT n.ProgramID, MAX(n.Publisher) AS Publisher, MIN(n.InstalledOn) AS FirstInstalled, SUM(n.NoDate) AS NoDate
            FROM #Named AS n GROUP BY n.ProgramID) AS g ON g.ProgramID = i.ProgramID
INNER JOIN (SELECT x.ProgramID, COUNT(*) AS Devices FROM (SELECT DISTINCT n.ProgramID, n.ResourceID FROM #Named AS n) AS x GROUP BY x.ProgramID) AS d ON d.ProgramID = i.ProgramID
INNER JOIN (SELECT x.ProgramID, SUM(CASE WHEN x.Version = N'' THEN 0 ELSE 1 END) AS Versions FROM (SELECT DISTINCT n.ProgramID, n.Version FROM #Named AS n) AS x GROUP BY x.ProgramID) AS v ON v.ProgramID = i.ProgramID;

WITH Settings AS (
    SELECT ISNULL(NULLIF(TRY_CAST(@Few AS int), 0), 2) AS Few, DATEADD(DAY, -30, CAST(GETDATE() AS date)) AS NewSince
),
Flags AS (
    SELECT p.Program, p.SearchText, p.Publisher, p.Devices, p.Versions, p.FirstInstalled,
           CASE WHEN p.Versions >= 3 THEN 1 ELSE 0 END AS IsMany,
           CASE WHEN p.Devices <= s.Few THEN 1 ELSE 0 END AS IsFew,
           CASE WHEN p.NoDate = 0 AND p.FirstInstalled >= s.NewSince THEN 1 ELSE 0 END AS IsNew
    FROM #Programs AS p
    CROSS JOIN Settings AS s
),
Lists AS (
    SELECT N'Versions' AS Section, f.Program, f.SearchText, f.Publisher, f.Devices, f.Versions, f.FirstInstalled, ROW_NUMBER() OVER (ORDER BY f.Versions DESC, f.Devices DESC, f.Program) AS Sort, 100 AS Keep
    FROM Flags AS f WHERE f.IsMany = 1
    UNION ALL
    SELECT N'Few', f.Program, f.SearchText, f.Publisher, f.Devices, f.Versions, f.FirstInstalled, ROW_NUMBER() OVER (ORDER BY f.Devices, f.Publisher, f.Program), 500
    FROM Flags AS f WHERE f.IsFew = 1
    UNION ALL
    SELECT N'New', f.Program, f.SearchText, f.Publisher, f.Devices, f.Versions, f.FirstInstalled, ROW_NUMBER() OVER (ORDER BY f.Devices DESC, f.FirstInstalled DESC, f.Program), 200
    FROM Flags AS f WHERE f.IsNew = 1
)
SELECT N'Totals' AS Section, NULL AS Program, NULL AS SearchText, NULL AS Publisher, NULL AS Devices, NULL AS Versions, CAST(NULL AS date) AS FirstInstalled, 0 AS Sort,
       (SELECT COUNT(*) FROM #Members) AS AllDevices, COUNT(*) AS Programs, SUM(f.IsMany) AS ManyVersions, SUM(f.IsFew) AS OnFew, SUM(f.IsNew) AS NewPrograms,
       CAST((SELECT SUM(n.Entries) FROM #Named AS n) * 1.0 / NULLIF((SELECT COUNT(DISTINCT n.ResourceID) FROM #Named AS n), 0) AS decimal(7, 1)) AS PerDevice
FROM Flags AS f
UNION ALL
SELECT l.Section, l.Program, l.SearchText, l.Publisher, l.Devices, l.Versions, l.FirstInstalled, l.Sort, NULL, NULL, NULL, NULL, NULL, NULL
FROM Lists AS l
WHERE l.Sort <= l.Keep
ORDER BY Section, Sort;

DROP TABLE IF EXISTS #Members, #Arp, #Dates, #Titles, #Ids, #Named, #Programs;
