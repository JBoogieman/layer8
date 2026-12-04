# Contributing to Layer8

Thanks for wanting to help. Layer8 is a spare-time project, so the way in is simple: talk first, keep changes small, and test them in a real console.

## A spare-time project

Layer8 is built by one person in spare time, for fun. Help is welcome, and so is "no thanks, that's not for me":

- Issues and pull requests get read, but replies come when they come. There's no promised support, response time or release date.
- What gets merged, and when, is the maintainer's call. A no is about fit, not about you.
- Layer8 is provided as is, without warranty (see [LICENSE](LICENSE)). It acts with your ConfigMgr and Active Directory rights, so try each release in a lab or on a small collection first.
- Be decent to each other: see the [code of conduct](CODE_OF_CONDUCT.md).

## Before you write code

**Open an issue first** for anything bigger than a typo, and say what it would save an admin. That way we agree on the shape before you spend an evening on it. The [roadmap](docs/ROADMAP.md) lists what's already planned.

**Found a security problem?** Don't open an issue. Use **Report a vulnerability** on the Security tab ([SECURITY.md](SECURITY.md)).

## What a good change looks like

- **Small.** One fix or one feature per pull request, in commits that each do one thing and say why.
- **Safe by default.** Reading is fine; anything that changes a device, the site or Active Directory says so and asks first. Passwords and recovery keys never go to the log, and never stay on the clipboard.
- **Careful with what comes from outside.** Device names, WMI values, file names from a device or a vendor catalog, and anything typed are checked before they go into a path, a query or a command line. `Layer8/Utility.cs` has the helpers (`ComputerName`, `IsInside`, `SafeName`, `IsPlainFileName`, `WqlText`, `LoadXml`).
- **Plain words.** Menu items, messages and docs say what happens in everyday language, without jargon.
- **Like the code around it.** .NET Framework 4.8, C# 7, WinForms. Every console entry point goes through `SafeAction`.

## Building and trying it

1. Install the ConfigMgr console and Visual Studio with the .NET desktop development workload (.NET Framework 4.8).
2. Open `Layer8.sln` and build.

Console references resolve automatically (see `Directory.Build.props`). If your console is installed somewhere unusual, build with `-p:ConfigMgrConsoleBin=<path to AdminConsole\bin>`.

Every build runs Microsoft's .NET security analyzers (`Microsoft.CodeAnalysis.NetAnalyzers`, pinned in `Directory.Build.props` and downloaded from nuget.org the first time), and a security finding stops it. Nothing they add ships. `tools\Test-Layer8Regression.ps1` lists their results and checks the scripts in `tools` as well ([Testing](#testing)).

To build the packages, run `tools\Build-Layer8Msi.ps1` (everything in Release, then `Build\Installer\Release\Layer8.msi`; the first run downloads the WiX Toolset from nuget.org), then `tools\Build-Layer8Extension.ps1` for `Build\Extension\Layer8-<version>.cab` (add `-CertificateThumbprint` to sign it). [INSTALL.md](docs/INSTALL.md#building-the-packages) has more on both.

### Developer install

From an elevated PowerShell with the console closed, run `tools\Install-Layer8Dev.ps1`. It builds Layer8, copies it into the console's folders and records every file it placed; `tools\Uninstall-Layer8Dev.ps1` removes exactly those files. In a lab, `tools\New-Layer8LabTestData.ps1` creates a test app, an app that always fails (for Retry Failed Devices) and a fake BitLocker recovery key to test against (`-Remove` deletes them). Don't use it on a machine where the MSI is installed: both put the same files in the same places, so uninstall one before using the other. If PowerShell blocks the script, run it as `powershell -ExecutionPolicy Bypass -File tools\Install-Layer8Dev.ps1`.

The developer install puts Layer8 in the same places as the MSI, so the console ignores it too while **Only allow console extensions that are approved for the hierarchy** is ticked (Administration > Site Configuration > Sites > Hierarchy Settings > General). Uninstalling it leaves the console's own `XmlStorage\Extensions\Actions` and `Forms` folders in place: the console needs `Actions` to load approved extensions.

## Testing

Nothing ships untested, and every build re-runs the old tests, not only the new one:

1. Build with `tools\Build-Layer8Msi.ps1`. Microsoft's .NET security analyzers run in the build, and a security finding stops it. Fix it; if it's a false positive, suppress it on the one member it's about, saying why it's safe: `[SuppressMessage("Security", "CA5351", Justification = "...")]`. Never switch a rule off.
2. Run `tools\Test-Layer8Regression.ps1` on a lab with a console and at least one client. It prints PASS or FAIL for each check, and its Changes section names the console steps your change touches. Its Security section also checks the scripts in `tools`, with two modules you install once (it says so if they're missing):

   ```powershell
   Install-Module PSScriptAnalyzer -RequiredVersion 1.25.0 -Scope CurrentUser
   Install-Module InjectionHunter -RequiredVersion 1.0.0 -Scope CurrentUser
   ```

3. Do those steps from [REGRESSION.md](docs/REGRESSION.md).
4. Say in the pull request what you tested and on what (ConfigMgr version, Windows on the devices).

If your change adds something the script can check, add a check for it.

## Pull requests

Target the `next` branch, not `master`. `master` only moves for releases. Fill in the template, and expect questions: they're about making it fit, not about whether you're welcome.

## License

Layer8 is MIT licensed. By sending a pull request you confirm the contribution is yours to give (you wrote it, or you have the right to share it), and you agree it's released under the same MIT license.
