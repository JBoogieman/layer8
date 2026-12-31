/*
Purpose:    One row per valid client device in the collection: its Microsoft 365 Apps version, update channel, and
            whether it is behind the newest build the site has seen on that channel.
Parameters: @UserSIDs, @CollID
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001';
Times:      InventoryAt = OFFICE365PROPLUSCONFIGURATIONS.TimeStamp, the site server's local time, shown as is.
Tier:       default (the Office 365 ProPlus Configurations class is on in a stock site's hardware inventory)
Notes:      A device can report a row with every column empty (lab, Dec 2026): only rows with VersionToReport0 count
            as an install. The channel is the first of UpdateChannel0, GPOChannel0, cfgUpdateChannel0 and CDNBaseUrl0
            that holds a value; each is a channel URL or ID ending in the channel's GUID, named from Microsoft's list
            (an unknown GUID shows as "Other channel"). Behind = a lower build than the newest one seen on the same
            channel in this collection. No internet lookup, so a whole collection that is behind looks current;
            the report says so.
Speed:      Members first, then each ConfigMgr function read once into a temp table (members only).
*/
SET NOCOUNT ON;
DROP TABLE IF EXISTS #Members, #Models, #Office, #Usage;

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
SELECT mn.ResourceID, mn.Model
INTO #Models
FROM ModelNames AS mn
WHERE mn.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Models ON #Models (ResourceID);

SELECT x.ResourceID, x.VersionToReport0, x.UpdateChannel0, x.GPOChannel0, x.cfgUpdateChannel0, x.CDNBaseUrl0,
       x.Platform0, x.UpdatesEnabled0, x.SharedComputerLicensing0, x.TimeStamp
