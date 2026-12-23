# Layer8 reports: how queries and reports are written

Every rule here is about one thing: a Layer8 report has to work at any ConfigMgr site with no edits. `Test\Test-Layer8ReportsLint.ps1` checks the rules with an ID; run it with `-SelfTest` to prove each rule still catches its broken example in `Test\LintCases`.

## Query files (`Queries\<Report>\<DataSet>.sql`)

- One `SELECT` (CTEs are fine). The report's parameters are used, never declared, so the same text goes into the report unchanged. `Build-Layer8Reports.ps1` copies it in, minus the header comment. The one exception: a query that reads an optional class (the boot and crash collector's) wraps it in `IF OBJECT_ID(N'dbo.v_GS_...') IS NOT NULL ... ELSE` a `SELECT TOP (0)` with the same columns, so a site without it gets an empty report, not an error.
- **Shared parts (L13):** model names (maker, model, family, generation) and the Windows release list are written once, in `Queries\_Shared\ModelNames.cte.sql` and `ReleaseNames.cte.sql`. A query pulls one in with a line `--#include ModelNames` where the CTE goes, so every report names models and releases the same way. `Show-Layer8Query.ps1` prints a query with them filled in, for SSMS.
- **Number choices** (days, GB) are text parameters with a fixed list in the definition; the query reads them with `TRY_CAST` and a default, so a blank or odd value can't break it.
- **Header comment (L11)** with `Purpose:`, `Parameters:`, `SSMS:` (a `DECLARE` line to paste), `Times:` and `Tier:`.
- **Role-based access (L05):** read through `dbo.fn_rbac_*(@UserSIDs)`, never a `v_` view, so each person sees only what their ConfigMgr role and scope allow. A query that truly has no `fn_rbac_` version needs a line in `Test\lint-allow.txt` saying why.
- **In SSMS:** run the same file after `DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001';`. `'disabled'` turns role-based filtering off. It lives only in the header comment (L08), and a report must never contain it (R08).
- **No site specifics (L01, L02, L03):** no `USE`, no three or four-part names, no site codes (`CM_xxx`, `ConfigMgr_xxx`, a collection ID like `'ABC00012'`), no server names. The built-in collection IDs `SMS00001` to `SMS0000F` are the same everywhere and allowed.
- **Never secrets (L12):** no object whose name has Recovery, AdmPwd, Password or LAPS in it. That keeps BitLocker recovery keys (`RecoveryAndHardwareCore_*`) and LAPS passwords out of every report.
- **Never product keys (L14):** no `PartialProductKey`, `ProductKeyID` or `OfflineInstallationId`. Windows activation is the licence status, not the key.
- **Read-only (L04, L10):** no writes, no `EXEC`, no `NOLOCK`. Temp tables are allowed for building a query in steps (`SELECT ... INTO #x`, an index on `#x`, `DROP TABLE IF EXISTS #x`): they live in tempdb and go when the report's connection closes, and ConfigMgr's own reports use them (52 of 445 built-in reports in the lab, Dec 2026). `INTO` anything else is a write.
- **SQL Server 2017 and newer (L07):** ConfigMgr 2609 supports SQL Server 2017 and up. Allowed: `STRING_AGG`, `TRIM`, `CONCAT_WS`, window functions. Not allowed: `GREATEST`, `LEAST`, `DATETRUNC`, `GENERATE_SERIES`, `APPROX_COUNT_DISTINCT`, `IS DISTINCT FROM`, the `WINDOW` clause, `JSON_OBJECT`/`JSON_ARRAY`, `STRING_SPLIT` with an ordinal, and anything newer.
- **What the reporting account can read:** `v_` views and `fn_rbac_` functions are granted to it; `vSMS_` views, `SQLTaskStatus` and the tables aren't (lab, Dec 22, 2026), so a query that reads one works in SSMS as an admin and fails in the report. `USER_PROFILE.LastUseTime0` isn't collected by default.
- **No `SELECT *` (L06).**
- **Filter by collection first:** join `fn_rbac_FullCollectionMembership(@UserSIDs)` on `CollectionID = @CollID`.
- **Joining a big CTE to itself:** narrow each side first in its own CTE with a `GROUP BY` on the columns it keeps, then join those. Without it the optimizer folds the self-join into the device joins (Hardware lifecycle's "replaced by" match took 94 s at 25,000 devices, and past 10 minutes at SQL Server 2017's level; 1.4 s with it, same rows).
- **One query for a whole page:** SSRS runs each dataset on its own connection, so temp tables can't be shared between datasets. A page with many parts (the Dashboard) has one dataset whose result is long and narrow: a `Section` column names the part each row belongs to, and each tile row, chart or table is a view of it (`Source` + `Filter` on `Section`). Tile figures ride on the first row.
- **Time it at size:** `Test\Scale\New-Layer8ScaleDb.ps1` builds a fake 25,000 or 100,000-device database that every report's query runs against; `Test\Invoke-Layer8Queries.ps1` times them. Budget: 10 s per query at 25,000 devices.

