/*
Purpose:    Who used ConfigMgr remote control in the last @Days days: each session with who, from which computer, to which
            device, start, end and length, and each attempt that failed. Plus one row per day (per week over 30 days)
            for the chart.
Parameters: @UserSIDs, @Days (text; days back, 30 if blank), @Who (text; part of a user name, blank for everyone),
            @Device (text; part of a device name, blank for all)
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @Days nvarchar(5) = N'30', @Who nvarchar(200) = N'', @Device nvarchar(200) = N'';
Times:      StartedAt, EndedAt and EventAt = the status messages' times (UTC), shown in the database server's time zone.
Tier:       default
Notes:      Whole site, no collection picker. ConfigMgr's remote control viewer writes an audit message when a session
            starts (30076, or 30069), ends (30077, or 30070) and fails to start (30085; 30086 = not allowed). The texts
            come from ConfigMgr's own message file. Not the whole range 30069 to 30087: 30080 is about the content library.
            Strings 0, 1 and 2 = the person, the computer they sat at, the device. A session = a start and the next
            message from the same person, computer, device and viewer window (process), if that is an end. A viewer that
            is closed hard may never write its end, so a start without one is only ever "may still be connected" (under
            12 hours old and nothing newer from that person and computer to that device) or "no end recorded", with no length.
            Lab, Dec 31, 2026: the start is written before the person at the device is asked. A refusal leaves the same
            start and end as a real session, 7 seconds apart, and no failure; so do unattended connections. That's why a
            session under 30 seconds says "maybe refused". A normal end is written up to 3 seconds after the connection closes.
            ConfigMgr shows status messages to anyone whose role can read them, not by collection; the device's last user,
            model and online state stay blank when the role can't see that device. The site deletes audit messages after
            180 days by default. Newest 50,000 rows.
Speed:      The six message IDs and the days first, then only their texts, then only the devices they name.
*/
SET NOCOUNT ON;
DROP TABLE IF EXISTS #Messages, #Texts, #Events, #Rows, #Found, #Devices, #Models, #Online, #Numbers;

-- A week more than asked, so a session that ends inside the days isn't taken for one without a start.
SELECT m.RecordID, m.MessageID, m.Time, m.ProcessID,
       CASE WHEN m.MessageID IN (30069, 30076) THEN 'S' WHEN m.MessageID IN (30070, 30077) THEN 'E' ELSE 'F' END AS Kind
INTO #Messages
FROM dbo.fn_rbac_StatusMessage(@UserSIDs) AS m
WHERE m.MessageID IN (30069, 30070, 30076, 30077, 30085, 30086)
  AND m.Time >= DATEADD(DAY, -ISNULL(NULLIF(TRY_CAST(@Days AS int), 0), 30) - 7, GETUTCDATE());
CREATE CLUSTERED INDEX IX_Messages ON #Messages (RecordID);

SELECT
    s.RecordID,
    MAX(CASE WHEN s.InsStrIndex = 0 THEN LTRIM(RTRIM(s.InsStrValue)) END) AS Who,
    MAX(CASE WHEN s.InsStrIndex = 1 THEN LTRIM(RTRIM(s.InsStrValue)) END) AS FromComputer,
    MAX(CASE WHEN s.InsStrIndex = 2 THEN LTRIM(RTRIM(s.InsStrValue)) END) AS Device
