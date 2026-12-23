-- expect: L14
/*
Purpose:    Broken on purpose for the linter self test.
Parameters: @UserSIDs
Times:      none
Tier:       default
*/
SELECT l.ResourceID, l.PartialProductKey0 FROM dbo.fn_rbac_GS_SOFTWARE_LICENSING_PRODUCT(@UserSIDs) AS l
