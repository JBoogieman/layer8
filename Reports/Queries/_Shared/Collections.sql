/*
Purpose:    The collection picker. Only device collections this user may see.
Parameters: @UserSIDs
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled';
Times:      none
Tier:       default
*/
SELECT
    col.CollectionID,
    col.Name + N' (' + col.CollectionID + N')' AS Label
FROM dbo.fn_rbac_Collection(@UserSIDs) AS col
WHERE col.CollectionType = 2
ORDER BY col.Name
