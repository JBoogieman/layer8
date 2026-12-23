/*
Purpose:    The devices in the collection with the most failed application deployments, and which apps (top 5,000). A device
            failing many apps usually has a client or disk problem, not an app problem.
Parameters: @UserSIDs, @CollID, @ErrorCode (as Apps.sql shows it, or blank)
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001', @ErrorCode nvarchar(20) = N'';
Times:      none shown
Tier:       default
Notes:      Same rows as Apps.sql.
Speed:      As Apps.sql.
*/
SET NOCOUNT ON;
DROP TABLE IF EXISTS #Members, #Fail, #Usage;

SELECT sys.ResourceID, sys.Name0 AS Device
INTO #Members
FROM dbo.fn_rbac_FullCollectionMembership(@UserSIDs) AS fcm
INNER JOIN dbo.fn_rbac_R_System(@UserSIDs) AS sys
    ON sys.ResourceID = fcm.ResourceID
WHERE fcm.CollectionID = @CollID
  AND sys.Client0 = 1
  AND ISNULL(sys.Obsolete0, 0) = 0
  AND ISNULL(sys.Decommissioned0, 0) = 0
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Members ON #Members (ResourceID);

SELECT e.AssignmentID, e.MachineID, ISNULL(e.UserName, N'') AS UserName, MAX(e.AppName) AS AppName, MAX(e.CollectionID) AS TargetID, MAX(e.CollectionName) AS TargetName,
       MAX(e.DeploymentIntent) AS Intent, MAX(e.ErrorCode & CAST(4294967295 AS bigint)) AS Code
INTO #Fail
FROM dbo.fn_rbac_AppDeploymentErrorAssetDetails(1033, @UserSIDs) AS e
WHERE e.MachineID IN (SELECT m.ResourceID FROM #Members AS m)
  AND e.AppStatusType = 5
GROUP BY e.AssignmentID, e.MachineID, ISNULL(e.UserName, N'')
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Fail ON #Fail (AssignmentID, MachineID);

SELECT x.ResourceID, x.TopConsoleUser0
INTO #Usage
FROM dbo.fn_rbac_GS_SYSTEM_CONSOLE_USAGE(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Usage ON #Usage (ResourceID);

WITH Picked AS (
    -- @ErrorCode as Apps.sql shows it: an installer's own exit code as it is, the rest as 0x hex.
    SELECT f.AssignmentID, f.MachineID, f.AppName
    FROM #Fail AS f
    WHERE ISNULL(@ErrorCode, N'') = N''
       OR @ErrorCode = CASE WHEN f.Code IS NULL OR f.Code = 0 THEN N'(none)' WHEN f.Code < 65536 THEN CAST(f.Code AS nvarchar(10))
                            ELSE N'0x' + RIGHT(CONVERT(nvarchar(18), CAST(f.Code AS binary(8)), 1), 8) END
),
Per_app AS (
    SELECT f.MachineID, f.AppName, COUNT(DISTINCT f.AssignmentID) AS Deployments
    FROM Picked AS f
    GROUP BY f.MachineID, f.AppName
),
Per_device AS (
    SELECT p.MachineID, COUNT(*) AS Apps, SUM(p.Deployments) AS Deployments,
           STRING_AGG(CAST(p.AppName AS nvarchar(max)), N', ') WITHIN GROUP (ORDER BY p.AppName) AS AppNames
    FROM Per_app AS p
    GROUP BY p.MachineID
)
SELECT TOP (5000) m.Device, d.Apps, d.Deployments, d.AppNames, NULLIF(LTRIM(RTRIM(u.TopConsoleUser0)), N'') AS TopUser
FROM Per_device AS d
INNER JOIN #Members AS m ON m.ResourceID = d.MachineID
LEFT JOIN #Usage AS u ON u.ResourceID = d.MachineID
ORDER BY d.Apps DESC, d.Deployments DESC, m.Device;

DROP TABLE IF EXISTS #Members, #Fail, #Usage;
