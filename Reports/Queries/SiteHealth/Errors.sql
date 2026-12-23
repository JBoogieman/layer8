/*
Purpose:    The error messages the site's own components wrote most in the last 7 days: component, server, message ID,
            how many, and when the last one was. Top 25.
Parameters: @UserSIDs
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled';
Times:      LastSeen = status message time (UTC), shown in the database server's time zone.
Tier:       default
Notes:      Whole site, no collection picker. Errors only (Severity -1073741824), from the site's servers, not clients
            (ModuleName SMS Server). The database keeps the message's ID, not its wording: look the ID up in the
            console's Status Message Viewer. Shown only to a reader who may see the site, like Parts.sql.
Speed:      One grouped read of a week of messages.
*/
SELECT TOP (25)
    m.Component, m.MachineName AS Server, m.MessageID,
    COUNT(*) AS Times,
    DATEADD(MINUTE, DATEDIFF(MINUTE, GETUTCDATE(), GETDATE()), MAX(m.Time)) AS LastSeen
FROM dbo.fn_rbac_StatusMessage(@UserSIDs) AS m
WHERE m.Severity = -1073741824
  AND m.ModuleName = N'SMS Server'
  AND m.Time >= DATEADD(DAY, -7, GETUTCDATE())
  AND EXISTS (SELECT 1 FROM dbo.fn_rbac_SummarizerSiteStatus(@UserSIDs) AS s)
GROUP BY m.Component, m.MachineName, m.MessageID
ORDER BY Times DESC, m.Component, m.MessageID;
