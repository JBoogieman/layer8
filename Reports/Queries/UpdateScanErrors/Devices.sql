/*
Purpose:    One row per valid client device in the collection: how its last scan for updates ended, the error in plain
            words and what to try.
Parameters: @UserSIDs, @CollID
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001';
Times:      LastScan = UpdateScanStatus.LastScanTime, UTC, shown in the database server's time zone. The 14-day check
            uses it as stored, against GETUTCDATE().
Tier:       default (empty where updates don't come from ConfigMgr: plain WSUS, Windows Update or Intune)
Notes:      LastScanState: 0 unknown, 1 waiting for the catalog's location, 2 running, 3 completed, 4 retrying, 5 failed,
            6 completed with errors (the site's own state names). A device with several update sources shows the one it
            scanned last. Error meanings come from Microsoft's Windows Update and Windows networking code lists; a code
            that isn't listed shows as is.
Speed:      Members first, then each ConfigMgr function read once into a temp table (members only).
*/
SET NOCOUNT ON;
DROP TABLE IF EXISTS #Members, #Models, #Scans, #Usage;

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

WITH
--#include ModelNames
SELECT mn.ResourceID, mn.Model, mn.IsVirtual
INTO #Models
FROM ModelNames AS mn
WHERE mn.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Models ON #Models (ResourceID);

