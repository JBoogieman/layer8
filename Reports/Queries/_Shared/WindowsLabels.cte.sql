/*
Purpose:    Shared CTE, pasted in by "--#include WindowsLabels" after ReleaseNames and a CTE named OsCounts (Caption, BuildNumber,
            Devices): the rows of the "Devices by Windows release" chart, the nine biggest and the rest as one bar. Short
            names, so they stay readable beside the bars: "Windows 11 25H2", "Windows Server 2022".
Parameters: none
SSMS:       Run a report's query, not this file: it's a CTE, not a whole SELECT.
Times:      none
Tier:       default
Notes:      Both come from hardware inventory (OPERATING_SYSTEM), as in Windows releases. Editions count as one. A release that isn't in
            ReleaseNames shows its build: "Windows 11 (build N)".
*/
OsLabels AS (
    SELECT CASE WHEN o.Caption IS NULL THEN N'(no inventory)'
                WHEN o.Caption LIKE N'%Server%' THEN short.Name
                ELSE COALESCE(r.Release, short.Name + N' (build ' + o.BuildNumber + N')', short.Name) END AS Label,
           o.Devices
    FROM OsCounts AS o
    CROSS APPLY (SELECT RTRIM(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(o.Caption,
                        N'Microsoft ', N''), N' Evaluation', N''), N' Enterprise', N''), N' Professional', N''), N' Pro', N''), N' Education', N''),
                        N' Standard', N''), N' Datacenter', N''), N' Essentials', N''), N' Azure Edition', N'')) AS Name) AS short
    OUTER APPLY (SELECT TOP (1) rn.Release FROM ReleaseNames AS rn WHERE rn.Build = TRY_CAST(o.BuildNumber AS int)
                 ORDER BY CASE WHEN rn.Branch = CASE WHEN o.Caption LIKE N'%LTS[BC]%' THEN 2 ELSE 0 END THEN 0 ELSE 1 END, rn.Branch) AS r
),
OsRanked AS (
    SELECT l.Label, SUM(l.Devices) AS Devices, ROW_NUMBER() OVER (ORDER BY SUM(l.Devices) DESC, l.Label) AS Pos
    FROM OsLabels AS l
    GROUP BY l.Label
),
WindowsLabels AS (
    SELECT o.Pos, o.Label, o.Devices FROM OsRanked AS o WHERE o.Pos <= 9
    UNION ALL
    SELECT 10, N'Other releases', SUM(o.Devices) FROM OsRanked AS o WHERE o.Pos > 9 HAVING COUNT(*) > 0
)
