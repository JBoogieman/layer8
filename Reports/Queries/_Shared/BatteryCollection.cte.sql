/*
Purpose:    Shared CTE, pasted in by "--#include BatteryCollection": the battery reports' settings, the valid client
            devices in the chosen collection, and which of them are laptops by their chassis type.
Parameters: @UserSIDs, @CollID, @WornBelow (text; 60 if blank or not a number), @Days (text; look-back, 90 if blank)
SSMS:       Run a report's query, not this file: it's a CTE, not a whole SELECT.
Times:      Since = GETDATE() minus the look-back: the site server's local time, like inventory TimeStamps.
Tier:       default
Notes:      Collection first: every battery lookup after this starts from Members, never the whole site. Laptop
            chassis types (SMBIOS): 8 portable, 9 laptop, 10 notebook, 11 hand held, 12 docking station, 14 sub
            notebook, 18 expansion chassis, 21 peripheral chassis, 30 tablet, 31 convertible, 32 detachable.
*/
BatterySettings AS (
    SELECT w.WornBelow, d.Days, DATEADD(DAY, -d.Days, GETDATE()) AS Since
    FROM (SELECT CASE WHEN TRY_CAST(@WornBelow AS int) BETWEEN 10 AND 95 THEN TRY_CAST(@WornBelow AS int) ELSE 60 END AS WornBelow) AS w
    CROSS JOIN (SELECT CASE WHEN TRY_CAST(@Days AS int) BETWEEN 7 AND 730 THEN TRY_CAST(@Days AS int) ELSE 90 END AS Days) AS d
),
Members AS (
    SELECT sys.ResourceID, sys.Name0 AS Device, sys.User_Name0 AS LastUser
    FROM dbo.fn_rbac_FullCollectionMembership(@UserSIDs) AS fcm
    INNER JOIN dbo.fn_rbac_R_System(@UserSIDs) AS sys
        ON sys.ResourceID = fcm.ResourceID
    WHERE fcm.CollectionID = @CollID
      AND sys.Client0 = 1
      AND ISNULL(sys.Obsolete0, 0) = 0
      AND ISNULL(sys.Decommissioned0, 0) = 0
),
Laptops AS (
    SELECT DISTINCT e.ResourceID
    FROM Members AS m
    INNER JOIN dbo.fn_rbac_GS_SYSTEM_ENCLOSURE(@UserSIDs) AS e
        ON e.ResourceID = m.ResourceID
    WHERE e.ChassisTypes0 IN (8, 9, 10, 11, 12, 14, 18, 21, 30, 31, 32)
)
