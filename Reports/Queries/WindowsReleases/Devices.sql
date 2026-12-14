/*
Purpose:    One row per valid client device in the collection: the Windows release it runs, whether that is the
            target release, and for a device that's behind, why (Windows' own upgrade check says whether its
            hardware stops the update). The report groups the rows by release, and by model family and generation.
Parameters: @UserSIDs, @CollID, @TargetBuild (a build number as text; 0 = the release Windows offers most of
            the collection's devices, else the newest release in the collection)
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001', @TargetBuild nvarchar(10) = N'0';
Times:      OnItSince = OPERATING_SYSTEM.InstallDate0, the device's own local time (every feature update resets it).
            LastActive = CH_ClientSummary.LastActiveTime (UTC), shown in the database server's time zone.
Tier:       default (the upgrade verdicts come from the Upgrade Experience Indicators class, on by default)
Notes:      Ported from layer8-reports' Windows releases (Nov 27, 2026), same logic. A device is On target,
            Behind, Newer, LTSC (never behind), Server (not counted) or No data. Why behind: the appraiser's
            verdict for the newest release it offers: Red = hardware stops it (codes matched by keyword:
            CpuFms and CpuCores are both the processor), Green = nothing in the way. Yellow and Orange aren't
            documented by Microsoft, so they show as "Check first".
*/
WITH
--#include ReleaseNames
,
--#include ModelNames
, Verdicts AS (
    -- Each device's verdict for the newest release it was checked against. The UNV key holds no verdict.
    SELECT uei.ResourceID,
           LTRIM(RTRIM(uei.UpgExU0)) AS Verdict,
           uei.Version0 AS CheckedCode,
           NULLIF(LTRIM(RTRIM(uei.Reason0)), N'') AS ReasonCodes,
           ROW_NUMBER() OVER (PARTITION BY uei.ResourceID ORDER BY RIGHT(uei.Version0, 4) DESC, uei.Version0 DESC) AS Newest
    FROM dbo.fn_rbac_GS_UPGRADE_EXPERIENCE_INDICATORS(@UserSIDs) AS uei
    WHERE uei.Version0 <> N'UNV' AND NULLIF(LTRIM(RTRIM(uei.UpgExU0)), N'') IS NOT NULL
),
Base AS (
    SELECT
        sys.ResourceID,
        sys.Name0 AS Device,
        ISNULL(mn.Manufacturer, N'Unknown') AS Manufacturer,
        ISNULL(mn.Model, N'Unknown') AS Model,
        ISNULL(mn.Family, N'Unknown') AS Family,
        ISNULL(mn.Generation, N'') AS Generation,
        os.Caption0 AS OSCaption,
        TRY_CAST(os.BuildNumber0 AS int) AS BuildNo,
        ISNULL(sys.OSBranch01, 0) AS Branch,
        os.InstallDate0 AS OnItSince,
        ch.LastActiveTime AS LastActiveUtc,
        v.Verdict,
        v.CheckedCode,
        v.ReasonCodes
    FROM dbo.fn_rbac_FullCollectionMembership(@UserSIDs) AS fcm
    INNER JOIN dbo.fn_rbac_R_System(@UserSIDs) AS sys
        ON sys.ResourceID = fcm.ResourceID
    LEFT JOIN ModelNames AS mn
        ON mn.ResourceID = sys.ResourceID
    LEFT JOIN dbo.fn_rbac_GS_OPERATING_SYSTEM(@UserSIDs) AS os
        ON os.ResourceID = sys.ResourceID
    LEFT JOIN dbo.fn_rbac_CH_ClientSummary(@UserSIDs) AS ch
        ON ch.ResourceID = sys.ResourceID
    LEFT JOIN Verdicts AS v
        ON v.ResourceID = sys.ResourceID AND v.Newest = 1
    WHERE fcm.CollectionID = @CollID
      AND sys.Client0 = 1
      AND ISNULL(sys.Obsolete0, 0) = 0
      AND ISNULL(sys.Decommissioned0, 0) = 0
),
Devices AS (
    SELECT
        b.ResourceID, b.Device, b.Manufacturer, b.Model, b.Family, b.Generation, b.OSCaption, b.BuildNo, b.Branch,
        b.OnItSince, b.LastActiveUtc, b.Verdict,
        CASE WHEN b.OSCaption LIKE N'%Server%' THEN 1 ELSE 0 END AS IsServer,
        COALESCE(
            n.Release,
            CASE WHEN b.OSCaption LIKE N'%Server%' THEN REPLACE(b.OSCaption, N'Microsoft ', N'') END,
            CASE WHEN b.BuildNo >= 22000 THEN N'Windows 11 (build ' WHEN b.BuildNo IS NOT NULL THEN N'Windows 10 (build ' END + CAST(b.BuildNo AS nvarchar(10)) + N')',
            N'Unknown') AS Release,
        -- The release Windows checked it against: "26H2" from the appraiser's key "GE26H2".
        CASE WHEN b.CheckedCode LIKE N'%[0-9][0-9]H[12]' THEN RIGHT(b.CheckedCode, 4) END AS CheckedVersion,
        -- The reason codes without the appraiser's trailing comma, and without "None".
        NULLIF(REPLACE(CASE WHEN b.ReasonCodes LIKE N'%,' THEN LEFT(b.ReasonCodes, LEN(b.ReasonCodes) - 1) ELSE b.ReasonCodes END, N'None', N''), N'') AS Reasons
    FROM Base AS b
    OUTER APPLY (SELECT TOP (1) rn.Release FROM ReleaseNames AS rn WHERE rn.Build = b.BuildNo
                 ORDER BY CASE WHEN rn.Branch = b.Branch THEN 0 ELSE 1 END, rn.Branch) AS n
),
Offered AS (
    -- The release Windows offers most of the collection's devices.
    SELECT TOP (1) d.CheckedVersion FROM Devices AS d
    WHERE d.CheckedVersion IS NOT NULL AND d.IsServer = 0
    GROUP BY d.CheckedVersion
    ORDER BY COUNT(*) DESC, d.CheckedVersion DESC
),
TargetBuild AS (
    -- The reader's target, else what Windows offers most of the devices, else the newest release in the collection.
    SELECT COALESCE(
        NULLIF(TRY_CAST(@TargetBuild AS int), 0),
        (SELECT MAX(rn.Build) FROM ReleaseNames AS rn INNER JOIN Offered AS o ON rn.Release = N'Windows 11 ' + o.CheckedVersion WHERE rn.Branch = 0),
        (SELECT MAX(d.BuildNo) FROM Devices AS d WHERE d.IsServer = 0 AND d.Branch <> 2)) AS Build
),
Classified AS (
    SELECT
        d.Device, d.Manufacturer, d.Model, d.Family, d.Generation, d.OSCaption, d.BuildNo, d.IsServer, d.OnItSince,
        d.LastActiveUtc, d.Verdict, d.Release, d.CheckedVersion, d.Reasons,
        t.Build AS TargetBuildNo,
        CASE
            WHEN d.IsServer = 1        THEN N'Server'
            WHEN d.Branch = 2          THEN N'LTSC'
            WHEN d.BuildNo IS NULL     THEN N'No data'
            WHEN d.BuildNo = t.Build   THEN N'On target'
            WHEN d.BuildNo > t.Build   THEN N'Newer'
            ELSE N'Behind'
        END AS Status
    FROM Devices AS d
    CROSS JOIN TargetBuild AS t
)
SELECT
    c.Device,
    c.Manufacturer,
    c.Family,
    c.Generation,
    c.Model,
    c.Release,
    c.BuildNo,
    c.Status,
    CASE WHEN c.Status = N'On target' THEN 1 ELSE 0 END AS IsOnTarget,
    CASE WHEN c.Status = N'Behind' THEN 1 ELSE 0 END AS IsBehind,
    CASE WHEN c.Status = N'Behind' AND c.Verdict = N'Red' THEN 1 ELSE 0 END AS IsBlocked,
    CASE WHEN c.IsServer = 0 AND c.OSCaption LIKE N'%Windows 10%' THEN 1 ELSE 0 END AS OnWindows10,
    c.OnItSince,
    DATEADD(MINUTE, DATEDIFF(MINUTE, GETUTCDATE(), GETDATE()), c.LastActiveUtc) AS LastActive,
    CASE
        WHEN c.Status <> N'Behind'  THEN NULL
        WHEN c.Verdict IS NULL      THEN N'Not checked'
        WHEN c.Verdict = N'Green'   THEN N'Nothing in the way'
        WHEN c.Verdict = N'Red'     THEN N'Hardware: ' + ISNULL(STUFF(
              CASE WHEN c.Reasons LIKE N'%Cpu%' OR c.Reasons LIKE N'%Processor%'                     THEN N', Processor'            ELSE N'' END
            + CASE WHEN c.Reasons LIKE N'%Tpm%'                                                      THEN N', TPM'                  ELSE N'' END
            + CASE WHEN c.Reasons LIKE N'%Uefi%' OR c.Reasons LIKE N'%SecureBoot%'                   THEN N', UEFI and Secure Boot' ELSE N'' END
            + CASE WHEN c.Reasons LIKE N'%Memory%'                                                   THEN N', Memory'               ELSE N'' END
            + CASE WHEN c.Reasons LIKE N'%Storage%' OR c.Reasons LIKE N'%DriveSize%' OR c.Reasons LIKE N'%Disk%' THEN N', Disk space' ELSE N'' END,
            1, 2, N''), ISNULL(c.Reasons, N'not stated'))
        ELSE N'Check first (' + c.Verdict + N')'
    END AS WhyBehind,
    c.CheckedVersion,
    c.Reasons AS ReasonCodes,
    COALESCE((SELECT TOP (1) rn.Release FROM ReleaseNames AS rn WHERE rn.Build = c.TargetBuildNo ORDER BY rn.Branch),
             N'Windows (build ' + CAST(c.TargetBuildNo AS nvarchar(10)) + N')') AS TargetRelease,
    c.TargetBuildNo
FROM Classified AS c
ORDER BY c.Family, c.Generation, c.Device
