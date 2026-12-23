# Windows activation: who isn't activated. Build-Layer8Reports.ps1 turns this into Rdl\Windows activation.rdl.
@{
    Name        = 'Windows activation'
    Description = 'Whether Windows is activated on each device in the collection, how it is licensed (KMS, MAK, OEM, retail or subscription) and when a time-limited activation runs out. Never shows any part of a product key. Needs the SW Licensing Product class, which is off by default: tick it in Default Client Settings, Hardware Inventory, Set Classes, and untick its product key properties.'
    Parameters  = @(
        @{ Name = 'Show'; Prompt = 'Show'; Default = 'Problem'
           Values = @(@('Problem', 'Not activated or running out'), @('All', 'All devices')) }
    )
    DataSets    = @(
        @{
            Name  = 'Devices'
            Query = 'WindowsActivation\Devices.sql'
            Show  = 'Tiles'
            Tiles = @(
                @{ Name = 'Devices';   Expr = 'CountRows("Devices")'; Caption = 'Devices' }
                @{ Name = 'WithData';  Expr = 'Sum(Fields!HasData.Value, "Devices")'; Caption = 'Reporting activation'; NoData = '0' }
                @{ Name = 'Activated'; Expr = 'Sum(Fields!IsActivated.Value, "Devices")'; Caption = 'Activated'; NoData = '0' }
                @{ Name = 'Not';       Expr = 'Sum(Fields!IsNot.Value, "Devices")'; Caption = 'Not activated'; Target = 0; Amber = 10; LowerIsBetter = $true }
                @{ Name = 'Ending';    Expr = 'Sum(Fields!IsEnding.Value, "Devices")'; Caption = 'Activation running out'; Target = 0; Amber = 10; LowerIsBetter = $true }
            )
        }
        @{
            Name      = 'ByChannel'
            Source    = 'Devices'
            Show      = 'Grouped'
            Heading   = 'How Windows is licensed'
            Filter    = '=Fields!HasData.Value'
            EmptyText = 'No activation data yet.'
            Groups    = @(
                @{ Field = 'Channel' }
            )
            Details   = $false
            Columns   = @(
                @{ Key = 'Name';        Header = 'License type'; Agg = '=""'; Detail = '=""'; Width = 2.6 }
                @{ Key = 'Count';       Header = 'Devices';       Agg = 'Count'; Detail = '=""'; Format = 'N0'; Width = 0.9 }
                @{ Field = 'IsActivated'; Header = 'Activated';   Agg = 'Sum'; Format = 'N0'; Width = 0.9 }
                @{ Field = 'IsNot';     Header = 'Not activated'; Agg = 'Sum'; Format = 'N0'; Width = 1.1 }
            )
        }
        @{
            Name      = 'List'
            Source    = 'Devices'
            Heading   = 'Devices, not activated first'
            Filter    = '=IIf(Parameters!Show.Value = "All", 1, Fields!IsProblem.Value)'
            EmptyText = '=IIf(Sum(Fields!HasData.Value, "Devices") > 0, "Windows is activated on every device that reports.", "No activation data. Tick SW Licensing Product in Default Client Settings > Hardware Inventory > Set Classes, then wait for the next hardware inventory.")'
            Columns   = @(
                @{ Field = 'Device'; Header = 'Device'; Width = 1.4
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Field = 'Status';          Header = 'Status';       Width = 1.7 }
                @{ Field = 'Channel';         Header = 'License type'; Width = 1.2 }
                @{ Field = 'DaysLeft';        Header = 'Days left';    Format = 'N0'; Width = 0.7 }
                @{ Field = 'OperatingSystem'; Header = 'Windows';      Width = 2.0 }
                @{ Field = 'TopUser';         Header = 'Top user';     Width = 1.6 }
                @{ Field = 'Inventoried';     Header = 'Inventoried';  Format = 'g'; Width = 1.3 }
            )
            ExtraFields = @('StatusSort')
        }
    )
}
