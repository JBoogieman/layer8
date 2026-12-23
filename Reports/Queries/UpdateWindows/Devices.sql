/*
Purpose:    One row per device in the collection: which maintenance windows decide when it installs updates, and
            whether they work: no window, only windows that are over, windows too short, or fine.
Parameters: @UserSIDs, @CollID, @MinMinutes (text; a window shorter than this counts as too short, 120 if blank), @WindowColl (a collection ID, or blank)
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001', @MinMinutes nvarchar(5) = N'120', @WindowColl nvarchar(8) = N'';
Times:      A window's StartTime is UTC when IsGMT is set, else the device's own local time; compared with
            GETUTCDATE() or GETDATE() to match. Nothing is shown as a time here.
Tier:       default
Notes:      Windows come from every collection the device is in, not only this one. Types: 1 all deployments,
            4 software updates, 5 task sequences. When a device has a software update window, ConfigMgr uses only
            those for updates, and otherwise the all-deployments ones (a client setting can let both count).
            Windows that are turned off don't count. A window that ran once and is over still holds updates back:
            the device waits for a next window that never comes. No window at all means a required update installs,
            and may restart the device, at its deadline. A reader limited to some collections sees only the windows
            on those, so a device can look as if it has none.
Speed:      Windows first (few), then the members' membership of those collections only.
*/
SET NOCOUNT ON;
DROP TABLE IF EXISTS #Windows, #Members, #Hits, #Picked;

SELECT w.CollectionID, w.ServiceWindowID, w.Name, w.Duration, w.ServiceWindowType,
       CASE WHEN w.RecurrenceType = 1
                 AND DATEADD(MINUTE, w.Duration, w.StartTime) < CASE WHEN w.IsGMT = 1 THEN GETUTCDATE() ELSE GETDATE() END
            THEN 1 ELSE 0 END AS IsOver
INTO #Windows
FROM dbo.fn_rbac_ServiceWindow(@UserSIDs) AS w
WHERE w.IsEnabled = 1
  AND w.ServiceWindowType IN (1, 4);

SELECT sys.ResourceID, sys.Name0 AS Device, sys.Operating_System_Name_and0 AS OsName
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

SELECT fcm.ResourceID, fcm.CollectionID
INTO #Hits
FROM dbo.fn_rbac_FullCollectionMembership(@UserSIDs) AS fcm
WHERE fcm.CollectionID IN (SELECT w.CollectionID FROM #Windows AS w)
  AND fcm.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Hits ON #Hits (ResourceID, CollectionID);

-- The windows that count for updates on each device: the software update ones if it has any, else the general ones.
SELECT p.ResourceID, p.Name, p.Duration, p.IsOver, p.ServiceWindowType
INTO #Picked
FROM (
    SELECT h.ResourceID, w.Name, w.Duration, w.IsOver, w.ServiceWindowType,
           MAX(w.ServiceWindowType) OVER (PARTITION BY h.ResourceID) AS UseType
    FROM #Hits AS h
    INNER JOIN #Windows AS w ON w.CollectionID = h.CollectionID
) AS p
WHERE p.ServiceWindowType = p.UseType;
CREATE CLUSTERED INDEX IX_Picked ON #Picked (ResourceID);

WITH Per_device AS (
    SELECT p.ResourceID,
           COUNT(*) AS Windows,
           SUM(CASE WHEN p.IsOver = 0 THEN 1 ELSE 0 END) AS Coming,
           MAX(CASE WHEN p.IsOver = 0 THEN p.Duration END) AS LongestMinutes,
           MAX(p.ServiceWindowType) AS UseType,
           STRING_AGG(CAST(p.Name + CASE WHEN p.IsOver = 1 THEN N' (over)' ELSE N'' END AS nvarchar(max)), N'; ') WITHIN GROUP (ORDER BY p.IsOver, p.Name) AS Names
    FROM #Picked AS p
    GROUP BY p.ResourceID
),
Judged AS (
    SELECT m.ResourceID, m.Device, m.OsName, ISNULL(p.Windows, 0) AS Windows, p.LongestMinutes, p.UseType, p.Names,
           CASE
               WHEN p.ResourceID IS NULL            THEN N'No window'
               WHEN p.Coming = 0                    THEN N'All over'
               WHEN p.LongestMinutes < d.MinMinutes THEN N'Too short'
               ELSE N'OK'
           END AS Status
    FROM #Members AS m
    CROSS JOIN (SELECT ISNULL(NULLIF(TRY_CAST(@MinMinutes AS int), 0), 120) AS MinMinutes) AS d
    LEFT JOIN Per_device AS p ON p.ResourceID = m.ResourceID
)
SELECT
    j.Device,
    CASE WHEN j.OsName LIKE N'%Server%' THEN N'Server' ELSE N'Workstation' END AS Kind,
    j.Status,
    CASE j.Status
        WHEN N'No window' THEN N'Installs, and may restart, at the deadline'
        WHEN N'All over'  THEN N'Waits for a window that never comes'
        WHEN N'Too short' THEN N'An update may never fit its longest window'
        ELSE N'' END AS Means,
    j.Windows,
    CAST(j.LongestMinutes / 60.0 AS decimal(9, 1)) AS LongestHours,
    CASE j.UseType WHEN 4 THEN N'Software updates' WHEN 1 THEN N'All deployments' ELSE N'' END AS WindowType,
    CASE WHEN LEN(j.Names) > 300 THEN LEFT(j.Names, 297) + N'...' ELSE j.Names END AS Names,
    CASE WHEN j.Status = N'No window' THEN 1 ELSE 0 END AS IsNone,
    CASE WHEN j.Status = N'All over' THEN 1 ELSE 0 END AS IsOver,
    CASE WHEN j.Status = N'Too short' THEN 1 ELSE 0 END AS IsShort,
    CASE WHEN j.Status = N'OK' THEN 1 ELSE 0 END AS IsOk,
    -- In the collection whose window was clicked (that window may be one that doesn't count for updates).
    CASE WHEN EXISTS (SELECT 1 FROM dbo.fn_rbac_FullCollectionMembership(@UserSIDs) AS w WHERE w.CollectionID = @WindowColl AND w.ResourceID = j.ResourceID) THEN 1 ELSE 0 END AS InWindowColl
FROM Judged AS j
ORDER BY CASE j.Status WHEN N'All over' THEN 0 WHEN N'Too short' THEN 1 WHEN N'No window' THEN 2 ELSE 3 END, j.Device;

DROP TABLE IF EXISTS #Windows, #Members, #Hits, #Picked;
