/*
Purpose:    The 50 updates missing on the most valid client devices in the collection: title, KB, severity,
            release date, how many devices need it, and whether it is deployed.
Parameters: @UserSIDs, @CollID
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001';
Times:      UpdateCIs.DatePosted is Microsoft's release date (a date; the time part means nothing).
Tier:       default (needs ConfigMgr software updates)
Notes:      Missing = Status 2 (required), not expired, CIType_ID 1 or 8 (V5). Titles in the site's own
            language from LocalizedCIProperties_SiteLoc. Severity: 10 critical, 8 important, 6 moderate,
            2 low, 0 or NULL none.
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
miss AS (
    SELECT ucs.CI_ID, COUNT(*) AS Devices
    FROM dev
    INNER JOIN dbo.fn_rbac_UpdateComplianceStatus(@UserSIDs) AS ucs
        ON ucs.ResourceID = dev.ResourceID
    WHERE ucs.Status = 2
    GROUP BY ucs.CI_ID
)
SELECT TOP (50)
    ISNULL(loc.DisplayName, CONCAT(N'Update ', ci.CI_ID)) AS UpdateTitle,
    CASE WHEN ci.ArticleID IS NULL OR ci.ArticleID = N'' THEN N'' ELSE CONCAT(N'KB', ci.ArticleID) END AS KB,
    CASE ci.Severity WHEN 10 THEN N'Critical' WHEN 8 THEN N'Important' WHEN 6 THEN N'Moderate' WHEN 2 THEN N'Low' ELSE N'' END AS Severity,
    ci.DatePosted AS Released,
    miss.Devices,
    miss.CI_ID AS UpdateID,
    CASE WHEN ci.IsDeployed = 1 THEN N'Yes' ELSE N'No' END AS Deployed
FROM miss
INNER JOIN dbo.fn_rbac_UpdateCIs(@UserSIDs) AS ci
    ON ci.CI_ID = miss.CI_ID
LEFT JOIN dbo.fn_rbac_LocalizedCIProperties_SiteLoc(@UserSIDs) AS loc
    ON loc.CI_ID = ci.CI_ID
WHERE ci.CIType_ID IN (1, 8)
  AND ci.IsExpired = 0
ORDER BY miss.Devices DESC, ci.IsDeployed DESC, ISNULL(ci.Severity, 0) DESC, ci.DatePosted
