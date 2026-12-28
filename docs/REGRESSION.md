# Layer8 regression run

Every test build re-runs the old tests, not only the new one: everything in [STATUS.md](STATUS.md)'s tested table that the change could touch, and a Health Dashboard run on All Systems every time. This is that list. `tools\Test-Layer8Regression.ps1` checks what doesn't need the console (the build, the menus' layout, the security scans of the code and the scripts, the cab, the installed copy, Customize-Layer8Cab.ps1, Error Lookup's text, the signature checks, what each device should show on the dashboard, the tile each computer gets on the AD Cleanup Report, and what Online Status, Quick Status, Client Info, Check Pending Restart, BitLocker Status, Defender Status, List Missing Updates, Why Isn't It Patched? and Recent Sign-ins answer on each device, run in 32-bit PowerShell as the console runs them); the steps below are the rest.

Written for the lab STATUS.md describes: a site server, the client the console runs on, a second client, the Layer8 Dev collection, and the test data from `tools\New-Layer8LabTestData.ps1`.

**Changes something** marks a step that changes a device, the site or Active Directory. Never screenshot or copy a BitLocker recovery key or a LAPS password, here or anywhere.

## Every build

1. Build the test build and install it in the console ([INSTALL.md](INSTALL.md)): bump the fourth number in `SharedAssemblyInfo.cs`, run `tools\Build-Layer8Msi.ps1`, then `tools\Build-Layer8Extension.ps1` with your signing certificate, and import, approve and install the cab. Installing restarts the console, so step 4's run is the first one after a restart: the case the step timing row is about.
2. Run the script:

   ```powershell
   .\tools\Test-Layer8Regression.ps1
   ```

   - Every FAIL is understood before going on.
   - Its **Security** section lists the build's security analyzer findings and the scripts' scan: each is fixed, or suppressed on its one member with a justification, before the commit.
   - Its **Changes** section names the sections below that this change touches: the files changed since the last commit that changed STATUS.md, matched against each section's Files line.
   - Its **Devices** section says what the dashboard should show on All Systems.
   - Its last line is the command for step 5.
3. Run the sections the change touches, and any others you know it touches.
4. Run the Health Dashboard on All Systems, with Layer8 Settings at their defaults, as the last dashboard run:
   - [ ] It finishes in seconds and skips the placeholder records by name.
   - [ ] The tiles, and each device's Issues, are what the script's Devices section lists.
   - [ ] The Windows, Client, BitLocker, Blue screen and C: free columns read what the script lists. Up and Policy request move on with the clock.

   `tools\Test-Layer8Console.ps1` can run this step, and section R's, in the console that's open: it presses what you'd click, reads each window as text through UI Automation and compares it with the script's report. Run it in 32-bit PowerShell between the script's two runs, hands off the keyboard and mouse. It never changes anything; with `-WithFixes` it runs R's fix steps too, and stops at each Yes, typed count and Move to OU list for you.
5. Run the script again with the time the first run printed:

   ```powershell
   .\tools\Test-Layer8Regression.ps1 -Since '2026-11-20 19:25:00'
   ```

   It checks the console loaded this build, every error, warning and slow step Layer8 logged since then, the last dashboard run on All Systems against its own reading of the devices, and Layer8 Settings back at their defaults.
6. Record the results in STATUS.md before the commit. Each run's report is in `Build\Regression`.

## When the change touches it

### A. Health Dashboard

Files: `Layer8.Device/HealthDashboard.cs`, `Layer8.Device/HealthCheck.cs`, `Layer8.Device/HealthRun.cs`, `Layer8.Device/Tile.cs`, `Layer8/ListViewSorter.cs`, `Layer8/FilterTextBox.cs`, `Layer8.Device/WindowsSecurity.cs`, `Extensions/Actions/*/Layer8Devices.xml`, `Extensions/Actions/*/Layer8Collections.xml`

- [ ] **Layer8 Dev:** both clients checked in a few seconds. BitLocker reads as BitLocker Status reads it ("Suspended (encrypted)" when not protected but fully encrypted, "Off" when fully decrypted).
- [ ] **All Systems:** the placeholders are left out of the grid and the Devices count (1.5), and the line above the grid ends "(left out 4 placeholder records)". The site server shows Client "Not installed" (its management point runs CcmExec without a client), BitLocker "Not available" and not counted, and Updates "No client".
- [ ] **Devices selected under Devices** (the Layer8 menu): the same checks for just those.
- [ ] **Tiles:**
  - Clicking a tile filters the grid, and it works with the filter box: BitLocker off and the second client's name give one row.
  - Devices shows them all again.
  - Each tile shows its rule on hover.
- [ ] **Sorting:** C: free sorts by size both ways. Policy request sorts newest or oldest first. Issues, most first, puts devices with issues first.
- [ ] **Policy request:** matches the times the console's Devices view shows, and stays blank for the site server.
- [ ] **An offline client** (shut down DEV02 first, and note when):
  - Status reads "Offline, last seen ...", matching when it went down, and the row is grey.
  - Signed in, Restart, Client and Windows show ConfigMgr's last values. C: free shows the last hardware inventory's value and its age. Up, BitLocker, Defender, Blue screen and the update columns stay blank.
  - Hovering the row gives the offline reason, when ConfigMgr last heard from it, and where each grey value came from. The hardware inventory time matches when the last Hardware Inventory Cycle ran on it.
  - The tiles count it under Offline only: no Low disk or Restart from the grey values.
- [ ] **Blue screen:** a dump inside the window shows its time and stop code, as the script lists it.
- [ ] **Windows:** reads version and build ("26H2, 26300.x"), and the site server "Server 2025, 26100.x".
- [ ] **Update scan:** reads how long ago each client's last software update scan finished, as the script lists it, and "No client" for the site server. It sorts oldest or newest first.
- [ ] **Since last run:** change a threshold so one device gains an issue (Not scanning set between the two clients' last scans), and run the dashboard again in a new window.
  - The Changed tile counts that device, and its Since last run cell says "New: <issue>".
  - That tile shows "+1" beside its count once the run ends, and its hover text gives the last run's count and time.
  - The status line says how many changed since the run at what time.
  - Refresh straight after shows nothing changed. Set the threshold back, and the next run says "Gone: <issue>" and "-1".
  - Check Again on one device logs what changed but isn't kept. With no earlier run of a collection, Changed's hover text says so.
- [ ] **Double-click a row:** System Information opens with the same uptime, free space and client version.
- [ ] **Check Again:** re-checks just the selected device.
- [ ] **Export:** writes the shown rows in their sort order, UTF-8 with a byte order mark.
- [ ] **Client Actions from the right-click menu:**
  - Machine Policy Retrieval and Evaluation Cycle on the console's computer completes.
  - Client Info on both clients, with the second one switched off, answers for one, reports the other offline, and offers Run Again on Failed.
  - Restart Computer opens its dialog (In 5 minutes chosen, the message filled in, At offering 10 PM tonight with its UTC beside it); Cancel runs nothing. OK with In 5 minutes asks the console menu's question ("Restart <name> in 5 minutes?"), and No runs nothing. At a time in the past or more than 14 days ahead says so in red and stays open.
  - Find Software asks for its search first.
  - With only a placeholder record selected, Client Actions is greyed out.
- [ ] **The Fix button:**
  - It shows on Not scanning, Client, Restart pending, BitLocker off, Defender and Not reporting, and not on the other tiles or on Devices.
  - Its count is the devices the grid shows (the tile and the filter box) less those left out, and hovering it says which were left out and why. It's greyed out while a check runs, except Windows Security.
  - **All Systems, Client tile:** the site server is left out as "no client". With nothing left to run on, clicking says why instead of asking.
  - **All Systems, Restart pending tile**, if the site server is on it: it's left out as "server".
- [ ] **Changes something: a fix that asks** (Not scanning or Not reporting, whichever has a client on it; or Client with DEV02's name in the filter box):
  - It asks once, naming the action, the count and who was left out, even below Layer8 Settings' Confirm above. Client's menu offers Run Client Health Check and Repair Client, and Repair asks its own question.
  - No runs nothing, and the log says "canceled at the question".
  - Yes runs it in the progress window. Afterwards those devices are selected, and the status line starts "Ran <action> on <device> at <time>: give it time, then right-click and Check Again".
- [ ] **Changes something: Restart pending** (DEV02 set up with a pending restart by the launcher):
  - The console's own computer, if it's on the tile, is left out as "this computer (the console's)", with no extra question.
  - DEV02 alone (its name in the filter box): Restart Computer's own question, plus whether someone is signed in. No restarts nothing.
  - Yes restarts DEV02 after the 5-minute warning. Cancel Restart from the right-click menu stops it inside those 5 minutes.
  - Two or more devices: after Yes it asks for the count, and anything else says "nothing was restarted". More than 50 says to narrow the grid first (code review only: the lab has no 50 devices).
- [ ] **Windows Security:**
  - On BitLocker off or Defender, with two devices shown and none selected, the Fix button says to pick one. With one selected, or only one shown, Windows Security opens for it without asking.
  - Right-click > Windows Security... opens it for the selected device, and is greyed out with two selected.
- [ ] **Why? (1.4.0):** on Missing updates and Not scanning, a **Why? (n)** button sits beside Fix (on Missing updates, where Fix is). It runs Why Isn't It Patched? on the devices the tile shows, straight away with no question, and is off while a check runs. It's gone on the other tiles, and the status line moves over for it. Right-click > Client Actions has Why Isn't It Patched? too, after List Missing Updates.
- [ ] **The log:** the script's `-Since` run passes each tile fix: the right action for its tile (Why Isn't It Patched? on the two update tiles), and a restart on 50 devices at most and never on a server or the console's own computer.
- [ ] **Changes something:** with the second client switched off, Offline counts it and its Issues cell says Offline. Hovering the row shows the full offline reason.
- [ ] **Step timing:** with Layer8 Settings > General > Log level at Debug, every check on every device logs its time. The script's `-Since` run lists any step over 10 seconds, which is logged at any level.

### B. Layer8 Settings

Files: `Layer8/Layer8Settings.cs`, `Layer8/OptionsControl*`, `Layer8/HealthDashboardOptionsControl.cs`, `Layer8/ADCleanupOptionsControl.cs`, `Layer8/ReportsOptionsControl.cs`, `Extensions/Forms/Layer8Settings.xml`, `Extensions/Actions/*/Layer8Devices.xml`, `Extensions/Actions/*/Layer8Collections.xml`

Open it from a collection's Client Actions menu. Every change below is set back afterwards; the script's `-Since` run warns about one left changed.

- [ ] **Open Log Folder** (General): Explorer opens Layer8's log folder.

- [ ] **Tabs:** General, Health Dashboard, AD Cleanup Report and Reports. Health Dashboard shows the defaults (10 GB, 14 days, 7 days, 14 days, 14 days, build 26100), AD Cleanup Report shows 90 days, and Apply lights up after a change.
- [ ] **Long uptime:** set below the console's computer's uptime, the next dashboard counts that computer under Long uptime and not the second client. The page shows the new number when opened again. Set back to 14, the tile goes back to 0.
- [ ] **Not reporting:** 3 saves and shows 3 when opened again. Set back to 7.
- [ ] **Blue screens:** 30 saves, and the tile's hover text says "in the last 30 days". Set back to 14.
- [ ] **Not scanning:** set to a number of days between the two clients' last scans (the script's Update scan column), and the next dashboard counts only the client that scanned longer ago. The tile's hover text shows the number. Set back to 14.
- [ ] **Windows build:** one revision above the clients' build gives Windows behind on both clients, and the site server isn't counted. Set back to 26100.
- [ ] **A build of "26300.":** the console's red mark appears beside the box. OK gives the console's own error with the help text and keeps the page open, not "The given key was not present in the dictionary".
- [ ] **The log:** each save is logged with its values. The script's `-Since` run lists the "settings saved" lines.
- [ ] **General:** a change is picked up by the next run without restarting the console.
- [ ] **Export and Import (1.4.0):** General > Export saves `Layer8 Settings.xml` with every page's settings and no log level. Change Long uptime to 20 and apply, then Import that file: it asks first, lists LongUptimeDays "20 to 14" and the rest "already", and after closing and reopening Layer8 Settings the Health Dashboard page shows 14. With a change on General not yet applied, Export says to apply first. The script's Library section checks the file itself every build (a round trip changes nothing, a bad value and an unknown name are left alone, a DTD is refused).

### C. Client actions and client tools

Files: `Layer8.Device/ClientActions.cs`, `Layer8.Device/RestartReader.cs`, `Layer8.Device/RestartSchedule.cs`, `Layer8.Device/ClientActionProgressBar.cs`, `Layer8.Device/ResultClientHealthControl*`, `Layer8.Device/ResultSoftwareUpdatesControl*`, `Layer8.Device/ResultSUComplianceControl*`, `Extensions/Actions/*/Layer8Devices.xml`, `Extensions/Actions/*/Layer8Collections.xml`

- [ ] **Evaluation cycles:** Machine Policy and App Deployment Evaluation fire on both clients.
- [ ] **List Missing Updates on a client that has scanned:** lists the deployed and the needed updates, not "No update scan yet". An update its scan calls missing that a deployment targets is "Deployed, missing", even when the client's own list leaves it out (DEV01's KB5132061 since 1.2.0.40).
- [ ] **Tools on both clients:** Quick Status, Find Software, List Missing Updates, Check Pending Restart, policy and Group Policy refresh, Client Health Check, Client Info, BitLocker Status and Defender Status all complete. On the site server they say "No ConfigMgr client found".
- [ ] **Against the script:** Client Info's version, Check Pending Restart and List Missing Updates agree with the script's Client, Restart and Updates columns. An up-to-date client says "No missing updates".
- [ ] **Find Software:** finds the 64-bit Teams Meeting Add-in on the second client.
- [ ] **Changes something:** Defender Quick Scan starts a scan.
- [ ] **Changes something:** Repair Client on the second client. ccmrepair.log ends "Repair complete" after several minutes.
- [ ] **Changes something:** Restart, then Cancel Restart, on the second client. It doesn't reboot, and its uptime keeps counting.
- [ ] **Changes something: a scheduled restart (1.5).** Restart Computer on the second client, At 10 minutes from now: the question names the time and UTC, the row says "Restart at <time> your time", and `\Layer8\Restart` is in the second client's Task Scheduler with that moment (Task Scheduler shows it on the device's clock, with "Synchronize across time zones" ticked). Cancel Restart then says "Removed the <time> restart", and the task is gone. Then schedule it again 10 minutes out, signed in on the second client, and let it run: the message pops up on the signed-in user's screen (msg.exe, since Windows 11's own warning from session 0 didn't show on DEV02 on Dec 6), and the device restarts 5 minutes later. The task removes itself within the hour after.
- [ ] **Changes something:** Restart SMS Agent Host Service on the second client.
- [ ] **Changes something (a device), for the release checks: a stopped client service (1.4.0).** Stop DEV02's client service from an elevated prompt (`sc.exe \\DEV02 stop CcmExec`), then Check Pending Restart and List Missing Updates on DEV02: both fail with "Its ConfigMgr client service (SMS Agent Host) is stopped..." and point at Fix > Restart SMS Agent Host Service, not "UnauthorizedAccessException" or "WMI error: Generic failure". The script's Tools section expects that text while the service is down. Start it again with that menu item.
- [ ] **Check Pending Restart's columns (1.5):** on Layer8 Dev, one row per device with Pending, Reasons, Type, Deadline (device time), Waiting on, Up, Signed in, Next window and Source; each sorts, and Copy Results and Export carry them. A device with only pending file renames says "File renames only", not Yes. The script's Tools section checks the same columns against its own read of every source.
- [ ] **Check Pending Restart offline (1.5):** with DEV02 off, it answers from the site: Source "Site as of ...", Pending and Reasons from the site's flags (the console's own Pending Restart column), and the device-only columns blank.
- [ ] **Changes something (the site and a device): Check Pending Restart's deadline (1.4.0, settled in 1.5).** A required test app that exits 3010, deployed to DEV02 alone with a deadline (the pending restart thread's lab launchers set it up and take it down). Sign in on DEV02 first: with nobody signed in, the client restarts it as soon as the app installs, with no countdown. Once DEV02 is waiting on the restart: Check Pending Restart shows Type Soft, Waiting on "Layer8 Restart Test", and a Deadline that matches the end of Software Center's countdown on DEV02 (the client's own countdown, 90 minutes in the lab's client settings, after the app's deadline), with "countdown running". The script's Tools section checks the same. Take the deployment down afterwards.
- [ ] **A second admin account, not run as administrator:** Machine Policy on the console's own computer warns that it needs Run as administrator, not "Access denied" with a stack trace. On a two-client collection, the other client completes.

