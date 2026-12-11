-- expect: L03
/*
Purpose:    Broken on purpose for the linter self test.
Parameters: @UserSIDs
Times:      none
Tier:       default
*/
SELECT fcm.ResourceID FROM dbo.fn_rbac_FullCollectionMembership(@UserSIDs) AS fcm WHERE fcm.CollectionID = 'LAB00012'
