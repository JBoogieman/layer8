/*
Purpose:    Valid client devices in the collection with who uses them: primary users, last signed-in user, the person with the
            most sign-in time, how many people sign in, model and serial. One Totals row for the tiles, then one row per
            device, at most 5,000. @UserName finds a person's computers, @Find a device by name, model or serial number.
Parameters: @UserSIDs, @CollID, @UserName (part of a user name, may be blank), @Find (part of a device name, model or serial
            number, may be blank), @Show (All, Shared or NoUser)
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001', @UserName nvarchar(200) = N'', @Find nvarchar(200) = N'', @Show nvarchar(10) = N'All';
Times:      SYSTEM_CONSOLE_USER.LastConsoleUse0 (the newest of any user's) is the device's own local time, as
            Windows recorded it.
Tier:       default
Notes:      Primary users = active user device affinity (UserMachineRelationship, RelationActive = 1), all of
            them, joined with "; ". Last signed-in user = discovery (R_System.User_Name0). Shared = two or more people sign in
            at the console and nobody has two thirds of the time. No user known = hardware inventory names nobody at the
            console; the totals row counts the whole collection, whatever is typed.
Speed:      Members first, then each ConfigMgr function read once into a temp table (members only).
*/
SET NOCOUNT ON;
DROP TABLE IF EXISTS #Members, #Models, #Bios, #Primary, #Console, #Rows;

