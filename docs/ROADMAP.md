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

The last release, [1.8.0](https://github.com/JBoogieman/layer8/releases/tag/v1.8.0), made the [reports](../Reports/README.md) easier to read and the menus easier to scan:

- **Click a number and its list opens at the top,** with what you clicked and how many in its heading.
- **Easier to read:** a short intro, dates on one line, color on the words that need action, lists you can sort.
- **An icon for every action** in the Layer8 menus: the shape says which one, the color what kind.
- **Remote control sessions:** who connected to which device with ConfigMgr remote control, when, for how long, and what failed.
- **Shared computers, licences and people:** more in Users and devices and Software usage, for sites that lost the Asset Intelligence reports in 2609.

Before that, [1.7.0](https://github.com/JBoogieman/layer8/releases/tag/v1.7.0) took the reports from 15 to 60, with a Dashboard to open first and a list behind every number. [1.6.0](https://github.com/JBoogieman/layer8/releases/tag/v1.6.0) brought the first 15 reports (the separate layer8-reports project, moved in and rebuilt) and the menu that opens them. [1.5.0](https://github.com/JBoogieman/layer8/releases/tag/v1.5.0): Deployment Status, Why Isn't It Installed?, Install Application on many devices, scheduled restarts, Warranty, Free Up Space, new System Information tabs, and Dell's .exe driver packs. [1.3.0](https://github.com/JBoogieman/layer8/releases/tag/v1.3.0): Why Isn't It Patched?, Recent Sign-ins, tidier menus, and List Missing Updates and the Software Updates Compliance tab counting updates deployed without a group.

## Soon-ish

| Idea | What it would do |
|---|---|
| Warranty dates with your own key | Ship date, warranty end and days left in Warranty's columns, from Dell's or Lenovo's API with a key you get from them. Kept per user, encrypted, never in the settings export. Waits for a key to test with |
| LAPS from Microsoft Entra ID | Read Windows LAPS passwords backed up to Entra ID, not just AD |
| The last scan of an offline device | Read it from the site database (the SMS Provider doesn't keep it), for consoles that may read the database |

## Bigger ideas

| Idea | What it would do |
|---|---|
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
