/*
Purpose:    Every device record in the collection that needs a look before the numbers in other reports can be
            trusted: no client, obsolete or decommissioned, a name or serial number shared with another record,
            an inactive client, no contact in @Days days, or no Active Directory sign-in in @Days days. One row
            per record (a record can have several issues), most issues first.
Parameters: @UserSIDs, @CollID, @Days (text; days without contact before a record counts as stale, 90 if blank)
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001', @Days nvarchar(5) = N'90';
Times:      LastActive = CH_ClientSummary.LastActiveTime (UTC), compared with GETUTCDATE() and shown in the database
            server's time zone. ADLastLogon = R_System.Last_Logon_Timestamp0 (from AD System Discovery, UTC, AD's
            own lastLogonTimestamp, which can lag up to 14 days), same treatment. Created = R_System.Creation_Date0
            (UTC), shown as a date.
Tier:       default (the AD column needs Active Directory System Discovery, on at most sites)
Notes:      Unlike the other reports this one reads every record, not only valid clients (V1), because the
            records V1 leaves out are what it's about. Duplicates are counted across the whole site (the records
            the reader may see), since the other copy may sit outside the collection. Serial number = the system
            product's IdentifyingNumber, else the BIOS serial (Hardware lifecycle's rule); placeholder serials some
            vendors and hypervisors ship are ignored. Nothing here is a verdict: a duplicate name can be a rebuilt
            PC whose old record hasn't aged out yet.
Speed:      Members first, then each ConfigMgr function into its own temp table; the site-wide name and serial
            counts through indexed temp tables (fast at compatibility level 110).
*/
SET NOCOUNT ON;
DROP TABLE IF EXISTS #Members, #Health, #SiteSystems, #SiteBios, #SiteSysProduct, #Names, #SiteSerials, #Serials, #Base;

-- 1. Every record in the collection.
SELECT sys.ResourceID, sys.Name0 AS Device, sys.Client0, sys.Obsolete0, sys.Decommissioned0, sys.Creation_Date0,
       sys.Last_Logon_Timestamp0, sys.Operating_System_Name_and0 AS OsName, sys.Resource_Domain_OR_Workgr0 AS Domain
INTO #Members
FROM dbo.fn_rbac_FullCollectionMembership(@UserSIDs) AS fcm
INNER JOIN dbo.fn_rbac_R_System(@UserSIDs) AS sys
    ON sys.ResourceID = fcm.ResourceID
WHERE fcm.CollectionID = @CollID
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Members ON #Members (ResourceID);

