/*
Purpose:    One row per browser on the valid client devices in the collection: devices that have it, newest version seen,
            devices behind it, on how many it is the default and on how many the most used. Always one Totals row.
Parameters: @UserSIDs, @CollID
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001';
Times:      none shown
Tier:       default (Default Browser and Browser Usage are on in a stock site)
Notes:      Installed browsers come from Add/Remove Programs, so one a person installed only for themselves isn't seen. Behind = a
            lower major version than the newest seen for that browser in this collection: no internet lookup, so if every
            device is behind, they all look current. Firefox ESR is its own line, since its versions run behind by design.
            Default = the program Windows opens links with; Most used = ConfigMgr's own usage share (BROWSER_USAGE).
Speed:      Members first, then only browser rows into a temp table; one pass per class.
*/
SET NOCOUNT ON;
DROP TABLE IF EXISTS #Members, #Raw, #Inst, #Default, #Used;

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

SELECT a.ResourceID, b.Browser, a.Version0 AS Version,
       TRY_CAST(LEFT(a.Version0, CHARINDEX(N'.', a.Version0 + N'.') - 1) AS int) AS Major
INTO #Raw
FROM dbo.fn_rbac_Add_Remove_Programs(@UserSIDs) AS a
CROSS APPLY (
    SELECT CASE WHEN a.DisplayName0 = N'Microsoft Edge' THEN N'Microsoft Edge'
                WHEN a.DisplayName0 = N'Google Chrome' THEN N'Google Chrome'
                WHEN a.DisplayName0 LIKE N'Mozilla Firefox%ESR%' THEN N'Mozilla Firefox ESR'
                WHEN a.DisplayName0 LIKE N'Mozilla Firefox%' THEN N'Mozilla Firefox'
                WHEN a.DisplayName0 = N'Brave' THEN N'Brave'
                WHEN a.DisplayName0 LIKE N'Opera Stable%' OR a.DisplayName0 LIKE N'Opera GX%' THEN N'Opera'
                WHEN a.DisplayName0 = N'Vivaldi' THEN N'Vivaldi' END AS Browser
) AS b
WHERE a.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
  AND b.Browser IS NOT NULL
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));

