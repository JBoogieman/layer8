/*
Purpose:    One row per day the site recorded client status for the collection: how many clients were active and healthy,
            and which kinds of contact they made, newest day first.
Parameters: @UserSIDs, @CollID
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001';
Times:      Day = the date part of CH_ClientSummaryHistory.Date, as the site stored it.
Tier:       default
Notes:      The site writes one row a day and keeps them for the time set in the console under Monitoring, Client Status,
            Client Status Settings (31 days unless changed), so the trend can't go back further. ClientsTotal also
            counts devices without a client (lab, Dec 2026: 8 against 3 clients), so shares are out of active + inactive
            clients. The rows come twice: Part = Table is every day, newest first; Part = Chart is every
            third day back from the newest, oldest first, for the charts.
Speed:      A few dozen rows for one collection.
*/
WITH Per_day AS (
    SELECT
        CAST(h.Date AS date) AS Day,
        h.ClientsActive, h.ClientsInactive, h.ClientsHealthy, h.ClientsUnhealthy, h.ClientsHealthUnknown,
        h.ClientsActiveDDR, h.ClientsActiveHW, h.ClientsActivePolicyRequest,
        h.ClientsActive + h.ClientsInactive AS Clients,
        h.ClientsHealthy + h.ClientsUnhealthy + h.ClientsHealthUnknown AS HealthClients,
        ROW_NUMBER() OVER (PARTITION BY CAST(h.Date AS date) ORDER BY h.Date DESC) AS rn
    FROM dbo.fn_rbac_CH_ClientSummaryHistory(@UserSIDs) AS h
    WHERE h.CollectionID = @CollID
),
Shares AS (
    SELECT
        p.Day, p.Clients, p.ClientsActive, p.ClientsInactive, p.ClientsUnhealthy, p.ClientsHealthUnknown,
        1.0 * p.ClientsActive / NULLIF(p.Clients, 0) AS ActiveShare,
        1.0 * p.ClientsHealthy / NULLIF(p.HealthClients, 0) AS HealthyShare,
        1.0 * p.ClientsActivePolicyRequest / NULLIF(p.Clients, 0) AS PolicyShare,
        1.0 * p.ClientsActiveDDR / NULLIF(p.Clients, 0) AS HeartbeatShare,
        1.0 * p.ClientsActiveHW / NULLIF(p.Clients, 0) AS InventoryShare
    FROM Per_day AS p
    WHERE p.rn = 1
),
Trend AS (
    SELECT
        s.Day, s.Clients, s.ClientsActive, s.ClientsInactive, s.ClientsUnhealthy, s.ClientsHealthUnknown,
        s.ActiveShare, s.HealthyShare, s.PolicyShare, s.HeartbeatShare, s.InventoryShare,
        100 * s.ActiveShare AS ActivePercent,
        100 * s.HealthyShare AS HealthyPercent,
        s.ActiveShare - LAST_VALUE(s.ActiveShare) OVER (ORDER BY s.Day DESC ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING) AS ActiveChange,
        s.HealthyShare - LAST_VALUE(s.HealthyShare) OVER (ORDER BY s.Day DESC ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING) AS HealthyChange,
        MAX(s.Day) OVER () AS NewestDay
    FROM Shares AS s
)
SELECT
    p.Part, t.Day, t.Clients, t.ClientsActive, t.ClientsInactive, t.ClientsUnhealthy, t.ClientsHealthUnknown,
    t.ActiveShare, t.HealthyShare, t.PolicyShare, t.HeartbeatShare, t.InventoryShare, t.ActivePercent, t.HealthyPercent,
    t.ActiveChange, t.HealthyChange
FROM Trend AS t
CROSS JOIN (VALUES (N'Table'), (N'Chart')) AS p (Part)
WHERE p.Part = N'Table'
   OR DATEDIFF(DAY, t.Day, t.NewestDay) % 3 = 0
ORDER BY CASE p.Part WHEN N'Table' THEN 0 ELSE 1 END, CASE WHEN p.Part = N'Table' THEN t.Day END DESC, t.Day;
