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
            documented by Microsoft, so they show as "Check first". UBR (patch level) = the last part of
            R_System.BuildExt (heartbeat discovery, e.g. 10.0.26200.7462); NULL when BuildExt is empty or its build
            differs from inventory's (right after a feature update). Heartbeat is weekly by default, so a device
            patched in the last few days can still show its old UBR.
Speed:      Built in steps with temp tables (scratch space in tempdb, gone when the report's connection closes;
            ConfigMgr's own reports do the same). The collection's valid clients first, then each ConfigMgr
            function read on its own for those devices only, and the last step joins the small temp tables and
            works out the target in the same pass as the rows (window functions). As one SELECT, SQL Server's older
            row estimates (compatibility level 110 or the legacy estimator, common on ConfigMgr databases) planned
            repeated scans of the inventory tables; at a 25,000-device site All Systems took about a minute
            (Dec 2026). Same rows and values as before.
*/
SET NOCOUNT ON;
DROP TABLE IF EXISTS #Members, #Models, #OS, #Health, #Verdicts;

-- 1. The collection's valid clients. Step 2 reads ConfigMgr only for these.
SELECT sys.ResourceID, sys.Name0 AS Device, ISNULL(sys.OSBranch01, 0) AS Branch, sys.BuildExt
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

-- 2. One temp table per source, for the members only. All rows a member has, as the joins below expect.
WITH
--#include ModelNames
SELECT mn.ResourceID, mn.Manufacturer, mn.Model, mn.Family, mn.Generation
INTO #Models
FROM ModelNames AS mn
WHERE mn.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Models ON #Models (ResourceID);

SELECT x.ResourceID, x.Caption0, x.BuildNumber0, x.InstallDate0
INTO #OS
FROM dbo.fn_rbac_GS_OPERATING_SYSTEM(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_OS ON #OS (ResourceID);

SELECT x.ResourceID, x.LastActiveTime
INTO #Health
FROM dbo.fn_rbac_CH_ClientSummary(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Health ON #Health (ResourceID);

-- Each member's appraiser keys. Filtered in step 3: filtering here made SQL Server's older estimates pick a slow plan.
SELECT x.ResourceID, x.Version0, x.UpgExU0, x.Reason0
INTO #Verdicts
FROM dbo.fn_rbac_GS_UPGRADE_EXPERIENCE_INDICATORS(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Verdicts ON #Verdicts (ResourceID);

-- 3. The report's rows, from the temp tables only.
WITH
--#include ReleaseNames
, Base AS (
    SELECT
        m.ResourceID,
        m.Device,
        ISNULL(mn.Manufacturer, N'Unknown') AS Manufacturer,
        ISNULL(mn.Model, N'Unknown') AS Model,
        ISNULL(mn.Family, N'Unknown') AS Family,
        ISNULL(mn.Generation, N'') AS Generation,
        os.Caption0 AS OSCaption,
        TRY_CAST(os.BuildNumber0 AS int) AS BuildNo,
        m.Branch,
        m.BuildExt,
        os.InstallDate0 AS OnItSince,
        ch.LastActiveTime AS LastActiveUtc,
        v.Verdict,
        v.CheckedCode,
        v.ReasonCodes
    FROM #Members AS m
    LEFT JOIN #Models AS mn
        ON mn.ResourceID = m.ResourceID
    LEFT JOIN #OS AS os
        ON os.ResourceID = m.ResourceID
    LEFT JOIN #Health AS ch
        ON ch.ResourceID = m.ResourceID
    OUTER APPLY (
        -- The device's verdict for the newest release it was checked against. The UNV key holds no verdict.
        SELECT TOP (1)
               LTRIM(RTRIM(uei.UpgExU0)) AS Verdict,
               uei.Version0 AS CheckedCode,
               NULLIF(LTRIM(RTRIM(uei.Reason0)), N'') AS ReasonCodes
        FROM #Verdicts AS uei
        WHERE uei.ResourceID = m.ResourceID
          AND uei.Version0 <> N'UNV' AND NULLIF(LTRIM(RTRIM(uei.UpgExU0)), N'') IS NOT NULL
        ORDER BY RIGHT(uei.Version0, 4) DESC, uei.Version0 DESC
    ) AS v
),
Devices AS (
    SELECT
        b.ResourceID, b.Device, b.Manufacturer, b.Model, b.Family, b.Generation, b.OSCaption, b.BuildNo, b.Branch,
        b.OnItSince, b.LastActiveUtc, b.Verdict,
        -- The patch level (UBR) from the heartbeat's full build, e.g. 10.0.26200.7462. Only when its build matches
        -- inventory's: right after a feature update the two can disagree for a while.
        CASE WHEN TRY_CAST(PARSENAME(b.BuildExt, 2) AS int) = b.BuildNo THEN TRY_CAST(PARSENAME(b.BuildExt, 1) AS int) END AS UBR,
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
Counted AS (
    -- How many of the collection's devices Windows checked against each release, and the newest build in the
    -- collection, worked out alongside the rows.
    SELECT d.ResourceID, d.Device, d.Manufacturer, d.Model, d.Family, d.Generation, d.OSCaption, d.BuildNo, d.UBR, d.Branch,
        d.OnItSince, d.LastActiveUtc, d.Verdict, d.IsServer, d.Release, d.CheckedVersion, d.Reasons,
        CASE WHEN d.CheckedVersion IS NOT NULL AND d.IsServer = 0 THEN 1 ELSE 0 END AS Offerable,
        COUNT(*) OVER (PARTITION BY d.CheckedVersion, CASE WHEN d.CheckedVersion IS NOT NULL AND d.IsServer = 0 THEN 1 ELSE 0 END) AS OfferCount,
        MAX(CASE WHEN d.IsServer = 0 AND d.Branch <> 2 THEN d.BuildNo END) OVER () AS NewestBuild
    FROM Devices AS d
),
Offered AS (
    -- The release Windows offers most of the collection's devices (ties: the newer release).
    SELECT ct.ResourceID, ct.Device, ct.Manufacturer, ct.Model, ct.Family, ct.Generation, ct.OSCaption, ct.BuildNo, ct.UBR, ct.Branch,
        ct.OnItSince, ct.LastActiveUtc, ct.Verdict, ct.IsServer, ct.Release, ct.CheckedVersion, ct.Reasons, ct.NewestBuild,
        FIRST_VALUE(CASE WHEN ct.Offerable = 1 THEN ct.CheckedVersion END)
            OVER (ORDER BY ct.Offerable DESC, ct.OfferCount DESC, ct.CheckedVersion DESC ROWS UNBOUNDED PRECEDING) AS OfferedVersion
    FROM Counted AS ct
),
Targeted AS (
    -- The reader's target, else what Windows offers most of the devices, else the newest release in the collection.
    SELECT o.ResourceID, o.Device, o.Manufacturer, o.Model, o.Family, o.Generation, o.OSCaption, o.BuildNo, o.UBR, o.Branch,
        o.OnItSince, o.LastActiveUtc, o.Verdict, o.IsServer, o.Release, o.CheckedVersion, o.Reasons,
        COALESCE(
            NULLIF(TRY_CAST(@TargetBuild AS int), 0),
            (SELECT MAX(rn.Build) FROM ReleaseNames AS rn WHERE rn.Release = N'Windows 11 ' + o.OfferedVersion AND rn.Branch = 0),
            o.NewestBuild) AS TargetBuildNo
    FROM Offered AS o
),
Classified AS (
    SELECT
        d.Device, d.Manufacturer, d.Model, d.Family, d.Generation, d.OSCaption, d.BuildNo, d.UBR, d.IsServer, d.OnItSince,
        d.LastActiveUtc, d.Verdict, d.Release, d.CheckedVersion, d.Reasons,
        d.TargetBuildNo,
        CASE
            WHEN d.IsServer = 1                THEN N'Server'
            WHEN d.Branch = 2                  THEN N'LTSC'
            WHEN d.BuildNo IS NULL             THEN N'No data'
            WHEN d.BuildNo = d.TargetBuildNo   THEN N'On target'
            WHEN d.BuildNo > d.TargetBuildNo   THEN N'Newer'
            ELSE N'Behind'
        END AS Status
    FROM Targeted AS d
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
    c.TargetBuildNo,
    c.UBR,
    ISNULL(CAST(c.BuildNo AS nvarchar(10)) + N'.' + CAST(c.UBR AS nvarchar(10)), N'Not reported yet') AS FullBuild
FROM Classified AS c
ORDER BY c.Family, c.Generation, c.Device;

DROP TABLE IF EXISTS #Members, #Models, #OS, #Health, #Verdicts;
