/*
Purpose:    One row per valid client device in the collection: its age, where it is in its life, what likely
            replaced it, and its generation's figures (how many left over the window, how many arrived, how old
            they are). The report groups the rows by model family and generation.
Parameters: @UserSIDs, @CollID, @IdleDays (text; days without contact before a device counts as gone quiet, 30
            if blank), @WindowDays (text; how far back to look, 90 if blank: set it to the site's Delete Aged
            Discovery Data setting, since a device quiet for longer may already be deleted)
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001', @IdleDays nvarchar(5) = N'30', @WindowDays nvarchar(5) = N'90';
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
Speed:      Everything starts from the collection's valid clients (Members). Only the serial-number check looks
            past the collection, and only for the members' own serial numbers. At a 25,000-device site the old
            shape (site-wide sign-in and serial passes) ran past the 5-minute report timeout for a 900-device
            collection (Dec 2026). Same rows and values as before.
*/
WITH
--#include ModelNames
, Span AS (
    SELECT ISNULL(NULLIF(TRY_CAST(@IdleDays AS int), 0), 30) AS IdleDays,
           ISNULL(NULLIF(TRY_CAST(@WindowDays AS int), 0), 90) AS WindowDays
),
Members AS (
    -- The collection's valid clients: every other step works from these, not the whole site.
    SELECT sys.ResourceID, sys.Name0 AS Device, sys.Creation_Date0 AS FirstSeen
    FROM dbo.fn_rbac_FullCollectionMembership(@UserSIDs) AS fcm
    INNER JOIN dbo.fn_rbac_R_System(@UserSIDs) AS sys
        ON sys.ResourceID = fcm.ResourceID
    WHERE fcm.CollectionID = @CollID
      AND sys.Client0 = 1
      AND ISNULL(sys.Obsolete0, 0) = 0
      AND ISNULL(sys.Decommissioned0, 0) = 0
),
Base AS (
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
    FROM Members AS m
    LEFT JOIN ModelNames AS mn
        ON mn.ResourceID = m.ResourceID
    LEFT JOIN dbo.fn_rbac_GS_COMPUTER_SYSTEM_PRODUCT(@UserSIDs) AS csp
        ON csp.ResourceID = m.ResourceID
    LEFT JOIN dbo.fn_rbac_GS_PC_BIOS(@UserSIDs) AS bios
        ON bios.ResourceID = m.ResourceID
    LEFT JOIN dbo.fn_rbac_GS_OPERATING_SYSTEM(@UserSIDs) AS os
        ON os.ResourceID = m.ResourceID
    LEFT JOIN dbo.fn_rbac_GS_SYSTEM_CONSOLE_USAGE(@UserSIDs) AS cu
        ON cu.ResourceID = m.ResourceID
    LEFT JOIN dbo.fn_rbac_CH_ClientSummary(@UserSIDs) AS ch
        ON ch.ResourceID = m.ResourceID
    OUTER APPLY (
        SELECT MAX(scu.LastConsoleUse0) AS LastSignIn
        FROM dbo.fn_rbac_GS_SYSTEM_CONSOLE_USER(@UserSIDs) AS scu
        WHERE scu.ResourceID = m.ResourceID
    ) AS si
),
SerialHistory AS (
    -- Every record in the site with one of the members' serial numbers: a rebuilt laptop's older record may not
    -- be in the collection. Placeholder serials some vendors and hypervisors ship would lump unrelated devices
    -- together.
    SELECT sr.Serial, MIN(sr.Creation_Date0) AS FirstSeenEver, COUNT(*) AS Records
    FROM (
        SELECT
            ISNULL(NULLIF(LTRIM(RTRIM(p.IdentifyingNumber0)), N''), bi.SerialNumber0) AS Serial,
            r.Creation_Date0
        FROM dbo.fn_rbac_GS_PC_BIOS(@UserSIDs) AS bi
        INNER JOIN dbo.fn_rbac_R_System(@UserSIDs) AS r
            ON r.ResourceID = bi.ResourceID
        LEFT JOIN dbo.fn_rbac_GS_COMPUTER_SYSTEM_PRODUCT(@UserSIDs) AS p
            ON p.ResourceID = bi.ResourceID
    ) AS sr
    WHERE sr.Serial IN (SELECT b.Serial FROM Base AS b)
      AND sr.Serial NOT IN (N'0', N'None', N'Default string', N'To be filled by O.E.M.', N'System Serial Number', N'Not Specified')
    GROUP BY sr.Serial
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
    FROM Base AS b
    CROSS JOIN Span AS s
    LEFT JOIN SerialHistory AS sh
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
        CAST(DATEDIFF(DAY, d.FirstSeenEver, GETUTCDATE()) / 365.25 AS decimal(4, 1)) AS AgeYears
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
ORDER BY c.Family, c.Generation, c.Device
-- The newer row estimates, whatever the site database is set to. With the legacy estimator (a database option some
-- sites turn on) this query's plan for the ConfigMgr security functions took minutes even for 600 devices; with
-- this hint, under a second (Dec 2026). A hint only: the rows are the same.
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'))
