/*
Purpose:    What people changed in the console (or through scripts and the admin service) in the last @Days days:
            who, when, what kind of thing, what they did, and to which item. Newest first.
Parameters: @UserSIDs, @Days (text; days back, 7 if blank), @Who (text; part of a user name, blank for everyone)
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @Days nvarchar(5) = N'7', @Who nvarchar(200) = N'';
Times:      ChangedAt = the status message's time (UTC), shown in the database server's time zone.
Tier:       default
Notes:      Whole site, no collection picker. Reads the site's audit status messages (MessageType 768). ConfigMgr
            shows status messages to anyone whose role can read them, not by collection, and deletes audit messages
            after 180 days by default. The message ID says what happened; Microsoft doesn't publish a full list, so
            an ID this query doesn't know is shown as "Message n" with the site's own words. The site also writes
            some for itself (NT AUTHORITY\SYSTEM). Newest 5,000 only. Item = the thing's name, or its ID
            when it has none or is gone.
Speed:      Messages first (audit type and days), then only their texts.
*/
SET NOCOUNT ON;
DROP TABLE IF EXISTS #Messages, #Texts, #CiNames;

SELECT TOP (5000) m.RecordID, m.MessageID, m.Time, m.Component, m.MachineName
INTO #Messages
FROM dbo.fn_rbac_StatusMessage(@UserSIDs) AS m
WHERE m.MessageType = 768
  AND m.Time >= DATEADD(DAY, -ISNULL(NULLIF(TRY_CAST(@Days AS int), 0), 7), GETUTCDATE())
  -- A console or its extensions reading and downloading an extension, not a change someone made.
  AND m.MessageID NOT BETWEEN 53700 AND 53799
  AND m.MessageID NOT BETWEEN 54200 AND 54299
  AND (ISNULL(@Who, N'') = N'' OR m.RecordID IN (
        SELECT s.RecordID
        FROM dbo.fn_rbac_StatMsgInsStrings(@UserSIDs) AS s
        WHERE s.InsStrIndex = 0
          AND CHARINDEX(LTRIM(RTRIM(@Who)), s.InsStrValue) > 0))
ORDER BY m.Time DESC, m.RecordID DESC;
CREATE CLUSTERED INDEX IX_Messages ON #Messages (RecordID);

SELECT
    s.RecordID,
    MAX(CASE WHEN s.InsStrIndex = 0 THEN s.InsStrValue END) AS Who,
    MAX(CASE WHEN s.InsStrIndex = 1 THEN s.InsStrValue END) AS S1,
    MAX(CASE WHEN s.InsStrIndex = 2 THEN s.InsStrValue END) AS S2,
    MAX(CASE WHEN s.InsStrIndex = 3 THEN s.InsStrValue END) AS S3,
    MAX(CASE WHEN s.InsStrIndex = 4 THEN s.InsStrValue END) AS S4,
    MAX(CASE WHEN s.InsStrIndex = 5 THEN s.InsStrValue END) AS S5,
    MAX(CASE WHEN s.InsStrIndex = 6 THEN s.InsStrValue END) AS S6,
    STRING_AGG(CASE WHEN s.InsStrIndex > 0 AND s.InsStrValue NOT IN (N'', N'.') THEN CAST(s.InsStrValue AS nvarchar(max)) END, N'; ')
        WITHIN GROUP (ORDER BY s.InsStrIndex) AS AllText
INTO #Texts
FROM dbo.fn_rbac_StatMsgInsStrings(@UserSIDs) AS s
WHERE s.RecordID IN (SELECT m.RecordID FROM #Messages AS m)
GROUP BY s.RecordID;
CREATE CLUSTERED INDEX IX_Texts ON #Texts (RecordID);

-- Applications, drivers and the like are named only by an ID; this is their name, while they still exist.
SELECT x.CI_ID, MAX(x.DisplayName) AS DisplayName
INTO #CiNames
FROM dbo.fn_rbac_LocalizedCIProperties_SiteLoc(@UserSIDs) AS x
WHERE x.CI_ID IN (SELECT TRY_CAST(t.S1 AS int)
                  FROM #Texts AS t
                  INNER JOIN #Messages AS m ON m.RecordID = t.RecordID
                  WHERE m.MessageID IN (30152, 30153, 30154))
GROUP BY x.CI_ID
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));

