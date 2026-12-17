/*
Purpose:    Every unexpected stop in the period on a device in the collection, newest first, with the blue screen
            code and its name when it was a blue screen.
Parameters: @UserSIDs, @CollID, @Days (text; how far back, 30 if blank)
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001', @Days nvarchar(5) = N'30';
Times:      DetectedAt0 is UTC (the collector writes it so): compared with GETUTCDATE(), shown in the database
            server's time zone.
Tier:       collector (see Devices.sql). Without it the query returns no rows.
Notes:      Ported from layer8-reports' Boot times and crashes (Nov 2026). The collector's view is read directly,
            joined to the device list, which the reader's scopes already limit (see lint-allow.txt).
*/
IF OBJECT_ID(N'dbo.v_GS_LAYER8_CRASH') IS NOT NULL
BEGIN
    WITH
    --#include ModelNames
    , Settings AS (
        SELECT ISNULL(NULLIF(TRY_CAST(@Days AS int), 0), 30) AS Days
    ),
    Devices AS (
        SELECT sys.ResourceID, sys.Name0 AS Device, ISNULL(mn.Model, N'Unknown') AS Model, bios.SMBIOSBIOSVersion0 AS BiosVersion
        FROM dbo.fn_rbac_FullCollectionMembership(@UserSIDs) AS fcm
        INNER JOIN dbo.fn_rbac_R_System(@UserSIDs) AS sys
            ON sys.ResourceID = fcm.ResourceID
        LEFT JOIN ModelNames AS mn
            ON mn.ResourceID = sys.ResourceID
        LEFT JOIN dbo.fn_rbac_GS_PC_BIOS(@UserSIDs) AS bios
            ON bios.ResourceID = sys.ResourceID
        WHERE fcm.CollectionID = @CollID
          AND sys.Client0 = 1
          AND ISNULL(sys.Obsolete0, 0) = 0
          AND ISNULL(sys.Decommissioned0, 0) = 0
    )
    SELECT TOP (500)
        d.Device,
        d.Model,
        ISNULL(d.BiosVersion, N'Unknown') AS BiosVersion,
        DATEADD(MINUTE, DATEDIFF(MINUTE, GETUTCDATE(), GETDATE()), c.DetectedAt0) AS DetectedAt,
        CASE WHEN c.Kind0 = N'Bugcheck' THEN N'Blue screen' ELSE c.Kind0 END AS Kind,
        c.BugcheckCode0 AS BugcheckCode,
        -- The names of the stop codes seen most often on desktops and laptops; others show the code alone.
        CASE c.BugcheckCode0
            WHEN N'0x0000000A' THEN N'IRQL_NOT_LESS_OR_EQUAL'
            WHEN N'0x00000019' THEN N'BAD_POOL_HEADER'
            WHEN N'0x0000001A' THEN N'MEMORY_MANAGEMENT'
            WHEN N'0x0000001E' THEN N'KMODE_EXCEPTION_NOT_HANDLED'
            WHEN N'0x0000003B' THEN N'SYSTEM_SERVICE_EXCEPTION'
            WHEN N'0x00000050' THEN N'PAGE_FAULT_IN_NONPAGED_AREA'
            WHEN N'0x0000007A' THEN N'KERNEL_DATA_INPAGE_ERROR'
            WHEN N'0x0000007E' THEN N'SYSTEM_THREAD_EXCEPTION_NOT_HANDLED'
            WHEN N'0x0000009C' THEN N'MACHINE_CHECK_EXCEPTION'
            WHEN N'0x0000009F' THEN N'DRIVER_POWER_STATE_FAILURE'
            WHEN N'0x000000C2' THEN N'BAD_POOL_CALLER'
            WHEN N'0x000000D1' THEN N'DRIVER_IRQL_NOT_LESS_OR_EQUAL'
            WHEN N'0x000000E2' THEN N'MANUALLY_INITIATED_CRASH'
            WHEN N'0x000000ED' THEN N'UNMOUNTABLE_BOOT_VOLUME'
            WHEN N'0x000000EF' THEN N'CRITICAL_PROCESS_DIED'
            WHEN N'0x000000F4' THEN N'CRITICAL_OBJECT_TERMINATION'
            WHEN N'0x00000101' THEN N'CLOCK_WATCHDOG_TIMEOUT'
            WHEN N'0x00000116' THEN N'VIDEO_TDR_FAILURE'
            WHEN N'0x00000119' THEN N'VIDEO_SCHEDULER_INTERNAL_ERROR'
            WHEN N'0x00000124' THEN N'WHEA_UNCORRECTABLE_ERROR'
            WHEN N'0x00000133' THEN N'DPC_WATCHDOG_VIOLATION'
            WHEN N'0x00000139' THEN N'KERNEL_SECURITY_CHECK_FAILURE'
            WHEN N'0x00000154' THEN N'UNEXPECTED_STORE_EXCEPTION'
            WHEN N'0x0000015F' THEN N'CONNECTED_STANDBY_WATCHDOG_TIMEOUT_LIVEDUMP'
                END AS BugcheckName,
        c.BugcheckParameters0 AS BugcheckParameters
    FROM Devices AS d
    INNER JOIN dbo.v_GS_LAYER8_CRASH AS c
        ON c.ResourceID = d.ResourceID
    CROSS JOIN Settings AS s
    WHERE c.DetectedAt0 >= DATEADD(DAY, -s.Days, GETUTCDATE())
    ORDER BY c.DetectedAt0 DESC, d.Device;
END
ELSE
BEGIN
    SELECT TOP (0)
        CAST(NULL AS nvarchar(256)) AS Device, CAST(NULL AS nvarchar(256)) AS Model, CAST(NULL AS nvarchar(256)) AS BiosVersion,
        CAST(NULL AS datetime) AS DetectedAt, CAST(NULL AS nvarchar(40)) AS Kind, CAST(NULL AS nvarchar(20)) AS BugcheckCode,
        CAST(NULL AS nvarchar(64)) AS BugcheckName, CAST(NULL AS nvarchar(256)) AS BugcheckParameters;
END
