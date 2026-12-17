-- expect: L06
/*
Purpose:    Broken on purpose for the linter self test.
Parameters: @UserSIDs
Times:      none
Tier:       default
*/
SELECT * FROM dbo.fn_rbac_R_System(@UserSIDs)
