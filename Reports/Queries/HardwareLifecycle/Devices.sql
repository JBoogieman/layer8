/*
Purpose:    One row per valid client device in the collection: its age, where it is in its life, what likely
            replaced it, and its generation's figures (how many left over the window, how many arrived, how old
            they are). The report groups the rows by model family and generation.
Parameters: @UserSIDs, @CollID, @IdleDays (text; days without contact before a device counts as gone quiet, 30
            if blank), @WindowDays (text; how far back to look, 90 if blank: set it to the site's Delete Aged
            Discovery Data setting, since a device quiet for longer may already be deleted), @ReplaceYears (text; the
            age at which a device is due for replacement, 5 if blank), @Price (text; price per device for the
            replacement forecast, blank for counts only)
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001', @IdleDays nvarchar(5) = N'30', @WindowDays nvarchar(5) = N'90', @ReplaceYears nvarchar(5) = N'5', @Price nvarchar(20) = N'';
Times:      FirstSeen = R_System.Creation_Date0 (UTC, compared with GETUTCDATE()). LastActive =
            CH_ClientSummary.LastActiveTime (UTC), shown in the database server's time zone. LastSignIn =
            SYSTEM_CONSOLE_USER.LastConsoleUse0, the device's local time (compared with GETDATE()).
Tier:       default
Notes:      Ported from layer8-reports' Hardware lifecycle (Nov 2026), same logic. ConfigMgr deletes devices
            that stop checking in, so it can't say how many of a generation died over years, only how many went
            quiet over the window out of how many were there. A likely replacement: a device here when the window
            began that has gone quiet, and a device that arrived in the window and is still active, with the same
            top console user; paired one to one by the closest dates. Group figures are worked out here because
            the report server has no median. A rebuild can give the same laptop a new record, so the earliest
            record with its serial number is its "first seen".
Speed:      Built in steps with temp tables (scratch space in tempdb, gone when the report's connection closes;
            ConfigMgr's own reports do the same). Each ConfigMgr function is read on its own into a small temp
            table (inventory for the collection's members only; the serial-number step reads the whole site), and
            the joins run over the temp tables. Joined directly, SQL Server's older row estimates (compatibility
            level 110 or the legacy estimator, common on ConfigMgr databases) picked plans that ran past the
            5-minute timeout on All Systems at a 25,000-device site (Dec 2026). Same rows and values as before.
*/
SET NOCOUNT ON;
DROP TABLE IF EXISTS #Members, #Models, #SysProduct, #Bios, #OS, #Usage, #Health, #SignIns, #Base, #SiteBios, #SiteSystems, #SiteSysProduct, #SiteSerials, #MemberSerials, #Serials;

-- 1. The collection's valid clients. Step 2 reads ConfigMgr's inventory only for these.
SELECT sys.ResourceID, sys.Name0 AS Device, sys.Creation_Date0 AS FirstSeen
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

-- 2. One temp table per inventory source, each read once. All rows a member has, as the joins below expect.
WITH
--#include ModelNames
SELECT mn.ResourceID, mn.Manufacturer, mn.Model, mn.Family, mn.Generation
INTO #Models
FROM ModelNames AS mn
WHERE mn.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Models ON #Models (ResourceID);

