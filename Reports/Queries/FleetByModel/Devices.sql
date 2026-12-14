/*
Purpose:    One row per valid client device in the collection, with its model's real name, how much it's used,
            and its hardware. The report groups the rows by model family and generation.
Parameters: @UserSIDs, @CollID, @IdleDays (text; how far back counts as recent, 30 if blank or not a number)
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001', @IdleDays nvarchar(5) = N'30';
Times:      LastActive = CH_ClientSummary.LastActiveTime (UTC): compared with GETUTCDATE(), shown in the database
            server's time zone. LastSignIn = SYSTEM_CONSOLE_USER.LastConsoleUse0, the device's local time:
            compared with GETDATE(). FirstSeen = R_System.Creation_Date0, the site server's time.
Tier:       default
Notes:      Ported from layer8-reports' Fleet by model (Nov 2026), same logic. In use: checked in recently and
            someone signed in at it recently. Unused: checks in, but nobody signed in (the ones to reclaim).
            Not seen: no recent contact with the site. Unknown: no sign-in data from the device.
*/
WITH
--#include ReleaseNames
,
--#include ModelNames
, Recent AS (
    SELECT ISNULL(NULLIF(TRY_CAST(@IdleDays AS int), 0), 30) AS Days
),
SignIns AS (
    -- The most recent interactive sign-in at the device by anyone (System Console User).
    SELECT scu.ResourceID, MAX(scu.LastConsoleUse0) AS LastSignIn
    FROM dbo.fn_rbac_GS_SYSTEM_CONSOLE_USER(@UserSIDs) AS scu
    GROUP BY scu.ResourceID
),
Base AS (
    SELECT
        sys.ResourceID,
        sys.Name0 AS Device,
        ISNULL(mn.Manufacturer, N'Unknown') AS Manufacturer,
        ISNULL(mn.Model, N'Unknown') AS Model,
        ISNULL(mn.Family, N'Unknown') AS Family,
        ISNULL(mn.Generation, N'') AS Generation,
        mn.MachineType,
        ISNULL(NULLIF(LTRIM(RTRIM(csp.IdentifyingNumber0)), N''), bios.SerialNumber0) AS Serial,
        bios.SMBIOSBIOSVersion0 AS BiosVersion,
        os.Caption0 AS OSCaption,
        TRY_CAST(os.BuildNumber0 AS int) AS BuildNo,
        ISNULL(sys.OSBranch01, 0) AS Branch,
        CAST(ROUND(mem.TotalPhysicalMemory0 / 1048576.0, 0) AS int) AS RamGB,
        CAST(disk.FreeSpace0 / 1024.0 AS decimal(9, 1)) AS CFreeGB,
        sys.Creation_Date0 AS FirstSeen,
        ch.LastActiveTime AS LastActiveUtc,
        si.LastSignIn,
        cu.TopConsoleUser0 AS TopUser,
        CASE WHEN sys.Is_Virtual_Machine0 = 1 OR mn.IsVirtual = 1 THEN N'Yes' ELSE N'No' END AS Virtual,
        CASE WHEN cu.ResourceID IS NULL THEN 0 ELSE 1 END AS HasConsoleUsage
    FROM dbo.fn_rbac_FullCollectionMembership(@UserSIDs) AS fcm
    INNER JOIN dbo.fn_rbac_R_System(@UserSIDs) AS sys
        ON sys.ResourceID = fcm.ResourceID
    LEFT JOIN ModelNames AS mn
        ON mn.ResourceID = sys.ResourceID
    LEFT JOIN dbo.fn_rbac_GS_COMPUTER_SYSTEM_PRODUCT(@UserSIDs) AS csp
        ON csp.ResourceID = sys.ResourceID
    LEFT JOIN dbo.fn_rbac_GS_PC_BIOS(@UserSIDs) AS bios
        ON bios.ResourceID = sys.ResourceID
    LEFT JOIN dbo.fn_rbac_GS_OPERATING_SYSTEM(@UserSIDs) AS os
        ON os.ResourceID = sys.ResourceID
    LEFT JOIN dbo.fn_rbac_GS_X86_PC_MEMORY(@UserSIDs) AS mem
        ON mem.ResourceID = sys.ResourceID
    LEFT JOIN dbo.fn_rbac_GS_LOGICAL_DISK(@UserSIDs) AS disk
        ON disk.ResourceID = sys.ResourceID AND disk.DeviceID0 = N'C:'
    LEFT JOIN dbo.fn_rbac_GS_SYSTEM_CONSOLE_USAGE(@UserSIDs) AS cu
        ON cu.ResourceID = sys.ResourceID
    LEFT JOIN SignIns AS si
        ON si.ResourceID = sys.ResourceID
    LEFT JOIN dbo.fn_rbac_CH_ClientSummary(@UserSIDs) AS ch
        ON ch.ResourceID = sys.ResourceID
    WHERE fcm.CollectionID = @CollID
      AND sys.Client0 = 1
      AND ISNULL(sys.Obsolete0, 0) = 0
      AND ISNULL(sys.Decommissioned0, 0) = 0
)
SELECT
    b.Device,
    b.Manufacturer,
    b.Family,
    b.Generation,
    b.Model,
    b.MachineType,
    b.Serial,
    COALESCE(
        CASE WHEN b.OSCaption LIKE N'%Server%' THEN REPLACE(b.OSCaption, N'Microsoft ', N'') END,
        n.Release,
        CASE WHEN b.BuildNo >= 22000 THEN N'Windows 11 (build ' WHEN b.BuildNo IS NOT NULL THEN N'Windows 10 (build ' END + CAST(b.BuildNo AS nvarchar(10)) + N')',
        N'Unknown') AS Windows,
    b.BuildNo,
    b.RamGB,
    b.CFreeGB,
    b.BiosVersion,
    st.Status,
    CASE WHEN st.Status = N'In use' THEN 1 ELSE 0 END AS IsInUse,
    CASE WHEN st.Status = N'Unused' THEN 1 ELSE 0 END AS IsUnused,
    CASE WHEN st.Status = N'Not seen' THEN 1 ELSE 0 END AS IsNotSeen,
    b.LastSignIn,
    b.TopUser,
    DATEADD(MINUTE, DATEDIFF(MINUTE, GETUTCDATE(), GETDATE()), b.LastActiveUtc) AS LastActive,
    b.FirstSeen,
    b.Virtual,
    r.Days AS IdleDaysUsed
FROM Base AS b
CROSS JOIN Recent AS r
CROSS APPLY (SELECT CASE
        WHEN b.LastActiveUtc IS NULL OR b.LastActiveUtc < DATEADD(DAY, -r.Days, GETUTCDATE()) THEN N'Not seen'
        WHEN b.LastSignIn >= DATEADD(DAY, -r.Days, GETDATE())                                  THEN N'In use'
        WHEN b.HasConsoleUsage = 0                                                              THEN N'Unknown'
        ELSE N'Unused'
    END AS Status) AS st
OUTER APPLY (SELECT TOP (1) rn.Release FROM ReleaseNames AS rn WHERE rn.Build = b.BuildNo
             ORDER BY CASE WHEN rn.Branch = b.Branch THEN 0 ELSE 1 END, rn.Branch) AS n
ORDER BY b.Family, b.Generation, b.Device
