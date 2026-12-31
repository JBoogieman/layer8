/*
Purpose:    One row per valid client device in the collection: its BIOS version and release date, the newest seen
            on its exact model, and whether it's behind. The report groups the rows by model family and
            generation, and lists each model's versions.
Parameters: @UserSIDs, @CollID
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001';
Times:      BiosDate = PC_BIOS.ReleaseDate0, a date only. LastActive = CH_ClientSummary.LastActiveTime (UTC), shown
            in the database server's time zone.
Tier:       default
Notes:      Ported from layer8-reports' BIOS versions (Nov 2026), same logic. Newest means the newest seen in the
            site on that exact model, by release date: vendors' version strings don't compare, and no vendor
            catalog is used. The release date is the installed firmware's, so it moves with every BIOS update. A device on
            the newest one's version is on the newest, even where its firmware gives another date for it.
*/
WITH
--#include ModelNames
, Base AS (
    SELECT
        sys.ResourceID,
        sys.Name0 AS Device,
        ISNULL(mn.Manufacturer, N'Unknown') AS Manufacturer,
        ISNULL(mn.Model, N'Unknown') AS Model,
        ISNULL(mn.Family, N'Unknown') AS Family,
        ISNULL(mn.Generation, N'') AS Generation,
        NULLIF(LTRIM(RTRIM(bios.SMBIOSBIOSVersion0)), N'') AS BiosVersion,
        CAST(bios.ReleaseDate0 AS date) AS BiosDate,
        ch.LastActiveTime AS LastActiveUtc
    FROM dbo.fn_rbac_FullCollectionMembership(@UserSIDs) AS fcm
    INNER JOIN dbo.fn_rbac_R_System(@UserSIDs) AS sys
        ON sys.ResourceID = fcm.ResourceID
    LEFT JOIN ModelNames AS mn
        ON mn.ResourceID = sys.ResourceID
    LEFT JOIN dbo.fn_rbac_GS_PC_BIOS(@UserSIDs) AS bios
        ON bios.ResourceID = sys.ResourceID
    LEFT JOIN dbo.fn_rbac_CH_ClientSummary(@UserSIDs) AS ch
        ON ch.ResourceID = sys.ResourceID
    WHERE fcm.CollectionID = @CollID
      AND sys.Client0 = 1
      AND ISNULL(sys.Obsolete0, 0) = 0
      AND ISNULL(sys.Decommissioned0, 0) = 0
),
Devices AS (
    SELECT
        b.ResourceID, b.Device, b.Manufacturer, b.Model, b.Family, b.Generation, b.BiosVersion, b.BiosDate, b.LastActiveUtc,
        -- The newest BIOS seen on this exact model, and its version.
        MAX(b.BiosDate) OVER (PARTITION BY b.Model) AS NewestDate,
        FIRST_VALUE(b.BiosVersion) OVER (PARTITION BY b.Model ORDER BY CASE WHEN b.BiosDate IS NULL THEN 1 ELSE 0 END, b.BiosDate DESC, b.BiosVersion DESC
                                         ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING) AS NewestVersion,
        CAST(DATEDIFF(DAY, b.BiosDate, GETDATE()) / 365.25 AS decimal(4, 1)) AS AgeYears
    FROM Base AS b
)
SELECT
    d.Device,
    d.Manufacturer,
    d.Family,
    d.Generation,
    d.Model,
    ISNULL(d.BiosVersion, N'(none)') AS BiosVersion,
    d.BiosDate,
    d.AgeYears,
    d.NewestVersion,
    d.NewestDate,
    CASE WHEN d.BiosDate IS NULL THEN N'No data' WHEN d.BiosDate = d.NewestDate OR d.BiosVersion = d.NewestVersion THEN N'Newest' ELSE N'Behind' END AS Status,
    CASE WHEN d.BiosDate = d.NewestDate OR (d.BiosDate IS NOT NULL AND d.BiosVersion = d.NewestVersion) THEN 1 ELSE 0 END AS IsNewest,
    CASE WHEN d.BiosDate < d.NewestDate AND (d.BiosVersion IS NULL OR d.NewestVersion IS NULL OR d.BiosVersion <> d.NewestVersion) THEN 1 ELSE 0 END AS IsBehind,
    CASE WHEN d.BiosDate IS NULL THEN 1 ELSE 0 END AS IsNoData,
    -- A model's versions sort newest first: this counts the release date down.
    ISNULL(99999999 - CAST(CONVERT(char(8), d.BiosDate, 112) AS int), 99999999) AS VersionSort,
    DATEADD(MINUTE, DATEDIFF(MINUTE, GETUTCDATE(), GETDATE()), d.LastActiveUtc) AS LastActive,
    -- Medians, because the report server has none: for the generation and the whole collection.
    CAST(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY d.AgeYears) OVER (PARTITION BY d.Family, d.Generation) AS decimal(4, 1)) AS GenMedianAge,
    CAST(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY d.AgeYears) OVER () AS decimal(4, 1)) AS AllMedianAge
FROM Devices AS d
ORDER BY d.Family, d.Generation, d.Device
