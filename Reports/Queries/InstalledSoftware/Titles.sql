/*
Purpose:    Programs in Add/Remove Programs on the valid client devices in the collection, one row per title
            and version with how many devices have it. With @Software set, only titles containing it;
            blank lists the 200 titles on the most devices.
Parameters: @UserSIDs, @CollID, @Software (part of a program name, may be blank), @Version (one version exactly, (none) for programs without one, blank for all)
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001', @Software nvarchar(200) = N'Edge', @Version nvarchar(200) = N'';
Times:      none
Tier:       default
Notes:      Add_Remove_Programs only (V3): it already holds 32 and 64-bit entries. @Software is matched as
            plain text: % _ and [ in it are escaped, so they match themselves.
*/
WITH dev AS (
    SELECT sys.ResourceID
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
)
SELECT TOP (200)
    arp.DisplayName0 AS Title,
    ISNULL(arp.Version0, N'') AS Version,
    MAX(ISNULL(arp.Publisher0, N'')) AS Publisher,
    COUNT(DISTINCT arp.ResourceID) AS Devices
FROM dev
INNER JOIN dbo.fn_rbac_Add_Remove_Programs(@UserSIDs) AS arp
    ON arp.ResourceID = dev.ResourceID
CROSS JOIN pat
WHERE arp.DisplayName0 IS NOT NULL
  AND arp.DisplayName0 LIKE pat.Pattern ESCAPE N'!'
  AND (ISNULL(@Version, N'') = N'' OR ISNULL(arp.Version0, N'') = CASE WHEN @Version = N'(none)' THEN N'' ELSE @Version END)
GROUP BY arp.DisplayName0, ISNULL(arp.Version0, N'')
ORDER BY COUNT(DISTINCT arp.ResourceID) DESC, arp.DisplayName0, ISNULL(arp.Version0, N'')
OPTION (RECOMPILE)
