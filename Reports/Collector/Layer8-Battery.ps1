<#
.SYNOPSIS
    Layer8 battery collector. Puts each battery's design capacity, current full charge, cycle count and health into
    one WMI class, root\cimv2 Layer8_Battery, so ConfigMgr hardware inventory can collect it.

.DESCRIPTION
    Meant to run on each client as SYSTEM, once a day, from a configuration baseline (the same way as the boot and
    crash collector). It changes nothing on the device except its own class, which it replaces in full on every run.

    Why a collector: the stock inventory classes (Win32_Battery, Win32_PortableBattery) are off by default, and on
    most laptops Windows leaves their capacity properties empty. The real figures are in root\wmi, where the battery
    driver puts them, and that's where Layer8's Health Dashboard reads them too:
      BatteryStaticData           DesignedCapacity (mWh), ManufactureName, DeviceName, SerialNumber, Chemistry
      BatteryFullChargedCapacity  FullChargedCapacity (mWh)
      BatteryCycleCount           CycleCount (not every battery reports it)
    The three are matched on InstanceName, one instance per battery.

    Layer8_Battery: one instance per battery. HealthPercent = FullChargedCapacity / DesignedCapacity, rounded; it can
    read a little over 100 on a new battery. Empty when the battery doesn't give a design capacity.

    A desktop or a virtual machine has no battery: the class is still created, with no instances, so hardware
    inventory reports "no battery" instead of "no data".

    Works in Constrained Language Mode: CIM cmdlets only, mofcomp.exe for the class.

.PARAMETER Preview
    Show what would be stored, as objects, and don't touch WMI.

.EXAMPLE
    .\Layer8-Battery.ps1 -Preview
.EXAMPLE
    .\Layer8-Battery.ps1
#>
param(
    [switch]$Preview
)

$ErrorActionPreference = 'Stop'
$Namespace = 'root/cimv2'

# The class, as hardware inventory will see it. Changing a property here changes the schema: the script notices that
# the installed class differs and recreates it (its instances are rewritten on every run anyway).
$BatteryProperties = 'BatteryId', 'DeviceName', 'Manufacturer', 'SerialNumber', 'Chemistry', 'DesignedCapacity', 'FullChargedCapacity', 'CycleCount', 'HealthPercent'
$Mof = @'
#pragma namespace("\\\\.\\root\\cimv2")
#pragma deleteclass("Layer8_Battery", NOFAIL)

[Description("Layer8: one battery per instance, from the battery driver's figures in root\\wmi. See github.com/JBoogieman/layer8")]
class Layer8_Battery
{
    [key] string BatteryId;
    string   DeviceName;
    string   Manufacturer;
    string   SerialNumber;
    string   Chemistry;
    uint32   DesignedCapacity;
    uint32   FullChargedCapacity;
    uint32   CycleCount;
    uint32   HealthPercent;
};
'@

# ---------------------------------------------------------------------------------------------------------------
# Reading the battery driver's classes

# Instances of a root\wmi battery class, or none. Some drivers don't implement every class and answer "Not supported".
function Read-BatteryClass([string]$Class)
{
    @(Get-CimInstance -Namespace 'root/wmi' -ClassName $Class -ErrorAction SilentlyContinue | Where-Object { $_ })
}

# Index by InstanceName, the one key the three classes share.
function Get-ByInstance($Rows)
{
    $map = @{}
    foreach ($r in $Rows) { if ($r.InstanceName -and -not $map.ContainsKey($r.InstanceName)) { $map[$r.InstanceName] = $r } }
    $map
}

# Chemistry is four ASCII letters packed into a number, lowest byte first ("LION", "LiP ", "PbAc"). Readable names for
# the common ones; anything else shows its letters.
function ConvertFrom-Chemistry($Value)
{
    if ($null -eq $Value) { return $null }
    $n = [uint32]$Value
    if ($n -eq 0) { return $null }
    $text = ''
    foreach ($shift in 0, 8, 16, 24) {
        $b = ($n -shr $shift) -band 0xFF
        if ($b -ge 32 -and $b -le 126) { $text += [string][char]$b }
    }
    $text = $text.Trim()
    switch -regex ($text) {
        '^(LION|Li-I|LI-I)$' { return 'Lithium-ion' }
        '^(LiP|LIP|LiPo|LIPO)$' { return 'Lithium-polymer' }
        '^(NiMH|NIMH)$' { return 'Nickel-metal hydride' }
        '^(NiCd|NICD)$' { return 'Nickel-cadmium' }
        '^(PbAc|PBAC)$' { return 'Lead-acid' }
    }
    if ($text) { $text } else { $null }
}

