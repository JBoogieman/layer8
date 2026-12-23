/*
Purpose:    Windows (Store) apps on the valid client devices in the collection, one row per app: devices, versions and the
            newest version seen, on the most devices first (top 300). Always one Totals row for the tiles.
Parameters: @UserSIDs, @CollID, @Filter (Other = not from Microsoft, Consumer, Microsoft, All), @Program (part of an app or publisher name, may be blank)
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001', @Filter nvarchar(20) = N'Other', @Program nvarchar(200) = N'';
Times:      none shown
Tier:       default (the Windows 8 Applications class is on in a stock site)
Notes:      Kinds: Windows = signed by Microsoft Windows (parts of Windows itself), Microsoft = Microsoft's other apps, Other =
            everyone else. Frameworks (shared libraries) are left out. Publisher: the organisation in the signature, or
            the first part of the package name when the signature only holds an ID, as Store apps' often does.
            Installed on the device can mean for one person only: Devices.sql says for whom.
Speed:      Only the four columns needed, in binary collation, into a temp table; then counted by number. A device has about 160 app rows.
*/
SET NOCOUNT ON;
DROP TABLE IF EXISTS #Members, #Apps, #Kinds, #Has;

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
SELECT x.ResourceID, x.ApplicationName0 COLLATE Latin1_General_BIN2 AS AppName, x.Publisher0 COLLATE Latin1_General_BIN2 AS Publisher,
       x.Version0 COLLATE Latin1_General_BIN2 AS Version
INTO #Apps
FROM dbo.fn_rbac_GS_WINDOWS8_APPLICATION(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
  AND ISNULL(x.IsFramework0, 0) = 0
  AND x.ApplicationName0 IS NOT NULL
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));

WITH
--#include ConsumerApps
SELECT ROW_NUMBER() OVER (ORDER BY n.AppName) AS AppID, n.AppName, MAX(ca.Label) AS ConsumerLabel,
       MAX(CASE WHEN n.Publisher COLLATE DATABASE_DEFAULT LIKE N'CN=Microsoft Windows,%' THEN 0 WHEN n.Publisher COLLATE DATABASE_DEFAULT LIKE N'CN=Microsoft Corporation,%' THEN 1 ELSE 2 END) AS Kind,
       MAX(CASE WHEN CHARINDEX(N'O=', n.Publisher) > 0
                THEN REPLACE(LEFT(o.Org, CASE WHEN LEFT(o.Org, 1) = N'"' THEN CHARINDEX(N'"', o.Org + N'"', 2) ELSE CHARINDEX(N',', o.Org + N',') - 1 END), N'"', N'')
                ELSE LEFT(n.AppName, CHARINDEX(N'.', n.AppName + N'.') - 1) END) AS Publisher
INTO #Kinds
FROM (SELECT a.AppName, a.Publisher FROM #Apps AS a GROUP BY a.AppName, a.Publisher) AS n
CROSS APPLY (SELECT SUBSTRING(n.Publisher, CHARINDEX(N'O=', n.Publisher) + 2, 400) AS Org) AS o
LEFT JOIN ConsumerApps AS ca ON ca.AppName COLLATE Latin1_General_BIN2 = n.AppName
GROUP BY n.AppName;

-- One row per app and device, by number.
SELECT DISTINCT k.AppID, a.ResourceID
INTO #Has
FROM #Apps AS a
INNER JOIN #Kinds AS k ON k.AppName = a.AppName;

WITH pat AS (
    SELECT LTRIM(RTRIM(ISNULL(@Program, N''))) AS Typed,
           -- A name in double quotes, as a click fills it in, means exactly that name; anything else, any part of it.
           CASE WHEN LTRIM(RTRIM(ISNULL(@Program, N''))) LIKE N'"_%"' THEN REPLACE(REPLACE(REPLACE(REPLACE(SUBSTRING(LTRIM(RTRIM(ISNULL(@Program, N''))), 2, LEN(LTRIM(RTRIM(ISNULL(@Program, N'')))) - 2), N'!', N'!!'), N'%', N'!%'), N'_', N'!_'), N'[', N'![')
                ELSE N'%' + REPLACE(REPLACE(REPLACE(REPLACE(LTRIM(RTRIM(ISNULL(@Program, N''))), N'!', N'!!'), N'%', N'!%'), N'_', N'!_'), N'[', N'![') + N'%' END AS Pattern
),
Grouped AS (
    SELECT k.AppName, h.Devices, v.Versions
    FROM #Kinds AS k
    INNER JOIN (SELECT x.AppID, COUNT(*) AS Devices FROM #Has AS x GROUP BY x.AppID) AS h ON h.AppID = k.AppID
    INNER JOIN (SELECT x.AppName, COUNT(*) AS Versions FROM (SELECT DISTINCT a.AppName, a.Version FROM #Apps AS a) AS x GROUP BY x.AppName) AS v ON v.AppName = k.AppName
),
Ranked AS (
    SELECT g.AppName, g.Devices, g.Versions, k.Publisher, k.ConsumerLabel, k.Kind,
           ROW_NUMBER() OVER (ORDER BY g.Devices DESC, g.AppName) AS Sort
    FROM Grouped AS g
    INNER JOIN #Kinds AS k ON k.AppName = g.AppName
    CROSS JOIN pat
    WHERE (pat.Typed <> N'' AND (g.AppName COLLATE DATABASE_DEFAULT LIKE pat.Pattern ESCAPE N'!' OR k.Publisher COLLATE DATABASE_DEFAULT LIKE pat.Pattern ESCAPE N'!' OR k.ConsumerLabel LIKE pat.Pattern ESCAPE N'!'))
       OR (pat.Typed = N'' AND (@Filter = N'All' OR (@Filter = N'Other' AND k.Kind = 2) OR (@Filter = N'Microsoft' AND k.Kind = 1) OR (@Filter = N'Consumer' AND k.ConsumerLabel IS NOT NULL)))
)
SELECT N'Totals' AS Section, NULL AS AppName, NULL AS Publisher, NULL AS Maker, NULL AS Consumer, NULL AS Devices, NULL AS Share, NULL AS Versions, 0 AS Sort,
       (SELECT COUNT(*) FROM #Members) AS AllDevices,
       (SELECT COUNT(DISTINCT h.ResourceID) FROM #Has AS h) AS Reporting,
       (SELECT COUNT(*) FROM #Kinds AS k WHERE k.Kind = 2) AS OtherApps,
       (SELECT COUNT(DISTINCT a.ResourceID) FROM #Has AS a INNER JOIN #Kinds AS k ON k.AppID = a.AppID WHERE k.ConsumerLabel IS NOT NULL) AS DevicesConsumer
UNION ALL
SELECT N'App', r.AppName, r.Publisher, CASE r.Kind WHEN 0 THEN N'Part of Windows' WHEN 1 THEN N'Microsoft' ELSE N'Other' END, r.ConsumerLabel, r.Devices,
       CAST(r.Devices * 1.0 / NULLIF((SELECT COUNT(DISTINCT h.ResourceID) FROM #Has AS h), 0) AS decimal(5, 3)), r.Versions, r.Sort, NULL, NULL, NULL, NULL
FROM Ranked AS r
WHERE r.Sort <= 300
ORDER BY Sort;

DROP TABLE IF EXISTS #Members, #Apps, #Kinds, #Has;
