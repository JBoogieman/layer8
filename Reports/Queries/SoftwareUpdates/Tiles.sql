/*
Purpose:    One row for the Software updates tiles: valid client devices in the collection, how many have
            update scan data, the patched percent (same rule as the Executive summary), how many miss a
            deployed update, how many have no scan data, and the oldest last scan.
Parameters: @UserSIDs, @CollID
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001';
Times:      UpdateScanStatus.LastScanTime is UTC (lab, Dec 14, 2026): shown in the database server's time zone.
Tier:       default (needs ConfigMgr software updates; where updates come from WSUS alone or Intune there is
            no scan data and PatchPercent is NULL, which the tile shows as "no ConfigMgr update data")
Notes:      Patched = V5 in STYLE.md, so this tile and the Executive summary's never disagree.
Speed:      Built in steps with temp tables (scratch space in tempdb, gone when the report's connection closes).
            As one SELECT, SQL Server kept the plan it made for the first collection that ran: 1.5 seconds on a small collection and 12 on All Systems (25,000 devices)
            when the small one came first (Dec 2026). In steps it is under 2 seconds either way, same figures.
*/
SET NOCOUNT ON;
DROP TABLE IF EXISTS #Members, #CIs, #Upd;

-- 1. The collection's valid clients (V1).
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

-- 2. One temp table per source, members only.
-- Updates (V5): the update CIs that count, then each member's required ones among them.
SELECT ci.CI_ID, CASE WHEN ci.IsDeployed = 1 AND ci.IsExpired = 0 THEN 1 ELSE 0 END AS Counts
INTO #CIs
FROM dbo.fn_rbac_UpdateCIs(@UserSIDs) AS ci
WHERE ci.CIType_ID IN (1, 8);
CREATE CLUSTERED INDEX IX_CIs ON #CIs (CI_ID);

SELECT ucs.ResourceID, SUM(CASE WHEN ucs.Status = 2 AND c.Counts = 1 THEN 1 ELSE 0 END) AS MissingDeployed
INTO #Upd
FROM dbo.fn_rbac_UpdateComplianceStatus(@UserSIDs) AS ucs
INNER JOIN #CIs AS c
    ON c.CI_ID = ucs.CI_ID
WHERE ucs.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
GROUP BY ucs.ResourceID
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Upd ON #Upd (ResourceID);

-- 3. The tiles.
SELECT
    COUNT(*) AS Devices,
    CAST(100.0 * SUM(CASE WHEN upd.MissingDeployed = 0 THEN 1 ELSE 0 END)
         / NULLIF(COUNT(upd.ResourceID), 0) AS decimal(5, 1)) AS PatchPercent,
    COUNT(upd.ResourceID) AS PatchReporting,
    SUM(CASE WHEN upd.MissingDeployed > 0 THEN 1 ELSE 0 END) AS MissingDeployedDevices,
    SUM(CASE WHEN upd.ResourceID IS NULL THEN 1 ELSE 0 END) AS NoScanData,
    DATEADD(MINUTE, DATEDIFF(MINUTE, GETUTCDATE(), GETDATE()), MIN(uss.LastScanTime)) AS OldestScan
FROM #Members AS dev
LEFT JOIN #Upd AS upd
    ON upd.ResourceID = dev.ResourceID
LEFT JOIN dbo.fn_rbac_UpdateScanStatus(@UserSIDs) AS uss
    ON uss.ResourceID = dev.ResourceID
