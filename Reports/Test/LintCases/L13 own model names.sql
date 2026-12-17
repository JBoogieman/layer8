-- expect: L13
/*
Purpose:    Broken on purpose for the linter self test.
Parameters: @UserSIDs
Times:      none
Tier:       default
*/
SELECT CASE WHEN PATINDEX('% Gen [0-9]%', cs.Model0) > 0 THEN LEFT(cs.Model0, PATINDEX('% Gen [0-9]%', cs.Model0) - 1) END AS Family
FROM dbo.fn_rbac_GS_COMPUTER_SYSTEM(@UserSIDs) AS cs
