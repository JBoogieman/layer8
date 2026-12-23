/*
Purpose:    One row per client check that didn't pass, on each valid client device in the collection: which check, how
            it ended and the error. A device whose checks all passed, or that sent no result, gets one row with no check.
Parameters: @UserSIDs, @CollID
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001';
Times:      CheckedAt = CH_ClientSummary.LastHealthEvaluation, UTC, shown in the database server's time zone.
Tier:       default
Notes:      The client checks itself once a day (ccmeval). The site keeps only the latest run: one row named Success
            when everything passed, else one row for each check that didn't. Result: 1 not checked yet, 2 not needed,
            3 failed, 4 couldn't be fixed, 5 skipped because a check it depends on failed, 6 failed but fixed itself,
            7 passed. The check names are Microsoft's, in English. An error of 0 is left blank.
Speed:      Members first, then each ConfigMgr function read once into a temp table (members only).
*/
SET NOCOUNT ON;
DROP TABLE IF EXISTS #Members, #Models, #Checks, #Clients, #Usage;

SELECT sys.ResourceID, sys.Name0 AS Device, sys.Client_Version0 AS ClientVersion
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

WITH
--#include ModelNames
SELECT mn.ResourceID, mn.Model, mn.IsVirtual
INTO #Models
FROM ModelNames AS mn
WHERE mn.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Models ON #Models (ResourceID);

SELECT x.ResourceID, x.Result, x.HealthCheckDescription, x.ResultDetail, x.ResultCode
INTO #Checks
FROM dbo.fn_rbac_CH_EvalResults(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Checks ON #Checks (ResourceID);

SELECT x.ResourceID, x.ClientActiveStatus, x.LastHealthEvaluation
INTO #Clients
FROM dbo.fn_rbac_CH_ClientSummary(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Clients ON #Clients (ResourceID);

SELECT x.ResourceID, x.TopConsoleUser0
INTO #Usage
FROM dbo.fn_rbac_GS_SYSTEM_CONSOLE_USAGE(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Usage ON #Usage (ResourceID);

WITH Device_rows AS (
    SELECT
        m.ResourceID,
        m.Device,
        m.ClientVersion,
        ISNULL(mn.Model, N'Unknown') AS Model,
        NULLIF(LTRIM(RTRIM(u.TopConsoleUser0)), N'') AS TopUser,
        CASE WHEN ch.ClientActiveStatus = 1 THEN N'Active' WHEN ch.ResourceID IS NULL THEN N'No status yet' ELSE N'Inactive' END AS Activity,
        DATEADD(MINUTE, DATEDIFF(MINUTE, GETUTCDATE(), GETDATE()), ch.LastHealthEvaluation) AS CheckedAt,
        f.HealthCheckDescription AS CheckName,
        f.Result,
        CASE f.Result WHEN 1 THEN N'Not checked yet' WHEN 3 THEN N'Failed' WHEN 4 THEN N'Couldn''t be fixed'
                      WHEN 5 THEN N'Skipped, another check failed first' WHEN 6 THEN N'Fixed itself' END AS Outcome,
        CASE WHEN f.ResultCode <> 0 THEN CONVERT(varchar(10), CONVERT(varbinary(4), f.ResultCode), 1) END AS ErrorCode,
        NULLIF(LTRIM(RTRIM(f.ResultDetail)), N'') AS Detail,
        CASE WHEN a.ResourceID IS NULL THEN 1 ELSE 0 END AS NoResult,
        ROW_NUMBER() OVER (PARTITION BY m.ResourceID ORDER BY CASE WHEN f.Result IN (3, 4) THEN 0 WHEN f.Result IN (1, 5) THEN 1 ELSE 2 END, f.HealthCheckDescription) AS DeviceRow
    FROM #Members AS m
    LEFT JOIN #Models AS mn ON mn.ResourceID = m.ResourceID
    LEFT JOIN #Usage AS u ON u.ResourceID = m.ResourceID
    LEFT JOIN #Clients AS ch ON ch.ResourceID = m.ResourceID
    LEFT JOIN (SELECT c.ResourceID FROM #Checks AS c GROUP BY c.ResourceID) AS a ON a.ResourceID = m.ResourceID
    LEFT JOIN #Checks AS f ON f.ResourceID = m.ResourceID AND f.Result IN (1, 3, 4, 5, 6)
)
SELECT
    d.Device, d.Model, d.TopUser, d.Activity, d.ClientVersion, d.CheckedAt, d.CheckName, d.Outcome, d.ErrorCode, d.Detail,
    CASE WHEN d.Result IN (1, 3, 4, 5) THEN 1 ELSE 0 END AS IsFailed,
    CASE WHEN d.Result = 6 THEN 1 ELSE 0 END AS IsFixed,
    CASE WHEN d.DeviceRow = 1 THEN 1 ELSE 0 END AS IsDevice,
    CASE WHEN d.DeviceRow = 1 AND d.Result IN (1, 3, 4, 5) THEN 1 ELSE 0 END AS IsFailedDevice,
    -- On one of a device's self-fixed rows, so the tile counts the same devices its click lists, even one with a failed check too.
    CASE WHEN d.Result = 6 AND ROW_NUMBER() OVER (PARTITION BY d.ResourceID, d.Result ORDER BY d.CheckName) = 1 THEN 1 ELSE 0 END AS IsFixedDevice,
    CASE WHEN d.DeviceRow = 1 AND d.Result IS NULL AND d.NoResult = 0 THEN 1 ELSE 0 END AS IsPassed,
    CASE WHEN d.DeviceRow = 1 AND d.NoResult = 1 THEN 1 ELSE 0 END AS IsNoResult
FROM Device_rows AS d
ORDER BY CASE WHEN d.Result IN (3, 4) THEN 0 WHEN d.Result IN (1, 5) THEN 1 WHEN d.Result = 6 THEN 2 WHEN d.NoResult = 1 THEN 3 ELSE 4 END, d.Device, d.CheckName;

DROP TABLE IF EXISTS #Members, #Models, #Checks, #Clients, #Usage;
