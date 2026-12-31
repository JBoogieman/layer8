# Defender health: Microsoft Defender protection, definitions and threats. Build-Layer8Reports.ps1 turns this into Rdl\Defender health.rdl.
@{
    Name        = 'Defender health'
    Description = 'Devices where Microsoft Defender is off, out of date, not scanning, or still has a threat to deal with.'
    Setup       = 'Needs Endpoint Protection turned on in client settings: Defender run by Intune or alone doesn''t report to ConfigMgr.'
    Help        = @(
        'Old definitions: over 7 days old. Not scanned: no quick or full scan in 30 days.'
    )
    Parameters  = @(
        @{ Name = 'Show'; Prompt = 'Show'; Default = 'Problems'
           Values = @(@('Problems', 'Devices with a problem'), @('Threat', 'Threat not finished'), @('Off', 'Protection off'), @('Old', 'Old definitions'), @('NoData', 'No Defender data'), @('All', 'All devices')) }
    )
    DataSets    = @(
        @{
            Name  = 'Devices'
            Query = 'DefenderHealth\Devices.sql'
            Show  = 'Tiles'
            Tiles = @(
                @{ Name = 'Devices'; Expr = 'CountRows("Devices")'; Caption = 'Devices'; Drill = @{ Self = @{ Show = 'All' } } }
                @{ Name = 'Healthy'; Expr = 'IIf(Sum(Fields!HasData.Value, "Devices") = 0, Nothing, Sum(Fields!IsHealthy.Value, "Devices") / IIf(Sum(Fields!HasData.Value, "Devices") = 0, 1, Sum(Fields!HasData.Value, "Devices")))'; Caption = 'Healthy'; Format = '0%'; Target = 0.98; Amber = 0.9 }
                @{ Name = 'Threat'; Expr = 'Sum(Fields!IsThreat.Value, "Devices")'; Caption = 'Threat not finished'; Target = 0; Amber = 1; LowerIsBetter = $true; Drill = @{ Self = @{ Show = 'Threat' } } }
                @{ Name = 'Off'; Expr = 'Sum(Fields!IsOff.Value, "Devices")'; Caption = 'Protection off'; Target = 0; Amber = 1; LowerIsBetter = $true; Drill = @{ Self = @{ Show = 'Off' } } }
                @{ Name = 'Old'; Expr = 'Sum(Fields!IsOldDefinitions.Value, "Devices")'; Caption = 'Old definitions'; Target = 0; Amber = 25; LowerIsBetter = $true; Drill = @{ Self = @{ Show = 'Old' } } }
                @{ Name = 'NoData'; Expr = 'Sum(Fields!IsNoData.Value, "Devices")'; Caption = 'No Defender data'; Drill = @{ Self = @{ Show = 'NoData' } } }
            )
        }
        @{
            Name      = 'ByStatus'
            Source    = 'Devices'
            Show      = 'Grouped'
            Heading   = 'By status'
            Filter    = '=Fields!HasData.Value'
            EmptyText = 'No device in this collection reports Defender to ConfigMgr. To collect it, turn on Endpoint Protection in Client Settings (Administration, Client Settings). If Intune manages Defender, look there instead.'
            Pick      = $true
            Groups    = @(
                @{ Field = 'Status'; Sort = '=CountRows()'; Descending = $true }
                @{ Field = 'Model'; Sort = '=CountRows()'; Descending = $true }
            )
            Details   = $false
            Columns   = @(
                @{ Field = 'Status'; Header = 'Status / model'; Width = 3.0 }
                @{ Key = 'Count'; Header = 'Devices'; Agg = 'Count'; Format = 'N0'; Width = 0.8; Set = @{ Show = 'All' } }
                @{ Field = 'DefinitionDays'; Header = 'Oldest definitions, days'; Agg = 'Max'; Format = 'N0'; Width = 1.6 }
            )
        }
        @{
            Name      = 'List'
            List      = $true
            Source    = 'Devices'
            Heading   = 'Devices'
            Filter    = '=IIf(Parameters!Show.Value = "Problems", Fields!IsProblem.Value, IIf(Parameters!Show.Value = "Threat", Fields!IsThreat.Value, IIf(Parameters!Show.Value = "Off", Fields!IsOff.Value, IIf(Parameters!Show.Value = "Old", Fields!IsOldDefinitions.Value, IIf(Parameters!Show.Value = "NoData", Fields!IsNoData.Value, 1)))))'
            EmptyText = 'No devices to show for this choice.'
            Picked    = 'ByStatus'
            Columns   = @(
                @{ Field = 'Device'; Header = 'Device'; Width = 1.3
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Field = 'Status'; Header = 'Status'; Width = 1.5; Tone = @{ Bad = 'Needs*', 'Antivirus off', 'Real-time*', 'Behavior*'; Warn = 'Old definitions', 'Not scanned*'; Good = 'Healthy' } }
                @{ Field = 'Protection'; Header = 'Protection'; Width = 1.6; Tone = @{ Bad = 'Antivirus off', 'Real-time*', 'Behavior*' } }
                @{ Field = 'DefinitionDays'; Header = 'Definition age, days'; Format = 'N0'; Width = 0.9 }
                @{ Field = 'QuickScanDays'; Header = 'Quick scan, days ago'; Format = 'N0'; Width = 0.95 }
                @{ Field = 'FullScanDays'; Header = 'Full scan, days ago'; Format = 'N0'; Width = 0.9 }
                @{ Field = 'LastThreatAt'; Header = 'Last threat'; Format = 'd'; Width = 0.9; Hover = 'g' }
                @{ Field = 'DefenderVersion'; Header = 'Version'; Width = 0.9 }
                @{ Field = 'TopUser'; Header = 'Top user'; Width = 1.05; User = $true }
            )
            ExtraFields = @('Definitions', 'ThreatLeft', 'IsNotScanned')
        }
    )
}