SELECT sys.ResourceID, sys.Name0 AS Device,
       CASE WHEN sys.User_Name0 IS NULL THEN NULL ELSE CONCAT(sys.User_Domain0 + N'\', sys.User_Name0) END AS LastUser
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
SELECT mn.ResourceID, mn.Model
INTO #Models
FROM ModelNames AS mn
WHERE mn.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Models ON #Models (ResourceID);

SELECT x.ResourceID, MAX(NULLIF(LTRIM(RTRIM(x.SerialNumber0)), N'')) AS Serial
INTO #Bios
FROM dbo.fn_rbac_GS_PC_BIOS(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
GROUP BY x.ResourceID
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Bios ON #Bios (ResourceID);

SELECT umr.MachineResourceID AS ResourceID,
       STRING_AGG(CAST(umr.UniqueUserName AS nvarchar(max)), N'; ') WITHIN GROUP (ORDER BY umr.UniqueUserName) AS PrimaryUsers
INTO #Primary
FROM dbo.fn_rbac_UserMachineRelationship(@UserSIDs) AS umr
WHERE umr.RelationActive = 1
  AND umr.MachineResourceID IN (SELECT m.ResourceID FROM #Members AS m)
GROUP BY umr.MachineResourceID
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Primary ON #Primary (ResourceID);

SELECT p.ResourceID, COUNT(*) AS People, MAX(p.LastUse) AS LastConsoleUse, MAX(p.Minutes) AS TopMinutes, SUM(p.Minutes) AS AllMinutes
INTO #Console
FROM (
    SELECT x.ResourceID, x.SystemConsoleUser0 AS UserName, MAX(x.LastConsoleUse0) AS LastUse, SUM(CAST(x.TotalUserConsoleMinutes0 AS bigint)) AS Minutes
    FROM dbo.fn_rbac_GS_SYSTEM_CONSOLE_USER(@UserSIDs) AS x
    WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
      AND NULLIF(LTRIM(RTRIM(x.SystemConsoleUser0)), N'') IS NOT NULL
    GROUP BY x.ResourceID, x.SystemConsoleUser0
) AS p
GROUP BY p.ResourceID
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Console ON #Console (ResourceID);

SELECT m.Device, pu.PrimaryUsers, m.LastUser, NULLIF(LTRIM(RTRIM(cu.TopConsoleUser0)), N'') AS TopConsoleUser,
       ISNULL(c.People, 0) AS People,
       CASE WHEN c.AllMinutes > 0 THEN CAST(c.TopMinutes * 1.0 / c.AllMinutes AS decimal(5, 3)) END AS TopShare,
       c.LastConsoleUse, mn.Model, b.Serial,
       CASE WHEN c.People >= 2 AND c.TopMinutes * 3 < c.AllMinutes * 2 THEN 1 ELSE 0 END AS IsShared,
       CASE WHEN c.ResourceID IS NULL AND NULLIF(LTRIM(RTRIM(cu.TopConsoleUser0)), N'') IS NULL THEN 1 ELSE 0 END AS IsNoUser
INTO #Rows
FROM #Members AS m
LEFT JOIN #Primary AS pu ON pu.ResourceID = m.ResourceID
LEFT JOIN #Console AS c ON c.ResourceID = m.ResourceID
LEFT JOIN #Models AS mn ON mn.ResourceID = m.ResourceID
LEFT JOIN #Bios AS b ON b.ResourceID = m.ResourceID
LEFT JOIN dbo.fn_rbac_GS_SYSTEM_CONSOLE_USAGE(@UserSIDs) AS cu ON cu.ResourceID = m.ResourceID
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));

WITH pat AS (
    SELECT LTRIM(RTRIM(ISNULL(@UserName, N''))) AS UserTyped, LTRIM(RTRIM(ISNULL(@Find, N''))) AS FindTyped,
           -- A name in double quotes, as a click fills it in, means exactly that name; anything else, any part of it.
           CASE WHEN LTRIM(RTRIM(ISNULL(@UserName, N''))) LIKE N'"_%"' THEN REPLACE(REPLACE(REPLACE(REPLACE(SUBSTRING(LTRIM(RTRIM(ISNULL(@UserName, N''))), 2, LEN(LTRIM(RTRIM(ISNULL(@UserName, N'')))) - 2), N'!', N'!!'), N'%', N'!%'), N'_', N'!_'), N'[', N'![')
                ELSE N'%' + REPLACE(REPLACE(REPLACE(REPLACE(LTRIM(RTRIM(ISNULL(@UserName, N''))), N'!', N'!!'), N'%', N'!%'), N'_', N'!_'), N'[', N'![') + N'%' END AS UserPattern,
           CASE WHEN LTRIM(RTRIM(ISNULL(@Find, N''))) LIKE N'"_%"' THEN REPLACE(REPLACE(REPLACE(REPLACE(SUBSTRING(LTRIM(RTRIM(ISNULL(@Find, N''))), 2, LEN(LTRIM(RTRIM(ISNULL(@Find, N'')))) - 2), N'!', N'!!'), N'%', N'!%'), N'_', N'!_'), N'[', N'![')
                ELSE N'%' + REPLACE(REPLACE(REPLACE(REPLACE(LTRIM(RTRIM(ISNULL(@Find, N''))), N'!', N'!!'), N'%', N'!%'), N'_', N'!_'), N'[', N'![') + N'%' END AS FindPattern
),
Found AS (
    SELECT TOP (5000)
        r.Device, r.PrimaryUsers, r.LastUser, r.TopConsoleUser, r.People, r.TopShare, r.LastConsoleUse, r.Model, r.Serial
    FROM #Rows AS r
    CROSS JOIN pat
    WHERE (ISNULL(@Show, N'All') = N'All' OR (@Show = N'Shared' AND r.IsShared = 1) OR (@Show = N'NoUser' AND r.IsNoUser = 1))
      AND (pat.FindTyped = N''
           OR r.Device LIKE pat.FindPattern ESCAPE N'!'
           OR r.Model LIKE pat.FindPattern ESCAPE N'!'
           OR r.Serial LIKE pat.FindPattern ESCAPE N'!')
      AND (pat.UserTyped = N''
           OR r.PrimaryUsers LIKE pat.UserPattern ESCAPE N'!'
           -- An exact name can be one of several primary users.
           OR (LEFT(pat.UserTyped, 1) = N'"' AND CONCAT(N'; ', r.PrimaryUsers, N'; ') LIKE CONCAT(N'%; ', pat.UserPattern, N'; %') ESCAPE N'!')
           OR r.LastUser LIKE pat.UserPattern ESCAPE N'!'
           OR r.TopConsoleUser LIKE pat.UserPattern ESCAPE N'!')
    ORDER BY r.Device
)
SELECT N'Totals' AS Section, NULL AS Device, NULL AS PrimaryUsers, NULL AS LastUser, NULL AS TopConsoleUser, NULL AS People, NULL AS TopShare,
       NULL AS LastConsoleUse, NULL AS Model, NULL AS Serial,
       COUNT(*) AS AllDevices, ISNULL(SUM(r.IsShared), 0) AS SharedDevices, ISNULL(SUM(r.IsNoUser), 0) AS NoUserDevices
FROM #Rows AS r
UNION ALL
SELECT N'Device', f.Device, f.PrimaryUsers, f.LastUser, f.TopConsoleUser, f.People, f.TopShare, f.LastConsoleUse, f.Model, f.Serial, NULL, NULL, NULL
FROM Found AS f
ORDER BY Section DESC, Device;

DROP TABLE IF EXISTS #Members, #Models, #Bios, #Primary, #Console, #Rows;
