# Windows activation: who isn't activated. Build-Layer8Reports.ps1 turns this into Rdl\Windows activation.rdl.
@{
    Name        = 'Windows activation'
    Description = 'Whether Windows is activated on each device, how it is licensed and when a time-limited activation runs out.'
    Setup       = 'Needs the SW Licensing Product class, which is off by default: tick it in Default Client Settings, Hardware Inventory, Set Classes, and untick its product key properties.'
    Help        = @(
        'This report never shows any part of a product key.'
    )
    Parameters  = @(
        @{ Name = 'Show'; Prompt = 'Show'; Default = 'Problem'
           Values = @(@('Problem', 'Not activated or running out'), @('Not', 'Not activated'), @('Ending', 'Activation running out'), @('Activated', 'Activated'), @('Reporting', 'Devices reporting activation'), @('All', 'All devices')) }
    )
    DataSets    = @(
        @{
            Name  = 'Devices'
            Query = 'WindowsActivation\Devices.sql'
            Show  = 'Tiles'
            Tiles = @(
                @{ Name = 'Devices';   Expr = 'CountRows("Devices")'; Caption = 'Devices'; Drill = @{ Self = @{ Show = 'All' } } }
                @{ Name = 'WithData';  Expr = 'Sum(Fields!HasData.Value, "Devices")'; Caption = 'Reporting activation'; NoData = '0'; Drill = @{ Self = @{ Show = 'Reporting' } } }
                @{ Name = 'Activated'; Expr = 'Sum(Fields!IsActivated.Value, "Devices")'; Caption = 'Activated'; NoData = '0'; Drill = @{ Self = @{ Show = 'Activated' } } }
                @{ Name = 'Not';       Expr = 'Sum(Fields!IsNot.Value, "Devices")'; Caption = 'Not activated'; Target = 0; Amber = 10; LowerIsBetter = $true; Drill = @{ Self = @{ Show = 'Not' } } }
                @{ Name = 'Ending';    Expr = 'Sum(Fields!IsEnding.Value, "Devices")'; Caption = 'Activation running out'; Target = 0; Amber = 10; LowerIsBetter = $true; Drill = @{ Self = @{ Show = 'Ending' } } }
            )
        }
        @{
            Name      = 'ByChannel'
            Source    = 'Devices'
            Show      = 'Grouped'
            Heading   = 'How Windows is licensed'
            Filter    = '=Fields!HasData.Value'
            EmptyText = 'No activation data yet.'
            Pick      = $true
            Groups    = @(
                @{ Field = 'Channel' }
            )
            Details   = $false
            Columns   = @(
                @{ Key = 'Name';        Header = 'License type'; Agg = '=""'; Detail = '=""'; Width = 2.6 }
                @{ Key = 'Count';       Header = 'Devices';       Agg = 'Count'; Detail = '=""'; Format = 'N0'; Width = 0.9; Set = @{ Show = 'Reporting' } }
                @{ Field = 'IsActivated'; Header = 'Activated';   Agg = 'Sum'; Format = 'N0'; Width = 0.9; Set = @{ Show = 'Activated' } }
                @{ Field = 'IsNot';     Header = 'Not activated'; Agg = 'Sum'; Format = 'N0'; Width = 1.1; Set = @{ Show = 'Not' } }
            )
        }
        @{
            Name      = 'List'
            List      = $true
            Source    = 'Devices'
            Heading   = 'Devices, not activated first'
            Filter    = '=IIf(Parameters!Show.Value = "Problem", Fields!IsProblem.Value, IIf(Parameters!Show.Value = "Not", Fields!IsNot.Value, IIf(Parameters!Show.Value = "Ending", Fields!IsEnding.Value, IIf(Parameters!Show.Value = "Activated", Fields!IsActivated.Value, IIf(Parameters!Show.Value = "Reporting", Fields!HasData.Value, 1)))))'
            EmptyText = '=IIf(Sum(Fields!HasData.Value, "Devices") > 0, "Windows is activated on every device that reports.", "No activation data. Tick SW Licensing Product in Default Client Settings > Hardware Inventory > Set Classes, then wait for the next hardware inventory.")'
            Picked    = 'ByChannel'
            Columns   = @(
                @{ Field = 'Device'; Header = 'Device'; Width = 1.4
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Field = 'Status';          Header = 'Status';       Width = 1.7; Tone = @{ Bad = 'Not activated*'; Warn = 'Grace period'; Good = 'Activated' } }
                @{ Field = 'Channel';         Header = 'License type'; Width = 1.5 }
                @{ Field = 'DaysLeft';        Header = 'Days left';    Format = 'N0'; Width = 0.7 }
                @{ Field = 'OperatingSystem'; Header = 'Windows';      Width = 2.0 }
                @{ Field = 'TopUser';         Header = 'Top user';     Width = 1.6; User = $true }
                @{ Field = 'Inventoried';     Header = 'Inventoried';  Format = 'd'; Width = 0.95; Hover = 'g' }
            )
            ExtraFields = @('StatusSort')
        }
    )
}
