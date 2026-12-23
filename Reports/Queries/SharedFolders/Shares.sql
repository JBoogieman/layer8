/*
Purpose:    One row per shared folder on the collection's valid client devices (at most 5,000): device, share, folder.
            A whole shared drive first.
Parameters: @UserSIDs, @CollID, @Folder (part of a share name, path or description, may be blank), @Show (Made: shares
            somebody or some program made; All: Windows' own too)
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001', @Folder nvarchar(200) = N'', @Show nvarchar(10) = N'Made';
Times:      Inventoried = SHARE.TimeStamp, the site server's local time, shown as is.
Tier:       extra (Shares class, off by default; see Summary.sql)
Notes:      Who may open a share isn't in hardware inventory, so the report can't say how open it is. A name ending in $
            is hidden from browsing, not protected.
Speed:      Members first, then the class's rows for those members into a temp table.
*/
SET NOCOUNT ON;
DROP TABLE IF EXISTS #Members, #Shares, #Usage;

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

SELECT x.ResourceID, x.Name0 AS Name, ISNULL(x.Path0, N'') AS Path, ISNULL(x.Description0, N'') AS Description, x.TimeStamp,
       CASE WHEN x.Name0 IN (N'ADMIN$', N'IPC$', N'PRINT$', N'FAX$') OR x.Name0 LIKE N'[A-Z]$' THEN 1 ELSE 0 END AS IsWindows
INTO #Shares
FROM dbo.fn_rbac_GS_SHARE(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Shares ON #Shares (ResourceID);

SELECT x.ResourceID, x.TopConsoleUser0
INTO #Usage
FROM dbo.fn_rbac_GS_SYSTEM_CONSOLE_USAGE(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Usage ON #Usage (ResourceID);

WITH pat AS (
    SELECT LTRIM(RTRIM(ISNULL(@Folder, N''))) AS Typed,
           -- A name in double quotes, as a click fills it in, means exactly that name; anything else, any part of it.
           CASE WHEN LTRIM(RTRIM(ISNULL(@Folder, N''))) LIKE N'"_%"' THEN REPLACE(REPLACE(REPLACE(REPLACE(SUBSTRING(LTRIM(RTRIM(ISNULL(@Folder, N''))), 2, LEN(LTRIM(RTRIM(ISNULL(@Folder, N'')))) - 2), N'!', N'!!'), N'%', N'!%'), N'_', N'!_'), N'[', N'![')
                ELSE N'%' + REPLACE(REPLACE(REPLACE(REPLACE(LTRIM(RTRIM(ISNULL(@Folder, N''))), N'!', N'!!'), N'%', N'!%'), N'_', N'!_'), N'[', N'![') + N'%' END AS Pattern
)
SELECT TOP (5000)
    m.Device, s.Name AS ShareName, s.Path, s.Description,
    CASE WHEN s.IsWindows = 1 THEN N'Windows'' own'
         WHEN s.Path LIKE N'[A-Z]:\' THEN N'Whole drive'
         WHEN s.Name LIKE N'%$' THEN N'Hidden share'
         ELSE N'Shared folder' END AS Kind,
    NULLIF(LTRIM(RTRIM(u.TopConsoleUser0)), N'') AS TopUser, s.TimeStamp AS Inventoried
FROM #Shares AS s
INNER JOIN #Members AS m ON m.ResourceID = s.ResourceID
LEFT JOIN #Usage AS u ON u.ResourceID = s.ResourceID
CROSS JOIN pat
WHERE (s.IsWindows = 0 OR @Show = N'All')
  AND (ISNULL(@Show, N'Made') <> N'Drive' OR s.Path LIKE N'[A-Z]:\')
  AND (pat.Typed = N'' OR s.Name LIKE pat.Pattern ESCAPE N'!' OR s.Path LIKE pat.Pattern ESCAPE N'!' OR s.Description LIKE pat.Pattern ESCAPE N'!')
ORDER BY s.IsWindows, CASE WHEN s.Path LIKE N'[A-Z]:\' THEN 0 ELSE 1 END, m.Device, s.Name;

DROP TABLE IF EXISTS #Members, #Shares, #Usage;
