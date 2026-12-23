/*
Purpose:    With @Program set: one row per device in the collection and matching add-in. Blank: the devices where an add-in
            crashed or failed to load. At most 5,000 rows, most trouble first.
Parameters: @UserSIDs, @CollID, @Program (part of an add-in or company name, may be blank), @App (one Office app, or blank),
            @Filter (Slow = blank @Program lists the slow ones instead)
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001', @Program nvarchar(200) = N'', @App nvarchar(100) = N'',
            @Filter nvarchar(20) = N'Other';
Times:      InventoryAt = OFFICE_ADDIN.TimeStamp, the site server's local time, shown as is.
Tier:       default
Notes:      Same names as Addins.sql. @Program is matched as plain text: % _ and [ in it are escaped.
Speed:      As Addins.sql.
*/
SET NOCOUNT ON;
DROP TABLE IF EXISTS #Members, #Addins, #Usage;

SELECT sys.ResourceID, sys.Name0 AS Device
INTO #Members
FROM dbo.fn_rbac_FullCollectionMembership(@UserSIDs) AS fcm
INNER JOIN dbo.fn_rbac_R_System(@UserSIDs) AS sys
    ON sys.ResourceID = fcm.ResourceID
WHERE fcm.CollectionID = @CollID
  AND sys.Client0 = 1
  AND ISNULL(sys.Obsolete0, 0) = 0
  AND ISNULL(sys.Decommissioned0, 0) = 0
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Members ON #Members (ResourceID);

SELECT x.ResourceID, x.OfficeApp0 AS OfficeApp,
       COALESCE(NULLIF(LTRIM(RTRIM(x.FriendlyName0)), N''), NULLIF(LTRIM(RTRIM(x.Id0)), N''), x.FileName0, N'(no name)') AS Addin,
       ISNULL(NULLIF(LTRIM(RTRIM(x.CompanyName0)), N''), N'') AS Company, x.FileVersion0 AS Version, x.Type0 AS AddinType,
       x.LoadBehavior0 AS LoadBehavior, ISNULL(x.LoadCount0, 0) AS Loads, ISNULL(x.LoadFailCount0, 0) AS LoadFails,
       ISNULL(x.CrashCount0, 0) AS Crashes, ISNULL(x.ErrorCount0, 0) AS Errors, NULLIF(x.AverageLoadTimeInMillisecond0, 0) AS LoadMs, x.TimeStamp
INTO #Addins
FROM dbo.fn_rbac_GS_OFFICE_ADDIN(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));

SELECT x.ResourceID, x.TopConsoleUser0
INTO #Usage
FROM dbo.fn_rbac_GS_SYSTEM_CONSOLE_USAGE(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Usage ON #Usage (ResourceID);

WITH pat AS (
    SELECT LTRIM(RTRIM(ISNULL(@Program, N''))) AS Typed,
           -- A name in double quotes, as a click fills it in, means exactly that name; anything else, any part of it.
           CASE WHEN LTRIM(RTRIM(ISNULL(@Program, N''))) LIKE N'"_%"' THEN REPLACE(REPLACE(REPLACE(REPLACE(SUBSTRING(LTRIM(RTRIM(ISNULL(@Program, N''))), 2, LEN(LTRIM(RTRIM(ISNULL(@Program, N'')))) - 2), N'!', N'!!'), N'%', N'!%'), N'_', N'!_'), N'[', N'![')
                ELSE N'%' + REPLACE(REPLACE(REPLACE(REPLACE(LTRIM(RTRIM(ISNULL(@Program, N''))), N'!', N'!!'), N'%', N'!%'), N'_', N'!_'), N'[', N'![') + N'%' END AS Pattern
)
SELECT TOP (5000)
    m.Device, a.Addin, a.OfficeApp, a.Company, a.Version,
    CASE a.LoadBehavior WHEN 3 THEN N'Yes' ELSE N'No' END AS StartsWithOffice,
    a.Crashes, a.LoadFails, CAST(a.LoadMs / 1000.0 AS decimal(9, 1)) AS LoadSeconds, a.TimeStamp AS InventoryAt,
    NULLIF(LTRIM(RTRIM(u.TopConsoleUser0)), N'') AS TopUser
FROM #Addins AS a
INNER JOIN #Members AS m ON m.ResourceID = a.ResourceID
LEFT JOIN #Usage AS u ON u.ResourceID = a.ResourceID
CROSS JOIN pat
WHERE (pat.Typed = N'' AND @Filter <> N'Slow' AND (a.Crashes > 0 OR a.LoadFails > 0))
   OR (pat.Typed = N'' AND @Filter = N'Slow' AND a.LoadMs >= 1000)
   OR (pat.Typed <> N'' AND (a.Addin LIKE pat.Pattern ESCAPE N'!' OR (LEFT(pat.Typed, 1) <> N'"' AND a.Company LIKE pat.Pattern ESCAPE N'!'))
       AND (ISNULL(@App, N'') = N'' OR a.OfficeApp = @App))
ORDER BY a.Crashes DESC, a.LoadFails DESC, m.Device, a.Addin;

DROP TABLE IF EXISTS #Members, #Addins, #Usage;
