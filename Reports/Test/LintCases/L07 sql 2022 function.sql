-- expect: L07
/*
Purpose:    Broken on purpose for the linter self test.
Parameters: @UserSIDs
Times:      none
Tier:       default
*/
SELECT GREATEST(sys.ResourceID, 1) AS Biggest FROM dbo.fn_rbac_R_System(@UserSIDs) AS sys
