/*
Purpose:    Valid client devices in the collection by operating system and build, most first.
Parameters: @UserSIDs, @CollID
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001';
Times:      none
Tier:       default
Notes:      Caption comes from hardware inventory, so a device without inventory shows "(no inventory)".
            Build comes from discovery (v_R_System.Build01).
*/
SELECT
    ISNULL(os.Caption0, N'(no inventory)') AS OperatingSystem,
    ISNULL(sys.Build01, N'') AS Build,
    COUNT(*) AS Devices
FROM dbo.fn_rbac_FullCollectionMembership(@UserSIDs) AS fcm
INNER JOIN dbo.fn_rbac_R_System(@UserSIDs) AS sys
    ON sys.ResourceID = fcm.ResourceID
LEFT JOIN dbo.fn_rbac_GS_OPERATING_SYSTEM(@UserSIDs) AS os
    ON os.ResourceID = sys.ResourceID
WHERE fcm.CollectionID = @CollID
  AND sys.Client0 = 1
  AND ISNULL(sys.Obsolete0, 0) = 0
  AND ISNULL(sys.Decommissioned0, 0) = 0
GROUP BY os.Caption0, sys.Build01
ORDER BY Devices DESC, OperatingSystem, Build
