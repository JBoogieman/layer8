/*
Purpose:    Shared CTE, pasted in by "--#include PatchMonths": the monthly Windows updates from the last 90 days, newest
            first (Nr 0), with the day each came out: the second Tuesday of the month.
Parameters: none
SSMS:       Run a report's query, not this file: it's a CTE, not a whole SELECT.
Times:      dates, worked out from GETDATE()
Tier:       default
Notes:      Day 0 (Jan 1, 1900) was a Monday. The same 90 days as PatchSteps, which says why.
*/
PatchMonths AS (
    SELECT x.MonthStart, x.Released, ROW_NUMBER() OVER (ORDER BY x.Released DESC) - 1 AS Nr,
           DATENAME(MONTH, x.MonthStart) + N' ' + DATENAME(YEAR, x.MonthStart) AS MonthName
    FROM (
        SELECT CAST(f.FirstDay AS date) AS MonthStart,
               CAST(DATEADD(DAY, (8 - DATEDIFF(DAY, 0, f.FirstDay) % 7) % 7 + 7, f.FirstDay) AS date) AS Released
        FROM (SELECT DATEADD(MONTH, DATEDIFF(MONTH, 0, GETDATE()) - n.n, 0) AS FirstDay
              FROM (VALUES (0), (1), (2), (3), (4)) AS n (n)) AS f
    ) AS x
    WHERE x.Released <= CAST(GETDATE() AS date)
      AND DATEDIFF(DAY, x.Released, GETDATE()) < 90
)
