/*
Purpose:    One row per valid client device in the collection: BitLocker on the Windows drive, how it is
            encrypted, and the TPM, Secure Boot and firmware type. Not protected first, then no data.
Parameters: @UserSIDs, @CollID, @Filter (All, NotProtected, NoData)
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001', @Filter nvarchar(20) = N'All';
Times:      none shown
Tier:       default for TPM, Secure Boot and firmware. BitLocker needs one of two sources: ConfigMgr BitLocker
            management (BITLOCKER_DETAILS: class on by default, filled once a BitLocker management policy
            is deployed) or the Encryptable Volume inventory class (off by default). With neither, the
            BitLocker columns say no data.
Notes:      BitLocker management wins when both have a row. Never reads recovery keys (lint rule L12).
            EncryptionMethod and ConversionStatus are Win32_EncryptableVolume's documented values.
            TPM version = the first number of SpecVersion ("2.0, 0, 1.64" is 2.0).
*/
WITH dev AS (
    SELECT sys.ResourceID, sys.Name0 AS Device
    FROM dbo.fn_rbac_FullCollectionMembership(@UserSIDs) AS fcm
    INNER JOIN dbo.fn_rbac_R_System(@UserSIDs) AS sys
        ON sys.ResourceID = fcm.ResourceID
    WHERE fcm.CollectionID = @CollID
      AND sys.Client0 = 1
      AND ISNULL(sys.Obsolete0, 0) = 0
      AND ISNULL(sys.Decommissioned0, 0) = 0
),
b AS (
    SELECT dev.ResourceID, dev.Device,
           LEFT(os.WindowsDirectory0, 2) AS OsDrive,
           bd.ProtectionStatus0 AS BdProtection, bd.EncryptionMethod0 AS BdMethod, bd.ConversionStatus0 AS BdConversion,
           bd.Compliant0 AS BdCompliant, ev.ProtectionStatus0 AS EvProtection
    FROM dev
    LEFT JOIN dbo.fn_rbac_GS_OPERATING_SYSTEM(@UserSIDs) AS os
        ON os.ResourceID = dev.ResourceID
    OUTER APPLY (
        SELECT TOP (1) x.ProtectionStatus0, x.EncryptionMethod0, x.ConversionStatus0, x.Compliant0
        FROM dbo.fn_rbac_GS_BITLOCKER_DETAILS(@UserSIDs) AS x
        WHERE x.ResourceID = dev.ResourceID
          AND x.DriveLetter0 = LEFT(os.WindowsDirectory0, 2)
    ) AS bd
    OUTER APPLY (
        SELECT TOP (1) y.ProtectionStatus0
        FROM dbo.fn_rbac_GS_ENCRYPTABLE_VOLUME(@UserSIDs) AS y
        WHERE y.ResourceID = dev.ResourceID
          AND y.DriveLetter0 = LEFT(os.WindowsDirectory0, 2)
    ) AS ev
),
r AS (
    SELECT b.ResourceID, b.Device, b.OsDrive, b.BdMethod, b.BdConversion, b.BdCompliant,
           COALESCE(b.BdProtection, b.EvProtection) AS Protection,
           CASE WHEN b.BdProtection IS NOT NULL THEN N'BitLocker management'
                WHEN b.EvProtection IS NOT NULL THEN N'Encryptable Volume' ELSE N'' END AS Source
    FROM b
)
SELECT
    r.Device,
    ISNULL(r.OsDrive, N'') AS WindowsDrive,
    CASE r.Protection WHEN 1 THEN N'On' WHEN 0 THEN N'Off' WHEN 2 THEN N'Unknown' ELSE N'no data' END AS BitLocker,
    CASE r.BdMethod WHEN 0 THEN N'None' WHEN 1 THEN N'AES 128 with diffuser' WHEN 2 THEN N'AES 256 with diffuser'
                    WHEN 3 THEN N'AES 128' WHEN 4 THEN N'AES 256' WHEN 5 THEN N'Hardware' WHEN 6 THEN N'XTS-AES 128'
                    WHEN 7 THEN N'XTS-AES 256' ELSE N'' END AS EncryptionMethod,
    CASE r.BdConversion WHEN 0 THEN N'Decrypted' WHEN 1 THEN N'Encrypted' WHEN 2 THEN N'Encrypting'
                        WHEN 3 THEN N'Decrypting' WHEN 4 THEN N'Encryption paused' WHEN 5 THEN N'Decryption paused'
                        ELSE N'' END AS Conversion,
    CASE r.BdCompliant WHEN 1 THEN N'Yes' WHEN 0 THEN N'No' ELSE N'' END AS PolicyCompliant,
    r.Source,
    CASE WHEN tpm.ResourceID IS NULL THEN N'None found'
         ELSE LEFT(tpm.SpecVersion0, CHARINDEX(N',', tpm.SpecVersion0 + N',') - 1) END AS Tpm,
    CASE WHEN tpm.ResourceID IS NULL THEN N''
         WHEN tpm.IsEnabled_InitialValue0 = 1 AND tpm.IsActivated_InitialValue0 = 1 THEN N'Ready'
         ELSE N'Not ready' END AS TpmState,
    CASE fw.SecureBoot0 WHEN 1 THEN N'On' WHEN 0 THEN N'Off' ELSE N'' END AS SecureBoot,
    CASE fw.UEFI0 WHEN 1 THEN N'UEFI' WHEN 0 THEN N'Legacy BIOS' ELSE N'' END AS Firmware
FROM r
LEFT JOIN dbo.fn_rbac_GS_TPM(@UserSIDs) AS tpm
    ON tpm.ResourceID = r.ResourceID
LEFT JOIN dbo.fn_rbac_GS_FIRMWARE(@UserSIDs) AS fw
    ON fw.ResourceID = r.ResourceID
WHERE @Filter = N'All'
   OR (@Filter = N'NotProtected' AND r.Protection = 0)
   OR (@Filter = N'NoData' AND r.Protection IS NULL)
ORDER BY
    CASE WHEN r.Protection = 0 THEN 0 WHEN r.Protection IS NULL THEN 1 ELSE 2 END,
    r.Device
OPTION (RECOMPILE)
