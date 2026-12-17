-- expect: L09
/*
Purpose:    Broken on purpose for the linter self test.
Parameters: @UserSIDs
Times:      none
Tier:       default
*/
SELECT arp.DisplayName0 FROM dbo.fn_rbac_Add_Remove_Programs(@UserSIDs) AS arp INNER JOIN dbo.fn_rbac_GS_ADD_REMOVE_PROGRAMS(@UserSIDs) AS gs ON gs.ResourceID = arp.ResourceID
