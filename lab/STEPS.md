# Lab run for feature/vulnerability-plan (1.8.0)

Run on DEV01, in Windows PowerShell 5.1. Lab site only. Nothing here changes next or master.

1. In the repo: `git fetch`, then a worktree of `origin/feature/vulnerability-plan` in `source\layer8-vulnerability-plan\repo`.
   Write this folder's files beside it with `git show origin/feature/vulnerability-plan-lab:lab/<file>`.
2. `Reports\Test\Test-ScanPlan.ps1 -Scale 5000`: made-up data, no site. Proves the helper compiles in Windows PowerShell 5.1. Expect 28 PASS, 0 FAIL.
3. `Test-ScanPlanLab.ps1 -SiteServer <CM01's full name> -Reports <repo>\Reports`: reads the lab, writes two plans in %TEMP%. Expect 2 PASS, 0 FAIL,
   and the application's states should add up with the site's own counts printed under them.
4. `Reports\Deploy-Layer8Reports.ps1 -SiteServer <CM01's full name> -Yes`: 61 reports to ConfigMgr_LAB/Layer8.
5. `Reports\Test\Test-Layer8ReportsRender.ps1 -SiteServer <CM01's full name>` with LAB\l8analyst (Justin types its password), then
   `Reports\Test\Test-Layer8ReportLinks.ps1 -SiteServer <CM01's full name>`. Expect 0 FAIL in both.
6. `Reports\Test\Invoke-Layer8Queries.ps1` against CM_LAB: 0 errors, each new query under 10 s.
7. Build the unbranded pack (`tools\New-ReportsPackUnbranded.ps1 -Public -SelfTest`), unzip it, deploy to Custom Reports, and render that folder with `-FolderName 'Custom Reports'`.
8. Report the PASS/FAIL counts and every FAIL line. Pictures for Justin: Exploited vulnerabilities, Users and devices, Software usage, and one Scan action plan page
   (lab names only). The old Asset Intelligence reports can't be compared: the lab is on 2609, which removed them.
