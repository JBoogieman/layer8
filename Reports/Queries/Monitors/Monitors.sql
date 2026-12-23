/*
Purpose:    One row per screen on the valid client devices in the collection: its device, maker, model, serial number
            and the year it was made. Devices that report no screen get one row with no screen.
Parameters: @UserSIDs, @CollID
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001';
Times:      Inventoried = the class's TimeStamp, the site server's local time, shown as is.
Tier:       extra (the class in Reports\Inventory\Monitors.mof, imported once in Client Settings; nothing runs on
            devices). Without it every device shows as having no data.
Notes:      From WmiMonitorID (root\wmi), what each screen says about itself (EDID). Windows
            keeps names, makers and serials as lists of character codes; inventory stores them as text (lab, Dec 23, 2026:
            "AUS", "VG245"). A value that is still a list ("68, 69, 76, 0") is turned into text here. A maker is a three
            letter code; the common ones are spelled out. Built in: a laptop panel maker's code, or no model name
            (panels rarely have one). A device lists only the screens connected when inventory ran, so a laptop on the
            road shows its own screen alone. Virtual machines have none.
Speed:      Members first, then the class's rows for those members into a temp table; each different value is read once.
            No STRING_SPLIT: it needs compatibility level 130, and some sites run lower.
*/
SET NOCOUNT ON;
DROP TABLE IF EXISTS #Members, #Models, #Raw, #Codes, #Numbers, #Texts;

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

