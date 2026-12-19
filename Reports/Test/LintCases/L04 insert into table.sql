-- expect: L04
/*
Purpose:    Broken on purpose for the linter self test: temp tables are fine, writing to a real table isn't.
Parameters: @UserSIDs
Times:      none
Tier:       default
*/
SELECT sys.ResourceID INTO #m FROM dbo.fn_rbac_R_System(@UserSIDs) AS sys;
INSERT INTO dbo.Devices (ResourceID) SELECT m.ResourceID FROM #m AS m
