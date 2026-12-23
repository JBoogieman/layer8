/*
Purpose:    One row of totals for the collection's valid client devices: how many report shares, how many share a folder
            that isn't one of Windows' own shares, how many such shares there are, and how many share a whole drive.
Parameters: @UserSIDs, @CollID
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001';
Times:      none
Tier:       extra (the Shares class is in every site's inventory list but off by default: tick it in Default Client
            Settings > Hardware Inventory > Set Classes. No collector)
Notes:      Windows' own shares: ADMIN$, IPC$, PRINT$, FAX$ and one per drive (C$).
Speed:      Members first, then the class's rows for those members into a temp table.
*/
SET NOCOUNT ON;
DROP TABLE IF EXISTS #Members, #Shares;

SELECT sys.ResourceID, sys.Name0 AS Device
INTO #Members
FROM dbo.fn_rbac_FullCollectionMembership(@UserSIDs) AS fcm
INNER JOIN dbo.fn_rbac_R_System(@UserSIDs) AS sys
    ON sys.ResourceID = fcm.ResourceID
WHERE fcm.CollectionID = @CollID
  AND sys.Client0 = 1
  AND ISNULL(sys.Obsolete0, 0) = 0
  AND ISNULL(sys.Decommissioned0, 0) = 0
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Members ON #Members (ResourceID);

SELECT x.ResourceID, x.Name0 AS Name, ISNULL(x.Path0, N'') AS Path, ISNULL(x.Description0, N'') AS Description, x.TimeStamp,
       CASE WHEN x.Name0 IN (N'ADMIN$', N'IPC$', N'PRINT$', N'FAX$') OR x.Name0 LIKE N'[A-Z]$' THEN 1 ELSE 0 END AS IsWindows
INTO #Shares
FROM dbo.fn_rbac_GS_SHARE(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Shares ON #Shares (ResourceID);

SELECT
    (SELECT COUNT(*) FROM #Members) AS Devices,
    COUNT(DISTINCT s.ResourceID) AS WithData,
    COUNT(DISTINCT CASE WHEN s.IsWindows = 0 THEN s.ResourceID END) AS Sharing,
    ISNULL(SUM(CASE WHEN s.IsWindows = 0 THEN 1 ELSE 0 END), 0) AS Shares,
    COUNT(DISTINCT CASE WHEN s.IsWindows = 0 AND s.Path LIKE N'[A-Z]:\' THEN s.ResourceID END) AS WholeDrive
FROM #Shares AS s;

DROP TABLE IF EXISTS #Members, #Shares;
