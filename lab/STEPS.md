# Lab run for feature/reports-sorting (1.8.1)

Run on DEV01, in Windows PowerShell 5.1. Lab site only. Nothing here changes next or master.
Branch: `origin/feature/reports-sorting` 5f27ff7, on next f878ff7 (1.8.0). It holds every current report, so it's safe to deploy.

Everything goes in `source\layer8-reports-sorting` (called W). CM01 is its full name. Report after each step; stop at the first FAIL that isn't explained here.

1. `git fetch`, then a detached worktree of `origin/feature/reports-sorting` in `W\repo`. Check it's at 5f27ff7. Don't switch the main clone.
   Write this branch's files to `W\lab` with `git show origin/feature/reports-sorting-lab:lab/<file>`: STEPS.md, Run-LabTests.ps1, Save-Pages.ps1, Test-Sort.ps1.
2. `W\repo\Reports\Build-Layer8Reports.ps1 -Check` (all 61 up to date), then `W\repo\Reports\Test\Test-Layer8ReportsLint.ps1 -SelfTest`: 215 PASS, 0 FAIL.
   This also proves the changed builder in Windows PowerShell 5.1: the cloud ran it in PowerShell 7.
3. `W\repo\tools\New-ReportsPackUnbranded.ps1 -Public -SelfTest` (0 FAIL, 60 reports), unzipped to `W\pack`. The zip still says 1.8.0: it's for this test only, never upload it.
4. Deploy both, each in a fresh PowerShell: `W\repo\Reports\Deploy-Layer8Reports.ps1 -SiteServer <CM01> -Yes` (61 reports to ConfigMgr_LAB/Layer8), then
   `Reports\Deploy-Reports.ps1 -SiteServer <CM01> -Yes` inside `W\pack` (60 reports to ConfigMgr_LAB/Custom Reports).
5. `W\lab\Test-Sort.ps1 -SiteServer <CM01> -Repo W\repo -OutDir W\results`, then the same with `-FolderName 'Custom Reports'`. No password needed.
   It sorts lists a click opened, and grouped tables, up and down, and checks the rows. Expect 11 PASS, 0 FAIL twice. Console cleanup or Virtual machines can be empty in the lab; the file says so.
   Right after: on CM01, read-only, `SELECT TOP (40) TimeStart, ItemPath, Source, TimeDataRetrieval FROM ReportServer.dbo.ExecutionLog3 ORDER BY TimeStart DESC`. Only the first render of each report may say Live.
6. Open a PowerShell 5.1 window that Justin can see on DEV01's screen, running
   `W\lab\Run-LabTests.ps1 -SiteServer <CM01> -Repo W\repo -PackRdl <the Rdl folder in W\pack> -OutDir W\results`. Save the line as `W\1 Run lab tests.cmd` too.
   It asks once for LAB\l8analyst's password, then runs six tests one at a time. Tell Justin it's waiting. Never ask for the password in the thread.
   Watch `W\results\lab-tests-summary.md` until DONE. Expect 0 FAIL in all six, no STOPPED, and more click PASSes than in 1.8.0 (the test now follows the numbers on group rows).
   "Who changed what" can be off by one when a change ages out of its days between two renders: run that report again with `-Report`.
7. While 6 waits for the password, not while it runs: `W\lab\Save-Pages.ps1 -SiteServer <CM01> -Repo W\repo -OutDir C:\Users\administrator\source\repos\layer8\Build\Shots\sorting`. Then look at the pictures:
   - `bar-1440-*` and `bar-1920-*`: one row of choices (Software usage has two), no label on two lines, no sideways scrolling, View Report in sight, no Only box.
   - `bar-1280-*`: say which wrap or scroll. Hardware lifecycle may scroll there.
   - `web-2` (Where devices are, online): a plain list with Place as a column, arrows on every header, "Back to the full report" and no gap above it.
   - `web-1`, `web-4`: groups with arrows on the headers that have a number; the numbers are links.
   - the PDFs: no blank pages, no page with one lone tile.
8. After 6 is done: `W\repo\Reports\Test\Invoke-Layer8Queries.ps1` against CM_LAB: 0 errors, each query under 10 s.

One render or click test at a time: two at once slow each other down.

## By eye, Justin, in the browser (five minutes)

1. Where devices are: click the number under **Online now**, then sort the list by Last active and by Place.
2. Fleet by model: click a header (the models reorder), then a number in a row (its devices open), then sort that list.
3. Hardware lifecycle and Software usage: the choices at the top.

## Report back

Every PASS/FAIL count, every FAIL line in full, the sort test files, the ExecutionLog3 answer, and what the pictures show. Pictures stay on DEV01.
The five `reports-*.png` are for the README, from Layer8 Dev only: look that no other computer or person is in them, but don't commit them until Justin typed it.
Don't change or commit code, don't push, and don't touch next or master: the cloud thread fixes what the lab finds.
Never open or picture a BitLocker recovery key or LAPS password.

## Second run: fdcbef3, after what the pictures showed

What changed since 5f27ff7: Hardware lifecycle lost its Quiet choice (always 30 days, a link with IdleDays still works), no report prints a last page with only the footer, the gap above "Back to the full report" is even, Users and devices has Show instead of Devices, and R20 counts lists at 128 pixels or more. Test-Sort.ps1 and Save-Pages.ps1 here have the two fixes you made.

A. Only if none of the six tests has started (the window still waits for the password): close that window, the one you opened, and no other. If a test is running or done, stop and say so: nothing gets deployed under a running test.
B. Fetch; put `W\repo` on fdcbef3; write the four lab files again.
C. Steps 2, 3 and 4 again. Lint is now 216 PASS, 0 FAIL.
D. Open the test window again (step 6) right away and say it's waiting. Until the password is typed, go on with E; when a test starts, finish E only after DONE.
E. Save-Pages.ps1 again. Look at: `bar-1440-Hardware lifecycle` and the same at 1366 if it's easy (one row, no scrolling from about 1420 up); Users and devices' labels; the gap above "Back to the full report" in Where devices are and Monitors; the Windows releases PDF on All Systems and on LAB00014 (no footer-only page), and the other PDFs.
   Then Test-Sort.ps1 for both folders. Console cleanup is empty in the lab, so its two FAILs are expected.
F. When the tests say DONE: step 8, then the full report.

## Third run: 7426787, the empty last page again

What changed since fdcbef3: Windows releases, BIOS versions and Hardware lifecycle show one line ("Devices: click a number above, or pick a list under Show at the top.") where the empty table was. Only those three reports differ.

A. Only if none of the six tests has started: close the waiting window you opened, and no other. If a test is running or done, stop and say so.
B. Fetch; put `W\repo` on 7426787. Build check, lint (216 PASS, 0 FAIL), pack self-test, unzip to `W\pack`, deploy both folders.
C. Windows releases PDF on All Systems and on LAB00014: no footer-only page. BIOS versions and Hardware lifecycle PDFs on All Systems: same. In the browser the line shows, and a click on a tile opens the list as before.
D. Open the password window again and say it waits. Nothing else is left before the tests; the sort tests and pictures of the second run stand.
E. When the tests say DONE: step 8, then the full report.