## What the data means (from research, checked in the lab where noted)

- **V1, valid devices:** `Client0 = 1 AND ISNULL(Obsolete0, 0) = 0 AND ISNULL(Decommissioned0, 0) = 0` on `fn_rbac_R_System`. (Lab, Dec 11, 2026: 3 records, 2 valid.)
- **V2, active clients:** `fn_rbac_CH_ClientSummary.ClientActiveStatus` (1 active, 0 inactive), with a LEFT JOIN: no row means no health data yet. The site's thresholds live in `v_CH_Settings` (lab: 7 days); never assume them.
- **V3, Add/Remove Programs:** `Add_Remove_Programs` already holds 32 and 64-bit entries. Never join it to the `GS_ADD_REMOVE_PROGRAMS` views (L09).
- **V4, client health checks:** `ClientHealthState` joins on SMSID, not ResourceID.
- **V5, updates:** filter `CIType_ID` so bundles and their members aren't both counted. Patched (Executive summary) = has update scan data and no deployed, unexpired update with `Status = 2` (required); counted over devices with scan data, and NULL when none have any (updates from WSUS or Intune).
- **V6, failing health checks:** `ClientStateDescription` is the console's own text (`Active/Pass`, `Active/Fail`, `Inactive/Unknown`); failing = its second part is `Fail`. The numeric columns' values aren't documented by Microsoft, so they aren't used.
- **V7, BitLocker:** the Windows drive's (`LEFT(WindowsDirectory0, 2)`) `ProtectionStatus0 = 1`, from ConfigMgr BitLocker management (`GS_BITLOCKER_DETAILS`, class on by default, filled once a BitLocker management policy is deployed) first, else the `GS_ENCRYPTABLE_VOLUME` class (off in a stock site's inventory). Lab, Dec 11, 2026: both 0 rows, so every BitLocker figure says "no data" until one has data. Never read recovery keys (L12).
- **V8, one device by name:** several records can share a name (a rebuilt PC). Pick the client record first, then the newest `ResourceID`, skipping obsolete and decommissioned ones.

## Times

Each date column a report shows is listed here with whether it's UTC or the site server's local time. Compare UTC columns with `GETUTCDATE()` and local ones with `GETDATE()`, and label times on the report.

