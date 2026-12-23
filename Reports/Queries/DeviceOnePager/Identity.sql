/*
Purpose:    One row about one device, picked by name: who and what it is, its client, security basics,
            and how many collections and programs it has. No row when the device doesn't exist or this
            user's role can't see it (the report then says so).
Parameters: @UserSIDs, @DeviceName, @RecordID (one record's ResourceID, or blank; used only if its name is @DeviceName)
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @DeviceName nvarchar(256) = N'DEV02', @RecordID nvarchar(20) = N'';
Times:      CH_ClientSummary times are UTC (lab, Dec 14, 2026): shown in the database server's time zone. LastBoot and WindowsInstalled come from
            hardware inventory as the device reported them. LastHardwareInventory falls back to
            WORKSTATION_STATUS.LastHWScan (site server's local time) when client health has none.
Tier:       default (BitLocker needs BitLocker management data or the Encryptable Volume class, V7;
            without either it says no data)
Notes:      Several records with one name (a rebuilt PC): the client record wins, then the newest.
            Memory: COMPUTER_SYSTEM.TotalPhysicalMemory0 is in KB.
*/
WITH pick AS (
    SELECT TOP (1) sys.ResourceID
    FROM dbo.fn_rbac_R_System(@UserSIDs) AS sys
    WHERE sys.Name0 = @DeviceName
      AND ((ISNULL(sys.Obsolete0, 0) = 0 AND ISNULL(sys.Decommissioned0, 0) = 0) OR sys.ResourceID = TRY_CAST(@RecordID AS int))
    ORDER BY CASE WHEN sys.ResourceID = TRY_CAST(@RecordID AS int) THEN 0 ELSE 1 END, ISNULL(sys.Client0, 0) DESC, sys.ResourceID DESC
)
SELECT
    sys.Name0 AS Device,
    sys.ResourceID,
    ISNULL(sys.Full_Domain_Name0, sys.Resource_Domain_OR_Workgr0) AS Domain,
    cs.Manufacturer0 AS Manufacturer,
    cs.Model0 AS Model,
    bios.SerialNumber0 AS SerialNumber,
    os.Caption0 AS OperatingSystem,
    sys.Build01 AS Build,
    os.InstallDate0 AS WindowsInstalled,
    os.LastBootUpTime0 AS LastBoot,
    CAST(cs.TotalPhysicalMemory0 / 1048576.0 AS decimal(6, 1)) AS MemoryGB,
    pu.UniqueUserName AS PrimaryUser,
    CASE WHEN sys.User_Name0 IS NULL THEN NULL
         ELSE CONCAT(sys.User_Domain0 + N'\', sys.User_Name0) END AS LastUser,
    cu.TopConsoleUser0 AS TopConsoleUser,
    CASE WHEN sys.Client0 = 1 THEN N'Yes' ELSE N'No' END AS Client,
    sys.Client_Version0 AS ClientVersion,
    ISNULL(ch.ClientStateDescription, N'No health data') AS ClientState,
    DATEADD(MINUTE, DATEDIFF(MINUTE, GETUTCDATE(), GETDATE()), ch.LastActiveTime) AS LastActive,
    DATEADD(MINUTE, DATEDIFF(MINUTE, GETUTCDATE(), GETDATE()), ch.LastPolicyRequest) AS LastPolicyRequest,
    -- Client health's date, else the inventory's own (a newly approved client has no summary row for a while).
    ISNULL(DATEADD(MINUTE, DATEDIFF(MINUTE, GETUTCDATE(), GETDATE()), ch.LastHW), ws.LastHWScan) AS LastHardwareInventory,
    DATEADD(MINUTE, DATEDIFF(MINUTE, GETUTCDATE(), GETDATE()), ch.LastSW) AS LastSoftwareInventory,
    DATEADD(MINUTE, DATEDIFF(MINUTE, GETUTCDATE(), GETDATE()), ch.LastDDR) AS LastHeartbeat,
    CASE fw.UEFI0 WHEN 1 THEN N'UEFI' WHEN 0 THEN N'Legacy BIOS' END AS Firmware,
    CASE fw.SecureBoot0 WHEN 1 THEN N'On' WHEN 0 THEN N'Off' END AS SecureBoot,
    LEFT(tpm.SpecVersion0, CHARINDEX(N',', tpm.SpecVersion0 + N',') - 1) AS TpmVersion,
    CASE bl.ProtectionStatus0 WHEN 1 THEN N'On' WHEN 0 THEN N'Off' ELSE N'no data' END AS BitLockerWindowsDrive,
    (SELECT COUNT(*) FROM dbo.fn_rbac_FullCollectionMembership(@UserSIDs) AS fcm
     WHERE fcm.ResourceID = sys.ResourceID) AS Collections,
    -- A row per name and version, as Device details lists them.
    (SELECT COUNT(DISTINCT CONCAT(arp.DisplayName0, NCHAR(9), arp.Version0)) FROM dbo.fn_rbac_Add_Remove_Programs(@UserSIDs) AS arp
     WHERE arp.ResourceID = sys.ResourceID AND arp.DisplayName0 IS NOT NULL) AS Programs
FROM pick
INNER JOIN dbo.fn_rbac_R_System(@UserSIDs) AS sys
    ON sys.ResourceID = pick.ResourceID
LEFT JOIN dbo.fn_rbac_GS_COMPUTER_SYSTEM(@UserSIDs) AS cs
    ON cs.ResourceID = sys.ResourceID
LEFT JOIN dbo.fn_rbac_GS_PC_BIOS(@UserSIDs) AS bios
    ON bios.ResourceID = sys.ResourceID
LEFT JOIN dbo.fn_rbac_GS_OPERATING_SYSTEM(@UserSIDs) AS os
    ON os.ResourceID = sys.ResourceID
LEFT JOIN dbo.fn_rbac_CH_ClientSummary(@UserSIDs) AS ch
    ON ch.ResourceID = sys.ResourceID
LEFT JOIN dbo.fn_rbac_GS_WORKSTATION_STATUS(@UserSIDs) AS ws
    ON ws.ResourceID = sys.ResourceID
LEFT JOIN dbo.fn_rbac_GS_FIRMWARE(@UserSIDs) AS fw
    ON fw.ResourceID = sys.ResourceID
LEFT JOIN dbo.fn_rbac_GS_TPM(@UserSIDs) AS tpm
    ON tpm.ResourceID = sys.ResourceID
LEFT JOIN dbo.fn_rbac_GS_SYSTEM_CONSOLE_USAGE(@UserSIDs) AS cu
    ON cu.ResourceID = sys.ResourceID
OUTER APPLY (
    SELECT TOP (1) umr.UniqueUserName
    FROM dbo.fn_rbac_UserMachineRelationship(@UserSIDs) AS umr
    WHERE umr.MachineResourceID = sys.ResourceID
      AND umr.RelationActive = 1
    ORDER BY umr.CreationTime DESC
) AS pu
OUTER APPLY (
    -- V7: BitLocker management first, then Encryptable Volume.
    SELECT COALESCE(
        (SELECT TOP (1) bd.ProtectionStatus0 FROM dbo.fn_rbac_GS_BITLOCKER_DETAILS(@UserSIDs) AS bd
         WHERE bd.ResourceID = sys.ResourceID AND bd.DriveLetter0 = LEFT(os.WindowsDirectory0, 2)),
        (SELECT TOP (1) ev.ProtectionStatus0 FROM dbo.fn_rbac_GS_ENCRYPTABLE_VOLUME(@UserSIDs) AS ev
         WHERE ev.ResourceID = sys.ResourceID AND ev.DriveLetter0 = LEFT(os.WindowsDirectory0, 2))) AS ProtectionStatus0
) AS bl
