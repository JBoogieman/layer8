# Power and usage hours: how much each device is on and used. Build-Layer8Reports.ps1 turns this into Rdl\Power and usage hours.rdl.
@{
    Name        = 'Power and usage hours'
    Description = 'Hours a day each device in the collection was on, in use and had its monitor on, and how many nights it stayed on, from ConfigMgr power management (on by default). Finds devices left on overnight and devices nobody uses. Click a device name for its one-pager.'
    Parameters  = @(
        @{ Name = 'Days'; Prompt = 'Over the last'; Default = '30'
           Values = @(@('7', '7 days'), @('14', '14 days'), @('30', '30 days')) }
        @{ Name = 'Show'; Prompt = 'Show'; Default = 'Flagged'
           Values = @(@('Flagged', 'On most nights or hardly used'), @('All', 'All devices')) }
    )
    DataSets    = @(
        @{
            Name  = 'Devices'
            Query = 'PowerAndUsage\Devices.sql'
            Show  = 'Tiles'
            Tiles = @(
                @{ Name = 'Devices';  Expr = 'CountRows("Devices")'; Caption = 'Devices' }
                @{ Name = 'HoursOn';  Expr = 'First(Fields!AllHoursOn.Value, "Devices")'; Caption = 'Hours on a day, average'; Format = '0.0' }
                @{ Name = 'HoursUse'; Expr = 'First(Fields!AllHoursActive.Value, "Devices")'; Caption = 'Hours in use a day, average'; Format = '0.0' }
                @{ Name = 'Nights';   Expr = 'Sum(Fields!IsOnNights.Value, "Devices")'; Caption = 'On most nights'; Target = 0; Amber = 50; LowerIsBetter = $true }
                @{ Name = 'Unused';   Expr = 'Sum(Fields!IsHardlyUsed.Value, "Devices")'; Caption = 'Hardly used (under 30 min a day)' }
                @{ Name = 'NoData';   Expr = 'Sum(Fields!IsNoData.Value, "Devices")'; Caption = 'No power data' }
            )
        }
        @{
            Name      = 'ByModel'
            Source    = 'Devices'
            Show      = 'Grouped'
            Heading   = 'By model'
            Filter    = '=Fields!HasData.Value'
            EmptyText = 'No device in this collection has sent power management data for this window.'
            Groups    = @(
                @{ Field = 'Family' }
                @{ Field = 'Generation'; Label = '=Fields!Model.Value' }
            )
            Details   = $false
            Columns   = @(
                @{ Field = 'Family';     Header = 'Family / model'; Width = 2.6 }
                @{ Key = 'Count';        Header = 'Devices'; Agg = 'Count'; Format = 'N0'; Width = 0.7 }
                @{ Field = 'GenHoursOn'; Header = 'Hours on a day'; Agg = 'First'; Format = '0.0'; Width = 1.0 }
                @{ Field = 'GenHoursActive'; Header = 'Hours in use a day'; Agg = 'First'; Format = '0.0'; Width = 1.2 }
                @{ Field = 'IsOnNights'; Header = 'On most nights'; Agg = 'Sum'; Format = 'N0'; Width = 1.0 }
                @{ Field = 'IsHardlyUsed'; Header = 'Hardly used'; Agg = 'Sum'; Format = 'N0'; Width = 0.9 }
            )
        }
        @{
            Name      = 'List'
            Source    = 'Devices'
            Heading   = 'Devices'
            Note      = 'On all night: on for at least 330 of the 360 minutes from midnight to 6 AM, device time. In use: ConfigMgr saw keyboard or mouse activity.'
            Filter    = '=IIf(Parameters!Show.Value = "All", 1, Fields!IsOnNights.Value + Fields!IsHardlyUsed.Value)'
            EmptyText = 'No device in this collection was on most nights or hardly used in this window.'
            Columns   = @(
                @{ Field = 'Device'; Header = 'Device'; Width = 1.3
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Field = 'Status';       Header = 'Status';   Width = 1.1 }
                @{ Field = 'DaysReported'; Header = 'Days';     Format = 'N0'; Width = 0.5 }
                @{ Field = 'HoursOn';      Header = 'Hours on a day'; Format = '0.0'; Width = 0.8 }
                @{ Field = 'HoursActive';  Header = 'In use';   Format = '0.0'; Width = 0.6 }
                @{ Field = 'HoursMonitor'; Header = 'Monitor on'; Format = '0.0'; Width = 0.7 }
                @{ Field = 'IdleShare';    Header = 'On but idle'; Format = '0%'; Width = 0.7 }
                @{ Field = 'NightsOn';     Header = 'Nights on'; Format = 'N0'; Width = 0.6 }
                @{ Field = 'TopUser';      Header = 'Top user'; Width = 1.5 }
                @{ Field = 'Model';        Header = 'Model';    Width = 1.5 }
            )
            ExtraFields = @('LastDay', 'DaysUsed')
        }
    )
}
