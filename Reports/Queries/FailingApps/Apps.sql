/*
Purpose:    Application deployments that failed on the valid client devices in the collection, one row per deployment, most
            devices first (top 300), with the most common error in words. Then the errors themselves, one row per code
            (top 50). Always one Totals row for the tiles.
Parameters: @UserSIDs, @CollID
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001';
Times:      none shown
Tier:       default
Notes:      Every deployment counts, whatever collection it targets, as long as a device in the picked collection failed it. Failed
            here counts those devices; Failed anywhere and Success rate are the whole deployment, from ConfigMgr's own
            summary, which lags until it next runs. Codes under 65536 are installer exit codes and show as plain numbers.
Speed:      Members first, then the failed rows for them into a temp table; everything is counted from that.
*/
SET NOCOUNT ON;
DROP TABLE IF EXISTS #Members, #Fail, #Sum;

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

SELECT s.AssignmentID, MAX(s.Error) AS Failed, MAX(s.Success + s.AlreadyPresent) AS Installed,
       MAX(s.Success + s.AlreadyPresent + s.Error + s.InProgress + s.Unknown + s.RequirementsNotMet) AS Targeted
INTO #Sum
FROM dbo.fn_rbac_AppDeploymentSummary(@UserSIDs) AS s
GROUP BY s.AssignmentID;

WITH
--#include AppErrorWords
,
Codes AS (
    SELECT f.AssignmentID, f.Code, COUNT(DISTINCT f.MachineID) AS Devices,
           ROW_NUMBER() OVER (PARTITION BY f.AssignmentID ORDER BY COUNT(DISTINCT f.MachineID) DESC, f.Code) AS rn
    FROM #Fail AS f
    GROUP BY f.AssignmentID, f.Code
),
Per_deployment AS (
    SELECT f.AssignmentID, MAX(f.AppName) AS AppName, MAX(f.TargetID) AS TargetID, MAX(f.TargetName) AS TargetName, MAX(f.Intent) AS Intent,
           COUNT(DISTINCT f.MachineID) AS Devices, COUNT(DISTINCT f.Code) AS ErrorCodes
    FROM #Fail AS f
    GROUP BY f.AssignmentID
),
Ranked AS (
    SELECT p.AssignmentID, p.AppName, p.TargetID, p.TargetName, p.Intent, p.Devices, p.ErrorCodes, c.Code,
           ROW_NUMBER() OVER (ORDER BY p.Devices DESC, p.AppName, p.AssignmentID) AS Sort
    FROM Per_deployment AS p
    INNER JOIN Codes AS c ON c.AssignmentID = p.AssignmentID AND c.rn = 1
),
Error_rows AS (
    SELECT f.Code, COUNT(DISTINCT f.MachineID) AS Devices, COUNT(DISTINCT f.AppName) AS Apps,
           ROW_NUMBER() OVER (ORDER BY COUNT(DISTINCT f.MachineID) DESC, f.Code) AS Sort
    FROM #Fail AS f
    GROUP BY f.Code
)
SELECT N'Totals' AS Section, NULL AS AssignmentID, NULL AS AppName, NULL AS TargetID, NULL AS TargetName, NULL AS Intent, NULL AS Devices, NULL AS FailedAnywhere,
       CAST(NULL AS decimal(5, 3)) AS SuccessRate, NULL AS ErrorCode, NULL AS Words, NULL AS Apps, 0 AS Sort,
       (SELECT COUNT(*) FROM #Members) AS AllDevices, (SELECT COUNT(DISTINCT f.MachineID) FROM #Fail AS f) AS DevicesFailed,
       (SELECT COUNT(*) FROM Per_deployment) AS Deployments, (SELECT COUNT(DISTINCT f.AppName) FROM #Fail AS f) AS AppsFailing
UNION ALL
SELECT N'App', CAST(r.AssignmentID AS nvarchar(20)), r.AppName, r.TargetID, r.TargetName,
       CASE r.Intent WHEN 1 THEN N'Required' WHEN 2 THEN N'Available' ELSE N'' END, r.Devices, s.Failed,
       CAST(s.Installed * 1.0 / NULLIF(s.Targeted, 0) AS decimal(5, 3)),
       CASE WHEN r.Code IS NULL OR r.Code = 0 THEN N'' WHEN r.Code < 65536 THEN CAST(r.Code AS nvarchar(10)) ELSE N'0x' + RIGHT(CONVERT(nvarchar(18), CAST(r.Code AS binary(8)), 1), 8) END + CASE WHEN r.ErrorCodes > 1 THEN CONCAT(N' (+', r.ErrorCodes - 1, N' more)') ELSE N'' END,
       ISNULL(w.Words, N''), NULL, r.Sort, NULL, NULL, NULL, NULL
FROM Ranked AS r
LEFT JOIN #Sum AS s ON s.AssignmentID = r.AssignmentID
LEFT JOIN AppErrorWords AS w ON w.Code = r.Code
WHERE r.Sort <= 300
UNION ALL
SELECT N'Error', NULL, NULL, NULL, NULL, NULL, e.Devices, NULL, NULL, CASE WHEN e.Code IS NULL OR e.Code = 0 THEN N'' WHEN e.Code < 65536 THEN CAST(e.Code AS nvarchar(10)) ELSE N'0x' + RIGHT(CONVERT(nvarchar(18), CAST(e.Code AS binary(8)), 1), 8) END,
       ISNULL(w.Words, N'No words for this code. Look it up in the client''s AppEnforce.log.'), e.Apps, e.Sort, NULL, NULL, NULL, NULL
FROM Error_rows AS e
LEFT JOIN AppErrorWords AS w ON w.Code = e.Code
WHERE e.Sort <= 50
ORDER BY Section, Sort;

DROP TABLE IF EXISTS #Members, #Fail, #Sum;
