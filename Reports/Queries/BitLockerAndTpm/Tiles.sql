/*
Purpose:    One row for the BitLocker and TPM tiles: valid client devices, BitLocker percent on the Windows
            drive over devices that report it, devices not protected, devices with no BitLocker data,
            and TPM 2.0 percent.
Parameters: @UserSIDs, @CollID
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001';
Times:      none shown
Tier:       as BitLockerAndTpm\Devices.sql (V7 in STYLE.md)
Notes:      Same sources and rule as Devices.sql and the Executive summary: BitLocker management first,
            then Encryptable Volume.
*/
WITH dev AS (
    SELECT sys.ResourceID
    FROM dbo.fn_rbac_FullCollectionMembership(@UserSIDs) AS fcm
    INNER JOIN dbo.fn_rbac_R_System(@UserSIDs) AS sys
        ON sys.ResourceID = fcm.ResourceID
    WHERE fcm.CollectionID = @CollID
      AND sys.Client0 = 1
      AND ISNULL(sys.Obsolete0, 0) = 0
      AND ISNULL(sys.Decommissioned0, 0) = 0
),
p AS (
    SELECT dev.ResourceID,
           COALESCE(
               (SELECT TOP (1) x.ProtectionStatus0 FROM dbo.fn_rbac_GS_BITLOCKER_DETAILS(@UserSIDs) AS x
                WHERE x.ResourceID = dev.ResourceID AND x.DriveLetter0 = LEFT(os.WindowsDirectory0, 2)),
               (SELECT TOP (1) y.ProtectionStatus0 FROM dbo.fn_rbac_GS_ENCRYPTABLE_VOLUME(@UserSIDs) AS y
                WHERE y.ResourceID = dev.ResourceID AND y.DriveLetter0 = LEFT(os.WindowsDirectory0, 2))) AS Protection
    FROM dev
    LEFT JOIN dbo.fn_rbac_GS_OPERATING_SYSTEM(@UserSIDs) AS os
        ON os.ResourceID = dev.ResourceID
)
SELECT
    COUNT(*) AS Devices,
    CAST(100.0 * SUM(CASE WHEN p.Protection = 1 THEN 1 ELSE 0 END)
         / NULLIF(SUM(CASE WHEN p.Protection IS NOT NULL THEN 1 ELSE 0 END), 0) AS decimal(5, 1)) AS BitLockerPercent,
    SUM(CASE WHEN p.Protection IS NOT NULL THEN 1 ELSE 0 END) AS BitLockerReporting,
    SUM(CASE WHEN p.Protection = 0 THEN 1 ELSE 0 END) AS NotProtected,
    SUM(CASE WHEN p.Protection IS NULL THEN 1 ELSE 0 END) AS NoBitLockerData,
    CAST(100.0 * SUM(CASE WHEN tpm.SpecVersion0 LIKE N'2.0%' THEN 1 ELSE 0 END) / NULLIF(COUNT(*), 0) AS decimal(5, 1)) AS Tpm20Percent
FROM p
LEFT JOIN dbo.fn_rbac_GS_TPM(@UserSIDs) AS tpm
    ON tpm.ResourceID = p.ResourceID
