/*
Purpose:    One row per device (and user, for user-targeted deployments) in the picked deployment: its
            state, deployment type, error code with plain words for the common ones, and when the state
            was last set. Failed first, then in progress, requirements not met, unknown, installed.
Parameters: @UserSIDs, @AssignmentID, @Filter (All, Failed, NotInstalled)
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @AssignmentID nvarchar(20) = N'16777217', @Filter nvarchar(20) = N'All';
Times:      none shown. AppDeploymentAssetDetails.StartTime is the deployment's start, the same on every device
            (lab, Dec 14, 2026), not when the device's state changed, so the report leaves it out.
Tier:       default
Notes:      Error codes are stored as numbers; shown as 0x hex (as in the client's AppEnforce.log). Words
            only for codes Microsoft documents; any other code shows as it is. NotInstalled = anything
            but installed.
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
words AS (
    SELECT Code, Words FROM (VALUES
        (CAST(2278556452 AS bigint), N'Installed, but the detection method did not find the app afterwards.'),
        (CAST(2278556453 AS bigint), N'Uninstalled, but the detection method still finds the app.'),
        (CAST(2278557191 AS bigint), N'Content not found: the app''s content is not on a distribution point the device can use.'),
        (CAST(2278560006 AS bigint), N'The install command line or program file is wrong or missing.'),
        (CAST(2147944003 AS bigint), N'The installer failed (MSI error 1603).'),
        (CAST(2147944018 AS bigint), N'Another installation was already running (MSI error 1618).'),
        (CAST(2147942402 AS bigint), N'A file the installer needs was not found.'),
        (CAST(2147942405 AS bigint), N'Access denied.'),
        (CAST(2147943623 AS bigint), N'The installation was cancelled.')
    ) AS w (Code, Words)
)
SELECT
    ad.MachineName AS Device,
    ISNULL(ad.UserName, N'') AS UserName,
    CASE ad.AppStatusType WHEN 1 THEN N'Installed' WHEN 2 THEN N'In progress' WHEN 3 THEN N'Requirements not met'
                          WHEN 5 THEN N'Failed' ELSE N'Unknown' END AS State,
    ISNULL(ad.DTName, N'') AS DeploymentType,
    CASE WHEN err.Code IS NULL OR err.Code = 0 OR ad.AppStatusType <> 5 THEN N''
         ELSE N'0x' + RIGHT(CONVERT(nvarchar(18), CAST(err.Code AS binary(8)), 1), 8) END AS ErrorCode,
    CASE WHEN ad.AppStatusType = 5 THEN ISNULL(words.Words, N'') ELSE N'' END AS WhatItMeans
FROM ad
LEFT JOIN err
    ON err.MachineID = ad.MachineID
   AND err.UserName = ISNULL(ad.UserName, N'')
LEFT JOIN words
    ON words.Code = err.Code
WHERE @Filter = N'All'
   OR (@Filter = N'Failed' AND ad.AppStatusType = 5)
   OR (@Filter = N'NotInstalled' AND ISNULL(ad.AppStatusType, 0) <> 1)
ORDER BY
    CASE ad.AppStatusType WHEN 5 THEN 0 WHEN 2 THEN 1 WHEN 3 THEN 2 WHEN 1 THEN 4 ELSE 3 END,
    ad.MachineName,
    ad.UserName
OPTION (RECOMPILE)
