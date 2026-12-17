/*
Purpose:    One row: valid client devices in the collection, how many are active, inactive or have no
            health data yet, and the newest hardware inventory seen.
Parameters: @UserSIDs, @CollID
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001';
Times:      NewestHardwareInventory = WORKSTATION_STATUS.LastHWScan, the site server's local time (lab)
Tier:       default
Notes:      Valid = a client record that isn't obsolete or decommissioned (STYLE.md, rule V1).
            Active/inactive comes from client health; the site's own thresholds decide it (v_CH_Settings).
*/
SELECT
    COUNT(*) AS ValidDevices,
    SUM(CASE WHEN ch.ClientActiveStatus = 1 THEN 1 ELSE 0 END) AS Active,
    SUM(CASE WHEN ch.ResourceID IS NOT NULL AND ISNULL(ch.ClientActiveStatus, 0) <> 1 THEN 1 ELSE 0 END) AS Inactive,
    SUM(CASE WHEN ch.ResourceID IS NULL THEN 1 ELSE 0 END) AS NoHealthData,
    CAST(100.0 * SUM(CASE WHEN ch.ClientActiveStatus = 1 THEN 1 ELSE 0 END)
         / NULLIF(COUNT(*), 0) AS decimal(5, 1)) AS ActivePercent,
    MAX(ws.LastHWScan) AS NewestHardwareInventory
FROM dbo.fn_rbac_FullCollectionMembership(@UserSIDs) AS fcm
INNER JOIN dbo.fn_rbac_R_System(@UserSIDs) AS sys
    ON sys.ResourceID = fcm.ResourceID
LEFT JOIN dbo.fn_rbac_CH_ClientSummary(@UserSIDs) AS ch
    ON ch.ResourceID = sys.ResourceID
LEFT JOIN dbo.fn_rbac_GS_WORKSTATION_STATUS(@UserSIDs) AS ws
    ON ws.ResourceID = sys.ResourceID
WHERE fcm.CollectionID = @CollID
  AND sys.Client0 = 1
  AND ISNULL(sys.Obsolete0, 0) = 0
  AND ISNULL(sys.Decommissioned0, 0) = 0
