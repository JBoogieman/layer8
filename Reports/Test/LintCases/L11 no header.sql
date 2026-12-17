-- expect: L11
SELECT sys.Name0 FROM dbo.fn_rbac_R_System(@UserSIDs) AS sys
