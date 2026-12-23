/*
Purpose:    One row per valid client device in the collection with a key service off, most first, at most 5,000.
            @Filter picks one service.
Parameters: @UserSIDs, @CollID, @Filter (All, AnySecurity, AnyUpdate, or a service name such as wuauserv), @StartType (Any, Off, Manual)
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001', @Filter nvarchar(20) = N'All', @StartType nvarchar(10) = N'Any';
Times:      InventoryAt = SERVICE.TimeStamp, the site server's local time, shown as is.
Tier:       default
Notes:      Same rules as Services.sql.
Speed:      As Services.sql.
*/
SET NOCOUNT ON;
DROP TABLE IF EXISTS #Members, #Svc, #Usage;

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

SELECT x.ResourceID, x.Name0 AS Name, x.StartMode0 AS StartMode, x.TimeStamp
INTO #Svc
FROM dbo.fn_rbac_GS_SERVICE(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
  -- Not a plain IN: with that, SQL Server looks devices up one by one for a limited admin and takes 17 s at 24,500 devices instead of 3.
  AND CHARINDEX(N'|' + LOWER(x.Name0) COLLATE Latin1_General_BIN2 + N'|',
      N'|ccmexec|winmgmt|gpsvc|schedule|mpssvc|windefend|eventlog|cryptsvc|wuauserv'
    + N'|usosvc|bits|trustedinstaller|msiserver|w32time|dnscache|lanmanworkstation|netlogon|') > 0
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Svc ON #Svc (ResourceID);

SELECT x.ResourceID, x.TopConsoleUser0
INTO #Usage
FROM dbo.fn_rbac_GS_SYSTEM_CONSOLE_USAGE(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Usage ON #Usage (ResourceID);

WITH
--#include KeyServices
,
Found AS (
    SELECT s.ResourceID, ks.Name, ks.Label, ks.Area, ks.Breaks, s.StartMode, s.TimeStamp
    FROM #Svc AS s
    INNER JOIN KeyServices AS ks ON ks.Name = s.Name
    WHERE s.StartMode LIKE N'Disab%' OR (ks.NeedsAuto = 1 AND s.StartMode = N'Manual')
),
Per_device AS (
    SELECT f.ResourceID, COUNT(*) AS Findings, MAX(f.TimeStamp) AS InventoryAt,
           STRING_AGG(f.Label + CASE f.StartMode WHEN N'Manual' THEN N' (Manual)' ELSE N'' END, N', ') WITHIN GROUP (ORDER BY f.Area, f.Label) AS ServicesOff,
           MAX(CASE WHEN (@Filter = N'All' OR f.Name = @Filter OR (@Filter = N'AnySecurity' AND f.Area = N'Security') OR (@Filter = N'AnyUpdate' AND f.Area = N'Updates'))
                     AND (@StartType NOT IN (N'Off', N'Manual') OR (@StartType = N'Manual' AND f.StartMode = N'Manual') OR (@StartType = N'Off' AND f.StartMode <> N'Manual'))
                    THEN 1 ELSE 0 END) AS HasPicked
    FROM Found AS f
    GROUP BY f.ResourceID
)
SELECT TOP (5000) m.Device, p.Findings, p.ServicesOff, p.InventoryAt, NULLIF(LTRIM(RTRIM(u.TopConsoleUser0)), N'') AS TopUser
FROM Per_device AS p
INNER JOIN #Members AS m ON m.ResourceID = p.ResourceID
LEFT JOIN #Usage AS u ON u.ResourceID = p.ResourceID
WHERE p.HasPicked = 1
ORDER BY p.Findings DESC, m.Device;

DROP TABLE IF EXISTS #Members, #Svc, #Usage;
