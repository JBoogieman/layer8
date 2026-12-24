# {PackName} {Version}

{Count} SQL Server Reporting Services reports for Configuration Manager. They read the site's own data through
the same role-based views the built-in reports use, so each person sees only the devices and collections their
ConfigMgr security scopes allow. Nothing is installed on the site database. Default hardware inventory is enough
for most of them; "Inventory to switch on" below lists the ones that need a class ticked or a file imported once.

## Install

From any machine that can reach the site, in **Windows PowerShell 5.1** (not PowerShell 7), as an admin who can
manage reports on the reporting services point (Full Administrator can):

```powershell
cd <where you unzipped this>
.\Reports\Deploy-Reports.ps1 -SiteServer <site server> -WhatIf   # shows the plan, changes nothing
.\Reports\Deploy-Reports.ps1 -SiteServer <site server>           # asks y/n, then uploads
```

The script finds the site code, the reporting services point and the site's shared data source by itself,
creates `ConfigMgr_<site>/{FolderName}`, uploads the reports and points each at the site's data source. Run it
again after an update; it replaces the reports in place. `-FolderName <name>` puts them in another folder.
Log: `%TEMP%\{LogName}`.

It never touches the site database, the built-in reports, other folders or permissions. The folder inherits
ConfigMgr's report roles.

Open them in the console under **Monitoring > Reporting > Reports > {FolderName}**, or in the report portal.

## Remove

```powershell
.\Reports\Deploy-Reports.ps1 -SiteServer <site server> -Uninstall
```

Removes only these reports, and the folder if nothing else is in it.

## Check the timings first (optional)

Runs every report query against the site database with your own Windows sign-in and writes only query names,
row counts and timings (no device names or other data) to `Reports\Tools\Results`:

```powershell
.\Reports\Tools\Test-QueryTimings.ps1 -SqlServer <site SQL server> -Database CM_<site>
```

Read-only: every query is a single SELECT.

## Battery wear (optional, for Battery health)

Windows keeps each battery's design capacity, today's full charge and cycle count in three classes that
ConfigMgr doesn't inventory by default. `Reports\Inventory\Battery-Health.mof` adds them: in the console, open
**Administration > Client Settings > Default Client Settings > Hardware Inventory > Set Classes > Import** (only
the default settings can import), pick the file and OK. To collect from laptops only, untick the three Battery
Health classes there and tick them in a custom client setting deployed to your laptops. Nothing runs on the devices; the
inventory agent reads the classes like any other. Figures arrive with each laptop's next hardware inventory (7
days by default). Until then Battery health lists your laptops and says why it has no figure. To stop, untick
the three Battery Health classes.

## Inventory to switch on (optional)

A report whose class is off says so instead of failing. Tick these once in **Administration > Client Settings >
Default Client Settings > Hardware Inventory > Set Classes**; the data arrives with each device's next hardware
inventory. Nothing runs on the devices.

| Report | Tick or import |
|---|---|
| Startup programs | AutoStart Software |
| Software usage | Recently Used Applications |
| Installed updates | Quick Fix Engineering |
| Stopped services | State, under Services |
| Shared folders | Shares |
| USB devices and printers | USB Device and Printer Device |
| Windows activation | SW Licensing Product, with only ID, Name, Description, ApplicationID, LicenseStatus, GracePeriodRemaining and EvaluationEndDate. Leave PartialProductKey, ProductKeyID and OfflineInstallationId unticked |
| Monitors | Import `Reports\Inventory\Monitors.mof` |
| Secure Boot certificates | Two steps. Without them it still shows who has Secure Boot off |

For Secure Boot certificates: on the site server, copy `<ConfigMgr>\inboxes\clifiles.src\hinv\configuration.mof`
somewhere safe, then paste the whole of `Reports\Inventory\Secure-Boot-Certificates.configuration.mof` into the
original between its "Added extensions start" and "Added extensions end" lines. Then import
`Reports\Inventory\Secure-Boot-Certificates.mof` in Set Classes. To stop, untick the class and take the lines out.

## If you used the Asset Intelligence reports

ConfigMgr 2609 removed its 67 Asset Intelligence reports. These do the same jobs:

