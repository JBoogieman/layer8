# Layer8 collectors

Two small scripts that put data ConfigMgr doesn't inventory into WMI classes, for hardware inventory to collect. Each is needed by one report only; every other Layer8 report works without them. Both are set up the same way.

| Collector | Report | WMI classes |
|---|---|---|
| [Layer8-BootAndCrash.ps1](Layer8-BootAndCrash.ps1) | Boot times and crashes | `Layer8_Boot`, `Layer8_Crash` |
| [Layer8-Battery.ps1](Layer8-Battery.ps1) | Battery health | `Layer8_Battery` |

## Boot and crash collector

[Layer8-BootAndCrash.ps1](Layer8-BootAndCrash.ps1) reads a device's last 30 days of boots and crashes from its event logs and puts them in two WMI classes, `Layer8_Boot` and `Layer8_Crash`, for hardware inventory to collect. It runs as SYSTEM, changes nothing on the device except those two classes, and works in Constrained Language Mode. `-Preview` shows what it would store without touching WMI. It's the same script layer8-reports shipped, so devices already running it need nothing new.

## Set it up

1. **Sign it, if your clients' PowerShell execution policy is All Signed** (Client Settings, Computer Agent). Sign a copy with your code-signing certificate, and keep the original unsigned:
   ```powershell
   $cert = @(Get-ChildItem Cert:\CurrentUser\My -CodeSigningCert)[0]
   Copy-Item .\Reports\Collector\Layer8-BootAndCrash.ps1 .\Layer8-BootAndCrash.signed.ps1
   Set-AuthenticodeSignature .\Layer8-BootAndCrash.signed.ps1 -Certificate $cert -TimestampServer http://timestamp.digicert.com
   ```
   The clients must trust the certificate: its issuer in Trusted Root Certification Authorities, and the certificate itself in Trusted Publishers (Group Policy can put it in both).
2. **Run it once on one device** (as an administrator), so its two classes exist there.
3. **Add the classes to hardware inventory:** Client Settings, Hardware Inventory, Set Classes, Add, Connect to that device's `root\cimv2`, and tick `Layer8_Boot` and `Layer8_Crash`.
4. **Run it every day with a configuration baseline:** a configuration item with one setting (setting type Script, data type String) whose discovery script is the collector (signed or not, as step 1 decided), not run with the logged-on user's credentials. Add a compliance rule that the value begins with `Layer8 boot and crash collector` (the line it prints when it finishes), reporting noncompliance when the setting isn't found, so a failed run shows. Put it in a baseline and deploy that to your devices on a daily schedule.

The site gets new boot data at each device's next hardware inventory, which Default Client Settings runs every 7 days. Until then the report says it has no boot data.

## Battery collector

[Layer8-Battery.ps1](Layer8-Battery.ps1) reads each battery's design capacity, today's full charge, cycle count, maker, serial number and chemistry from the battery driver's own figures (`root\wmi`: `BatteryStaticData`, `BatteryFullChargedCapacity`, `BatteryCycleCount`, the same place the Health Dashboard's Battery worn tile reads), and puts one instance per battery in `Layer8_Battery`, with `HealthPercent` worked out. It runs as SYSTEM, changes nothing on the device except that class, and works in Constrained Language Mode. `-Preview` shows what it would store without touching WMI.

Why not the stock classes: Battery (`Win32_Battery`) and Portable Battery (`Win32_PortableBattery`) are off in default hardware inventory, and on most laptops Windows leaves their capacity properties empty.

Set it up the same way as the boot and crash collector above, with these differences:

- **Step 2:** run it once on a **laptop**, so the device you connect to in step 3 has the class. A desktop or a VM creates the class too, but has no battery to check the output against.
- **Step 3:** tick `Layer8_Battery`.
- **Step 4:** a second configuration item in the same baseline is fine. Its compliance rule: the value begins with `Layer8 battery collector` (it prints `Layer8 battery collector: 1 battery, 87%`, or `: no battery` on a desktop).

Battery health changes slowly, so the weekly hardware inventory is plenty; the collector itself is cheap enough to run daily.
