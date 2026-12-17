/*
Purpose:    One row per valid client device in the collection: its model and BIOS version, how long it takes to
            start, and how often it stopped unexpectedly. The report groups the rows by model and BIOS version.
Parameters: @UserSIDs, @CollID, @Days (text; how far back to count boots and crashes, 30 if blank)
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001', @Days nvarchar(5) = N'30';
Times:      BootStart0 and DetectedAt0 are UTC (the collector writes them so): compared with GETUTCDATE(), shown in
            the database server's time zone. BootDataFrom = the inventory row's TimeStamp, the site server's time.
Tier:       collector (Reports\Collector\Layer8-BootAndCrash.ps1 and its Layer8_Boot and Layer8_Crash classes in
            hardware inventory). Without them the query returns no rows and the report says so.
Notes:      Ported from layer8-reports' Boot times and crashes (Nov 2026), same logic. The collector's views
            are read directly, joined to the device list, which the reader's scopes already limit (see
            lint-allow.txt). Boot time is Windows' own figure (Diagnostics-Performance event 100). Medians and
            90th percentiles are worked out here because the report server has none.
*/
IF OBJECT_ID(N'dbo.v_GS_LAYER8_BOOT') IS NOT NULL AND OBJECT_ID(N'dbo.v_GS_LAYER8_CRASH') IS NOT NULL
BEGIN
    WITH
    --#include ReleaseNames
    ,
    --#include ModelNames
    , Settings AS (
        SELECT ISNULL(NULLIF(TRY_CAST(@Days AS int), 0), 30) AS Days
    ),
    Devices AS (
        SELECT
            sys.ResourceID,
            sys.Name0 AS Device,
            ISNULL(mn.Manufacturer, N'Unknown') AS Manufacturer,
            ISNULL(mn.Model, N'Unknown') AS Model,
            bios.SMBIOSBIOSVersion0 AS BiosVersion,
            COALESCE(
                CASE WHEN os.Caption0 LIKE N'%Server%' THEN REPLACE(os.Caption0, N'Microsoft ', N'') END,
                (SELECT TOP (1) rn.Release FROM ReleaseNames AS rn WHERE rn.Build = TRY_CAST(os.BuildNumber0 AS int)
                 ORDER BY CASE WHEN rn.Branch = ISNULL(sys.OSBranch01, 0) THEN 0 ELSE 1 END, rn.Branch),
                CASE WHEN TRY_CAST(os.BuildNumber0 AS int) >= 22000 THEN N'Windows 11 (build ' WHEN os.BuildNumber0 IS NOT NULL THEN N'Windows 10 (build ' END + os.BuildNumber0 + N')',
                N'Unknown') AS Windows
        FROM dbo.fn_rbac_FullCollectionMembership(@UserSIDs) AS fcm
        INNER JOIN dbo.fn_rbac_R_System(@UserSIDs) AS sys
            ON sys.ResourceID = fcm.ResourceID
        LEFT JOIN ModelNames AS mn
            ON mn.ResourceID = sys.ResourceID
        LEFT JOIN dbo.fn_rbac_GS_PC_BIOS(@UserSIDs) AS bios
            ON bios.ResourceID = sys.ResourceID
        LEFT JOIN dbo.fn_rbac_GS_OPERATING_SYSTEM(@UserSIDs) AS os
            ON os.ResourceID = sys.ResourceID
        WHERE fcm.CollectionID = @CollID
          AND sys.Client0 = 1
          AND ISNULL(sys.Obsolete0, 0) = 0
          AND ISNULL(sys.Decommissioned0, 0) = 0
    ),
    Boots AS (
        SELECT d.ResourceID, d.Model, d.BiosVersion, b.BootStart0 AS BootStart, b.BootTimeMs0 / 1000.0 AS BootSeconds
        FROM Devices AS d
        INNER JOIN dbo.v_GS_LAYER8_BOOT AS b
            ON b.ResourceID = d.ResourceID
        CROSS JOIN Settings AS s
        WHERE b.BootStart0 >= DATEADD(DAY, -s.Days, GETUTCDATE())
    ),
    -- Windows doesn't time every boot, so the figures below are over the boots it did. Medians and 90th percentiles
    -- are PERCENTILE_CONT's own figures (the two middle values blended), worked out from each boot's place counted from
    -- both ends of its group: six PERCENTILE_CONTs side by side made the server re-read the boots for every group
    -- (18 million reads and 23 s at 100,000 devices). Each group gets its own numbering, so each is sorted once.
    ByDevice AS (
        SELECT bt.ResourceID, bt.Model, bt.BiosVersion, bt.BootSeconds, CAST(bt.BootSeconds AS float) AS v,
            ROW_NUMBER() OVER (PARTITION BY bt.ResourceID ORDER BY bt.BootSeconds, bt.ResourceID, bt.BootStart) - 1 AS rd,
            ROW_NUMBER() OVER (PARTITION BY bt.ResourceID ORDER BY bt.BootSeconds DESC, bt.ResourceID DESC, bt.BootStart DESC) - 1 AS rdx
        FROM Boots AS bt
        WHERE bt.BootSeconds IS NOT NULL
    ),
    ByModel AS (
        SELECT bt.ResourceID, bt.Model, bt.BiosVersion, bt.BootSeconds, CAST(bt.BootSeconds AS float) AS v,
            ROW_NUMBER() OVER (PARTITION BY bt.Model ORDER BY bt.BootSeconds, bt.ResourceID, bt.BootStart) - 1 AS rm,
            ROW_NUMBER() OVER (PARTITION BY bt.Model ORDER BY bt.BootSeconds DESC, bt.ResourceID DESC, bt.BootStart DESC) - 1 AS rmx
        FROM Boots AS bt
        WHERE bt.BootSeconds IS NOT NULL
    ),
    ByBios AS (
        SELECT bt.ResourceID, bt.Model, bt.BiosVersion, bt.BootSeconds, CAST(bt.BootSeconds AS float) AS v,
            ROW_NUMBER() OVER (PARTITION BY bt.Model, bt.BiosVersion ORDER BY bt.BootSeconds, bt.ResourceID, bt.BootStart) - 1 AS rb,
            ROW_NUMBER() OVER (PARTITION BY bt.Model, bt.BiosVersion ORDER BY bt.BootSeconds DESC, bt.ResourceID DESC, bt.BootStart DESC) - 1 AS rbx
        FROM Boots AS bt
        WHERE bt.BootSeconds IS NOT NULL
    ),
    ByFleet AS (
        SELECT bt.ResourceID, bt.Model, bt.BiosVersion, bt.BootSeconds, CAST(bt.BootSeconds AS float) AS v,
            ROW_NUMBER() OVER (ORDER BY bt.BootSeconds, bt.ResourceID, bt.BootStart) - 1 AS rf,
            ROW_NUMBER() OVER (ORDER BY bt.BootSeconds DESC, bt.ResourceID DESC, bt.BootStart DESC) - 1 AS rfx
        FROM Boots AS bt
        WHERE bt.BootSeconds IS NOT NULL
    ),
    DeviceFigures AS (
        SELECT r.ResourceID, MIN(r.Model) AS Model, MIN(r.BiosVersion) AS BiosVersion, COUNT(*) AS TimedBoots, MAX(r.BootSeconds) AS SlowestBoot,
            SUM(CASE WHEN r.rd = FLOOR(0.5 * ((r.rd + r.rdx + 1) - 1)) THEN r.v * (1 - (0.5 * ((r.rd + r.rdx + 1) - 1) - FLOOR(0.5 * ((r.rd + r.rdx + 1) - 1))))
                         WHEN r.rd = FLOOR(0.5 * ((r.rd + r.rdx + 1) - 1)) + 1 THEN r.v * (0.5 * ((r.rd + r.rdx + 1) - 1) - FLOOR(0.5 * ((r.rd + r.rdx + 1) - 1))) ELSE 0 END) AS MedianBoot
        FROM ByDevice AS r
        GROUP BY r.ResourceID
    ),
    ModelFigures AS (
        SELECT r.Model,
            SUM(CASE WHEN r.rm = FLOOR(0.5 * ((r.rm + r.rmx + 1) - 1)) THEN r.v * (1 - (0.5 * ((r.rm + r.rmx + 1) - 1) - FLOOR(0.5 * ((r.rm + r.rmx + 1) - 1))))
                         WHEN r.rm = FLOOR(0.5 * ((r.rm + r.rmx + 1) - 1)) + 1 THEN r.v * (0.5 * ((r.rm + r.rmx + 1) - 1) - FLOOR(0.5 * ((r.rm + r.rmx + 1) - 1))) ELSE 0 END) AS ModelMedian,
            SUM(CASE WHEN r.rm = FLOOR(0.9 * ((r.rm + r.rmx + 1) - 1)) THEN r.v * (1 - (0.9 * ((r.rm + r.rmx + 1) - 1) - FLOOR(0.9 * ((r.rm + r.rmx + 1) - 1))))
                         WHEN r.rm = FLOOR(0.9 * ((r.rm + r.rmx + 1) - 1)) + 1 THEN r.v * (0.9 * ((r.rm + r.rmx + 1) - 1) - FLOOR(0.9 * ((r.rm + r.rmx + 1) - 1))) ELSE 0 END) AS ModelP90
        FROM ByModel AS r
        GROUP BY r.Model
    ),
    BiosFigures AS (
        SELECT r.Model, r.BiosVersion,
            SUM(CASE WHEN r.rb = FLOOR(0.5 * ((r.rb + r.rbx + 1) - 1)) THEN r.v * (1 - (0.5 * ((r.rb + r.rbx + 1) - 1) - FLOOR(0.5 * ((r.rb + r.rbx + 1) - 1))))
                         WHEN r.rb = FLOOR(0.5 * ((r.rb + r.rbx + 1) - 1)) + 1 THEN r.v * (0.5 * ((r.rb + r.rbx + 1) - 1) - FLOOR(0.5 * ((r.rb + r.rbx + 1) - 1))) ELSE 0 END) AS BiosMedian,
            SUM(CASE WHEN r.rb = FLOOR(0.9 * ((r.rb + r.rbx + 1) - 1)) THEN r.v * (1 - (0.9 * ((r.rb + r.rbx + 1) - 1) - FLOOR(0.9 * ((r.rb + r.rbx + 1) - 1))))
                         WHEN r.rb = FLOOR(0.9 * ((r.rb + r.rbx + 1) - 1)) + 1 THEN r.v * (0.9 * ((r.rb + r.rbx + 1) - 1) - FLOOR(0.9 * ((r.rb + r.rbx + 1) - 1))) ELSE 0 END) AS BiosP90
        FROM ByBios AS r
        GROUP BY r.Model, r.BiosVersion
    ),
    FleetFigures AS (
        SELECT SUM(CASE WHEN r.rf = FLOOR(0.5 * ((r.rf + r.rfx + 1) - 1)) THEN r.v * (1 - (0.5 * ((r.rf + r.rfx + 1) - 1) - FLOOR(0.5 * ((r.rf + r.rfx + 1) - 1))))
                         WHEN r.rf = FLOOR(0.5 * ((r.rf + r.rfx + 1) - 1)) + 1 THEN r.v * (0.5 * ((r.rf + r.rfx + 1) - 1) - FLOOR(0.5 * ((r.rf + r.rfx + 1) - 1))) ELSE 0 END) AS FleetMedian
        FROM ByFleet AS r
    ),
    TimedByDevice AS (
        SELECT df.ResourceID, df.TimedBoots, df.MedianBoot, df.SlowestBoot, mf.ModelMedian, mf.ModelP90, bf.BiosMedian,
            bf.BiosP90, ff.FleetMedian
        FROM DeviceFigures AS df
        INNER JOIN ModelFigures AS mf
            ON mf.Model = df.Model
        LEFT JOIN BiosFigures AS bf
            ON bf.Model = df.Model AND (bf.BiosVersion = df.BiosVersion OR (bf.BiosVersion IS NULL AND df.BiosVersion IS NULL))
        CROSS JOIN FleetFigures AS ff
    ),
    BootsByDevice AS (
        SELECT bt.ResourceID, COUNT(*) AS Boots, MAX(bt.BootStart) AS LastBoot
        FROM Boots AS bt
        GROUP BY bt.ResourceID
    ),
    Crashes AS (
        SELECT c.ResourceID, c.Kind0 AS Kind, c.BugcheckCode0 AS BugcheckCode, c.DetectedAt0 AS DetectedAt
        FROM Devices AS d
        INNER JOIN dbo.v_GS_LAYER8_CRASH AS c
            ON c.ResourceID = d.ResourceID
        CROSS JOIN Settings AS s
        WHERE c.DetectedAt0 >= DATEADD(DAY, -s.Days, GETUTCDATE())
    ),
    CrashesByDevice AS (
        -- Blue screens, and stops with no blue screen: power lost, a hard reset, or the power button held down.
        SELECT cr.ResourceID,
            SUM(CASE WHEN cr.Kind = N'Bugcheck' THEN 1 ELSE 0 END)  AS BlueScreens,
            SUM(CASE WHEN cr.Kind <> N'Bugcheck' THEN 1 ELSE 0 END) AS PowerLosses,
            MAX(cr.DetectedAt) AS LastCrash
        FROM Crashes AS cr
        GROUP BY cr.ResourceID
    ),
    TopCode AS (
        -- Each device's most frequent blue screen code.
        SELECT cr.ResourceID, cr.BugcheckCode,
            ROW_NUMBER() OVER (PARTITION BY cr.ResourceID ORDER BY COUNT(*) DESC, MAX(cr.DetectedAt) DESC) AS CodeRank
        FROM Crashes AS cr
        WHERE cr.Kind = N'Bugcheck' AND cr.BugcheckCode IS NOT NULL
        GROUP BY cr.ResourceID, cr.BugcheckCode
    ),
    Reported AS (
        -- When the site last got the device's boot data, from hardware inventory.
        SELECT b.ResourceID, MAX(b.TimeStamp) AS BootDataFrom
        FROM dbo.v_GS_LAYER8_BOOT AS b
        WHERE b.ResourceID IN (SELECT d.ResourceID FROM Devices AS d)
        GROUP BY b.ResourceID
    )
    SELECT
        d.Device,
        d.Manufacturer,
        d.Model,
        ISNULL(d.BiosVersion, N'Unknown') AS BiosVersion,
        d.Windows,
        CASE WHEN r.ResourceID IS NULL THEN N'No boot data' ELSE N'Reporting' END AS DataStatus,
        CASE WHEN r.ResourceID IS NULL THEN 0 ELSE 1 END AS IsReporting,
        ISNULL(bd.Boots, 0) AS Boots,
        ISNULL(td.TimedBoots, 0) AS TimedBoots,
        CAST(td.MedianBoot AS decimal(9, 1)) AS MedianBoot,
        CAST(td.SlowestBoot AS decimal(9, 1)) AS SlowestBoot,
        DATEADD(MINUTE, DATEDIFF(MINUTE, GETUTCDATE(), GETDATE()), bd.LastBoot) AS LastBoot,
        ISNULL(cd.BlueScreens, 0) AS BlueScreens,
        ISNULL(cd.PowerLosses, 0) AS PowerLosses,
        DATEADD(MINUTE, DATEDIFF(MINUTE, GETUTCDATE(), GETDATE()), cd.LastCrash) AS LastCrash,
        tc.BugcheckCode AS TopBugcheck,
        CAST(td.ModelMedian AS decimal(9, 1)) AS ModelMedian,
        CAST(td.ModelP90 AS decimal(9, 1)) AS ModelP90,
        CAST(td.BiosMedian AS decimal(9, 1)) AS BiosMedian,
        CAST(td.BiosP90 AS decimal(9, 1)) AS BiosP90,
        CAST(td.FleetMedian AS decimal(9, 1)) AS FleetMedian,
        r.BootDataFrom
    FROM Devices AS d
    LEFT JOIN Reported AS r
        ON r.ResourceID = d.ResourceID
    LEFT JOIN BootsByDevice AS bd
        ON bd.ResourceID = d.ResourceID
    LEFT JOIN TimedByDevice AS td
        ON td.ResourceID = d.ResourceID
    LEFT JOIN CrashesByDevice AS cd
        ON cd.ResourceID = d.ResourceID
    LEFT JOIN TopCode AS tc
        ON tc.ResourceID = d.ResourceID AND tc.CodeRank = 1
    ORDER BY d.Model, d.BiosVersion, d.Device;
