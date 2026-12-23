/*
Purpose:    Office add-ins on the valid client devices in the collection, one row per add-in and Office app: devices,
            versions, crashes, load failures and load time, the troublesome first (top 300). Then one row per Office app
            with the documents opened and how many had macros. Always one Totals row for the tiles.
Parameters: @UserSIDs, @CollID, @Filter (Other = not from Microsoft, Problems, Slow, All)
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001', @Filter nvarchar(20) = N'Other';
Times:      none shown
Tier:       default (the Office add-in and document classes are on in a stock site)
Notes:      Microsoft's own add-ins (company Microsoft Corporation, or a Microsoft or OneNote name with no company) are hidden
            unless @Filter is All. Starts with Office = LoadBehavior0 3 (Microsoft: 3 loads at startup, 2 and 0 don't).
            Load, failure, crash and time figures are what the device reported; all 0 can also mean Office hasn't
            recorded any yet (lab, Dec 22, 2026).
Speed:      Members first, then each class once for them into a temp table.
*/
SET NOCOUNT ON;
DROP TABLE IF EXISTS #Members, #Addins, #Docs;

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

SELECT x.ResourceID, x.OfficeApp0 AS OfficeApp, ISNULL(x.TotalMacroDocs0, 0) AS MacroDocs, ISNULL(x.TotalMacroDocs0, 0) + ISNULL(x.TotalNonMacroDocs0, 0) AS Docs
INTO #Docs
FROM dbo.fn_rbac_GS_OFFICE_DOCUMENTMETRIC(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));

WITH Marked AS (
    SELECT a.ResourceID, a.OfficeApp, a.Addin, a.Company, a.Version, a.AddinType, a.LoadBehavior, a.LoadFails, a.Crashes, a.LoadMs,
           CASE WHEN a.Company LIKE N'Microsoft%' OR (a.Company = N'' AND (a.Addin LIKE N'Microsoft %' OR a.Addin LIKE N'OneNote %')) THEN 1 ELSE 0 END AS IsMicrosoft,
           CASE WHEN a.LoadFails > 0 OR a.Crashes > 0 THEN 1 ELSE 0 END AS HasProblem,
           CASE WHEN a.LoadMs >= 1000 THEN 1 ELSE 0 END AS IsSlow
    FROM #Addins AS a
),
Grouped AS (
    SELECT k.Addin, k.OfficeApp, MAX(k.Company) AS Company, MAX(k.AddinType) AS AddinType, COUNT(DISTINCT k.ResourceID) AS Devices,
           COUNT(DISTINCT k.Version) AS Versions, COUNT(DISTINCT CASE WHEN k.LoadBehavior = 3 THEN k.ResourceID END) AS StartsWithOffice,
           SUM(k.Crashes) AS Crashes, SUM(k.LoadFails) AS LoadFails, AVG(k.LoadMs * 1.0) / 1000 AS LoadSeconds,
           COUNT(DISTINCT CASE WHEN k.HasProblem = 1 THEN k.ResourceID END) AS ProblemDevices
    FROM Marked AS k
    WHERE @Filter = N'All' OR (@Filter = N'Problems' AND (k.HasProblem = 1 OR k.IsSlow = 1)) OR (@Filter = N'Slow' AND k.IsSlow = 1)
       OR (@Filter NOT IN (N'All', N'Problems', N'Slow') AND k.IsMicrosoft = 0)
    GROUP BY k.Addin, k.OfficeApp
),
Ranked AS (
    SELECT g.Addin, g.OfficeApp, g.Company, g.AddinType, g.Devices, g.Versions, g.StartsWithOffice, g.Crashes, g.LoadFails, g.LoadSeconds,
           ROW_NUMBER() OVER (ORDER BY g.ProblemDevices DESC, g.Devices DESC, g.Addin, g.OfficeApp) AS Sort
    FROM Grouped AS g
)
SELECT N'Totals' AS Section, NULL AS Addin, NULL AS OfficeApp, NULL AS Company, NULL AS AddinType, NULL AS Devices, NULL AS Versions, NULL AS StartsWithOffice,
       NULL AS Crashes, NULL AS LoadFails, CAST(NULL AS decimal(9, 1)) AS LoadSeconds, 0 AS Sort, NULL AS Docs, NULL AS MacroDocs,
       (SELECT COUNT(*) FROM #Members) AS AllDevices,
       (SELECT COUNT(DISTINCT a.ResourceID) FROM #Addins AS a) AS Reporting,
       (SELECT COUNT(DISTINCT k.Addin) FROM Marked AS k WHERE k.IsMicrosoft = 0) AS OtherAddins,
       CASE WHEN NOT EXISTS (SELECT 1 FROM #Addins) THEN NULL ELSE (SELECT COUNT(DISTINCT k.ResourceID) FROM Marked AS k WHERE k.HasProblem = 1) END AS DevicesProblem,
       CASE WHEN NOT EXISTS (SELECT 1 FROM #Addins) THEN NULL ELSE (SELECT COUNT(DISTINCT k.ResourceID) FROM Marked AS k WHERE k.IsSlow = 1) END AS DevicesSlow,
       CASE WHEN NOT EXISTS (SELECT 1 FROM #Docs) THEN NULL ELSE (SELECT COUNT(DISTINCT d.ResourceID) FROM #Docs AS d WHERE d.MacroDocs > 0) END AS DevicesMacros
UNION ALL
SELECT N'Addin', r.Addin, r.OfficeApp, r.Company, r.AddinType, r.Devices, r.Versions, r.StartsWithOffice, r.Crashes, r.LoadFails, CAST(r.LoadSeconds AS decimal(9, 1)), r.Sort,
       NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL
FROM Ranked AS r
WHERE r.Sort <= 300
UNION ALL
SELECT N'Docs', NULL, d.OfficeApp, NULL, NULL, COUNT(DISTINCT CASE WHEN d.MacroDocs > 0 THEN d.ResourceID END), NULL, NULL, NULL, NULL, NULL, 1000,
       SUM(d.Docs), SUM(d.MacroDocs), NULL, NULL, NULL, NULL, NULL, NULL
FROM #Docs AS d
GROUP BY d.OfficeApp
ORDER BY Sort, OfficeApp;

DROP TABLE IF EXISTS #Members, #Addins, #Docs;
