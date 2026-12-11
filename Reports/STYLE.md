# Layer8 reports: how queries and reports are written

Every rule here is about one thing: a Layer8 report has to work at any ConfigMgr site with no edits. `Test\Test-Layer8ReportsLint.ps1` checks the rules with an ID; run it with `-SelfTest` to prove each rule still catches its broken example in `Test\LintCases`.

## Query files (`Queries\<Report>\<DataSet>.sql`)

- One `SELECT` (CTEs are fine). The report's parameters are used, never declared, so the same text goes into the report unchanged. `Build-Layer8Reports.ps1` copies it in, minus the header comment.
- **Header comment (L11)** with `Purpose:`, `Parameters:`, `SSMS:` (a `DECLARE` line to paste), `Times:` and `Tier:`.
- **Role-based access (L05):** read through `dbo.fn_rbac_*(@UserSIDs)`, never a `v_` view, so each person sees only what their ConfigMgr role and scope allow. A query that truly has no `fn_rbac_` version needs a line in `Test\lint-allow.txt` saying why.
- **In SSMS:** run the same file after `DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001';`. `'disabled'` turns role-based filtering off. It lives only in the header comment (L08), and a report must never contain it (R08).
- **No site specifics (L01, L02, L03):** no `USE`, no three or four-part names, no site codes (`CM_xxx`, `ConfigMgr_xxx`, a collection ID like `'ABC00012'`), no server names. The built-in collection IDs `SMS00001` to `SMS0000F` are the same everywhere and allowed.
- **Read-only (L04, L10):** no writes, no `INTO`, no temp tables, no `EXEC`, no `NOLOCK`.
- **SQL Server 2017 and newer (L07):** ConfigMgr 2609 supports SQL Server 2017 and up. Allowed: `STRING_AGG`, `TRIM`, `CONCAT_WS`, window functions. Not allowed: `GREATEST`, `LEAST`, `DATETRUNC`, `GENERATE_SERIES`, `APPROX_COUNT_DISTINCT`, `IS DISTINCT FROM`, the `WINDOW` clause, `JSON_OBJECT`/`JSON_ARRAY`, `STRING_SPLIT` with an ordinal, and anything newer.
- **No `SELECT *` (L06).**
- **Filter by collection first:** join `fn_rbac_FullCollectionMembership(@UserSIDs)` on `CollectionID = @CollID`.

## What the data means (from research, checked in the lab where noted)

- **V1, valid devices:** `Client0 = 1 AND ISNULL(Obsolete0, 0) = 0 AND ISNULL(Decommissioned0, 0) = 0` on `fn_rbac_R_System`. (Lab, Dec 11, 2026: 3 records, 2 valid.)
- **V2, active clients:** `fn_rbac_CH_ClientSummary.ClientActiveStatus` (1 active, 0 inactive), with a LEFT JOIN: no row means no health data yet. The site's thresholds live in `v_CH_Settings` (lab: 7 days); never assume them.
- **V3, Add/Remove Programs:** `Add_Remove_Programs` already holds 32 and 64-bit entries. Never join it to the `GS_ADD_REMOVE_PROGRAMS` views (L09).
- **V4, client health checks:** `ClientHealthState` joins on SMSID, not ResourceID.
- **V5, updates:** filter `CIType_ID` so bundles and their members aren't both counted.

## Times

Each date column a report shows is listed here with whether it's UTC or the site server's local time. Compare UTC columns with `GETUTCDATE()` and local ones with `GETDATE()`, and label times on the report.

| Column | Kind | Checked |
|---|---|---|
| `GS_WORKSTATION_STATUS.LastHWScan` | to check | Lab check pending: compare DEV02's last inventory in InventoryAgent.log |
| Status message times | UTC (research) | not yet |

## Reports (`Definitions\<Report>.psd1` builds `Rdl\<Report>.rdl`)

- Never edit an `.rdl` by hand; edit the definition or the query and run `Build-Layer8Reports.ps1`. The linter fails a report that doesn't match (R07).
- Every `Fields!X.Value` in a report must be a field its dataset declares (R10); the report server refuses the upload otherwise. Found on the first lab deploy, Dec 11, 2026.
- Every report gets, from the build: the ConfigMgr shared data source (R05), `UserTokenSIDs` then `UserSIDs` as the first two parameters, both internal so no URL can set them (R02), the `SrsResources` code module (R03), a 300-second timeout on every dataset (R04), the collection picker, a header with the collection and the data's newest time, and a footer with the Layer8 version (R06).
- Tier: **default** needs only what a stock site collects. **extra** needs an inventory class or collector a stock site doesn't have; its name and README entry say so.