END
ELSE
BEGIN
    -- No collector in this site: the same columns, no rows. The report's empty text says what to install.
    SELECT TOP (0)
        CAST(NULL AS nvarchar(256)) AS Device, CAST(NULL AS nvarchar(256)) AS Manufacturer, CAST(NULL AS nvarchar(256)) AS Model,
        CAST(NULL AS nvarchar(256)) AS BiosVersion, CAST(NULL AS nvarchar(256)) AS Windows, CAST(NULL AS nvarchar(20)) AS DataStatus,
        CAST(NULL AS int) AS IsReporting, CAST(NULL AS int) AS Boots, CAST(NULL AS int) AS TimedBoots,
        CAST(NULL AS decimal(9, 1)) AS MedianBoot, CAST(NULL AS decimal(9, 1)) AS SlowestBoot, CAST(NULL AS datetime) AS LastBoot,
        CAST(NULL AS int) AS BlueScreens, CAST(NULL AS int) AS PowerLosses, CAST(NULL AS datetime) AS LastCrash,
        CAST(NULL AS nvarchar(20)) AS TopBugcheck, CAST(NULL AS decimal(9, 1)) AS ModelMedian, CAST(NULL AS decimal(9, 1)) AS ModelP90,
        CAST(NULL AS decimal(9, 1)) AS BiosMedian, CAST(NULL AS decimal(9, 1)) AS BiosP90, CAST(NULL AS decimal(9, 1)) AS FleetMedian,
        CAST(NULL AS datetime) AS BootDataFrom;
END
