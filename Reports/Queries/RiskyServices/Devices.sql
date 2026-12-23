/*
Purpose:    One row per device and service with a weak setup in the collection, at most 5,000. @Filter picks one
            problem; @Program narrows to services whose name or path contains it.
Parameters: @UserSIDs, @CollID, @Filter (All, Unquoted, UserFolder, Account), @Program (part of a service name or path, may be blank)
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001', @Filter nvarchar(20) = N'All', @Program nvarchar(200) = N'';
Times:      InventoryAt = SERVICE.TimeStamp, the site server's local time, shown as is.
Tier:       default
Notes:      Same rules as Services.sql. @Program is matched as plain text: % _ and [ in it are escaped.
Speed:      As Services.sql.
*/
SET NOCOUNT ON;
DROP TABLE IF EXISTS #Members, #Svc, #Found;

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

SELECT x.ResourceID, x.Name0 AS Name, x.DisplayName0 AS DisplayName, LTRIM(x.PathName0) AS PathName,
       x.StartMode0 AS StartMode, LTRIM(RTRIM(x.StartName0)) AS StartName, x.TimeStamp
INTO #Svc
FROM dbo.fn_rbac_GS_SERVICE(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
  AND (x.Name0 = N'EventLog'
       -- Most services run in svchost.exe, which can't have either path problem: skip those first. The rest compares in
       -- binary on purpose: a plain LIKE over millions of paths takes several times as long.
       OR (x.PathName0 NOT LIKE N'C:\Windows\System32\svchost.exe%'
           AND ((LEFT(x.PathName0, 1) <> N'"' AND CHARINDEX(N' ', LEFT(x.PathName0 COLLATE Latin1_General_BIN2, CHARINDEX(N'.exe', LOWER(x.PathName0) COLLATE Latin1_General_BIN2))) > 0)
                OR CHARINDEX(N'\users\', LOWER(x.PathName0) COLLATE Latin1_General_BIN2) > 0
                OR CHARINDEX(N'\temp\', LOWER(x.PathName0) COLLATE Latin1_General_BIN2) > 0))
       OR (LEFT(x.StartName0, 3) <> N'NT ' AND x.StartName0 COLLATE Latin1_General_BIN2 LIKE N'%[\@]%'))
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));

SELECT s.ResourceID, s.Name, s.DisplayName, s.PathName, s.StartMode, s.StartName, s.TimeStamp, v.IssueKey
INTO #Found
FROM #Svc AS s
CROSS APPLY (
    SELECT N'Unquoted' AS IssueKey
    -- A space before the first .exe, and no quote at the start. svchost.exe -k has its space after, so it passes.
    WHERE s.PathName LIKE N'[A-Z]:!\%.exe%' ESCAPE N'!'
      AND CHARINDEX(N' ', s.PathName) BETWEEN 1 AND CHARINDEX(N'.exe', s.PathName)
    UNION ALL
    SELECT N'UserFolder'
    WHERE s.PathName LIKE N'%:!\Users!\%' ESCAPE N'!' OR s.PathName LIKE N'%!\Temp!\%' ESCAPE N'!'
    UNION ALL
    SELECT N'Account'
    WHERE (s.StartName LIKE N'%!\%' ESCAPE N'!' OR s.StartName LIKE N'%@%')
      AND s.StartName NOT LIKE N'NT AUTHORITY!\%' ESCAPE N'!'
      AND s.StartName NOT LIKE N'NT SERVICE!\%' ESCAPE N'!'
      AND s.StartName NOT LIKE N'%$'
      AND s.StartName <> N'.\LocalSystem'
) AS v
WHERE ISNULL(s.StartMode, N'') NOT LIKE N'Disab%';
CREATE CLUSTERED INDEX IX_Found ON #Found (IssueKey, Name, ResourceID);

WITH pat AS (
    SELECT LTRIM(RTRIM(ISNULL(@Program, N''))) AS Typed,
           -- A name in double quotes, as a click fills it in, means exactly that name; anything else, any part of it.
           CASE WHEN LTRIM(RTRIM(ISNULL(@Program, N''))) LIKE N'"_%"' THEN REPLACE(REPLACE(REPLACE(REPLACE(SUBSTRING(LTRIM(RTRIM(ISNULL(@Program, N''))), 2, LEN(LTRIM(RTRIM(ISNULL(@Program, N'')))) - 2), N'!', N'!!'), N'%', N'!%'), N'_', N'!_'), N'[', N'![')
                ELSE N'%' + REPLACE(REPLACE(REPLACE(REPLACE(LTRIM(RTRIM(ISNULL(@Program, N''))), N'!', N'!!'), N'%', N'!%'), N'_', N'!_'), N'[', N'![') + N'%' END AS Pattern
)
SELECT TOP (5000)
    m.Device,
    CASE f.IssueKey WHEN N'Unquoted' THEN N'Path has no quotes' WHEN N'UserFolder' THEN N'Runs from a user folder' ELSE N'Runs as an account' END AS Problem,
    ISNULL(NULLIF(f.DisplayName, N''), f.Name) AS Service,
    f.StartName AS Account, f.StartMode, f.PathName, f.TimeStamp AS InventoryAt
FROM #Found AS f
INNER JOIN #Members AS m ON m.ResourceID = f.ResourceID
CROSS JOIN pat
WHERE (@Filter = N'All' OR f.IssueKey = @Filter)
  AND (pat.Typed = N'' OR f.Name LIKE pat.Pattern ESCAPE N'!' OR f.DisplayName LIKE pat.Pattern ESCAPE N'!' OR f.PathName LIKE pat.Pattern ESCAPE N'!')
ORDER BY CASE f.IssueKey WHEN N'UserFolder' THEN 1 WHEN N'Unquoted' THEN 2 ELSE 3 END, f.Name, m.Device;

DROP TABLE IF EXISTS #Members, #Svc, #Found;
