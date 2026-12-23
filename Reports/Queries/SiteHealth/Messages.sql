/*
Purpose:    The newest errors and warnings one site component wrote in the last 7 days, at most 500. Blank @Component:
            no rows (the report asks for one).
Parameters: @UserSIDs, @Component (a component's name, exactly), @MessageID (one message ID, or blank)
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @Component nvarchar(200) = N'SMS_COLLECTION_EVALUATOR', @MessageID nvarchar(10) = N'';
Times:      StatusMessage.Time is UTC, shown in the database server's time zone.
Tier:       default
Notes:      The site keeps a message's number and its details, not its sentence: the sentence is in a DLL on the site server.
            Details = the values that go into it. Severity: -1073741824 error, -2147483648 warning. The same rule as
            Errors.sql on who may see them.
Speed:      The messages first, at most 500, then only their details.
*/
SET NOCOUNT ON;
DROP TABLE IF EXISTS #Messages;

SELECT TOP (500) m.RecordID, m.Component, m.MachineName, m.MessageID, m.Severity, m.Time
INTO #Messages
FROM dbo.fn_rbac_StatusMessage(@UserSIDs) AS m
WHERE m.Component = @Component
  AND m.ModuleName = N'SMS Server'
  AND m.Severity IN (-1073741824, -2147483648)
  AND m.Time >= DATEADD(DAY, -7, GETUTCDATE())
  AND (ISNULL(@MessageID, N'') = N'' OR m.MessageID = TRY_CAST(@MessageID AS int))
  AND EXISTS (SELECT 1 FROM dbo.fn_rbac_SummarizerSiteStatus(@UserSIDs) AS s)
ORDER BY m.Time DESC, m.RecordID DESC;
CREATE CLUSTERED INDEX IX_Messages ON #Messages (RecordID);

SELECT
    DATEADD(MINUTE, DATEDIFF(MINUTE, GETUTCDATE(), GETDATE()), m.Time) AS WrittenAt,
    CASE m.Severity WHEN -1073741824 THEN N'Error' ELSE N'Warning' END AS Severity,
    m.MessageID, m.MachineName AS Server,
    CASE WHEN LEN(t.AllText) > 400 THEN LEFT(t.AllText, 397) + N'...' ELSE t.AllText END AS Details
FROM #Messages AS m
LEFT JOIN (
    SELECT s.RecordID, STRING_AGG(CASE WHEN s.InsStrValue NOT IN (N'', N'.') THEN CAST(s.InsStrValue AS nvarchar(max)) END, N'; ') WITHIN GROUP (ORDER BY s.InsStrIndex) AS AllText
    FROM dbo.fn_rbac_StatMsgInsStrings(@UserSIDs) AS s
    WHERE s.RecordID IN (SELECT m.RecordID FROM #Messages AS m)
    GROUP BY s.RecordID
) AS t ON t.RecordID = m.RecordID
ORDER BY m.Time DESC, m.RecordID DESC;

DROP TABLE IF EXISTS #Messages;
