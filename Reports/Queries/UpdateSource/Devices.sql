/*
Purpose:    One row per valid client device in the collection: whether its Windows Update policy points it at an update
            server (WSUS or ConfigMgr) or leaves it on Microsoft's Windows Update.
Parameters: @UserSIDs, @CollID
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001';
Times:      InventoryAt = WINDOWSUPDATE.TimeStamp, the site server's local time, shown as is.
Tier:       default (the Windows Update and Windows Update Agent Version classes)
Notes:      UseWUServer0 is the policy's on/off switch: 1 means use the update server the policy names, 0 means the policy
            is there but switched off, empty means no policy. Inventory doesn't hold the server's name, so a device
            pointed at the wrong server still shows as using one. No policy is right for a device that Intune or
            Autopatch updates.
Speed:      Members first, then each ConfigMgr function read once into a temp table (members only).
*/
SET NOCOUNT ON;
DROP TABLE IF EXISTS #Members, #Models, #Policy, #Agent, #Os, #Usage;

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

SELECT x.ResourceID, MAX(x.UseWUServer0) AS UseWUServer, MAX(x.TimeStamp) AS TimeStamp
INTO #Policy
FROM dbo.fn_rbac_GS_WINDOWSUPDATE(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
GROUP BY x.ResourceID
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Policy ON #Policy (ResourceID);

SELECT x.ResourceID, x.Version0
INTO #Agent
FROM dbo.fn_rbac_GS_WINDOWSUPDATEAGENTVERSION(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Agent ON #Agent (ResourceID);

SELECT x.ResourceID, x.Caption0
INTO #Os
FROM dbo.fn_rbac_GS_OPERATING_SYSTEM(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Os ON #Os (ResourceID);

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
        ISNULL(REPLACE(os.Caption, N'Microsoft ', N''), N'Unknown') AS OperatingSystem,
        ag.AgentVersion,
        CASE WHEN p.ResourceID IS NULL THEN N'No data'
             WHEN p.UseWUServer = 1 THEN N'Update server'
             WHEN p.UseWUServer = 0 THEN N'Policy switched off'
             ELSE N'No policy' END AS Source,
        p.TimeStamp AS InventoryAt
    FROM #Members AS m
    LEFT JOIN #Models AS mn ON mn.ResourceID = m.ResourceID
    LEFT JOIN #Usage AS u ON u.ResourceID = m.ResourceID
    LEFT JOIN #Policy AS p ON p.ResourceID = m.ResourceID
    LEFT JOIN (SELECT a.ResourceID, MAX(a.Version0) AS AgentVersion FROM #Agent AS a GROUP BY a.ResourceID) AS ag ON ag.ResourceID = m.ResourceID
    LEFT JOIN (SELECT o.ResourceID, MAX(o.Caption0) AS Caption FROM #Os AS o GROUP BY o.ResourceID) AS os ON os.ResourceID = m.ResourceID
)
SELECT
    d.Device, d.Model, d.TopUser, d.OperatingSystem, d.AgentVersion, d.Source, d.InventoryAt,
    CASE d.Source WHEN N'Update server' THEN N'The server its policy names (WSUS or ConfigMgr)'
                  WHEN N'Policy switched off' THEN N'Microsoft: the policy is there but says don''t use a server'
                  WHEN N'No policy' THEN N'Microsoft, or whatever Intune or Autopatch sets'
                  ELSE N'Not in hardware inventory yet' END AS GetsUpdatesFrom,
    CASE WHEN d.Source = N'Update server' THEN 1 ELSE 0 END AS IsServer,
    CASE WHEN d.Source = N'Policy switched off' THEN 1 ELSE 0 END AS IsOff,
    CASE WHEN d.Source = N'No policy' THEN 1 ELSE 0 END AS IsNoPolicy,
    CASE WHEN d.Source IN (N'Policy switched off', N'No policy') THEN 1 ELSE 0 END AS IsNotServer,
    CASE WHEN d.Source = N'No data' THEN 1 ELSE 0 END AS IsNoData
FROM Device_rows AS d
ORDER BY CASE d.Source WHEN N'Policy switched off' THEN 0 WHEN N'No policy' THEN 1 WHEN N'No data' THEN 2 ELSE 3 END, d.Device;

DROP TABLE IF EXISTS #Members, #Models, #Policy, #Agent, #Os, #Usage;