### D. Collection runs, Online Status and Quick Status columns

Files: `Layer8.Device/DeviceProgressDialog*`, `Layer8.Device/DeviceColumns.cs`, `Layer8.Device/Reachability.cs`, `Layer8/ListViewSorter.cs`, `Layer8.Device/RemoteTools.cs`, `Layer8.Device/Device.cs`, `Extensions/Actions/*/Layer8Collections.xml`

- [ ] **A client tool on All Systems and on Layer8 Dev:** the four placeholder records are skipped by name and counted as Skipped.
- [ ] **Online Status:** on both clients and the site server it reads what the script's Online line says, then What to fix. The site server: "ping blocked, port 445 answers". The script's Tools section checks DNS, WMI, Files (C$), Remote Desktop, PowerShell, Remote Control and What to fix against its own read of each port, the WMI sign-in and C$.
- [ ] **Changes something:** with the second client switched off, Online Status says "Offline: no ping reply and no port answers (<address>). It's off, asleep or off this network" with its last online time, and Quick Status says "ports 135 and 445 don't answer".
- [ ] **WMI blocked:** with its WMI firewall rules off, the second client reads "Online, but WMI is blocked (RPC server unavailable)" in the other tools, and Online Status's What to fix names the 'Windows Management Instrumentation (WMI)' rules (WMI column Blocked or Port 135 closed). That's a firewall change, so it's yours to make and undo.
- [ ] **Columns on the other status tools (1.4.0):** Online Status (Answered, Ping (ms), IP address, and since 1.5 DNS, WMI, Files (C$), Remote Desktop, PowerShell, Remote Control, What to fix), BitLocker Status (C: protection, Conversion), Defender Status (Antivirus, Real-time, Signatures (days), Signatures updated, Quick scan (days ago), Mode) and Client Info (Site, Management point, Client, Client ID) on All Systems. Each column sorts (Ping and the day counts as numbers, Signatures updated as a date, Client as a version, C: protection with Not protected first), and Export writes them. The script checks each tool's whole answer (the log line) as before, and that the columns are there.
- [ ] **Quick Status on All Systems:**
  - The Signed in, Up, C: free, C: size, IP address and Client columns are all there.
  - C: free sorts as sizes, not as text, and Up sorts both ways with blanks last. Ties go by name, and there's one sort arrow at a time.
  - Export writes every column in the sorted order.

