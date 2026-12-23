/*
Purpose:    One row per internal disk on each valid client device in the collection, with what Windows says about its
            health and whether it's a spinning disk. A device with no disk data gets one row with no disk.
Parameters: @UserSIDs, @CollID
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001';
Times:      InventoryAt = PHYSICAL_DISK.TimeStamp, the site server's local time, shown as is.
Tier:       default (the Physical Disk class, MSFT_PhysicalDisk)
Notes:      HealthStatus0 is Windows' own answer: 0 healthy, 1 warning, 2 unhealthy, 5 unknown. It says a disk has
            trouble now, it doesn't predict. MediaType0: 3 spinning, 4 SSD, 5 storage-class memory, 0 not said.
            USB sticks, SD cards and mounted image files (BusType0 7, 12, 14, 15) are left out.
Speed:      Members first, then each ConfigMgr function read once into a temp table (members only).
*/
SET NOCOUNT ON;
DROP TABLE IF EXISTS #Members, #Models, #Disks, #Usage;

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

SELECT x.ResourceID, x.FriendlyName0, x.Model0, x.SerialNumber0, x.FirmwareVersion0, x.BusType0, x.MediaType0,
       x.HealthStatus0, x.Size0, x.TimeStamp
INTO #Disks
FROM dbo.fn_rbac_GS_PHYSICAL_DISK(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
  AND ISNULL(x.BusType0, 0) NOT IN (7, 12, 14, 15)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Disks ON #Disks (ResourceID);

SELECT x.ResourceID, x.TopConsoleUser0
INTO #Usage
FROM dbo.fn_rbac_GS_SYSTEM_CONSOLE_USAGE(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Usage ON #Usage (ResourceID);

WITH Disk_rows AS (
    SELECT
        m.ResourceID,
        m.Device,
        ISNULL(mn.Model, N'Unknown') AS Model,
        NULLIF(LTRIM(RTRIM(u.TopConsoleUser0)), N'') AS TopUser,
        CASE WHEN d.ResourceID IS NULL THEN 0 ELSE 1 END AS HasDisk,
        COALESCE(NULLIF(LTRIM(RTRIM(d.Model0)), N''), NULLIF(LTRIM(RTRIM(d.FriendlyName0)), N''), N'Unknown disk') AS DiskModel,
        NULLIF(LTRIM(RTRIM(d.SerialNumber0)), N'') AS SerialNumber,
        NULLIF(LTRIM(RTRIM(d.FirmwareVersion0)), N'') AS Firmware,
        d.Size0 / 1000000000.0 AS SizeGB,
        CASE d.MediaType0 WHEN 3 THEN N'Spinning' WHEN 4 THEN N'SSD' WHEN 5 THEN N'Storage-class memory' ELSE N'Not reported' END AS DiskType,
        CASE d.BusType0 WHEN 1 THEN N'SCSI' WHEN 3 THEN N'ATA' WHEN 8 THEN N'RAID' WHEN 9 THEN N'iSCSI' WHEN 10 THEN N'SAS'
                        WHEN 11 THEN N'SATA' WHEN 13 THEN N'eMMC' WHEN 16 THEN N'Storage Spaces' WHEN 17 THEN N'NVMe' ELSE N'Other' END AS Connection,
        CASE WHEN d.ResourceID IS NULL THEN N'No disk data'
             WHEN d.HealthStatus0 = 2 THEN N'Failing'
             WHEN d.HealthStatus0 = 1 THEN N'Warning'
             WHEN d.HealthStatus0 = 0 THEN N'Healthy'
             ELSE N'Unknown' END AS Health,
        d.TimeStamp AS InventoryAt,
        ROW_NUMBER() OVER (PARTITION BY m.ResourceID ORDER BY d.HealthStatus0 DESC, d.SerialNumber0) AS DeviceRow
    FROM #Members AS m
    LEFT JOIN #Models AS mn ON mn.ResourceID = m.ResourceID
    LEFT JOIN #Usage AS u ON u.ResourceID = m.ResourceID
    LEFT JOIN #Disks AS d ON d.ResourceID = m.ResourceID
)
SELECT
    r.Device, r.Model, r.TopUser, r.DiskModel, r.SerialNumber, r.Firmware, r.SizeGB, r.DiskType, r.Connection, r.Health, r.InventoryAt,
    r.HasDisk,
    CASE WHEN r.DeviceRow = 1 THEN 1 ELSE 0 END AS IsDevice,
    CASE WHEN r.Health = N'Failing' THEN 1 ELSE 0 END AS IsFailing,
    CASE WHEN r.Health = N'Warning' THEN 1 ELSE 0 END AS IsWarning,
    CASE WHEN r.HasDisk = 1 AND r.DiskType = N'Spinning' THEN 1 ELSE 0 END AS IsSpinning,
    CASE WHEN r.HasDisk = 0 THEN 1 ELSE 0 END AS IsNoData
FROM Disk_rows AS r
ORDER BY CASE r.Health WHEN N'Failing' THEN 0 WHEN N'Warning' THEN 1 WHEN N'Unknown' THEN 2 WHEN N'Healthy' THEN 3 ELSE 4 END,
         CASE WHEN r.DiskType = N'Spinning' THEN 0 ELSE 1 END, r.Device, r.SerialNumber;

DROP TABLE IF EXISTS #Members, #Models, #Disks, #Usage;
