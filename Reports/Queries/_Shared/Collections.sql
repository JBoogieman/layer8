/*
Purpose:    The collection picker. Only device collections this user may see. A name over 40 letters is cut:
            the longest one sets the picker's width, and a wide picker pushes the other choices to a second row.
Parameters: @UserSIDs
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled';
Times:      none
Tier:       default
*/
SELECT
    col.CollectionID,
    CASE WHEN LEN(col.Name) > 40 THEN RTRIM(LEFT(col.Name, 37)) + N'...' ELSE col.Name END + N' (' + col.CollectionID + N')' AS Label
FROM dbo.fn_rbac_Collection(@UserSIDs) AS col
WHERE col.CollectionType = 2
ORDER BY col.Name
