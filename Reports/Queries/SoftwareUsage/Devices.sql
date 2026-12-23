/*
Purpose:    With @Program or @Person set: one row per valid client device in the collection and matching program it has run,
            when it was last run there and by whom, unused ones first (at most 5,000 rows). Both blank: no rows (the
            report asks for a name).
Parameters: @UserSIDs, @CollID, @Program (part of a name, may be blank), @Days (text; unused after this many days,
            90 if blank), @Show (All, Used or NotUsed), @Person (part of a user name, may be blank)
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001', @Program nvarchar(200) = N'App 4', @Days nvarchar(5) = N'90', @Show nvarchar(10) = N'All', @Person nvarchar(200) = N'';
Times:      LastUsed compared with GETUTCDATE() as in Programs.sql, shown as a date.
Tier:       extra (Recently Used Applications class, off by default; see Programs.sql)
Notes:      Same names and matching as Programs.sql.
Speed:      Members first, then only the matching rows for those members into a temp table.
*/
SET NOCOUNT ON;
DROP TABLE IF EXISTS #Settings, #Members, #Apps;

SELECT ISNULL(NULLIF(TRY_CAST(@Days AS int), 0), 90) AS Days,
       DATEADD(DAY, -ISNULL(NULLIF(TRY_CAST(@Days AS int), 0), 90), GETUTCDATE()) AS Since,
       LTRIM(RTRIM(ISNULL(@Program, N''))) AS Typed,
       -- A name in double quotes, as a click fills it in, means exactly that name; anything else, any part of it.
       CASE WHEN LTRIM(RTRIM(ISNULL(@Program, N''))) LIKE N'"_%"' THEN REPLACE(REPLACE(REPLACE(REPLACE(SUBSTRING(LTRIM(RTRIM(ISNULL(@Program, N''))), 2, LEN(LTRIM(RTRIM(ISNULL(@Program, N'')))) - 2), N'!', N'!!'), N'%', N'!%'), N'_', N'!_'), N'[', N'![')
            ELSE N'%' + REPLACE(REPLACE(REPLACE(REPLACE(LTRIM(RTRIM(ISNULL(@Program, N''))), N'!', N'!!'), N'%', N'!%'), N'_', N'!_'), N'[', N'![') + N'%' END AS Pattern,
       LTRIM(RTRIM(ISNULL(@Person, N''))) AS PersonTyped,
       CASE WHEN LTRIM(RTRIM(ISNULL(@Person, N''))) LIKE N'"_%"' THEN REPLACE(REPLACE(REPLACE(REPLACE(SUBSTRING(LTRIM(RTRIM(ISNULL(@Person, N''))), 2, LEN(LTRIM(RTRIM(ISNULL(@Person, N'')))) - 2), N'!', N'!!'), N'%', N'!%'), N'_', N'!_'), N'[', N'![')
            ELSE N'%' + REPLACE(REPLACE(REPLACE(REPLACE(LTRIM(RTRIM(ISNULL(@Person, N''))), N'!', N'!!'), N'%', N'!%'), N'_', N'!_'), N'[', N'![') + N'%' END AS PersonPattern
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
  AND (SELECT s.Typed + s.PersonTyped FROM #Settings AS s) <> N''
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Members ON #Members (ResourceID);

SELECT a.ResourceID, a.Program, a.Publisher, a.LastUsedTime0, a.LastUserName0, a.LaunchCount0
INTO #Apps
FROM (
    SELECT x.ResourceID,
           COALESCE(NULLIF(LTRIM(RTRIM(x.ProductName0)), N''), NULLIF(LTRIM(RTRIM(x.msiDisplayName0)), N''),
                    NULLIF(LTRIM(RTRIM(x.FileDescription0)), N''), x.ExplorerFileName0, N'(no name)') AS Program,
           COALESCE(NULLIF(LTRIM(RTRIM(x.CompanyName0)), N''), NULLIF(LTRIM(RTRIM(x.msiPublisher0)), N''), N'') AS Publisher,
           ISNULL(x.ExplorerFileName0, N'') AS FileName,
           x.LastUsedTime0, x.LastUserName0, x.LaunchCount0
    FROM dbo.fn_rbac_GS_CCM_RECENTLY_USED_APPS(@UserSIDs) AS x
    WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
) AS a
CROSS JOIN #Settings AS s
WHERE (s.PersonTyped = N'' OR a.LastUserName0 LIKE s.PersonPattern ESCAPE N'!')
  AND (s.Typed = N''
       OR a.Program LIKE s.Pattern ESCAPE N'!'
       OR (LEFT(s.Typed, 1) <> N'"' AND a.FileName LIKE s.Pattern ESCAPE N'!')
       OR (LEFT(s.Typed, 1) <> N'"' AND a.Publisher LIKE s.Pattern ESCAPE N'!'))
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));

WITH Latest AS (
    SELECT a.ResourceID, a.Program, a.LastUsedTime0, a.LastUserName0, a.LaunchCount0,
           ROW_NUMBER() OVER (PARTITION BY a.ResourceID, a.Program ORDER BY a.LastUsedTime0 DESC) AS rn
    FROM #Apps AS a
)
SELECT TOP (5000)
    m.Device,
    l.Program,
    CAST(l.LastUsedTime0 AS date) AS LastUsed,
    NULLIF(LTRIM(RTRIM(l.LastUserName0)), N'') AS LastUser,
    l.LaunchCount0 AS Launches,
    CASE WHEN l.LastUsedTime0 >= s.Since THEN N'Used' ELSE N'Not used' END AS Status,
    CASE WHEN l.LastUsedTime0 >= s.Since THEN 0 ELSE 1 END AS IsNotUsed
FROM Latest AS l
INNER JOIN #Members AS m ON m.ResourceID = l.ResourceID
CROSS JOIN #Settings AS s
WHERE l.rn = 1
  AND (ISNULL(@Show, N'All') = N'All' OR (@Show = N'Used' AND l.LastUsedTime0 >= s.Since) OR (@Show = N'NotUsed' AND ISNULL(l.LastUsedTime0, 0) < s.Since))
ORDER BY CASE WHEN l.LastUsedTime0 >= s.Since THEN 1 ELSE 0 END, l.LastUsedTime0, m.Device;

DROP TABLE IF EXISTS #Settings, #Members, #Apps;
