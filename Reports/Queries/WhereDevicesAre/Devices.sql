/*
Purpose:    Where the collection's devices are, grouped the way the reader picks (boundary group, Active Directory
            site, IP subnet or OU): one row per device and place, with whether it's online now. A device on several
            subnets has a row for each.
Parameters: @UserSIDs, @CollID, @GroupBy (BoundaryGroup, ADSite, Subnet or OU; BoundaryGroup if blank)
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001', @GroupBy nvarchar(20) = N'BoundaryGroup';
Times:      LastActive = CH_ClientSummary.LastActiveTime (UTC), shown in the database server's time zone.
Tier:       default (OU needs Active Directory System Discovery)
Notes:      Boundary group, online and on the internet come from the client's own connection to its management point
            (CombinedDeviceResources), so a device that hasn't connected lately shows its last known group or none.
            A device can be in several boundary groups; ConfigMgr stores them as one list, shown as is. Site and
            subnets come from discovery (the client's heartbeat). OU = the deepest one discovery found.
Speed:      Members first, then each ConfigMgr function read once into a temp table (members only); subnets and OUs
            are read only when picked.
*/
SET NOCOUNT ON;
DROP TABLE IF EXISTS #Members, #Combined, #Health, #Places;

SELECT sys.ResourceID, sys.Name0 AS Device, sys.AD_Site_Name0 AS ADSite, sys.User_Name0 AS LastUser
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

SELECT x.MachineID AS ResourceID, NULLIF(LTRIM(RTRIM(x.BoundaryGroups)), N'') AS BoundaryGroups, x.CNIsOnline, x.CNIsOnInternet
INTO #Combined
FROM dbo.fn_rbac_CombinedDeviceResources(@UserSIDs) AS x
WHERE x.MachineID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Combined ON #Combined (ResourceID);

SELECT x.ResourceID, x.LastActiveTime, x.ClientActiveStatus
INTO #Health
FROM dbo.fn_rbac_CH_ClientSummary(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Health ON #Health (ResourceID);

WITH Found AS (
    SELECT x.ResourceID, x.IP_Subnets0 AS Place
    FROM dbo.fn_rbac_RA_System_IPSubnets(@UserSIDs) AS x
    WHERE @GroupBy = N'Subnet'
      AND x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
    UNION
    SELECT o.ResourceID, o.Place
    FROM (
        SELECT x.ResourceID, x.System_OU_Name0 AS Place,
               ROW_NUMBER() OVER (PARTITION BY x.ResourceID ORDER BY LEN(x.System_OU_Name0) DESC, x.System_OU_Name0) AS rn
        FROM dbo.fn_rbac_RA_System_SystemOUName(@UserSIDs) AS x
        WHERE @GroupBy = N'OU'
          AND x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
    ) AS o
    WHERE o.rn = 1
)
SELECT f.ResourceID, f.Place
INTO #Places
FROM Found AS f
WHERE f.Place IS NOT NULL
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Places ON #Places (ResourceID);

SELECT
    COALESCE(CASE WHEN @GroupBy = N'ADSite' THEN NULLIF(LTRIM(RTRIM(m.ADSite)), N'')
                  WHEN @GroupBy IN (N'Subnet', N'OU') THEN p.Place
                  ELSE c.BoundaryGroups END, N'(none known)') AS Place,
    m.Device,
    m.ResourceID,
    c.BoundaryGroups,
    m.ADSite,
    CASE WHEN c.CNIsOnline = 1 THEN N'Online' WHEN c.CNIsOnline = 0 THEN N'Offline' ELSE N'Unknown' END AS OnlineNow,
    CASE WHEN c.CNIsOnline = 1 THEN 1 ELSE 0 END AS IsOnline,
    CASE WHEN c.CNIsOnInternet = 1 THEN N'Yes' ELSE N'' END AS Internet,
    -- Counted once per device, on its first row, so the tiles don't count a device twice.
    CASE WHEN ROW_NUMBER() OVER (PARTITION BY m.ResourceID ORDER BY p.Place) = 1 THEN 1 ELSE 0 END AS OneRow,
    CASE WHEN c.CNIsOnline = 1 AND ROW_NUMBER() OVER (PARTITION BY m.ResourceID ORDER BY p.Place) = 1 THEN 1 ELSE 0 END AS OnlineOnce,
    CASE WHEN c.CNIsOnInternet = 1 AND ROW_NUMBER() OVER (PARTITION BY m.ResourceID ORDER BY p.Place) = 1 THEN 1 ELSE 0 END AS InternetOnce,
    CASE WHEN c.BoundaryGroups IS NULL AND h.ClientActiveStatus = 1 AND ROW_NUMBER() OVER (PARTITION BY m.ResourceID ORDER BY p.Place) = 1 THEN 1 ELSE 0 END AS NoGroupOnce,
    CASE WHEN c.CNIsOnInternet = 1 THEN 1 ELSE 0 END AS IsInternet,
    CASE WHEN c.BoundaryGroups IS NULL AND h.ClientActiveStatus = 1 THEN 1 ELSE 0 END AS IsNoGroup,
    m.LastUser,
    DATEADD(MINUTE, DATEDIFF(MINUTE, GETUTCDATE(), GETDATE()), h.LastActiveTime) AS LastActive
FROM #Members AS m
LEFT JOIN #Combined AS c ON c.ResourceID = m.ResourceID
LEFT JOIN #Health AS h ON h.ResourceID = m.ResourceID
LEFT JOIN #Places AS p ON p.ResourceID = m.ResourceID
ORDER BY Place, m.Device;

DROP TABLE IF EXISTS #Members, #Combined, #Health, #Places;
