/*
Purpose:    With @Software set: the valid client devices in the collection that have a program whose name
            contains it (one row per device, title and version, at most 5,000), or, with @Filter = Missing, the devices
            that have hardware inventory and no such program. Blank @Software returns no rows.
Parameters: @UserSIDs, @CollID, @Software (part of a program name), @Version (one version exactly, (none) for programs without one, blank for all), @Filter (Has, Missing)
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001', @Software nvarchar(200) = N'Edge', @Version nvarchar(200) = N'', @Filter nvarchar(20) = N'Has';
Times:      Add_Remove_Programs.InstallDate0 is the date the program recorded: text, shown as 2026-04-07 where it is
            20260407 (what Windows Installer writes), else as the program wrote it.
            WORKSTATION_STATUS.LastHWScan is the site server's local time (lab, Dec 14, 2026), shown as is.
Tier:       default
Notes:      Missing counts only devices with hardware inventory, so a device that never reported isn't
            called missing. @Software is matched as plain text, as in Titles.sql.
*/
WITH dev AS (
    SELECT sys.ResourceID, sys.Name0 AS Device
    FROM dbo.fn_rbac_FullCollectionMembership(@UserSIDs) AS fcm
    INNER JOIN dbo.fn_rbac_R_System(@UserSIDs) AS sys
        ON sys.ResourceID = fcm.ResourceID
    WHERE fcm.CollectionID = @CollID
      AND sys.Client0 = 1
      AND ISNULL(sys.Obsolete0, 0) = 0
      AND ISNULL(sys.Decommissioned0, 0) = 0
),
pat AS (
    SELECT -- A name in double quotes, as a click fills it in, means exactly that name; anything else, any part of it.
           CASE WHEN LTRIM(RTRIM(ISNULL(@Software, N''))) LIKE N'"_%"' THEN REPLACE(REPLACE(REPLACE(REPLACE(SUBSTRING(LTRIM(RTRIM(ISNULL(@Software, N''))), 2, LEN(LTRIM(RTRIM(ISNULL(@Software, N'')))) - 2), N'!', N'!!'), N'%', N'!%'), N'_', N'!_'), N'[', N'![')
                ELSE N'%' + REPLACE(REPLACE(REPLACE(REPLACE(LTRIM(RTRIM(ISNULL(@Software, N''))), N'!', N'!!'), N'%', N'!%'), N'_', N'!_'), N'[', N'![') + N'%' END AS Pattern
),
has AS (
    -- One row per device, title and version: some programs are listed twice, 32 and 64-bit.
    SELECT arp.ResourceID, arp.DisplayName0 AS Title, arp.Version0 AS Version, MAX(arp.Publisher0) AS Publisher, MAX(arp.InstallDate0) AS InstallDate
    FROM dev
    INNER JOIN dbo.fn_rbac_Add_Remove_Programs(@UserSIDs) AS arp
        ON arp.ResourceID = dev.ResourceID
    CROSS JOIN pat
    WHERE arp.DisplayName0 LIKE pat.Pattern ESCAPE N'!'
      AND (ISNULL(@Version, N'') = N'' OR ISNULL(arp.Version0, N'') = CASE WHEN @Version = N'(none)' THEN N'' ELSE @Version END)
    GROUP BY arp.ResourceID, arp.DisplayName0, arp.Version0
)
SELECT TOP (5000) x.Device, x.Title, x.Version, x.Publisher,
       CASE WHEN x.InstallDate LIKE N'[12][0-9][0-9][0-9][01][0-9][0-3][0-9]' THEN STUFF(STUFF(x.InstallDate, 7, 0, N'-'), 5, 0, N'-') ELSE x.InstallDate END AS InstallDate,
       x.LastHardwareInventory
FROM (
    SELECT dev.Device, has.Title, has.Version, has.Publisher, has.InstallDate, CAST(NULL AS datetime) AS LastHardwareInventory
    FROM dev
    INNER JOIN has
        ON has.ResourceID = dev.ResourceID
    WHERE @Filter = N'Has'
      AND LTRIM(RTRIM(ISNULL(@Software, N''))) <> N''
    UNION ALL
    SELECT dev.Device, NULL, NULL, NULL, NULL, ws.LastHWScan
    FROM dev
    INNER JOIN dbo.fn_rbac_GS_WORKSTATION_STATUS(@UserSIDs) AS ws
        ON ws.ResourceID = dev.ResourceID
    WHERE @Filter = N'Missing'
      AND LTRIM(RTRIM(ISNULL(@Software, N''))) <> N''
      AND NOT EXISTS (SELECT 1 FROM has WHERE has.ResourceID = dev.ResourceID)
) AS x
ORDER BY x.Device, x.Title, x.Version
OPTION (RECOMPILE)
