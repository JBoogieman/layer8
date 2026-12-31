/*
Purpose:    One of a device's lists, the one @Part names: installed programs, programs it ran, updates missing, installed
            Windows updates, app deployments, services, startup programs, collections, people who signed in. Every list
            comes back with the same columns, so the report needs one query.
Parameters: @UserSIDs, @DeviceName, @RecordID (one record's ResourceID, or blank; used only if its name is @DeviceName),
            @Part (Programs, Used, Missing, Updates, Apps, Services, Startup, Collections, People)
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @DeviceName nvarchar(256) = N'DEV02', @RecordID nvarchar(20) = N'', @Part nvarchar(20) = N'Programs';
Times:      Used: LastUsedTime0 (UTC, shown as a date). People: LastConsoleUse0 is the device's own local time.
            Updates: the device's own install date. Missing: the release date.
Tier:       default, except Used (Recently Used Applications), Updates (Quick Fix Engineering), Startup (AutoStart
            Software) and a service's State: off by default, no collector
Notes:      Same device pick as DeviceOnePager\Identity.sql, and the same program names as Software usage and Startup
            programs, so a click finds the same thing there.
Speed:      The device first, then only its own rows from one function.
*/
SET NOCOUNT ON;
DROP TABLE IF EXISTS #Pick;

SELECT TOP (1) sys.ResourceID
INTO #Pick
FROM dbo.fn_rbac_R_System(@UserSIDs) AS sys
WHERE sys.Name0 = @DeviceName
  AND ((ISNULL(sys.Obsolete0, 0) = 0 AND ISNULL(sys.Decommissioned0, 0) = 0) OR sys.ResourceID = TRY_CAST(@RecordID AS int))
ORDER BY CASE WHEN sys.ResourceID = TRY_CAST(@RecordID AS int) THEN 0 ELSE 1 END, ISNULL(sys.Client0, 0) DESC, sys.ResourceID DESC;

