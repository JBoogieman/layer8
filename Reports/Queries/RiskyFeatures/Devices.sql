/*
Purpose:    One row per valid client device in the collection with a risky Windows feature turned on (or the one picked
            in @Filter), highest risk and most findings first, at most 5,000.
Parameters: @UserSIDs, @CollID, @Filter (All, HighRisk, or a feature key from RiskyFeatures.cte.sql)
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001', @Filter nvarchar(20) = N'All';
Times:      InventoryAt = OPTIONAL_FEATURE.TimeStamp, the site server's local time, shown as is.
Tier:       default
Notes:      Same rules as Features.sql.
Speed:      As Features.sql.
*/
SET NOCOUNT ON;
DROP TABLE IF EXISTS #Members, #OS, #On, #Usage;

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

SELECT x.ResourceID, x.TopConsoleUser0
INTO #Usage
FROM dbo.fn_rbac_GS_SYSTEM_CONSOLE_USAGE(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Usage ON #Usage (ResourceID);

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
),
Per_device AS (
    SELECT f.ResourceID, COUNT(*) AS Findings, MIN(f.Severity) AS Severity, MAX(f.InventoryAt) AS InventoryAt,
           STRING_AGG(fw.Label, N', ') WITHIN GROUP (ORDER BY f.Severity, fw.Label) AS Features,
           MAX(CASE WHEN f.FeatureKey = @Filter THEN 1 ELSE 0 END) AS HasPicked
    FROM Found AS f
    INNER JOIN FeatureWords AS fw ON fw.FeatureKey = f.FeatureKey
    GROUP BY f.ResourceID
)
SELECT TOP (5000)
    m.Device,
    CASE p.Severity WHEN 1 THEN N'High' WHEN 2 THEN N'Medium' ELSE N'Low' END AS Risk,
    p.Findings, p.Features, p.InventoryAt,
    CASE WHEN os.IsServer = 1 THEN N'Server' ELSE N'Workstation' END AS Kind,
    NULLIF(LTRIM(RTRIM(u.TopConsoleUser0)), N'') AS TopUser
FROM Per_device AS p
INNER JOIN #Members AS m ON m.ResourceID = p.ResourceID
LEFT JOIN #OS AS os ON os.ResourceID = p.ResourceID
LEFT JOIN #Usage AS u ON u.ResourceID = p.ResourceID
WHERE @Filter = N'All' OR p.HasPicked = 1 OR (@Filter = N'HighRisk' AND p.Severity = 1)
ORDER BY p.Severity, p.Findings DESC, m.Device;

DROP TABLE IF EXISTS #Members, #OS, #On, #Usage;
