/*
Purpose:    Valid client devices in the collection by client status: active, inactive, no health data yet.
Parameters: @UserSIDs, @CollID
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001';
Times:      none
Tier:       default
Notes:      Same meaning as Fleet at a glance's Summary (V1, V2). Always three rows, zeros included.
*/
WITH dev AS (
    SELECT CASE WHEN ch.ResourceID IS NULL THEN 3 WHEN ch.ClientActiveStatus = 1 THEN 1 ELSE 2 END AS StatusOrder
    FROM dbo.fn_rbac_FullCollectionMembership(@UserSIDs) AS fcm
    INNER JOIN dbo.fn_rbac_R_System(@UserSIDs) AS sys
        ON sys.ResourceID = fcm.ResourceID
    LEFT JOIN dbo.fn_rbac_CH_ClientSummary(@UserSIDs) AS ch
        ON ch.ResourceID = sys.ResourceID
    WHERE fcm.CollectionID = @CollID
      AND sys.Client0 = 1
      AND ISNULL(sys.Obsolete0, 0) = 0
      AND ISNULL(sys.Decommissioned0, 0) = 0
)
SELECT s.Status, COUNT(dev.StatusOrder) AS Devices
FROM (VALUES (1, N'Active'), (2, N'Inactive'), (3, N'No health data')) AS s (StatusOrder, Status)
LEFT JOIN dev
    ON dev.StatusOrder = s.StatusOrder
GROUP BY s.StatusOrder, s.Status
ORDER BY s.StatusOrder