IF OBJECT_ID(N'dbo.fn_rbac_GS_CUSTOM_MONITOR_DETAILS0') IS NOT NULL
BEGIN
    SELECT x.ResourceID, x.InstanceName0 AS InstanceName, x.TimeStamp, x.YearOfManufacture0 AS MadeIn,
        LTRIM(RTRIM(ISNULL(x.ManufacturerName0, N''))) AS MakerCodes,
        LTRIM(RTRIM(ISNULL(x.UserFriendlyName0, N''))) AS NameCodes,
        LTRIM(RTRIM(ISNULL(x.SerialNumberID0, N''))) AS SerialCodes
    INTO #Raw
    FROM dbo.fn_rbac_GS_CUSTOM_MONITOR_DETAILS0(@UserSIDs) AS x
    WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
    OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));

    -- List: the value with its spaces and braces out when it is a list of codes (only digits and commas, at least one
    -- comma), else NULL and the value is already the text.
    SELECT c.Codes, CASE WHEN l.Bare LIKE N'%,%' AND l.Bare NOT LIKE N'%[^0-9,]%' THEN CAST(l.Bare AS nvarchar(300)) END AS List
    INTO #Codes
    FROM (SELECT r.MakerCodes AS Codes FROM #Raw AS r UNION SELECT r.NameCodes FROM #Raw AS r UNION SELECT r.SerialCodes FROM #Raw AS r) AS c
    CROSS APPLY (SELECT REPLACE(REPLACE(REPLACE(c.Codes, N' ', N''), N'{', N''), N'}', N'') AS Bare) AS l
    WHERE c.Codes <> N'';

    SELECT ones.n + 10 * tens.n + 100 * hundreds.n + 1 AS Pos
    INTO #Numbers
    FROM (VALUES (0), (1), (2), (3), (4), (5), (6), (7), (8), (9)) AS ones (n)
    CROSS JOIN (VALUES (0), (1), (2), (3), (4), (5), (6), (7), (8), (9)) AS tens (n)
    CROSS JOIN (VALUES (0), (1), (2)) AS hundreds (n);

    -- Each code starts where a comma (or the start) is; codes under 32 are padding. SQL Server may work out the length
    -- before it drops the positions past the end, so a missing next comma gives length 0, never a negative one.
    SELECT c.Codes,
        CAST(LTRIM(RTRIM(STRING_AGG(NCHAR(t.Code), N'') WITHIN GROUP (ORDER BY n.Pos))) AS nvarchar(255)) AS Txt
    INTO #Texts
    FROM #Codes AS c
    INNER JOIN #Numbers AS n ON n.Pos <= LEN(c.List) AND SUBSTRING(N',' + c.List, n.Pos, 1) = N','
    CROSS APPLY (SELECT TRY_CAST(SUBSTRING(c.List, n.Pos, ISNULL(NULLIF(CHARINDEX(N',', c.List + N',', n.Pos), 0), n.Pos) - n.Pos) AS int) AS Code) AS t
    WHERE t.Code BETWEEN 32 AND 65535
    GROUP BY c.Codes
    UNION ALL
    SELECT c.Codes, CAST(c.Codes AS nvarchar(255))
    FROM #Codes AS c
    WHERE c.List IS NULL;

    WITH Screens AS (
        SELECT r.ResourceID, r.TimeStamp, NULLIF(r.MadeIn, 0) AS MadeIn,
            ISNULL(mk.Txt, N'') AS MakerCode, ISNULL(nm.Txt, N'') AS ModelName, sn.Txt AS Serial,
            CASE WHEN mk.Txt IN (N'AUO', N'BOE', N'CMN', N'CSO', N'IVO', N'LGD', N'SDC', N'SHP') OR ISNULL(nm.Txt, N'') = N'' THEN 1 ELSE 0 END AS IsBuiltIn
        FROM #Raw AS r
        LEFT JOIN #Texts AS mk ON mk.Codes = r.MakerCodes
        LEFT JOIN #Texts AS nm ON nm.Codes = r.NameCodes
        LEFT JOIN #Texts AS sn ON sn.Codes = r.SerialCodes
    ),
    Screen_rows AS (
        SELECT m.ResourceID, m.Device, ISNULL(mn.Model, N'Unknown') AS DeviceModel, ISNULL(mn.IsVirtual, 0) AS IsVirtual,
            CASE WHEN s.ResourceID IS NULL THEN 0 ELSE 1 END AS HasScreen, ISNULL(s.IsBuiltIn, 0) AS IsBuiltIn,
            CASE s.MakerCode
            WHEN N'ACI' THEN N'ASUS' WHEN N'ACR' THEN N'Acer' WHEN N'AOC' THEN N'AOC' WHEN N'APP' THEN N'Apple' WHEN N'AUS' THEN N'ASUS'
            WHEN N'BNQ' THEN N'BenQ' WHEN N'DEL' THEN N'Dell' WHEN N'EIZ' THEN N'EIZO' WHEN N'ENC' THEN N'EIZO' WHEN N'FUS' THEN N'Fujitsu'
            WHEN N'GSM' THEN N'LG' WHEN N'HPN' THEN N'HP' WHEN N'HWP' THEN N'HP' WHEN N'IVM' THEN N'iiyama' WHEN N'LEN' THEN N'Lenovo'
            WHEN N'MSI' THEN N'MSI' WHEN N'NEC' THEN N'NEC' WHEN N'PHL' THEN N'Philips' WHEN N'SAM' THEN N'Samsung' WHEN N'SNY' THEN N'Sony'
            WHEN N'VSC' THEN N'ViewSonic' WHEN N'AUO' THEN N'AU Optronics' WHEN N'BOE' THEN N'BOE' WHEN N'CMN' THEN N'Innolux' WHEN N'CSO' THEN N'CSOT'
            WHEN N'IVO' THEN N'InfoVision' WHEN N'LGD' THEN N'LG Display' WHEN N'SDC' THEN N'Samsung Display' WHEN N'SHP' THEN N'Sharp'
            ELSE s.MakerCode END AS Maker,
            CASE WHEN s.ModelName = N'' THEN N'(no name)' ELSE s.ModelName END AS Monitor,
            NULLIF(NULLIF(s.Serial, N''), N'0') AS Serial, s.MadeIn, s.TimeStamp
        FROM #Members AS m
        LEFT JOIN #Models AS mn ON mn.ResourceID = m.ResourceID
        LEFT JOIN Screens AS s ON s.ResourceID = m.ResourceID
    ),
    -- rn = 1 marks one row per device, so the report can count devices; Externals = the device's monitors.
    Counted AS (
        SELECT r.ResourceID, r.Device, r.DeviceModel, r.HasScreen, r.IsBuiltIn, r.Maker, r.Monitor, r.Serial, r.MadeIn, r.TimeStamp, e.IsExternal,
            ROW_NUMBER() OVER (PARTITION BY r.ResourceID ORDER BY r.HasScreen DESC, r.IsBuiltIn, r.Monitor, r.Serial) AS rn,
            SUM(e.IsExternal) OVER (PARTITION BY r.ResourceID) AS Externals
        FROM Screen_rows AS r
        CROSS APPLY (SELECT CASE WHEN r.HasScreen = 1 AND r.IsBuiltIn = 0 THEN 1 ELSE 0 END AS IsExternal) AS e
    )
    SELECT x.Device, x.DeviceModel, x.HasScreen, x.IsBuiltIn, x.Maker, x.Monitor, x.Serial, x.MadeIn,
        CASE WHEN x.MadeIn BETWEEN 1990 AND YEAR(GETDATE()) THEN YEAR(GETDATE()) - x.MadeIn END AS Age,
        x.TimeStamp AS Inventoried,
        x.IsExternal,
        CASE WHEN x.rn = 1 THEN 1 ELSE 0 END AS IsFirst,
        CASE WHEN x.rn = 1 THEN x.HasScreen ELSE 0 END AS IsReporting,
        CASE WHEN x.rn = 1 AND x.Externals >= 2 THEN 1 ELSE 0 END AS HasTwo,
        CASE WHEN x.IsExternal = 1 AND x.Externals >= 2 THEN 1 ELSE 0 END AS IsOneOfTwo,
        CASE WHEN x.IsExternal = 1 AND x.MadeIn BETWEEN 1990 AND YEAR(GETDATE()) THEN YEAR(GETDATE()) - x.MadeIn END AS ExternalAge
    FROM Counted AS x
    ORDER BY x.Maker, x.Monitor, x.Device;
END
ELSE
BEGIN
    SELECT m.Device, ISNULL(mn.Model, N'Unknown') AS DeviceModel, 0 AS HasScreen, 0 AS IsBuiltIn, CAST(NULL AS nvarchar(100)) AS Maker,
        CAST(NULL AS nvarchar(100)) AS Monitor, CAST(NULL AS nvarchar(100)) AS Serial, CAST(NULL AS int) AS MadeIn, CAST(NULL AS int) AS Age,
        CAST(NULL AS datetime) AS Inventoried, 0 AS IsExternal, 1 AS IsFirst, 0 AS IsReporting, 0 AS HasTwo, 0 AS IsOneOfTwo,
        CAST(NULL AS int) AS ExternalAge
    FROM #Members AS m
    LEFT JOIN #Models AS mn ON mn.ResourceID = m.ResourceID
    ORDER BY m.Device;
END;

DROP TABLE IF EXISTS #Members, #Models, #Raw, #Codes, #Numbers, #Texts;
