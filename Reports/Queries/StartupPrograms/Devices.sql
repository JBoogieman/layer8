/*
Purpose:    One row per valid client device in the collection with startup data: how many programs start with
            Windows on it and, with @Program set, which of them match. Blank lists the 200 devices with the most;
            with a name, at most 5,000.
Parameters: @UserSIDs, @CollID, @Program (part of a program, file or publisher name, may be blank)
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001', @Program nvarchar(200) = N'';
Times:      InventoryAt = AUTOSTART_SOFTWARE.TimeStamp, the site server's local time, shown as is.
Tier:       extra (AutoStart Software class, off by default; see Items.sql)
Notes:      Same names and matching as Items.sql.
Speed:      Members first, then the AutoStart rows for those members into a temp table.
*/
SET NOCOUNT ON;
DROP TABLE IF EXISTS #Members, #Auto, #Usage;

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

SELECT x.ResourceID,
       COALESCE(NULLIF(LTRIM(RTRIM(x.Product0)), N''), NULLIF(LTRIM(RTRIM(x.Description0)), N''), x.FileName0, N'(no name)') AS Program,
       ISNULL(x.FileName0, N'') AS FileName,
       ISNULL(NULLIF(LTRIM(RTRIM(x.Publisher0)), N''), N'') AS Publisher,
       x.TimeStamp
INTO #Auto
FROM dbo.fn_rbac_GS_AUTOSTART_SOFTWARE(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Auto ON #Auto (ResourceID);

SELECT x.ResourceID, x.TopConsoleUser0
INTO #Usage
FROM dbo.fn_rbac_GS_SYSTEM_CONSOLE_USAGE(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Usage ON #Usage (ResourceID);

WITH pat AS (
    SELECT LTRIM(RTRIM(ISNULL(@Program, N''))) AS Typed,
           -- A name in double quotes, as a click fills it in, means exactly that name; anything else, any part of it.
           CASE WHEN LTRIM(RTRIM(ISNULL(@Program, N''))) LIKE N'"_%"' THEN REPLACE(REPLACE(REPLACE(REPLACE(SUBSTRING(LTRIM(RTRIM(ISNULL(@Program, N''))), 2, LEN(LTRIM(RTRIM(ISNULL(@Program, N'')))) - 2), N'!', N'!!'), N'%', N'!%'), N'_', N'!_'), N'[', N'![')
                ELSE N'%' + REPLACE(REPLACE(REPLACE(REPLACE(LTRIM(RTRIM(ISNULL(@Program, N''))), N'!', N'!!'), N'%', N'!%'), N'_', N'!_'), N'[', N'![') + N'%' END AS Pattern
),
Per_device AS (
    SELECT a.ResourceID,
           COUNT(*) AS Items,
           SUM(CASE WHEN pat.Typed <> N'' AND (a.Program LIKE pat.Pattern ESCAPE N'!' OR (LEFT(pat.Typed, 1) <> N'"' AND a.FileName LIKE pat.Pattern ESCAPE N'!')
                                               OR (LEFT(pat.Typed, 1) <> N'"' AND a.Publisher LIKE pat.Pattern ESCAPE N'!')) THEN 1 ELSE 0 END) AS Matches,
           MAX(a.TimeStamp) AS InventoryAt
    FROM #Auto AS a
    CROSS JOIN pat
    GROUP BY a.ResourceID
),
Matched AS (
    -- The matching programs' names, once each, per device.
    SELECT d.ResourceID, STRING_AGG(d.Program, N', ') WITHIN GROUP (ORDER BY d.Program) AS Matching
    FROM (
        SELECT DISTINCT a.ResourceID, a.Program
        FROM #Auto AS a
        CROSS JOIN pat
        WHERE pat.Typed <> N''
          AND (a.Program LIKE pat.Pattern ESCAPE N'!' OR (LEFT(pat.Typed, 1) <> N'"' AND a.FileName LIKE pat.Pattern ESCAPE N'!') OR (LEFT(pat.Typed, 1) <> N'"' AND a.Publisher LIKE pat.Pattern ESCAPE N'!'))
    ) AS d
    GROUP BY d.ResourceID
)
SELECT TOP (SELECT CASE WHEN p.Typed = N'' THEN 200 ELSE 5000 END FROM pat AS p)
    m.Device,
    NULLIF(LTRIM(RTRIM(u.TopConsoleUser0)), N'') AS TopUser,
    pd.Items,
    pd.Matches,
    mt.Matching,
    pd.InventoryAt
FROM #Members AS m
INNER JOIN Per_device AS pd ON pd.ResourceID = m.ResourceID
LEFT JOIN Matched AS mt ON mt.ResourceID = m.ResourceID
LEFT JOIN #Usage AS u ON u.ResourceID = m.ResourceID
CROSS JOIN pat
WHERE pat.Typed = N'' OR pd.Matches > 0
ORDER BY CASE WHEN pat.Typed = N'' THEN pd.Items ELSE pd.Matches END DESC, m.Device;

DROP TABLE IF EXISTS #Members, #Auto, #Usage;
