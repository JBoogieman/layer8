/*
Purpose:    Valid client devices in the collection by Windows release, most first: the nine biggest and the rest as one row.
Parameters: @UserSIDs, @CollID
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001';
Times:      none
Tier:       default
Notes:      The Dashboard's chart shows the same rows (_Shared\WindowsLabels.cte.sql). The names come from hardware inventory,
            so a device without inventory counts as "(no inventory)".
*/
WITH
--#include ReleaseNames
,
OsCounts AS (
    SELECT os.Caption0 AS Caption, os.BuildNumber0 AS BuildNumber, COUNT(*) AS Devices
    FROM dbo.fn_rbac_FullCollectionMembership(@UserSIDs) AS fcm
    INNER JOIN dbo.fn_rbac_R_System(@UserSIDs) AS sys
        ON sys.ResourceID = fcm.ResourceID
    LEFT JOIN dbo.fn_rbac_GS_OPERATING_SYSTEM(@UserSIDs) AS os
        ON os.ResourceID = sys.ResourceID
    WHERE fcm.CollectionID = @CollID
      AND sys.Client0 = 1
      AND ISNULL(sys.Obsolete0, 0) = 0
      AND ISNULL(sys.Decommissioned0, 0) = 0
    GROUP BY os.Caption0, os.BuildNumber0
),
--#include WindowsLabels
SELECT w.Label, w.Devices
FROM WindowsLabels AS w
ORDER BY w.Pos
