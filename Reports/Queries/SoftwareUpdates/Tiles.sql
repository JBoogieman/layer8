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
*/
WITH dev AS (
    SELECT sys.ResourceID
    FROM dbo.fn_rbac_FullCollectionMembership(@UserSIDs) AS fcm
    INNER JOIN dbo.fn_rbac_R_System(@UserSIDs) AS sys
        ON sys.ResourceID = fcm.ResourceID
    WHERE fcm.CollectionID = @CollID
      AND sys.Client0 = 1
      AND ISNULL(sys.Obsolete0, 0) = 0
      AND ISNULL(sys.Decommissioned0, 0) = 0
),
upd AS (
    SELECT ucs.ResourceID,
           SUM(CASE WHEN ucs.Status = 2 AND ci.IsDeployed = 1 AND ci.IsExpired = 0 THEN 1 ELSE 0 END) AS MissingDeployed
    FROM dev
    INNER JOIN dbo.fn_rbac_UpdateComplianceStatus(@UserSIDs) AS ucs
        ON ucs.ResourceID = dev.ResourceID
    INNER JOIN dbo.fn_rbac_UpdateCIs(@UserSIDs) AS ci
        ON ci.CI_ID = ucs.CI_ID
    WHERE ci.CIType_ID IN (1, 8)
    GROUP BY ucs.ResourceID
)
SELECT
    COUNT(*) AS Devices,
    CAST(100.0 * SUM(CASE WHEN upd.MissingDeployed = 0 THEN 1 ELSE 0 END)
         / NULLIF(COUNT(upd.ResourceID), 0) AS decimal(5, 1)) AS PatchPercent,
    COUNT(upd.ResourceID) AS PatchReporting,
    SUM(CASE WHEN upd.MissingDeployed > 0 THEN 1 ELSE 0 END) AS MissingDeployedDevices,
    SUM(CASE WHEN upd.ResourceID IS NULL THEN 1 ELSE 0 END) AS NoScanData,
    DATEADD(MINUTE, DATEDIFF(MINUTE, GETUTCDATE(), GETDATE()), MIN(uss.LastScanTime)) AS OldestScan
FROM dev
LEFT JOIN upd
    ON upd.ResourceID = dev.ResourceID
LEFT JOIN dbo.fn_rbac_UpdateScanStatus(@UserSIDs) AS uss
    ON uss.ResourceID = dev.ResourceID