IF @Part = N'Used'
    SELECT u.Program AS Name, MIN(u.FileName) AS Detail,
           MAX(CASE WHEN u.rn = 1 THEN u.LastUser END) AS Extra, CAST(NULL AS nvarchar(50)) AS Status, CAST(NULL AS nvarchar(256)) AS ItemID,
           MAX(u.LastUsed) AS At, SUM(u.Launches) AS Number
    FROM (
        SELECT n.Program, n.FileName, n.LastUser, n.LastUsed, n.Launches,
               ROW_NUMBER() OVER (PARTITION BY n.Program ORDER BY n.LastUsed DESC) AS rn
        FROM (
            SELECT COALESCE(NULLIF(LTRIM(RTRIM(x.ProductName0)), N''), NULLIF(LTRIM(RTRIM(x.msiDisplayName0)), N''),
                            NULLIF(LTRIM(RTRIM(x.FileDescription0)), N''), x.ExplorerFileName0, N'(no name)') AS Program,
                   ISNULL(x.ExplorerFileName0, N'') AS FileName, NULLIF(LTRIM(RTRIM(x.LastUserName0)), N'') AS LastUser,
                   x.LastUsedTime0 AS LastUsed, CAST(x.LaunchCount0 AS bigint) AS Launches
            FROM dbo.fn_rbac_GS_CCM_RECENTLY_USED_APPS(@UserSIDs) AS x
            WHERE x.ResourceID IN (SELECT p.ResourceID FROM #Pick AS p)
        ) AS n
    ) AS u
    GROUP BY u.Program
    ORDER BY At DESC, Name;
ELSE IF @Part = N'Missing'
    SELECT ISNULL(loc.DisplayName, CONCAT(N'Update ', ci.CI_ID)) AS Name,
           CASE WHEN ci.ArticleID IS NULL OR ci.ArticleID = N'' THEN N'' ELSE CONCAT(N'KB', ci.ArticleID) END AS Detail,
           CASE ci.Severity WHEN 10 THEN N'Critical' WHEN 8 THEN N'Important' WHEN 6 THEN N'Moderate' WHEN 2 THEN N'Low' ELSE N'' END AS Extra,
           CASE WHEN ci.IsDeployed = 1 THEN N'Yes' ELSE N'No' END AS Status, CAST(ci.CI_ID AS nvarchar(256)) AS ItemID,
           ci.DatePosted AS At, CAST(NULL AS bigint) AS Number
    FROM dbo.fn_rbac_UpdateComplianceStatus(@UserSIDs) AS ucs
    INNER JOIN dbo.fn_rbac_UpdateCIs(@UserSIDs) AS ci
        ON ci.CI_ID = ucs.CI_ID
    LEFT JOIN dbo.fn_rbac_LocalizedCIProperties_SiteLoc(@UserSIDs) AS loc
        ON loc.CI_ID = ci.CI_ID
    WHERE ucs.ResourceID IN (SELECT p.ResourceID FROM #Pick AS p)
      AND ucs.Status = 2
      AND ci.CIType_ID IN (1, 8)
      AND ci.IsExpired = 0
    ORDER BY ci.IsDeployed DESC, ci.DatePosted DESC, Name;
ELSE IF @Part = N'Updates'
    SELECT f.KB AS Name, MAX(f.Kind) AS Detail, CAST(NULL AS nvarchar(256)) AS Extra, CAST(NULL AS nvarchar(50)) AS Status, CAST(NULL AS nvarchar(256)) AS ItemID,
           CAST(MAX(f.InstalledOn) AS datetime) AS At, CAST(NULL AS bigint) AS Number
    FROM (
        SELECT UPPER(LTRIM(RTRIM(x.HotFixID0))) AS KB, ISNULL(x.Description0, N'') AS Kind,
               CASE WHEN x.InstalledOn0 LIKE N'%/%/%' THEN TRY_CONVERT(date, x.InstalledOn0, 101) ELSE TRY_CONVERT(date, x.InstalledOn0, 121) END AS InstalledOn
        FROM dbo.fn_rbac_GS_QUICK_FIX_ENGINEERING(@UserSIDs) AS x
        WHERE x.ResourceID IN (SELECT p.ResourceID FROM #Pick AS p)
          AND x.HotFixID0 LIKE N'KB%'
    ) AS f
    GROUP BY f.KB
    ORDER BY At DESC, Name;
ELSE IF @Part = N'Apps'
    SELECT ad.AppName AS Name, MAX(ad.CollectionName) AS Detail, MAX(ad.CollectionID) AS Extra,
           -- A user deployment has a row per user: the worst state wins.
           CASE MIN(CASE ad.AppStatusType WHEN 5 THEN 0 WHEN 2 THEN 1 WHEN 3 THEN 2 WHEN 1 THEN 4 ELSE 3 END)
                WHEN 0 THEN N'Failed' WHEN 1 THEN N'In progress' WHEN 2 THEN N'Requirements not met' WHEN 4 THEN N'Installed' ELSE N'Unknown' END AS Status,
           CAST(ad.AssignmentID AS nvarchar(256)) AS ItemID, CAST(NULL AS datetime) AS At, CAST(NULL AS bigint) AS Number
    FROM dbo.fn_rbac_AppDeploymentAssetDetails(1033, @UserSIDs) AS ad
    WHERE ad.MachineID IN (SELECT p.ResourceID FROM #Pick AS p)
    GROUP BY ad.AssignmentID, ad.AppName
    ORDER BY MIN(CASE ad.AppStatusType WHEN 5 THEN 0 WHEN 2 THEN 1 WHEN 3 THEN 2 WHEN 1 THEN 4 ELSE 3 END), Name;
ELSE IF @Part = N'Services'
    SELECT ISNULL(NULLIF(x.DisplayName0, N''), x.Name0) AS Name, x.StartMode0 AS Detail, ISNULL(x.StartName0, N'') AS Extra,
           ISNULL(x.State0, N'') AS Status, x.Name0 AS ItemID, CAST(NULL AS datetime) AS At, CAST(NULL AS bigint) AS Number
    FROM dbo.fn_rbac_GS_SERVICE(@UserSIDs) AS x
    WHERE x.ResourceID IN (SELECT p.ResourceID FROM #Pick AS p)
    ORDER BY Name;
ELSE IF @Part = N'Startup'
    SELECT COALESCE(NULLIF(LTRIM(RTRIM(x.Product0)), N''), NULLIF(LTRIM(RTRIM(x.Description0)), N''), x.FileName0, N'(no name)') AS Name,
           ISNULL(x.FileName0, N'') AS Detail, ISNULL(x.Location0, N'') AS Extra, ISNULL(x.Publisher0, N'') AS Status,
           CAST(NULL AS nvarchar(256)) AS ItemID, CAST(NULL AS datetime) AS At, CAST(NULL AS bigint) AS Number
    FROM dbo.fn_rbac_GS_AUTOSTART_SOFTWARE(@UserSIDs) AS x
    WHERE x.ResourceID IN (SELECT p.ResourceID FROM #Pick AS p)
    ORDER BY Name;
ELSE IF @Part = N'Collections'
    SELECT c.Name, CAST(NULL AS nvarchar(256)) AS Detail, CAST(NULL AS nvarchar(256)) AS Extra, CAST(NULL AS nvarchar(50)) AS Status,
           CAST(c.CollectionID AS nvarchar(256)) AS ItemID, CAST(NULL AS datetime) AS At, CAST(c.MemberCount AS bigint) AS Number
    FROM (
        SELECT DISTINCT fcm.CollectionID
        FROM dbo.fn_rbac_FullCollectionMembership(@UserSIDs) AS fcm
        WHERE fcm.ResourceID IN (SELECT p.ResourceID FROM #Pick AS p)
    ) AS m
    INNER JOIN dbo.fn_rbac_Collection(@UserSIDs) AS c
        ON c.CollectionID = m.CollectionID
    ORDER BY c.Name;
ELSE IF @Part = N'People'
    SELECT x.SystemConsoleUser0 AS Name, CAST(CAST(x.TotalUserConsoleMinutes0 / 60.0 AS decimal(12, 1)) AS nvarchar(256)) AS Detail,
           CAST(NULL AS nvarchar(256)) AS Extra, CAST(NULL AS nvarchar(50)) AS Status, CAST(NULL AS nvarchar(256)) AS ItemID,
           x.LastConsoleUse0 AS At, CAST(x.NumberOfConsoleLogons0 AS bigint) AS Number
    FROM dbo.fn_rbac_GS_SYSTEM_CONSOLE_USER(@UserSIDs) AS x
    WHERE x.ResourceID IN (SELECT p.ResourceID FROM #Pick AS p)
    ORDER BY x.LastConsoleUse0 DESC;
ELSE
    SELECT x.DisplayName0 AS Name, x.Version0 AS Detail, MAX(x.Publisher0) AS Extra,
           -- 20260407, what Windows Installer writes, shows as 2026-04-07; anything else as the program wrote it.
           CASE WHEN MAX(CAST(x.InstallDate0 AS nvarchar(50))) LIKE N'[12][0-9][0-9][0-9][01][0-9][0-3][0-9]'
                THEN STUFF(STUFF(MAX(CAST(x.InstallDate0 AS nvarchar(50))), 7, 0, N'-'), 5, 0, N'-') ELSE MAX(CAST(x.InstallDate0 AS nvarchar(50))) END AS Status,
           CAST(NULL AS nvarchar(256)) AS ItemID, CAST(NULL AS datetime) AS At, CAST(NULL AS bigint) AS Number
    FROM dbo.fn_rbac_Add_Remove_Programs(@UserSIDs) AS x
    WHERE x.ResourceID IN (SELECT p.ResourceID FROM #Pick AS p)
      AND x.DisplayName0 IS NOT NULL
    GROUP BY x.DisplayName0, x.Version0
    ORDER BY Name, Detail;

DROP TABLE IF EXISTS #Pick;
