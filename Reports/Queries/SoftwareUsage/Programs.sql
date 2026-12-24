/*
Purpose:    Programs people have run on the valid client devices in the collection, one row per program and
            publisher: on how many devices it was run in the last @Days days and on how many it was not (the
            licence-reclaim list). With @Program set, only programs whose name, file or publisher contains it;
            blank lists the 200 with the most devices not using them. With @Person set, only what that person ran.
Parameters: @UserSIDs, @CollID, @Program (part of a name, may be blank), @Days (text; unused after this many days,
            90 if blank), @Person (part of a user name, may be blank)
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001', @Program nvarchar(200) = N'', @Days nvarchar(5) = N'90', @Person nvarchar(200) = N'';
Times:      LastUsedTime0 is compared with GETUTCDATE() (the client records it in UTC, by research; not yet checked
            in the lab). Shown as a date only, so hours either way don't matter.
Tier:       extra (the Recently Used Applications class is in every site's inventory list but off by default: tick
            it in Default Client Settings > Hardware Inventory > Set Classes. No collector)
Notes:      The class lists each program file a device has run, with when it was last run and by whom; a program
            installed but never run is not in it. A program is named by its product name, else its MSI name, else
            its file description, else the file name. Not used = a device ran it before, but not in the window.
            File is the one with the most launches on a device, of the files that share the program's name.
            @Program is matched as plain text: % _ and [ in it are escaped.
Speed:      Members first, then the class's rows for those members into a temp table, then grouped.
*/
SET NOCOUNT ON;
DROP TABLE IF EXISTS #Settings, #Members, #Apps;

SELECT ISNULL(NULLIF(TRY_CAST(@Days AS int), 0), 90) AS Days,
       DATEADD(DAY, -ISNULL(NULLIF(TRY_CAST(@Days AS int), 0), 90), GETUTCDATE()) AS Since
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
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Members ON #Members (ResourceID);

SELECT x.ResourceID,
       COALESCE(NULLIF(LTRIM(RTRIM(x.ProductName0)), N''), NULLIF(LTRIM(RTRIM(x.msiDisplayName0)), N''),
                NULLIF(LTRIM(RTRIM(x.FileDescription0)), N''), x.ExplorerFileName0, N'(no name)') AS Program,
       COALESCE(NULLIF(LTRIM(RTRIM(x.CompanyName0)), N''), NULLIF(LTRIM(RTRIM(x.msiPublisher0)), N''), N'') AS Publisher,
       ISNULL(x.ExplorerFileName0, N'') AS FileName,
       x.LaunchCount0, x.LastUsedTime0, ISNULL(x.LastUserName0, N'') AS LastUser
INTO #Apps
FROM dbo.fn_rbac_GS_CCM_RECENTLY_USED_APPS(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Apps ON #Apps (ResourceID);

WITH pat AS (
    SELECT LTRIM(RTRIM(ISNULL(@Program, N''))) AS Typed,
           -- A name in double quotes, as a click fills it in, means exactly that name; anything else, any part of it.
           CASE WHEN LTRIM(RTRIM(ISNULL(@Program, N''))) LIKE N'"_%"' THEN REPLACE(REPLACE(REPLACE(REPLACE(SUBSTRING(LTRIM(RTRIM(ISNULL(@Program, N''))), 2, LEN(LTRIM(RTRIM(ISNULL(@Program, N'')))) - 2), N'!', N'!!'), N'%', N'!%'), N'_', N'!_'), N'[', N'![')
                ELSE N'%' + REPLACE(REPLACE(REPLACE(REPLACE(LTRIM(RTRIM(ISNULL(@Program, N''))), N'!', N'!!'), N'%', N'!%'), N'_', N'!_'), N'[', N'![') + N'%' END AS Pattern,
           LTRIM(RTRIM(ISNULL(@Person, N''))) AS PersonTyped,
           CASE WHEN LTRIM(RTRIM(ISNULL(@Person, N''))) LIKE N'"_%"' THEN REPLACE(REPLACE(REPLACE(REPLACE(SUBSTRING(LTRIM(RTRIM(ISNULL(@Person, N''))), 2, LEN(LTRIM(RTRIM(ISNULL(@Person, N'')))) - 2), N'!', N'!!'), N'%', N'!%'), N'_', N'!_'), N'[', N'![')
                ELSE N'%' + REPLACE(REPLACE(REPLACE(REPLACE(LTRIM(RTRIM(ISNULL(@Person, N''))), N'!', N'!!'), N'%', N'!%'), N'_', N'!_'), N'[', N'![') + N'%' END AS PersonPattern
),
Per_device AS (
    -- One row per device and program: when any of its files was last run there. TopFile is a file's launches,
    -- its last run and its name in one text, so the highest names the file people start most: msedge.exe, not a helper.
    SELECT a.ResourceID, a.Program, MAX(a.Publisher) AS Publisher, MAX(RIGHT(N'0000000000' + CAST(ISNULL(a.LaunchCount0, 0) AS nvarchar(20)), 10) + CONVERT(nchar(19), ISNULL(a.LastUsedTime0, '1900-01-01'), 126) + a.FileName) AS TopFile, MAX(a.LastUsedTime0) AS LastUsed
    FROM #Apps AS a
    CROSS JOIN pat
    WHERE (pat.PersonTyped = N'' OR a.LastUser LIKE pat.PersonPattern ESCAPE N'!')
      AND (pat.Typed = N''
           OR a.Program LIKE pat.Pattern ESCAPE N'!'
           OR (LEFT(pat.Typed, 1) <> N'"' AND a.FileName LIKE pat.Pattern ESCAPE N'!')
           OR (LEFT(pat.Typed, 1) <> N'"' AND a.Publisher LIKE pat.Pattern ESCAPE N'!'))
    GROUP BY a.ResourceID, a.Program
),
Totals AS (
    SELECT (SELECT COUNT(*) FROM #Members) AS Devices,
           (SELECT COUNT(DISTINCT a.ResourceID) FROM #Apps AS a) AS WithData
)
SELECT TOP (200)
    pd.Program,
    MAX(pd.Publisher) AS Publisher,
    SUBSTRING(MAX(pd.TopFile), 30, 260) AS FileName,
    COUNT(*) AS Devices,
    SUM(CASE WHEN pd.LastUsed >= s.Since THEN 1 ELSE 0 END) AS Used,
    SUM(CASE WHEN pd.LastUsed >= s.Since THEN 0 ELSE 1 END) AS NotUsed,
    CAST(SUM(CASE WHEN pd.LastUsed >= s.Since THEN 0 ELSE 1 END) * 1.0 / COUNT(*) AS decimal(5, 3)) AS NotUsedShare,
    CAST(MAX(pd.LastUsed) AS date) AS LastUsed,
    t.Devices AS AllDevices,
    t.WithData AS DevicesWithData,
    s.Days AS DaysUsed
FROM Per_device AS pd
CROSS JOIN #Settings AS s
CROSS JOIN Totals AS t
GROUP BY pd.Program, s.Days, t.Devices, t.WithData
ORDER BY NotUsed DESC, Devices DESC, pd.Program;

DROP TABLE IF EXISTS #Settings, #Members, #Apps;
