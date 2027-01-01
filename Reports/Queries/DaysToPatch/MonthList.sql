/*
Purpose:    The choices for the report's Month: the monthly Windows updates from the last 90 days, newest first (0, the default).
Parameters: @UserSIDs (every query takes it; this one reads no site data, only the calendar)
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled';
Times:      dates, worked out from GETDATE()
Tier:       default
Notes:      Values are text (report parameters here are strings) and count back from the newest month.
*/
WITH
--#include PatchMonths
SELECT CAST(pm.Nr AS nvarchar(5)) AS Value, pm.MonthName AS Label
FROM PatchMonths AS pm
WHERE @UserSIDs IS NOT NULL
ORDER BY pm.Nr