SELECT x.ResourceID, x.LastScanState, x.LastScanTime, x.LastErrorCode, x.LastScanPackageLocation, x.LastWUAVersion
INTO #Scans
FROM dbo.fn_rbac_UpdateScanStatus(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Scans ON #Scans (ResourceID);

SELECT x.ResourceID, x.TopConsoleUser0
INTO #Usage
FROM dbo.fn_rbac_GS_SYSTEM_CONSOLE_USAGE(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Usage ON #Usage (ResourceID);

WITH Codes AS (
    SELECT c.ErrorCode, c.Meaning, c.Fix
    FROM (VALUES
        ('0x80240010', N'Update list has too many layers',         N'Clean up WSUS: decline superseded updates'),
        ('0x80244010', N'Too many round trips to the server',      N'Scan again; clean up WSUS if it stays'),
        ('0x80244016', N'Server didn''t understand (HTTP 400)',    N'Check the WSUS website and any proxy'),
        ('0x80244017', N'Server wants a sign-in (HTTP 401)',       N'Check anonymous access on the WSUS website'),
        ('0x80244018', N'Server refused (HTTP 403)',               N'Check SSL settings on WSUS, and the proxy'),
        ('0x80244019', N'Not found on the server (HTTP 404)',      N'Check the WSUS address and port in policy'),
        ('0x8024401B', N'Proxy wants a sign-in (HTTP 407)',        N'Let the device account through the proxy'),
        ('0x8024401C', N'Server took too long (HTTP 408)',         N'WSUS is overloaded: clean it up, raise its app pool memory'),
        ('0x8024401F', N'Error inside the server (HTTP 500)',      N'Check the WSUS app pool and database'),
        ('0x80244021', N'Bad gateway (HTTP 502)',                  N'Check the proxy'),
        ('0x80244022', N'Server busy or stopped (HTTP 503)',       N'Start the WSUS app pool and raise its memory limit'),
        ('0x80244023', N'Gateway timed out (HTTP 504)',            N'Check the proxy'),
        ('0x8024402C', N'Server or proxy name not found',          N'Check DNS and the proxy settings'),
        ('0x8024000B', N'Scan was cancelled',                      N'Scan again'),
        ('0x8024001E', N'Service was stopping',                    N'Scan again'),
        ('0x8024001F', N'No network',                              N'Scan again on the network'),
        ('0x80240021', N'Scan timed out',                          N'Scan again; clean up WSUS if it stays'),
        ('0x80240025', N'Policy blocks Windows Update',            N'Check the Windows Update group policies'),
        ('0x8024002E', N'Policy blocks this update server',        N'Check the Windows Update group policies'),
        ('0x8024002F', N'Policy blocks Windows Update access',     N'Check the DisableWindowsUpdateAccess policy'),
        ('0x80072EE2', N'Connection timed out',                    N'Check the network, firewall and WSUS load'),
        ('0x80072EE7', N'Server name not found',                   N'Check DNS'),
        ('0x80072EFD', N'Can''t connect to the server',            N'Check the firewall, and that WSUS is up'),
        ('0x80072EFE', N'Connection dropped',                      N'Check the network and the proxy'),
        ('0x80072F8F', N'Certificate or clock problem',            N'Check the device''s clock and the WSUS certificate'),
        ('0x80070005', N'Access denied',                           N'Repair permissions: reset the Windows Update folders'),
        ('0x8007000E', N'Out of memory',                           N'Restart, then clean up WSUS'),
        ('0x80070422', N'Windows Update service is disabled',      N'Set the Windows Update service back to Manual'),
        ('0x800705B4', N'Timed out',                               N'Scan again'),
        ('0x87D00692', N'A group policy sets another server',      N'Remove the WSUS server policy, ConfigMgr sets it')
    ) AS c (ErrorCode, Meaning, Fix)
),
Latest AS (
    SELECT s.ResourceID, s.LastScanState, s.LastScanTime, s.LastScanPackageLocation, s.LastWUAVersion,
           CASE WHEN s.LastErrorCode <> 0 THEN CONVERT(varchar(10), CONVERT(varbinary(4), s.LastErrorCode), 1) END AS ErrorCode,
           ROW_NUMBER() OVER (PARTITION BY s.ResourceID ORDER BY s.LastScanTime DESC) AS rn
    FROM #Scans AS s
),
Device_rows AS (
    SELECT
        m.Device,
        ISNULL(mn.Model, N'Unknown') AS Model,
        NULLIF(LTRIM(RTRIM(u.TopConsoleUser0)), N'') AS TopUser,
        CASE WHEN l.ResourceID IS NULL THEN N'No scan data'
             WHEN l.LastScanState IN (5, 6) OR (l.ErrorCode IS NOT NULL AND ISNULL(l.LastScanState, 0) <> 3) THEN N'Failed'
             WHEN l.LastScanTime IS NULL THEN N'Never finished a scan'
             WHEN l.LastScanTime < DATEADD(DAY, -14, GETUTCDATE()) THEN N'Not scanned in 14 days'
             ELSE N'Scanned' END AS Status,
        CASE l.LastScanState WHEN 1 THEN N'Waiting for the catalog' WHEN 2 THEN N'Running' WHEN 3 THEN N'Completed' WHEN 4 THEN N'Retrying'
                             WHEN 5 THEN N'Failed' WHEN 6 THEN N'Completed with errors' ELSE N'Unknown' END AS ScanState,
        ISNULL(l.ErrorCode, 'None given') AS ErrorCode,
        CASE WHEN l.ErrorCode IS NULL THEN N'No error code given' ELSE ISNULL(c.Meaning, N'Not in this report''s list') END AS Meaning,
        CASE WHEN l.ErrorCode IS NULL THEN N'See WUAHandler.log on the device' ELSE ISNULL(c.Fix, N'Look the code up at Microsoft') END AS Fix,
        DATEADD(MINUTE, DATEDIFF(MINUTE, GETUTCDATE(), GETDATE()), l.LastScanTime) AS LastScan,
        l.LastScanPackageLocation AS ScanServer,
        l.LastWUAVersion AS AgentVersion
    FROM #Members AS m
    LEFT JOIN #Models AS mn ON mn.ResourceID = m.ResourceID
    LEFT JOIN #Usage AS u ON u.ResourceID = m.ResourceID
    LEFT JOIN Latest AS l ON l.ResourceID = m.ResourceID AND l.rn = 1
    LEFT JOIN Codes AS c ON c.ErrorCode = l.ErrorCode
)
SELECT
    d.Device, d.Model, d.TopUser, d.Status, d.ScanState, d.ErrorCode, d.Meaning, d.Fix, d.LastScan, d.ScanServer, d.AgentVersion,
    CASE WHEN d.Status = N'Failed' THEN 1 ELSE 0 END AS IsFailed,
    CASE WHEN d.Status IN (N'Not scanned in 14 days', N'Never finished a scan') THEN 1 ELSE 0 END AS IsOld,
    CASE WHEN d.Status = N'Scanned' THEN 1 ELSE 0 END AS IsOk,
    CASE WHEN d.Status = N'No scan data' THEN 1 ELSE 0 END AS IsNoData
FROM Device_rows AS d
ORDER BY CASE d.Status WHEN N'Failed' THEN 0 WHEN N'Never finished a scan' THEN 1 WHEN N'Not scanned in 14 days' THEN 2 WHEN N'No scan data' THEN 3 ELSE 4 END, d.ErrorCode, d.Device;

DROP TABLE IF EXISTS #Members, #Models, #Scans, #Usage;
