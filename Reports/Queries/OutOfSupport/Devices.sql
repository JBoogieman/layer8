/*
Purpose:    One row per device and Microsoft product that is out of support or ending within @Days, the longest out of
            support first, at most 5,000. @Program narrows to one product; with it set, supported ones show too.
Parameters: @UserSIDs, @CollID, @Days (text, 365 if blank), @Program (part of a product name, may be blank), @Show (Both, Out or Soon)
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001', @Days nvarchar(5) = N'365', @Program nvarchar(200) = N'', @Show nvarchar(10) = N'Both';
Times:      Support dates as in Products.sql.
Tier:       default
Notes:      Same rules as Products.sql.
Speed:      As Products.sql.
*/
SET NOCOUNT ON;
DROP TABLE IF EXISTS #Members, #Groups, #Det, #Arp, #Rows, #Usage;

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

SELECT g.GroupName, MAX(g.Category) AS Category, MAX(ISNULL(g.ExtendedSupportEndDateAsDate, g.MainstreamSupportEndDateAsDate)) AS EndDate
INTO #Groups
FROM dbo.v_LU_LifecycleProductGroups AS g
GROUP BY g.GroupName;

SELECT DISTINCT d.ResourceID, d.GroupName
INTO #Det
FROM dbo.v_LifecycleDetectedResourceIdsByGroupName AS d
WHERE d.ResourceID IN (SELECT m.ResourceID FROM #Members AS m);

-- Office and SQL Server by program name, for sites whose lifecycle list can't see them.
SELECT DISTINCT a.ResourceID, g.GroupName
INTO #Arp
FROM dbo.fn_rbac_Add_Remove_Programs(@UserSIDs) AS a
INNER JOIN #Groups AS g
    ON (g.Category = N'Office' AND a.DisplayName0 LIKE N'Microsoft Office [A-Z]%' + RIGHT(g.GroupName, 4) + N'%'
        AND a.DisplayName0 NOT LIKE N'%(%' AND a.DisplayName0 NOT LIKE N'%Live Meeting%')
    OR (g.Category = N'Database' AND (a.DisplayName0 = N'Microsoft ' + g.GroupName OR a.DisplayName0 LIKE N'Microsoft ' + g.GroupName + N' (64-bit)'))
WHERE a.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
  AND (a.DisplayName0 LIKE N'Microsoft Office %' OR a.DisplayName0 LIKE N'Microsoft SQL Server 20%')
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));

SELECT d.ResourceID, d.GroupName, g.Category, g.EndDate,
       CASE WHEN g.EndDate IS NULL THEN 3
            WHEN g.EndDate < CAST(GETDATE() AS date) THEN 0
            WHEN g.EndDate < DATEADD(DAY, ISNULL(NULLIF(TRY_CAST(@Days AS int), 0), 365), CAST(GETDATE() AS date)) THEN 1
            ELSE 2 END AS StatusNo
INTO #Rows
FROM (SELECT x.ResourceID, x.GroupName FROM #Det AS x UNION SELECT y.ResourceID, y.GroupName FROM #Arp AS y) AS d
INNER JOIN #Groups AS g ON g.GroupName = d.GroupName;
CREATE CLUSTERED INDEX IX_Rows ON #Rows (ResourceID);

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
)
SELECT TOP (5000)
    m.Device, r.GroupName AS Product,
    CASE r.StatusNo WHEN 0 THEN N'Out of support' WHEN 1 THEN N'Ending soon' WHEN 2 THEN N'Supported' ELSE N'No date' END AS Status,
    r.EndDate, DATEDIFF(DAY, CAST(GETDATE() AS date), r.EndDate) AS DaysLeft,
    NULLIF(LTRIM(RTRIM(u.TopConsoleUser0)), N'') AS TopUser
FROM #Rows AS r
INNER JOIN #Members AS m ON m.ResourceID = r.ResourceID
LEFT JOIN #Usage AS u ON u.ResourceID = r.ResourceID
CROSS JOIN pat
WHERE (pat.Typed = N'' AND r.StatusNo <= 1 AND (ISNULL(@Show, N'Both') = N'Both' OR r.StatusNo = CASE @Show WHEN N'Out' THEN 0 ELSE 1 END))
   OR (pat.Typed <> N'' AND r.GroupName LIKE pat.Pattern ESCAPE N'!')
ORDER BY r.StatusNo, r.EndDate, r.GroupName, m.Device;

DROP TABLE IF EXISTS #Members, #Groups, #Det, #Arp, #Rows, #Usage;
