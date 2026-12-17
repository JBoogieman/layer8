# Disk space: ported from layer8-reports. Build-Layer8Reports.ps1 turns this into Rdl\Disk space.rdl.
@{
    Name        = 'Disk space'
    Description = 'Free space on C: for each device in a collection, which way it''s heading from inventory history, and when it''ll be low at that rate, by model family and generation. Low: below the limit now. Running out: will be below it within the look-ahead at its recent rate (the trend needs 3 or more inventory figures over a week). Click a family to open it.'
    Parameters  = @(
        @{ Name = 'LowGB'; Prompt = 'Low means under'; Default = '10'
           Values = @(@('5', '5 GB'), @('10', '10 GB'), @('20', '20 GB'), @('30', '30 GB'), @('50', '50 GB')) }
        @{ Name = 'Days'; Prompt = 'Trend and look-ahead'; Default = '30'
           Values = @(@('14', '14 days'), @('30', '30 days'), @('60', '60 days'), @('90', '90 days')) }
    )
    DataSets    = @(
        @{
            Name      = 'Devices'
            Query     = 'DiskSpace\Devices.sql'
            Show      = 'Grouped'
            Heading   = 'Devices low or running out'
            Filter    = '=Fields!IsAtRisk.Value'
            EmptyText = 'No device is low on C: or running out at its recent rate.'
            Tiles     = @(
                @{ Name = 'Devices';    Expr = 'CountRows("Devices")'; Caption = 'Devices' }
                @{ Name = 'Low';        Expr = 'Sum(Fields!IsLow.Value, "Devices")'; Caption = 'Low on C:'; Target = 0; Amber = 10; LowerIsBetter = $true }
                @{ Name = 'RunningOut'; Expr = 'Sum(Fields!IsRunningOut.Value, "Devices")'; Caption = 'Running out'; Target = 0; Amber = 10; LowerIsBetter = $true }
                @{ Name = 'MedianFree'; Expr = 'First(Fields!AllMedianFreeGB.Value, "Devices")'; Caption = 'GB free on C:, the median'; Format = '0.0' }
                @{ Name = 'NoData';     Expr = 'Sum(Fields!IsNoData.Value, "Devices")'; Caption = 'No disk data' }
            )
            Groups    = @(
                @{ Field = 'Status' }
            )
            DetailSort = '=Fields!FreeGB.Value'
            Open      = $true
            Columns   = @(
                @{ Field = 'Device';    Header = 'Status / device'; Width = 1.8
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Field = 'Model';     Header = 'Model';    Width = 2.0 }
                @{ Key = 'Count';       Header = 'Devices';  Agg = 'Count'; Detail = '=""'; Format = 'N0'; Width = 0.6 }
                @{ Field = 'FreeGB';    Header = 'Free GB';  Format = '0.0'; Width = 0.7 }
                @{ Field = 'SizeGB';    Header = 'Size GB';  Format = '0.0'; Width = 0.7 }
                @{ Field = 'GBPerWeek'; Header = 'GB a week'; Format = '0.0'; Width = 0.8 }
                @{ Field = 'DaysToLow'; Header = 'Low in (days)'; Format = 'N0'; Width = 0.9 }
                @{ Field = 'TopUser';   Header = 'Top user'; Width = 2.5 }
            )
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
            DetailSort = '=Fields!FreeGB.Value'
            Columns   = @(
                @{ Field = 'Device';    Header = 'Family / model / device'; Width = 2.2
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Key = 'Count';       Header = 'Devices'; Agg = 'Count'; Detail = '=""'; Format = 'N0'; Width = 0.6 }
                @{ Field = 'IsLow';     Header = 'Low';     Agg = 'Sum'; Detail = '=IIf(Fields!IsLow.Value = 1, "Yes", "")'; Width = 0.5 }
                @{ Field = 'IsRunningOut'; Header = 'Running out'; Agg = 'Sum'; Detail = '=IIf(Fields!IsRunningOut.Value = 1, "Yes", "")'; Width = 0.7 }
                @{ Field = 'GenMedianFreeGB'; Header = 'Median free'; Agg = 'First'; Detail = '=""'; Format = '0.0'; Width = 0.8 }
                @{ Field = 'SizeGB';    Header = 'Size GB'; Format = '0.0'; Width = 0.7 }
                @{ Field = 'FreeGB';    Header = 'Free GB'; Format = '0.0'; Width = 0.7 }
                @{ Field = 'FreeShare'; Header = 'Free';    Format = '0%'; Width = 0.5 }
                @{ Field = 'GBPerWeek'; Header = 'GB a week'; Format = '0.0'; Width = 0.8 }
                @{ Field = 'DaysToLow'; Header = 'Low in (days)'; Format = 'N0'; Width = 0.9 }
                @{ Field = 'InventoryAt'; Header = 'Inventory'; Agg = 'Max'; Format = 'd'; Width = 1.6 }
            )
            ExtraFields = @('Manufacturer', 'IsAtRisk', 'IsNoData', 'LowGBUsed', 'DaysUsed')
        }
    )
}
