# Layer8 roadmap

Where Layer8 might go next. These are ideas, not promises: Layer8 is built in spare time, for fun, and things move when they're ready and tested. Want something on here sooner, or something that isn't? [Open an issue](https://github.com/JBoogieman/layer8/issues) and say what it would save you.

## What stays true

- **Free and open source** (MIT). No paid tier, no license key, no sign-up.
- **Nothing phones home.** Layer8 talks to your site, your devices and your Active Directory, and nothing else unless you ask it to (driver pack catalogs, say).
- **Reading is safe.** Anything that changes a device, the site or AD says so and asks first.
- **Nothing ships untested.** Every build re-runs the whole regression suite against a real ConfigMgr lab ([REGRESSION.md](REGRESSION.md), [STATUS.md](STATUS.md)).
- **Take only what you want.** Features can be left out of the cab without building anything.

## Next up

Nothing is picked for the next release yet: the ideas below are the candidates.

Everything that was here before shipped in [1.5.0](https://github.com/JBoogieman/layer8/releases/tag/v1.5.0) (1.4.0 was never published, so its changes are in 1.5.0 too):

- **Dell's .exe driver packs:** downloaded and unpacked, each checked against Dell's signed catalog and Dell's signature first.
- **Why? from the dashboard:** the Missing updates and Not scanning tiles open Why Isn't It Patched? on their devices.
- **Columns for every status tool:** Online Status, BitLocker Status, Defender Status and Client Info sort and export like Quick Status.
- **Share your settings:** export and import Layer8 Settings.
- **Warranty:** each device's manufacturer, model and serial from hardware inventory, with a button that opens its warranty page at Dell, Lenovo or HP. No key and nothing sent anywhere; warranty dates with your own vendor key come later.
- **Check Pending Restart, dialed in:** every restart reason in sortable columns, ConfigMgr's deadline read from the client's own record, the updates and apps waiting on it, and the site's answer for offline devices.
- **Why can't Layer8 reach it?** Online Status checks DNS, the ports Layer8 uses, the WMI sign-in and C$, and says what to fix; INSTALL.md lists the firewall ports.
- **Restart later:** Restart Computer at a time you pick, the same moment on every device whatever its time zone; Cancel Restart removes it.
- **Processes and Registry in System Information:** see what's running and end a hung app (asks first), and browse the registry read-only.
- **Startup, Events and Client Settings in System Information:** what starts on its own (with Layer8's scheduled restart), the event logs' errors and warnings (Critical only for crashes), and what the ConfigMgr client got and which client setting won.
- **Deployment Status:** every device of a deployment and where it stands (success, in progress, error with what it means, requirements not met, unknown), with counts to click, Copy and Export, for apps, updates, baselines, packages and task sequences.
- **Why Isn't It Installed?** The twin of Why Isn't It Patched? for an application deployment: one verdict per device (no policy yet, requirements, content, a window or deadline, the install error, a restart) and what to do next. Read-only.
- **Free up disk space from the dashboard:** the Low disk tile deletes user profiles nobody has signed out of in 90 days (Windows' own delete, every profile named first) and clears the client cache.
- **Disk health and Battery worn tiles:** physical disks that say they're failing, and batteries holding less than 60% of their design charge.
- **Install Application on many devices:** pick an application or task sequence deployment and install or run it on a whole collection now, one row per device. A task sequence that can wipe a device asks for its name typed.
- **Fixes:** a stopped client service named in Check Pending Restart and List Missing Updates; offline devices' deployment times in Why Isn't It Patched?; Check Pending Restart's restart deadline on the device's clock; the Driver Manager wizards' first page can no longer be skipped.

Before that, [1.3.0](https://github.com/JBoogieman/layer8/releases/tag/v1.3.0): Why Isn't It Patched?, Recent Sign-ins, tidier menus, and List Missing Updates and the Software Updates Compliance tab counting updates deployed without a group.

## Soon-ish

| Idea | What it would do |
|---|---|
| Warranty dates with your own key | Ship date, warranty end and days left in Warranty's columns, from Dell's or Lenovo's API with a key you get from them. Kept per user, encrypted, never in the settings export. Waits for a key to test with |
| LAPS from Microsoft Entra ID | Read Windows LAPS passwords backed up to Entra ID, not just AD |
| The last scan of an offline device | Read it from the site database (the SMS Provider doesn't keep it), for consoles that may read the database |

## Bigger ideas

| Idea | What it would do |
|---|---|
| Fleet reports in the console | Boot times, blue screens and hardware trends by model ([layer8-reports](https://github.com/JBoogieman/layer8-reports) brought into Layer8) |
| Hardware lifecycle | Failure rates and age by model generation, to plan replacements on data |
| Driver packs on a schedule | Keep the source share current without opening a wizard, with every download still checked |
| Co-management view | Which workloads Intune owns on each device |
| A PowerShell module | Layer8's checks and actions from a script, on the same code the console uses |

## Trust and quality

| Idea | What it would do |
|---|---|
| Signed releases | A cab and MSI signed with a public code-signing certificate, so no "allow unsigned" setting is needed |
| Builds on every pull request | Automatic build and code scanning for every change |
| A nightly lab run | The regression suite on a schedule, not just before each build |
| An outside security review | A threat model, and a second pair of eyes on the code |
| Package managers | Install the MSI with winget or Chocolatey |

## Moonshots

Far-fetched on purpose. Some of these may never happen; all of them are fun to think about.

- **Ask your fleet:** type "which laptops blue-screened twice this month?" and get the answer, without writing WQL or CMPivot.
- **See trouble coming:** spot crashing models, and trends in disks and batteries across a fleet, before people feel it. (Failing disks and worn batteries on each device are on the dashboard since 1.5.)
- **Self-healing, with you in charge:** rules like "a client that stops reporting gets repaired", run only after you approve them.
- **A fleet map:** your sites and floors, with each device's health on it, live.
- **Layer8 for Intune:** the same right-click tools for devices managed in the cloud.
- **Layer8 on the web:** the dashboard and the fixes without installing the console.

## How to help

- Try it and [open an issue](https://github.com/JBoogieman/layer8/issues) with what broke, what's missing, or what you'd love.
- Found a security problem? See [SECURITY.md](../SECURITY.md) and report it privately.
- Want to build something? Open an issue first so we can talk it through.
