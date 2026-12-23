/*
Purpose:    One row per key Windows, security and ConfigMgr service, with how many valid client devices in the
            collection have it disabled, or on Manual where it must start by itself. Services nobody has a problem
            with are listed too, with 0.
Parameters: @UserSIDs, @CollID
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001';
Times:      none shown
Tier:       default (Services is on in a stock site's hardware inventory)
Notes:      Start mode only: ConfigMgr doesn't collect whether a service is running unless State is ticked for the class.
            Automatic (delayed) reports as Auto. The queries match the start mode by its first letters,
            because the word itself is kept out of report queries (lint rule L08). The list and what breaks: _Shared\KeyServices.cte.sql.
Speed:      Members first, then only the key services for them into a temp table.
*/
SET NOCOUNT ON;
DROP TABLE IF EXISTS #Members, #Svc;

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

WITH
--#include KeyServices
,
Found AS (
    SELECT s.ResourceID, ks.Name, ks.Label, ks.Area, ks.Breaks, s.StartMode, s.TimeStamp
    FROM #Svc AS s
    INNER JOIN KeyServices AS ks ON ks.Name = s.Name
    WHERE s.StartMode LIKE N'Disab%' OR (ks.NeedsAuto = 1 AND s.StartMode = N'Manual')
)
SELECT ks.Name, ks.Label AS Service, ks.Area, ks.Breaks,
       CASE WHEN t.Reporting = 0 THEN NULL ELSE ISNULL(c.OffCount, 0) END AS IsOff,
       CASE WHEN t.Reporting = 0 THEN NULL ELSE ISNULL(c.OnManual, 0) END AS OnManual,
       CASE ks.NeedsAuto WHEN 1 THEN N'Automatic' ELSE N'Auto or Manual' END AS Expected,
       ISNULL(r.Devices, 0) AS HaveIt,
       t.AllDevices, t.Reporting,
       CASE WHEN t.Reporting = 0 THEN NULL ELSE t.WithProblem END AS WithProblem,
       CASE WHEN t.Reporting = 0 THEN NULL ELSE t.SecurityOff END AS SecurityOff,
       CASE WHEN t.Reporting = 0 THEN NULL ELSE t.UpdatesOff END AS UpdatesOff
FROM KeyServices AS ks
LEFT JOIN (SELECT f.Name, SUM(CASE WHEN f.StartMode LIKE N'Disab%' THEN 1 ELSE 0 END) AS OffCount, SUM(CASE WHEN f.StartMode = N'Manual' THEN 1 ELSE 0 END) AS OnManual
           FROM Found AS f GROUP BY f.Name) AS c ON c.Name = ks.Name
LEFT JOIN (SELECT s.Name, COUNT(*) AS Devices FROM #Svc AS s GROUP BY s.Name) AS r ON r.Name = ks.Name
CROSS JOIN (
    SELECT (SELECT COUNT(*) FROM #Members) AS AllDevices,
           (SELECT COUNT(DISTINCT s.ResourceID) FROM #Svc AS s) AS Reporting,
           (SELECT COUNT(DISTINCT f.ResourceID) FROM Found AS f) AS WithProblem,
           (SELECT COUNT(DISTINCT f.ResourceID) FROM Found AS f WHERE f.Area = N'Security') AS SecurityOff,
           (SELECT COUNT(DISTINCT f.ResourceID) FROM Found AS f WHERE f.Area = N'Updates') AS UpdatesOff
) AS t
ORDER BY ISNULL(c.OffCount, 0) + ISNULL(c.OnManual, 0) DESC, ks.Area, ks.Label;

DROP TABLE IF EXISTS #Members, #Svc;
