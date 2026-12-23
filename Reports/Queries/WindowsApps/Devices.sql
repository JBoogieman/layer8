/*
Purpose:    With @Program set: one row per device in the collection and matching Windows app, its version and how many people
            on the device have it, at most 5,000. Blank: no rows (the report asks for a name).
Parameters: @UserSIDs, @CollID, @Program (part of an app name, may be blank)
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001', @Program nvarchar(200) = N'Clipchamp';
Times:      InventoryAt = WINDOWS8_APPLICATION.TimeStamp, the site server's local time, shown as is.
Tier:       default
Notes:      InstallState0 per person: Installed, Staged (on the disk, for nobody) or Paused (lab, Dec 22, 2026). The system
            account's own entry isn't a person, so S-1-5-18 and NT AUTHORITY don't count.
Speed:      Members first, then their apps, then the names that match, then user rows for the 5,000 devices shown only.
*/
SET NOCOUNT ON;
DROP TABLE IF EXISTS #Settings, #Members, #All, #Names, #Apps, #Users;

SELECT LTRIM(RTRIM(ISNULL(@Program, N''))) AS Typed,
       -- A name in double quotes, as a click fills it in, means exactly that name; anything else, any part of it.
       CASE WHEN LTRIM(RTRIM(ISNULL(@Program, N''))) LIKE N'"_%"' THEN REPLACE(REPLACE(REPLACE(REPLACE(SUBSTRING(LTRIM(RTRIM(ISNULL(@Program, N''))), 2, LEN(LTRIM(RTRIM(ISNULL(@Program, N'')))) - 2), N'!', N'!!'), N'%', N'!%'), N'_', N'!_'), N'[', N'![')
            ELSE N'%' + REPLACE(REPLACE(REPLACE(REPLACE(LTRIM(RTRIM(ISNULL(@Program, N''))), N'!', N'!!'), N'%', N'!%'), N'_', N'!_'), N'[', N'![') + N'%' END AS Pattern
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
  AND (SELECT s.Typed FROM #Settings AS s) <> N''
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Members ON #Members (ResourceID);

-- Which app names match, worked out once per name, not once per device. Binary collation keeps the grouping fast.
SELECT x.ResourceID, x.ApplicationName0 COLLATE Latin1_General_BIN2 AS AppName, x.FullName0 COLLATE Latin1_General_BIN2 AS FullName,
       x.Version0 AS Version, x.TimeStamp
INTO #All
FROM dbo.fn_rbac_GS_WINDOWS8_APPLICATION(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
  AND ISNULL(x.IsFramework0, 0) = 0
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));

SELECT n.AppName
INTO #Names
FROM (SELECT DISTINCT a.AppName FROM #All AS a) AS n
WHERE n.AppName COLLATE DATABASE_DEFAULT LIKE (SELECT s.Pattern FROM #Settings AS s) ESCAPE N'!';

SELECT TOP (5000) a.ResourceID, m.Device, a.AppName, a.FullName, a.Version, a.TimeStamp
INTO #Apps
FROM #All AS a
INNER JOIN #Names AS n ON n.AppName = a.AppName
INNER JOIN #Members AS m ON m.ResourceID = a.ResourceID
ORDER BY m.Device, a.AppName;
CREATE CLUSTERED INDEX IX_Apps ON #Apps (ResourceID);

SELECT x.ResourceID, x.FullName0 COLLATE Latin1_General_BIN2 AS FullName, x.UserAccountName0 AS UserName
INTO #Users
FROM dbo.fn_rbac_GS_WINDOWS8_APPLICATION_USER_INFO(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT a.ResourceID FROM #Apps AS a)
  AND x.InstallState0 = N'Installed'
  AND ISNULL(x.UserAccountName0, N'') NOT LIKE N'NT AUTHORITY!\%' ESCAPE N'!'
  AND ISNULL(x.UserAccountName0, N'') <> N'S-1-5-18'
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));

SELECT a.Device, a.AppName, a.Version, COUNT(DISTINCT u.UserName) AS People, MAX(u.UserName) AS OnePerson, a.TimeStamp AS InventoryAt
FROM #Apps AS a
LEFT JOIN #Users AS u ON u.ResourceID = a.ResourceID AND u.FullName = a.FullName
GROUP BY a.Device, a.AppName, a.Version, a.TimeStamp
ORDER BY a.Device, a.AppName;

DROP TABLE IF EXISTS #Settings, #Members, #All, #Names, #Apps, #Users;
