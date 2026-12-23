/*
Purpose:    One row per risky Windows feature the report checks, with how many valid client devices in the collection
            have it turned on, worst first. Features nobody has are listed too, with 0: checked and clean.
Parameters: @UserSIDs, @CollID
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001';
Times:      none shown
Tier:       default (the Optional Feature class is on in a stock site's hardware inventory)
Notes:      InstallState0 1 = on, 2 = off, 3 = not there (lab, Dec 22, 2026). Devices reporting = with at least one feature on;
            every Windows has some. Which features and why: _Shared\RiskyFeatures.cte.sql.
Speed:      Members first, then only the features that are on, for those members, into a temp table.
*/
SET NOCOUNT ON;
DROP TABLE IF EXISTS #Members, #OS, #On;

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

SELECT x.ResourceID, MAX(CASE WHEN x.Caption0 LIKE N'%Server%' THEN 1 ELSE 0 END) AS IsServer
INTO #OS
FROM dbo.fn_rbac_GS_OPERATING_SYSTEM(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
GROUP BY x.ResourceID
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_OS ON #OS (ResourceID);

SELECT x.ResourceID, x.Name0 AS Name, x.TimeStamp
INTO #On
FROM dbo.fn_rbac_GS_OPTIONAL_FEATURE(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
  AND x.InstallState0 = 1
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_On ON #On (ResourceID);

WITH
--#include RiskyFeatures
,
Found AS (
    -- One row per device and risky thing: SMB 1.0 is several Windows features but one finding.
    SELECT o.ResourceID, rf.FeatureKey, MIN(rf.Severity) AS Severity, MAX(o.TimeStamp) AS InventoryAt
    FROM #On AS o
    INNER JOIN RiskyFeatures AS rf ON rf.Name = o.Name
    LEFT JOIN #OS AS os ON os.ResourceID = o.ResourceID
    WHERE rf.WorkstationOnly = 0 OR ISNULL(os.IsServer, 0) = 0
    GROUP BY o.ResourceID, rf.FeatureKey
)
SELECT
    fw.FeatureKey, fw.Label AS Feature, fw.Why, fw.Fix, k.Severity,
    CASE k.Severity WHEN 1 THEN N'High' WHEN 2 THEN N'Medium' ELSE N'Low' END AS Risk,
    CASE WHEN t.Reporting = 0 THEN NULL ELSE ISNULL(c.Devices, 0) END AS Devices,
    CAST(ISNULL(c.Devices, 0) * 1.0 / NULLIF(t.Reporting, 0) AS decimal(5, 3)) AS Share,
    t.AllDevices, t.Reporting,
    CASE WHEN t.Reporting = 0 THEN NULL ELSE t.AnyRisk END AS AnyRisk,
    CASE WHEN t.Reporting = 0 THEN NULL ELSE t.HighRisk END AS HighRisk
FROM FeatureWords AS fw
INNER JOIN (SELECT rf.FeatureKey, MIN(rf.Severity) AS Severity FROM RiskyFeatures AS rf GROUP BY rf.FeatureKey) AS k ON k.FeatureKey = fw.FeatureKey
LEFT JOIN (SELECT f.FeatureKey, COUNT(*) AS Devices FROM Found AS f GROUP BY f.FeatureKey) AS c ON c.FeatureKey = fw.FeatureKey
CROSS JOIN (
    SELECT (SELECT COUNT(*) FROM #Members) AS AllDevices,
           (SELECT COUNT(DISTINCT o.ResourceID) FROM #On AS o) AS Reporting,
           (SELECT COUNT(DISTINCT f.ResourceID) FROM Found AS f) AS AnyRisk,
           (SELECT COUNT(DISTINCT f.ResourceID) FROM Found AS f WHERE f.Severity = 1) AS HighRisk
) AS t
ORDER BY CASE WHEN ISNULL(c.Devices, 0) = 0 THEN 1 ELSE 0 END, k.Severity, ISNULL(c.Devices, 0) DESC, fw.Label;

DROP TABLE IF EXISTS #Members, #OS, #On;
