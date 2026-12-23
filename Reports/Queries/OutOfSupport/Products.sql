/*
Purpose:    Microsoft products on the valid client devices in the collection with the date support ends, one row per
            product: out of support first, then ending within @Days, then the rest. Always one Totals row for the tiles.
Parameters: @UserSIDs, @CollID, @Days (text; "ending soon" window, 365 if blank)
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001', @Days nvarchar(5) = N'365';
Times:      Support dates are dates; compared with the database server's date.
Tier:       default (Windows and the ConfigMgr client need no setup)
Notes:      The dates come from the site's own copy of Microsoft's lifecycle list (kept current by the service connection point);
            the end date is extended support where there is one, else mainstream. The site finds Office and SQL Server only
            with Asset Intelligence's Installed Software class, off by default, so this also matches them by program name.
            Windows not listed: the site's list has no entry for the version (lab, Dec 22, 2026: Windows 11 26H2).
Speed:      Members first; the lifecycle views are read once for members only, then everything joins temp tables.
*/
SET NOCOUNT ON;
DROP TABLE IF EXISTS #Members, #Groups, #Det, #Arp, #Rows;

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

WITH Totals AS (
    SELECT (SELECT COUNT(*) FROM #Members) AS AllDevices,
           (SELECT COUNT(DISTINCT r.ResourceID) FROM #Rows AS r) AS WithData,
           (SELECT COUNT(DISTINCT r.ResourceID) FROM #Rows AS r WHERE r.StatusNo = 0) AS DevicesOut,
           (SELECT COUNT(DISTINCT r.ResourceID) FROM #Rows AS r WHERE r.StatusNo = 1) AS DevicesSoon,
           (SELECT COUNT(*) FROM #Members AS m WHERE NOT EXISTS (
                SELECT 1 FROM #Rows AS r WHERE r.ResourceID = m.ResourceID AND r.Category IN (N'WinClient', N'WinServer'))) AS WindowsNotListed
)
SELECT N'Totals' AS Section, NULL AS Product, NULL AS Category, NULL AS EndDate, NULL AS DaysLeft, 0 AS StatusNo, NULL AS Status, NULL AS Devices,
       t.AllDevices,
       CASE WHEN t.WithData = 0 THEN NULL ELSE t.DevicesOut END AS DevicesOut,
       CASE WHEN t.WithData = 0 THEN NULL ELSE t.DevicesSoon END AS DevicesSoon,
       t.WindowsNotListed
FROM Totals AS t
UNION ALL
SELECT N'Product', r.GroupName,
       CASE MAX(r.Category) WHEN N'WinClient' THEN N'Windows' WHEN N'WinServer' THEN N'Windows Server' WHEN N'Database' THEN N'SQL Server' WHEN N'ConfigMgr' THEN N'ConfigMgr client' ELSE MAX(r.Category) END,
       MAX(r.EndDate), DATEDIFF(DAY, CAST(GETDATE() AS date), MAX(r.EndDate)), MAX(r.StatusNo),
       CASE MAX(r.StatusNo) WHEN 0 THEN N'Out of support' WHEN 1 THEN N'Ending soon' WHEN 2 THEN N'Supported' ELSE N'No date' END,
       COUNT(*), NULL, NULL, NULL, NULL
FROM #Rows AS r
GROUP BY r.GroupName
ORDER BY StatusNo, EndDate, Product;

DROP TABLE IF EXISTS #Members, #Groups, #Det, #Arp, #Rows;
