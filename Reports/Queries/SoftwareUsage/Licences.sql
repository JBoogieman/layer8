/*
Purpose:    With @Program set: one row that sets the licences you own against the devices that have the program: how many have it
            installed or have run it, how many used it in the last @Days days, how many too few or to spare, and what the unused
            and missing ones are worth. Blank: no row.
Parameters: @UserSIDs, @CollID, @Program (part of a name, may be blank), @Days (text; unused after this many days, 90 if
            blank), @Owned (text; licences owned, may be blank), @Price (text; price per licence, may be blank)
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001', @Program nvarchar(200) = N'App 4', @Days nvarchar(5) = N'90', @Owned nvarchar(20) = N'500', @Price nvarchar(20) = N'100';
Times:      LastUsedTime0 compared with GETUTCDATE() as in Programs.sql.
Tier:       extra for use (Recently Used Applications class, see Programs.sql); installed copies come from default inventory
Notes:      One licence per device. Matched on the program's name only, in both lists (not on file or publisher). Have it =
            installed (Add/Remove Programs) or run. Not used = has it, the device reports program use, and it wasn't run in
            the window, never run included. A device that reports no program use is counted apart, not as unused.
Speed:      Members first, then only the matching rows for those members into temp tables.
*/
SET NOCOUNT ON;
DROP TABLE IF EXISTS #Settings, #Members, #Run, #Have, #Reporting;

SELECT DATEADD(DAY, -ISNULL(NULLIF(TRY_CAST(@Days AS int), 0), 90), GETUTCDATE()) AS Since,
       LTRIM(RTRIM(ISNULL(@Program, N''))) AS Typed,
       -- A name in double quotes, as a click fills it in, means exactly that name; anything else, any part of it.
       CASE WHEN LTRIM(RTRIM(ISNULL(@Program, N''))) LIKE N'"_%"' THEN REPLACE(REPLACE(REPLACE(REPLACE(SUBSTRING(LTRIM(RTRIM(ISNULL(@Program, N''))), 2, LEN(LTRIM(RTRIM(ISNULL(@Program, N'')))) - 2), N'!', N'!!'), N'%', N'!%'), N'_', N'!_'), N'[', N'![')
            ELSE N'%' + REPLACE(REPLACE(REPLACE(REPLACE(LTRIM(RTRIM(ISNULL(@Program, N''))), N'!', N'!!'), N'%', N'!%'), N'_', N'!_'), N'[', N'![') + N'%' END AS Pattern,
       TRY_CAST(NULLIF(REPLACE(LTRIM(RTRIM(@Owned)), N',', N''), N'') AS int) AS Owned,
       TRY_CAST(NULLIF(REPLACE(REPLACE(LTRIM(RTRIM(@Price)), N',', N''), N'$', N''), N'') AS decimal(12, 2)) AS Price
INTO #Settings;

SELECT sys.ResourceID
INTO #Members
FROM dbo.fn_rbac_FullCollectionMembership(@UserSIDs) AS fcm
INNER JOIN dbo.fn_rbac_R_System(@UserSIDs) AS sys
    ON sys.ResourceID = fcm.ResourceID
WHERE fcm.CollectionID = @CollID
  AND sys.Client0 = 1
  AND ISNULL(sys.Obsolete0, 0) = 0
  AND ISNULL(sys.Decommissioned0, 0) = 0
  AND (SELECT s.Typed FROM #Settings AS s) <> N''
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Members ON #Members (ResourceID);

SELECT DISTINCT x.ResourceID
INTO #Reporting
FROM dbo.fn_rbac_GS_CCM_RECENTLY_USED_APPS(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Reporting ON #Reporting (ResourceID);

SELECT r.ResourceID, r.LastUsedTime0 AS LastUsed
INTO #Run
FROM (
    SELECT x.ResourceID,
           COALESCE(NULLIF(LTRIM(RTRIM(x.ProductName0)), N''), NULLIF(LTRIM(RTRIM(x.msiDisplayName0)), N''),
                    NULLIF(LTRIM(RTRIM(x.FileDescription0)), N''), x.ExplorerFileName0, N'(no name)') AS Program,
           x.LastUsedTime0
    FROM dbo.fn_rbac_GS_CCM_RECENTLY_USED_APPS(@UserSIDs) AS x
    WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
) AS r
CROSS JOIN #Settings AS s
WHERE r.Program LIKE s.Pattern ESCAPE N'!'
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));

SELECT h.ResourceID, MAX(h.IsInstalled) AS IsInstalled, MAX(h.LastUsed) AS LastUsed
INTO #Have
FROM (
    SELECT r.ResourceID, 0 AS IsInstalled, r.LastUsed
    FROM #Run AS r
    UNION ALL
    SELECT a.ResourceID, 1, NULL
    FROM dbo.fn_rbac_Add_Remove_Programs(@UserSIDs) AS a
    CROSS JOIN #Settings AS s
    WHERE a.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
      AND a.DisplayName0 LIKE s.Pattern ESCAPE N'!'
) AS h
GROUP BY h.ResourceID
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));

SELECT
    c.HaveIt, c.Installed, c.UsedIt, c.NotUsed, c.NoData, s.Owned,
    CASE WHEN s.Owned < c.HaveIt THEN c.HaveIt - s.Owned END AS TooFew,
    CASE WHEN s.Owned >= c.HaveIt THEN s.Owned - c.HaveIt END AS Spare,
    c.NotUsed * s.Price AS NotUsedWorth,
    CASE WHEN s.Owned < c.HaveIt THEN (c.HaveIt - s.Owned) * s.Price END AS TooFewCost
FROM (
    SELECT COUNT(h.ResourceID) AS HaveIt, ISNULL(SUM(h.IsInstalled), 0) AS Installed,
           ISNULL(SUM(CASE WHEN h.LastUsed >= t.Since THEN 1 ELSE 0 END), 0) AS UsedIt,
           ISNULL(SUM(CASE WHEN rp.ResourceID IS NOT NULL AND (h.LastUsed IS NULL OR h.LastUsed < t.Since) THEN 1 ELSE 0 END), 0) AS NotUsed,
           ISNULL(SUM(CASE WHEN rp.ResourceID IS NULL AND h.ResourceID IS NOT NULL THEN 1 ELSE 0 END), 0) AS NoData
    FROM #Settings AS t
    LEFT JOIN #Have AS h ON 1 = 1
    LEFT JOIN #Reporting AS rp ON rp.ResourceID = h.ResourceID
) AS c
CROSS JOIN #Settings AS s
WHERE s.Typed <> N'';

DROP TABLE IF EXISTS #Settings, #Members, #Run, #Have, #Reporting;
