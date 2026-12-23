# Restarts and uptime: how long devices go between restarts. Build-Layer8Reports.ps1 turns this into Rdl\Restarts and uptime.rdl.
@{
    Name        = 'Restarts and uptime'
    Description = 'How long each device in the collection has been up since Windows last started, and how many restarts hardware inventory saw in the last 90 days, longest up first, by model. Restarts seen undercounts: two restarts between inventory runs count as one. ConfigMgr does not collect how long a boot takes by default. Click a device name for its one-pager.'
    Parameters  = @(
        @{ Name = 'UpDays'; Prompt = 'Up too long from'; Default = '7'
           Values = @(@('7', '7 days'), @('14', '14 days'), @('30', '30 days')) }
        @{ Name = 'Show'; Prompt = 'Show'; Default = 'Long'
           Values = @(@('Long', 'Up too long'), @('Up30', 'Up 30 days or more'), @('LongPending', 'Up too long and waiting for a restart'), @('NoData', 'No boot data'), @('All', 'All devices')) }
    )
    DataSets    = @(
        @{
            Name  = 'Devices'
            Query = 'RestartsAndUptime\Devices.sql'
            Show  = 'Tiles'
            Tiles = @(
                @{ Name = 'Devices';  Expr = 'CountRows("Devices")'; Caption = 'Devices'; Drill = @{ Self = @{ Show = 'All' } } }
                @{ Name = 'UpLong';   Expr = 'Sum(Fields!IsUpLong.Value, "Devices")'; Caption = 'Up too long'; Target = 0; Amber = 50; LowerIsBetter = $true; Drill = @{ Self = @{ Show = 'Long' } } }
                @{ Name = 'Up30';     Expr = 'Sum(Fields!IsUp30.Value, "Devices")'; Caption = 'Up 30 days or more'; Target = 0; Amber = 10; LowerIsBetter = $true; Drill = @{ Self = @{ Show = 'Up30' } } }
                @{ Name = 'Pending';  Expr = 'Sum(Fields!IsUpLongPending.Value, "Devices")'; Caption = 'Up too long and waiting for a restart'; Target = 0; Amber = 10; LowerIsBetter = $true; Drill = @{ Self = @{ Show = 'LongPending' } } }
                @{ Name = 'Median';   Expr = 'First(Fields!AllMedianDaysUp.Value, "Devices")'; Caption = 'Days up, the median'; Format = '0.0' }
                @{ Name = 'NoData';   Expr = 'Sum(Fields!IsNoData.Value, "Devices")'; Caption = 'No boot data'; Drill = @{ Self = @{ Show = 'NoData' } } }
            )
        }
        @{
            Name      = 'List'
            Source    = 'Devices'
            Show      = 'Grouped'
            Heading   = 'Devices'
            Note      = 'Up since is the device''s own time from its last hardware inventory. Restarts seen counts distinct boot times in inventory over the last 90 days (or the history it has).'
            Filter    = '=IIf(Parameters!Show.Value = "Long", Fields!IsUpLong.Value, IIf(Parameters!Show.Value = "Up30", Fields!IsUp30.Value, IIf(Parameters!Show.Value = "LongPending", Fields!IsUpLongPending.Value, IIf(Parameters!Show.Value = "NoData", Fields!IsNoData.Value, 1))))'
            EmptyText = 'No device in this collection has been up too long.'
            Groups    = @(
                @{ Field = 'Status' }
            )
            DetailSort = '=-Fields!DaysUp.Value'
            Open      = $true
            Columns   = @(
                @{ Field = 'Device'; Header = 'Status / device'; Width = 1.6
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Key = 'Count';            Header = 'Devices'; Agg = 'Count'; Detail = '=""'; Format = 'N0'; Width = 0.6 }
                @{ Field = 'DaysUp';         Header = 'Days up';  Format = 'N0'; Width = 0.6 }
                @{ Field = 'LastBoot';       Header = 'Up since (device time)'; Format = 'g'; Width = 1.25 }
                @{ Field = 'Restarts90';     Header = 'Restarts seen'; Format = 'N0'; Width = 0.7 }
                @{ Field = 'HistoryDays';    Header = 'Over (days)'; Format = 'N0'; Width = 0.6 }
                @{ Field = 'PendingRestart'; Header = 'Waiting for restart'; Width = 0.8 }
                @{ Field = 'LastActive';     Header = 'Last active'; Format = 'g'; Width = 1.1 }
                @{ Field = 'TopUser';        Header = 'Top user'; Width = 1.25; User = $true }
                @{ Field = 'Model';          Header = 'Model'; Width = 1.25 }
            )
            ExtraFields = @('StatusSort')
        }
        @{
            Name      = 'ByModel'
            Source    = 'Devices'
            Show      = 'Grouped'
            Heading   = 'By model'
            EmptyText = 'No devices with a ConfigMgr client in this collection.'
            Groups    = @(
                @{ Field = 'Family' }
                @{ Field = 'Generation'; Label = '=Fields!Model.Value' }
            )
            DetailSort = '=-Fields!DaysUp.Value'
            Columns   = @(
                @{ Field = 'Device';      Header = 'Family / model / device'; Width = 2.2
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Key = 'Count';         Header = 'Devices'; Agg = 'Count'; Detail = '=""'; Format = 'N0'; Width = 0.6 }
                @{ Field = 'IsUpLong';    Header = 'Up too long'; Agg = 'Sum'; Detail = '=IIf(Fields!IsUpLong.Value = 1, "Yes", "")'; Width = 0.8 }
                @{ Field = 'GenMedianDaysUp'; Header = 'Median days up'; Agg = 'First'; Detail = '=""'; Format = '0.0'; Width = 0.9 }
                @{ Field = 'DaysUp';      Header = 'Days up'; Format = 'N0'; Width = 0.6 }
                @{ Field = 'Restarts90';  Header = 'Restarts seen'; Agg = 'Sum'; Format = 'N0'; Width = 0.7 }
                @{ Field = 'OperatingSystem'; Header = 'Windows'; Width = 1.8 }
            )
            ExtraFields = @('IsUp30', 'IsUpLongPending', 'IsNoData', 'UpDaysUsed', 'AllMedianDaysUp')
        }
    )
}