SELECT
    DATEADD(MINUTE, DATEDIFF(MINUTE, GETUTCDATE(), GETDATE()), m.Time) AS ChangedAt,
    ISNULL(t.Who, N'(unknown)') AS Who,
    -- Items a CI ID names are told apart by their unique ID.
    CASE WHEN m.MessageID IN (30152, 30153, 30154) THEN
             CASE WHEN t.S2 LIKE N'%/Application[_]%'     THEN N'Application'
                  WHEN t.S2 LIKE N'%/DeploymentType[_]%'  THEN N'Application'
                  WHEN t.S2 LIKE N'%/DRIVER[_]%'          THEN N'Driver'
                  WHEN t.S2 LIKE N'%/AuthList[_]%'        THEN N'Update group'
                  WHEN t.S2 LIKE N'%Baseline%'            THEN N'Baseline'
                  ELSE N'Configuration item' END
         ELSE ISNULL(k.Kind, N'Other') END AS Kind,
    -- COALESCE, not ISNULL: ISNULL would cut the text to the longest k.Did (8 characters) and lose the number.
    COALESCE(k.Did, N'Message ' + CAST(m.MessageID AS nvarchar(10))) AS Did,
    COALESCE(NULLIF(LTRIM(RTRIM(CASE
        WHEN m.MessageID BETWEEN 30003 AND 30005 THEN t.S1 + N' (' + t.S2 + N')'
        WHEN m.MessageID IN (30034, 30036, 30037, 30038) THEN COALESCE(t.S6, t.S5, t.S4)
        WHEN m.MessageID IN (30031, 30033, 30035, 30042, 30043, 30044) THEN COALESCE(t.S4, t.S3)
        WHEN m.MessageID BETWEEN 30196 AND 30198 THEN t.S3
        WHEN m.MessageID = 30108 THEN t.S1
        WHEN m.MessageID IN (30152, 30153, 30154) THEN COALESCE(c.DisplayName, RIGHT(t.S2, CHARINDEX(N'/', REVERSE(t.S2) + N'/') - 1))
        ELSE COALESCE(NULLIF(t.S2, N'.'), t.S1) END)), N''), t.S1, N'') AS Item,
    CASE WHEN LEN(t.AllText) > 250 THEN LEFT(t.AllText, 247) + N'...' ELSE t.AllText END AS Details,
    m.MessageID,
    CASE m.Component WHEN N'Microsoft.ConfigurationManagement.exe' THEN N'Console' WHEN N'AdminUI.PS.dll' THEN N'PowerShell' WHEN N'SMS_REST_PROVIDER' THEN N'Admin service' ELSE N'Other' END AS Tool,
    CASE WHEN k.Did = N'Deleted' THEN 1 ELSE 0 END AS IsDelete,
    CASE WHEN k.Kind = N'Deployment' THEN 1 ELSE 0 END AS IsDeployment,
    CASE WHEN k.Kind IN (N'Site settings', N'Client settings', N'Security') THEN 1 ELSE 0 END AS IsSettings
FROM #Messages AS m
LEFT JOIN #Texts AS t ON t.RecordID = m.RecordID
LEFT JOIN #CiNames AS c ON m.MessageID IN (30152, 30153, 30154) AND c.CI_ID = TRY_CAST(t.S1 AS int)
LEFT JOIN (VALUES
    (30000, N'Package', N'Created'), (30001, N'Package', N'Changed'), (30002, N'Package', N'Deleted'),
    (30003, N'Program', N'Created'), (30004, N'Program', N'Changed'), (30005, N'Program', N'Deleted'),
    (30006, N'Deployment', N'Created'), (30007, N'Deployment', N'Changed'), (30008, N'Deployment', N'Deleted'),
    (30015, N'Collection', N'Created'), (30016, N'Collection', N'Changed'), (30017, N'Collection', N'Deleted'),
    (30031, N'Site settings', N'Changed'),
    (30033, N'Site settings', N'Created'), (30034, N'Site settings', N'Changed'), (30035, N'Site settings', N'Deleted'),
    (30036, N'Site role', N'Created'), (30037, N'Site role', N'Changed'), (30038, N'Site role', N'Deleted'),
    (30042, N'Client settings', N'Created'), (30043, N'Client settings', N'Changed'), (30044, N'Client settings', N'Deleted'),
    (30063, N'Query', N'Created'), (30064, N'Query', N'Changed'), (30065, N'Query', N'Deleted'),
    (30066, N'Device record', N'Deleted'), (30067, N'Device record', N'Deleted'),
    (30152, N'', N'Created'), (30153, N'', N'Changed'), (30154, N'', N'Deleted'),
    (30196, N'Deployment', N'Created'), (30197, N'Deployment', N'Changed'), (30198, N'Deployment', N'Deleted'),
    (30226, N'Deployment', N'Created'), (30227, N'Deployment', N'Changed'), (30228, N'Deployment', N'Deleted'),
    (31200, N'Security', N'Created'), (31201, N'Security', N'Changed'), (31202, N'Security', N'Deleted'),
    (40300, N'Client settings', N'Created'), (40301, N'Client settings', N'Changed'), (40302, N'Client settings', N'Deleted'), (40303, N'Client settings', N'Deployed'),
    (40500, N'Boundary group', N'Created'), (40501, N'Boundary group', N'Changed'), (40502, N'Boundary group', N'Deleted'),
    (40600, N'Boundary', N'Created'), (40601, N'Boundary', N'Changed'), (40602, N'Boundary', N'Deleted')
) AS k (MessageID, Kind, Did) ON k.MessageID = m.MessageID
ORDER BY m.Time DESC, m.RecordID DESC;

DROP TABLE IF EXISTS #Messages, #Texts, #CiNames;
