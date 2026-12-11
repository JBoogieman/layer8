-- expect: L01
/*
Purpose:    Broken on purpose for the linter self test.
Parameters: @UserSIDs
Times:      none
Tier:       default
*/
USE CM_LAB; SELECT sys.Name0 FROM dbo.fn_rbac_R_System(@UserSIDs) AS sys
