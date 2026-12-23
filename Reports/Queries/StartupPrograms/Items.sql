/*
Purpose:    Programs that start with Windows on the valid client devices in the collection, one row per program,
            file and publisher, with how many devices have it and where it starts from. With @Program set, only
            programs whose name, file or publisher contains it; blank lists the 200 on the most devices.
Parameters: @UserSIDs, @CollID, @Program (part of a program, file or publisher name, may be blank)
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001', @Program nvarchar(200) = N'';
Times:      none
Tier:       extra (the AutoStart Software class is in every site's inventory list but off by default: tick it in
            Default Client Settings > Hardware Inventory > Set Classes. No collector)
Notes:      The name is the file's product name, else its description, else the file name. Devices with data
            counts the members with at least one AutoStart row, so a share is out of devices that report it.
            @Program is matched as plain text: % _ and [ in it are escaped, so they match themselves.
Speed:      Members first, then the AutoStart rows for those members into a temp table, then grouped.
*/
SET NOCOUNT ON;
DROP TABLE IF EXISTS #Members, #Auto;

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
       COALESCE(NULLIF(LTRIM(RTRIM(x.Product0)), N''), NULLIF(LTRIM(RTRIM(x.Description0)), N''), x.FileName0, N'(no name)') AS Program,
       ISNULL(x.FileName0, N'') AS FileName,
       ISNULL(NULLIF(LTRIM(RTRIM(x.Publisher0)), N''), N'') AS Publisher,
       ISNULL(x.Location0, N'') AS Location,
       ISNULL(x.StartupType0, N'') AS StartupType
INTO #Auto
FROM dbo.fn_rbac_GS_AUTOSTART_SOFTWARE(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Auto ON #Auto (ResourceID);

WITH pat AS (
    SELECT LTRIM(RTRIM(ISNULL(@Program, N''))) AS Typed,
           -- A name in double quotes, as a click fills it in, means exactly that name; anything else, any part of it.
           CASE WHEN LTRIM(RTRIM(ISNULL(@Program, N''))) LIKE N'"_%"' THEN REPLACE(REPLACE(REPLACE(REPLACE(SUBSTRING(LTRIM(RTRIM(ISNULL(@Program, N''))), 2, LEN(LTRIM(RTRIM(ISNULL(@Program, N'')))) - 2), N'!', N'!!'), N'%', N'!%'), N'_', N'!_'), N'[', N'![')
                ELSE N'%' + REPLACE(REPLACE(REPLACE(REPLACE(LTRIM(RTRIM(ISNULL(@Program, N''))), N'!', N'!!'), N'%', N'!%'), N'_', N'!_'), N'[', N'![') + N'%' END AS Pattern
),
Totals AS (
    SELECT (SELECT COUNT(*) FROM #Members) AS Devices,
           (SELECT COUNT(DISTINCT a.ResourceID) FROM #Auto AS a) AS WithData,
           (SELECT COUNT(*) FROM #Auto) AS Items
),
Grouped AS (
    SELECT a.Program, a.FileName, a.Publisher,
           MIN(a.Location) AS Location,
           MAX(a.Location) AS LocationMax,
           MIN(a.StartupType) AS StartupType,
           COUNT(DISTINCT a.ResourceID) AS Devices
    FROM #Auto AS a
    CROSS JOIN pat
    WHERE pat.Typed = N''
       OR a.Program LIKE pat.Pattern ESCAPE N'!'
       OR (LEFT(pat.Typed, 1) <> N'"' AND a.FileName LIKE pat.Pattern ESCAPE N'!')
       OR (LEFT(pat.Typed, 1) <> N'"' AND a.Publisher LIKE pat.Pattern ESCAPE N'!')
    GROUP BY a.Program, a.FileName, a.Publisher
)
SELECT TOP (200)
    g.Program, g.FileName, g.Publisher,
    CASE WHEN g.LocationMax <> g.Location THEN g.Location + N' (and others)' ELSE g.Location END AS Location,
    g.StartupType, g.Devices,
    CAST(g.Devices * 1.0 / NULLIF(t.WithData, 0) AS decimal(5, 3)) AS Share,
    t.Devices AS AllDevices, t.WithData AS DevicesWithData,
    CAST(t.Items * 1.0 / NULLIF(t.WithData, 0) AS decimal(6, 1)) AS ItemsPerDevice
FROM Grouped AS g
CROSS JOIN Totals AS t
ORDER BY g.Devices DESC, g.Program, g.FileName;

DROP TABLE IF EXISTS #Members, #Auto;
