/*
Purpose:    One row per valid client device in the collection: whether Windows is activated, how it was licensed, and how
            many days are left where the licence runs out or has to renew. Not activated first.
Parameters: @UserSIDs, @CollID
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001';
Times:      DaysLeft counts from the last hardware inventory (Windows gives minutes left at that moment), less the days
            since. Inventoried = the class's TimeStamp, the site server's local time, shown as is.
Tier:       extra (the SW Licensing Product class is in every site's inventory list but off by default: tick it in
            Default Client Settings > Hardware Inventory > Set Classes, without its product key properties. No collector)
Notes:      Never reads a product key or any part of one. Only Windows' own licences count (ApplicationID
            55c92734-d682-4d71-983e-d6ec3f16059f), without the Extended Security Updates add-ons. A device can list many
            editions; the activated one wins, else the one Windows is complaining about. LicenseStatus: 0 not
            licensed, 1 licensed, 2 to 4 and 6 grace periods, 5 notification (the "Activate Windows" watermark).
            A licensed row with time left is a KMS one (180 days, renewed every week it can reach the KMS server)
            or an evaluation copy, which stops for good.
Speed:      Members first, then only the Windows rows for those members into a temp table.
*/
SET NOCOUNT ON;
DROP TABLE IF EXISTS #Members, #Lic, #Usage, #OS;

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

SELECT x.ResourceID, x.Name0, x.Description0, x.LicenseStatus0, x.GracePeriodRemaining0, x.TimeStamp
INTO #Lic
FROM dbo.fn_rbac_GS_SOFTWARE_LICENSING_PRODUCT(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
  AND x.ApplicationID0 = N'55c92734-d682-4d71-983e-d6ec3f16059f'
  AND ISNULL(x.Name0, N'') NOT LIKE N'%ESU%'
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Lic ON #Lic (ResourceID);

SELECT x.ResourceID, x.TopConsoleUser0
INTO #Usage
FROM dbo.fn_rbac_GS_SYSTEM_CONSOLE_USAGE(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Usage ON #Usage (ResourceID);

SELECT x.ResourceID, x.Caption0
INTO #OS
FROM dbo.fn_rbac_GS_OPERATING_SYSTEM(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_OS ON #OS (ResourceID);

WITH Best AS (
    SELECT l.ResourceID, l.Name0, l.Description0, l.LicenseStatus0, l.GracePeriodRemaining0, l.TimeStamp,
           ROW_NUMBER() OVER (PARTITION BY l.ResourceID ORDER BY CASE WHEN l.LicenseStatus0 = 1 THEN 0 WHEN l.LicenseStatus0 > 1 THEN 1 ELSE 2 END,
                              l.GracePeriodRemaining0, l.Name0) AS rn
    FROM #Lic AS l
),
Device_rows AS (
    SELECT m.Device, NULLIF(LTRIM(RTRIM(u.TopConsoleUser0)), N'') AS TopUser, REPLACE(os.Caption0, N'Microsoft ', N'') AS OperatingSystem,
        b.LicenseStatus0 AS LicenseStatus, b.TimeStamp AS Inventoried,
        CASE WHEN b.Description0 LIKE N'%TIMEBASED[_]EVAL%'  THEN N'Evaluation copy'
             WHEN b.Description0 LIKE N'%KMSCLIENT%'         THEN N'Volume (KMS or AD)'
             WHEN b.Description0 LIKE N'%VOLUME[_]MAK%'      THEN N'Volume (MAK)'
             WHEN b.Description0 LIKE N'%OEM[_]DM%'          THEN N'OEM (in the firmware)'
             WHEN b.Description0 LIKE N'%OEM%'               THEN N'OEM'
             WHEN b.Description0 LIKE N'%RETAIL%'            THEN N'Retail'
             WHEN b.ResourceID IS NOT NULL                   THEN N'Other' END AS Channel,
        CASE WHEN b.GracePeriodRemaining0 > 0 THEN b.GracePeriodRemaining0 / 1440 - DATEDIFF(DAY, b.TimeStamp, GETDATE()) END AS DaysLeft,
        CASE WHEN b.ResourceID IS NULL THEN N'No data'
             WHEN b.LicenseStatus0 = 1 THEN N'Activated'
             WHEN b.LicenseStatus0 IN (2, 3, 4, 6) THEN N'Grace period'
             WHEN b.LicenseStatus0 = 5 THEN N'Not activated (watermark)'
             ELSE N'Not activated' END AS Status
    FROM #Members AS m
    LEFT JOIN Best AS b ON b.ResourceID = m.ResourceID AND b.rn = 1
    LEFT JOIN #Usage AS u ON u.ResourceID = m.ResourceID
    LEFT JOIN #OS AS os ON os.ResourceID = m.ResourceID
)
SELECT x.Device, x.Status, x.Channel, x.DaysLeft, x.OperatingSystem, x.TopUser, x.Inventoried,
    CASE WHEN x.Status = N'No data' THEN 0 ELSE 1 END AS HasData,
    CASE WHEN x.Status = N'Activated' THEN 1 ELSE 0 END AS IsActivated,
    CASE WHEN x.Status IN (N'Not activated', N'Not activated (watermark)', N'Grace period') THEN 1 ELSE 0 END AS IsNot,
    CASE WHEN x.Status = N'Activated' AND x.DaysLeft < 30 THEN 1 ELSE 0 END AS IsEnding,
    CASE WHEN x.Status IN (N'Not activated', N'Not activated (watermark)', N'Grace period') OR (x.Status = N'Activated' AND x.DaysLeft < 30) THEN 1 ELSE 0 END AS IsProblem,
    CASE x.Status WHEN N'Not activated (watermark)' THEN 0 WHEN N'Not activated' THEN 1 WHEN N'Grace period' THEN 2 WHEN N'Activated' THEN 3 ELSE 4 END AS StatusSort
FROM Device_rows AS x
ORDER BY StatusSort, x.DaysLeft, x.Device;

DROP TABLE IF EXISTS #Members, #Lic, #Usage, #OS;
