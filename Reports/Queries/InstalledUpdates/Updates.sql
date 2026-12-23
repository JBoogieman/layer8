/*
Purpose:    One row per Windows update (KB) the devices in the collection list as installed: on how many devices, and
            the first and last install date. With @KB set, only updates whose number contains it; blank lists the 200
            that came out last (by first install date).
Parameters: @UserSIDs, @CollID, @KB (all or part of a KB number, with or without KB; may be blank)
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001', @KB nvarchar(20) = N'';
Times:      InstalledOn0 is a date Windows writes as month/day/year text whatever the language; shown as a date.
Tier:       extra (the Quick Fix Engineering class is in every site's inventory list but off by default: tick it in
            Default Client Settings > Hardware Inventory > Set Classes. No collector)
Notes:      Works where updates don't come from ConfigMgr (WSUS alone, Intune): it's what Windows says is installed.
            Windows drops an old cumulative update from the list once a newer one replaces it, so a low count for an
            older KB doesn't mean those devices need it. Not listed by Windows: Defender, driver, Office and Store updates.
Speed:      Members first, then the class's rows for those members into a temp table, then grouped.
*/
SET NOCOUNT ON;
DROP TABLE IF EXISTS #Members, #Fixes;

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

SELECT x.ResourceID, UPPER(LTRIM(RTRIM(x.HotFixID0))) AS KB, ISNULL(x.Description0, N'') AS Kind,
       CASE WHEN x.InstalledOn0 LIKE N'%/%/%' THEN TRY_CONVERT(date, x.InstalledOn0, 101) ELSE TRY_CONVERT(date, x.InstalledOn0, 121) END AS InstalledOn,
       x.TimeStamp
INTO #Fixes
FROM dbo.fn_rbac_GS_QUICK_FIX_ENGINEERING(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
  AND x.HotFixID0 LIKE N'KB%'
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Fixes ON #Fixes (ResourceID);

WITH pat AS (
    SELECT LTRIM(RTRIM(ISNULL(@KB, N''))) AS Typed,
           -- A name in double quotes, as a click fills it in, means exactly that name; anything else, any part of it.
           CASE WHEN LTRIM(RTRIM(ISNULL(@KB, N''))) LIKE N'"_%"' THEN REPLACE(REPLACE(REPLACE(REPLACE(SUBSTRING(LTRIM(RTRIM(ISNULL(@KB, N''))), 2, LEN(LTRIM(RTRIM(ISNULL(@KB, N'')))) - 2), N'!', N'!!'), N'%', N'!%'), N'_', N'!_'), N'[', N'![')
                ELSE N'%' + REPLACE(REPLACE(REPLACE(REPLACE(LTRIM(RTRIM(ISNULL(@KB, N''))), N'!', N'!!'), N'%', N'!%'), N'_', N'!_'), N'[', N'![') + N'%' END AS Pattern
),
Totals AS (
    SELECT (SELECT COUNT(*) FROM #Members) AS Devices,
           (SELECT COUNT(DISTINCT f.ResourceID) FROM #Fixes AS f) AS WithData
)
SELECT TOP (200)
    f.KB, MAX(f.Kind) AS Kind,
    COUNT(DISTINCT f.ResourceID) AS Devices,
    CAST(COUNT(DISTINCT f.ResourceID) * 1.0 / NULLIF(t.WithData, 0) AS decimal(5, 3)) AS Share,
    MIN(f.InstalledOn) AS FirstInstalled,
    MAX(f.InstalledOn) AS LastInstalled
FROM #Fixes AS f
CROSS JOIN pat
CROSS JOIN Totals AS t
WHERE pat.Typed = N'' OR f.KB LIKE pat.Pattern ESCAPE N'!'
GROUP BY f.KB, t.WithData
ORDER BY MIN(f.InstalledOn) DESC, Devices DESC, f.KB;

DROP TABLE IF EXISTS #Members, #Fixes;
