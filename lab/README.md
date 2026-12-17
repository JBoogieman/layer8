# Unbranded reports pack lab launchers (DEV01)

Copy this folder to C:\Users\administrator\source\layer8-unbranded. The layer8 repo on DEV01 must be on
feature/reports-unbranded. Run them in order; 9 undoes 3.

1. Build unbranded pack: builds and checks the zip (report in Build\Release\<version>\ConfigMgr-Reports-<version>-check.md), unpacks it to pack\.
2. Deploy pack (WhatIf): the plan, nothing changes.
3. Deploy pack: uploads 13 reports to ConfigMgr_LAB/Custom Reports. Layer8's folder isn't touched.
4. Render test pack: the render and role-based access test against Custom Reports (asks for l8analyst's password).
5. Time queries from pack: the pack's own timing script on CM_LAB, the same run as at work.
9. Uninstall pack: removes the 13 reports and the empty folder.
