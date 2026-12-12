# Layer8 reports

Free SSRS reports for Configuration Manager, built only on the site database's own views, with ConfigMgr's role-based access. They install into your site's existing reporting services point, next to the built-in reports, in a folder called **Layer8**. Nothing is installed on the site database and nothing changes there. The Layer8 console extension works the same with or without them.

## Reports

| Report | What it shows | Tier |
|---|---|---|
| Fleet at a glance | Valid client devices in a collection, active and inactive clients, Windows builds | default |

Tier **default** works on any site. **extra** needs something a stock site doesn't collect, named in the report's entry.

## Install

From any Windows computer that can reach your site (Windows PowerShell 5.1, nothing to install), as a ConfigMgr admin who may manage reports:

```powershell
.\Reports\Deploy-Layer8Reports.ps1 -SiteServer <your site server> -WhatIf   # shows what it would do
.\Reports\Deploy-Layer8Reports.ps1 -SiteServer <your site server>           # asks y/n, then uploads
```

It finds your reporting point and its `ConfigMgr_<site>` folder from the site, uploads the reports into `ConfigMgr_<site>/Layer8`, and points them at the site's own data source. Run it again after an update. `-Uninstall` removes only the reports it installed; other reports in the Layer8 folder stay.

## Use the queries in SSMS

Every dataset is a plain `.sql` file in `Queries`. Paste the `DECLARE` line from its header, then the file, and run it against your site database. `'disabled'` in that line turns role-based filtering off; it's for SSMS only.

## For contributors

`STYLE.md` has the rules. `Build-Layer8Reports.ps1` builds the reports from `Definitions` and `Queries`; `Test\Test-Layer8ReportsLint.ps1 -SelfTest` must pass before a commit.
