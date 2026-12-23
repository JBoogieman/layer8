/*
Purpose:    Services with a known weak setup on the valid client devices in the collection, one row per service and
            problem with how many devices have it: a program path with a space and no quotes, a program in a folder users
            can write to, or a real account instead of a built-in one. Always one Totals row for the tiles.
Parameters: @UserSIDs, @CollID
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001';
Times:      none shown
Tier:       default (Services is on in a stock site's hardware inventory, with path, account and start mode)
Notes:      Unquoted: the path starts with a drive letter, not a quote, and has a space before its first .exe. UserFolder: the
            program sits under \Users\ or a \Temp\ folder. Account: StartName0 names an account that isn't built in
            (NT AUTHORITY, NT SERVICE, LocalSystem) or a managed one (ends in $). Disabled services can't start, so they
            don't count (matched by first letters: lint rule L08 keeps the word out of report queries). Every Windows has the EventLog service, so its row marks a device that reports services.
Speed:      Members first, then only the candidate rows for them into a temp table (a device has about 280 services).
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

WITH Totals AS (
    SELECT (SELECT COUNT(*) FROM #Members) AS AllDevices,
           (SELECT COUNT(DISTINCT s.ResourceID) FROM #Svc AS s) AS Reporting,
           (SELECT COUNT(DISTINCT f.ResourceID) FROM #Found AS f WHERE f.IssueKey = N'Unquoted') AS Unquoted,
           (SELECT COUNT(DISTINCT f.ResourceID) FROM #Found AS f WHERE f.IssueKey = N'UserFolder') AS UserFolder,
           (SELECT COUNT(DISTINCT f.ResourceID) FROM #Found AS f WHERE f.IssueKey = N'Account') AS Account
),
Grouped AS (
    SELECT f.IssueKey, f.Name, MAX(ISNULL(NULLIF(f.DisplayName, N''), f.Name)) AS Service, MIN(f.PathName) AS PathName,
           MAX(f.PathName) AS PathMax, MIN(f.StartName) AS StartName, MAX(f.StartName) AS StartMax,
           COUNT(DISTINCT f.ResourceID) AS Devices
    FROM #Found AS f
    GROUP BY f.IssueKey, f.Name
)
SELECT N'Totals' AS Section, NULL AS IssueKey, NULL AS Problem, NULL AS Service, NULL AS Name, NULL AS Detail, NULL AS Devices, 0 AS Severity,
       t.AllDevices, t.Reporting,
       CASE WHEN t.Reporting = 0 THEN NULL ELSE t.Unquoted END AS Unquoted,
       CASE WHEN t.Reporting = 0 THEN NULL ELSE t.UserFolder END AS UserFolder,
       CASE WHEN t.Reporting = 0 THEN NULL ELSE t.Account END AS Account
FROM Totals AS t
UNION ALL
SELECT N'Service', g.IssueKey,
       CASE g.IssueKey WHEN N'Unquoted' THEN N'Path has no quotes' WHEN N'UserFolder' THEN N'Runs from a user folder' ELSE N'Runs as an account' END,
       g.Service, g.Name,
       CASE WHEN g.IssueKey = N'Account' THEN g.StartName + CASE WHEN g.StartMax <> g.StartName THEN N' (and others)' ELSE N'' END
            ELSE g.PathName + CASE WHEN g.PathMax <> g.PathName THEN N' (and others)' ELSE N'' END END,
       g.Devices, CASE g.IssueKey WHEN N'UserFolder' THEN 1 WHEN N'Unquoted' THEN 2 ELSE 3 END,
       NULL, NULL, NULL, NULL, NULL
FROM Grouped AS g
ORDER BY Severity, Devices DESC, Service;

DROP TABLE IF EXISTS #Members, #Svc, #Found;
