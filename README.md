# Layer8

Free, open-source right-click actions for the ConfigMgr (MECM) console. Because it's always layer 8.

![Right-click a collection, Layer8, Status, Quick Status: one row per device with who's signed in, uptime, free space, IP address and client version](docs/images/readme-quick-status.gif)

Right-click a device or a collection, pick **Layer8**, and check or fix every device in it from one window: who's signed in, why it isn't patched, pending restarts, client repair, LAPS passwords, BitLocker keys, and more. Nothing gets installed on the devices.

## Quick start

1. Download `Layer8-<version>.cab` from [Releases](https://github.com/JBoogieman/layer8/releases).
2. In the console: **Administration > Updates and Servicing > Console Extensions > Import Console Extension**, and pick the cab. It's unsigned, so tick **Allow extension to be unsigned** (that box needs **Hierarchy approved console extensions can be unsigned** turned on first, in Hierarchy Settings).
3. Select **Layer8**, then **Approve Installation**.
4. Click **Install**. The console closes, installs it and reopens.
5. Right-click a device: the **Layer8** menu is there.

That's the approved console extension, and it's the right choice for most sites. There's also an MSI. [INSTALL.md](docs/INSTALL.md) explains both, with screenshots, signing the cab, rolling it out to every console, and what to do when the menus don't show up.

**Reports (optional):** download `Layer8-Reports-<version>.zip` too, unzip it, and run `.\Reports\Deploy-Layer8Reports.ps1 -SiteServer <your site server>`. It finds your reporting point and asks before it uploads anything ([details](Reports/README.md#install)).

## Upgrading

- **Cab:** import the newer cab the same way, **approve it again** (every new version needs approving), then click **Install** on each console, or let **Enable Notifications** or **Require Extension** do it.
- **MSI:** run the newer `Layer8.msi`. It upgrades the old one in place.

Moving from the MSI to the cab? [Here's how](docs/INSTALL.md#switching-from-the-msi-to-the-cab). Don't keep both on one console: every menu would show up twice.

## Is it safe?

- **It reads first and asks before it changes anything.** Anything that changes a device, the site or Active Directory says so first. Bigger changes, like restarting a lot of devices or deleting AD objects, make you type the count, and they're capped.
- **Nothing is installed on your devices.** Layer8 lives in the console and reaches devices over the network, using the rights of the person running the console ([what the devices need](docs/INSTALL.md#the-devices-you-manage)).
- **Nothing phones home.** Layer8 only talks to your site, your devices and your AD. It contacts a vendor only when you ask it to, for example to download a driver pack catalog.
- **Take only what you want.** Leave out LAPS, BitLocker keys, remote control or other features from the cab, without building anything ([how](docs/INSTALL.md#leaving-features-out)).
- **Tested in a real lab.** Every release re-runs the whole regression suite against a ConfigMgr 2609 lab. [STATUS.md](docs/STATUS.md) lists what's been tested and what hasn't.

## What's in it

Each item links to [the tour](docs/TOUR.md), which has a screenshot and the details.

- **[Health Dashboard](docs/TOUR.md#health-dashboard):** one live pass over a collection, with tiles for offline devices, pending restarts, low disk, failing disks, BitLocker off, Defender issues, blue screens, missing updates, broken clients and worn batteries. Click a tile to see just those devices, then fix them from the same window, down to freeing disk space by deleting old user profiles.
- **[Status, Client Cycles and Fix](docs/TOUR.md#one-row-per-device), on a device or a whole collection:** Quick Status, Recent Sign-ins, Why Isn't It Patched?, Warranty, Find Software, missing updates, pending restarts, the eight client cycles, policy resets, cache cleanup, client repair, restarts, installing an app or running a task sequence on all of them, and more. You get one answer per device, plus Run Again on Failed and Export.
- **[One device](docs/TOUR.md#one-device):** System Information (hardware, programs, updates, services, what starts at boot and sign-in, processes, sign-ins, errors in the event logs, the ConfigMgr client's settings and the registry, without remoting in), Windows Security, LAPS Password, BitLocker Recovery Key, Install Application, and Remote Tools (Remote Desktop, C$, client logs, CMTrace and more).
- **[AD Cleanup Report](docs/TOUR.md#ad-cleanup-report):** your domain's computer objects beside the site's device records: stale, disabled, missing from AD, or no client.
- **[Deployments](docs/TOUR.md#deployments) and [collections](docs/TOUR.md#collections):** Deployment Status (every device and where it stands, exportable), Why Isn't It Installed?, Retry Failed Devices, Copy Failed Devices with error codes, Quick Deployment, and Add or Remove Devices from a List.
- **[Driver packages](docs/TOUR.md#driver-packages):** Dell (.cab and .exe), HP and Lenovo driver packs, the Driver Grabber and the importers.
- **Error Lookup**, and **[Layer8 Settings](docs/TOUR.md#settings)** for how many devices to contact at once, thresholds and logging, exported to one file so every admin's console matches.
- **[Reports](Reports/README.md):** 61 free SSRS reports for management and for you, built only on the site database's own views with ConfigMgr's role-based access: a dashboard to open first, an executive summary, client health, patching, application deployments, Windows releases, BitLocker and TPM, installed software, hardware age and a replacement forecast, battery health, pending restarts, restarts and uptime, Microsoft 365 Apps, power and usage hours, startup programs, software usage, failing disks, driver problems, why clients fail, Defender health, risky services and Windows features, software out of support, known exploited vulnerabilities, failing apps, installed updates, stopped services, Secure Boot certificates, monitors, virtual machines, update windows, slow collections, site health, who changed what, device record cleanup and more. Click a number, a program or a person in one to open the list behind it. A script next to them turns a weekly Tenable scan into a [plan](Reports/README.md#scan-action-plan): what to fix, on which devices, and what the site already has for it. The reports install into your existing reporting point with one script, and **Layer8 > Reports** on a device or collection opens them already filtered. Optional and a separate download, so nothing changes if you only want the console tools. Only want the reports, with no product name on them? [ConfigMgr Reports](https://github.com/JBoogieman/configmgr-reports) is the same reports on their own, unbranded (all but Boot times and crashes, which needs Layer8's collector).

![Right-click All Systems, Layer8, Health Dashboard: tiles count what needs attention; click BitLocker off to see just those two devices, then open Windows Security for one to see why](docs/images/readme-health-dashboard.gif)

![The Executive summary report: tiles for client health, patched, Windows 11 and BitLocker against their targets, devices not seen in 30 days, and charts of Windows releases and client status](docs/images/reports-executive-summary.png)

## More

| | |
|---|---|
| [INSTALL.md](docs/INSTALL.md) | Both ways to install, what the devices need, logs and troubleshooting |
| [TOUR.md](docs/TOUR.md) | Every feature, with screenshots |
| [STATUS.md](docs/STATUS.md) | What's been tested, what hasn't, known rough edges |
| [ROADMAP.md](docs/ROADMAP.md) | What might come next |
| [CONTRIBUTING.md](CONTRIBUTING.md) | Building from source, the developer install and testing |
| [SUPPORT.md](SUPPORT.md) | Where to ask, report a bug or request a feature |
| [SECURITY.md](SECURITY.md) | Report a security problem privately |
| [Reports/README.md](Reports/README.md) | The reports: what each shows, installing them, and running their queries in SSMS |

## Get help

- **Question?** Ask in [Discussions](https://github.com/JBoogieman/layer8/discussions/categories/q-a).
- **Something broken?** [Open a bug report](https://github.com/JBoogieman/layer8/issues/new?template=bug_report.yml).
- **Security problem?** [Report it privately](https://github.com/JBoogieman/layer8/security/advisories/new), not in an issue.

[SUPPORT.md](SUPPORT.md) has the details, and the answers to the common install problems.

## A spare-time project

Layer8 is built and tested by one person in spare time. It's free and provided as is, without warranty (see [LICENSE](LICENSE)), and there's no promised support or timeline. Issues, questions and pull requests are welcome and get read. Layer8 acts with your ConfigMgr and Active Directory rights, so try each release in a lab or on a small collection before you roll it out.

## Credits and license

Layer8 is based on [ConfigMgr Quick Tools](https://github.com/Flowman/ConfigMgr-Quick-Tools) by Peter Szalatnay, and has its own names and IDs, so the two can sit in the same console. It's an independent project and isn't affiliated with Microsoft or Recast Software. Released under the MIT license; see [LICENSE](LICENSE).

AI was used to help bring this vision to life.