### E. Remote tools and Send Message

Files: `Layer8.Device/RemoteTools.cs`, `Layer8.Device/InputPrompt.cs`, `Extensions/Actions/*/Layer8Devices.xml`

- [ ] **Both clients:** Continuous Ping, Browse C$, Browse ccmcache, Client Logs (the folder, and Collect Client Logs' zip), Client Log in CMTrace, Computer Management, Event Viewer (the client's logs, not the console's) and Services.
- [ ] **Remote Desktop:** to the console's own computer.
- [ ] **Remote Assistance and PowerShell Session:** they start. Their UAC prompt and the session itself are still on STATUS.md's untested list.
- [ ] **Send Message, nobody signed in:** to the second client it says "Nobody signed in; not sent".
- [ ] **Changes something:** Send Message to the console's computer says "Sent to <account>", and the pop-up shows.
- [ ] **A 258-character message:** refused with the 255 limit, and the prompt keeps the text.
- [ ] **A message starting with / or @ (1.5):** refused with the reason (msg.exe would read it as an option or a file name), and the prompt keeps the text.

### F. Copy and export

Files: `Layer8.Device/Device.cs`, `Extensions/Actions/*/Layer8Devices.xml`, `Extensions/Actions/*/Layer8Collections.xml`

- [ ] **Copy Names, Copy Device Info, Copy Results and Export:** on a client, they give what the window shows.
- [ ] **Copy Member Names:** on All Systems, the same.

### G. BitLocker Recovery Key and LAPS Password

Files: `Layer8.Device/BitLockerKeys.cs`, `Layer8.Device/LAPSDialog.cs`, `Extensions/Actions/*/Layer8Devices.xml`

Check that the fields are there. Don't copy or screenshot a real key or password; the lab's fake key (111111-222222-...) is the only one to copy.

- [ ] **No keys:** BitLocker Recovery Key on a device with none says so.
- [ ] **The fake key:** with the lab script's fake key (adding it **changes Active Directory**), the key is found, and the Key ID filter finds it by 4C415938.
- [ ] **Hidden until asked for:** the fake key's password shows as dots in eight groups of six; ticking Show passwords shows the digits, and unticking hides them again.
- [ ] **Copying a secret:** Copy Password on the fake key. The dialog says it's copied and clears in 45 seconds; Win+V (clipboard history) doesn't list it; pasting into Notepad straight away gives the password, and 45 seconds later gives nothing. LAPS Password's Copy uses the same code: check only that it says it's copied, without pasting a real password anywhere.
- [ ] **LAPS Password:** on the second client it decrypts and shows the account, when the password changed and when it expires.
- [ ] **Changes something** (Active Directory, and the client's password): Expire Now. The dialog says the expiry is set, and Layer8's Group Policy Update on the client has it set a new password straight away.

### H. Install Application

Files: `Layer8.Device/ApplicationInstall.cs`, `Layer8.Device/AppInstallMany.cs`, `Extensions/Actions/*/Layer8Devices.xml`, `Extensions/Actions/*/Layer8Collections.xml`

- [ ] **Changes something:** Install Application on both clients installs Layer8 Test App, which reaches Installed.
- [ ] **The failing app:** it shows 1603 (0x643) in the list, and again under it when selected.
- [ ] **Changes something** (the site): with 15 apps deployed to the second client (`New-Layer8LabTestData.ps1 -LongList`), the window opens and settles.
  - Maximize, restore, and resizing bigger and smaller leave no horizontal scrollbar.
  - Selecting the failed app shows its 1603 in the status line.
  - Refresh reloads.

On many devices (since 1.5; the script's InstallMany section reads the same deployments, which reach the test device, and the app and task sequence on it, without installing or running anything). The lab has a harmless task sequence, Layer8 Test TS (one Run Command Line step, `cmd.exe /c exit 0`), deployed **Available** to Layer8 Dev.

- [ ] **The picker:** Install Application on a collection lists application and task sequence deployments with Type, Purpose, Deployed to and Reaches; the tick hides the ones that reach none of its devices, the filter box narrows by name or collection, and picking one says what it will do on how many devices.
- [ ] **Changes something:** on the lab collection, install Layer8 Test App. The question names the app and the devices, then asks for the count typed; a wrong count runs nothing. The second client's row says Installed or Install started; a device where it's already installed says so, and one it isn't deployed to says Not deployed.
- [ ] **Changes something:** with someone signed in to the second client (RDP is enough), run Layer8 Test TS on it (select it with one other device). Its row says Started (the task sequence is running) or Ran: Succeeded, exit code 0; execmgr.log and smsts.log on it show the run. A device it isn't deployed to, or without a client, says so.
- [ ] **One device:** Install Application on the second client alone, Task Sequence...: the picker opens for that one device; running Layer8 Test TS asks the plain question with no typed count.
- [ ] **Nobody signed in:** with nobody signed in to the second client, run Layer8 Test TS on it again. The row says nobody is signed in, and execmgr.log shows no new run: the client only starts an Available task sequence for a signed-in user (1.4.0.74 showed FileNotFoundException there). The client SDK's CCM_Program doesn't answer with nobody signed in, so Layer8 finds the task sequence in the machine policy.
- [ ] **A Required task sequence** (if the lab has one): Run stays off and the status line says the client runs it on its own schedule.
- [ ] **A wiping task sequence:** a task sequence with an Apply Operating System step (disabled, and deployed Available to an empty collection, or untick the box to see it) asks for its name typed under a red warning; Run stays off until the name matches. Cancel there: nothing runs.
- [ ] **Offline:** a device that's off says Offline in its row.

### I. Client cache

Files: `Layer8.Device/ClientCache.cs`, `Layer8.Device/ResultCacheControl*`, `Layer8/ListViewSorter.cs`, `Extensions/Forms/Layer8DeviceCache.xml`

- [ ] **Changes something:** Clear Client Cache on both clients. On the second client it frees the test app's content.
- [ ] **Client Cache Settings** (Fix): opens and cancels.
- [ ] **Client Cache Settings on a collection:** on Layer8 Dev it asks for a size in MB and says to use Layer8 > Fix > Clear Client Cache to empty caches. Enter 10240: the question names the 2 devices in Layer8 Dev. No runs nothing.
- [ ] **Changes something: Client Cache delete** on the second client: delete one item. It goes from the list and from `C:\Windows\ccmcache`, and Layer8.log has no "didn't delete" line. Clear Client Cache's result never says "left alone" on a healthy client.
- [ ] **Client Cache sorting** (issue #3): Size sorts by size both ways (3 KB below 8 MB below 670 MB, whatever the decimal separator), and Last Used by date, not by day of the month. The arrow follows the sorted column.
- [ ] **Device tabs sort by value (1.5):** on a device's properties, Maintenance Windows' Upcoming list sorts by date (not weekday name) and shows each window's next start in one format, "None ahead" for a one-off in the past; Software Updates sorts Article ID as numbers; Software Update Compliance, Collections, Client Health and Driver Compliance sort on a header click, with the arrow.

### J. Deployments: Status, Why Isn't It Installed?, Retry, Copy Failed, Delete, Redistribute

Files: `Layer8.Device/DeploymentRetry.cs`, `Layer8.Device/DeploymentStatus.cs`, `Layer8.Device/AppDiagnosis.cs`, `Layer8.Device/ContentRedistribute.cs`, `Layer8.Device/ErrorCodes.cs`, `Extensions/Actions/d1621955-*/*` (Monitoring > Deployments, apps and packages), `Extensions/Actions/*/Layer8MonitoringDeploymentsRetry.xml` (the Deployments tabs: 172d85e7 task sequences, 16d43bdd baselines, aa1cf6ab update groups, eaf4069d updates), `Extensions/Actions/14214306-*/*`, `Extensions/Actions/*/Layer8*Msg.xml`

The test data comes from `tools\New-Layer8LabTestData.ps1`. Retry uses summarized status, so run Summarization first.

The script's Deployments section checks the site's classes and columns, Why Isn't It Installed?'s rules, each deployment's rows against the console's counts, and Why Isn't It Installed? on each device of the app deployments (and offline). These steps are what it can't see.

- [ ] **Deployment Status (1.5)** on Layer8 Fail App: the tiles' counts match the console's own Deployment Status for it; the Error tile shows the clients in Error with 1603 (0x643) and its meaning; the status line says "As of" the site's last summarization. Export opens in Excel with the same rows. Retry Failed on the Error tile asks first; No runs nothing.
- [ ] **Deployment Status on the other kinds (1.5):** a software update deployment (Compliant, Unknown), a baseline (Non-compliant names the CI), a package or task sequence. Each opens with rows, or says the site has none.
- [ ] **Why Isn't It Installed? (1.5)** on Layer8 Fail App: the question offers the devices that aren't installed (tick for all); the client in Error says Install failed with 1603's meaning and AppEnforce.log; a client where it's installed says Installed. With the second client switched off: Can't reach, with the site's last word. The Why? button in Deployment Status runs it on the selected rows.
- [ ] **Menus (1.5):** in Monitoring > Deployments, an app deployment's Layer8 menu (just above Refresh) has Deployment Status and Why Isn't It Installed?; on a package deployment Why, Retry and Copy Failed are greyed out. Update, baseline and task sequence rows there have no Layer8 menu (the console doesn't load one there). On the Deployments tab of Layer8 Test TS: Deployment Status, Error Lookup, Layer8 Settings. Of Layer8 Test Baseline: Deployment Status, Retry Failed, Copy Failed, Re-evaluate Non-compliant. Of the 2026-11 Cumulative Update's software update group, and of the update itself: Deployment Status, Retry Failed, Copy Failed. Deployment Status from each opens the same window as from Monitoring. The script's Menus section checks each copy, and its Deployments section that an update tab's row finds its deployment.
- [ ] **Copy Failed Devices:** on Layer8 Fail App it groups devices by error code ("2 x 1603 (0x643): Fatal error during installation", one per client in Error).
- [ ] **Changes something:** Retry Failed Devices on the Required and the Available app deployment, with a client in Error.
- [ ] **Changes something** (the site): Monitoring > Deployments > Delete on a throwaway app deployment.
- [ ] **Changes something** (the site): Redistribute Failed Content on Layer8 Broken Package. It stays in Error, because its source share doesn't exist.
- [ ] **Icons:** right-click an app deployment in Monitoring > Deployments, then a package in Monitoring > Distribution Status > Content Status, > Layer8: every item has its own icon, and the Layer8 menu itself has the L8 plate (section U has the rest of the menus).

### K. Collection membership

Files: `Layer8/AddResourcesListDialog*`, `Layer8/RemoveResourcesListDialog*`, `Extensions/Forms/Layer8AddResourcesListDialog.xml`, `Extensions/Forms/Layer8RemoveResourcesListDialog.xml`, `Extensions/Actions/*/Layer8DevicesCollections.xml`, `Extensions/Actions/*/Layer8Collections.xml`

- [ ] **Changes something** (a test collection's members): Add Devices from a List with names pasted with blanks, duplicates, padding and made-up names adds each real name once. Remove Devices from a List does the same in reverse.

### L. System Information

Files: `Layer8.Device/SystemInfo.cs`, `Layer8.Device/ProcessReader.cs`, `Layer8.Device/RegistryBrowser.cs`, `Layer8.Device/StartupReader.cs`, `Layer8.Device/EventReader.cs`, `Layer8.Device/ClientSettingsReader.cs`, `Extensions/Actions/*/Layer8Devices.xml`

- [ ] **Both clients:** all thirteen tabs load, Sign-ins (since 1.2.0.36), Processes, Registry, Startup, Events and Client Settings (1.5) among them.
- [ ] **Startup (1.5):** the second client's tasks outside \Microsoft\ (Edge's updaters, OneDrive's, the client's SensorFramework logon task) with what they run, their triggers and their last run (a disabled one, such as SoftLandingTriggerTask, has no Next run); the status line counts Windows' own as hidden. **Show Windows' own** lists all of them (about 250 on the second client) within a few seconds. \Layer8\Restart shows while a restart is scheduled. The script's Tools section checks the tasks and Run at sign-in rows against Task Scheduler and Win32_StartupCommand, and its Security section that the reader only reads.
- [ ] **Events (1.5):** the second client's errors and warnings for the last 24 hours, newest first, with the Layer8Test 999 warning the script writes there; the range drop-down reads again for 3 and 7 days, and **Critical only** keeps only Critical and the crash events. Hovering a row shows your time and the whole message; Copy takes the whole message, and a multi-line one (DCOM 10016) pastes into Excel as one cell. The script checks the count against the event logs.
- [ ] **Client Settings (1.5):** the second client's settings grouped by area, in words ("Every 1 hour", "90 minutes"), From "Default Client Settings" for each in the lab (it has no custom client settings), except Cache size, which is "The client (not set by client settings)" while Configure client cache size is No. Opened from the dashboard (double-click), From shows "-" and the status line says to open it from the device's menu. The script checks the values against the client's policy and From against the site, and that the site server (no client) gets a one-line note instead of an error.
- [ ] **Processes (1.5):** CcmExec.exe is there as NT AUTHORITY\SYSTEM; CPU % and Memory sort as numbers. End Process on lsass.exe or CcmExec.exe says why it won't, and runs nothing.
- [ ] **Changes something: End Process (1.5).** Start Notepad on the second client, then End Process on it: the question names it, its PID and user, No is the default, and Yes says "notepad.exe (PID n) ended" and the list refreshes without it.
- [ ] **Registry (1.5):** opens at HKLM\SOFTWARE; Jump to > Uninstall lists the uninstall keys, and double-clicking the ConfigMgr client's key shows its DisplayName and UninstallString. Up goes back. Pasting `Computer\HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\SMS` works; `HKCU\Software` says it can't. Find... opens in front of System Information (1.4.0.65); "SmsClientVersion" below HKLM\SOFTWARE\Microsoft\SMS lists its hit as a full path (Mobile Client), double-clicking it opens that key, and the status line says how many keys it searched. Copy key path copies the key. The script's Security section checks the tab only calls StdRegProv's Enum and Get methods.
- [ ] **Overview against the script:** its build, C: and client version match the script's columns. Its uptime is read from the counter first, so on the second client it can differ from the dashboard by about 10 minutes, because that client's clock was set after it booted.
- [ ] **Programs:** lists the 64-bit programs once each, the ConfigMgr client and the Teams Meeting Add-in among them.
- [ ] **Filter, sorting and Export:** filtering works, on Startup too (its Run at sign-in rows have empty cells; 1.4.0.65 closed the console there), sorting goes both ways with an arrow, and Export writes the filtered rows in sorted order.
- [ ] **Uninstall, maximized,** next to the Filter box:
  - Edge "wasn't installed by Windows Installer", and nothing is run.
  - The Teams add-in on the first client "was installed for one user ... Nothing was run". (On the second client it's installed for the whole device, so it asks the real question: answer No.)
- [ ] **Changes something:** uninstalling a test copy of Layer8.msi. The question shows the exact msiexec command, then "Uninstalled Layer8 ...", and the list refreshes without it.
- [ ] **Changes something:** the test MSIs.
  - The one that asks for a restart: "needs a restart to finish".
  - The one that fails: "failed: 1603 (0x643): Fatal error during installation", and it stays in the list.
- [ ] **Without elevation:** a second admin account, not run as administrator, reads every tab.

### M. Windows Security

Files: `Layer8.Device/WindowsSecurity.cs`, `Layer8.Device/SystemInfo.cs`, `Extensions/Actions/*/Layer8Devices.xml`

- [ ] **Defender:** on the second client, its 14 items.
- [ ] **Firewall:** the three profiles, with the domain profile in use.
- [ ] **BitLocker on an unencrypted C::** Suspend and Resume say there's nothing to do, and nothing changes.
- [ ] **Changes something:** Quick Scan starts a scan that the tab then shows.
- [ ] **Maximized:** the buttons are clear of the title bar.

### N. Error Lookup

Files: `Layer8.Device/ErrorLookup.cs`, `Layer8.Device/ErrorCodes.cs`, `Extensions/Actions/*/Layer8Devices.xml`, `Extensions/Actions/*/Layer8Collections.xml`

The script checks the parsing and the text from the console's catalog (its Library section).

- [ ] **The window:** from a device and from Monitoring > Deployments, 0x87D00668, 87D00668, -2016410008 and 1603 give the text the script lists, and junk text says it isn't a code.
- [ ] **Install Application:** shows a failing app's meaning in the list and under it.

### O. Driver Manager

Files: `Layer8.DriverManager/*`, `Extensions/Actions/0ae7814c-*/*`, `Extensions/Actions/3ad39fd0-*/*`, `Extensions/Forms/Layer8*Driver*.xml`, `Extensions/Forms/Layer8Options.xml`

The script checks Lenovo's catalog signature (and that every pack in it has a SHA-256), the signature check on downloads (the vendors' signer names in full, and which revocation answers count as couldn't-check), that nothing runs elevated outside Authenticode.RunCopy (its Security section), the lock on a pack while it's checked and run, the Dell pack hash check, Dell's and HP's catalog signatures on the copies their wizards keep (open each wizard once first), and the folder names and path checks the packs, Driver Grabber and the legacy importer use (its Library section).

- [ ] **Dell:** the catalog downloads, and lists Windows 11 and 10. An .exe pack is downloaded and unpacked since 1.4.0 (X9 runs one).
- [ ] **HP:** the catalog downloads, and lists Windows 11.
- [ ] **Changes something (disk): a pack's download goes after its import.** HP VR Backpack G2 (sp113140, 510 MB) through the HP Driver Pack: its drivers land in the source folder, sp113140.exe is gone from the download folder (Options; `%TEMP%` by default), and Layer8.log says how many MB it freed ("deleted the download"). A pack that fails keeps its download for a retry; the Library section checks that rule.
- [ ] **Changes something (disk, 2 GB download, about 11 GB extracted): two models sharing one download.** Lenovo Driver Pack, Windows 11 25H2, two of ThinkCentre M70a Gen 6, M90a Gen 6 and M90a Pro Gen 6 ticked: Lenovo gives all three the same pack (`tc_m90a_gen6-m90a_pro_gen6-m70a_gen6_w11_24_25_202603.exe`). Both are listed as imported, each with its own folder in the source folder, and Layer8.log says "deleted the download" once, naming both models, after both extracts. Before 1.2.0.39 the first import deleted the file and the second failed ("Couldn't extract the driver pack"). The Library section checks the rule: a shared download stays until the run is done, and stays if a pack that used it failed.
- [ ] **Driver Compliance tab** on the second client: lists its non-Microsoft drivers and its make and model. With a driver package picked with Browse, Refresh compares against it without an error (the box shows the package's name and version; the lookup uses its package ID).
- [ ] **Lenovo Driver Pack:**
  - Releases are listed newest first, with Windows 11 IoT after Windows 11, and IoT 25H2 lists its 8 packs.
  - The ThinkCentre M70A Gen 6 pack for Windows 11 25H2 shows Downloaded.
  - Options shows the Lenovo catalog link and the folder prefix.
- [ ] **Open and cancel:** the Driver Package Importer, the Driver Legacy Package Importer, Driver Grabber, and the Dell and HP driver packs.
- [ ] **Changes something: Driver Grabber** on the second client, into a test folder: one driver lands in `<folder>\<class>\<device name>\<version>` with its INF and catalog.
- [ ] **Legacy Package Importer with overlapping folders:** set Legacy Package Folder to the driver source folder. The first page says the folders overlap and Next stays off. Clicking a page in the wizard's left pane, or Summary, stays on the first page too (1.4.0; before, it moved on). Cancel still closes the wizard. Set it back.
- [ ] **The other wizards' first page (1.4.0):** with Driver Manager Options' source folder cleared, the Dell, HP and Lenovo Driver Packs and the Driver Package Importer each grey out Next, and the left pane and Summary don't get past the first page either. Set the folder back.

### P. Packaging: the cab, the MSI and leaving features out

Files: `tools/Build-*.ps1`, `tools/Customize-Layer8Cab.ps1`, `tools/Layer8Features.ps1`, `tools/Install-Layer8Dev.ps1`, `tools/Uninstall-Layer8Dev.ps1`, `tools/Dev-Loop.ps1`, `Layer8.Setup/*`, `Layer8.sln`, `Extensions/*`

The script checks:

- the cab's manifest and signatures
- that the installed copy is file for file the built one
- the release copy of Customize-Layer8Cab.ps1 on an unsigned copy

- [ ] **Approved extension, over the previous version** (step 1 does this): the menus, icons, Layer8 Settings, Client Cache Settings, Driver Grabber, Add Devices from a List and the device properties tabs all work.
- [ ] **Built with `-Exclude LAPS, RemoteControl, DriverManager`, signed:**
  - Console Extensions shows a description that says what was left out.
  - The console has no LAPS Password, Driver Grabber, Remote Desktop, Remote Assistance or PowerShell Session.
  - Remote Tools' separators are tidy, and the rest works.
  - Then build and install the full cab again: the build overwrites the same cab.
- [ ] **Customize-Layer8Cab.ps1 `-Exclude LAPS, BitLockerKeys, RestartComputer`,** signed in the same step and imported: no LAPS Password, BitLocker Recovery Key, Restart Computer or Cancel Restart, and everything else is there. Then the full cab again.
- [ ] **Changes something:** Layer8.msi, on a console without the cab (never both).
  - It installs, closing open consoles.
  - The uninstall keeps the console's `XmlStorage\Extensions\Actions` and `Forms` folders.

### Q. Inherited tools: open and cancel

Files: `Layer8.Device/ResultClientHealthControl*`, `Layer8/IncrementalCollectionsPage*`, `Layer8/RemoveRetiredContentPage*`, `Layer8/CleanSoftwareUpdatesPage*`, `Layer8/QuickDeployment*`, `Layer8/CollevalStatisticsDialog*`, `Layer8/TaskSequenceImportExport.cs`, `Layer8/DataGridViewCalendarColumn.cs`, `Layer8.Device/ResultCollectionsControl*`, `Layer8.Device/ResultMaintenanceWindowsControl*`, `Layer8.Device/TrackBarWithoutFocus*`, `Extensions/Forms/CollectionResource.xml`, `Extensions/Forms/Layer8IncrementalCollectionsWizard.xml`, `Extensions/Forms/Layer8RemoveRetiredContentWizard.xml`, `Extensions/Forms/Layer8CleanSoftwareUpdatesWizard.xml`, `Extensions/Forms/Layer8QuickDeploymentWizard.xml`

- [ ] **Open and cancel, with nothing changed:** the device properties tabs, Client Cache Settings, Driver Grabber, Incremental Collections, Remove Retired Content, Clean Software Update Groups, the driver package importers, and the Dell and HP driver packs.
- [ ] **Collection Evaluation statistics sorting:** Evaluation Time sorts by the seconds both ways (9.5 below 12), and the arrow follows the sorted column.
- [ ] **Client Health tab** on the second client: lists CcmEvalReport.xml's checks and the last evaluation time.
- [ ] **Ctrl+C in a list:** in the Collections tab, with nothing selected nothing happens; with two rows selected, Notepad gets two lines, columns separated by tabs.
- [ ] **Task sequence export:** Cancel in the save dialog writes no file; Save writes the XML where it was asked to.

### R. AD Cleanup Report

Files: `Layer8.Device/ADCleanup*`, `Layer8.Device/Tile.cs`, `Layer8/ADCleanupOptionsControl.cs`, `Extensions/Actions/*/Layer8Collections.xml`

The report reads: one search of AD and three of the site, and no device is contacted. Only its Fix button changes anything, and only in AD: Disable, Enable, Move to OU and Delete, on the Stale and Disabled tiles, for the selected rows, after a question. Every build, the script's Library section puts made-up computer objects and records through every tile and matching rule, and through every fix rule (which tile offers which, the objects no fix touches, the second read, the questions, AD's refusals in words, protection from accidental deletion). Its ADCleanup section checks what the report reads and the tile each lab computer gets, at Layer8 Settings' days and at 1 day, and what a fix reads before it changes anything, against its own reading. With `-Since`, the Log section checks each fix the log shows and looks each changed object up in AD, read-only.

The fix steps need test objects, yours to make and to delete after: OU=Layer8 Test with OU=Disabled inside it, L8-TEST-STALE1, -STALE2 and -DUP (enabled) and L8-TEST-OFF and -PROT (disabled, PROT protected from accidental deletion) in Layer8 Test, and a second L8-TEST-DUP (account name L8-TEST-DUP2$, disabled) in Disabled. A new object counts as seen on the day it's made, so the Stale steps work from the next day, at 1 day.

The console runner (`tools\Test-Layer8Console.ps1`) runs the steps below that only read. With `-WithFixes` it runs the fix steps as well (`-FixTile Disabled` or `Stale` for one tile's), selecting the rows and reading AD by SID before and after; each Yes, count and Move to OU list is yours.

- [ ] **Opening it:** right-click All Systems > Layer8 > AD Cleanup Report, and again from Layer8 Dev and from the ribbon: the same report each time, since it covers the whole domain and site.
- [ ] **Tiles:** each computer is on the tile the script's ADCleanup section lists at 90 days (in the lab, DC01 and CM01 on No client, DEV01 and DEV02 on OK).
  - Clicking a tile filters the grid, and it works with the filter box.
  - Computers shows them all again.
  - Each tile shows its rule on hover, with the number of days in it.
- [ ] **Workstations only:** DC01 and CM01 drop out of the grid and the tiles' counts, and come back when it's unticked.
- [ ] **Rows:** hovering a row shows its Notes ("Matched by name: the site's record has no SID" on CM01). Last seen in AD, Last logon and Client last heard from sort by date both ways, Resource ID by number.
- [ ] **The status line:** the number of computer objects and records, the domain, the read time and the days; hovering it adds where the search started.
- [ ] **Layer8 Settings at 1 day:** the next report has DC01 and CM01 on Stale and DEV01 and DEV02 on AD unused, as the script's "At 1 day" lines say, and the tiles' rules on hover say "1 day", not "1 days". Set back to 90.
- [ ] **Copy and Export:** the shown rows in their sort order; the file is UTF-8 with a byte order mark.
- [ ] **Changes something (AD), yours to make and to delete after:** a disabled computer object and a new one that's never been used. The next report has the first on Disabled and the second on No client ("The site has no record of it"), and the script's ADCleanup section agrees.
- [ ] **The log:** one line per report with the counts and each tile's number. At Debug, the AD read and the site read with their times; either one over 10 seconds is logged at any level.
- [ ] **The Fix button:** on Stale and Disabled only. It reads Fix (0)... until rows are selected and counts the selected ones it could run on. Clicking it with none selected says to select some. On any other tile, and on Computers, there's no Fix button.
- [ ] **Never touched:** at 1 day, select DC01 and CM01 on Stale: Fix says none of them can take a fix, "1 domain controller, 1 with a site system role". Set back to 90. DC01 is on Stale at 1 day only while its last logon in AD is over a day old: AD moves it every 9 to 14 days, and on the other days DC01 is on No client, which has no Fix button.
- [ ] **Move to OU, three ways at once (Changes something, AD):** on Disabled, select L8-TEST-OFF, L8-TEST-PROT and the L8-TEST-DUP in OU=Disabled, then Fix > Move to OU.
  - The list has Computers, Layer8 Test and Layer8 Test / Disabled, and no Domain Controllers.
  - Pick Layer8 Test. The question leaves out 1 already in that OU (OFF) and 1 protected from accidental deletion (PROT), names L8-TEST-DUP, and says it writes to DC01 as you.
  - Yes. The summary says it couldn't move L8-TEST-DUP: "that OU already has an object with its name". The log has it as a warning.
- [ ] **Move to OU (Changes something, AD):** select L8-TEST-OFF and L8-TEST-PROT, Move to OU, Layer8 Test / Disabled. PROT is left out, so it moves OFF alone, without the count to type. The report reads again and OFF's location is OU=Disabled. Layer8 Settings' AD Cleanup Report page now offers that OU first.
- [ ] **Enable (Changes something, AD):** select L8-TEST-OFF, Fix > Enable, Yes. It leaves Disabled for No client.
- [ ] **Delete, and its question (Changes something, AD):** on Disabled, select L8-TEST-PROT and the L8-TEST-DUP in OU=Disabled, Fix > Delete.
  - The question leaves out PROT as protected, and says the AD Recycle Bin is off in LAB and AD keeps only a stripped tombstone for 180 days.
  - Answer No first: nothing changes, and the log says canceled at the question.
  - Again, Yes, then type 2: "That wasn't 1", nothing deleted.
  - Again, Yes, type 1: deleted. The report reads again without it.
- [ ] **Disable, from the next day (Changes something, AD):** at 1 day, select L8-TEST-STALE1 and L8-TEST-STALE2 on Stale, Fix > Disable, Yes, type 2. Both land on Disabled.
- [ ] **Delete two, from the next day (Changes something, AD):** select both on Disabled, Fix > Delete, Yes, type 2. Then set the days back to 90.
- [ ] **The log, with -Since:** the Log section lists each fix and passes each changed object against AD now. The test objects left over are yours to delete with the OU.

### S. Security scans

Files: `tools/PSScriptAnalyzerSettings.psd1`, `*/packages.lock.json`

The analyzers' settings themselves are in `Directory.Build.*`, under Z. Every build, the script's Security section checks:

- each C# project's SARIF (`Build\Analysis\Release`) is from its current DLL and lists the 94 security rules, with no open finding, and each suppression is listed with its justification
- `tools\*.ps1` through PSScriptAnalyzer 1.25.0's security rules and InjectionHunter 1.0.0's 8 rules, with no open finding

What the tools don't see, measured with throwaway samples on November 25, 2026. These stay Layer8's own checks (`Utility`'s helpers, the Library section):

- The injection rules (CA3001 to CA3012) only treat web input as untrusted: a device name from WMI, or a text box, going into `Process.Start` raised nothing.
- CA3075 flags an `XmlDocument` with a resolver, not `XmlReaderSettings` with `DtdProcessing.Parse` and a resolver. `Utility.LoadXml` refuses DTDs, and the Library section checks that it does.
- InjectionHunter flags quotes doubled with `-replace`, not with `.Replace()`.

- [ ] **Another analyzer version** (`Directory.Build.props` and the four lock files change together; restore once with `-p:RestoreLockedMode=false` to write the new lock files):
  - A build with NuGet pointed at an empty folder (`RestoreSources`, `RestoreForce`) still restores.
  - Throwaway samples outside the repo, compiled in through `CustomAfterMicrosoftCommonTargets`: an MD5 call stops the build, so does `BinaryFormatter.Deserialize` (off by default), and an MD5 call with a `SuppressMessage` and a `Justification` doesn't.
  - Built deterministically before and after at the same version, every file in `Build\Release` is byte for byte the same.
- [ ] **Another PSScriptAnalyzer or InjectionHunter version** (the two versions in `tools\Test-Layer8Regression.ps1`): the section's rule counts change only as the release notes say, and a sample with `Invoke-Expression` on a parameter is flagged by both.

### T. Recent Sign-ins

Files: `Layer8.Device/RecentSignIns.cs`, `Layer8.Device/ClientActions.cs`, `Layer8.Device/DeviceProgressDialog*`, `Layer8.Device/SystemInfo.cs`, `Extensions/Actions/*/Layer8Devices.xml`, `Extensions/Actions/*/Layer8Collections.xml`

It only reads: the device's session log, Security log and ProfileList, or the site's record when the device is offline. Every build, the script's Library section puts made-up events through its rules (which logons are people, the pairs counted once, a sign-in with no session behind it, each person's figures, the columns and the tab). Its Tools section runs it on every member of the collection, and reads System Information's Sign-ins tab on each device whose event log service answers. It checks each answer against its own read of the device's logs and ProfileList, then the offline path: a name that isn't in DNS with a client's site record, against the site's record. In the lab, DEV01 and DEV02 answer through their event log service in under a second. CM01's firewall drops that service's port, so it takes about 29 s: Recent Sign-ins checks the port first (2 s), then reads the Security log's last 14 days over WMI. The script also starts a read on an open device 3 s into CM01's. Before 1.2.0.36 it waited out CM01's 21 s event log connection, because Windows' event log API makes every remote read in the process wait behind one that hangs.

- [ ] **Menus:** right-click a device > Layer8 > Status, and All Systems > Layer8 > Status: Recent Sign-ins right after Quick Status.
- [ ] **All Systems:** the four placeholder records are skipped by name. DEV01 and DEV02 finish in a second, CM01 in about 30 s.
  - Each row's Last person, Last seen, How, Others, Since and Source are what the script's "Recent Sign-ins on" lines say.
  - CM01's Source starts "Device (WMI); the event log service didn't answer".
- [ ] **Sorting and Export:** Last seen and Since sort as dates both ways, blanks last. Export writes every column in the sorted order.
- [ ] **System Information on DEV01:** a Sign-ins tab after Profiles, with the rows the script's "Sign-ins tab on DEV01" line checked. The status line says how far back the logs reach. Sign-ins and Days active sort as numbers.
- [ ] **Changes something (a device), for the release checks:** with DEV02 switched off, Recent Sign-ins on Layer8 Dev.
  - DEV02's Status says why it's offline, and its Source says "Site as of" a date.
  - Its last person is the site's last keyboard user, with "Keyboard (the site can't see Remote Desktop)".
  - The script's offline line covers this path every build, with a made-up name.
- [ ] **The log, with -Since:** CM01's two slow steps listed as known (INFO), no other slow step, no warnings.

### U. Menus

Files: `Extensions/Actions/*/Layer8Devices.xml`, `Extensions/Actions/*/Layer8Collections.xml`, `tools/Layer8Features.ps1`, `Extensions/Actions/*/*.xml`, `Layer8/Resources/Menu/*`, `Layer8/Properties/Resources*`

Every build, the script's Menus section checks the device and collection menus in the cab entry for entry against the layout it expects (`$expectedMenus` in `tools\Test-Layer8Regression.ps1`): both console nodes' copies of the device menu, each entry naming its own node, and Status, Client Cycles, Fix and Power and Users offering the same items in the same order on a device and a collection, apart from Retry All Failed Deployments (collections only). Since 1.5 Install Application is on both. A change to a menu changes that list in the same commit. Most sections' Files lines name the menu files, because an item's entry there is part of that feature; when a change only moves, renames or cuts items, this section and the every-build steps cover it.

- [ ] **Both menus:** right-click a device > Layer8, then All Systems > Layer8. They match the script's layout: Status has Online Status (Ping), Fix has Client Cache Settings, Remote Tools has Continuous Ping and Driver Grabber, and the device menu's top has Copy Device Info, Copy Names, Error Lookup and System Information, with nothing nameless at the end. The ribbon's Layer8 drop-down on Devices shows the same groups.
- [ ] **Icons (1.9):** the Layer8 menu itself has the L8 plate, and every item and group inside it has an icon of its own, sharp and not cut off at the console's scaling: a device's menu and each of its groups, a collection's, a deployment's, a content status row's, and the ribbon's Layer8 drop-downs, including Driver Packages, Packages, All Software Updates' groups and Device Collections. Blue shows information, green starts a cycle, orange changes or restarts something, purple opens a remote tool or folder, grey copies, looks up or sets options. Quick Deployment, Export to XML and Add Selected Items to Existing Device Collections, directly in the console's own menus, keep the L8 plate. The script's Menu icons line checks that every item names an icon that's in Layer8.dll, that no menu uses one twice, and that the same action has the same icon everywhere.
- [ ] **From their new places, on DEV02:** Online Status answers as the script's Online line says, Continuous Ping opens a `ping -t` window to DEV02, Driver Grabber opens and cancels, and Client Cache Settings opens the Client Cache window and cancels.
- [ ] **Renamed, on a collection:** Add Devices from a List and Remove Devices from a List open their windows (Add Resources to Collection, Remove Resources from Collection) and cancel.

### V. Why Isn't It Patched?

Files: `Layer8.Device/PatchReader.cs`, `Layer8.Device/ClientActions.cs`, `Layer8.Device/DeviceProgressDialog*`, `Layer8.Device/ResultSUComplianceControl*`, `Extensions/Actions/*/Layer8Devices.xml`, `Extensions/Actions/*/Layer8Collections.xml`

It only reads: the client service's state, the client's update agent, scan history, update store, deployments, service windows and restart flags, Windows' hotfix list when something is missing, and the site's details of the updates named; the site's record when the device is offline. Every build, the script's Library section puts made-up devices through all 15 verdicts and their order, the KB merge, the device's clock and the site's answer. Its Tools section runs the tool on every member of the collection and checks each verdict where the device's own state settles it (no client or its service not running, updates off, not scanning, a restart, a scan Windows disagrees with, nothing missing), and the offline path with a made-up name. The verdicts that hang on a deployment's state (failed, windows, content, deadlines) are the Library's: the lab has no required deployment.

Keep DEV01 as it is: its KB5132061 has been installed since November 14, but its November 28 scan calls it missing, the case Scan disagrees with Windows is for. A Software Updates Scan Cycle on DEV01 (by hand, or from the dashboard's Not scanning tile) would likely end it.

- [ ] **Menus:** right-click a device > Layer8 > Status, and All Systems > Layer8 > Status: Why Isn't It Patched? last, after Warranty.
- [ ] **All Systems:** the four placeholder records are skipped by name. Each row's Verdict and Why are what the script's "Why Isn't It Patched? on" lines say (November 30: DEV01 Scan disagrees with Windows, KB5132061; DEV02 Patched; CM01 No client). DEV01 takes about 2 s (Windows' hotfix list), the others under a second.
- [ ] **Sorting and Export:** Verdict sorts in the verdicts' order, not alphabetically; Last scan and Deadline (device time) as dates, blanks last. Export writes every column in the sorted order.
- [ ] **List Missing Updates on DEV01:** "Deployed, missing: KB5132061. Nothing else needed".
- [ ] **DEV01's Properties > Software Updates Compliance:** right-click DEV01 > Properties (the console's own item, not Layer8 > System Information), then the Software Updates Compliance tab Layer8 adds, and its Refresh button (it reads nothing until then). It lists Layer8 test - KB5132061 (available), with its compliance, and the scan's CAB source, version and time.
- [ ] **Changes something (a device), for the release checks:** with DEV02 switched off, Why Isn't It Patched? on Layer8 Dev. DEV02's Status says why it's offline, its Verdict is Can't reach, Why starts "The site's last word", and Source says "Site as of" a date. The script's offline line covers this path every build, with a made-up name.
- [ ] **Changes something (a device), for the release checks:** stop DEV02's client service from an elevated prompt (`sc.exe \\DEV02 stop CcmExec`), then Why Isn't It Patched? on DEV02: its Verdict is No client and Why says "Its ConfigMgr client service (SMS Agent Host) is stopped" and points at Fix > Restart SMS Agent Host Service. Run that on DEV02 ("SMS Agent Host was stopped; started it"), and Why Isn't It Patched? says Patched again. Before 1.3.0.42 this ended in UnauthorizedAccessException, as it did on December 1 in the two minutes after DEV02 started, before its delayed-start service did. The Library covers the other states (disabled, starting, paused).
- [ ] **The log, with -Since:** no warnings and no slow step from this tool.

### Y. Warranty

Files: `Layer8.Device/Warranty.cs`, `Layer8.Device/ClientActions.cs`, `Layer8.Device/DeviceProgressDialog*`, `Extensions/Actions/*/Layer8Devices.xml`, `Extensions/Actions/*/Layer8Collections.xml`

It only reads the site: manufacturer and model (SMS_G_System_COMPUTER_SYSTEM, and Computer System Product for a Lenovo's model name) and the serial (System Enclosure, then BIOS) from hardware inventory. It never contacts the device and never calls a vendor: Open Vendor Page opens the vendor's page in the browser, built from a checked serial. Every build, the script's Library section puts made-up names and serials through its rules (which vendor a manufacturer means, which serials are placeholders, each vendor's page, the columns) and checks that no vendor lookup is built in. Its Tools section runs it on every member of the collection, offline ones too, and checks each row against its own read of the site's inventory. The lab's VMs report QEMU and no vendor serial, so the Tools section can't open a real page; the console steps use a real serial typed in.

- [ ] **Menus:** right-click a device > Layer8 > Status, and All Systems > Layer8 > Status: Warranty after Recent Sign-ins, before Why Isn't It Patched?.
- [ ] **All Systems:** the four placeholder records are skipped by name. DEV01, DEV02 and CM01 answer in under a second each with Manufacturer, Model, Serial and Warranty as the script's "Warranty on" lines say. No "Checking it answers" step: an offline device answers from the site too.
- [ ] **Open Vendor Page with nothing usable:** with only the lab's VMs selected, it says none of them has a page, and opens nothing.
- [ ] **Open Vendor Page with a real serial:** run Warranty on a device whose inventory holds a real Dell, Lenovo or HP serial (or check the pages by hand from the Library's addresses with your own laptop's serial). Dell and Lenovo open that serial's warranty page; HP opens its lookup page with the serial on the clipboard and says so. More than 10 pages at once asks first.
- [ ] **Copy Serials:** with two rows selected, the clipboard holds their two serials, one per line; with none selected, every row's. Placeholder serials ("To be filled by O.E.M.", a VM's) are left out, and with only those it says there are no serials to copy (the Library checks the list).
- [ ] **The log, with -Since:** no warnings from this tool.

### Z. Shared code: run every section

Files: `Layer8/Utility.cs`, `Layer8/Layer8Log.cs`, `Layer8/SafeAction.cs`, `Layer8/Properties/*`, `Layer8/Resources/*`, `Layer8/Layer8.csproj`, `Layer8.Device/Properties/*`, `Layer8.Device/Layer8.Device.csproj`, `Layer8.Device/Device.cs`, `Layer8.Device/ErrorCodes.cs`, `Layer8.DriverManager/Properties/*`, `IniFileParser/*`, `Directory.Build.*`

Everything else is built on these, so a change here can touch any section.

### W. Version, docs and the regression tools

Files: `SharedAssemblyInfo.cs`, `docs/*`, `README.md`, `SECURITY.md`, `CONTRIBUTING.md`, `CODE_OF_CONDUCT.md`, `LICENSE`, `.github/*`, `*.gitignore`, `*.gitattributes`, `Extensions.Dev/*`, `tools/Test-Layer8Regression.ps1`, `tools/Test-Layer8Console.ps1`, `tools/Layer8Uia.cs`, `tools/New-Layer8LabTestData.ps1`, `tools/New-Layer8ScaleRecords.ps1`, `tools/Prepare-Layer8LabClient.ps1`

Nothing beyond the every-build steps. When the console runner changes (`Test-Layer8Console.ps1`, `Layer8Uia.cs`), run it once without `-WithFixes`, and with it too when its fix steps changed.

### AD. Health Dashboard: Free Up Space, Disk health and Battery worn

Files: `Layer8.Device/ProfileCleanup.cs`, `Layer8.Device/DiskHealth.cs`, `Layer8.Device/HealthCheck.cs`, `Layer8.Device/HealthDashboard.cs`, `Layer8.Device/SystemInfo.cs`, `Layer8/HealthDashboardOptionsControl.cs`, `Layer8/Layer8Settings.cs`

Free Up Space is the riskiest action in 1.5: a deleted profile's files are gone. Every build, the script's DashboardNext section checks that Win32_UserProfile's Delete is called once in all of Layer8, only through FreeUpSpace (after a Yes/No and the typed count) and the Profiles tab's DeleteSelected (after its Yes/No); puts made-up profiles through the never-list (loaded, signed in, Windows' own, RID 500, no sign-out time, recent, a server) and made-up disks and batteries through their rules; and reads each online device's plan as Layer8 does (read only), checking it against the rules and against ProfileList read in 64-bit. The lab has no failing disk and no battery: the unhealthy and worn branches are tested on made-up values only, and the real reads prove OK and None.

Lab setup on DEV02 (thread's lab launchers, each asks first): `3 Make old profiles on DEV02` makes disabled local users L8Old1 and L8Old2 with profiles last signed out of 200 days ago, and L8New, 1 day ago. `9 Remove old profiles test` removes the users and any profile left. Run 9 before calling it done.

- [ ] **The script, after 3:** DashboardNext says DEV02 would delete L8Old1 and L8Old2 and keeps L8New as used recently.
- [ ] **Tiles and columns:** on All Systems, Disk health and Battery columns at the end of the grid; Disk health "OK" on every VM, Battery "None"; neither tile counts anything; hover text gives each rule.
- [ ] **Settings:** the Health Dashboard page shows Battery worn (60) and Free up space days (90); a value under 30 days can't be typed. Saving logs both.
- [ ] **Changes something (a device): Free Up Space.** Raise Low disk in Layer8 Settings so DEV02 shows on the tile (set it back after). Click Low disk, then Free Up Space: the window offers profiles (90 days) and the client cache. Next: the question names DEV02: L8Old1, L8Old2 only, says the files are gone for good, and counts what's kept (L8New used recently). Yes: DEV02's row says "Freed ...", Profiles deleted names both, Not deleted is empty. System Information > Profiles on DEV02: L8Old1 and L8Old2 gone, L8New there.
- [ ] **Free Up Space with nothing to delete:** run it again: it says nothing qualifies and runs nothing.
- [ ] **Two devices:** with DEV01 and DEV02 on the tile and the cache ticked, the typed count is asked only when profiles would be deleted; a wrong count runs nothing.
- [ ] **Warranty** is in the dashboard's right-click Client Actions, and runs read only. Double-clicking a row opens System Information with the site: its Client Settings tab's From column is filled in.
- [ ] **Profiles tab (after 3 again):** System Information on DEV02 > Profiles: Last sign-out shows about 200 days ago for L8Old1 and L8Old2, yesterday for L8New, and Unknown never for a real user who has signed out. Delete... on L8New says Layer8 won't, used 1 day ago; on your own signed-in profile, loaded.
- [ ] **Changes something (a device): Delete on the Profiles tab.** Select L8Old1, Delete...: the question names it with its folder and last sign-out, No is the default. Yes: the status line says "L8Old1 deleted" and the tab reads again without it.
- [ ] **Undo:** `9 Remove old profiles test`, Low disk back to 10, then -Since.
- [ ] **Overview's battery:** on a laptop if there's one (read only), "health n%" matches the dashboard's Battery column.

### AE. Layer8 > Reports (1.6.0)

Files: `Layer8.Device/ReportLinks.cs`, `Layer8/ReportsOptionsControl.cs`, `Layer8/Layer8Settings.cs`, `Extensions/Actions/*/Layer8Devices.xml`, `Extensions/Actions/*/Layer8Collections.xml`, `Extensions/Forms/Layer8Settings.xml`, `Reports/*`, `tools/New-Layer8ReportsZip.ps1`, `tools/New-ReportsPackUnbranded.ps1`, `tools/Unbranded/*`

The menu opens the optional Layer8 reports (`Reports\`, deployed with `Deploy-Layer8Reports.ps1`) in the browser. Every build, the script's Library section checks the addresses (`ReportUrl.Build`): the device name or collection ID escaped, the record ID on device reports only, never `UserSIDs`, only Layer8's reports. `Reports\Test\Test-Layer8ReportLinks.ps1` builds the same addresses from the built DLL and renders them on the lab's report server, and checks the folder listing the menu reads names every report.

- [ ] **Device:** right-click DEV02 > Layer8 > Reports > Device one-pager, then Device details: the browser opens each on DEV02, with `RecordID` on the address. Same from a collection's member list.
- [ ] **Collection:** right-click a device collection > Layer8 > Reports > Dashboard, Executive summary, Client health, Software updates, Pending restarts, Application deployments, Installed software, Windows releases and Battery health: each opens on that collection.
- [ ] **All Layer8 reports...:** opens the Layer8 folder in the site's web portal.
- [ ] **Not deployed:** with the reports removed (`Deploy-Layer8Reports.ps1 -Uninstall`, then deploy again after), each entry says the reports aren't on the report server yet and opens nothing.
- [ ] **An older set deployed** (1.6.0's 15 reports): Dashboard, Pending restarts and Device details say the reports are probably from an older release and open nothing; Device one-pager still opens (without `RecordID`, which 1.6.0's reports refuse).
- [ ] **Settings:** Layer8 Settings > Reports takes `http://cm01/ReportServer`, refuses `cm01` with the console's red mark, and empty means the site's own. Set back to empty; the script's `-Since` run warns about one left set.
- [ ] **The log:** each open logs the address it opened.

## Before tagging a release

The release is batched: every section above once, on the release build, plus these.

- [ ] **The unsigned release cab** (`Build\Release\<version>`, from `Build-Layer8Extension.ps1` without a certificate):
  1. Turn on "Hierarchy approved console extensions can be unsigned". It's a hierarchy setting, so it's yours.
  2. Delete the signed test copy from the site.
  3. Import with "Allow extension to be unsigned" ticked. It should show Signed: No and Unsigned Binaries Allowed: Yes.
  4. Approve it and enable notifications.
  5. On the console, Uninstall, then Install.
  6. Check: the menus are back, Quick Status works, and the cab's SHA-256 matches what the build printed.
- [ ] **The release copy of Customize-Layer8Cab.ps1:** from the release folder, run from a downloads folder with a space and [brackets] in its name, on the release cab, signing in the same step. Imported, its left-out items are gone and everything else is there.
- [ ] **Changes something:** Layer8.msi upgrading the last release's MSI. There's one Programs entry before and after, Layer8.dll goes from the old version to the new, and the number of menu files is the same.

## Not repeated

One-time events, and setups that take hours or change a lot. Their rows in STATUS.md stay the record. Each one has a Files line, so the script's Changes section names it when its own code changes, and that's when to repeat it as its row describes.

### X1. Upgrading ConfigMgr or the client

Files: `Layer8.Setup/Package.wxs`

Once per ConfigMgr release (2509 to 2609, and the 2609 client). After the next upgrade, run this whole checklist.

### X2. The Lenovo pack download (2 GB) and extract (5 GB)

Files: `Layer8.DriverManager/LenovoDriverPack*`, `Layer8.DriverManager/Authenticode.cs`

The script checks the catalog's signature and the download signature check every run.

Since 1.5 the pack runs elevated from a copy in its own folder under %TEMP% (Authenticode.RunCopy), never from the download folder, and only with the catalog's SHA-256 matching. Watch Layer8.log for "is signed by" (the pack's full certificate subject) and any "Couldn't check whether the certificate ... was revoked" warning.

### X3. The Driver Package Importer with the Lenovo pack (215 drivers, about 30 minutes)

Files: `Layer8.DriverManager/DriverPackage*`, `Layer8.DriverManager/Driver.cs`, `Layer8.DriverManager/Package.cs`, `Layer8.DriverManager/LegacyPackage*`

### X4. LAPS with the policy switched to unencrypted and back

Files: `Layer8.Device/LAPSDialog.cs`

A Group Policy change, so it's yours to make.

### X5. Missing updates with a real update

Files: `Layer8.Device/ClientActions.cs`

Remove a cumulative update, list it, deploy it, and install it. Repeat when List Missing Updates or Install Missing Updates changes.

### X6. A blue screen (NotMyFault on the second client)

Files: `Layer8.Device/HealthCheck.cs`

It crashes a client. The last dump counts while it's inside the Blue screen window, and the script's Blue screen column says whether it still does.

### X7. An uninstall that runs 33 minutes

Files: `Layer8.Device/SystemInfo.cs`

### X8. Install Application's list, sized 211 ways

Files: `Layer8.Device/ApplicationInstall.cs`

It was a standalone copy of the list, for the hang fixed in 0.9.3.

### X9. A Dell and an HP pack, downloaded and extracted (1.1.2.24)

Files: `Layer8.DriverManager/DellDriverPack*`, `Layer8.DriverManager/HPDriverPack*`, `Layer8.DriverManager/Authenticode.cs`

The smallest Windows 11 x64 pack of each that Layer8 takes, into a test source folder (Driver Manager Options' source folder pointed at an empty folder while the wizards run, then back): Dell's Latitude 3300 .cab (790 MB; the Latitude 5455's is smaller but ARM64, which the wizard doesn't offer) and HP's VR Backpack G2 (sp113140, 510 MB, listed under Windows 11 64-bit, 21H2). Check the source folder in Options before each run: the pack list reads it when it opens. The Dell pack passes the hash from Dell's catalog and lands with its INF files, the HP SoftPaq runs elevated while Layer8 holds it locked and unpacks its INF files (HP's Softpaq Wrapper takes /s /e /f, and with the older -pdf -f -s -e it unpacked nothing), and both land in the folder with their .version file. 1.3 GB of downloads and more again extracted, so once, and again when their code changes.

Since 1.4.0, also the smallest Windows 11 x64 Dell .exe pack: it matches the catalog's SHA-256, carries a Dell signature Windows trusts, runs with `/s /e=` from a copy in a new `Layer8-run-*` folder under your temp folder (gone afterwards) while Layer8 holds the copy locked, exits 0, leaves .inf files, and lands in the source folder with its .version file. Layer8.log has "Dell pack ... unpacked into ..., exit code". A copy of the pack with one byte changed (in the download folder, under the same name) is refused by the hash check and never runs. Since 1.4.0.56 the refusal is in Layer8.log too, as a warning ("Dell driver pack ...: ... doesn't match the hash"). On DEV01 the console runs as the built-in Administrator (no Admin Approval Mode), so the packs elevate with no UAC prompt; before a release, run one pack as a normal domain admin and click Yes on the prompt.
