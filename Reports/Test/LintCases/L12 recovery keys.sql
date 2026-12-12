-- expect: L12
/*
Purpose:    Broken on purpose for the linter self test.
Parameters: @UserSIDs
Times:      none
Tier:       default
*/
SELECT k.RecoveryKeyId FROM dbo.fn_rbac_R_System(@UserSIDs) AS sys
INNER JOIN dbo.RecoveryAndHardwareCore_Keys AS k ON k.Id = sys.ResourceID