# A capacity or count as a whole number, or $null when the driver gave nothing usable.
function Get-Whole($Value)
{
    if ($null -eq $Value) { return $null }
    $n = [int64]$Value
    if ($n -le 0 -or $n -gt 4294967295) { return $null }
    [uint32]$n
}

function Get-Text($Value)
{
    if ($null -eq $Value) { return $null }
    $t = ([string]$Value).Trim()
    if ($t) { $t } else { $null }
}

$static = Get-ByInstance (Read-BatteryClass 'BatteryStaticData')
$full   = Get-ByInstance (Read-BatteryClass 'BatteryFullChargedCapacity')
$cycles = Get-ByInstance (Read-BatteryClass 'BatteryCycleCount')

# Every battery any of the three classes knows about.
$ids = @(@($static.Keys) + @($full.Keys) + @($cycles.Keys) | Sort-Object -Unique)

$rows = @(foreach ($id in $ids) {
    $s = $static[$id]
    $designed = if ($s) { Get-Whole $s.DesignedCapacity } else { $null }
    $charged  = if ($full[$id]) { Get-Whole $full[$id].FullChargedCapacity } else { $null }
    $count    = if ($cycles[$id]) { Get-Whole $cycles[$id].CycleCount } else { $null }
    $health   = $null
    # A cast rounds to the nearest whole number. [math]::Round would be simpler, but Constrained Language Mode blocks it.
    if ($designed -and $charged) { $health = [uint32](100.0 * $charged / $designed) }
    New-Object PSObject -Property ([ordered]@{
        BatteryId           = $id
        DeviceName          = if ($s) { Get-Text $s.DeviceName } else { $null }
        Manufacturer        = if ($s) { Get-Text $s.ManufactureName } else { $null }
        SerialNumber        = if ($s) { Get-Text $s.SerialNumber } else { $null }
        Chemistry           = if ($s) { ConvertFrom-Chemistry $s.Chemistry } else { $null }
        DesignedCapacity    = $designed
        FullChargedCapacity = $charged
        CycleCount          = $count
        HealthPercent       = $health
    })
})

if ($Preview) {
    if ($rows.Count) { $rows } else { 'No battery: nothing in root\wmi BatteryStaticData, BatteryFullChargedCapacity or BatteryCycleCount.' }
    return
}

# ---------------------------------------------------------------------------------------------------------------
# Writing to WMI

# Create or recreate the class when it's missing or doesn't have exactly the properties above.
function Test-Class([string]$Name, [string[]]$Expected)
{
    $class = Get-CimClass -Namespace $Namespace -ClassName $Name -ErrorAction SilentlyContinue
    if (-not $class) { return $false }
    $have = @($class.CimClassProperties | ForEach-Object { $_.Name } | Sort-Object) -join ','
    $have -eq (@($Expected | Sort-Object) -join ',')
}

if (-not (Test-Class 'Layer8_Battery' $BatteryProperties)) {
    $mofFile = Join-Path $env:TEMP 'Layer8-Battery.mof'
    Set-Content -Path $mofFile -Value $Mof -Encoding Unicode
    $output = mofcomp.exe $mofFile 2>&1
    $exit = $LASTEXITCODE
    Remove-Item $mofFile -ErrorAction SilentlyContinue
    if ($exit -ne 0) { throw "mofcomp failed ($exit): $($output -join ' ')" }
}

# Only the properties that have a value: WMI leaves the rest empty.
function Write-Instance([string]$Class, $Row)
{
    $values = @{}
    foreach ($p in $Row.PSObject.Properties) {
        if ($null -ne $p.Value -and $p.Value -ne '') { $values[$p.Name] = $p.Value }
    }
    New-CimInstance -Namespace $Namespace -ClassName $Class -Property $values | Out-Null
}

Get-CimInstance -Namespace $Namespace -ClassName Layer8_Battery | Remove-CimInstance
foreach ($row in $rows) { Write-Instance 'Layer8_Battery' $row }

if (-not $rows.Count) {
    'Layer8 battery collector: no battery'
} else {
    $parts = @($rows | ForEach-Object { if ($null -ne $_.HealthPercent) { "$($_.HealthPercent)%" } else { 'health unknown' } })
    "Layer8 battery collector: $($rows.Count) $(if ($rows.Count -eq 1) { 'battery' } else { 'batteries' }), $($parts -join ', ')"
}
