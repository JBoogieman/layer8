-- expect: L10
/*
Purpose:    Broken on purpose for the linter self test.
Parameters: @UserSIDs
Times:      none
Tier:       default
*/
SELECT sys.Name0 FROM dbo.fn_rbac_R_System(@UserSIDs) AS sys WITH (NOLOCK)
