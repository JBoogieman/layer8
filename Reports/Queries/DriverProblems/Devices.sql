/*
Purpose:    One row per device part that Device Manager reports a problem with, on each valid client device in the
            collection: what the part is, the problem in plain words and what to try. A device with no problem gets one
            row with no part.
Parameters: @UserSIDs, @CollID
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001';
Times:      InventoryAt = PNP_DEVICE_DRIVER.TimeStamp, the site server's local time, shown as is.
Tier:       default (the PNP Device Driver class, Win32_PnPEntity)
Notes:      ConfigManagerErrorCode0 is Device Manager's own code: 0 is fine and 45 is hardware that isn't plugged in, so
            neither is a problem. 22 (disabled) and 29 (off in the firmware) are usually on purpose, so they are kept
            apart as turned off. Hardware ID is the part's bus, maker and model (PCI\VEN_8086&DEV_1007), which is what to
            search for when Windows can't name it. A device counts as having data once it lists any part.
Speed:      Members first, then only the rows with a problem; the parts list itself (about 160 rows a device) is read
            once more just to see which devices have one.
*/
SET NOCOUNT ON;
DROP TABLE IF EXISTS #Members, #Models, #Problems, #Reported, #Usage;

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

SELECT x.ResourceID, x.Name0, x.DeviceID0, x.ConfigManagerErrorCode0, x.TimeStamp
INTO #Problems
FROM dbo.fn_rbac_GS_PNP_DEVICE_DRIVER(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
  AND x.ConfigManagerErrorCode0 NOT IN (0, 45)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Problems ON #Problems (ResourceID);

SELECT x.ResourceID, MAX(x.TimeStamp) AS TimeStamp
INTO #Reported
FROM dbo.fn_rbac_GS_PNP_DEVICE_DRIVER(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
GROUP BY x.ResourceID
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Reported ON #Reported (ResourceID);

SELECT x.ResourceID, x.TopConsoleUser0
INTO #Usage
FROM dbo.fn_rbac_GS_SYSTEM_CONSOLE_USAGE(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Usage ON #Usage (ResourceID);

WITH Codes AS (
    -- Device Manager's codes (Microsoft's list), said shorter, with the usual fix.
    SELECT c.Code, c.Problem, c.Fix
    FROM (VALUES
        (1,  N'Not set up correctly',                    N'Update or reinstall the driver'),
        (3,  N'Driver may be damaged',                   N'Reinstall the driver'),
        (10, N'Can''t start',                            N'Update the driver'),
        (12, N'Not enough free resources',               N'Update the BIOS, or disable a conflicting part'),
        (14, N'Needs a restart',                         N'Restart the device'),
        (16, N'Resources not identified',                N'Reinstall the driver'),
        (18, N'Driver needs reinstalling',               N'Reinstall the driver'),
        (19, N'Damaged registry settings',               N'Uninstall the part in Device Manager, then scan again'),
        (21, N'Being removed',                           N'Restart the device'),
        (22, N'Turned off',                              N'Enable it in Device Manager if it should be on'),
        (24, N'Not present or not working',              N'Check the hardware, then the driver'),
        (28, N'No driver installed',                     N'Install the driver for this hardware ID'),
        (29, N'Turned off in the firmware',              N'Turn it on in the BIOS if it should be on'),
        (31, N'Windows can''t load its driver',          N'Update the driver'),
        (32, N'Driver''s service is disabled',           N'Reinstall the driver'),
        (33, N'Resources can''t be determined',          N'Check the hardware'),
        (34, N'Needs its settings chosen by hand',       N'Check the maker''s instructions'),
        (35, N'BIOS doesn''t describe it',               N'Update the BIOS'),
        (37, N'Driver failed to start',                  N'Reinstall the driver'),
        (38, N'Old driver still in memory',              N'Restart the device'),
        (39, N'Driver missing or damaged',               N'Reinstall the driver'),
        (40, N'Damaged driver settings',                 N'Reinstall the driver'),
        (41, N'Driver loaded, hardware not found',       N'Check the hardware, then the driver'),
        (43, N'Stopped after reporting a problem',       N'Update the driver; if it stays, check the hardware'),
        (44, N'Stopped by a program or service',         N'Restart the device'),
        (47, N'Set for safe removal',                    N'Plug it in again'),
        (48, N'Driver blocked by Windows',               N'Get a newer driver'),
        (49, N'Registry is too big',                     N'Remove parts no longer used'),
        (50, N'Waiting on its settings',                 N'Restart the device'),
        (51, N'Waiting on another part',                 N'Fix the other part first'),
        (52, N'Driver isn''t signed',                    N'Get a signed driver'),
        (53, N'Held by the Windows kernel debugger',     N'Turn off kernel debugging'),
        (54, N'Failed, being reset',                     N'Restart the device')
    ) AS c (Code, Problem, Fix)
),
Parts AS (
    SELECT p.ResourceID, p.ConfigManagerErrorCode0 AS Code, p.TimeStamp,
           NULLIF(LTRIM(RTRIM(p.Name0)), N'') AS PartName,
           -- Bus\part, without the instance after the second backslash and without the subsystem and revision.
           LEFT(h.BusAndPart, CHARINDEX(N'&SUBSYS_', h.BusAndPart + N'&SUBSYS_') - 1) AS HardwareId
    FROM #Problems AS p
    CROSS APPLY (SELECT ISNULL(p.DeviceID0, N'') + N'\\' AS Id) AS i
    CROSS APPLY (SELECT LEFT(i.Id, CHARINDEX(N'\', i.Id, CHARINDEX(N'\', i.Id) + 1) - 1) AS BusAndPart) AS h
),
Device_rows AS (
    SELECT
        m.ResourceID,
        m.Device,
        ISNULL(mn.Model, N'Unknown') AS Model,
        NULLIF(LTRIM(RTRIM(u.TopConsoleUser0)), N'') AS TopUser,
        CASE WHEN p.ResourceID IS NULL THEN 0 ELSE 1 END AS HasPart,
        p.PartName,
        p.HardwareId,
        p.Code,
        COALESCE(c.Problem, N'Device Manager code ' + CAST(p.Code AS nvarchar(10))) AS Problem,
        COALESCE(c.Fix, N'Look the code up at Microsoft') AS Fix,
        CASE WHEN rp.ResourceID IS NULL THEN 1 ELSE 0 END AS NoData,
        CASE WHEN p.Code IN (22, 29) THEN 1 ELSE 0 END AS IsDisabled,
        rp.TimeStamp AS InventoryAt
    FROM #Members AS m
    LEFT JOIN #Models AS mn ON mn.ResourceID = m.ResourceID
    LEFT JOIN #Usage AS u ON u.ResourceID = m.ResourceID
    LEFT JOIN #Reported AS rp ON rp.ResourceID = m.ResourceID
    LEFT JOIN Parts AS p ON p.ResourceID = m.ResourceID
    LEFT JOIN Codes AS c ON c.Code = p.Code
),
Numbered AS (
    SELECT d.Device, d.Model, d.TopUser, d.HasPart, d.PartName, d.HardwareId, d.Code, d.Problem, d.Fix, d.NoData, d.IsDisabled, d.InventoryAt,
           ROW_NUMBER() OVER (PARTITION BY d.ResourceID ORDER BY CASE WHEN d.HasPart = 1 AND d.IsDisabled = 0 THEN 0 ELSE 1 END, d.HardwareId) AS DeviceRow
    FROM Device_rows AS d
)
SELECT
    n.Device, n.Model, n.TopUser,
    ISNULL(n.PartName, N'Unknown part') AS PartName,
    n.HardwareId, n.Code, n.Problem, n.Fix, n.InventoryAt,
    CASE WHEN n.HasPart = 1 AND n.IsDisabled = 0 THEN 1 ELSE 0 END AS IsProblem,
    CASE WHEN n.HasPart = 1 AND n.IsDisabled = 1 THEN 1 ELSE 0 END AS IsDisabled,
    CASE WHEN n.HasPart = 1 AND n.IsDisabled = 0 AND n.Code = 28 THEN 1 ELSE 0 END AS IsNoDriver,
    CASE WHEN n.DeviceRow = 1 THEN 1 ELSE 0 END AS IsDevice,
    CASE WHEN n.DeviceRow = 1 AND n.HasPart = 1 AND n.IsDisabled = 0 THEN 1 ELSE 0 END AS IsProblemDevice,
    CASE WHEN n.DeviceRow = 1 AND n.NoData = 1 THEN 1 ELSE 0 END AS IsNoData
FROM Numbered AS n
ORDER BY CASE WHEN n.HasPart = 1 AND n.IsDisabled = 0 THEN 0 WHEN n.HasPart = 1 THEN 1 ELSE 2 END, n.Device, n.HardwareId;

DROP TABLE IF EXISTS #Members, #Models, #Problems, #Reported, #Usage;
