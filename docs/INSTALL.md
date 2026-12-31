# Installing Layer8

> **The short version.** Download `Layer8-<version>.cab` from [Releases](https://github.com/JBoogieman/layer8/releases). In the console, go to **Administration > Updates and Servicing > Console Extensions > Import Console Extension**, then **Approve Installation**, then **Install**. Right-click a device, and the **Layer8** menu is there. Upgrading is the same steps with the newer cab. The rest of this page covers the details, the MSI, and what to do when something doesn't work.

Layer8 can go into a ConfigMgr console two ways. Both put the same menus and windows in the console; they differ in how the files get there, who has to do what, and which sites allow them.

| | **Approved console extension** (`Layer8-<version>.cab`) | **MSI** (`Layer8.msi`) |
|---|---|---|
| What it is | A package you import into the site once. ConfigMgr then installs it on each console. | An installer you run on each computer that has the console, like any other app. |
| Who does what | A ConfigMgr admin imports and approves it once. Each console user clicks Install, or you make it required and it installs itself. | Whoever deploys software: `msiexec`, or an MECM application deployed to the admins' computers. |
| Works when **Only allow console extensions that are approved for the hierarchy** is on | **Yes.** This is the only way that does. | **No.** The console ignores it. |
| Where the files go | `AdminConsole\Extensions\<Layer8's ID>\<version>\` (Layer8's own folder) | Straight into the console's own folders: `AdminConsole\bin` and `AdminConsole\XmlStorage\Extensions` |
| Updating | Import the newer cab, approve it, consoles install it | Deploy the newer MSI; it replaces the old one |
| Removing | Uninstall on one console, or revoke approval to remove it from every console | `msiexec /x`, or uninstall the MECM application |
| Signing | Signed (needs a code-signing certificate the site trusts) or unsigned (needs a hierarchy setting) | Not needed |
| Shows in Add/Remove Programs | No | Yes |

**Which one?**

- If your site has **Only allow console extensions that are approved for the hierarchy** turned on, use the cab. The MSI won't load. Microsoft turns this setting on by default when a site is installed from the 2103 baseline; sites upgraded from older versions start with it off.
- If the setting is off, either works. The cab is still the better choice for a team: one approval, no software deployment, and every console gets the same version. The MSI is there for sites that would rather deploy it like any other app, and for development.
- **Never put both on the same console.** On a site that allows both, every Layer8 menu would show up twice.

To check the setting: **Administration > Site Configuration > Sites > Hierarchy Settings** (on the ribbon) > **General** tab.

![Hierarchy Settings, General tab: the two console extension settings](images/install-hierarchy-settings.png)

## How the console finds extensions

This is the part that explains everything else, including most problems.

When the console starts, it builds every right-click menu from XML files. For each place in the console (a *node*, such as Devices or Device Collections, each identified by a GUID), it reads two places:

```
AdminConsole\
├── bin\                                  the console's own DLLs
│   └── Layer8*.dll                       ← MSI puts Layer8's DLLs here
├── XmlStorage\Extensions\                old-style ("legacy") extensions
│   ├── Actions\                          ← ships empty with the console
│   │   └── <node GUID>\Layer8*.xml       ← MSI puts the menus here
│   └── Forms\Layer8*.xml                 ← MSI puts the windows here
└── Extensions\                           approved extensions, one folder each
    └── 3b900076-0ea8-46a7-b3b3-57bc7336c50f\    Layer8's extension ID
        └── <version>\
            ├── Actions\<node GUID>\*.xml ← cab's menus
            ├── Forms\*.xml               ← cab's windows
            └── bin\Layer8*.dll           ← cab's DLLs
```

- With **Only allow console extensions that are approved for the hierarchy** off, it reads both: everything in `XmlStorage\Extensions`, plus every approved extension installed on that console.
- With it on, it skips everything in `XmlStorage\Extensions` and reads approved extensions only.

Two details we found by testing, which Microsoft doesn't document:

- **The console only loads approved extensions while `XmlStorage\Extensions\Actions` exists.** The console installs it, empty. If it's missing, approved extensions silently don't load: in the lab, Layer8 and two one-item test extensions all disappeared, and creating the empty folder brought them all back. Uninstalling an MSI-based extension can delete it on the way out; the first Layer8.msi (0.1.0) did. See [Troubleshooting](#approved-layer8-installed-but-no-menus).
- **The console looks for DLLs in different places depending on the file.** Menus look in the extension's own `bin`, dialog pages look in `AdminConsole\bin`. The cab build script adjusts the paths in the cab's copies of the XML so both work. Nothing to do by hand; it only matters if you build your own cab another way.

---

## Way 1: Approved console extension (the cab)

### What you need

- **ConfigMgr current branch 2111 or later.** The Console Extensions node arrived in 2103, and the Import Console Extension wizard in 2111. Tested on 2509 and 2609 (console 5.2609.1050.1000).
- **The administration service (AdminService) working.** Microsoft lists it as a requirement: the console goes through it to import and install extensions.
- **A ConfigMgr admin account that can import and approve console extensions** for the import and approval (it's done once, by one admin). In the lab that was Full Administrator.
- **Local administrator rights on each console computer** for the install, because it writes into Program Files. Microsoft calls this out for required extensions, which install themselves when the console starts.
- **`AdminConsole\XmlStorage\Extensions\Actions` present** on each console. A normal console has it. To check, from PowerShell on the console's computer:

  ```powershell
  Test-Path "$(Split-Path (Split-Path $env:SMS_ADMIN_UI_PATH))\XmlStorage\Extensions\Actions"
  ```

  `True` is good. If it's `False`, see [Troubleshooting](#approved-layer8-installed-but-no-menus).
- **Signed or unsigned.** Pick one:

  | | Signed | Unsigned |
  |---|---|---|
  | You need | A code-signing certificate. The site server has to trust it: its root in **Trusted Root Certification Authorities**, and the certificate itself in **Trusted Publishers** (Local Computer stores). In the lab it went into both, and that's what made the import work. | **Hierarchy approved console extensions can be unsigned** turned on (Hierarchy Settings, General tab). |
  | Get the cab | Sign the released cab: `.\Customize-Layer8Cab.ps1 -Path Layer8-<version>.cab -CertificateThumbprint <thumbprint>` makes `Layer8-<version>-signed.cab`. Building from source, `.\tools\Build-Layer8Extension.ps1 -CertificateThumbprint <thumbprint>` signs as it builds. | The released cab as it is, or `.\tools\Build-Layer8Extension.ps1` |
  | Import wizard | Leave **Allow extension to be unsigned** cleared. | Tick **Allow extension to be unsigned**. |

  **Both the cab and the DLLs inside it have to be signed.** A signed cab with unsigned DLLs fails to import with *"Failed to verify the signature of the cab or its content."* Both scripts sign both.

  Microsoft recommends signed. Unsigned is fine for a lab or a quick trial. It means the site takes the cab's contents on trust from whoever imports it.

### Steps

**1. Get the cab.** Download `Layer8-<version>.cab` from [Releases](https://github.com/JBoogieman/layer8/releases), or build it (see [Building the packages](#building-the-packages)). The released cab is unsigned and has every feature. To sign it with your own certificate, leave features out, or both, run `Customize-Layer8Cab.ps1` from the same release first (see the table above and [Leaving features out](#leaving-features-out)).

**2. Import it.** In the console: **Administration > Updates and Servicing > Console Extensions**, then **Import Console Extension** on the ribbon. Browse to the cab. Tick **Allow extension to be unsigned** only for an unsigned cab. That box stays greyed out until **Hierarchy approved console extensions can be unsigned** is on (see the table above), so turn the setting on before you open the wizard. Click **Next** twice.

![Import Custom Console Extension Wizard, Select page](images/install-import-select.png)

The last page should say *"Custom extension was imported."*

![Import wizard completed successfully](images/install-import-done.png)

**3. Approve it.** Select **Layer8** in the list and click **Approve Installation**, then **Yes**. Importing a newer version of Layer8 resets this, so every new version needs approving again.

**4. Offer it to every console.** Two ways:

- **Enable Notifications.** The next time each admin opens the console, it tells them Layer8 is available, and they choose whether to install it.
- **Require Extension.** The next time each console opens, it installs Layer8 by itself (the user needs local administrator rights). Use this to put Layer8 on every console without anyone clicking.

Both are Microsoft's description. In the lab, notifications were enabled and Layer8 was installed with the Install button (step 5); neither prompt has been watched on a second console yet.

Click **Refresh**. The row should read **Approved: Yes**, **Enabled: Yes**, and for a signed cab **Signed: Yes** with **Unsigned Binaries Allowed: No**. The unsigned release cab reads **Signed: No** with **Unsigned Binaries Allowed: Yes**.

![Console Extensions node with Layer8 approved and enabled](images/install-console-extensions.png)

**5. Install it on this console.** Close any other console windows first. Still on Layer8, click **Install** (Local Extension group on the ribbon, or right-click Layer8), then **OK**. The console closes, and the extension installer runs. When it shows *"Update complete for extension 1 of 1"*, click **Close**, and the console reopens with Layer8 in it.

If **Install** is greyed out and **Uninstall** isn't, this console already has this version of Layer8, for example from a test build with the same version number. Click **Uninstall**, let the console reopen, then **Install**.

If another console window is still open, the installer stops with *"The feature update task requires that you close the Configuration Manager console"*. Close that window and click **Retry**.

![Extension installer finished](images/install-installer-done.png)

If the installer window isn't in front, look for it on the taskbar. Until you close it, starting the console says *"The Configuration Manager console is currently updating 1 or more console extensions and cannot be run at this time."*

**6. Check.** Right-click a device: the **Layer8** menu is there, with **Health Dashboard** at its top.

![A device's context menu, Layer8 open: Health Dashboard, then Status, Client Cycles, Fix, Power and Users, Security, Remote Tools and Reports](images/tour/device-menu.png)

### What the install does

- Copies the cab's files into `AdminConsole\Extensions\3b900076-0ea8-46a7-b3b3-57bc7336c50f\<version>\`, split into `Actions\<node GUID>\`, `Forms\` and `bin\`.
- Records the installed version in the registry: `HKLM\SOFTWARE\WOW6432Node\Microsoft\ConfigMgr10\AdminUI\Extensions\3b900076-0ea8-46a7-b3b3-57bc7336c50f`.
- Doesn't touch `AdminConsole\bin` or `XmlStorage\Extensions`.

The installer logs to `AdminConsole\AdminUILog\AdminUI.ExtensionInstaller.log`.

### Updating

Import the newer cab (same steps). It replaces the older version in the Console Extensions list, and resets it to not approved. Approve it, then install it on each console (or let notifications or Require Extension do that).

### Removing

| To remove it from | Do this |
|---|---|
| This console only | Select Layer8 > **Uninstall** (Local Extension group). |
| Every console, but keep it in the list for later | **Revoke Approval**. Consoles uninstall it the next time they start. |
| Every console, and the list | **Delete**. Consoles uninstall it the next time they start. |

The last two are Microsoft's description of those buttons. In the Layer8 lab, Uninstall and Delete have both been tried; consoles uninstalling it by themselves after a Delete hasn't been watched yet.

---

## Way 2: The MSI

### What you need

- **Only allow console extensions that are approved for the hierarchy turned off** (Hierarchy Settings, General tab). With it on, the console ignores everything the MSI installs, without an error.
- **The ConfigMgr console installed** on the computer. The MSI finds it through the registry (`HKLM\SOFTWARE\WOW6432Node\Microsoft\ConfigMgr10\Setup`, value `UI Installation Directory`) and refuses to install without it.
- **Local administrator rights**, or a deployment running as SYSTEM.

### Steps

From an elevated prompt:

```
msiexec /i Layer8.msi /qn
```

Then open the console and right-click a device to check.

To deploy it with MECM: create an application with an MSI deployment type from `Layer8.msi`, and deploy it to the computers your admins use the console on. The detection method comes from the MSI's product code.

An open console locks Layer8's DLLs, so the installer asks it to close, the same as clicking its X. A silent install running as SYSTEM can't reach a signed-in user's console. Then Windows replaces the files at the next restart, and msiexec returns 3010, which MECM treats as a soft reboot. (That's how Windows Installer handles locked files; the SYSTEM case hasn't been tested with Layer8 yet.)

### What the install does

- Copies `Layer8.dll`, `Layer8.Device.dll`, `Layer8.DriverManager.dll` and `Layer8.IniFileParser.dll` into `AdminConsole\bin`.
- Copies the menus into `AdminConsole\XmlStorage\Extensions\Actions\<node GUID>\`, and the windows into `AdminConsole\XmlStorage\Extensions\Forms\`.
- Adds **Layer8** to Add/Remove Programs.

### Updating and removing

A newer `Layer8.msi` upgrades an installed one in place. `msiexec /x Layer8.msi /qn`, or Add/Remove Programs, removes Layer8's files. It leaves the console's own `Extensions\Actions` and `Extensions\Forms` folders alone. The first Layer8.msi (0.1.0) deleted them, which broke approved extensions (see below).

---

## Upgrading

| You installed | To upgrade |
|---|---|
| The cab | Import the newer cab ([step 2](#steps)). It replaces the old version in the Console Extensions list and resets it to not approved, so **approve it again** (step 3). Then click **Install** on each console (step 5), or let **Enable Notifications** or **Require Extension** do that. |
| The MSI | Run the newer `Layer8.msi` (or deploy it with MECM). It upgrades the old one in place. |

Customized your cab with `-Exclude` or signed it yourself? Run `Customize-Layer8Cab.ps1` from the new release on the new cab the same way before you import it.

### Switching from the MSI to the cab

Never keep both on one console, because on a site that allows both, every menu shows up twice. On each console that has the MSI:

1. Close the console.
2. Uninstall the MSI: `msiexec /x Layer8.msi /qn`, Add/Remove Programs, or uninstall the MECM application.
3. Install the cab on that console ([Way 1](#way-1-approved-console-extension-the-cab), steps 4 and 5).

If you switch the other way, uninstall the cab first (**Uninstall** in the Console Extensions node).

If you're upgrading from the very first MSI (0.1.0), check the `XmlStorage\Extensions\Actions` folder afterwards: uninstalling that version deleted it, and approved extensions don't load without it ([fix](#approved-layer8-installed-but-no-menus)).

---

## Leaving features out

Some shops don't want every admin to have every tool: LAPS passwords, BitLocker recovery keys, or Restart Computer on a whole collection. You can leave features out of the package, so their menu items aren't there at all.

**From a release, no building:** download `Layer8-<version>.cab` and `Customize-Layer8Cab.ps1` from [Releases](https://github.com/JBoogieman/layer8/releases) into one folder, and from PowerShell in that folder:

```powershell
.\Customize-Layer8Cab.ps1 -Path .\Layer8-<version>.cab -Exclude LAPS, BitLockerKeys, RemoteControl
```

That makes `Layer8-<version>-custom.cab` next to the original. Add `-CertificateThumbprint <thumbprint>` to sign it in the same step (`-custom-signed.cab`). Then import it as in [Way 1](#way-1-approved-console-extension-the-cab). Customize it before your site's first import of that version: a site won't import the same version of Layer8 twice. If PowerShell won't run the script, run `Set-ExecutionPolicy -Scope Process Bypass` first; that only lasts until the window closes.

**Building from source:** both build scripts take the same `-Exclude`. It's the only way to leave features out of the MSI:

```powershell
.\tools\Build-Layer8Msi.ps1 -Exclude LAPS, BitLockerKeys, RemoteControl
.\tools\Build-Layer8Extension.ps1 -Exclude LAPS, BitLockerKeys, RemoteControl
```

Either way, the cab's description in the Console Extensions node says what it was built without.

| Feature | Menu items left out |
|---|---|
| `LAPS` | LAPS Password |
| `BitLockerKeys` | BitLocker Recovery Key (BitLocker Status stays: it shows no keys) |
| `RemoteControl` | Remote Desktop, Remote Assistance, PowerShell Session |
| `RestartComputer` | Restart Computer, Cancel Restart |
| `SendMessage` | Send Message |
| `WindowsSecurity` | Windows Security (Defender, firewall and BitLocker status; Suspend and Resume BitLocker; Defender quick scan) |
| `InstallUpdates` | Install Missing Updates |
| `InstallApplication` | Install Application |
| `ClientRepair` | Repair Client, Reset Policy, Turn Off Provisioning Mode |
| `RetryFailed` | Retry Failed Devices, Retry All Failed Deployments, Re-evaluate Non-compliant Devices, Redistribute Failed Content |
| `DeleteDeployment` | Delete (Monitoring > Deployments) |
| `CollectionMembership` | Add Devices from a List, Remove Devices from a List, Add Selected Items to Existing Device Collections |
| `QuickDeployment` | Quick Deployment |
| `Cleanup` | Clean Software Update Groups, Remove Retired Content |
| `DriverManager` | Driver Grabber, the driver package importers, Dell, HP and Lenovo driver packs |

An item goes from every menu it's on, and a menu left empty goes with it. The code is still in the DLLs, but without a menu item the console has no way to start it. The list lives in `tools\Layer8Features.ps1`, and the released `Customize-Layer8Cab.ps1` has it built in. A build stops if an item named there isn't on any menu, so a renamed menu item can't quietly stay in.

---

## The devices you manage

Layer8 goes only where the console is. Nothing is installed on the devices: Layer8 reaches them over the network as the account running the console, which needs to be a local administrator on them. Each device needs the ConfigMgr client, and its firewall has to let in what each tool uses:

| Layer8 tools | Windows Firewall rule group on the device |
|---|---|
| Client actions and client tools (Quick Status, Install Application, Find Software, BitLocker and Defender status, and so on) | Windows Management Instrumentation (WMI) |
| Restart SMS Agent Host Service, Browse C$, Client Logs, Browse ccmcache, Collect Client Logs, Client Log in CMTrace | File and Printer Sharing (port 445 and the admin shares) |
| Online Status | None of its own: it checks everything in this table that it can (see **Firewall ports** below). Ping needs File and Printer Sharing's Echo Request rules, but Online Status doesn't depend on it |
| Computer Management, Event Viewer, Services | Remote Event Log Management, Remote Service Management, COM+ Network Access |
| Recent Sign-ins | Remote Event Log Management, for its quick route: under a second a device. Without it, Recent Sign-ins finds the event log service's port closed (it asks over WMI) and reads the Security log's last 14 days over WMI instead: 8 to 25 s a device, depending on how busy its log is, and no further back than that log reaches. Unlocks need logon auditing, which is on by default |
| Remote Desktop | Remote Desktop, and Remote Desktop turned on |
| PowerShell Session | Windows Remote Management (WinRM turned on) |
| Remote Assistance | Remote Assistance, and the **Configure Offer Remote Assistance** policy |

Managed networks usually open WMI and File and Printer Sharing by Group Policy already, because ConfigMgr's own client push and remote tools need them. A device with WMI blocked shows **Online, but WMI is blocked** when it answers a ping or port 135 or 445, and **Offline, or its firewall blocks WMI** when it answers nothing: Windows blocks ping by default, so a fully firewalled device looks the same as one that's switched off.

### Firewall ports

The same list by port, from the console's computer to the device. **Online Status** checks each of these and says the first one that's blocking in its **What to fix** column, so it's the quickest way to find out what to ask the network or desktop team for.

| Port | Windows Firewall rule group | What needs it | Online Status column |
|---|---|---|---|
| ICMP echo (ping) | File and Printer Sharing (Echo Request) | Nothing; Online Status shows it if it answers | Ping (ms) |
| TCP 135, then a dynamic port (49152-65535) | Windows Management Instrumentation (WMI) | Almost every tool: client actions, Quick Status, System Information, Check Pending Restart, Restart Computer | WMI |
| TCP 445 | File and Printer Sharing | Browse C$, client logs, Collect Client Logs, Restart SMS Agent Host Service | Files (C$) |
| TCP 3389 | Remote Desktop | Remote Desktop | Remote Desktop |
| TCP 5985 | Windows Remote Management | PowerShell Session | PowerShell |
| TCP 2701 | Opened by the ConfigMgr client when Remote Control is on in client settings | ConfigMgr Remote Control | Remote Control |

Two things the ports don't cover, which Online Status also checks:

- **DNS.** Online Status looks the device up, then looks its address back up. If the address belongs to another computer (a stale DNS record), it says **Wrong computer**, because every other tool would be reading that other computer.
- **Rights.** Port 135 can be open and WMI still refuse you: **Access denied** means the account running the console isn't a local administrator on the device.

**LAPS Password** reads Active Directory, not the device, as the account running the console. For Windows LAPS, that account needs read access on the computers' OU (`Set-LapsADReadPasswordPermission`), and for an encrypted password it has to be in the group the LAPS policy names as authorized decryptors (Domain Admins unless the policy says otherwise). **Expire Now** also needs `Set-LapsADResetPasswordPermission`. Legacy LAPS uses its own (`Set-AdmPwdReadPasswordPermission`, `Set-AdmPwdResetPasswordPermission`).

**Driver Manager** works in the two folders set in Driver Manager Options: the driver source folder, where Dell, HP and Lenovo packs are extracted, and the driver package folder. Downloading and extracting run as the account running the console, which needs Modify on both. The Driver Package Importer then has ConfigMgr read the drivers and build the packages, and ConfigMgr does that as the SMS Provider's computer account (usually the site server's), not as you: that account needs **Full Control** on both folders, on the share and on the folder itself. Modify isn't enough. Use a normal share on a file server or the site server; an admin share such as `C$` only works if that account is an administrator on that computer.

For a lab client, `tools\Prepare-Layer8LabClient.ps1` opens all of these except the Remote Assistance policy. Run it elevated on the client.

---

## Troubleshooting

### Approved Layer8 installed, but no menus

Layer8 shows **Approved: Yes** and is installed on this console, and `SmsAdminUI.log` has a `Detected console extension 3b900076-…` line, but right-clicking a device shows no Layer8 menus. Any other approved extensions with menus are missing too.

The console only loads approved extensions while `AdminConsole\XmlStorage\Extensions\Actions` exists. Check, and put it back, from an elevated PowerShell on the console's computer:

```powershell
$ext = "$(Split-Path (Split-Path $env:SMS_ADMIN_UI_PATH))\XmlStorage\Extensions"
'Actions', 'Forms' | ForEach-Object { New-Item -ItemType Directory -Path (Join-Path $ext $_) -Force | Select-Object -ExpandProperty FullName }
```

Restart the console. The folders are empty on a stock console, and creating them changes nothing else. Uninstalling an MSI-based console extension can delete them, if the uninstall leaves them empty. The first Layer8.msi (0.1.0) did this.

### "Failed to verify the signature of the cab or its content"

The import wizard stops with this. One of:

- **The cab is signed but its DLLs aren't.** Rebuild with `-CertificateThumbprint`, which signs both.
- **The site server doesn't trust the signing certificate.** Put its root in **Trusted Root Certification Authorities** and the certificate in **Trusted Publishers** on the site server (Local Computer store), then import again.
- **The cab is unsigned and Allow extension to be unsigned wasn't ticked**, or the hierarchy setting that allows it is off.

### Layer8.msi installed, but no menus

**Only allow console extensions that are approved for the hierarchy** is on. Use the cab instead, or turn the setting off if your site's policy allows old-style extensions.

### Every Layer8 menu shows twice

Both the MSI and the approved extension are installed on this console, and the site allows old-style extensions. Remove one: `msiexec /x Layer8.msi /qn`, or Uninstall in the Console Extensions node.

### A Layer8 window says "Could not load file or assembly … Layer8….dll"

The cab was built without the path changes (an older build script, or built by hand). Rebuild it with `tools\Build-Layer8Extension.ps1`, import the new version and install it.

### "Error: …\Forms\..\bin\Layer8" in SmsAdminUI.log

The console writes this line when it opens a Layer8 window from an approved install. It's harmless: the window opens. You can ignore it.

### "Access denied" on the computer the console runs on

Client actions, System Information or Windows Security say **Access denied** for the console's own computer, while every other device works. Windows gives an administrator a limited token unless a program runs as administrator, and on its own computer Layer8 reaches the ConfigMgr client with the console's token. Other devices are reached over the network, where that limit doesn't apply to domain accounts. To use Layer8 on the console's own computer, open the console with **Run as administrator**. Layer8 says this in the error instead of a bare "Access denied".

### The Driver Package Importer says "The digest is not valid"

ConfigMgr's database refused the drivers. `SMSProv.log` on the site server has the database's own error. A known cause is a site database on SQL Server 2022 at compatibility level 160, which ConfigMgr supports only from version 2603: there every driver import fails, the console's own included, and `SMSProv.log` shows `sp_SetupCIContent` with *"Conversion failed when converting the nvarchar value … to data type int"*. Microsoft recommends level 150 for SQL Server 2022 ([supported SQL Server versions](https://learn.microsoft.com/intune/configmgr/core/plan-design/configs/support-for-sql-server-versions)). To check it, run `SELECT name, compatibility_level FROM sys.databases` on the site database server. Changing it is `ALTER DATABASE [CM_<site code>] SET COMPATIBILITY_LEVEL = 150`. A package with refused drivers isn't marked as imported, so the next import offers it again.

### The device properties tabs come from ConfigMgr Quick Tools

Layer8 and ConfigMgr Quick Tools have their own names, IDs and DLLs, so they can sit in the same console. The one overlap: both replace the device properties form, so with both installed, whichever was installed last supplies the extra tabs.

### Where to look

| Log | What's in it |
|---|---|
| `%LOCALAPPDATA%\Layer8\Logs\Layer8.log` | Layer8 itself. The first line of each console session shows which Layer8 version loaded. |
| `AdminConsole\AdminUILog\SmsAdminUI.log` | The console. Lines starting `Detected console extension` show which approved extensions it found. |
| `AdminConsole\AdminUILog\AdminUI.ExtensionInstaller.log` | Installing approved extensions on this console. |

### Layer8's own log and settings

Layer8 writes a CMTrace-format log to `%LOCALAPPDATA%\Layer8\Logs\Layer8.log`. Each console session starts with a line showing the Layer8, console and .NET versions. The log rolls over to `Layer8.lo_` at 2 MB, the same way ConfigMgr's own logs do.

For more detail, set the log level to `Debug` in Layer8 Settings, or from a prompt (it's picked up within a few seconds, no console restart):

```
reg add HKCU\SOFTWARE\Layer8 /v LogLevel /d Debug /f
```

Use `Debug`, `Info` (the default), `Warn` or `Error`.

The other settings are in the same key, and on Layer8 Settings' pages:

| Setting | Default | Registry value |
|---|---|---|
| Health Dashboard: low disk | 10 GB | `LowDiskGB` |
| Health Dashboard: long uptime | 14 days | `LongUptimeDays` |
| Health Dashboard: not reporting | 7 days | `NotReportingDays` |
| Health Dashboard: blue screens | 14 days | `BlueScreenDays` |
| Health Dashboard: not scanning | 14 days | `NotScanningDays` |
| Health Dashboard: oldest Windows build | 26100 (or a build and update, such as 26100.4652) | `WindowsBuild` |
| AD Cleanup Report: stale after | 90 days (ConfigMgr's own default for AD System Discovery's logon filter and Delete Aged Discovery Data) | `ADNotSeenDays` |
| AD Cleanup Report: the OU Move to OU offers first | The last one a move used, or a distinguished name typed there | `ADMoveTo` |

### Verbose console logging

To see in `SmsAdminUI.log` which menus the console builds, set its logging to verbose. In `AdminConsole\bin\Microsoft.ConfigurationManagement.exe.config`, change `switchValue="Error"` to `switchValue="Verbose"` on the `SmsAdminUISnapIn` source. Then restart the console, and change it back afterwards, because the log grows quickly.

---

## Building the packages

On a computer with the ConfigMgr console and Visual Studio (.NET desktop development workload), from PowerShell in the repo:

```powershell
.\tools\Build-Layer8Msi.ps1                       # builds the DLLs and Build\Installer\Release\Layer8.msi
.\tools\Build-Layer8Extension.ps1                 # Build\Extension\Layer8-<version>.cab, unsigned
.\tools\Build-Layer8Extension.ps1 -CertificateThumbprint <thumbprint>   # signed: Layer8-<version>.<build>.cab
```

The first build downloads the WiX Toolset and Microsoft's .NET security analyzers from nuget.org; after that it builds without a network. A finding from the security analyzers stops the build ([CONTRIBUTING.md](../CONTRIBUTING.md#testing) says what to do about one).

`Build-Layer8Extension.ps1` packages the DLLs that `Build-Layer8Msi.ps1` built, so run that first. The certificate has to be a code-signing certificate in your `CurrentUser\My` or `LocalMachine\My` store. Signing uses a timestamp server (`-TimestampServer`, DigiCert's by default), so the computer needs internet access while it signs. Both scripts take `-Exclude` (see [Leaving features out](#leaving-features-out)).

`Build-Layer8Extension.ps1` also writes `Build\Extension\Customize-Layer8Cab.ps1`: `tools\Customize-Layer8Cab.ps1` with `tools\Layer8Features.ps1` built in, so it works on its own. Run unsigned, it puts the three files a GitHub release takes in `Build\Release\<version>`: `Layer8.msi` (if `Build-Layer8Msi.ps1` built the same version), the cab, and that copy of the script. Upload everything in that folder.

The version comes from `SharedAssemblyInfo.cs`. Bump it for each cab you import into a site: a site won't import the same version of Layer8 again. A signed cab's name has the whole version (`Layer8-1.1.0.11.cab`), so each test build keeps its own file. An unsigned cab is named as a release takes it (`Layer8-1.1.0.cab`).
