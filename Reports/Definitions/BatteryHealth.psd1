# Battery health. Build-Layer8Reports.ps1 turns this into Rdl\Battery health.rdl.
@{
    Name        = 'Battery health'
    Needs       = 'the Layer8 battery collector on the devices and its hardware inventory class'
    Description = 'How much of their design capacity the laptops in a collection still hold, by model family and generation, so a model that wears batteries out early stands out. Health is the battery''s full charge today over what it held new; worn is under the line you pick (60% matches the Health Dashboard). Needs the Layer8 battery collector on the devices (Reports\Collector in the Layer8 download); desktops and virtual machines have no battery and don''t appear. Click a family to open it.'
    Parameters  = @(
        @{ Name = 'WornBelow'; Prompt = 'Worn means health under'; Default = '60'
           Values = @(@('50', '50%'), @('60', '60% (the Health Dashboard''s line)'), @('70', '70%'), @('80', '80% (most vendors'' warranty line)')) }
    )
    DataSets    = @(
        @{
            Name      = 'Devices'
            Query     = 'BatteryHealth\Devices.sql'
            Show      = 'Grouped'
            Heading   = 'By model'
            EmptyText = 'No battery data. This report needs the Layer8 battery collector: see Reports\Collector\README.md in the Layer8 download for how to add it to hardware inventory. Desktops and virtual machines have no battery and never show here.'
            Tiles     = @(
                @{ Name = 'Laptops';      Expr = 'CountRows("Devices")'; Caption = 'Devices with a battery' }
                @{ Name = 'Worn';         Expr = 'Sum(Fields!IsWorn.Value, "Devices")'; Caption = 'Worn' }
                @{ Name = 'WornShare';    Expr = 'IIf(Sum(Fields!HasHealth.Value, "Devices") = 0, Nothing, 100.0 * Sum(Fields!IsWorn.Value, "Devices") / Sum(Fields!HasHealth.Value, "Devices"))'; Caption = 'Worn, share of those with a health figure'; Format = '0'; Suffix = '%'; Target = 10; Amber = 25; LowerIsBetter = $true; NoData = 'no health figures' }
                @{ Name = 'MedianHealth'; Expr = 'First(Fields!FleetMedian.Value, "Devices")'; Caption = 'Battery health, the median'; Format = '0'; Suffix = '%'; Target = 80; Amber = 60; NoData = 'no health figures' }
            )
            Groups    = @(
                @{ Field = 'Family' }
                @{ Field = 'Generation'; Label = '=Fields!Model.Value' }
            )
            DetailSort = '=Fields!Device.Value'
            Total     = $true
            Columns   = @(
                @{ Field = 'Device';       Header = 'Family / model / device'; Width = 2.0
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Key = 'Count';         Header = 'Devices'; Agg = 'Count'; Detail = '=""'; Format = 'N0'; Width = 0.6 }
                @{ Key = 'Worn';          Header = 'Worn';    Agg = '=Sum(Fields!IsWorn.Value)'; Detail = '=IIf(Fields!IsWorn.Value = 1, "Yes", "")'; Width = 0.55 }
                @{ Field = 'Health';      Header = 'Health %'; Agg = '=IIf(IsNothing(Avg(Fields!Health.Value)), Nothing, "avg " & Format(Avg(Fields!Health.Value), "0"))'; Format = '0'; Width = 0.75 }
                @{ Key = 'Lowest';        Header = 'Lowest %'; Agg = '=Min(Fields!Health.Value)'; Detail = '=""'; Format = '0'; Width = 0.7 }
                @{ Field = 'FullWh';      Header = 'Holds Wh'; Format = '0.0'; Width = 0.7 }
                @{ Field = 'DesignWh';    Header = 'New Wh';  Agg = 'One'; Format = '0.0'; Width = 0.65 }
                @{ Field = 'Cycles';      Header = 'Cycles';  Agg = '=IIf(IsNothing(Avg(Fields!Cycles.Value)), Nothing, "avg " & Format(Avg(Fields!Cycles.Value), "N0"))'; Format = 'N0'; Width = 0.75 }
                @{ Field = 'BatteryMaker'; Header = 'Battery maker'; Agg = 'One'; Width = 1.1 }
                @{ Field = 'Inventoried'; Header = 'Inventoried'; Agg = 'Max'; Format = 'd'; Width = 0.8 }
            )
            ExtraFields = @('Batteries', 'Chemistry', 'BatterySerial', 'HasHealth', 'WornBelow')
        }
        @{
            Name      = 'Worn'
            Query     = 'BatteryHealth\Worn.sql'
            Heading   = 'Worn batteries, worst first (up to 500)'
            Note      = 'One row per battery. The maker and serial number are what a replacement order usually asks for.'
            EmptyText = 'No worn batteries at this line, or no collector data.'
            Columns   = @(
                @{ Field = 'Device';        Header = 'Device';  Width = 1.4
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Field = 'Model';         Header = 'Model';   Width = 1.8 }
                @{ Field = 'Health';        Header = 'Health %'; Format = '0'; Width = 0.7 }
                @{ Field = 'FullWh';        Header = 'Holds Wh'; Format = '0.0'; Width = 0.7 }
                @{ Field = 'DesignWh';      Header = 'New Wh';  Format = '0.0'; Width = 0.65 }
                @{ Field = 'Cycles';        Header = 'Cycles';  Format = 'N0'; Width = 0.6 }
                @{ Field = 'BatteryMaker';  Header = 'Battery maker'; Width = 1.1 }
                @{ Field = 'BatterySerial'; Header = 'Battery serial'; Width = 1.2 }
                @{ Field = 'Inventoried';   Header = 'Inventoried'; Format = 'd'; Width = 0.8 }
            )
        }
    )
}