| Removed | Use instead |
|---|---|
| Hardware 01A, computers in a collection | Fleet by model, Device one-pager |
| Hardware 03A, 03B, 05A, primary and console users | Users and devices; Device details > People who signed in |
| Hardware 04A, computers several people share | Users and devices, Devices: Shared by several people |
| Hardware 06A, no console user known | Users and devices, Devices: No console user known |
| Hardware 07A to 07D, USB devices | USB devices and printers (tick the class) |
| Hardware 08A, not ready for an upgrade | Windows releases, Memory and disk upgrades (for Windows) |
| Hardware 09A, search for computers | Users and devices: type a person, or part of a device name, model or serial number |
| Hardware 10A, 10B, what changed | Hardware changes (memory and disks only) |
| Licence 02A to 04B, activation and expiry | Windows activation (Windows, not Office) |
| Licence 15A, 15B, licences owned against installed | Software usage: type the program and how many licences you own |
| Lifecycle 01A to 05A, products and support dates | Out of support |
| Software 01A, 02D, 02E, 06A, 06B, installed software | Installed software, Device details |
| Software 04A to 04C, starts with Windows | Startup programs (tick the class) |
| Software 07A to 07C, 09A, 09B, recently and rarely used | Software usage, Device details (tick the class) |
| Software 08A to 08C, who used it | Software usage: type a program, or a person (tick the class) |

Nothing replaces these: the volume licence ledger (Licence 01A to 01D, 14A, 14B: Microsoft ended its import), KMS servers
(05A), processor counts (06A, 06B), software families and categories (Software 02A to 02C, 03A: the catalog behind them no
longer updates), browser helper objects (05A to 05C: Internet Explorer), custom labels (10A to 12A) and software ID tags
(14A to 14C).

## Exploited vulnerabilities

Compares each device's Windows build and program versions with the versions that fix the flaws attackers are known to
use (CISA's list, which is inside the report; nothing goes online). It isn't a vulnerability scanner: it names the
products it checks and says nothing about any other. The report shows the list's date and says so in capitals once it's
over 35 days old; the newer version of this pack has the newer list. A device patched since its last inventory still
shows, Edge counts are at least, and a hotpatched Windows can look behind.

## Scan action plan

`New-ScanPlan.ps1` turns the CSV your security team exports from Tenable (Vulnerability Management, Nessus or Security
Center) into a plan. A script, not a report, because the scan isn't in the site database. It's read-only: it changes
nothing on the site and sends nothing anywhere.

```powershell
.\Reports\New-ScanPlan.ps1 -Csv C:\Scans\weekly.csv -SiteServer <your site server>
```

What you get, in **Documents\Scan plans**, a folder per run:

- **Scan action plan.html**: one line per fix, worst first. Ten "Google Chrome < x" findings are one fix. Known exploited
  flaws past their date come first.
- **plan.csv** and **devices.csv**: the same for Excel, with every device's answer.
- **Device lists**: the device names for each step, one per line, to paste wherever you add devices from a list.

| Action | Means |
|---|---|
| Deploy | The site has an application, package or update that's new enough, and these devices aren't targeted (or it's only Available) |
| Retry | It's deployed and fails; the plan has the error codes |
| Wait | Deployed and not installed yet, or installed and waiting for inventory |
| Package it | The site has nothing that new; it names the newest it has |
| Look | A copy in somebody's own profile, or one inventory doesn't show |
| Windows update, Office update | Comes with the monthly updates |
| Replace it | No longer supported, so no fix is coming |
| Setting | A registry, protocol or certificate finding; it needs a person |
| Can't reach | Not in ConfigMgr, no client, or a client that stopped reporting |
| Looks fixed | Inventory already has the fixed version: ask for a rescan |

**Every week:** give `-Csv` the folder the file lands in. It takes the newest, shows what's new, still open and gone since
the last one, and says so when the file is over 8 days old. Add `-InstallTask` to have it run by itself; it asks first,
and runs as you while you're signed in.

**If it can't tell which column has the device's name**, it lists the columns it found; name the right one with
`-HostColumn`. Devices are matched by name, so a scan that only has IP addresses comes out as Can't reach.

**What it can't know:** a version is only as fresh as the device's last hardware inventory. For packages and updates it
says the site has one, not who got it. A program it has no rule for is matched by the name in the finding; the rules are
in `ScanPlan\scan-rules.json`, and you can add your own.

**Keep it private.** The scan and the plan list every weak spot of every device. Don't put them in a ticket, a chat or a
shared folder everybody can read.

## The reports

{Reports}

Times: inventory times are the site server's local time; status and health times are converted from UTC to the
report server's time zone. Each report says which.

## Run a query in SSMS

`.\Reports\Show-Query.ps1 .\Reports\Queries\<Report>\<Dataset>.sql -Copy` puts a query on the clipboard with a
test line at the top (`@UserSIDs = 'disabled'` means no role-based filter, which only works in SSMS).
