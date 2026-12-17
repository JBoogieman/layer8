/*
Purpose:    Name and member count of the picked collection, for the report header.
Parameters: @UserSIDs, @CollID
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001';
Times:      none
Tier:       default
*/
SELECT
    col.Name AS CollectionName,
    col.MemberCount
FROM dbo.fn_rbac_Collection(@UserSIDs) AS col
WHERE col.CollectionID = @CollID
