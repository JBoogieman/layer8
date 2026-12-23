# Layer8 tour

What Layer8 looks like in the ConfigMgr console. The screenshots are from a lab site (ConfigMgr 2509, later 2609; two Windows 11 clients and the site server). Everything here is on a right-click menu or the ribbon; there's no separate app to open.

## Right-click menus

Right-click a device collection, **Layer8**: **Health Dashboard** first, then **Status** (read-only checks), **Client Cycles**, **Fix** (changes something on the devices) and **Power and Users**, each alphabetical inside, and [**Reports**](#reports). Each action runs on every device in the collection. Below them are the AD Cleanup Report, Add Devices from a List, Collect Client Logs, Copy Member Names, Error Lookup and Remove Devices from a List, then Layer8 Settings.

![A device collection's context menu, Layer8 open: Health Dashboard, then Status, Client Cycles, Fix and Power and Users, then AD Cleanup Report, Add Devices from a List, Collect Client Logs, Copy Member Names, Error Lookup, Remove Devices from a List and Layer8 Settings](images/tour/collection-menu.png)

Right-click a device, **Layer8**: **Health Dashboard** first, then everything else in submenus by what each action does. **Status** is read-only checks, **Client Cycles** the eight cycles admins run by hand, **Fix** whatever changes something on the device (repairs, policy, the client cache, installs, scans), then **Power and Users**, **Security** (read-only: BitLocker key, LAPS password, Windows Security) and **Remote Tools** (Continuous Ping and the remote consoles, then the device's files, logs and drivers, then the management consoles), and [**Reports**](#reports). Below them are Copy Device Info, Copy Names, Error Lookup and System Information, and Layer8 Settings. Status, Client Cycles and Fix are alphabetical, and offer the same items on a device and a collection. For a device that hasn't picked up policy, the descriptions give the order: the Machine Policy cycle first, then Fix > Full Machine Policy Refresh, then Fix > Reset Policy. Add Selected Items to Existing Device Collections is in the console's own **Add Selected Items** menu.

![A device's context menu, Layer8 open: Health Dashboard, then Status, Client Cycles, Fix, Power and Users, Security and Remote Tools, then Copy Device Info, Copy Names, Error Lookup, System Information and Layer8 Settings](images/tour/device-menu.png)

## Health Dashboard

Right-click a device collection, **Health Dashboard** (or select devices, **Layer8** > **Health Dashboard**): one live pass over every device. The tiles fill in as devices answer. Click one to show just those devices; click it again, or **Devices**, for all of them. Hover over a tile for its rule. On Missing updates and Not scanning, **Why?** runs Why Isn't It Patched? on the devices the tile shows, without asking, since it only reads. The grid sorts on any column, filters as you type, and Copy and Export take what's shown. Double-click a device for System Information. Right-click selected devices to check them again, or to run a client action on them: the console's own (policy and inventory cycles, update scans and installs, Send Message, restarts, client health and repair, Defender quick scan, Find Software, Warranty), with the same questions before anything that changes a device and the same progress window. The check itself only reads.

**Free Up Space** (1.5) is the Low disk tile's fix, on the workstations it shows. Tick what to free: user profiles nobody has signed out of in 90 days (Layer8 Settings), the client cache, or both. Layer8 first reads what each device would lose, then asks once, naming every profile on every device; on more than one device you type the count too. A profile goes the Windows way (the same delete as System Properties > User Profiles), so its files are gone for good. Never deleted: anyone signed in or a profile in use, Windows' own profiles, the built-in Administrator, one whose last sign-out can't be read, or anything on a server. The age is the last sign-out Windows records, not the profile's "last used" date, which Windows updates touch on every profile. Each row then says how much C: gained ("Freed 6.2 GB"), which profiles went, and any Windows refused.

Each full run on a collection is kept for your Windows account (in `%LOCALAPPDATA%\Layer8\Dashboard`, one small file per collection), so the next run shows what changed: the **Since last run** column says what's new and what's gone on each device, the **Changed** tile counts those devices, and once a run ends each tile shows how its count moved ("+1"), with the last run's count in its hover text. Check Again on a few devices, and a run stopped early, aren't kept. Selected devices, rather than a collection, aren't compared.

| Tile | Counts a device when |
|---|---|
| Offline | it doesn't answer: ports 135 and 445 closed, or WMI's RPC server unreachable. Its row says when ConfigMgr last heard from it ("Offline, last seen 6h ago") and shows what ConfigMgr last had on it in grey; hover it for where each value came from |
| Changed | its issues aren't the ones the collection's last full run found, or it wasn't in that run |
| Restart pending | ConfigMgr, Windows servicing or Windows Update is waiting on a restart |
| Low disk | C: has less than 10 GB free |
| Disk health | a physical disk says it's failing: Windows' Storage health is Warning or Unhealthy (the Disk health column says which disk and why), or its SMART data predicts a failure |
| BitLocker off | C: isn't protected: BitLocker off, or protection suspended |
| Defender | antivirus or real-time protection is off, or the signatures are more than 7 days old (not counted when Defender is passive behind another antivirus) |
| Blue screen | Windows wrote a crash dump in the last 14 days (read from the minidump folder; the column shows when, and the stop code) |
| Missing updates | the client reports deployed updates as missing |
| Not scanning | the client's last software update scan finished 14 days ago or more, or it has never finished one (the Update scan column shows how long ago; not counted where client settings turn software updates off) |
| Windows behind | a workstation on a Windows build older than 26100 (24H2) by default; the Windows column shows each device's version and build, servers included, but servers aren't counted |
| Client | there's no ConfigMgr client, its service (CcmExec) isn't running, or it's in provisioning mode |
| Not reporting | the site hasn't had a policy request from its client in 7 days or more (read from the site, so it counts offline devices too) |
| Long uptime | it's been up 14 days or more |
| Battery worn | a battery holds less than 60% of the charge it was built to hold (the Battery column shows each device's share; devices without one say None and aren't counted) |
| Couldn't check | it answered but couldn't be checked (access denied, a WMI error), or one check couldn't be read; the Issues column says which |

![Health Dashboard on All Systems: tiles counting offline, BitLocker off and client problems over one row per device](images/tour/health-dashboard.png)

## AD Cleanup Report

Right-click a device collection, **Layer8** > **AD Cleanup Report**: your domain's computer objects beside the site's device records, whichever collection you start from. The tiles work like the dashboard's: click one to show just those computers, hover for its rule. Only the Fix button changes anything, and only in AD; no device is contacted.

| Tile | A computer goes here when |
|---|---|
| Not in AD | the site has a record of it from this domain, but its computer object is gone (the site keeps a record until Delete Aged Discovery Data removes it) |
| Disabled | its computer object is disabled |
| Stale | AD hasn't seen it in 90 days (its last logon or password change), and no client has reported in that time either |
| AD unused | its client still reports, but AD hasn't seen the computer's account in 90 days: a broken trust relationship, or a computer renamed or joined again under another account |
| Client silent | AD has seen it in 90 days, but its client hasn't reported in 90 |
| No client | AD has seen it in 90 days, and the site has no record of it or no client on it |
| Not checked | a record from another domain or a workgroup, or one two computer objects could be; the Notes column says which |

A record matches its computer object by SID, which survives a rename. A record without one matches by name, and only when exactly one object could be it, as LAPS Password and BitLocker Recovery Key pick an object. AD writes a computer's last logon only every 9 to 14 days, so Last seen in AD is the latest of its last logon, its last password change (every 30 days) and when it was made. **Workstations only** leaves servers and domain controllers out, since many have no client on purpose. The number of days is on Layer8 Settings' AD Cleanup Report page. The grid sorts on any column, filters as you type, and Copy and Export take what's shown.

**Fixing from the tiles.** Stale and Disabled have a Fix button: select the rows, and it counts the ones it could run on.

| Fix | On | What it does, and how it's undone |
|---|---|---|
| Disable | Stale | the computer can't sign in to the domain; Enable undoes it |
| Enable | Disabled | the computer can sign in again; Disable undoes it |
| Move to OU | Stale, Disabled | moves the objects to an OU you pick (every OU and the computers container, never the Domain Controllers OU); moving them back undoes it, and the log keeps where each one was |
| Delete | Stale, Disabled | deletes the objects with everything under them, at most 50 a run; the question says whether the AD Recycle Bin can restore them or AD keeps only a tombstone |

Before it asks, a fix reads each object again by SID from the domain controller the report used, and leaves out any whose tile has changed since. The question names what it leaves out and why, and which domain controller and account make the change. More than one object, and any delete, has you type the count. It never touches a domain controller, the console's own computer or a server with a site system role. Move and Delete leave out objects protected from accidental deletion, and Delete leaves out objects with BitLocker recovery keys in AD: with the Recycle Bin off, a delete would lose them. When AD refuses one, the summary says why in words (no permission, an object with that name already in the OU), and the report reads again. The OU Move to OU offers first is the last one a move used, or one typed on the settings page.

## One row per device

Every client action opens a window like these, with one answer per device: done, offline, blocked, or why it failed. Copy Results pastes into Excel, Export saves a file, and Run Again on Failed retries only the devices that didn't work.

**Quick Status**: who's signed in, uptime, free space on C:, IP address and client version. Online Status, BitLocker Status, Defender Status and Client Info answer in sortable columns the same way.

**Online Status**: whether each device answers, and if Layer8 can't use it, why not. It checks DNS both ways, ping, the ports Layer8 uses (135 for WMI, 445 for C$ and logs, 3389, 5985 and 2701 for the remote tools), whether WMI lets you in, and whether C$ opens, and **What to fix** says the first thing blocking in plain words: a firewall rule group to turn on, an account that isn't a local administrator, or a stale DNS record that sends the name to another computer (it checks the computer that answers is the one you asked for). It only reads. The ports and rule groups are listed in [INSTALL.md](INSTALL.md#firewall-ports).

![Quick Status for a collection: two devices online, one with LAB\Administrator signed in, with uptime, free space, IP address and client version](images/tour/quick-status.png)

**Recent Sign-ins**: who was on each device lately, not just who's on it now. It shows the last person seen and how they came in (at the keyboard, or over Remote Desktop and from which address), and everyone else. It also says how far back the device's logs reach, and where the answer came from. It reads the device's own logs, and changes nothing. A device whose firewall blocks its event log service from the console gets its Security log's last 14 days over WMI instead, which takes longer. Days active counts calendar days in the console's time zone, so for a device in another time zone, activity near midnight can count on the day before or after. An offline device gets the site's record instead, labelled as the site's: it only knows the last name typed at the keyboard's sign-in box, as of the device's last heartbeat.

**Warranty**: each device's manufacturer, model and serial from the site's hardware inventory, so offline devices answer too. Open Vendor Page opens the selected devices' warranty pages at Dell or Lenovo; HP's page can't take a serial in its address, so it opens HP's lookup with the serials on the clipboard. Copy Serials is for a vendor's bulk lookup. A VM or a machine whose firmware has no real serial says so instead. Nothing is sent anywhere: the browser opens the vendor's own page.

**Why Isn't It Patched?**: one verdict per device on why its software updates aren't installed, with the reason, the evidence and the menu item to use next. It asks what an admin would, in this order: can the device be reached, is there a client and is its service running, are software updates turned on, has it scanned lately, is it waiting for a restart, does its scan agree with Windows, did an install fail, is it waiting for a maintenance window or for content, is an install in progress, is a deadline past or still ahead, is the deployment available only, or is the update not deployed at all. The first that applies is the verdict, and Why lists the others. Missing counts the deployed updates the device needs and the ones nothing deploys; superseded or expired updates that nothing deploys are left out and counted. Deadlines are in the device's own time. Only real maintenance windows count, not Software Center's business hours. It only reads: no scan, install or restart. An offline device gets the site's last report instead: the verdict says Can't reach, Why gives the site's best reason as of the device's last policy request, and the last scan is unknown, because the site's provider doesn't keep it.

**Install Application** on a collection or several devices: Software Center for all of them at once. Pick an application or task sequence from the site's deployments (Available or Required; ticked by default, only the ones whose collection has any of these devices, with how many it reaches), and it installs or runs now on each device, one row per device: already installed, not deployed to it, started, or failed with the error's meaning. It uses the same calls as Install in Software Center and doesn't change the deployment, so its re-run rules, maintenance windows and content still apply. Task sequences run only where they're deployed Available and someone is signed in (the client only starts an Available task sequence for a signed-in user, as Software Center does); a Required one runs on the client's own schedule. It asks first, and with more than one device you type the count. A task sequence with a step that can wipe a device (Apply Operating System, Format and Partition Disk, Apply Windows Settings, Apply Data Image or Upgrade Operating System) asks for its name typed under a red warning, and never runs on the site's servers or the console's own computer. User-targeted apps install from the user's own Software Center, and the row says so.

**Restart Computer** restarts in 5 minutes, or at a time you pick up to 14 days ahead, with the message the signed-in user sees 5 minutes before. The time is yours: each device gets a one-time task with the moment in UTC, so a device in another time zone restarts at the same moment, and the row shows the time on its clock too. A device that's off at that time isn't restarted later. **Cancel Restart** removes a scheduled restart and stops a countdown that's running.

**Check Pending Restart**: whether each device is waiting on a restart, and everything behind it. Reasons names every source: ConfigMgr, Windows servicing, Windows Update, a computer rename, a domain join and pending file renames (file renames alone often just mean an installer left something behind, so they show as "File renames only" and don't count on the dashboard). Type says whether ConfigMgr wants a soft or a hard restart, Deadline when it will restart the device on its own (in the device's time, and "countdown running" once the final countdown has started), and Waiting on which updates and apps asked for it. Up, Signed in and Next window say how long it's been and what a restart would interrupt. It only reads. An offline device gets the site's last-known answer instead, labelled as the site's: the same flags as the console's own Pending Restart column, without a deadline or the rest.

![Check Pending Restart for a collection: no restart pending on either device](images/tour/check-pending-restart.png)

## One device

**System Information**: one window instead of remoting in. Reading changes nothing on the device; the exceptions are Uninstall on the Programs tab, End Process on the Processes tab and Delete on the Profiles tab, and each asks first.

![System Information for a device, Overview tab: model, BIOS, Windows version and build, uptime, last restart, processor, memory, free space, IP address, battery and client version](images/tour/system-information-overview.png)

The other tabs (programs, updates, services, startup, processes, drivers, profiles, sign-ins, events, local administrators, client settings, registry) work the same way: sort, filter as you type, copy or export what's shown. On Programs, select a Windows Installer program and click **Uninstall...** to remove it quietly; Layer8 asks first, waits for msiexec, and puts the result in the status line.

**Processes** lists what's running with its user, memory, a one-second CPU sample, start time and command line. **End Process...** ends the selected ones after asking. It won't end Windows' core processes or the ConfigMgr client (CcmExec, which has Restart SMS Agent Host Service), and it checks each process is still the one you saw, since Windows reuses process IDs.

**Profiles** lists each user profile with **Last sign-out** (when Windows last unloaded it, the date Free Up Space goes by) beside Windows' own Last used, which Windows updates touch on every profile. **Delete...** removes the selected profiles the Windows way after asking, with the same never-list as Free Up Space: nothing in use, Windows' own, the built-in Administrator, one used inside Layer8 Settings' days (90), or on a server. Their files are gone for good.

**Startup** lists what runs on its own: scheduled tasks (what each runs, when, as whom, when it last ran and how that went, and when it runs next) and the programs Windows starts at sign-in (the Run keys and Startup folders). Windows' own 150-odd tasks are hidden until you tick **Show Windows' own**. Layer8's own scheduled restart shows here as \Layer8\Restart.

**Events** lists errors and warnings from the System and Application logs, newest first, for the last 24 hours, 3 days or 7 days. **Critical only** narrows it to what "why did it crash" needs: Windows' Critical events, unexpected shutdowns, blue screens and disk errors. Times are the device's clock; hover a row for yours and the whole message, and Copy takes the whole message too. When the device's firewall blocks the event log service, it reads over WMI instead, slower and up to 500 events a log, and says so.

**Client Settings** shows what the ConfigMgr client actually got, one row per setting (policy polling, restart countdown, update scans, inventory schedules, cache size, remote control, BITS and more), and **From**: the client setting that won it. That's the custom device setting with the lowest priority number that's deployed to one of the device's collections and configures that area, otherwise Default Client Settings. When a setting changed on the site after the client last asked for policy, the status line says so: run Machine Policy to bring it in. Device settings only. On a device without the client, such as the site server, it says so instead.

**Registry** browses the device's registry, read-only. Type or paste a key (regedit's paths work), or pick one from **Jump to** (Uninstall, Run, Policies, the ConfigMgr client); double-click a key to open it, **Up** to go back. **Find...** searches key names, value names and text below the current key, up to 5 levels and 2,000 keys so it answers in seconds. Nothing on the tab can change the registry.

![System Information, Programs tab: installed programs with version, publisher and install date](images/tour/system-information-programs.png)

**Windows Security**: Microsoft Defender, Windows Firewall and BitLocker, as the device reports them. Quick Scan starts a Defender quick scan.

![Windows Security for a device, Defender tab: mode, real-time and tamper protection, signature age, last scans, threats and Defender for Endpoint onboarding](images/tour/windows-security-defender.png)

Firewall: each profile as Windows applies it, Group Policy included, and the network it's in use on.

![Windows Security, Firewall tab: Domain, Private and Public profiles on, blocking inbound, with the Domain profile in use on the Ethernet connection](images/tour/windows-security-firewall.png)

BitLocker: each drive's protection, encryption, method and kinds of key protector, never a recovery password. Suspend pauses protection on the Windows drive for 1 to 15 restarts (for a BIOS update, say), and Resume turns it back on. This lab device isn't encrypted, so there's nothing to suspend.

![Windows Security, BitLocker tab: drive C:, protection off, not encrypted, with Suspend and Resume buttons](images/tour/windows-security-bitlocker.png)

**LAPS Password**: from Active Directory (Windows LAPS, encrypted or not, and legacy LAPS). The password stays hidden until you tick Show. Expire Now has the device change it at its next LAPS check.

![LAPS Password for a device: the account, a hidden password, when it changed and expires, and that it's stored as Windows LAPS, encrypted](images/tour/laps-password.png)

**Install Application**: the apps deployed to the device and where each one stands, with the meaning of any error code. Install starts the selected one now, like Software Center. Task Sequence... opens the picker below for this one device, to run a task sequence deployed to it.

![Install Application for a device: three deployed apps, one failed with error 1603 (0x643), fatal error during installation](images/tour/install-application.png)

**Error Lookup**: paste a code as hex, decimal or negative and see what it means, from ConfigMgr's error catalog and Windows'.

![Error Lookup: 0x87D00324 means the application was not detected after installation completed](images/tour/error-lookup.png)

## Deployments

Monitoring > Deployments, right-click an application or package deployment, **Layer8**. For a software update, baseline or task sequence deployment, use the Deployments tab of its software update group (or update), baseline or task sequence: the console doesn't offer an extension's menu on those rows in Monitoring. Retry Failed Devices re-runs the deployment on every device in error. Copy Failed Devices copies them with their error codes, ready to paste into Excel. Delete removes the deployment.

**Deployment Status** lists every device of the deployment and where it stands: Success (Compliant for updates and baselines), In progress, Error with the code and what it means, Requirements not met, Non-compliant (baselines) and Unknown (no status yet), with the last status time and, for a user deployment, the user. Tiles count each state; click one to see just those devices. Filter, sort, Copy and Export (CSV) as everywhere else. On the Error tile, **Retry Failed** is Retry Failed Devices, with its question. It works for applications, software updates and update groups, baselines, packages and task sequences. The numbers are the site's summarized status, so the window says when the site last summarized the deployment.

**Why Isn't It Installed?** (application deployments) is Why Isn't It Patched?'s twin: one verdict per device, the first that fits, in this order: Can't reach, No client (or the client service stopped, or provisioning mode), No policy yet, Requirements not met, Waiting on a dependency, Content, Waiting (a maintenance window, or a deadline still ahead), Install failed (with the error's meaning; 0x87D00324 says to check the detection rule), In progress or Restart pending, Overdue, not started, Available only, Installed. Why names the menu item to use next. It asks the devices that aren't installed, or all of them with a tick, and is also the **Why?** button in Deployment Status. An offline device gets the site's last report, labelled as the site's; so does every device of a user deployment, because only machine-targeted apps can be read remotely. It only reads: nothing is installed or evaluated.

Monitoring > Distribution Status: **Redistribute Failed Content** and **Copy Failed Distribution Points**.

![A deployment's context menu, Layer8 open: Retry Failed Devices, Copy Failed Devices, Re-evaluate Non-compliant Devices, Error Lookup, Layer8 Settings](images/tour/deployment-menu.png)

![Copy Failed Devices: copied 2 devices in error, both 1603 (0x643), fatal error during installation](images/tour/copy-failed-devices.png)

## Reports

The [Layer8 reports](../Reports/README.md) are optional and installed apart from the console extension. Once they're on your report server, **Layer8** > **Reports** opens them in your browser, already on what you right-clicked and with your own role-based access. Without them, or with an older set, the menu says what to download.

- **On a collection:** **Dashboard** first (it links to every report for the collection and the site), then Executive summary, Client health, Software updates, Pending restarts, Application deployments, Installed software, Windows releases and Battery health. **All Layer8 reports...** opens the folder in your report portal.
- **On a device:** **Device one-pager**, everything about it on one page, and **Device details**, its programs, updates, app deployments, services, startup programs, collections and sign-ins, one list at a time.

Anything blue and underlined in a report opens the list behind it.

![The Executive summary report: tiles for client health, patched, Windows 11 and BitLocker against their targets, devices not seen in 30 days, and charts of Windows builds and client status](images/reports-executive-summary.png)

## Collections

**Add Devices from a List**: paste names, one per line, and Search says which ones ConfigMgr doesn't have. OK adds the rest. Remove Devices from a List works the same way.

![Add Devices from a List: three names pasted, two found, PC-0042 isn't in ConfigMgr](images/tour/add-resources-list.png)

**Collection Evaluation Statistics** (Layer8 on the Device Collections ribbon): the last incremental evaluation, read from colleval.log on the site server, and how long each collection took.

![Collection Evaluation Statistics: evaluation start and end, time taken, and the time for each collection](images/tour/collection-evaluation-statistics.png)

## Elsewhere in the console

- **Quick Deployment:** deploy to several collections at once.
- **Task Sequence Export to XML.**
- **Clean Software Update Groups** and **Remove Retired Content.**
- **Incremental Collections:** lists the collections that use incremental updates, and turns them off on the ones you pick.
- **Show Messages** and extra device properties tabs (update compliance, client health, collection membership) on a device.

## Driver packages

Software Library > Driver Packages, **Layer8** on the ribbon: the Driver Package Importer and the Dell, HP and Lenovo driver packs. The Driver Grabber (a device's Remote Tools) copies the drivers off a device. A pack's download (0.5 to 2 GB) is deleted once its drivers are in the source folder; a pack that fails keeps its download, so trying again doesn't download it again.

![The Layer8 ribbon menu on Driver Packages: Driver Package Importer, Dell Driver Pack, HP Driver Pack, Lenovo Driver Pack](images/tour/driver-packages-menu.png)

**Lenovo Driver Pack**: Lenovo's packs for the Windows release you pick. The models your site has come ticked, packs you already have say Downloaded, and each download is checked against Lenovo's signed catalog. Dell's takes both Dell's .cab packs and the .exe packs most current Dell models get: an .exe runs only after it matches the hash in Dell's signed catalog and carries Dell's signature, and it has to leave drivers behind to count as imported.

![Lenovo Driver Pack: Lenovo's packs for Windows 11 25H2, one already downloaded and one ticked to download](images/tour/lenovo-driver-pack.png)

## Settings

**Layer8 Settings** (on the Layer8 menus): how many devices to contact at once, when to ask before a big run, the quick check that each device answers, and the log level. A second page sets the Health Dashboard's low disk, long uptime, not reporting, blue screen, not scanning, Windows behind and battery worn tiles, and how long a profile goes unused before Free Up Space offers to delete it, and a third the AD Cleanup Report's number of days and the OU its Move to OU offers first. They're saved for your Windows account. **Export** and **Import** on the General page put every page's settings in one file, so a team's consoles can match; your log level stays your own, and Import asks first and says what it changed.

![Layer8 Settings: 32 devices at once, ask before more than 100, check that each device answers within 2 seconds, log level Info](images/tour/layer8-settings.png)
