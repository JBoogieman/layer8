/*
Purpose:    One row per valid client device in the collection: whether Microsoft Defender's protection is on, how old
            its definitions are, when it last scanned, and whether a threat still needs something done.
Parameters: @UserSIDs, @CollID
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001';
Times:      Ages (definitions, scans) are whole days counted on the device. LastThreatAt =
            AntimalwareInfectionStatus.LastCleanedDetectionTime, taken as UTC (not checked: the lab has no threats),
            shown in the database server's time zone.
Tier:       default (empty until Endpoint Protection is turned on in client settings)
Notes:      A device needs Endpoint Protection managed by ConfigMgr to report here; Defender run by Intune or alone
            doesn't. Definitions count as old after 7 days. An age below 0 or 1000 days and up means never.
Speed:      Members first, then each ConfigMgr function read once into a temp table (members only).
*/
SET NOCOUNT ON;
DROP TABLE IF EXISTS #Members, #Models, #Health, #Threats, #Usage;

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

SELECT x.ResourceID, x.Enabled, x.Version, x.RtpEnabled, x.BehaviorMonitorEnabled, x.AntivirusEnabled,
       x.AntivirusSignatureAge, x.AntivirusSignatureVersion, x.LastQuickScanAge, x.LastFullScanAge
INTO #Health
FROM dbo.fn_rbac_GS_AntimalwareHealthStatus(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Health ON #Health (ResourceID);

SELECT x.ResourceID, x.PendingFullScan, x.PendingReboot, x.PendingManualSteps, x.PendingOfflineScan, x.LastCleanedDetectionTime
INTO #Threats
FROM dbo.fn_rbac_GS_AntimalwareInfectionStatus(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Threats ON #Threats (ResourceID);

SELECT x.ResourceID, x.TopConsoleUser0
INTO #Usage
FROM dbo.fn_rbac_GS_SYSTEM_CONSOLE_USAGE(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Usage ON #Usage (ResourceID);

WITH Device_rows AS (
    SELECT
        m.Device,
        ISNULL(mn.Model, N'Unknown') AS Model,
        NULLIF(LTRIM(RTRIM(u.TopConsoleUser0)), N'') AS TopUser,
        CASE WHEN h.ResourceID IS NULL THEN 0 ELSE 1 END AS HasData,
        CASE WHEN h.AntivirusEnabled = 0 OR h.Enabled = 0 THEN N'Antivirus off'
             WHEN h.RtpEnabled = 0 THEN N'Real-time protection off'
             WHEN h.BehaviorMonitorEnabled = 0 THEN N'Behavior monitoring off'
             WHEN h.ResourceID IS NOT NULL THEN N'On' END AS Protection,
        CASE WHEN h.AntivirusSignatureAge >= 0 AND h.AntivirusSignatureAge < 1000 THEN h.AntivirusSignatureAge END AS DefinitionDays,
        h.AntivirusSignatureVersion AS Definitions,
        CASE WHEN h.LastQuickScanAge >= 0 AND h.LastQuickScanAge < 1000 THEN h.LastQuickScanAge END AS QuickScanDays,
        CASE WHEN h.LastFullScanAge >= 0 AND h.LastFullScanAge < 1000 THEN h.LastFullScanAge END AS FullScanDays,
        h.Version AS DefenderVersion,
        CASE WHEN t.PendingManualSteps = 1 THEN N'Needs steps by hand'
             WHEN t.PendingOfflineScan = 1 THEN N'Needs an offline scan'
             WHEN t.PendingFullScan = 1 THEN N'Needs a full scan'
             WHEN t.PendingReboot = 1 THEN N'Needs a restart' END AS ThreatLeft,
        DATEADD(MINUTE, DATEDIFF(MINUTE, GETUTCDATE(), GETDATE()), t.LastCleanedDetectionTime) AS LastThreatAt
    FROM #Members AS m
    LEFT JOIN #Models AS mn ON mn.ResourceID = m.ResourceID
    LEFT JOIN #Usage AS u ON u.ResourceID = m.ResourceID
    LEFT JOIN #Health AS h ON h.ResourceID = m.ResourceID
    LEFT JOIN #Threats AS t ON t.ResourceID = m.ResourceID
),
Flagged AS (
    SELECT
        d.Device, d.Model, d.TopUser, d.HasData, d.Protection, d.DefinitionDays, d.Definitions, d.QuickScanDays, d.FullScanDays,
        d.DefenderVersion, d.ThreatLeft, d.LastThreatAt,
        CASE WHEN d.HasData = 1 AND d.Protection <> N'On' THEN 1 ELSE 0 END AS IsOff,
        CASE WHEN d.HasData = 1 AND ISNULL(d.DefinitionDays, 1000) > 7 THEN 1 ELSE 0 END AS IsOldDefinitions,
        CASE WHEN d.HasData = 1 AND ISNULL(d.QuickScanDays, 1000) > 30 AND ISNULL(d.FullScanDays, 1000) > 30 THEN 1 ELSE 0 END AS IsNotScanned,
        CASE WHEN d.ThreatLeft IS NOT NULL THEN 1 ELSE 0 END AS IsThreat
    FROM Device_rows AS d
)
SELECT
    f.Device, f.Model, f.TopUser, f.Protection, f.DefinitionDays, f.Definitions, f.QuickScanDays, f.FullScanDays,
    f.DefenderVersion, f.ThreatLeft, f.LastThreatAt, f.HasData, f.IsOff, f.IsOldDefinitions, f.IsNotScanned, f.IsThreat,
    CASE WHEN f.IsThreat = 1 THEN f.ThreatLeft WHEN f.IsOff = 1 THEN f.Protection WHEN f.IsOldDefinitions = 1 THEN N'Old definitions'
         WHEN f.IsNotScanned = 1 THEN N'Not scanned in 30 days' WHEN f.HasData = 1 THEN N'Healthy' ELSE N'No Defender data' END AS Status,
    CASE WHEN f.IsThreat + f.IsOff + f.IsOldDefinitions + f.IsNotScanned > 0 THEN 1 ELSE 0 END AS IsProblem,
    CASE WHEN f.HasData = 1 AND f.IsThreat + f.IsOff + f.IsOldDefinitions + f.IsNotScanned = 0 THEN 1 ELSE 0 END AS IsHealthy,
    CASE WHEN f.HasData = 0 THEN 1 ELSE 0 END AS IsNoData
FROM Flagged AS f
ORDER BY f.IsThreat DESC, f.IsOff DESC, f.IsOldDefinitions DESC, f.IsNotScanned DESC, f.HasData DESC, f.Device;

DROP TABLE IF EXISTS #Members, #Models, #Health, #Threats, #Usage;
