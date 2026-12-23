/*
Purpose:    User profiles left on each device in the collection by people who no longer sign in to it: how many
            profiles a device holds, which ones look old, and how full C: is. Most old profiles first.
Parameters: @UserSIDs, @CollID, @Days (text; days without a sign-in before a profile counts as old, 60 if blank)
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001', @Days nvarchar(5) = N'60';
Times:      Sign-ins = SYSTEM_CONSOLE_USER.LastConsoleUse0 and SYSTEM_CONSOLE_USAGE.SecurityLogStartDate0, the
            device's own local time, compared with GETDATE(). InventoryAt = USER_PROFILE.TimeStamp, the site
            server's local time, shown as is.
Tier:       default
Notes:      Windows' own "last used" date for a profile isn't used: ConfigMgr doesn't collect it by default, and
            Windows updates touch it on every profile. A profile is old when its owner last signed in more than
            @Days days ago, or isn't in the device's sign-in record and that record goes back at least @Days days.
            When the record is shorter than that, the profile is "can't tell". Sign-ins are the console sign-ins
            ConfigMgr reads from the Security log, so someone who only uses Remote Desktop can look old. ConfigMgr
            records every local account's sign-ins as one name (DEVICE\local_users), so when a local account signed in
            within @Days, a profile that no domain sign-in explains is "can't tell" rather than old. The owner
            comes from the profile's SID when Active Directory User Discovery knows it, else from the folder name
            (C:\Users\jsmith.CONTOSO is jsmith). Windows' own profiles (Special0 = 1), and any outside \Users\, are
            left out. Profile sizes aren't collected. Nothing here deletes anything.
Speed:      Members first, then each ConfigMgr function read once into a temp table (members only).
*/
SET NOCOUNT ON;
DROP TABLE IF EXISTS #Members, #Profiles, #Owners, #SignIns, #Usage, #Disk, #Judged;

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

