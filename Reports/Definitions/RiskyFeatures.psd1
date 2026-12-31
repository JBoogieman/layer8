# Risky Windows features: old or unsafe Windows features still turned on. Build-Layer8Reports.ps1 turns this into Rdl\Risky Windows features.rdl.
@{
    Name        = 'Risky Windows features'
    Description = 'Old or unsafe Windows features still turned on, why each one matters and which devices have it.'
    Help        = @(
        'Share: of the devices that report Windows features. A 0 means it was checked and nobody has it on.'
        'Internet Explorer 11 is not listed because Edge needs it for IE mode.'
    )
    Parameters  = @(
        @{ Name = 'Filter'; Prompt = 'Devices with'; Default = 'All'
           Values = @(@('All', 'Every risky feature'), @('HighRisk', 'Any high-risk feature'), @('SMB1', 'SMB 1.0'), @('PowerShell2', 'PowerShell 2.0'), @('TelnetServer', 'Telnet server'), @('TelnetClient', 'Telnet client'), @('TFTP', 'TFTP client'), @('SimpleTCP', 'Simple TCP/IP services'), @('SNMP', 'SNMP service'), @('MSMQ', 'Message Queuing (MSMQ)'), @('IIS', 'IIS on workstations'), @('FTPServer', 'FTP server on workstations'), @('LPD', 'LPD and LPR printing'), @('DirectPlay', 'DirectPlay'), @('Recall', 'Recall')) }
    )
    DataSets    = @(
        @{
            Name      = 'Tiles'
            Query     = 'RiskyFeatures\Features.sql'
            Show      = 'Tiles'
            Tiles     = @(
                @{ Name = 'Devices'; Expr = 'Max(Fields!AllDevices.Value, "Tiles")'; Caption = 'Devices'; NoData = '-'; Drill = @{ Report = 'Client health'; Params = @{ Filter = 'All' } } }
                @{ Name = 'Reporting'; Expr = 'Max(Fields!Reporting.Value, "Tiles")'; Caption = 'Reporting Windows features'; NoData = '0' }
                @{ Name = 'HighRisk'; Expr = 'Max(Fields!HighRisk.Value, "Tiles")'; Caption = 'With a high-risk feature on'; Target = 0; Amber = 5; LowerIsBetter = $true; NoData = 'no data'; Drill = @{ Self = @{ Filter = 'HighRisk' } } }
                @{ Name = 'AnyRisk'; Expr = 'Max(Fields!AnyRisk.Value, "Tiles")'; Caption = 'With any risky feature on'; NoData = 'no data'; Drill = @{ Self = @{ Filter = 'All' } } }
            )
        }
        @{
            Name      = 'Features'
            Source    = 'Tiles'
            Heading   = 'What was checked'
            EmptyText = 'No devices in this collection.'
            Columns   = @(
                @{ Field = 'Feature'; Header = 'Feature'; Width = 1.9 }
                @{ Field = 'Risk'; Header = 'Risk'; Width = 0.6; Tone = @{ Bad = 'High'; Warn = 'Medium' } }
                @{ Field = 'Devices'; Header = 'Devices on'; Width = 0.8; Format = 'N0'
                   Drill = @{ Report = 'Risky Windows features'; Params = @{ CollID = '=Parameters!CollID.Value'; Filter = '=Fields!FeatureKey.Value' } } }
                @{ Field = 'Share'; Header = 'Share'; Width = 0.6; Format = '0%' }
                @{ Field = 'Why'; Header = 'Why it matters'; Width = 3.6 }
                @{ Field = 'Fix'; Header = 'What to do'; Width = 2.4 }
            )
        }
        @{
            Name      = 'Devices'
            List      = $true
            Query     = 'RiskyFeatures\Devices.sql'
            Heading   = '=IIf(Parameters!Filter.Value = "All", "Devices with a risky feature on", "Devices with " & Parameters!Filter.Label & " on")'
            EmptyText = 'No device in this collection has it on.'
            Cap       = 5000
            Columns   = @(
                @{ Field = 'Device'; Header = 'Device'; Width = 1.3
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Field = 'Kind'; Header = 'Kind'; Width = 0.9 }
                @{ Field = 'Risk'; Header = 'Highest risk'; Width = 0.9; Tone = @{ Bad = 'High'; Warn = 'Medium' } }
                @{ Field = 'Features'; Header = 'Risky features on'; Width = 4.3 }
                @{ Field = 'InventoryAt'; Header = 'Inventory'; Width = 0.9; Hover = 'g'; Format = 'd' }
                @{ Field = 'TopUser'; Header = 'Top user'; Width = 1.4; User = $true }
            )
        }
    )
}