-- One row per device and browser: its newest copy.
SELECT x.ResourceID, x.Browser, x.Version, x.Major
INTO #Inst
FROM (SELECT r.ResourceID, r.Browser, r.Version, r.Major, ROW_NUMBER() OVER (PARTITION BY r.ResourceID, r.Browser ORDER BY r.Major DESC, r.Version DESC) AS rn FROM #Raw AS r) AS x
WHERE x.rn = 1;
CREATE CLUSTERED INDEX IX_Inst ON #Inst (ResourceID);

SELECT x.ResourceID,
       MAX(CASE WHEN x.BrowserProgId0 LIKE N'MSEdge%' THEN N'Microsoft Edge' WHEN x.BrowserProgId0 LIKE N'AppX%' THEN N'Microsoft Edge (old)'
                WHEN x.BrowserProgId0 LIKE N'Chrome%' THEN N'Google Chrome' WHEN x.BrowserProgId0 LIKE N'Firefox%' THEN N'Mozilla Firefox'
                WHEN x.BrowserProgId0 LIKE N'IE.%' THEN N'Internet Explorer' WHEN x.BrowserProgId0 LIKE N'Brave%' THEN N'Brave'
                WHEN x.BrowserProgId0 LIKE N'Opera%' THEN N'Opera' WHEN x.BrowserProgId0 LIKE N'Vivaldi%' THEN N'Vivaldi'
                ELSE N'Other' END) AS Browser
INTO #Default
FROM dbo.fn_rbac_GS_DEFAULT_BROWSER(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
  AND NULLIF(LTRIM(RTRIM(x.BrowserProgId0)), N'') IS NOT NULL
GROUP BY x.ResourceID
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Default ON #Default (ResourceID);

SELECT u.ResourceID, u.Browser
INTO #Used
FROM (
    SELECT x.ResourceID,
           CASE x.BrowserName0 WHEN N'msedge' THEN N'Microsoft Edge' WHEN N'MicrosoftEdgeCP' THEN N'Microsoft Edge (old)' WHEN N'chrome' THEN N'Google Chrome'
                WHEN N'firefox' THEN N'Mozilla Firefox' WHEN N'iexplore' THEN N'Internet Explorer' WHEN N'opera' THEN N'Opera' ELSE x.BrowserName0 END AS Browser,
           ROW_NUMBER() OVER (PARTITION BY x.ResourceID ORDER BY x.UsagePercentage0 DESC, x.BrowserName0) AS rn
    FROM dbo.fn_rbac_GS_BROWSER_USAGE(@UserSIDs) AS x
    WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
      AND x.UsagePercentage0 > 0
) AS u
WHERE u.rn = 1
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Used ON #Used (ResourceID);

WITH Newest AS (
    SELECT i.Browser, MAX(i.Major) AS NewestMajor FROM #Inst AS i GROUP BY i.Browser
),
Names AS (
    SELECT i.Browser FROM #Inst AS i UNION SELECT d.Browser FROM #Default AS d UNION SELECT u.Browser FROM #Used AS u
),
Inst_counts AS (
    SELECT i.Browser, COUNT(*) AS Devices, SUM(CASE WHEN i.Major < n.NewestMajor THEN 1 ELSE 0 END) AS Behind,
           SUM(CASE WHEN i.Major < n.NewestMajor - 2 THEN 1 ELSE 0 END) AS FarBehind,
           COUNT(DISTINCT i.Version) AS Versions
    FROM #Inst AS i
    INNER JOIN Newest AS n ON n.Browser = i.Browser
    GROUP BY i.Browser
),
Newest_version AS (
    SELECT x.Browser, x.Version FROM (
        SELECT i.Browser, i.Version, ROW_NUMBER() OVER (PARTITION BY i.Browser ORDER BY i.Major DESC, TRY_CAST(PARSENAME(i.Version, 2) AS int) DESC, TRY_CAST(PARSENAME(i.Version, 1) AS int) DESC, i.Version DESC) AS rn
        FROM #Inst AS i) AS x
    WHERE x.rn = 1
)
SELECT N'Totals' AS Section, NULL AS Browser, NULL AS Devices, NULL AS NewestVersion, NULL AS Versions, NULL AS Behind, NULL AS FarBehind, NULL AS DefaultOn, NULL AS MostUsedOn,
       (SELECT COUNT(*) FROM #Members) AS AllDevices,
       (SELECT COUNT(*) FROM #Default) AS DefaultReporting,
       (SELECT COUNT(DISTINCT i.ResourceID) FROM #Inst AS i) AS WithBrowser,
       (SELECT COUNT(DISTINCT i.ResourceID) FROM #Inst AS i INNER JOIN Newest AS n ON n.Browser = i.Browser WHERE i.Major < n.NewestMajor) AS DevicesBehind,
       (SELECT COUNT(DISTINCT i.ResourceID) FROM #Inst AS i INNER JOIN Newest AS n ON n.Browser = i.Browser WHERE i.Major < n.NewestMajor - 2) AS DevicesFarBehind
UNION ALL
SELECT N'Browser', nm.Browser, ISNULL(c.Devices, 0), v.Version, ISNULL(c.Versions, 0), ISNULL(c.Behind, 0), ISNULL(c.FarBehind, 0),
       (SELECT COUNT(*) FROM #Default AS d WHERE d.Browser = nm.Browser), (SELECT COUNT(*) FROM #Used AS u WHERE u.Browser = nm.Browser),
       NULL, NULL, NULL, NULL, NULL
FROM Names AS nm
LEFT JOIN Inst_counts AS c ON c.Browser = nm.Browser
LEFT JOIN Newest_version AS v ON v.Browser = nm.Browser
ORDER BY Section DESC, Devices DESC, Browser;

DROP TABLE IF EXISTS #Members, #Raw, #Inst, #Default, #Used;
