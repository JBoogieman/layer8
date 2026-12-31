# Layer8 reports

Free SSRS reports for Configuration Manager, built only on the site database's own views, with ConfigMgr's role-based access. They install into your site's existing reporting services point, next to the built-in reports, in a folder called **Layer8**. Nothing is installed on the site database and nothing changes there. The Layer8 console extension works the same with or without them.

## Reports

| Report | What it shows | Tier |
|---|---|---|
| Dashboard | The page to open first: eight tiles (devices, client health, patched, Windows 11, BitLocker, waiting for a restart, low disk, not seen in 30 days), Windows builds, client status, hardware age, Windows 11 week by week, the devices to fix first, and a link to every other report. One query feeds the whole page. Click a tile, bar or device for the detail. | default (the Windows 11 trend needs hardware inventory history, which sites keep for 90 days by default) |
| Executive summary | One page for management: devices, client health, patched, Windows 11 and BitLocker against targets, devices not seen in 30 days, Windows builds and client status. Click a tile for the detail. | default (BitLocker shows "no data" until ConfigMgr BitLocker management or the Encryptable Volume inventory class has data) |
| Client health | Every client in a collection with its status and last contact times, worst first; filter to inactive, failing or not seen in 30 days. Click a name for its one-pager. | default |
| Device one-pager | Everything about one device: model, serial, Windows, users, client, firmware, TPM, BitLocker, disks, collections and programs. Click Programs, Collections, a person or one of the links under it for the full list. | default |
| Device details | One device's lists, one at a time: installed programs, programs it ran, updates missing, updates installed, app deployments, services, startup programs, collections, people who signed in. Opens from the Device one-pager; click a line for every other device with the same one. | default (programs it ran, updates installed, startup programs and stopped services need an inventory class ticked in Client Settings) |
| Software updates | How patched a collection is: patched percent, the updates missing on the most devices, and each device worst first with its last scan and pending restart. Says "no ConfigMgr update data" where updates come from WSUS alone or Intune. | default (needs ConfigMgr software updates) |
| Application deployments | Pick an application deployment to the collection: installed, in progress, failed, requirements not met, and each device's error in plain words for the common codes. | default |
| Installed software | Type part of a program name: its versions, the devices that have it, or the devices that don't. Blank lists the 200 programs on the most devices. | default |
| Users and devices | Primary users, last signed-in user and top console user per device, with model and serial. Type part of a user name to find their computers, or part of a device name, model or serial number to find a device; list the computers several people share, and the ones nobody is known to use. | default |
| BitLocker and TPM | BitLocker on the Windows drive (method, encryption state, policy compliance), TPM version and state, Secure Boot and firmware. Never shows recovery keys. | default for TPM and firmware; BitLocker needs ConfigMgr BitLocker management or the Encryptable Volume class |
| Windows releases | The Windows release each device runs against a target (by default the one Windows offers most of them): which are behind and why, from Windows' own upgrade check. By release, and by model family and generation. | default |
| Fleet by model | Devices by model family and generation: in use, unused (to reclaim) or not seen, with Windows release, RAM, C: free and BIOS. | default |
| Hardware lifecycle | Age by model family and generation, how many went quiet over the last few months and how fast that is per year, what likely replaced them, and a replacement forecast: how many devices reach your replacement age in each of the next four quarters, and the cost at a price you type. | default |
| BIOS versions | How many BIOS versions each model runs, how old the firmware is, and the devices behind the newest seen on their model. | default |
| Disk space | Free space on C:, which way it's heading from inventory history, and the devices low or running out. | default |
| Boot times and crashes | How long devices take to start, blue screens and other unexpected stops, by model and BIOS version. | extra: the Layer8 boot and crash collector ([Collector](Collector/README.md)) |
| Device hygiene | Records to clean up before other numbers can be trusted: no client, obsolete or decommissioned, a name or serial number on more than one record (across the site), inactive clients, no contact or no AD sign-in in 30 to 180 days. | default (the AD sign-in needs Active Directory System Discovery) |
| Pending restarts | Devices waiting for a restart, why (ConfigMgr, Windows Update, a file rename, a Windows feature) and how long Windows has been up. | default |
| Battery health | How much of its design capacity each laptop's battery still holds, how fast it's losing it and when it'll be worn at that rate; worn and watch batteries worst first with maker and serial for a replacement order; by model, the most worn first. | extra for wear figures: [Battery-Health.mof](#battery-wear) imported once in Client Settings (no collector); without it, lists the laptops |
| Restarts and uptime | How long each device has been up since Windows last started, and how many restarts hardware inventory saw in the last 90 days (a minimum: two restarts between inventory runs count as one), by status and model. ConfigMgr doesn't collect how long a boot takes by default; Boot times and crashes does, with the collector. | default |
| Microsoft 365 Apps | Office version and update channel per device, and the devices behind the newest build seen on their channel in the collection (no internet lookup). | default |
| Power and usage hours | Hours a day each device is on, in use and has its monitor on, and how many nights it stays on, from ConfigMgr power management; devices left on overnight and devices nobody uses. | default |
| Risky Windows features | Old or unsafe Windows features still on (SMB 1.0, PowerShell 2.0, Telnet and others), why each matters, and which devices. | default hardware inventory |
| Risky services | Services with a path without quotes, a program in a user folder, or a real account; which devices. | default hardware inventory |
| Key services off | Services that Windows, security and ConfigMgr need but are disabled, what stops working, and which devices. | default hardware inventory |
| Out of support | Windows, Office, SQL Server and ConfigMgr clients past or near the end of Microsoft support, with dates. | default hardware inventory |
| Software sprawl | Programs with many versions, on only a few devices, or new in the last 30 days. | default hardware inventory |
| Exploited vulnerabilities | Security flaws attackers are known to use (CISA's list) that are open on your devices: what to update, which flaws, and which devices, for Windows and 15 programs such as Chrome, Firefox and Acrobat. No scanner needed and nothing goes online: the list is inside the report, shows its date, and [a new one comes with each release](#exploited-vulnerabilities). | default |
| Browsers | Browsers installed, how far behind, which is the default and which people use. | default hardware inventory |
| Office add-ins | Office add-ins that crash, fail or load slowly, and where people open files with macros. | default hardware inventory |
| Windows apps | Store apps, the consumer ones many organisations remove, and which devices and people have them. | default hardware inventory |
| Failing apps | Every application deployment that fails in the collection, with the errors in plain words. | none |
| Startup programs | Programs that start with Windows, on how many devices and from where; type part of a name for the devices that have it. | extra: tick **AutoStart Software** in Default Client Settings > Hardware Inventory > Set Classes (no collector) |
| Software usage | Programs people run, and on how many devices each hasn't been run in 30 to 180 days (licences to take back); type a name for each device and person, or a person for what they run. Add how many licences you own, and a price, to see too few or to spare. | extra: tick **Recently Used Applications** in Default Client Settings > Hardware Inventory > Set Classes (no collector) |
| Disk health | Internal disks Windows reports as failing or in trouble, with model and serial number for the warranty claim, devices still on spinning disks, and trouble by disk model and firmware. Windows' own answer, not a prediction. | default |
| Driver problems | Parts Device Manager shows with a problem (no driver, can't start, stopped): by hardware ID and the models that have it, with what to try, then by device. | default |
| Failed client checks | Why clients are unhealthy: each daily client check that fails, on how many devices, the error, and which devices. | default |
| Client health trend | Active clients and clients passing their checks, day by day, for as long as the site keeps client status (31 days unless changed). | default |
| Update source | Devices whose Windows Update policy points at an update server (WSUS or ConfigMgr), and the ones that may be getting updates straight from Microsoft. Works on sites that patch with plain WSUS. | default |
| Update scan errors | Devices whose scan for ConfigMgr updates fails, grouped by error in plain words with what to try, and devices not scanned in 14 days. | default (needs ConfigMgr software updates) |
| Graphics drivers | The graphics driver on each card, the devices behind the newest seen on the same card in the collection (no internet lookup), drivers over 2 years old, and devices with no graphics driver. | default |
| Defender health | Microsoft Defender protection turned off, definitions over 7 days old, no scan in 30 days, or a threat that still needs something done. | default (needs Endpoint Protection turned on in Client Settings) |
| Memory and disk upgrades | Devices more memory or an SSD would speed up, by model with the sticks fitted now; pick 8, 16 or 32 GB as the least. | default |
| Hardware changes | Memory that went missing or was added, and disks removed, added or replaced, from hardware inventory's own history (90 days by default). | default |
| Extra computers | People who are the primary user of more than one computer, which one they use, and which they haven't signed in to for 14 to 90 days. | default (needs user device affinity) |
| Where devices are | Devices by boundary group, Active Directory site, subnet or OU, how many are online now, and active clients in no boundary group. | default (OUs need Active Directory System Discovery) |
| Virtual machines | Virtual machines by platform and host, with Windows, processors, memory, and the ones that went quiet. Only Hyper-V tells its machines their host. | default |
| Old user profiles | Profiles left on each device by people who haven't signed in there for 30 to 90 days, beside its free space on C:. Goes by console sign-ins; sizes aren't collected. | default |
| Update windows | Which maintenance windows decide when each device installs updates: none, all over, too short, or fine. | default |
| Slow collections | Whole site: how long each collection takes to update, incremental ones, and what to change. | default |
| Console cleanup | Whole site: empty collections, deployments to nobody, and applications, packages and task sequences deployed nowhere. Leads, not a list to delete. | default (run it as a full administrator) |
| Who changed what | Whole site: who created, changed, deployed or deleted what in ConfigMgr, from its audit messages. | default |
| Remote control sessions | Whole site: who used ConfigMgr remote control, from which computer, on which device, when, for how long, and which attempts failed. Remote Desktop and other tools aren't recorded. | default (needs a role that can read status messages) |
| Site health | Whole site: components with errors since midnight, site systems and their disk space, the site backup, and the most frequent errors in the last 7 days. | default (for people whose role can read the site) |
| Installed updates | Which Windows updates each device says it has, and how long since the last one; type a KB number to see who lists it. Works with WSUS alone or Intune too, because it asks Windows, not ConfigMgr's update data. | extra: tick **Quick Fix Engineering** in Default Client Settings > Hardware Inventory > Set Classes (no collector) |
| Stopped services | Services set to start with Windows that weren't running, by service and device. Shows the unusual ones by default: stopped here, but running on at least 80% of the devices that have the service. | extra: tick **State** under Services in Default Client Settings > Hardware Inventory > Set Classes (no collector) |
| Secure Boot certificates | Which devices have moved from Microsoft's 2011 Secure Boot certificates to the 2023 ones, which are waiting, which hit an error, and which have Secure Boot off, by model. | extra for the certificate status: [two steps on the site](#secure-boot-certificates) (no collector); without them, shows who has Secure Boot off |
| Shared folders | Folders shared from each device, whole drives first; Windows' own shares left out. Who may open a share isn't in inventory. | extra: tick **Shares** in Default Client Settings > Hardware Inventory > Set Classes (no collector) |
| Monitors | The monitors plugged into each device: maker, model, serial number and year made. | extra: [Monitors.mof](#monitors) imported once in Client Settings (no collector) |
| USB devices and printers | USB devices and printers, on how many devices, and which devices have USB storage plugged in; type part of a name to find anything else. | extra: tick **USB Device** and **Printer Device** in Default Client Settings > Hardware Inventory > Set Classes (no collector) |
| Windows activation | Whether Windows is activated, how it's licensed (KMS, MAK, OEM, retail) and when a time-limited activation runs out. Never shows any part of a product key. | extra: tick **SW Licensing Product** in the same list, [without its key properties](#windows-activation) (no collector) |
| Fleet at a glance | Valid client devices in a collection, active and inactive clients, Windows builds. | default |

![Executive summary](../docs/images/reports-executive-summary.png)

![Windows releases: devices by release against the target, and why the ones behind are behind](../docs/images/reports-windows-releases.png)

![Client health: every client with its status and last contact times, worst first](../docs/images/reports-client-health.png)

![Hardware lifecycle: age by model family and generation, how many went quiet, and what likely replaced them](../docs/images/reports-hardware-lifecycle.png)

Tier **default** works on any site. **extra** needs something a stock site doesn't collect, named in the report's entry: a class to tick in Client Settings, or the Layer8 collector.

Six of these came from the separate layer8-reports project, which they replace: installing these over it replaces its reports of the same names in the Layer8 folder.

## Click in

Anything blue and underlined opens the list behind it. A number opens the rows it counted, a device opens its one-pager, a person opens their devices, and a program, model, version, service or update opens the devices that have it.

- A click opens its list at the top of the page, and the heading says what you clicked and how many: "Devices: Behind (611)". **Back to the full report** above it brings the rest back. When the click opened another report, use the report server's back arrow.
- A zero has nothing behind it, so it isn't a link.
- Click a column's name to sort by it. A date shows its time when you point at it.
- **How to read this report**, under the title, opens what the words mean and where the data comes from.
- The boxes at the top of a report show what the click picked. Change them, or clear them, to widen the list again.
- A name in double quotes, such as `"Google Chrome"`, means exactly that name. Without quotes it's any part of the name.
- Lists of devices stop at 5,000 and say so. Pick a smaller collection for the rest.
- Nothing extra runs until you click, so the reports open as fast as before.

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

The report compares two things ConfigMgr already collects, the Windows build (heartbeat discovery) and program versions (hardware inventory), with the versions that fix each flaw on [CISA's list](https://www.cisa.gov/known-exploited-vulnerabilities-catalog). It isn't a vulnerability scanner:

- It names the products it checks, and says nothing about any other. Office, .NET and Defender are out because their public records don't give a version inventory can be compared with.
- It goes by the last heartbeat and inventory, so a device patched since then still shows.
- Windows releases that get no more fixes have their own number: there's no build that would close anything on them.
- Edge counts are at least: Google's records give Chrome's version only, so an Edge on the same major version as the fix isn't counted. A hotpatched Windows can look behind, because hotpatches have lower build numbers.
- The list has a date, and the report says so in capitals once it's more than 35 days old.

To refresh the list yourself, on a PC with internet and the whole repository: `.\tools\Update-ExploitedList.ps1`, then `.\Reports\Build-Layer8Reports.ps1`, then deploy.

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

## Battery wear

Battery health's figures (what each battery held new, what it holds now, charge cycles) come from three classes Windows' battery driver keeps in `root\wmi`, the same ones `powercfg /batteryreport` and the Health Dashboard's Battery worn tile read. ConfigMgr doesn't inventory them by default, and the stock Battery class (`Win32_Battery`) leaves its capacity figures empty on most laptops.

[Inventory/Battery-Health.mof](Inventory/Battery-Health.mof) adds them. In the console: **Administration > Client Settings > Default Client Settings > Hardware Inventory > Set Classes > Import** (only the default settings can import), pick the file, OK. To collect them from laptops only, untick the three Battery Health classes there and tick them in a custom client setting deployed to your laptops. Nothing runs on the devices: the inventory agent reads the classes like any other, and desktops and virtual machines report nothing. Figures arrive with each laptop's next hardware inventory (7 days by default); the trend fills in as history builds up (it needs two readings 30 days apart). To stop, untick the three Battery Health classes.

Until then the report lists your laptops, uses the stock class's figures where a laptop fills them in, and says why the rest have none.

## Secure Boot certificates

Windows keeps its own record of the move to the 2023 Secure Boot certificates in the registry (`HKLM\SYSTEM\CurrentControlSet\Control\SecureBoot\Servicing`). ConfigMgr's inventory reads WMI, so it takes two steps, both on the site and only once:

1. On the site server, copy `<ConfigMgr>\inboxes\clifiles.src\hinv\configuration.mof` somewhere safe. Then paste the whole of [Inventory/Secure-Boot-Certificates.configuration.mof](Inventory/Secure-Boot-Certificates.configuration.mof) into the original, between its "Added extensions start" and "Added extensions end" lines, and save. `dataldr.log` says "Successfully updated configuration.mof in the database" when the site has taken it.
2. In the console, import [Inventory/Secure-Boot-Certificates.mof](Inventory/Secure-Boot-Certificates.mof) in **Default Client Settings > Hardware Inventory > Set Classes > Import**.

Clients get both with their next policy, and the figures arrive with the next hardware inventory. Nothing is written to the devices' registry. To stop, untick **Secure Boot Servicing** and take the lines out of `configuration.mof`. If you'd rather not touch that file, skip both steps: the report still shows who has Secure Boot off.

## Monitors

[Inventory/Monitors.mof](Inventory/Monitors.mof) adds one class Windows' display driver keeps (`WmiMonitorID` in `root\wmi`), what each screen says about itself. Import it the same way as the battery classes. Nothing runs on the devices, and virtual machines report nothing. A laptop away from its desk lists only its own screen. To stop, untick **Monitor Details**.

## Windows activation

Tick **SW Licensing Product** with only these properties: ID, Name, Description, ApplicationID, LicenseStatus, GracePeriodRemaining and EvaluationEndDate. Leave **PartialProductKey**, **ProductKeyID** and **OfflineInstallationId** unticked: the report doesn't read them, and they have no business in the site database.

## Install

Download `Layer8-Reports-<version>.zip` from [Layer8's releases](https://github.com/JBoogieman/layer8/releases) and unzip it. Then, from any Windows computer that can reach your site (Windows PowerShell 5.1, nothing to install), as a ConfigMgr admin who may manage reports, in the unzipped folder:

```powershell
Get-ChildItem -Recurse | Unblock-File                                       # files from the internet are blocked until you do
.\Reports\Deploy-Layer8Reports.ps1 -SiteServer <your site server> -WhatIf   # shows what it would do
.\Reports\Deploy-Layer8Reports.ps1 -SiteServer <your site server>           # asks y/n, then uploads
```

It finds your reporting point and its `ConfigMgr_<site>` folder from the site, uploads the reports into `ConfigMgr_<site>/Layer8`, and points them at the site's own data source. Run it again after an update. `-Uninstall` removes only the reports it installed; other reports in the Layer8 folder stay.

Once they're deployed, the Layer8 console extension's **Layer8 > Reports** menu (on a device, its collection members, or a device collection) opens them in your browser, already on what you right-clicked. **All Layer8 reports...** opens the Layer8 folder in your report portal. Without the reports, the menu says how to get them.

## How fast

Every report's queries are timed on a made-up 25,000-device site before a release: each takes under 10 seconds there, most under 2. At 100,000 devices the slowest are Boot times and crashes (with the collector on most devices) and Installed software's device list for a word as broad as "Microsoft", which returns every match on every device; type a product name instead.

## Use the queries in SSMS

Every dataset is a plain `.sql` file in `Queries`. Paste the `DECLARE` line from its header, then the file, and run it against your site database. A file with a `--#include` line shares a part with other reports (model names, the Windows release list): `.\Reports\Show-Layer8Query.ps1 <file> -Copy` puts the whole query, `DECLARE` line included, on the clipboard. `'disabled'` in that line turns role-based filtering off; it's for SSMS only.

## For contributors

`STYLE.md` has the rules. `Build-Layer8Reports.ps1` builds the reports from `Definitions` and `Queries`; `Test\Test-Layer8ReportsLint.ps1 -SelfTest` must pass before a commit.
