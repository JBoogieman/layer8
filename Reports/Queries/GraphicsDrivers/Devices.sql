/*
Purpose:    One row per graphics card on each valid client device in the collection: its driver version and date, and
            whether it is behind the newest version seen on the same card in the collection. A device with no graphics
            data gets one row with no card.
Parameters: @UserSIDs, @CollID
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001';
Times:      DriverDate = VIDEO_CONTROLLER.DriverDate0, the date the maker gave the driver, shown as a date only.
Tier:       default (the Video Controller class)
Notes:      No internet lookup, so if every device is behind, they all look current; the report says so. Versions are
            compared as numbers, part by part, on the same card name only. Windows' own adapters (Remote Display, Hyper-V
            and other virtual ones) are left out. A physical device whose only adapter is Microsoft Basic Display
            Adapter has no graphics driver installed. Old = the driver's date is over 2 years ago.
Speed:      Members first, then each ConfigMgr function read once into a temp table (members only).
*/
SET NOCOUNT ON;
DROP TABLE IF EXISTS #Members, #Models, #Cards, #Usage;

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

WITH
--#include ModelNames
SELECT mn.ResourceID, mn.Model, mn.IsVirtual
INTO #Models
FROM ModelNames AS mn
WHERE mn.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Models ON #Models (ResourceID);

SELECT x.ResourceID, LTRIM(RTRIM(x.Name0)) AS Name, x.AdapterCompatibility0, LTRIM(RTRIM(x.DriverVersion0)) AS Version, x.DriverDate0
INTO #Cards
FROM dbo.fn_rbac_GS_VIDEO_CONTROLLER(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
  AND NULLIF(LTRIM(RTRIM(x.Name0)), N'') IS NOT NULL
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Cards ON #Cards (ResourceID);

SELECT x.ResourceID, x.TopConsoleUser0
INTO #Usage
FROM dbo.fn_rbac_GS_SYSTEM_CONSOLE_USAGE(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Usage ON #Usage (ResourceID);

WITH Real_cards AS (
    -- One row per card name and device (two of the same card count once).
    SELECT c.ResourceID, c.Name AS Card, MAX(c.Version) AS Version, MAX(c.DriverDate0) AS DriverDate
    FROM #Cards AS c
    WHERE c.Name NOT LIKE N'Microsoft %'
      AND ISNULL(c.AdapterCompatibility0, N'') NOT LIKE N'(Standard%'
      AND c.Name NOT LIKE N'VMware%' AND c.Name NOT LIKE N'%QXL%' AND c.Name NOT LIKE N'VirtualBox%' AND c.Name NOT LIKE N'Citrix%'
    GROUP BY c.ResourceID, c.Name
),
Parsed AS (
    SELECT r.ResourceID, r.Card, r.Version, r.DriverDate,
           ISNULL(TRY_CAST(PARSENAME(r.Version, 4) AS bigint), 0) AS V1, ISNULL(TRY_CAST(PARSENAME(r.Version, 3) AS bigint), 0) AS V2,
           ISNULL(TRY_CAST(PARSENAME(r.Version, 2) AS bigint), 0) AS V3, ISNULL(TRY_CAST(PARSENAME(r.Version, 1) AS bigint), 0) AS V4
    FROM Real_cards AS r
),
Ranked AS (
    SELECT p.ResourceID, p.Card, p.Version, p.DriverDate,
           DENSE_RANK() OVER (PARTITION BY p.Card ORDER BY p.V1 DESC, p.V2 DESC, p.V3 DESC, p.V4 DESC) AS VersionRank,
           FIRST_VALUE(p.Version) OVER (PARTITION BY p.Card ORDER BY p.V1 DESC, p.V2 DESC, p.V3 DESC, p.V4 DESC ROWS UNBOUNDED PRECEDING) AS NewestVersion
    FROM Parsed AS p
),
Basic_only AS (
    -- Devices whose adapters are all Windows' own, at least one of them the basic one.
    SELECT c.ResourceID
    FROM #Cards AS c
    WHERE c.ResourceID NOT IN (SELECT r.ResourceID FROM Real_cards AS r)
    GROUP BY c.ResourceID
    HAVING MAX(CASE WHEN c.Name = N'Microsoft Basic Display Adapter' THEN 1 ELSE 0 END) = 1
),
Device_rows AS (
    SELECT
        m.ResourceID,
        m.Device,
        ISNULL(mn.Model, N'Unknown') AS Model,
        NULLIF(LTRIM(RTRIM(u.TopConsoleUser0)), N'') AS TopUser,
        CASE WHEN r.ResourceID IS NULL THEN 0 ELSE 1 END AS HasCard,
        COALESCE(r.Card, CASE WHEN b.ResourceID IS NOT NULL AND ISNULL(mn.IsVirtual, 0) = 0 THEN N'Microsoft Basic Display Adapter' END) AS Card,
        r.Version,
        r.NewestVersion,
        CAST(r.DriverDate AS date) AS DriverDate,
        CASE WHEN r.VersionRank > 1 THEN 1 ELSE 0 END AS IsBehind,
        CASE WHEN r.DriverDate < DATEADD(YEAR, -2, GETDATE()) THEN 1 ELSE 0 END AS IsOld,
        CASE WHEN r.ResourceID IS NULL AND b.ResourceID IS NOT NULL AND ISNULL(mn.IsVirtual, 0) = 0 THEN 1 ELSE 0 END AS IsBasic,
        ROW_NUMBER() OVER (PARTITION BY m.ResourceID ORDER BY r.VersionRank DESC, r.Card) AS DeviceRow
    FROM #Members AS m
    LEFT JOIN #Models AS mn ON mn.ResourceID = m.ResourceID
    LEFT JOIN #Usage AS u ON u.ResourceID = m.ResourceID
    LEFT JOIN Ranked AS r ON r.ResourceID = m.ResourceID
    LEFT JOIN Basic_only AS b ON b.ResourceID = m.ResourceID
)
SELECT
    d.Device, d.Model, d.TopUser, d.Card, d.Version, d.NewestVersion, d.DriverDate,
    CASE WHEN d.IsBasic = 1 THEN N'No graphics driver' WHEN d.HasCard = 0 THEN N'No graphics card listed'
         WHEN d.IsBehind = 1 THEN N'Behind' ELSE N'Newest seen' END AS Status,
    d.HasCard, d.IsBehind, d.IsOld, d.IsBasic,
    CASE WHEN d.DeviceRow = 1 THEN 1 ELSE 0 END AS IsDevice,
    CASE WHEN d.IsBehind = 1 OR d.IsBasic = 1 THEN 1 ELSE 0 END AS NeedsDriver
FROM Device_rows AS d
ORDER BY CASE WHEN d.IsBasic = 1 THEN 0 WHEN d.IsBehind = 1 THEN 1 WHEN d.HasCard = 1 THEN 2 ELSE 3 END, d.DriverDate, d.Device;

DROP TABLE IF EXISTS #Members, #Models, #Cards, #Usage;
