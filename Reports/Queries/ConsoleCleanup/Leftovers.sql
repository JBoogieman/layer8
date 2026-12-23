/*
Purpose:    Things in the console that nothing seems to use: empty collections, deployments aimed at an empty
            collection, applications, packages, task sequences and driver packages that are deployed nowhere and that no
            task sequence uses, and retired applications still there. Oldest first in each kind.
Parameters: @UserSIDs, @Days (text; leave out anything changed in the last n days, 90 if blank, 0 for all)
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @Days nvarchar(5) = N'90';
Times:      Changed = the item's last change, UTC or the site's local time depending on the item, so it is shown as a
            date only.
Tier:       default
Notes:      Whole site, no collection picker. Leads to check, not a list to delete: ConfigMgr can't tell that someone
            keeps a collection for reporting, or a package for a script. Everything goes by what the reader may see,
            so a reader with a narrow role can be told something is unused when it isn't; run it as a full
            administrator. An empty collection is left out when another collection is limited to it, when it has
            maintenance windows, variables, power settings or cloud sync, or when anything is deployed to it (that
            shows as its own kind). The reporting account can't read which collections include or exclude another, or
            which client settings are deployed where, so check those two in the console before deleting one.
            ConfigMgr's own packages are left out.
Speed:      Small tables, each read once.
*/
SET NOCOUNT ON;
DROP TABLE IF EXISTS #Colls, #Deploys, #Used;

SELECT c.SiteID, c.CollectionName, c.CollectionType, c.IsBuiltIn, ISNULL(c.MemberCount, 0) AS Members, c.LimitToCollectionID,
       c.LimitToCollectionName, c.LastChangeTime,
       ISNULL(c.ServiceWindowsCount, 0) + ISNULL(c.CollectionVariablesCount, 0) + ISNULL(c.PowerConfigsCount, 0) + ISNULL(c.CloudSyncCount, 0) AS OwnSettings
INTO #Colls
FROM dbo.fn_rbac_Collections(@UserSIDs) AS c;

SELECT d.CollectionID, NULLIF(d.PackageID, N'') AS PackageID, d.SoftwareName,
       COALESCE(d.ModificationTime, d.CreationTime, d.DeploymentTime) AS Changed
INTO #Deploys
FROM dbo.fn_rbac_DeploymentSummary(1033, @UserSIDs) AS d;

-- Packages a deployment or a task sequence needs.
SELECT d.PackageID
INTO #Used
FROM #Deploys AS d
WHERE d.PackageID IS NOT NULL
UNION
SELECT a.PackageID FROM dbo.fn_rbac_Advertisement(@UserSIDs) AS a
UNION
SELECT r.ReferencePackageID FROM dbo.fn_rbac_TaskSequenceReferencesInfo(@UserSIDs) AS r WHERE r.ReferencePackageID IS NOT NULL;

SELECT
    f.Kind, f.Name, f.ItemID, f.Why, CAST(f.Changed AS date) AS Changed,
    DATEDIFF(DAY, f.Changed, GETDATE()) AS DaysOld,
    CASE WHEN f.Kind = N'Empty collection' THEN 1 ELSE 0 END AS IsCollection,
    CASE WHEN f.Kind = N'Deployment to nobody' THEN 1 ELSE 0 END AS IsDeployment,
    CASE WHEN f.Kind IN (N'Application not deployed', N'Retired application') THEN 1 ELSE 0 END AS IsApp,
    CASE WHEN f.Kind IN (N'Package not used', N'Driver package not used') THEN 1 ELSE 0 END AS IsPackage,
    CASE WHEN f.Kind = N'Task sequence not deployed' THEN 1 ELSE 0 END AS IsTaskSequence
FROM (
    SELECT N'Empty collection' AS Kind, c.CollectionName AS Name, c.SiteID AS ItemID,
           N'No members, no deployments, and no other collection is limited to it' AS Why, c.LastChangeTime AS Changed
    FROM #Colls AS c
    WHERE c.IsBuiltIn = 0 AND c.Members = 0 AND c.OwnSettings = 0
      AND NOT EXISTS (SELECT 1 FROM #Colls AS k WHERE k.LimitToCollectionID = c.SiteID)
      AND NOT EXISTS (SELECT 1 FROM #Deploys AS d WHERE d.CollectionID = c.SiteID)
    UNION ALL
    SELECT N'Deployment to nobody', d.SoftwareName, c.SiteID, N'Deployed to ' + c.CollectionName + N', which has no members', d.Changed
    FROM #Deploys AS d
    INNER JOIN #Colls AS c ON c.SiteID = d.CollectionID
    WHERE c.Members = 0 AND c.IsBuiltIn = 0
    UNION ALL
    SELECT CASE WHEN a.IsExpired = 1 THEN N'Retired application' ELSE N'Application not deployed' END,
           a.DisplayName, CAST(a.CI_ID AS nvarchar(20)),
           CASE WHEN a.IsExpired = 1 THEN N'Retired and not deployed'
                WHEN a.IsSuperseded = 1 THEN N'Not deployed, and replaced by a newer application'
                ELSE N'Not deployed, and no task sequence or other application needs it' END
           + CASE WHEN a.NumberOfDevicesWithApp > 0 THEN N'; still on ' + CAST(a.NumberOfDevicesWithApp AS nvarchar(10)) + N' devices' ELSE N'' END,
           a.DateLastModified
    FROM dbo.fn_rbac_ListLatestApplicationCIs(1033, @UserSIDs) AS a
    WHERE ISNULL(a.NumberOfDeployments, 0) = 0
      AND ISNULL(a.NumberOfDependentTS, 0) = 0
      AND ISNULL(a.NumberOfDependedDTs, 0) = 0
      AND ISNULL(a.NumberOfApplicationGroups, 0) = 0
      AND ISNULL(a.IsHidden, 0) = 0
    UNION ALL
    SELECT CASE p.PackageType WHEN 3 THEN N'Driver package not used' ELSE N'Package not used' END,
           LTRIM(ISNULL(NULLIF(p.Manufacturer, N'') + N' ', N'') + p.Name + ISNULL(N' ' + NULLIF(p.Version, N''), N'')), p.PackageID,
           N'Not deployed, and no task sequence uses it', p.SourceDate
    FROM dbo.fn_rbac_Package(@UserSIDs) AS p
    WHERE p.PackageType IN (0, 3)
      AND NOT EXISTS (SELECT 1 FROM #Used AS u WHERE u.PackageID = p.PackageID)
      AND p.Name NOT LIKE N'Configuration Manager %Package'
      AND p.Name NOT LIKE N'User State Migration Tool%'
    UNION ALL
    SELECT N'Task sequence not deployed', t.Name, t.PackageID, N'Not deployed, and no other task sequence runs it', t.SourceDate
    FROM dbo.fn_rbac_TaskSequencePackage(@UserSIDs) AS t
    WHERE NOT EXISTS (SELECT 1 FROM #Used AS u WHERE u.PackageID = t.PackageID)
) AS f
WHERE f.Changed IS NULL OR f.Changed <= DATEADD(DAY, -ISNULL(TRY_CAST(NULLIF(@Days, N'') AS int), 90), GETDATE())
ORDER BY f.Kind, f.Changed, f.Name;

DROP TABLE IF EXISTS #Colls, #Deploys, #Used;
