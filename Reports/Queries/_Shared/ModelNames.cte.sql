/*
Purpose:    Shared CTE, pasted in by "--#include ModelNames": each device's maker, model, family and generation,
            named the same way in every report. One row per ResourceID with hardware inventory.
Parameters: @UserSIDs
SSMS:       Run a report's query, not this file: it's a CTE, not a whole SELECT.
Times:      none
Tier:       default
Notes:      Lenovo's Model0 is a machine type code (21C5...); the name people know ("ThinkPad L14 Gen 3") is the
            system product's Version0. Everyone else puts the name in Model0. Family and generation split the name
            so generations of one model sit side by side: Lenovo "ThinkPad L14" + "Gen 3", HP "EliteBook 840" +
            "G8". Others keep the whole model as the family and no generation. From layer8-reports (Nov 2026).
*/
ModelNames AS (
    SELECT
        mn.ResourceID, mn.Manufacturer, mn.Model, mn.MachineType, mn.IsVirtual,
        CASE
            WHEN mn.Manufacturer = N'Lenovo' AND PATINDEX(N'% Gen [0-9]%', mn.Model) > 0 THEN LEFT(mn.Model, PATINDEX(N'% Gen [0-9]%', mn.Model) - 1)
            WHEN mn.Manufacturer = N'HP' AND PATINDEX(N'% G[0-9]%', mn.Model) > 0       THEN LEFT(mn.Model, PATINDEX(N'% G[0-9]%', mn.Model) - 1)
            ELSE mn.Model
        END AS Family,
        CASE
            WHEN mn.Manufacturer = N'Lenovo' AND PATINDEX(N'% Gen [0-9]%', mn.Model) > 0
                THEN LTRIM(SUBSTRING(mn.Model, PATINDEX(N'% Gen [0-9]%', mn.Model) + 1, 6))
            WHEN mn.Manufacturer = N'HP' AND PATINDEX(N'% G[0-9]%', mn.Model) > 0
                THEN LEFT(LTRIM(SUBSTRING(mn.Model, PATINDEX(N'% G[0-9]%', mn.Model) + 1, 4)) + N' ',
                          CHARINDEX(N' ', LTRIM(SUBSTRING(mn.Model, PATINDEX(N'% G[0-9]%', mn.Model) + 1, 4)) + N' ') - 1)
            ELSE N''
        END AS Generation
    FROM (
        SELECT
            cs.ResourceID,
            CASE
                WHEN cs.Manufacturer0 LIKE N'LENOVO%'                                  THEN N'Lenovo'
                WHEN cs.Manufacturer0 LIKE N'Dell%'                                    THEN N'Dell'
                WHEN cs.Manufacturer0 LIKE N'HP%' OR cs.Manufacturer0 LIKE N'Hewlett%' THEN N'HP'
                WHEN cs.Manufacturer0 LIKE N'Microsoft%'                               THEN N'Microsoft'
                WHEN cs.Manufacturer0 LIKE N'VMware%'                                  THEN N'VMware'
                ELSE ISNULL(NULLIF(LTRIM(RTRIM(cs.Manufacturer0)), N''), N'Unknown')
            END AS Manufacturer,
            CASE
                WHEN cs.Manufacturer0 LIKE N'LENOVO%' AND NULLIF(LTRIM(RTRIM(csp.Version0)), N'') IS NOT NULL
                     AND csp.Version0 NOT LIKE N'Lenovo' THEN LTRIM(RTRIM(csp.Version0))
                ELSE ISNULL(NULLIF(LTRIM(RTRIM(cs.Model0)), N''), N'Unknown')
            END AS Model,
            CASE WHEN cs.Manufacturer0 LIKE N'LENOVO%' THEN LEFT(cs.Model0, 4) END AS MachineType,
            -- The site's own flag misses some hypervisors (Proxmox/KVM, for one), so the hardware's name counts too.
            CASE WHEN cs.Manufacturer0 LIKE N'QEMU%' OR cs.Manufacturer0 LIKE N'VMware%' OR cs.Manufacturer0 LIKE N'Xen%'
                      OR cs.Manufacturer0 LIKE N'innotek%' OR cs.Manufacturer0 LIKE N'Parallels%'
                      OR cs.Model0 LIKE N'Virtual Machine%' OR cs.Model0 LIKE N'VirtualBox%' OR cs.Model0 LIKE N'KVM%'
                 THEN 1 ELSE 0 END AS IsVirtual
        FROM dbo.fn_rbac_GS_COMPUTER_SYSTEM(@UserSIDs) AS cs
        LEFT JOIN dbo.fn_rbac_GS_COMPUTER_SYSTEM_PRODUCT(@UserSIDs) AS csp
            ON csp.ResourceID = cs.ResourceID
    ) AS mn
)
