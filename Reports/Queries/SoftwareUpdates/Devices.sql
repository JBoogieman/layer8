/*
Purpose:    One row per valid client device in the collection: required updates missing, deployed updates
            missing, last scan time and result, and whether a restart is pending. Worst first: no scan data,
            then most deployed updates missing, then oldest scan.
Parameters: @UserSIDs, @CollID, @Filter (All, MissingDeployed, NoScan), @UpdateID (only devices missing this CI_ID, or blank)
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001', @Filter nvarchar(20) = N'All', @UpdateID nvarchar(20) = N'';
Times:      UpdateScanStatus.LastScanTime is UTC (lab, Dec 14, 2026): shown in the database server's time zone.
Tier:       default (needs ConfigMgr software updates)
Notes:      Missing = V5. Pending restart = CombinedDeviceResources.ClientState other than 0 (the same flags
            the console's Pending Restart column shows).
*/
WITH dev AS (
    SELECT sys.ResourceID, sys.Name0 AS Device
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
           SUM(CASE WHEN ucs.Status = 2 AND ci.IsExpired = 0 THEN 1 ELSE 0 END) AS MissingRequired,
           SUM(CASE WHEN ucs.Status = 2 AND ci.IsDeployed = 1 AND ci.IsExpired = 0 THEN 1 ELSE 0 END) AS MissingDeployed
    FROM dev
    INNER JOIN dbo.fn_rbac_UpdateComplianceStatus(@UserSIDs) AS ucs
        ON ucs.ResourceID = dev.ResourceID
    INNER JOIN dbo.fn_rbac_UpdateCIs(@UserSIDs) AS ci
        ON ci.CI_ID = ucs.CI_ID
    -- Expired updates count as scan data but never as missing, as in Tiles.sql, so the two never disagree.
    WHERE ci.CIType_ID IN (1, 8)
    GROUP BY ucs.ResourceID
)
SELECT
    dev.Device,
    CASE WHEN upd.ResourceID IS NULL THEN N'No scan data'
         WHEN upd.MissingDeployed > 0 THEN N'Missing deployed updates'
         WHEN upd.MissingRequired > 0 THEN N'Missing updates not deployed'
         ELSE N'Patched' END AS UpdateState,
    upd.MissingRequired,
    upd.MissingDeployed,
    DATEADD(MINUTE, DATEDIFF(MINUTE, GETUTCDATE(), GETDATE()), uss.LastScanTime) AS LastScan,
    CASE WHEN uss.LastErrorCode IS NULL OR uss.LastErrorCode = 0 THEN N''
         ELSE CONVERT(nvarchar(10), CAST(uss.LastErrorCode AS varbinary(4)), 1) END AS ScanError,
    CASE WHEN cdr.ClientState IS NULL THEN N''
         WHEN cdr.ClientState = 0 THEN N'No' ELSE N'Yes' END AS PendingRestart,
    ISNULL((SELECT MAX(loc.DisplayName) FROM dbo.fn_rbac_LocalizedCIProperties_SiteLoc(@UserSIDs) AS loc WHERE loc.CI_ID = TRY_CAST(@UpdateID AS int)),
           N'Update ' + NULLIF(@UpdateID, N'')) AS PickedUpdate
FROM dev
LEFT JOIN upd
    ON upd.ResourceID = dev.ResourceID
LEFT JOIN dbo.fn_rbac_UpdateScanStatus(@UserSIDs) AS uss
    ON uss.ResourceID = dev.ResourceID
LEFT JOIN dbo.fn_rbac_CombinedDeviceResources(@UserSIDs) AS cdr
    ON cdr.MachineID = dev.ResourceID
WHERE (@Filter = N'All'
    OR (@Filter = N'MissingDeployed' AND upd.MissingDeployed > 0)
    OR (@Filter = N'NoScan' AND upd.ResourceID IS NULL))
  AND (ISNULL(@UpdateID, N'') = N'' OR EXISTS (
        SELECT 1 FROM dbo.fn_rbac_UpdateComplianceStatus(@UserSIDs) AS one
        WHERE one.ResourceID = dev.ResourceID AND one.CI_ID = TRY_CAST(@UpdateID AS int) AND one.Status = 2))
ORDER BY
    CASE WHEN upd.ResourceID IS NULL THEN 0 ELSE 1 END,
    upd.MissingDeployed DESC,
    upd.MissingRequired DESC,
    uss.LastScanTime,
    dev.Device
OPTION (RECOMPILE)