-- 2. Members' health and serials.
SELECT x.ResourceID, x.ClientActiveStatus, x.LastActiveTime
INTO #Health
FROM dbo.fn_rbac_CH_ClientSummary(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Health ON #Health (ResourceID);

-- 3. Site-wide: every record's name, and every record's serial number.
SELECT r.ResourceID, r.Name0
INTO #SiteSystems
FROM dbo.fn_rbac_R_System(@UserSIDs) AS r
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_SiteSystems ON #SiteSystems (ResourceID);

SELECT bi.ResourceID, bi.SerialNumber0
INTO #SiteBios
FROM dbo.fn_rbac_GS_PC_BIOS(@UserSIDs) AS bi
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_SiteBios ON #SiteBios (ResourceID);

SELECT p.ResourceID, p.IdentifyingNumber0
INTO #SiteSysProduct
FROM dbo.fn_rbac_GS_COMPUTER_SYSTEM_PRODUCT(@UserSIDs) AS p
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_SiteSysProduct ON #SiteSysProduct (ResourceID);

SELECT s.Name0, COUNT(*) AS Records
INTO #Names
FROM #SiteSystems AS s
WHERE s.Name0 IS NOT NULL
GROUP BY s.Name0;
CREATE CLUSTERED INDEX IX_Names ON #Names (Name0);

SELECT bi.ResourceID, ISNULL(NULLIF(LTRIM(RTRIM(p.IdentifyingNumber0)), N''), bi.SerialNumber0) AS Serial
INTO #SiteSerials
FROM #SiteBios AS bi
LEFT JOIN #SiteSysProduct AS p
    ON p.ResourceID = bi.ResourceID;
CREATE CLUSTERED INDEX IX_SiteSerials ON #SiteSerials (Serial);

SELECT ss.Serial, COUNT(DISTINCT ss.ResourceID) AS Records
INTO #Serials
FROM #SiteSerials AS ss
WHERE ss.Serial IS NOT NULL
  AND ss.Serial NOT IN (N'0', N'None', N'Default string', N'To be filled by O.E.M.', N'System Serial Number', N'Not Specified')
GROUP BY ss.Serial
HAVING COUNT(DISTINCT ss.ResourceID) > 1;
CREATE CLUSTERED INDEX IX_Serials ON #Serials (Serial);

-- 4. One row per member with its flags.
SELECT
    m.ResourceID, m.Device, m.Domain, m.OsName, m.Creation_Date0, m.Last_Logon_Timestamp0,
    h.LastActiveTime,
    CASE WHEN ISNULL(m.Client0, 0) = 0 THEN 1 ELSE 0 END AS IsNoClient,
    CASE WHEN ISNULL(m.Obsolete0, 0) = 1 OR ISNULL(m.Decommissioned0, 0) = 1 THEN 1 ELSE 0 END AS IsObsolete,
    CASE WHEN ISNULL(m.Obsolete0, 0) = 1 THEN N'obsolete' WHEN ISNULL(m.Decommissioned0, 0) = 1 THEN N'decommissioned' END AS ObsoleteText,
    ISNULL(n.Records, 1) AS NameRecords,
    ss.Serial,
    ISNULL(sr.Records, 1) AS SerialRecords,
    CASE WHEN m.Client0 = 1 AND ISNULL(m.Obsolete0, 0) = 0 AND ISNULL(m.Decommissioned0, 0) = 0 AND h.ClientActiveStatus = 0 THEN 1 ELSE 0 END AS IsInactive,
    CASE WHEN m.Client0 = 1 AND ISNULL(m.Obsolete0, 0) = 0 AND ISNULL(m.Decommissioned0, 0) = 0 AND h.ResourceID IS NULL THEN 1 ELSE 0 END AS IsNoHealth,
    CASE WHEN h.LastActiveTime < DATEADD(DAY, -d.Days, GETUTCDATE()) THEN 1 ELSE 0 END AS IsNotSeen,
    CASE WHEN m.Last_Logon_Timestamp0 < DATEADD(DAY, -d.Days, GETUTCDATE()) THEN 1 ELSE 0 END AS IsADStale,
    d.Days
INTO #Base
FROM #Members AS m
CROSS JOIN (SELECT ISNULL(NULLIF(TRY_CAST(@Days AS int), 0), 90) AS Days) AS d
LEFT JOIN #Health AS h
    ON h.ResourceID = m.ResourceID
LEFT JOIN #Names AS n
    ON n.Name0 = m.Device
LEFT JOIN #SiteSerials AS ss
    ON ss.ResourceID = m.ResourceID
LEFT JOIN #Serials AS sr
    ON sr.Serial = ss.Serial;

-- 5. Records with at least one issue.
WITH Flagged AS (
    SELECT
        b.ResourceID, b.Device, b.Domain, b.OsName, b.Creation_Date0, b.Last_Logon_Timestamp0, b.LastActiveTime,
        b.IsNoClient, b.IsObsolete, b.ObsoleteText, b.NameRecords, b.Serial, b.SerialRecords, b.IsInactive, b.IsNoHealth,
        b.IsNotSeen, b.IsADStale, b.Days,
        CASE WHEN b.NameRecords > 1 OR b.SerialRecords > 1 THEN 1 ELSE 0 END AS IsDuplicate,
        CASE WHEN b.IsInactive = 1 OR b.IsNotSeen = 1 OR b.IsADStale = 1 THEN 1 ELSE 0 END AS IsStale
    FROM #Base AS b
)
SELECT
    f.Device,
    STUFF(CASE WHEN f.IsNoClient = 1 THEN N'; no client' ELSE N'' END
        + CASE WHEN f.IsObsolete = 1 THEN N'; ' + f.ObsoleteText ELSE N'' END
        + CASE WHEN f.NameRecords > 1 THEN N'; name on ' + CAST(f.NameRecords AS nvarchar(10)) + N' records' ELSE N'' END
        + CASE WHEN f.SerialRecords > 1 THEN N'; serial on ' + CAST(f.SerialRecords AS nvarchar(10)) + N' records' ELSE N'' END
        + CASE WHEN f.IsInactive = 1 THEN N'; inactive client' ELSE N'' END
        + CASE WHEN f.IsNoHealth = 1 THEN N'; no health data' ELSE N'' END
        + CASE WHEN f.IsNotSeen = 1 THEN N'; no contact in ' + CAST(f.Days AS nvarchar(10)) + N' days' ELSE N'' END
        + CASE WHEN f.IsADStale = 1 THEN N'; no AD sign-in in ' + CAST(f.Days AS nvarchar(10)) + N' days' ELSE N'' END, 1, 2, N'') AS Issues,
    f.IsNoClient + f.IsObsolete + CASE WHEN f.NameRecords > 1 THEN 1 ELSE 0 END + CASE WHEN f.SerialRecords > 1 THEN 1 ELSE 0 END
        + f.IsInactive + f.IsNoHealth + f.IsNotSeen + f.IsADStale AS IssueCount,
    DATEADD(MINUTE, DATEDIFF(MINUTE, GETUTCDATE(), GETDATE()), f.LastActiveTime) AS LastActive,
    DATEADD(MINUTE, DATEDIFF(MINUTE, GETUTCDATE(), GETDATE()), f.Last_Logon_Timestamp0) AS ADLastLogon,
    CAST(f.Creation_Date0 AS date) AS Created,
    f.Serial,
    f.Domain,
    CASE WHEN f.OsName LIKE N'%Server%' THEN N'Server' WHEN f.OsName LIKE N'%Workstation%' THEN N'Workstation' ELSE ISNULL(f.OsName, N'') END AS Kind,
    f.ResourceID,
    f.IsNoClient, f.IsObsolete, f.IsDuplicate, f.IsStale, f.IsNoHealth
FROM Flagged AS f
WHERE f.IsNoClient = 1 OR f.IsObsolete = 1 OR f.IsDuplicate = 1 OR f.IsStale = 1 OR f.IsNoHealth = 1
ORDER BY IssueCount DESC, f.Device, f.ResourceID;

DROP TABLE IF EXISTS #Members, #Health, #SiteSystems, #SiteBios, #SiteSysProduct, #Names, #SiteSerials, #Serials, #Base;