INTO #Office
FROM dbo.fn_rbac_GS_OFFICE365PROPLUSCONFIGURATIONS(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
  AND NULLIF(LTRIM(RTRIM(x.VersionToReport0)), N'') IS NOT NULL
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Office ON #Office (ResourceID);

SELECT x.ResourceID, x.TopConsoleUser0
INTO #Usage
FROM dbo.fn_rbac_GS_SYSTEM_CONSOLE_USAGE(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Usage ON #Usage (ResourceID);

WITH Office_rows AS (
    SELECT
        o.ResourceID,
        LTRIM(RTRIM(o.VersionToReport0)) AS Version,
        -- The build is the version's last two parts (16.0.19328.20190 -> 19328.20190), compared as numbers.
        TRY_CAST(PARSENAME(LTRIM(RTRIM(o.VersionToReport0)), 2) AS int) AS BuildMajor,
        TRY_CAST(PARSENAME(LTRIM(RTRIM(o.VersionToReport0)), 1) AS int) AS BuildMinor,
        LOWER(RIGHT(COALESCE(NULLIF(LTRIM(RTRIM(o.UpdateChannel0)), N''), NULLIF(LTRIM(RTRIM(o.GPOChannel0)), N''),
                             NULLIF(LTRIM(RTRIM(o.cfgUpdateChannel0)), N''), NULLIF(LTRIM(RTRIM(o.CDNBaseUrl0)), N'')), 36)) AS ChannelId,
        o.Platform0 AS Platform,
        o.UpdatesEnabled0 AS UpdatesEnabled,
        o.SharedComputerLicensing0 AS SharedComputerLicensing,
        o.TimeStamp AS InventoryAt,
        ROW_NUMBER() OVER (PARTITION BY o.ResourceID
                           ORDER BY TRY_CAST(PARSENAME(LTRIM(RTRIM(o.VersionToReport0)), 2) AS int) DESC,
                                    TRY_CAST(PARSENAME(LTRIM(RTRIM(o.VersionToReport0)), 1) AS int) DESC) AS rn
    FROM #Office AS o
),
Named AS (
    SELECT
        r.ResourceID, r.Version, r.BuildMajor, r.BuildMinor, r.Platform, r.UpdatesEnabled, r.SharedComputerLicensing, r.InventoryAt,
        CASE r.ChannelId
            WHEN N'492350f6-3a01-4f97-b9c0-c7c6ddf67d60' THEN N'Current Channel'
            WHEN N'64256afe-f5d9-4f86-8936-8840a6a4f5be' THEN N'Current Channel (Preview)'
            WHEN N'55336b82-a18d-4dd6-b5f6-9e5095c314a6' THEN N'Monthly Enterprise Channel'
            WHEN N'7ffbc6bf-bc32-4f92-8982-f9dd17fd3114' THEN N'Semi-Annual Enterprise Channel'
            WHEN N'b8f9b850-328d-4355-9145-c59439a0c4cf' THEN N'Semi-Annual Enterprise Channel (Preview)'
            WHEN N'5440fd1f-7ecb-4221-8110-145efaa6372f' THEN N'Beta Channel'
            WHEN N'5030841d-c919-4594-8d2d-84ae4f96e58e' THEN N'Office LTSC 2021'
            WHEN N'f2e724c1-748f-4b47-8fb8-8e0d210e9208' THEN N'Office 2019'
            ELSE CASE WHEN r.ChannelId IS NULL THEN N'Channel not reported' ELSE N'Other channel' END
        END AS Channel
    FROM Office_rows AS r
    WHERE r.rn = 1
),
Newest AS (
    -- The newest build seen on each channel in this collection.
    SELECT n.Channel, n.Version AS NewestVersion, n.BuildMajor, n.BuildMinor
    FROM (
        SELECT x.Channel, x.Version, x.BuildMajor, x.BuildMinor,
               ROW_NUMBER() OVER (PARTITION BY x.Channel ORDER BY x.BuildMajor DESC, x.BuildMinor DESC) AS rn
        FROM Named AS x
        WHERE x.BuildMajor IS NOT NULL
    ) AS n
    WHERE n.rn = 1
),
Device_rows AS (
    SELECT
        m.Device,
        ISNULL(mn.Model, N'Unknown') AS Model,
        NULLIF(LTRIM(RTRIM(u.TopConsoleUser0)), N'') AS TopUser,
        ISNULL(n.Channel, N'No Microsoft 365 Apps') AS Channel,
        n.Version,
        nw.NewestVersion,
        n.Platform,
        n.UpdatesEnabled,
        n.SharedComputerLicensing,
        n.InventoryAt,
        CASE
            WHEN n.ResourceID IS NULL THEN N'Not found'
            WHEN n.BuildMajor IS NULL OR nw.BuildMajor IS NULL THEN N'Unknown build'
            WHEN n.BuildMajor < nw.BuildMajor OR (n.BuildMajor = nw.BuildMajor AND n.BuildMinor < nw.BuildMinor) THEN N'Behind'
            ELSE N'Newest seen'
        END AS Status
    FROM #Members AS m
    LEFT JOIN #Models AS mn ON mn.ResourceID = m.ResourceID
    LEFT JOIN #Usage AS u ON u.ResourceID = m.ResourceID
    LEFT JOIN Named AS n ON n.ResourceID = m.ResourceID
    LEFT JOIN Newest AS nw ON nw.Channel = n.Channel
)
SELECT
    d.Device, d.Model, d.TopUser, d.Channel, d.Version, d.NewestVersion, d.Platform,
    CASE d.UpdatesEnabled WHEN N'True' THEN N'Yes' WHEN N'False' THEN N'No' ELSE d.UpdatesEnabled END AS UpdatesEnabled,
    d.SharedComputerLicensing, d.InventoryAt, d.Status,
    CASE WHEN d.Status <> N'Not found' THEN 1 ELSE 0 END AS HasOffice,
    CASE WHEN d.Status = N'Behind' THEN 1 ELSE 0 END AS IsBehind,
    CASE WHEN d.Status = N'Newest seen' THEN 1 ELSE 0 END AS IsNewest,
    CASE WHEN d.UpdatesEnabled = N'False' THEN 1 ELSE 0 END AS IsUpdatesOff,
    CASE WHEN d.Status = N'Not found' THEN 1 ELSE 0 END AS IsNotFound
FROM Device_rows AS d
ORDER BY CASE d.Status WHEN N'Behind' THEN 0 WHEN N'Unknown build' THEN 1 WHEN N'Newest seen' THEN 2 ELSE 3 END, d.Channel, d.Version, d.Device;

DROP TABLE IF EXISTS #Members, #Models, #Office, #Usage;
