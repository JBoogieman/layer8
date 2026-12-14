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
    Timed AS (
        -- Windows doesn't time every boot, so these are the boots it did.
        SELECT bt.ResourceID, bt.BootSeconds,
            PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY bt.BootSeconds) OVER (PARTITION BY bt.ResourceID)                  AS DeviceMedian,
            PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY bt.BootSeconds) OVER (PARTITION BY bt.Model)                       AS ModelMedian,
            PERCENTILE_CONT(0.9) WITHIN GROUP (ORDER BY bt.BootSeconds) OVER (PARTITION BY bt.Model)                       AS ModelP90,
            PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY bt.BootSeconds) OVER (PARTITION BY bt.Model, bt.BiosVersion)       AS BiosMedian,
            PERCENTILE_CONT(0.9) WITHIN GROUP (ORDER BY bt.BootSeconds) OVER (PARTITION BY bt.Model, bt.BiosVersion)       AS BiosP90,
            PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY bt.BootSeconds) OVER ()                                            AS FleetMedian
        FROM Boots AS bt
        WHERE bt.BootSeconds IS NOT NULL
    ),
    TimedByDevice AS (
        SELECT t.ResourceID, COUNT(*) AS TimedBoots, MAX(t.DeviceMedian) AS MedianBoot, MAX(t.BootSeconds) AS SlowestBoot,
            MAX(t.ModelMedian) AS ModelMedian, MAX(t.ModelP90) AS ModelP90, MAX(t.BiosMedian) AS BiosMedian,
            MAX(t.BiosP90) AS BiosP90, MAX(t.FleetMedian) AS FleetMedian
        FROM Timed AS t
        GROUP BY t.ResourceID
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
