-- expect: L04
/*
Purpose:    Broken on purpose for the linter self test.
Parameters: @UserSIDs
Times:      none
Tier:       default
*/
SELECT sys.Name0 INTO dbo.Devices FROM dbo.fn_rbac_R_System(@UserSIDs) AS sys