| Column | Kind | Checked |
|---|---|---|
| `GS_WORKSTATION_STATUS.LastHWScan` | the site server's local time | lab, Dec 14, 2026: matched DEV02's InventoryAgent.log in local time. Shown as is; compare with `GETDATE()` |
| `CH_ClientSummary` times (LastActiveTime, LastPolicyRequest, LastHW, LastSW, LastDDR, LastHealthEvaluation) | UTC | lab, Dec 14, 2026: LastPolicyRequest, LastDDR and LastHW matched DEV02's logs 6 hours apart. Compared with `GETUTCDATE()`, shown converted to the server's time zone. LastHW describes the same inventory as LastHWScan, 6 hours apart, and lags it |
| `StatusMessage.Time` | UTC | lab, Dec 22, 2026: read against the server's clock, 6 hours ahead. Who changed what and Site health show it converted |
| `Collections` evaluation, change and member change times | UTC | lab, Dec 22, 2026: read against the server's clock. Slow collections shows them converted |
| `ComponentSummarizer` and `SiteSystemSummarizer` times | the site server's local time | lab, Dec 22, 2026: the newest were minutes old in local time. Shown as is |
| `ServiceWindow.StartTime` | the device's own local time, or UTC when `IsGMT = 1` | research; the lab has no window yet |
| `USER_PROFILE.TimeStamp` | the site server's local time, like every inventory row's | shown as is |
| `UpdateScanStatus.LastScanTime` | UTC | lab, Dec 14, 2026: matched DEV02's ScanAgent.log to the second. Shown converted to the server's time zone |
| `AppDeploymentAssetDetails.StartTime` | not a device time | lab, Dec 14, 2026: the deployment's start, the same on every device and unchanged by enforcement. Not shown |
| `UpdateCIs.DatePosted` | Microsoft's release date | shown as a date only |
| `SYSTEM_CONSOLE_USER.LastConsoleUse0` | the device's own local time | labelled "(device time)" on the report |
| `R_System.Creation_Date0` | UTC (layer8-reports, lab Nov 2026) | Hardware lifecycle compares it with `GETUTCDATE()` |
| `OPERATING_SYSTEM.InstallDate0` | the device's own local time | shown as a date only |
| `OPERATING_SYSTEM.LastBootUpTime0` | the device's own local time | shown labelled "(device time)"; Pending restarts' days up compares it with `GETDATE()` |
| `OPERATING_SYSTEM.TimeStamp` and `HS_OPERATING_SYSTEM.TimeStamp` | the site server's local time (as `LOGICAL_DISK`'s; not yet checked) | the Dashboard's Windows 11 trend compares them with `GETDATE()` week ends |
| `R_System.Last_Logon_Timestamp0` | UTC (AD's lastLogonTimestamp; not yet checked) | Device hygiene compares it with `GETUTCDATE()` |
| `PC_BIOS.ReleaseDate0` | the firmware's date | shown as a date only |
| `LOGICAL_DISK.TimeStamp` and its history | the site server's local time | Disk space compares it with `GETDATE()` |
| `Layer8_Boot.BootStart0`, `Layer8_Crash.DetectedAt0` | UTC (the collector writes them so) | compared with `GETUTCDATE()`, shown in the database server's time zone |
| `QUICK_FIX_ENGINEERING.InstalledOn0` | the device's own date, text as month/day/year | lab, Dec 22, 2026: month/day/year text on two Windows 11 devices. Compared with `GETDATE()`, shown as a date only |
| `QUICK_FIX_ENGINEERING`, `SERVICE`, `SHARE`, `USB_DEVICE`, `PRINTER_DEVICE`, `SOFTWARE_LICENSING_PRODUCT`, `CUSTOM_SECURE_BOOT_SERVICING0` and `CUSTOM_MONITOR_DETAILS0` `.TimeStamp` | the site server's local time, like every inventory row's TimeStamp | shown as is, as Inventoried |
| `CUSTOM_BATTERY_HEALTH_*0.TimeStamp` and `v_HS_CUSTOM_BATTERY_HEALTH_FULL_CHARGE0` | the site server's local time, like every inventory row's TimeStamp | Battery health compares the history with `GETDATE()` for the look-back and shows Inventoried as is |
| `PHYSICAL_DISK`, `PNP_DEVICE_DRIVER` and `WINDOWSUPDATE` `.TimeStamp`; `X86_PC_MEMORY` and `PHYSICAL_DISK` history | the site server's local time, like every inventory row's TimeStamp | shown as is; Hardware changes compares them with `GETDATE()` |
| `CH_ClientSummaryHistory.Date` | the day the site stored it | shown as a date only |
| `AntimalwareInfectionStatus.LastCleanedDetectionTime` | taken as UTC (not checked: the lab has no threats) | shown in the database server's time zone |

## Reports (`Definitions\<Report>.psd1` builds `Rdl\<Report>.rdl`)

- Never edit an `.rdl` by hand; edit the definition or the query and run `Build-Layer8Reports.ps1`. The linter fails a report that doesn't match (R07).
- Every `Fields!X.Value` in a report must be a field its dataset declares (R10), in any expression (values, chart groups, colours, visibility); the report server refuses the upload otherwise. Found on the first lab deploy, Dec 11, 2026.
- A dataset shows as a table (default), `Show = 'Tiles'` (big numbers coloured against `Target`/`Amber`), `'Properties'` (label and value pairs from one row) `'Bar'` (bar chart, two to a row) or `'Grouped'` (rows grouped by `Groups`, outer first, each group row showing its columns' `Agg`: Count, Sum, Max, Min, Distinct, One, First or an expression; inner rows start closed, click a group to open it; `Details = $false` for group rows only, `Total = $true` for an all-devices row, `Filter` to show only rows where an expression is 1). A Grouped dataset can carry `Tiles` whose `Expr` aggregates it. `Source = '<earlier dataset>'` shows that dataset again in another layout without running its query twice. `Note` adds a line of small text under the heading. `Scope = 'Device'` makes a one-device report with a `DeviceName` parameter instead of the collection picker. `Scope = 'Site'` makes a whole-site report: no picker, "Whole site" in the header, and other reports link to it without a collection. `Parameters` adds choices such as a filter; each dataset gets every parameter its SQL uses.
- **Drillthroughs (R11):** a tile or column can open another Layer8 report (`Drill = @{ Report; Params }`). The target must be a report built here, every passed parameter must exist on it, and `UserSIDs`/`UserTokenSIDs` are never passed.
- **Declared fields (R12):** a dataset declares only fields its query returns. The build takes care of it; an expression that names another dataset, `First(Fields!X.Value, "Summary")`, counts as that dataset's field.
- **Parameter grid (R13):** the report server refuses a report whose parameter grid is wider than 8 columns, though the schema allows it. The build starts a second row after 8, counting the two role-based ones. Found on the lab deploy, Dec 23, 2026.
- **Click-ins, the rules:** the number clicked is the number of rows (or devices) in the list it opens; a value from a click arrives in double quotes and means exactly that name (typed text without quotes stays "contains"); a device list stops at 5,000 rows and says so; the back arrow goes back, so no "back" links. Percentages, medians, averages, money and trend lines stay plain unless a list matches them.
- **Click-ins, the keys:** `Drill = @{ Self = @{ Show = 'Old' } }` opens the same report again with every choice as it is, except the ones named. `User = $true` on a column opens Users and devices on that person. `When = '=<condition>'` in a `Drill` makes it a link only where the condition is true. On a grouped table, `Pick = $true` makes its counts clickable and `Set = @{ Show = 'Low' }` on a column adds a choice; the rows then show in the list with `Picked = '<that table>'`, or in the table itself when it's the report's only one. `ShowWhen = @{ Part = 'Apps' }` shows a part for one choice only, `Hidden = $true` on a parameter keeps it off the parameter bar, `Cap = 5000` adds the "first 5,000" note, and `Show = 'Strip'` with `Links` is a row of links.
- **One dataset, many views:** a part with `Source = '<earlier dataset>'` has no query of its own and shows that dataset's rows; `Filter` (an expression, rows where it is 1) picks the rows. Works for tables, grouped tables, tiles (they read the first row) and charts. `Show = 'Line'` is a line chart (a trend, rows in order); a bar or line chart's `Chart.Drill` opens another report per bar. `Show = 'Links'` lists every other collection report in the build with the first sentence of its description, so a pack that leaves a report out doesn't link to it. `PerRow` wraps tiles.
- Every report gets, from the build: the ConfigMgr shared data source (R05), `UserTokenSIDs` then `UserSIDs` as the first two parameters, both internal so no URL can set them (R02), the `SrsResources` code module (R03), a 300-second timeout on every dataset (R04), the collection picker, a header with the collection and the data's newest time, and a footer with the Layer8 version (R06).
- Tier: **default** needs only what a stock site collects. **extra** needs an inventory class or collector a stock site doesn't have; its name and README entry say so.
