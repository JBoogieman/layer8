# Monitors: the screens plugged into each device. Build-Layer8Reports.ps1 turns this into Rdl\Monitors.rdl.
@{
    Name        = 'Monitors'
    Description = 'The monitors plugged into these devices: maker, model, serial number and the year each was made.'
    Setup       = 'Needs Reports\Inventory\Monitors.mof imported once in Default Client Settings, Hardware Inventory, Set Classes. Nothing runs on the devices.'
    Help        = @(
        'It is what was plugged in when hardware inventory last ran: a laptop away from its desk lists only its own screen.'
        'The year is what the monitor says about itself.'
    )
    Parameters  = @(
        @{ Name = 'Show'; Prompt = 'Show'; Default = 'External'
           Values = @(@('External', 'Monitors only'), @('Two', 'Monitors on devices with two or more'), @('All', 'Built-in laptop screens too')) }
    )
    DataSets    = @(
        @{
            Name  = 'Screens'
            Query = 'Monitors\Monitors.sql'
            Show  = 'Tiles'
            Tiles = @(
                @{ Name = 'Devices';  Expr = 'Sum(Fields!IsFirst.Value, "Screens")'; Caption = 'Devices'; NoData = '0'; Drill = @{ Report = 'Client health'; Params = @{ Filter = 'All' } } }
                @{ Name = 'WithData'; Expr = 'Sum(Fields!IsReporting.Value, "Screens")'; Caption = 'Reporting a screen'; NoData = '0'; Drill = @{ Self = @{ Show = 'All' } } }
                @{ Name = 'External'; Expr = 'Sum(Fields!IsExternal.Value, "Screens")'; Caption = 'Monitors'; NoData = '0'; Drill = @{ Self = @{ Show = 'External' } } }
                @{ Name = 'Two';      Expr = 'Sum(Fields!HasTwo.Value, "Screens")'; Caption = 'Devices with two or more monitors'; NoData = '0'; Drill = @{ Self = @{ Show = 'Two' } } }
                @{ Name = 'Age';      Expr = 'Avg(Fields!ExternalAge.Value, "Screens")'; Caption = 'Monitor age in years, average'; Format = '0.0'; NoData = '-' }
            )
        }
        @{
            Name      = 'ByModel'
            Source    = 'Screens'
            Show      = 'Grouped'
            Heading   = 'Monitors'
            Filter    = '=IIf(Parameters!Show.Value = "External", Fields!IsExternal.Value, IIf(Parameters!Show.Value = "Two", Fields!IsOneOfTwo.Value, Fields!HasScreen.Value))'
            EmptyText = '=IIf(Sum(Fields!HasScreen.Value, "Screens") > 0, "No monitors, only built-in screens.", "No screens reported. Import Monitors.mof in Default Client Settings > Hardware Inventory > Set Classes, then wait for the next hardware inventory. Virtual machines never report one.")'
            Pick      = $true
            Count     = $true
            Groups    = @(
                @{ Field = 'Maker' }
                @{ Field = 'Monitor' }
            )
            DetailSort = '=Fields!Device.Value'
            Total     = $true
            Per       = @{ Field = 'Device'; Rows = 'screens'; Of = 'devices' }
            TotalLabel= 'All screens'
            Columns   = @(
                @{ Field = 'Device'; Header = 'Maker / monitor / device'; Width = 2.6
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Key = 'Count';         Header = 'Screens';     Agg = 'Count'; Detail = '=""'; Format = 'N0'; Width = 0.8; Set = @{} }
                @{ Field = 'Serial';      Header = 'Serial number'; Width = 1.6 }
                @{ Field = 'MadeIn';      Header = 'Made in';     Agg = '=Min(Fields!MadeIn.Value)'; Format = '0'; Width = 0.8 }
                @{ Field = 'Age';         Header = 'Years old';   Agg = '=Avg(Fields!Age.Value)'; Format = '0.0'; Width = 0.8 }
                @{ Field = 'DeviceModel'; Header = 'Device model'; Width = 1.9 }
                @{ Field = 'Inventoried'; Header = 'Inventoried'; Agg = 'Max'; Format = 'd'; Width = 1.1 }
            )
            ExtraFields = @('IsBuiltIn')
        }
        @{
            Name      = 'List'
            List      = 'Click'
            Source    = 'Screens'
            Heading   = 'Monitors'
            Filter    = '=IIf(Parameters!Show.Value = "External", Fields!IsExternal.Value, IIf(Parameters!Show.Value = "Two", Fields!IsOneOfTwo.Value, Fields!HasScreen.Value))'
            EmptyText = '=IIf(Sum(Fields!HasScreen.Value, "Screens") > 0, "No monitors, only built-in screens.", "No screens reported. Import Monitors.mof in Default Client Settings > Hardware Inventory > Set Classes, then wait for the next hardware inventory. Virtual machines never report one.")'
            Per       = @{ Field = 'Device'; Rows = 'screens'; Of = 'devices' }
            Picked    = 'ByModel'
            Columns   = @(
                @{ Field = 'Device'; Header = 'Device'; Width = 1.35
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Field = 'Maker';       Header = 'Maker';       Width = 1.1 }
                @{ Field = 'Monitor';     Header = 'Monitor';     Width = 1.7 }
                @{ Field = 'Serial';      Header = 'Serial number'; Width = 1.4 }
                @{ Field = 'MadeIn';      Header = 'Made in';     Format = '0'; Width = 0.8 }
                @{ Field = 'Age';         Header = 'Years old';   Format = '0.0'; Width = 0.8 }
                @{ Field = 'DeviceModel'; Header = 'Device model'; Width = 1.8 }
                @{ Field = 'Inventoried'; Header = 'Inventoried'; Format = 'd'; Width = 1.05 }
            )
        }
    )
}
