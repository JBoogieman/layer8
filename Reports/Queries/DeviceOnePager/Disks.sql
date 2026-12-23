/*
Purpose:    The fixed disks of one device, picked by name: size, free space and BitLocker per drive.
Parameters: @UserSIDs, @DeviceName, @RecordID (one record's ResourceID, or blank; used only if its name is @DeviceName)
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @DeviceName nvarchar(256) = N'DEV02', @RecordID nvarchar(20) = N'';
Times:      none
Tier:       default (BitLocker needs the ENCRYPTABLE_VOLUME inventory class; without it it says no data)
Notes:      Same device pick as Identity.sql. LOGICAL_DISK sizes are in MB. DriveType0 3 = fixed disk.
*/
WITH pick AS (
    SELECT TOP (1) sys.ResourceID
    FROM dbo.fn_rbac_R_System(@UserSIDs) AS sys
    WHERE sys.Name0 = @DeviceName
      AND ((ISNULL(sys.Obsolete0, 0) = 0 AND ISNULL(sys.Decommissioned0, 0) = 0) OR sys.ResourceID = TRY_CAST(@RecordID AS int))
    ORDER BY CASE WHEN sys.ResourceID = TRY_CAST(@RecordID AS int) THEN 0 ELSE 1 END, ISNULL(sys.Client0, 0) DESC, sys.ResourceID DESC
)
SELECT
    ld.DeviceID0 AS Drive,
    ISNULL(ld.VolumeName0, N'') AS Label,
    ld.FileSystem0 AS FileSystem,
    CAST(ld.Size0 / 1024.0 AS decimal(9, 1)) AS SizeGB,
    CAST(ld.FreeSpace0 / 1024.0 AS decimal(9, 1)) AS FreeGB,
    CAST(100.0 * ld.FreeSpace0 / NULLIF(ld.Size0, 0) AS decimal(5, 1)) AS FreePercent,
    CASE COALESCE(bd.ProtectionStatus0, ev.ProtectionStatus0) WHEN 1 THEN N'On' WHEN 0 THEN N'Off' ELSE N'no data' END AS BitLocker
FROM pick
INNER JOIN dbo.fn_rbac_GS_LOGICAL_DISK(@UserSIDs) AS ld
    ON ld.ResourceID = pick.ResourceID
-- V7: BitLocker management first, then Encryptable Volume (as Identity.sql and the BitLocker report).
OUTER APPLY (
    SELECT TOP (1) x.ProtectionStatus0 FROM dbo.fn_rbac_GS_BITLOCKER_DETAILS(@UserSIDs) AS x
    WHERE x.ResourceID = ld.ResourceID AND x.DriveLetter0 = ld.DeviceID0
) AS bd
OUTER APPLY (
    SELECT TOP (1) y.ProtectionStatus0 FROM dbo.fn_rbac_GS_ENCRYPTABLE_VOLUME(@UserSIDs) AS y
    WHERE y.ResourceID = ld.ResourceID AND y.DriveLetter0 = ld.DeviceID0
) AS ev
WHERE ld.DriveType0 = 3
ORDER BY ld.DeviceID0
