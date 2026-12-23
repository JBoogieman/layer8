/*
Purpose:    One row per valid client device in the collection: whether Windows has moved its Secure Boot certificates
            from the 2011 ones to the 2023 ones, and if not, why. Errors first, updated last.
Parameters: @UserSIDs, @CollID
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001';
Times:      Inventoried = the class's TimeStamp, the site server's local time, shown as is.
Tier:       extra (the class in Reports\Inventory\Secure-Boot-Certificates.mof, which reads Windows' own registry record;
            two steps on the site, nothing runs on devices). Without it the report still shows who has Secure Boot off.
Notes:      From HKLM\SYSTEM\CurrentControlSet\Control\SecureBoot\Servicing (Microsoft KB 5068202): UEFICA2023Status is
            NotStarted, InProgress or Updated; UEFICA2023Error is 0 or the first error, which can be the firmware's own
            code; WindowsUEFICA2023Capable is 1 when the certificate is in the firmware's list and 2 when the device
            also starts from the 2023-signed boot manager. Secure Boot and UEFI come from the stock Firmware class.
Speed:      Members first, then each function's rows for those members into a temp table.
*/
SET NOCOUNT ON;
DROP TABLE IF EXISTS #Members, #Models, #Firmware, #Usage, #Cert;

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
SELECT mn.ResourceID, mn.Model, mn.Family, mn.Generation, mn.IsVirtual
INTO #Models
FROM ModelNames AS mn
WHERE mn.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Models ON #Models (ResourceID);

SELECT x.ResourceID, x.SecureBoot0, x.UEFI0
INTO #Firmware
FROM dbo.fn_rbac_GS_FIRMWARE(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Firmware ON #Firmware (ResourceID);

SELECT x.ResourceID, x.TopConsoleUser0
INTO #Usage
FROM dbo.fn_rbac_GS_SYSTEM_CONSOLE_USAGE(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Usage ON #Usage (ResourceID);

IF OBJECT_ID(N'dbo.fn_rbac_GS_CUSTOM_SECURE_BOOT_SERVICING0') IS NOT NULL
BEGIN
    SELECT x.ResourceID, x.UEFICA2023Status0 AS CertStatus, x.UEFICA2023Error0 AS CertError, x.WindowsUEFICA2023Capable0 AS Capable,
           x.ConfidenceLevel0 AS Confidence, x.TimeStamp
    INTO #Cert
    FROM dbo.fn_rbac_GS_CUSTOM_SECURE_BOOT_SERVICING0(@UserSIDs) AS x
    WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
    OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));

    WITH Raw_rows AS (
        SELECT m.Device, ISNULL(mn.Model, N'Unknown') AS Model, ISNULL(mn.Family, N'Unknown') AS Family, ISNULL(mn.Generation, N'') AS Generation,
            NULLIF(LTRIM(RTRIM(u.TopConsoleUser0)), N'') AS TopUser, fw.SecureBoot0 AS SecureBoot, fw.UEFI0 AS UEFI,
            c.CertStatus, c.CertError, c.Capable, c.Confidence, c.TimeStamp AS Inventoried, CASE WHEN c.ResourceID IS NULL THEN 0 ELSE 1 END AS HasCert
        FROM #Members AS m
        LEFT JOIN #Models AS mn ON mn.ResourceID = m.ResourceID
        LEFT JOIN #Firmware AS fw ON fw.ResourceID = m.ResourceID
        LEFT JOIN #Usage AS u ON u.ResourceID = m.ResourceID
        LEFT JOIN #Cert AS c ON c.ResourceID = m.ResourceID
    ),
    Device_rows AS (
        SELECT r.Device, r.Model, r.Family, r.Generation, r.TopUser, r.CertError, r.Capable, r.Confidence, r.Inventoried,
            CASE WHEN r.CertStatus = N'Updated'             THEN N'Updated'
                 WHEN r.UEFI = 0                            THEN N'No UEFI'
                 WHEN r.SecureBoot = 0                      THEN N'Secure Boot off'
                 WHEN r.HasCert = 0                         THEN N'No data'
                 WHEN r.CertError <> 0                      THEN N'Error'
                 WHEN r.CertStatus = N'InProgress'          THEN N'In progress'
                 WHEN r.CertStatus = N'NotStarted'          THEN N'Not started'
                 ELSE N'No data' END AS Status
        FROM Raw_rows AS r
    )
    SELECT d.Device, d.Model, d.Family, d.Generation, d.TopUser, d.Status,
        CASE d.Status WHEN N'Error' THEN 0 WHEN N'Not started' THEN 1 WHEN N'In progress' THEN 2 WHEN N'Secure Boot off' THEN 3 WHEN N'No UEFI' THEN 4 WHEN N'No data' THEN 5 ELSE 6 END AS StatusSort,
        CASE WHEN d.CertError <> 0 THEN CONVERT(varchar(10), CONVERT(varbinary(4), CAST(d.CertError AS bigint)), 1) END AS ErrorCode,
        CASE d.Capable WHEN 2 THEN N'In use' WHEN 1 THEN N'Installed, not in use yet' WHEN 0 THEN N'Not installed' END AS Certificate,
        d.Confidence, d.Inventoried,
        CASE WHEN d.Status = N'Updated' THEN 1 ELSE 0 END AS IsUpdated,
        CASE WHEN d.Status IN (N'Not started', N'In progress') THEN 1 ELSE 0 END AS IsWaiting,
        CASE WHEN d.Status = N'Error' THEN 1 ELSE 0 END AS IsError,
        CASE WHEN d.Status IN (N'Secure Boot off', N'No UEFI') THEN 1 ELSE 0 END AS IsOff,
        CASE WHEN d.Status = N'No data' THEN 1 ELSE 0 END AS IsNoData
    FROM Device_rows AS d
    ORDER BY StatusSort, d.Family, d.Device;
