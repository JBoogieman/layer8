# Key services off: devices where a service Windows, security or ConfigMgr needs is disabled. Build-Layer8Reports.ps1 turns this into Rdl\Key services off.rdl.
@{
    Name        = 'Key services off'
    Description = 'Devices where a service that Windows, security or ConfigMgr needs is disabled, or set to Manual when it has to start by itself, and what stops working without it. Click a number for its devices. Shows how services are set to start, not whether they are running now.'
    Parameters  = @(
        @{ Name = 'Filter'; Prompt = 'Service'; Default = 'All'
           Values = @(@('All', 'Any key service'), @('AnySecurity', 'Any security service'), @('AnyUpdate', 'Any update service'), @('CcmExec', 'ConfigMgr client'), @('Winmgmt', 'Windows Management Instrumentation'), @('gpsvc', 'Group Policy Client'), @('Schedule', 'Task Scheduler'), @('mpssvc', 'Windows Defender Firewall'), @('WinDefend', 'Microsoft Defender Antivirus'), @('EventLog', 'Windows Event Log'), @('CryptSvc', 'Cryptographic Services'), @('wuauserv', 'Windows Update'), @('UsoSvc', 'Update Orchestrator'), @('BITS', 'Background Intelligent Transfer'), @('TrustedInstaller', 'Windows Modules Installer'), @('msiserver', 'Windows Installer'), @('W32Time', 'Windows Time'), @('Dnscache', 'DNS Client'), @('LanmanWorkstation', 'Workstation'), @('Netlogon', 'Netlogon')) }
        @{ Name = 'StartType'; Prompt = 'Set to'; Default = 'Any'
           Values = @(@('Any', 'Off or on Manual'), @('Off', 'Off'), @('Manual', 'On Manual')) }
    )
    DataSets    = @(
        @{
            Name      = 'Tiles'
            Query     = 'KeyServices\Services.sql'
            Show      = 'Tiles'
            Tiles     = @(
                @{ Name = 'Devices'; Expr = 'Max(Fields!AllDevices.Value, "Tiles")'; Caption = 'Devices'; NoData = '-'; Drill = @{ Report = 'Client health'; Params = @{ Filter = 'All' } } }
                @{ Name = 'Reporting'; Expr = 'Max(Fields!Reporting.Value, "Tiles")'; Caption = 'Reporting services'; NoData = '0' }
                @{ Name = 'WithProblem'; Expr = 'Max(Fields!WithProblem.Value, "Tiles")'; Caption = 'With a key service off'; Target = 0; Amber = 5; LowerIsBetter = $true; NoData = 'no data'; Drill = @{ Self = @{ Filter = 'All'; StartType = 'Any' } } }
                @{ Name = 'SecurityOff'; Expr = 'Max(Fields!SecurityOff.Value, "Tiles")'; Caption = 'Security service off'; Target = 0; Amber = 2; LowerIsBetter = $true; NoData = 'no data'; Drill = @{ Self = @{ Filter = 'AnySecurity'; StartType = 'Any' } } }
                @{ Name = 'UpdatesOff'; Expr = 'Max(Fields!UpdatesOff.Value, "Tiles")'; Caption = 'Update service off'; Target = 0; Amber = 2; LowerIsBetter = $true; NoData = 'no data'; Drill = @{ Self = @{ Filter = 'AnyUpdate'; StartType = 'Any' } } }
            )
        }
        @{
            Name      = 'Services'
            Source    = 'Tiles'
            Heading   = 'What was checked'
            Note      = 'Off: disabled. On Manual: counted only where the service must start by itself. Microsoft Defender Antivirus can be off on purpose when another antivirus is installed.'
            EmptyText = 'No devices in this collection.'
            Columns   = @(
                @{ Field = 'Area'; Header = 'Area'; Width = 0.9 }
                @{ Field = 'Service'; Header = 'Service'; Width = 2.4 }
                @{ Field = 'IsOff'; Header = 'Off'; Width = 0.6; Format = 'N0'
                   Drill = @{ Report = 'Key services off'; Params = @{ CollID = '=Parameters!CollID.Value'; Filter = '=Fields!Name.Value'; StartType = 'Off' } } }
                @{ Field = 'OnManual'; Header = 'On Manual'; Width = 0.8; Format = 'N0'
                   Drill = @{ Report = 'Key services off'; Params = @{ CollID = '=Parameters!CollID.Value'; Filter = '=Fields!Name.Value'; StartType = 'Manual' } } }
                @{ Field = 'Expected'; Header = 'Should be'; Width = 1.0 }
                @{ Field = 'HaveIt'; Header = 'Devices with it'; Width = 1.0; Format = 'N0' }
                @{ Field = 'Breaks'; Header = 'What stops working'; Width = 3.3 }
            )
        }
        @{
            Name      = 'Devices'
            Query     = 'KeyServices\Devices.sql'
            Heading   = '=IIf(Parameters!Filter.Value = "All", "Devices with a key service off", "Devices with " & Parameters!Filter.Label & " off") & IIf(Parameters!StartType.Value = "Any", "", " (" & Parameters!StartType.Label & ")")'
            Note      = 'Most services off first.'
            EmptyText = 'No device in this collection has it off.'
            Cap       = 5000
            Columns   = @(
                @{ Field = 'Device'; Header = 'Device'; Width = 1.3
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Field = 'Findings'; Header = 'Services off'; Width = 0.8; Format = 'N0' }
                @{ Field = 'ServicesOff'; Header = 'Which'; Width = 5.1 }
                @{ Field = 'InventoryAt'; Header = 'Inventory'; Width = 1.2; Format = 'g' }
                @{ Field = 'TopUser'; Header = 'Top user'; Width = 1.5; User = $true }
            )
        }
    )
}