INTO #Texts
FROM dbo.fn_rbac_StatMsgInsStrings(@UserSIDs) AS s
WHERE s.RecordID IN (SELECT m.RecordID FROM #Messages AS m)
GROUP BY s.RecordID;
CREATE CLUSTERED INDEX IX_Texts ON #Texts (RecordID);

SELECT m.RecordID, m.MessageID, m.Time, m.Kind, ISNULL(m.ProcessID, 0) AS ProcessID,
       CAST(ISNULL(NULLIF(t.Who, N''), N'(unknown)') AS nvarchar(255)) AS Who,
       CAST(ISNULL(t.FromComputer, N'') AS nvarchar(255)) AS FromComputer,
       CAST(ISNULL(NULLIF(t.Device, N''), N'(unknown)') AS nvarchar(255)) AS Device
INTO #Events
FROM #Messages AS m
LEFT JOIN #Texts AS t ON t.RecordID = m.RecordID;
CREATE CLUSTERED INDEX IX_Events ON #Events (Who, Device, FromComputer, ProcessID, Time);

WITH Once AS (
    -- One session can write both kinds of start or end; within a minute that's one event, not two.
    SELECT e.RecordID, e.MessageID, e.Time, e.Kind, e.ProcessID, e.Who, e.FromComputer, e.Device
    FROM #Events AS e
    WHERE e.MessageID NOT IN (30069, 30070)
       OR NOT EXISTS (SELECT 1 FROM #Events AS o
                      WHERE o.Who = e.Who AND o.Device = e.Device AND o.FromComputer = e.FromComputer AND o.ProcessID = e.ProcessID
                        AND o.MessageID = e.MessageID + 7
                        AND ABS(DATEDIFF(SECOND, o.Time, e.Time)) <= 60)
),
InOrder AS (
    SELECT o.RecordID, o.MessageID, o.Time, o.Kind, o.Who, o.FromComputer, o.Device,
           LAG(o.Kind)  OVER (PARTITION BY o.Who, o.Device, o.FromComputer, o.ProcessID ORDER BY o.Time, o.RecordID) AS PrevKind,
           LEAD(o.Kind) OVER (PARTITION BY o.Who, o.Device, o.FromComputer, o.ProcessID ORDER BY o.Time, o.RecordID) AS NextKind,
           LEAD(o.Time) OVER (PARTITION BY o.Who, o.Device, o.FromComputer, o.ProcessID ORDER BY o.Time, o.RecordID) AS NextTime,
           -- Any newer sign of that person and computer on that device, from any viewer window.
           LEAD(o.Time) OVER (PARTITION BY o.Who, o.Device, o.FromComputer ORDER BY o.Time, o.RecordID) AS NewerTime
    FROM Once AS o
)
SELECT i.RecordID, i.Time AS EventTime, i.Who, i.FromComputer, i.Device,
       CASE WHEN i.Kind = 'S' THEN i.Time END AS StartTime,
       CASE WHEN i.Kind = 'S' AND i.NextKind = 'E' THEN i.NextTime WHEN i.Kind = 'E' THEN i.Time END AS EndTime,
       CASE WHEN i.Kind = 'F' THEN CASE WHEN i.MessageID = 30086 THEN N'Failed: not allowed' ELSE N'Failed to connect' END
            WHEN i.Kind = 'E' THEN N'Ended, start not recorded'
            WHEN i.NextKind = 'E' THEN CASE WHEN DATEDIFF_BIG(MILLISECOND, i.Time, i.NextTime) < 30000 THEN N'Under 30 s, maybe refused' ELSE N'Ended' END
            WHEN i.NewerTime IS NULL AND i.Time >= DATEADD(HOUR, -12, GETUTCDATE()) THEN N'May still be connected'
            ELSE N'No end recorded' END AS Result
INTO #Rows
FROM InOrder AS i
WHERE i.Time >= DATEADD(DAY, -ISNULL(NULLIF(TRY_CAST(@Days AS int), 0), 30), GETUTCDATE())
  AND (i.Kind IN ('S', 'F') OR ISNULL(i.PrevKind, '') <> 'S')
  -- A start that turns into a failure within two minutes is that failure, not a session.
  AND NOT (i.Kind = 'S' AND ISNULL(i.NextKind, '') = 'F' AND i.NextTime <= DATEADD(MINUTE, 2, i.Time));

WITH pat AS (
    -- A name in double quotes, as a click fills it in, means exactly that name; anything else, any part of it.
    SELECT p.WhoTyped, p.DeviceTyped,
           CASE WHEN p.WhoTyped LIKE N'"_%"' THEN SUBSTRING(p.WhoTyped, 2, LEN(p.WhoTyped) - 2) END AS WhoExact,
           CASE WHEN p.DeviceTyped LIKE N'"_%"' THEN SUBSTRING(p.DeviceTyped, 2, LEN(p.DeviceTyped) - 2) END AS DeviceExact
    FROM (SELECT LTRIM(RTRIM(ISNULL(@Who, N''))) AS WhoTyped, LTRIM(RTRIM(ISNULL(@Device, N''))) AS DeviceTyped) AS p
)
SELECT TOP (50000) r.RecordID, r.EventTime, r.Who, r.FromComputer, r.Device, r.StartTime, r.EndTime, r.Result,
       -- A full DNS name finds the device by its first part; an IP address stays whole and finds none.
       CAST(CASE WHEN r.Device LIKE N'%.%' AND r.Device LIKE N'%[a-z]%' THEN LEFT(r.Device, CHARINDEX(N'.', r.Device) - 1) ELSE r.Device END AS nvarchar(255)) AS ShortName
INTO #Found
FROM #Rows AS r
CROSS JOIN pat AS p
WHERE (p.WhoTyped = N'' OR r.Who = p.WhoExact OR (p.WhoExact IS NULL AND CHARINDEX(p.WhoTyped, r.Who) > 0))
  AND (p.DeviceTyped = N'' OR r.Device = p.DeviceExact OR (p.DeviceExact IS NULL AND CHARINDEX(p.DeviceTyped, r.Device) > 0))
ORDER BY r.EventTime DESC, r.RecordID DESC;

-- The record a name belongs to: a client first, then the newest.
SELECT d.ResourceID, d.Name, d.LastUser
INTO #Devices
FROM (
    SELECT sys.ResourceID, CAST(sys.Name0 AS nvarchar(255)) AS Name,
           CASE WHEN sys.User_Name0 IS NULL THEN NULL ELSE CONCAT(sys.User_Domain0 + N'\', sys.User_Name0) END AS LastUser,
           ROW_NUMBER() OVER (PARTITION BY sys.Name0 ORDER BY ISNULL(sys.Client0, 0) DESC, sys.ResourceID DESC) AS rn
    FROM dbo.fn_rbac_R_System(@UserSIDs) AS sys
    WHERE sys.Name0 IN (SELECT f.ShortName FROM #Found AS f)
      AND ISNULL(sys.Obsolete0, 0) = 0
      AND ISNULL(sys.Decommissioned0, 0) = 0
) AS d
WHERE d.rn = 1
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Devices ON #Devices (ResourceID);

WITH
--#include ModelNames
SELECT mn.ResourceID, mn.Model
INTO #Models
FROM ModelNames AS mn
WHERE mn.ResourceID IN (SELECT d.ResourceID FROM #Devices AS d)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Models ON #Models (ResourceID);

SELECT x.MachineID AS ResourceID, MAX(CAST(x.CNIsOnline AS int)) AS IsOnline
INTO #Online
FROM dbo.fn_rbac_CombinedDeviceResources(@UserSIDs) AS x
WHERE x.MachineID IN (SELECT d.ResourceID FROM #Devices AS d)
GROUP BY x.MachineID
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Online ON #Online (ResourceID);

-- The chart's days: single days up to 30 (and the part of a day before them), or weeks for a longer look back. 0 = the newest.
SELECT TOP (CASE WHEN ISNULL(NULLIF(TRY_CAST(@Days AS int), 0), 30) > 30 THEN (ISNULL(NULLIF(TRY_CAST(@Days AS int), 0), 30) + 6) / 7
                 ELSE ISNULL(NULLIF(TRY_CAST(@Days AS int), 0), 30) + 1 END)
       (a.n * 10 + b.n) AS n,
       CASE WHEN ISNULL(NULLIF(TRY_CAST(@Days AS int), 0), 30) > 30 THEN 7 ELSE 1 END AS Step
INTO #Numbers
FROM (VALUES (0), (1), (2), (3), (4), (5), (6), (7), (8), (9)) AS a (n)
CROSS JOIN (VALUES (0), (1), (2), (3), (4), (5), (6), (7), (8), (9)) AS b (n)
ORDER BY a.n * 10 + b.n;

SELECT u.Section, u.Day, u.DaySessions, u.EventAt, u.StartedAt, u.EndedAt, u.Minutes, u.Length, u.Who, u.FromComputer, u.Device, u.Result,
       u.SiteName, u.LastUser, u.Model, u.OnlineNow, u.IsSession, u.IsNow, u.IsNoEnd, u.IsFailed
FROM (
    SELECT N'Session' AS Section, CAST(NULL AS date) AS Day, CAST(NULL AS int) AS DaySessions,
           DATEADD(MINUTE, tz.Offset, f.EventTime) AS EventAt,
           DATEADD(MINUTE, tz.Offset, f.StartTime) AS StartedAt,
           DATEADD(MINUTE, tz.Offset, f.EndTime) AS EndedAt,
           l.Seconds / 60.0 AS Minutes,
           CASE WHEN l.Seconds IS NULL THEN NULL
                WHEN l.Seconds < 60 THEN CONCAT(l.Seconds, N' s')
                WHEN l.Seconds < 3600 THEN CONCAT(l.Seconds / 60, N' min ', l.Seconds % 60, N' s')
                ELSE CONCAT(l.Seconds / 3600, N' h ', l.Seconds % 3600 / 60, N' min') END AS Length,
           f.Who, f.FromComputer, f.Device, f.Result, d.Name AS SiteName, d.LastUser, mn.Model,
           CASE WHEN o.IsOnline = 1 THEN N'Online' WHEN o.IsOnline = 0 THEN N'Offline' END AS OnlineNow,
           CASE WHEN f.Result LIKE N'Failed%' THEN 0 ELSE 1 END AS IsSession,
           CASE WHEN f.Result = N'May still be connected' THEN 1 ELSE 0 END AS IsNow,
           CASE WHEN f.Result = N'No end recorded' THEN 1 ELSE 0 END AS IsNoEnd,
           CASE WHEN f.Result LIKE N'Failed%' THEN 1 ELSE 0 END AS IsFailed,
           -DATEDIFF_BIG(SECOND, '2000-01-01T00:00:00', f.EventTime) AS Place, f.RecordID
    FROM #Found AS f
    CROSS JOIN (SELECT DATEDIFF(MINUTE, GETUTCDATE(), GETDATE()) AS Offset) AS tz
    -- Whole seconds, rounded down from milliseconds: DATEDIFF in seconds counts clock ticks, up to one too many.
    CROSS APPLY (SELECT DATEDIFF_BIG(MILLISECOND, f.StartTime, f.EndTime) / 1000 AS Seconds) AS l
    LEFT JOIN #Devices AS d ON d.Name = f.ShortName
    LEFT JOIN #Models AS mn ON mn.ResourceID = d.ResourceID
    LEFT JOIN #Online AS o ON o.ResourceID = d.ResourceID
    UNION ALL
    SELECT N'Day', b.FirstDay,
           (SELECT COUNT(*) FROM #Found AS f
            WHERE f.Result NOT LIKE N'Failed%'
              AND CAST(DATEADD(MINUTE, DATEDIFF(MINUTE, GETUTCDATE(), GETDATE()), f.EventTime) AS date) BETWEEN b.FirstDay AND b.LastDay),
           NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 0, 0, 0, 0,
           DATEDIFF(DAY, '2000-01-01T00:00:00', b.FirstDay), 0
    FROM (SELECT DATEADD(DAY, -(n.n + 1) * n.Step + 1, CAST(GETDATE() AS date)) AS FirstDay,
                 DATEADD(DAY, -n.n * n.Step, CAST(GETDATE() AS date)) AS LastDay
          FROM #Numbers AS n) AS b
) AS u
ORDER BY u.Section, u.Place, u.RecordID DESC
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));

DROP TABLE IF EXISTS #Messages, #Texts, #Events, #Rows, #Found, #Devices, #Models, #Online, #Numbers;