SELECT x.ResourceID, x.SID0 AS Sid, x.TimeStamp,
       RIGHT(x.LocalPath0, CHARINDEX(N'\', REVERSE(x.LocalPath0) + N'\') - 1) AS Folder
INTO #Profiles
FROM dbo.fn_rbac_GS_USER_PROFILE(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
  AND ISNULL(x.Special0, 0) = 0
  AND x.LocalPath0 LIKE N'%\Users\%'
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Profiles ON #Profiles (ResourceID);

SELECT x.SID0 AS Sid, MAX(x.Unique_User_Name0) AS UserName
INTO #Owners
FROM dbo.fn_rbac_R_User(@UserSIDs) AS x
WHERE x.SID0 IN (SELECT p.Sid FROM #Profiles AS p)
  AND x.Unique_User_Name0 IS NOT NULL
GROUP BY x.SID0
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Owners ON #Owners (Sid);

-- The short name (after the domain) is what a profile folder is named for.
SELECT x.ResourceID,
       CAST(RIGHT(x.SystemConsoleUser0, CHARINDEX(N'\', REVERSE(x.SystemConsoleUser0) + N'\') - 1) AS nvarchar(256)) AS ShortName,
       MAX(x.LastConsoleUse0) AS LastUse
INTO #SignIns
FROM dbo.fn_rbac_GS_SYSTEM_CONSOLE_USER(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
  AND x.SystemConsoleUser0 IS NOT NULL
GROUP BY x.ResourceID, CAST(RIGHT(x.SystemConsoleUser0, CHARINDEX(N'\', REVERSE(x.SystemConsoleUser0) + N'\') - 1) AS nvarchar(256))
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_SignIns ON #SignIns (ResourceID, ShortName);

SELECT x.ResourceID, x.SecurityLogStartDate0
INTO #Usage
FROM dbo.fn_rbac_GS_SYSTEM_CONSOLE_USAGE(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Usage ON #Usage (ResourceID);

SELECT x.ResourceID, x.FreeSpace0, x.Size0
INTO #Disk
FROM dbo.fn_rbac_GS_LOGICAL_DISK(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
  AND x.DeviceID0 = N'C:'
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Disk ON #Disk (ResourceID);

WITH Named AS (
    SELECT p.ResourceID, p.TimeStamp, p.Folder,
           -- The owner's short name by SID, else the folder without its ".DOMAIN" or ".000" ending.
           CAST(COALESCE(RIGHT(o.UserName, CHARINDEX(N'\', REVERSE(o.UserName) + N'\') - 1),
                         LEFT(p.Folder, CHARINDEX(N'.', p.Folder + N'.') - 1)) AS nvarchar(256)) AS ShortName
    FROM #Profiles AS p
    LEFT JOIN #Owners AS o ON o.Sid = p.Sid
),
Used AS (
    SELECT n.ResourceID, n.Folder, n.TimeStamp, MAX(s.LastUse) AS LastUse
    FROM Named AS n
    -- Folder as a whole too: a user name can hold a dot (jane.doe).
    LEFT JOIN #SignIns AS s ON s.ResourceID = n.ResourceID AND s.ShortName IN (n.ShortName, n.Folder)
    GROUP BY n.ResourceID, n.Folder, n.TimeStamp
)
SELECT
    u.ResourceID, u.Folder, u.TimeStamp, u.LastUse,
    CASE
        WHEN u.LastUse >= DATEADD(DAY, -d.Days, GETDATE()) THEN 0
        WHEN u.LastUse IS NOT NULL THEN 1
        WHEN lu.LastUse >= DATEADD(DAY, -d.Days, GETDATE()) THEN 2
        WHEN us.SecurityLogStartDate0 <= DATEADD(DAY, -d.Days, GETDATE()) THEN 1
        ELSE 2
    END AS Verdict   -- 0 in use, 1 old, 2 can't tell
INTO #Judged
FROM Used AS u
CROSS JOIN (SELECT ISNULL(NULLIF(TRY_CAST(@Days AS int), 0), 60) AS Days) AS d
LEFT JOIN #Usage AS us ON us.ResourceID = u.ResourceID
LEFT JOIN #SignIns AS lu ON lu.ResourceID = u.ResourceID AND lu.ShortName = N'local_users';
CREATE CLUSTERED INDEX IX_Judged ON #Judged (ResourceID);

WITH Per_device AS (
    SELECT j.ResourceID,
           COUNT(*) AS Profiles,
           SUM(CASE WHEN j.Verdict = 1 THEN 1 ELSE 0 END) AS OldProfiles,
           SUM(CASE WHEN j.Verdict = 2 THEN 1 ELSE 0 END) AS UnknownProfiles,
           MAX(j.TimeStamp) AS InventoryAt
    FROM #Judged AS j
    GROUP BY j.ResourceID
),
Old_names AS (
    SELECT j.ResourceID, STRING_AGG(CAST(j.Folder AS nvarchar(max)), N', ') WITHIN GROUP (ORDER BY j.Folder) AS Names
    FROM #Judged AS j
    WHERE j.Verdict = 1
    GROUP BY j.ResourceID
)
SELECT
    m.Device,
    ISNULL(p.Profiles, 0) AS Profiles,
    ISNULL(p.OldProfiles, 0) AS OldProfiles,
    ISNULL(p.UnknownProfiles, 0) AS UnknownProfiles,
    CASE WHEN LEN(n.Names) > 300 THEN LEFT(n.Names, 297) + N'...' ELSE n.Names END AS OldNames,
    CAST(dk.FreeSpace0 / 1024.0 AS decimal(9, 1)) AS CFreeGB,
    CAST(dk.FreeSpace0 * 1.0 / NULLIF(dk.Size0, 0) AS decimal(5, 3)) AS CFreeShare,
    DATEDIFF(DAY, us.SecurityLogStartDate0, GETDATE()) AS RecordDays,
    p.InventoryAt,
    CASE WHEN p.OldProfiles > 0 THEN 1 ELSE 0 END AS HasOld,
    CASE WHEN p.OldProfiles > 0 AND dk.FreeSpace0 < 10240 THEN 1 ELSE 0 END AS IsLowDisk,
    CASE WHEN p.ResourceID IS NULL THEN 1 ELSE 0 END AS IsNoData
FROM #Members AS m
LEFT JOIN Per_device AS p ON p.ResourceID = m.ResourceID
LEFT JOIN Old_names AS n ON n.ResourceID = m.ResourceID
LEFT JOIN #Usage AS us ON us.ResourceID = m.ResourceID
LEFT JOIN #Disk AS dk ON dk.ResourceID = m.ResourceID
ORDER BY OldProfiles DESC, CFreeGB, m.Device;

DROP TABLE IF EXISTS #Members, #Profiles, #Owners, #SignIns, #Usage, #Disk, #Judged;
