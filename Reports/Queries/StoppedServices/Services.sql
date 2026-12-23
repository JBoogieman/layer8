/*
Purpose:    Services set to start with Windows (Automatic) that weren't running at the last hardware inventory, one
            row per service: on how many devices it was stopped, and on what share of devices it runs.
Parameters: @UserSIDs, @CollID, @Service (part of a service name, may be blank), @Show (Unusual or All)
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001', @Service nvarchar(200) = N'', @Show nvarchar(10) = N'Unusual';
Times:      none
Tier:       extra (the Services class is on by default but its State property isn't: tick State under Services in
            Default Client Settings > Hardware Inventory > Set Classes. No collector)
Notes:      Usual or not is worked out from the collection itself, so there's no list to keep up: some automatic services
            stop by themselves when they have nothing to do (Edge's updater, Downloaded Maps Manager) and are stopped
            almost everywhere. One is unusual when the same service runs on at least 80% of the devices that have
            it. Under 5 devices there's nothing to compare with, so every stopped one counts.
            It's the state at the last hardware inventory, not now.
Speed:      Members first, then only the automatic services' rows for those members into a temp table.
*/
SET NOCOUNT ON;
DROP TABLE IF EXISTS #Members, #Services;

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

SELECT x.ResourceID, x.Name0 AS Name, ISNULL(NULLIF(x.DisplayName0, N''), x.Name0) AS Service, x.State0 AS State,
       ISNULL(x.StartName0, N'') AS RunsAs, x.TimeStamp
INTO #Services
FROM dbo.fn_rbac_GS_SERVICE(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
  AND x.StartMode0 = N'Auto'
  AND x.State0 IS NOT NULL
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Services ON #Services (Name, ResourceID);

WITH pat AS (
    SELECT LTRIM(RTRIM(ISNULL(@Service, N''))) AS Typed,
           -- A name in double quotes, as a click fills it in, means exactly that name; anything else, any part of it.
           CASE WHEN LTRIM(RTRIM(ISNULL(@Service, N''))) LIKE N'"_%"' THEN REPLACE(REPLACE(REPLACE(REPLACE(SUBSTRING(LTRIM(RTRIM(ISNULL(@Service, N''))), 2, LEN(LTRIM(RTRIM(ISNULL(@Service, N'')))) - 2), N'!', N'!!'), N'%', N'!%'), N'_', N'!_'), N'[', N'![')
                ELSE N'%' + REPLACE(REPLACE(REPLACE(REPLACE(LTRIM(RTRIM(ISNULL(@Service, N''))), N'!', N'!!'), N'%', N'!%'), N'_', N'!_'), N'[', N'![') + N'%' END AS Pattern
),
Stats AS (
    SELECT s.Name, MAX(s.Service) AS Service, COUNT(*) AS Devices,
           SUM(CASE WHEN s.State = N'Running' THEN 0 ELSE 1 END) AS Stopped
    FROM #Services AS s
    GROUP BY s.Name
),
Totals AS (
    SELECT (SELECT COUNT(*) FROM #Members) AS Devices,
           (SELECT COUNT(DISTINCT s.ResourceID) FROM #Services AS s) AS WithData
),
Listed AS (
    SELECT st.Name, st.Service, st.Devices, st.Stopped
    FROM Stats AS st
    CROSS JOIN pat
    WHERE st.Stopped > 0
      AND (ISNULL(@Show, N'Unusual') = N'All' OR st.Devices < 5 OR (st.Devices - st.Stopped) * 1.0 / st.Devices >= 0.8)
      AND (pat.Typed = N'' OR st.Service LIKE pat.Pattern ESCAPE N'!' OR st.Name LIKE pat.Pattern ESCAPE N'!')
)
SELECT
    l.Service, l.Name, l.Stopped, l.Devices,
    CAST((l.Devices - l.Stopped) * 1.0 / l.Devices AS decimal(5, 3)) AS RunningShare,
    t.Devices AS AllDevices, t.WithData AS DevicesWithData, l.Name AS HasRow
FROM Totals AS t
LEFT JOIN Listed AS l ON 1 = 1
ORDER BY l.Stopped DESC, l.Service;

DROP TABLE IF EXISTS #Members, #Services;
