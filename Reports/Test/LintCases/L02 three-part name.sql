-- expect: L02
/*
Purpose:    Broken on purpose for the linter self test.
Parameters: @UserSIDs
Times:      none
Tier:       default
*/
SELECT sys.Name0 FROM CM_ABC.dbo.fn_rbac_R_System(@UserSIDs) AS sys