END
ELSE
BEGIN
    WITH Raw_rows AS (
        SELECT m.Device, ISNULL(mn.Model, N'Unknown') AS Model, ISNULL(mn.Family, N'Unknown') AS Family, ISNULL(mn.Generation, N'') AS Generation,
            NULLIF(LTRIM(RTRIM(u.TopConsoleUser0)), N'') AS TopUser, fw.SecureBoot0 AS SecureBoot, fw.UEFI0 AS UEFI,
            CAST(NULL AS nvarchar(255)) AS CertStatus, CAST(NULL AS int) AS CertError, CAST(NULL AS int) AS Capable, CAST(NULL AS nvarchar(255)) AS Confidence, CAST(NULL AS datetime) AS Inventoried, 0 AS HasCert
        FROM #Members AS m
        LEFT JOIN #Models AS mn ON mn.ResourceID = m.ResourceID
        LEFT JOIN #Firmware AS fw ON fw.ResourceID = m.ResourceID
        LEFT JOIN #Usage AS u ON u.ResourceID = m.ResourceID
    ),
    Device_rows AS (
        SELECT r.Device, r.Model, r.Family, r.Generation, r.TopUser, r.CertError, r.Capable, r.Confidence, r.Inventoried,
            CASE WHEN r.CertStatus = N'Updated'             THEN N'Updated'
                 WHEN r.UEFI = 0                            THEN N'No UEFI'
                 WHEN r.SecureBoot = 0                      THEN N'Secure Boot off'
                 WHEN r.HasCert = 0                         THEN N'No data'
                 WHEN r.CertError <> 0                      THEN N'Error'
                 WHEN r.CertStatus = N'InProgress'          THEN N'In progress'
                 WHEN r.CertStatus = N'NotStarted'          THEN N'Not started'
                 ELSE N'No data' END AS Status
        FROM Raw_rows AS r
    )
    SELECT d.Device, d.Model, d.Family, d.Generation, d.TopUser, d.Status,
        CASE d.Status WHEN N'Error' THEN 0 WHEN N'Not started' THEN 1 WHEN N'In progress' THEN 2 WHEN N'Secure Boot off' THEN 3 WHEN N'No UEFI' THEN 4 WHEN N'No data' THEN 5 ELSE 6 END AS StatusSort,
        CASE WHEN d.CertError <> 0 THEN CONVERT(varchar(10), CONVERT(varbinary(4), CAST(d.CertError AS bigint)), 1) END AS ErrorCode,
        CASE d.Capable WHEN 2 THEN N'In use' WHEN 1 THEN N'Installed, not in use yet' WHEN 0 THEN N'Not installed' END AS Certificate,
        d.Confidence, d.Inventoried,
        CASE WHEN d.Status = N'Updated' THEN 1 ELSE 0 END AS IsUpdated,
        CASE WHEN d.Status IN (N'Not started', N'In progress') THEN 1 ELSE 0 END AS IsWaiting,
        CASE WHEN d.Status = N'Error' THEN 1 ELSE 0 END AS IsError,
        CASE WHEN d.Status IN (N'Secure Boot off', N'No UEFI') THEN 1 ELSE 0 END AS IsOff,
        CASE WHEN d.Status = N'No data' THEN 1 ELSE 0 END AS IsNoData
    FROM Device_rows AS d
    ORDER BY StatusSort, d.Family, d.Device;
END;

DROP TABLE IF EXISTS #Members, #Models, #Firmware, #Usage, #Cert;
