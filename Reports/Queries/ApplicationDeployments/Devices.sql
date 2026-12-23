/*
Purpose:    One row per device (and user, for user-targeted deployments) in the picked deployment: its
            state, deployment type, error code with plain words for the common ones, and when the state
            was last set. Failed first, then in progress, requirements not met, unknown, installed.
Parameters: @UserSIDs, @AssignmentID, @Filter (All, Failed, NotInstalled, InProgress, NotMet, Unknown)
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @AssignmentID nvarchar(20) = N'16777217', @Filter nvarchar(20) = N'All';
Times:      none shown. AppDeploymentAssetDetails.StartTime is the deployment's start, the same on every device
            (lab, Dec 14, 2026), not when the device's state changed, so the report leaves it out.
Tier:       default
Notes:      Error codes are stored as numbers; an installer's own exit code (under 65536, such as 1603) shows as it is, the
            rest as 0x hex (as in the client's AppEnforce.log). Words only for codes Microsoft documents; any other code
            shows as it is. NotInstalled = anything but installed.
*/
WITH ad AS (
    SELECT ad.MachineID, ad.MachineName, ad.UserName, ad.DTName, ad.AppStatusType
    FROM dbo.fn_rbac_AppDeploymentAssetDetails(1033, @UserSIDs) AS ad
    WHERE ad.AssignmentID = TRY_CAST(@AssignmentID AS int)
),
err AS (
    SELECT e.MachineID, ISNULL(e.UserName, N'') AS UserName, MAX(e.ErrorCode & CAST(4294967295 AS bigint)) AS Code
    FROM dbo.fn_rbac_AppDeploymentErrorAssetDetails(1033, @UserSIDs) AS e
    WHERE e.AssignmentID = TRY_CAST(@AssignmentID AS int)
    GROUP BY e.MachineID, ISNULL(e.UserName, N'')
),
--#include AppErrorWords
SELECT
    ad.MachineName AS Device,
    ISNULL(ad.UserName, N'') AS UserName,
    CASE ad.AppStatusType WHEN 1 THEN N'Installed' WHEN 2 THEN N'In progress' WHEN 3 THEN N'Requirements not met'
                          WHEN 5 THEN N'Failed' ELSE N'Unknown' END AS State,
    ISNULL(ad.DTName, N'') AS DeploymentType,
    CASE WHEN err.Code IS NULL OR err.Code = 0 OR ad.AppStatusType <> 5 THEN N''
         WHEN err.Code < 65536 THEN CAST(err.Code AS nvarchar(10))
         ELSE N'0x' + RIGHT(CONVERT(nvarchar(18), CAST(err.Code AS binary(8)), 1), 8) END AS ErrorCode,
    CASE WHEN ad.AppStatusType = 5 THEN ISNULL(AppErrorWords.Words, N'') ELSE N'' END AS WhatItMeans
FROM ad
LEFT JOIN err
    ON err.MachineID = ad.MachineID
   AND err.UserName = ISNULL(ad.UserName, N'')
LEFT JOIN AppErrorWords
    ON AppErrorWords.Code = err.Code
WHERE @Filter = N'All'
   OR (@Filter = N'Failed' AND ad.AppStatusType = 5)
   OR (@Filter = N'NotInstalled' AND ISNULL(ad.AppStatusType, 0) <> 1)
   OR (@Filter = N'InProgress' AND ad.AppStatusType = 2)
   OR (@Filter = N'NotMet' AND ad.AppStatusType = 3)
   OR (@Filter = N'Unknown' AND ISNULL(ad.AppStatusType, 0) NOT IN (1, 2, 3, 5))
ORDER BY
    CASE ad.AppStatusType WHEN 5 THEN 0 WHEN 2 THEN 1 WHEN 3 THEN 2 WHEN 1 THEN 4 ELSE 3 END,
    ad.MachineName,
    ad.UserName
OPTION (RECOMPILE)
