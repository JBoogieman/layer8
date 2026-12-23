/*
Purpose:    With @Program or @Person set: one row per person who has run a matching program on the valid client devices in the
            collection, with how many programs and devices, when they last ran one and how often; newest first, at most
            1,000. Both blank: no rows.
Parameters: @UserSIDs, @CollID, @Program (part of a name, may be blank), @Person (part of a user name, may be blank), @Days (text;
            unused after this many days, 90 if blank)
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001', @Program nvarchar(200) = N'App 4', @Person nvarchar(200) = N'', @Days nvarchar(5) = N'90';
Times:      LastUsed compared with GETUTCDATE() as in Programs.sql, shown as a date.
Tier:       extra (Recently Used Applications class, off by default; see Programs.sql)
Notes:      Same names and matching as Programs.sql. The class keeps a row per person and program file on a device, so
            someone who ran it before the last person did is here too.
Speed:      Members first, then only the matching rows for those members into a temp table.
*/
SET NOCOUNT ON;
DROP TABLE IF EXISTS #Settings, #Members, #Apps;

SELECT DATEADD(DAY, -ISNULL(NULLIF(TRY_CAST(@Days AS int), 0), 90), GETUTCDATE()) AS Since,
       LTRIM(RTRIM(ISNULL(@Program, N''))) AS Typed,
       -- A name in double quotes, as a click fills it in, means exactly that name; anything else, any part of it.
       CASE WHEN LTRIM(RTRIM(ISNULL(@Program, N''))) LIKE N'"_%"' THEN REPLACE(REPLACE(REPLACE(REPLACE(SUBSTRING(LTRIM(RTRIM(ISNULL(@Program, N''))), 2, LEN(LTRIM(RTRIM(ISNULL(@Program, N'')))) - 2), N'!', N'!!'), N'%', N'!%'), N'_', N'!_'), N'[', N'![')
            ELSE N'%' + REPLACE(REPLACE(REPLACE(REPLACE(LTRIM(RTRIM(ISNULL(@Program, N''))), N'!', N'!!'), N'%', N'!%'), N'_', N'!_'), N'[', N'![') + N'%' END AS Pattern,
       LTRIM(RTRIM(ISNULL(@Person, N''))) AS PersonTyped,
       CASE WHEN LTRIM(RTRIM(ISNULL(@Person, N''))) LIKE N'"_%"' THEN REPLACE(REPLACE(REPLACE(REPLACE(SUBSTRING(LTRIM(RTRIM(ISNULL(@Person, N''))), 2, LEN(LTRIM(RTRIM(ISNULL(@Person, N'')))) - 2), N'!', N'!!'), N'%', N'!%'), N'_', N'!_'), N'[', N'![')
            ELSE N'%' + REPLACE(REPLACE(REPLACE(REPLACE(LTRIM(RTRIM(ISNULL(@Person, N''))), N'!', N'!!'), N'%', N'!%'), N'_', N'!_'), N'[', N'![') + N'%' END AS PersonPattern
INTO #Settings;

SELECT sys.ResourceID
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

SELECT a.ResourceID, a.Program, a.Person, a.LastUsedTime0, a.LaunchCount0
INTO #Apps
FROM (
    SELECT x.ResourceID,
           COALESCE(NULLIF(LTRIM(RTRIM(x.ProductName0)), N''), NULLIF(LTRIM(RTRIM(x.msiDisplayName0)), N''),
                    NULLIF(LTRIM(RTRIM(x.FileDescription0)), N''), x.ExplorerFileName0, N'(no name)') AS Program,
           COALESCE(NULLIF(LTRIM(RTRIM(x.CompanyName0)), N''), NULLIF(LTRIM(RTRIM(x.msiPublisher0)), N''), N'') AS Publisher,
           ISNULL(x.ExplorerFileName0, N'') AS FileName,
           LTRIM(RTRIM(x.LastUserName0)) AS Person, x.LastUsedTime0, x.LaunchCount0
    FROM dbo.fn_rbac_GS_CCM_RECENTLY_USED_APPS(@UserSIDs) AS x
    WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
) AS a
CROSS JOIN #Settings AS s
WHERE a.Person <> N''
  AND (s.PersonTyped = N'' OR a.Person LIKE s.PersonPattern ESCAPE N'!')
  AND (s.Typed = N''
       OR a.Program LIKE s.Pattern ESCAPE N'!'
       OR (LEFT(s.Typed, 1) <> N'"' AND a.FileName LIKE s.Pattern ESCAPE N'!')
       OR (LEFT(s.Typed, 1) <> N'"' AND a.Publisher LIKE s.Pattern ESCAPE N'!'))
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));

SELECT TOP (1000)
    a.Person,
    COUNT(DISTINCT a.Program) AS Programs,
    COUNT(DISTINCT a.ResourceID) AS Devices,
    CAST(MAX(a.LastUsedTime0) AS date) AS LastUsed,
    CASE WHEN MAX(a.LastUsedTime0) >= MAX(s.Since) THEN N'Used' ELSE N'Not used' END AS Status,
    SUM(CAST(a.LaunchCount0 AS bigint)) AS Launches
FROM #Apps AS a
CROSS JOIN #Settings AS s
GROUP BY a.Person
ORDER BY MAX(a.LastUsedTime0) DESC, a.Person;

DROP TABLE IF EXISTS #Settings, #Members, #Apps;
