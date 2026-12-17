/*
Purpose:    The choices for the report's Target release: first "What Windows offers" (0, the default), then each
            Windows client release in the collection, newest first.
Parameters: @UserSIDs, @CollID
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001';
Times:      none
Tier:       default
Notes:      Servers and LTSC devices are never measured against a target, so their builds aren't offered.
            Values are text (report parameters here are strings); Devices.sql turns them back into a build.
*/
WITH
--#include ReleaseNames
, Builds AS (
    SELECT DISTINCT TRY_CAST(os.BuildNumber0 AS int) AS Build
    FROM dbo.fn_rbac_FullCollectionMembership(@UserSIDs) AS fcm
    INNER JOIN dbo.fn_rbac_R_System(@UserSIDs) AS sys
        ON sys.ResourceID = fcm.ResourceID
    INNER JOIN dbo.fn_rbac_GS_OPERATING_SYSTEM(@UserSIDs) AS os
        ON os.ResourceID = sys.ResourceID
    WHERE fcm.CollectionID = @CollID
      AND sys.Client0 = 1
      AND ISNULL(sys.Obsolete0, 0) = 0
      AND ISNULL(sys.Decommissioned0, 0) = 0
      AND os.Caption0 NOT LIKE N'%Server%'
      AND ISNULL(sys.OSBranch01, 0) <> 2
      AND TRY_CAST(os.BuildNumber0 AS int) IS NOT NULL
)
SELECT Value, Label
FROM (
    SELECT N'0' AS Value, N'What Windows offers (the default)' AS Label, 0 AS Choice, 0 AS Build
    UNION ALL
    SELECT CAST(b.Build AS nvarchar(10)),
           ISNULL((SELECT TOP (1) rn.Release FROM ReleaseNames AS rn WHERE rn.Build = b.Build AND rn.Branch = 0),
                  CASE WHEN b.Build >= 22000 THEN N'Windows 11' ELSE N'Windows 10' END) + N' (build ' + CAST(b.Build AS nvarchar(10)) + N')',
           1, b.Build
    FROM Builds AS b
) AS t
ORDER BY Choice, Build DESC
