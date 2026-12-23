/*
Purpose:    The state of the site's own machinery in one list: components, site system roles (with disk space) and
            the site backup, each OK, Warning or Critical, worst first.
Parameters: @UserSIDs
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled';
Times:      LastSeen: components and site systems report in the site server's local time, shown as
            is. The backup's status message time is UTC, shown converted to the database server's time zone.
Tier:       default
Notes:      Whole site, no collection picker. The summarizer views have no role-based version, so every part is shown
            only for sites that fn_rbac_SummarizerSiteStatus lets the reader see; a reader with no site rights gets no
            rows. Component counts are since midnight, as in the console. A component also counts as Warning when it
            should always run and is stopped. A database whose files grow by themselves has no useful free space
            figure, so none is shown. Backup: message 5035 = the site backup finished; only that task is checked, so a
            site backed up by SQL Server's own jobs shows "Never run" and can be right. Maintenance tasks and inbox
            counts aren't here: ConfigMgr doesn't let its reporting account read them.
Speed:      Small tables; status messages are read by ID.
*/
SET NOCOUNT ON;
DROP TABLE IF EXISTS #Sites, #Parts;

SELECT DISTINCT s.SiteCode
INTO #Sites
FROM dbo.fn_rbac_SummarizerSiteStatus(@UserSIDs) AS s;

SELECT p.Part, p.SiteCode, p.Name, p.Server, p.Level, p.Problem, p.Errors, p.Warnings, p.FreeGB, p.FreeShare, p.LastSeen
INTO #Parts
FROM (
    SELECT N'Component' AS Part, c.SiteCode, c.ComponentName AS Name, c.MachineName AS Server,
           CASE WHEN c.Status = 2 THEN 2 WHEN c.Status = 1 OR (c.State = 0 AND c.Type = 0 AND c.LastStarted IS NOT NULL) THEN 1 ELSE 0 END AS Level,
           CASE WHEN c.State = 0 AND c.Type = 0 AND c.LastStarted IS NOT NULL THEN N'Stopped, and it should be running'
                WHEN c.State = 2 THEN N'Paused'
                WHEN c.Status > 0 THEN N'Errors or warnings since midnight' ELSE N'' END AS Problem,
           c.Errors, c.Warnings, CAST(NULL AS decimal(12, 1)) AS FreeGB, CAST(NULL AS decimal(5, 3)) AS FreeShare,
           c.LastContacted AS LastSeen
    FROM dbo.v_ComponentSummarizer AS c
    INNER JOIN #Sites AS s ON s.SiteCode = c.SiteCode
    WHERE c.TallyInterval = N'0001128000100008'
    UNION ALL
    SELECT N'Site system', y.SiteCode,
           REPLACE(y.Role, N'SMS ', N'') + CASE y.ObjectType WHEN 1 THEN N' (database)' WHEN 2 THEN N' (transaction log)' ELSE N'' END,
           -- \\SERVER\share out of the NAL path that ends it.
           CASE WHEN CHARINDEX(N']\\', y.SiteSystem) > 0
                THEN LEFT(STUFF(y.SiteSystem, 1, CHARINDEX(N']\\', y.SiteSystem) + 2, N''),
                          CHARINDEX(N'\', STUFF(y.SiteSystem, 1, CHARINDEX(N']\\', y.SiteSystem) + 2, N'') + N'\') - 1)
                ELSE y.SiteSystem END,
           CASE WHEN y.Status = 2 THEN 2 WHEN y.Status = 1 THEN 1 ELSE 0 END,
           CASE WHEN y.DownSince IS NOT NULL THEN N'Not reachable since ' + CONVERT(nvarchar(16), y.DownSince, 120)
                WHEN y.Status > 0 AND y.PercentFree BETWEEN 0 AND 20 THEN N'Low on space'
                WHEN y.Status > 0 THEN N'Reported a problem' ELSE N'' END,
           NULL, NULL,
           CASE WHEN y.PercentFree >= 0 THEN y.BytesFree / 1048576.0 END,
           CASE WHEN y.PercentFree >= 0 THEN y.PercentFree / 100.0 END,
           y.TimeReported
    FROM dbo.v_SiteSystemSummarizer AS y
    INNER JOIN #Sites AS s ON s.SiteCode = y.SiteCode
) AS p;

-- The backup belongs to the site whose database this is.
SELECT z.Part, z.Name, z.Server, z.Level, z.Status, z.Problem, z.Errors, z.Warnings, z.FreeGB, z.FreeShare, z.LastSeen,
       CASE WHEN z.Level = 2 THEN 1 ELSE 0 END AS IsCritical,
       CASE WHEN z.Level = 1 THEN 1 ELSE 0 END AS IsWarning,
       CASE WHEN z.Part = N'Component' AND z.Level > 0 THEN 1 ELSE 0 END AS IsBadComponent,
       CASE WHEN z.Part = N'Site system' AND z.Level > 0 THEN 1 ELSE 0 END AS IsBadSystem,
       CASE WHEN z.Part = N'Backup' THEN DATEDIFF(DAY, z.LastSeen, GETDATE()) END AS BackupDays
FROM (
    SELECT p.Part, p.Name, p.Server, p.Level, CASE p.Level WHEN 2 THEN N'Critical' WHEN 1 THEN N'Warning' ELSE N'OK' END AS Status,
           p.Problem, p.Errors, p.Warnings, p.FreeGB, p.FreeShare, p.LastSeen
    FROM #Parts AS p
    UNION ALL
    SELECT N'Backup', N'Site backup', NULL,
           CASE WHEN b.LastDone < DATEADD(DAY, -7, GETUTCDATE()) THEN 1 ELSE 0 END,
           CASE WHEN b.LastDone IS NULL THEN N'Never run' WHEN b.LastDone < DATEADD(DAY, -7, GETUTCDATE()) THEN N'Warning' ELSE N'OK' END,
           CASE WHEN b.LastDone IS NULL THEN N'No finished site backup on record (fine if SQL Server backs up the database)'
                WHEN b.LastDone < DATEADD(DAY, -7, GETUTCDATE()) THEN N'More than 7 days old' ELSE N'' END,
           NULL, NULL, NULL, NULL,
           DATEADD(MINUTE, DATEDIFF(MINUTE, GETUTCDATE(), GETDATE()), b.LastDone)
    FROM (SELECT MAX(m.Time) AS LastDone
          FROM dbo.fn_rbac_StatusMessage(@UserSIDs) AS m
          WHERE m.MessageID = 5035 AND m.Component = N'SMS_SITE_BACKUP') AS b
    WHERE EXISTS (SELECT 1 FROM #Sites AS s)
) AS z
ORDER BY z.Level DESC, z.Part, z.Name;

DROP TABLE IF EXISTS #Sites, #Parts;
