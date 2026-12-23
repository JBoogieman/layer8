/*
Purpose:    People who are the primary user of more than one computer in the collection, one row per person and
            computer: which one they use most recently (their main one), and which of the others they haven't
            signed in to for @Days days (computers to ask about, or take back).
Parameters: @UserSIDs, @CollID, @Days (text; days without a sign-in by that person before an extra computer counts
            as not used, 30 if blank), @Virtual (Yes counts virtual machines too, anything else leaves them out)
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001', @Days nvarchar(5) = N'30', @Virtual nvarchar(5) = N'No';
Times:      LastUse = SYSTEM_CONSOLE_USER.LastConsoleUse0, the device's own local time, and the start of its sign-in
            record (SYSTEM_CONSOLE_USAGE.SecurityLogStartDate0), compared with GETDATE().
            LastActive = CH_ClientSummary.LastActiveTime (UTC), shown in the database server's time zone.
Tier:       default (needs user device affinity: set by an admin, or by usage in Client Settings)
Notes:      Primary user = active user device affinity (UserMachineRelationship, RelationActive = 1). Windows client
            devices only, and only computers in the collection count, so pick a wide collection. Main computer = the
            one the person signed in to last at the console; then the one in contact last. No sign-in on record
            counts as not used only when the device's sign-in record goes back at least @Days days; when it is shorter,
            or the device sends none, the status is "No sign-in data".
Speed:      Members first, then each ConfigMgr function read once into a temp table (members only).
*/
SET NOCOUNT ON;
DROP TABLE IF EXISTS #Members, #Models, #Affinity, #Multi, #SignIns, #Usage, #Health, #Bios;

SELECT sys.ResourceID, sys.Name0 AS Device
INTO #Members
FROM dbo.fn_rbac_FullCollectionMembership(@UserSIDs) AS fcm
INNER JOIN dbo.fn_rbac_R_System(@UserSIDs) AS sys
    ON sys.ResourceID = fcm.ResourceID
WHERE fcm.CollectionID = @CollID
  AND sys.Client0 = 1
  AND ISNULL(sys.Obsolete0, 0) = 0
  AND ISNULL(sys.Decommissioned0, 0) = 0
  AND ISNULL(sys.Operating_System_Name_and0, N'') NOT LIKE N'%Server%'
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Members ON #Members (ResourceID);

WITH
--#include ModelNames
SELECT mn.ResourceID, mn.Manufacturer, mn.Model, mn.IsVirtual
INTO #Models
FROM ModelNames AS mn
WHERE mn.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Models ON #Models (ResourceID);

-- The site's own flag and the hardware's name both count as virtual (as in Fleet by model).
SELECT x.MachineResourceID AS ResourceID, x.UniqueUserName AS UserName
INTO #Affinity
FROM dbo.fn_rbac_UserMachineRelationship(@UserSIDs) AS x
WHERE x.RelationActive = 1
  AND x.UniqueUserName IS NOT NULL
  AND x.MachineResourceID IN (
      SELECT m.ResourceID
      FROM #Members AS m
      LEFT JOIN #Models AS mn ON mn.ResourceID = m.ResourceID
      WHERE @Virtual = N'Yes' OR ISNULL(mn.IsVirtual, 0) = 0)
GROUP BY x.MachineResourceID, x.UniqueUserName
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Affinity ON #Affinity (UserName, ResourceID);

SELECT a.UserName, COUNT(*) AS Computers
INTO #Multi
FROM #Affinity AS a
GROUP BY a.UserName
HAVING COUNT(*) > 1;
CREATE CLUSTERED INDEX IX_Multi ON #Multi (UserName);

SELECT x.ResourceID, x.SystemConsoleUser0 AS UserName, MAX(x.LastConsoleUse0) AS LastUse
INTO #SignIns
FROM dbo.fn_rbac_GS_SYSTEM_CONSOLE_USER(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
  AND x.SystemConsoleUser0 IS NOT NULL
GROUP BY x.ResourceID, x.SystemConsoleUser0
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_SignIns ON #SignIns (ResourceID, UserName);

SELECT x.ResourceID, x.TopConsoleUser0, x.SecurityLogStartDate0
INTO #Usage
FROM dbo.fn_rbac_GS_SYSTEM_CONSOLE_USAGE(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Usage ON #Usage (ResourceID);

SELECT x.ResourceID, x.LastActiveTime, x.ClientActiveStatus
INTO #Health
FROM dbo.fn_rbac_CH_ClientSummary(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Health ON #Health (ResourceID);

SELECT x.ResourceID, x.SerialNumber0
INTO #Bios
FROM dbo.fn_rbac_GS_PC_BIOS(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Bios ON #Bios (ResourceID);

WITH Ranked AS (
    SELECT
        a.UserName, mu.Computers, m.Device,
        ISNULL(mn.Model, N'Unknown') AS Model,
        b.SerialNumber0 AS Serial,
        si.LastUse,
        h.LastActiveTime,
        u.TopConsoleUser0 AS TopUser,
        u.SecurityLogStartDate0 AS RecordStart,
        ROW_NUMBER() OVER (PARTITION BY a.UserName
                           ORDER BY CASE WHEN si.LastUse IS NULL THEN 1 ELSE 0 END, si.LastUse DESC, h.LastActiveTime DESC, m.Device, m.ResourceID) AS Place
    FROM #Affinity AS a
    INNER JOIN #Multi AS mu ON mu.UserName = a.UserName
    INNER JOIN #Members AS m ON m.ResourceID = a.ResourceID
    LEFT JOIN #Models AS mn ON mn.ResourceID = a.ResourceID
    LEFT JOIN #SignIns AS si ON si.ResourceID = a.ResourceID AND si.UserName = a.UserName
    LEFT JOIN #Usage AS u ON u.ResourceID = a.ResourceID
    LEFT JOIN #Health AS h ON h.ResourceID = a.ResourceID
    LEFT JOIN #Bios AS b ON b.ResourceID = a.ResourceID
),
Judged AS (
    SELECT
        r.UserName, r.Computers, r.Device, r.Model, r.Serial, r.LastUse, r.LastActiveTime, r.TopUser, r.Place,
        CASE
            WHEN r.Place = 1 THEN N'Main'
            WHEN r.LastUse >= DATEADD(DAY, -d.Days, GETDATE()) THEN N'Also used'
            WHEN r.LastUse IS NOT NULL OR r.RecordStart <= DATEADD(DAY, -d.Days, GETDATE()) THEN N'Not used'
            ELSE N'No sign-in data'
        END AS Status
    FROM Ranked AS r
    CROSS JOIN (SELECT ISNULL(NULLIF(TRY_CAST(@Days AS int), 0), 30) AS Days) AS d
)
SELECT
    j.UserName, j.Computers, j.Device, j.Status, j.Model, j.Serial, j.LastUse,
    DATEADD(MINUTE, DATEDIFF(MINUTE, GETUTCDATE(), GETDATE()), j.LastActiveTime) AS LastActive,
    j.TopUser, j.Place,
    CASE WHEN j.Place > 1 THEN 1 ELSE 0 END AS IsExtra,
    CASE WHEN j.Status = N'Not used' THEN 1 ELSE 0 END AS IsIdle,
    SUM(CASE WHEN j.Status = N'Not used' THEN 1 ELSE 0 END) OVER (PARTITION BY j.UserName) AS UserIdle
FROM Judged AS j
ORDER BY UserIdle DESC, j.Computers DESC, j.UserName, j.Place;

DROP TABLE IF EXISTS #Members, #Models, #Affinity, #Multi, #SignIns, #Usage, #Health, #Bios;
