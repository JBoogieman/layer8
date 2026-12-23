/*
Purpose:    One row per valid client device in the collection: when Windows last installed an update, how many days ago,
            and with @KB set whether the device lists that update. Not listing it (or the longest without one) first.
Parameters: @UserSIDs, @CollID, @KB (all or part of a KB number, may be blank), @Days (text; no update for this many
            days is too long, 45 if blank)
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001', @KB nvarchar(20) = N'', @Days nvarchar(5) = N'45';
Times:      Install dates are the device's own dates, compared with GETDATE(). Inventoried = the class's TimeStamp, the
            site server's local time, shown as is.
Tier:       extra (Quick Fix Engineering class, off by default; see Updates.sql)
Notes:      Same matching as Updates.sql. "Not listed" isn't "needs it": a newer cumulative update takes the older
            one's place in the list. Build is the full Windows build from the client's heartbeat, to settle that.
Speed:      Members first, then each function's rows for those members into a temp table.
*/
SET NOCOUNT ON;
DROP TABLE IF EXISTS #Members, #Fixes, #Usage;

SELECT sys.ResourceID, sys.Name0 AS Device, sys.BuildExt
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

SELECT x.ResourceID, x.TopConsoleUser0
INTO #Usage
FROM dbo.fn_rbac_GS_SYSTEM_CONSOLE_USAGE(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Usage ON #Usage (ResourceID);

WITH pat AS (
    SELECT LTRIM(RTRIM(ISNULL(@KB, N''))) AS Typed,
           -- A name in double quotes, as a click fills it in, means exactly that name; anything else, any part of it.
           CASE WHEN LTRIM(RTRIM(ISNULL(@KB, N''))) LIKE N'"_%"' THEN REPLACE(REPLACE(REPLACE(REPLACE(SUBSTRING(LTRIM(RTRIM(ISNULL(@KB, N''))), 2, LEN(LTRIM(RTRIM(ISNULL(@KB, N'')))) - 2), N'!', N'!!'), N'%', N'!%'), N'_', N'!_'), N'[', N'![')
                ELSE N'%' + REPLACE(REPLACE(REPLACE(REPLACE(LTRIM(RTRIM(ISNULL(@KB, N''))), N'!', N'!!'), N'%', N'!%'), N'_', N'!_'), N'[', N'![') + N'%' END AS Pattern,
           ISNULL(NULLIF(TRY_CAST(@Days AS int), 0), 45) AS Days
),
Per_device AS (
    SELECT f.ResourceID, COUNT(*) AS Updates, MAX(f.InstalledOn) AS LastInstalled, MAX(f.TimeStamp) AS Inventoried,
           MAX(CASE WHEN pat.Typed <> N'' AND f.KB LIKE pat.Pattern ESCAPE N'!' THEN 1 ELSE 0 END) AS HasIt,
           MAX(CASE WHEN pat.Typed <> N'' AND f.KB LIKE pat.Pattern ESCAPE N'!' THEN f.InstalledOn END) AS KBInstalled
    FROM #Fixes AS f
    CROSS JOIN pat
    GROUP BY f.ResourceID
),
Device_rows AS (
    SELECT m.Device, REPLACE(m.BuildExt, N'10.0.', N'') AS Build, NULLIF(LTRIM(RTRIM(u.TopConsoleUser0)), N'') AS TopUser,
           pd.Updates, pd.LastInstalled, DATEDIFF(DAY, pd.LastInstalled, GETDATE()) AS DaysSince, pd.KBInstalled, pd.Inventoried,
           pat.Days,
           CASE WHEN pd.ResourceID IS NULL THEN N'No data'
                WHEN pat.Typed <> N'' THEN CASE WHEN pd.HasIt = 1 THEN N'Listed' ELSE N'Not listed' END
                WHEN pd.LastInstalled IS NULL THEN N'No date'
                WHEN DATEDIFF(DAY, pd.LastInstalled, GETDATE()) >= pat.Days THEN N'Too long ago'
                ELSE N'Recent' END AS Status
    FROM #Members AS m
    CROSS JOIN pat
    LEFT JOIN Per_device AS pd ON pd.ResourceID = m.ResourceID
    LEFT JOIN #Usage AS u ON u.ResourceID = m.ResourceID
)
SELECT
    x.Device, x.Status, x.KBInstalled, x.LastInstalled, x.DaysSince, x.Updates, x.Build, x.TopUser, x.Inventoried,
    CASE WHEN x.Status = N'No data' THEN 0 ELSE 1 END AS HasData,
    CASE WHEN x.DaysSince >= x.Days THEN 1 ELSE 0 END AS IsOld,
    CASE WHEN x.Status = N'Listed' THEN 1 ELSE 0 END AS IsListed,
    CASE WHEN x.Status = N'Not listed' THEN 1 ELSE 0 END AS IsNotListed,
    CASE WHEN x.Status IN (N'Not listed', N'Too long ago', N'No date') THEN 1 ELSE 0 END AS IsProblem
FROM Device_rows AS x
ORDER BY CASE x.Status WHEN N'Not listed' THEN 0 WHEN N'Too long ago' THEN 0 WHEN N'No date' THEN 1 WHEN N'Listed' THEN 2 WHEN N'Recent' THEN 2 ELSE 3 END,
    x.DaysSince DESC, x.Device;

DROP TABLE IF EXISTS #Members, #Fixes, #Usage;
