/*
Purpose:    One row for the Application deployments tiles: devices targeted by the picked deployment, and
            how many are installed, in progress, failed, requirements not met and unknown.
Parameters: @UserSIDs, @AssignmentID
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @AssignmentID nvarchar(20) = N'16777217';
Times:      none shown
Tier:       default
Notes:      Counted per device from AppDeploymentAssetDetails, the same rows the table lists (not the
            console's summary, which lags until the next summarization). AppStatusType: 1 success,
            2 in progress, 3 requirements not met, 4 unknown, 5 error.
*/
SELECT
    COUNT(DISTINCT ad.MachineID) AS Devices,
    COUNT(DISTINCT CASE WHEN ad.AppStatusType = 1 THEN ad.MachineID END) AS Installed,
    COUNT(DISTINCT CASE WHEN ad.AppStatusType = 2 THEN ad.MachineID END) AS InProgress,
    COUNT(DISTINCT CASE WHEN ad.AppStatusType = 5 THEN ad.MachineID END) AS Failed,
    COUNT(DISTINCT CASE WHEN ad.AppStatusType = 3 THEN ad.MachineID END) AS RequirementsNotMet,
    COUNT(DISTINCT CASE WHEN ad.AppStatusType NOT IN (1, 2, 3, 5) OR ad.AppStatusType IS NULL THEN ad.MachineID END) AS Unknown,
    CAST(100.0 * COUNT(DISTINCT CASE WHEN ad.AppStatusType = 1 THEN ad.MachineID END)
         / NULLIF(COUNT(DISTINCT ad.MachineID), 0) AS decimal(5, 1)) AS InstalledPercent
FROM dbo.fn_rbac_AppDeploymentAssetDetails(1033, @UserSIDs) AS ad
WHERE ad.AssignmentID = TRY_CAST(@AssignmentID AS int)
OPTION (RECOMPILE)
