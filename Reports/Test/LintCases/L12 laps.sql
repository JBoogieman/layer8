-- expect: L12
/*
Purpose:    Broken on purpose for the linter self test.
Parameters: @UserSIDs
Times:      none
Tier:       default
*/
SELECT sys.Name0 FROM dbo.fn_rbac_R_System(@UserSIDs) AS sys
INNER JOIN dbo.fn_rbac_GS_LAPS_STATUS(@UserSIDs) AS l ON l.ResourceID = sys.ResourceID
