/*
Purpose:    With @Program set: one row per device in the collection and matching Windows app, its version and how many people
            on the device have it, at most 1,000. Blank: no rows (the report asks for a name).
Parameters: @UserSIDs, @CollID, @Program (part of an app name, may be blank)
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001', @Program nvarchar(200) = N'Clipchamp';
Times:      InventoryAt = WINDOWS8_APPLICATION.TimeStamp, the site server's local time, shown as is.
Tier:       default
Notes:      InstallState0 per person: Installed, Staged (on the disk, for nobody) or Paused (lab, Dec 22, 2026). The system
            account's own entry isn't a person, so S-1-5-18 and NT AUTHORITY don't count.
Speed:      Members first, then only the matching apps, then their user rows for the 1,000 devices shown.
*/
SET NOCOUNT ON;
DROP TABLE IF EXISTS #Settings, #Members, #Apps, #Users;

SELECT LTRIM(RTRIM(ISNULL(@Program, N''))) AS Typed,
       N'%' + REPLACE(REPLACE(REPLACE(REPLACE(LTRIM(RTRIM(ISNULL(@Program, N''))), N'!', N'!!'), N'%', N'!%'), N'_', N'!_'), N'[', N'![') + N'%' AS Pattern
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

SELECT TOP (1000) m.ResourceID, m.Device, x.ApplicationName0 AS AppName, x.FullName0 AS FullName, x.Version0 AS Version, x.TimeStamp
INTO #Apps
FROM #Members AS m
INNER JOIN dbo.fn_rbac_GS_WINDOWS8_APPLICATION(@UserSIDs) AS x ON x.ResourceID = m.ResourceID
WHERE ISNULL(x.IsFramework0, 0) = 0
  AND x.ApplicationName0 LIKE (SELECT s.Pattern FROM #Settings AS s) ESCAPE N'!'
ORDER BY m.Device, x.ApplicationName0
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Apps ON #Apps (ResourceID);

SELECT x.ResourceID, x.FullName0 AS FullName, x.UserAccountName0 AS UserName
INTO #Users
FROM dbo.fn_rbac_GS_WINDOWS8_APPLICATION_USER_INFO(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT a.ResourceID FROM #Apps AS a)
  AND x.FullName0 IN (SELECT a.FullName FROM #Apps AS a)
  AND x.InstallState0 = N'Installed'
  AND ISNULL(x.UserAccountName0, N'') NOT LIKE N'NT AUTHORITY!\%' ESCAPE N'!'
  AND ISNULL(x.UserAccountName0, N'') <> N'S-1-5-18'
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));

SELECT a.Device, a.AppName, a.Version, COUNT(DISTINCT u.UserName) AS People, MAX(u.UserName) AS OnePerson, a.TimeStamp AS InventoryAt
FROM #Apps AS a
LEFT JOIN #Users AS u ON u.ResourceID = a.ResourceID AND u.FullName = a.FullName
GROUP BY a.Device, a.AppName, a.Version, a.TimeStamp
ORDER BY a.Device, a.AppName;

DROP TABLE IF EXISTS #Settings, #Members, #Apps, #Users;