SELECT x.ResourceID, x.IdentifyingNumber0
INTO #SysProduct
FROM dbo.fn_rbac_GS_COMPUTER_SYSTEM_PRODUCT(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_SysProduct ON #SysProduct (ResourceID);

SELECT x.ResourceID, x.SerialNumber0, x.SMBIOSBIOSVersion0
INTO #Bios
FROM dbo.fn_rbac_GS_PC_BIOS(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Bios ON #Bios (ResourceID);

SELECT x.ResourceID, x.InstallDate0
INTO #OS
FROM dbo.fn_rbac_GS_OPERATING_SYSTEM(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_OS ON #OS (ResourceID);

SELECT x.ResourceID, x.TopConsoleUser0
INTO #Usage
FROM dbo.fn_rbac_GS_SYSTEM_CONSOLE_USAGE(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Usage ON #Usage (ResourceID);

SELECT x.ResourceID, x.LastActiveTime
INTO #Health
FROM dbo.fn_rbac_CH_ClientSummary(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Health ON #Health (ResourceID);

SELECT x.ResourceID, MAX(x.LastConsoleUse0) AS LastSignIn
INTO #SignIns
FROM dbo.fn_rbac_GS_SYSTEM_CONSOLE_USER(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
GROUP BY x.ResourceID
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_SignIns ON #SignIns (ResourceID);

-- 3. One row per member (more if a source has more than one row for it, as before).
SELECT
    m.ResourceID,
    m.Device,
    ISNULL(mn.Manufacturer, N'Unknown') AS Manufacturer,
    ISNULL(mn.Model, N'Unknown') AS Model,
    ISNULL(mn.Family, N'Unknown') AS Family,
    ISNULL(mn.Generation, N'') AS Generation,
    ISNULL(NULLIF(LTRIM(RTRIM(csp.IdentifyingNumber0)), N''), bios.SerialNumber0) AS Serial,
    m.FirstSeen,
    os.InstallDate0 AS OSInstalled,
    bios.SMBIOSBIOSVersion0 AS BiosVersion,
    ch.LastActiveTime AS LastActiveUtc,
    si.LastSignIn,
    NULLIF(LTRIM(RTRIM(cu.TopConsoleUser0)), N'') AS TopUser,
    CASE WHEN cu.ResourceID IS NULL THEN 0 ELSE 1 END AS HasConsoleUsage
INTO #Base
FROM #Members AS m
LEFT JOIN #Models AS mn
    ON mn.ResourceID = m.ResourceID
LEFT JOIN #SysProduct AS csp
    ON csp.ResourceID = m.ResourceID
LEFT JOIN #Bios AS bios
    ON bios.ResourceID = m.ResourceID
LEFT JOIN #OS AS os
    ON os.ResourceID = m.ResourceID
LEFT JOIN #Usage AS cu
    ON cu.ResourceID = m.ResourceID
LEFT JOIN #Health AS ch
    ON ch.ResourceID = m.ResourceID
LEFT JOIN #SignIns AS si
    ON si.ResourceID = m.ResourceID;

-- 4. Every record in the site with one of the members' serial numbers: a rebuilt laptop's older record may not be in
-- the collection. Placeholder serials some vendors and hypervisors ship would lump unrelated devices together.
-- Each source goes into its own temp table first, and the serials are matched through indexed temp tables: joined
-- directly at compatibility level 110, this step took over a minute on 25,000 devices.
SELECT bi.ResourceID, bi.SerialNumber0
INTO #SiteBios
FROM dbo.fn_rbac_GS_PC_BIOS(@UserSIDs) AS bi
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_SiteBios ON #SiteBios (ResourceID);

SELECT r.ResourceID, r.Creation_Date0
INTO #SiteSystems
FROM dbo.fn_rbac_R_System(@UserSIDs) AS r
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_SiteSystems ON #SiteSystems (ResourceID);

SELECT p.ResourceID, p.IdentifyingNumber0
INTO #SiteSysProduct
FROM dbo.fn_rbac_GS_COMPUTER_SYSTEM_PRODUCT(@UserSIDs) AS p
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_SiteSysProduct ON #SiteSysProduct (ResourceID);

SELECT
    ISNULL(NULLIF(LTRIM(RTRIM(p.IdentifyingNumber0)), N''), bi.SerialNumber0) AS Serial,
    r.Creation_Date0
INTO #SiteSerials
FROM #SiteBios AS bi
INNER JOIN #SiteSystems AS r
    ON r.ResourceID = bi.ResourceID
LEFT JOIN #SiteSysProduct AS p
    ON p.ResourceID = bi.ResourceID;
CREATE CLUSTERED INDEX IX_SiteSerials ON #SiteSerials (Serial);

SELECT DISTINCT b.Serial
INTO #MemberSerials
FROM #Base AS b
WHERE b.Serial IS NOT NULL;
CREATE CLUSTERED INDEX IX_MemberSerials ON #MemberSerials (Serial);

SELECT ss.Serial, MIN(ss.Creation_Date0) AS FirstSeenEver, COUNT(*) AS Records
INTO #Serials
FROM #SiteSerials AS ss
INNER JOIN #MemberSerials AS ms
    ON ms.Serial = ss.Serial
WHERE ss.Serial NOT IN (N'0', N'None', N'Default string', N'To be filled by O.E.M.', N'System Serial Number', N'Not Specified')
GROUP BY ss.Serial;

-- 5. The report's rows, from the temp tables only.
WITH
Span AS (
    SELECT ISNULL(NULLIF(TRY_CAST(@IdleDays AS int), 0), 30) AS IdleDays,
           ISNULL(NULLIF(TRY_CAST(@WindowDays AS int), 0), 90) AS WindowDays,
           ISNULL(NULLIF(TRY_CAST(@ReplaceYears AS int), 0), 5) AS ReplaceYears,
           TRY_CAST(NULLIF(REPLACE(REPLACE(LTRIM(RTRIM(@Price)), N',', N''), N'$', N''), N'') AS decimal(12, 2)) AS Price
),
Devices AS (
    SELECT
        b.ResourceID, b.Device, b.Manufacturer, b.Model, b.Family, b.Generation, b.Serial, b.FirstSeen,
        b.OSInstalled, b.BiosVersion, b.LastActiveUtc, b.LastSignIn, b.TopUser, b.HasConsoleUsage,
        sh.Records,
        ISNULL(sh.FirstSeenEver, b.FirstSeen) AS FirstSeenEver,
        -- Active: in contact recently. Gone quiet: stopped within the window, so it counts. Long gone: stopped
        -- before the window, too long ago to count fairly against the others.
        CASE
            WHEN b.LastActiveUtc IS NULL                                        THEN N'No data'
            WHEN b.LastActiveUtc >= DATEADD(DAY, -s.IdleDays, GETUTCDATE())     THEN N'Active'
            WHEN b.LastActiveUtc >= DATEADD(DAY, -s.WindowDays, GETUTCDATE())   THEN N'Gone quiet'
            ELSE N'Long gone'
        END AS Lifecycle
    FROM #Base AS b
    CROSS JOIN Span AS s
    LEFT JOIN #Serials AS sh
        ON sh.Serial = b.Serial
),
Counted AS (
    SELECT
        d.ResourceID, d.Device, d.Manufacturer, d.Model, d.Family, d.Generation, d.Serial, d.FirstSeen,
        d.OSInstalled, d.BiosVersion, d.LastActiveUtc, d.LastSignIn, d.TopUser, d.HasConsoleUsage, d.Records,
        d.FirstSeenEver, d.Lifecycle,
        -- There at the start of the window: first seen before it, and still in contact when it began.
        CASE WHEN d.FirstSeenEver < DATEADD(DAY, -s.WindowDays, GETUTCDATE()) AND d.Lifecycle IN (N'Active', N'Gone quiet')
             THEN 1 ELSE 0 END AS AtStart,
        CASE WHEN d.FirstSeenEver >= DATEADD(DAY, -s.WindowDays, GETUTCDATE()) THEN 1 ELSE 0 END AS Arrived,
        CASE WHEN d.Records > 1 THEN 1 ELSE 0 END AS Rebuilt,
        -- Left during the window: there at its start, and has since gone quiet.
        CASE WHEN d.FirstSeenEver < DATEADD(DAY, -s.WindowDays, GETUTCDATE()) AND d.Lifecycle = N'Gone quiet'
             THEN 1 ELSE 0 END AS Departed,
        CAST(DATEDIFF(DAY, d.FirstSeenEver, GETUTCDATE()) / 365.25 AS decimal(4, 1)) AS AgeYears,
        -- Months until the device reaches the replacement age (0 or less: due now).
        s.ReplaceYears * 12 - DATEDIFF(MONTH, d.FirstSeenEver, GETUTCDATE()) AS MonthsToDue
    FROM Devices AS d
    CROSS JOIN Span AS s
),
Leavers AS (
    -- Only devices that were here at the start: a loaner that came and went inside the window would otherwise take
    -- the new device, and the laptop it stood in for would show as not replaced. The GROUP BY here and in Arrivals
    -- keeps each side whole before the two are matched; without it the optimizer folds the match into the device
    -- joins and a 25,000-device site takes minutes instead of a second.
    SELECT c.ResourceID, c.TopUser, c.LastActiveUtc
    FROM Counted AS c
    WHERE c.Departed = 1 AND c.TopUser IS NOT NULL
    GROUP BY c.ResourceID, c.TopUser, c.LastActiveUtc
),
Arrivals AS (
    SELECT c.ResourceID, c.TopUser, c.FirstSeenEver, c.Device, c.Model, c.Family, c.Generation
    FROM Counted AS c
    WHERE c.Arrived = 1 AND c.Lifecycle = N'Active' AND c.TopUser IS NOT NULL
    GROUP BY c.ResourceID, c.TopUser, c.FirstSeenEver, c.Device, c.Model, c.Family, c.Generation
),
Candidates AS (
    SELECT
        o.ResourceID AS OldID,
        n.Device, n.Model, n.Family, n.Generation,
        ROW_NUMBER() OVER (PARTITION BY o.ResourceID ORDER BY ABS(DATEDIFF(HOUR, n.FirstSeenEver, o.LastActiveUtc)), n.ResourceID) AS ForOld,
        ROW_NUMBER() OVER (PARTITION BY n.ResourceID ORDER BY ABS(DATEDIFF(HOUR, n.FirstSeenEver, o.LastActiveUtc)), o.ResourceID) AS ForNew
    FROM Leavers AS o
    INNER JOIN Arrivals AS n
        ON n.TopUser = o.TopUser AND n.ResourceID <> o.ResourceID
),
Pairs AS (
    SELECT ca.OldID, ca.Device, ca.Model, ca.Family, ca.Generation
    FROM Candidates AS ca
    WHERE ca.ForOld = 1 AND ca.ForNew = 1
)
SELECT
    c.Device,
    c.Manufacturer,
    c.Family,
    c.Generation,
    c.Model,
    c.Serial,
    c.Records,
    c.FirstSeenEver,
    c.OSInstalled,
    c.BiosVersion,
    c.AgeYears,
    CASE
        WHEN c.LastActiveUtc IS NULL OR c.LastActiveUtc < DATEADD(DAY, -s.IdleDays, GETUTCDATE()) THEN N'Not seen'
        WHEN c.LastSignIn >= DATEADD(DAY, -s.IdleDays, GETDATE())                                  THEN N'In use'
        WHEN c.HasConsoleUsage = 0                                                                  THEN N'Unknown'
        ELSE N'Unused'
    END AS Status,
    c.Lifecycle,
    DATEADD(MINUTE, DATEDIFF(MINUTE, GETUTCDATE(), GETDATE()), c.LastActiveUtc) AS LastActive,
    c.TopUser,
    p.Device AS ReplacedBy,
    p.Family + CASE WHEN p.Generation = N'' THEN N'' ELSE N' ' + p.Generation END AS ReplacedByModel,
    c.Family + CASE WHEN c.Generation = N'' THEN N'' ELSE N' ' + c.Generation END AS ModelName,
    CASE WHEN c.Departed = 1 AND p.OldID IS NOT NULL THEN 1 ELSE 0 END AS Replaced,
    c.AtStart,
    c.Departed,
    c.Arrived,
    c.Rebuilt,
    s.IdleDays AS IdleDaysUsed,
    s.WindowDays AS WindowDaysUsed,
    s.WindowDays - s.IdleDays AS SpanDays,
    -- Replacement forecast: active devices only, by when they reach the replacement age.
    CASE WHEN c.Lifecycle = N'Active' THEN 1 ELSE 0 END AS InForecast,
    CASE
        WHEN c.MonthsToDue <= 0  THEN N'Due now'
        WHEN c.MonthsToDue <= 3  THEN N'In the next 3 months'
        WHEN c.MonthsToDue <= 6  THEN N'In 3 to 6 months'
        WHEN c.MonthsToDue <= 9  THEN N'In 6 to 9 months'
        WHEN c.MonthsToDue <= 12 THEN N'In 9 to 12 months'
        ELSE N'Later'
    END AS ReplaceDue,
    CASE WHEN c.MonthsToDue <= 0 THEN 0 WHEN c.MonthsToDue <= 3 THEN 1 WHEN c.MonthsToDue <= 6 THEN 2
         WHEN c.MonthsToDue <= 9 THEN 3 WHEN c.MonthsToDue <= 12 THEN 4 ELSE 5 END AS ReplaceDueSort,
    CASE WHEN c.Lifecycle = N'Active' AND c.MonthsToDue <= 0 THEN 1 ELSE 0 END AS IsDueNow,
    CASE WHEN c.Lifecycle = N'Active' AND c.MonthsToDue <= 12 THEN 1 ELSE 0 END AS IsDueYear,
    CASE WHEN c.Lifecycle = N'Active' AND c.MonthsToDue <= 12 THEN s.Price END AS CostYear,
    s.Price AS PriceUsed,
    s.ReplaceYears AS ReplaceYearsUsed,
    CAST(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY c.AgeYears)
        OVER (PARTITION BY c.Family, c.Generation) AS decimal(4, 1)) AS GenMedianAge,
    -- The share of those here at the start that left, scaled to a year. A device counts as left once it's been quiet
    -- IdleDays, so the departures seen are (WindowDays - IdleDays) days' worth.
    CAST(100.0 * SUM(c.Departed) OVER (PARTITION BY c.Family, c.Generation)
        / NULLIF(SUM(c.AtStart) OVER (PARTITION BY c.Family, c.Generation), 0)
        * 365.0 / NULLIF(s.WindowDays - s.IdleDays, 0) AS decimal(7, 1)) AS GenDepartedPerYear
FROM Counted AS c
CROSS JOIN Span AS s
LEFT JOIN Pairs AS p
    ON p.OldID = c.ResourceID
ORDER BY c.Family, c.Generation, c.Device;

DROP TABLE IF EXISTS #Members, #Models, #SysProduct, #Bios, #OS, #Usage, #Health, #SignIns, #Base, #SiteBios, #SiteSystems, #SiteSysProduct, #SiteSerials, #MemberSerials, #Serials;
