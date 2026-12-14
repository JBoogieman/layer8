/*
Purpose:    Shared CTE, pasted in by "--#include ReleaseNames": each Windows client release's build, branch
            (0 general availability, 2 LTSC) and name. Add a line when a release comes out.
Parameters: none
SSMS:       Run a report's query, not this file: it's a CTE, not a whole SELECT.
Times:      none
Tier:       default
Notes:      The site's servicing data has names too, but in a view the report server's account can't read
            (vSMS_WindowsServicingLocalizedNames), and its support states were stale in the lab. A build missing
            here shows as "Windows 11 (build N)". From layer8-reports (Nov 2026).
*/
ReleaseNames AS (
    SELECT rn.Build, rn.Branch, rn.Release FROM (VALUES
        (28000, 0, N'Windows 11 26H1'),
        (26300, 0, N'Windows 11 26H2'),
        (26200, 0, N'Windows 11 25H2'),
        (26100, 0, N'Windows 11 24H2'),
        (26100, 2, N'Windows 11 LTSC 2024'),
        (22631, 0, N'Windows 11 23H2'),
        (22621, 0, N'Windows 11 22H2'),
        (22000, 0, N'Windows 11 21H2'),
        (19045, 0, N'Windows 10 22H2'),
        (19044, 0, N'Windows 10 21H2'),
        (19044, 2, N'Windows 10 LTSC 2021'),
        (19043, 0, N'Windows 10 21H1'),
        (19042, 0, N'Windows 10 20H2'),
        (17763, 2, N'Windows 10 LTSC 2019')
    ) AS rn (Build, Branch, Release)
)
