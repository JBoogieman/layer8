/*
Purpose:    The collection a device report's links open other reports on: the one the report was opened from when this
            device is in it and this user may see it, else All Systems, else the biggest collection with this device that
            this user may see. Always one row; the name is blank when there is no such collection.
Parameters: @UserSIDs, @DeviceName, @RecordID (one record's ResourceID, or blank; used only if its name is @DeviceName),
            @FromColl (the collection the report was opened from)
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @DeviceName nvarchar(256) = N'DEV02', @RecordID nvarchar(20) = N'', @FromColl nvarchar(8) = N'SMS00001';
Times:      none
Tier:       default
Notes:      The report server refuses a link to a collection the user can't see, and an admin limited to some collections
            can't see All Systems. Same device pick as DeviceOnePager\Identity.sql.
Speed:      The device first, then only its own collections.
*/
SET NOCOUNT ON;
DROP TABLE IF EXISTS #Pick;

SELECT TOP (1) sys.ResourceID
INTO #Pick
FROM dbo.fn_rbac_R_System(@UserSIDs) AS sys
WHERE sys.Name0 = @DeviceName
  AND ((ISNULL(sys.Obsolete0, 0) = 0 AND ISNULL(sys.Decommissioned0, 0) = 0) OR sys.ResourceID = TRY_CAST(@RecordID AS int))
ORDER BY CASE WHEN sys.ResourceID = TRY_CAST(@RecordID AS int) THEN 0 ELSE 1 END, ISNULL(sys.Client0, 0) DESC, sys.ResourceID DESC;

SELECT ISNULL(c.CollectionID, @FromColl) AS CollectionID, c.Name AS CollectionName
FROM (VALUES (1)) AS one (n)
OUTER APPLY (
    SELECT TOP (1) col.CollectionID, col.Name
    FROM dbo.fn_rbac_Collection(@UserSIDs) AS col
    WHERE col.CollectionType = 2
      AND col.CollectionID IN (SELECT fcm.CollectionID FROM dbo.fn_rbac_FullCollectionMembership(@UserSIDs) AS fcm
                               WHERE fcm.ResourceID IN (SELECT p.ResourceID FROM #Pick AS p))
    ORDER BY CASE WHEN col.CollectionID = @FromColl THEN 0 WHEN col.CollectionID = N'SMS00001' THEN 1 ELSE 2 END, col.MemberCount DESC, col.CollectionID
) AS c;

DROP TABLE IF EXISTS #Pick;
