/*
Purpose:    One row per valid client device in the collection: its browsers with versions, the default and the most used
            one. @Filter Behind lists only devices with a browser behind the newest seen; furthest behind first, at
            most 5,000. @Program narrows to one browser.
Parameters: @UserSIDs, @CollID, @Filter (Behind, FarBehind, Installed, Default, MostUsed, All), @Program (part of a browser name, may be blank)
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001', @Filter nvarchar(20) = N'Behind', @Program nvarchar(200) = N'';
Times:      none shown
Tier:       default
Notes:      Same rules as Browsers.sql.
Speed:      As Browsers.sql.
*/
SET NOCOUNT ON;
DROP TABLE IF EXISTS #Members, #Raw, #Inst, #Default, #Used, #Usage;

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

SELECT x.ResourceID, x.TopConsoleUser0
INTO #Usage
FROM dbo.fn_rbac_GS_SYSTEM_CONSOLE_USAGE(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Usage ON #Usage (ResourceID);

WITH pat AS (
    SELECT LTRIM(RTRIM(ISNULL(@Program, N''))) AS Typed,
           -- A name in double quotes, as a click fills it in, means exactly that name; anything else, any part of it.
           CASE WHEN LTRIM(RTRIM(ISNULL(@Program, N''))) LIKE N'"_%"' THEN REPLACE(REPLACE(REPLACE(REPLACE(SUBSTRING(LTRIM(RTRIM(ISNULL(@Program, N''))), 2, LEN(LTRIM(RTRIM(ISNULL(@Program, N'')))) - 2), N'!', N'!!'), N'%', N'!%'), N'_', N'!_'), N'[', N'![')
                ELSE N'%' + REPLACE(REPLACE(REPLACE(REPLACE(LTRIM(RTRIM(ISNULL(@Program, N''))), N'!', N'!!'), N'%', N'!%'), N'_', N'!_'), N'[', N'![') + N'%' END AS Pattern
),
Newest AS (
    SELECT i.Browser, MAX(i.Major) AS NewestMajor FROM #Inst AS i GROUP BY i.Browser
),
Per_device AS (
    SELECT i.ResourceID,
           STRING_AGG(CONCAT(i.Browser, N' ', i.Version, CASE WHEN i.Major < n.NewestMajor THEN N' (behind)' ELSE N'' END), N', ') WITHIN GROUP (ORDER BY i.Browser) AS Installed,
           MAX(ISNULL(n.NewestMajor - i.Major, 0)) AS MajorsBehind
    FROM #Inst AS i
    INNER JOIN Newest AS n ON n.Browser = i.Browser
    CROSS JOIN pat
    WHERE pat.Typed = N'' OR i.Browser LIKE pat.Pattern ESCAPE N'!'
    GROUP BY i.ResourceID
)
SELECT TOP (5000)
    m.Device, p.Installed, ISNULL(p.MajorsBehind, 0) AS MajorsBehind, d.Browser AS DefaultBrowser, us.Browser AS MostUsed,
    NULLIF(LTRIM(RTRIM(u.TopConsoleUser0)), N'') AS TopUser
FROM #Members AS m
LEFT JOIN Per_device AS p ON p.ResourceID = m.ResourceID
LEFT JOIN #Default AS d ON d.ResourceID = m.ResourceID
LEFT JOIN #Used AS us ON us.ResourceID = m.ResourceID
LEFT JOIN #Usage AS u ON u.ResourceID = m.ResourceID
CROSS JOIN pat
WHERE (@Filter = N'All' AND (pat.Typed = N'' OR p.ResourceID IS NOT NULL))
   OR (@Filter = N'Installed' AND p.ResourceID IS NOT NULL)
   OR (@Filter = N'Behind' AND p.MajorsBehind > 0)
   OR (@Filter = N'FarBehind' AND p.MajorsBehind >= 3)
   OR (@Filter = N'Default' AND d.Browser IS NOT NULL AND (pat.Typed = N'' OR d.Browser LIKE pat.Pattern ESCAPE N'!'))
   OR (@Filter = N'MostUsed' AND us.Browser IS NOT NULL AND (pat.Typed = N'' OR us.Browser LIKE pat.Pattern ESCAPE N'!'))
ORDER BY ISNULL(p.MajorsBehind, 0) DESC, m.Device;

DROP TABLE IF EXISTS #Members, #Raw, #Inst, #Default, #Used, #Usage;
