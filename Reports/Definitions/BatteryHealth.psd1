# Battery health. Build-Layer8Reports.ps1 turns this into Rdl\Battery health.rdl.
@{
    Name        = 'Battery health'
    Description = 'How much of their design capacity laptop batteries still hold, how fast they lose it, and when each will be worn.'
    Setup       = 'Real figures need Reports\Inventory\Battery-Health.mof imported once in Client Settings.'
    Help        = @(
        'Worn: health under the line you pick at the top (60% matches the Health Dashboard). Watch: under 80%.'
        'Worn by: when a battery reaches that line if it keeps losing capacity at its recent rate.'
        'Without the inventory import the report lists the laptops and says why there is no figure.'
    )
    Parameters  = @(
        @{ Name = 'WornBelow'; Prompt = 'Worn below'; Default = '60'
           Values = @(@('40', '40%'), @('50', '50%'), @('60', '60%'), @('70', '70%')) }
        @{ Name = 'Days'; Prompt = 'Trend over'; Default = '90'
           Values = @(@('30', '30 days'), @('90', '90 days'), @('180', '180 days')) }
        @{ Name = 'Show'; Prompt = 'Show'; Default = 'Listed'
           Values = @(@('Listed', 'Worn, watch and bad readings'), @('Figure', 'With a health figure'), @('Worn', 'Worn'), @('Watch', 'Watch (under 80%)'), @('NoFigure', 'No health figure'), @('All', 'All laptops')) }
    )
    DataSets    = @(
        @{
            Name      = 'Devices'
            List      = $true
            Query     = 'BatteryHealth\Devices.sql'
            Heading   = 'Laptops'
            Filter    = '=IIf(Parameters!Show.Value = "Listed", Fields!IsListed.Value, IIf(Parameters!Show.Value = "Figure", Fields!HasHealth.Value, IIf(Parameters!Show.Value = "Worn", Fields!IsWorn.Value, IIf(Parameters!Show.Value = "Watch", Fields!IsWatch.Value, IIf(Parameters!Show.Value = "NoFigure", Fields!IsNoFigure.Value, 1)))))'
            # Rows are filtered to Worn, Watch and Bad reading, so an empty list can mean all are fine.
            EmptyText = '=IIf(CountRows("Devices") = 0, "No laptops in this collection. Desktops and virtual machines have no battery and don''t show here.", "None.")'
            Tiles     = @(
                @{ Name = 'Laptops';      Expr = 'CountRows("Devices")'; Caption = 'Laptops'; Drill = @{ Self = @{ Show = 'All' } } }
                @{ Name = 'WithFigure';   Expr = 'IIf(CountRows("Devices") = 0, 0, Sum(Fields!HasHealth.Value, "Devices"))'; Caption = 'With a health figure'; Drill = @{ Self = @{ Show = 'Figure' } } }
                @{ Name = 'WornShare';    Expr = 'IIf(Sum(Fields!HasHealth.Value, "Devices") = 0, Nothing, 100.0 * Sum(Fields!IsWorn.Value, "Devices") / Sum(Fields!HasHealth.Value, "Devices"))'; Caption = 'Worn, share of those with a figure'; Format = '0'; Suffix = '%'; Target = 10; Amber = 25; LowerIsBetter = $true; NoData = 'none yet'; Drill = @{ Self = @{ Show = 'Worn' } } }
                @{ Name = 'Watch';        Expr = 'IIf(CountRows("Devices") = 0, 0, Sum(Fields!IsWatch.Value, "Devices"))'; Caption = 'Watch (under 80%)'; Drill = @{ Self = @{ Show = 'Watch' } } }
                @{ Name = 'MedianHealth'; Expr = 'First(Fields!FleetMedian.Value, "Devices")'; Caption = 'Battery health, the median'; Format = '0'; Suffix = '%'; Target = 80; Amber = 60; NoData = 'none yet' }
                @{ Name = 'NoFigure';     Expr = 'IIf(CountRows("Devices") = 0, 0, Sum(Fields!IsNoFigure.Value, "Devices"))'; Caption = 'No health figure (see By model)'; Drill = @{ Self = @{ Show = 'NoFigure' } } }
            )
            Picked    = 'ByModel'
            OrderBy   = @('=Fields!StatusOrder.Value', '=Fields!Health.Value')
            Columns   = @(
                @{ Field = 'Device'; Header = 'Device'; Width = 1.25
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Field = 'Status';       Header = 'Status';    Width = 0.85; Tone = @{ Bad = 'Worn'; Warn = 'Watch', 'Bad reading' } }
                @{ Field = 'Model';        Header = 'Model';     Width = 1.25 }
                @{ Field = 'Health';       Header = 'Health %';  Format = '0'; Width = 0.7 }
                @{ Field = 'Lost';         Header = 'Lost (pts)'; Format = '0.0'; Width = 0.65 }
                @{ Field = 'CrossBy';      Header = 'Worn by';   Format = 'MMM yyyy'; Width = 0.7 }
                @{ Field = 'FullWh';       Header = 'Holds Wh';  Format = '0.0'; Width = 0.65 }
                @{ Field = 'DesignWh';     Header = 'New Wh';    Format = '0.0'; Width = 0.55 }
                @{ Field = 'Cycles';       Header = 'Cycles';    Format = 'N0'; Width = 0.7 }
                @{ Field = 'BatteryMaker'; Header = 'Battery maker'; Width = 0.75 }
                @{ Field = 'BatterySerial'; Header = 'Battery serial'; Width = 0.85 }
                @{ Field = 'Note';         Header = 'Note';      Width = 1.1 }
            )
            ExtraFields = @('LastUser', 'StatusOrder', 'Manufacturer', 'Family', 'Generation', 'Batteries', 'SpanDays', 'Chemistry', 'Inventoried', 'Source',
                'IsGood', 'IsBadReading', 'IsNoFigure', 'WornBelow', 'DaysUsed', 'WearClassesOn')
        }
        @{
            Name      = 'ByModel'
            Source    = 'Devices'
            Show      = 'Grouped'
            Heading   = 'By model, the most worn first'
            EmptyText = 'No laptops in this collection.'
            Pick      = $true
            Groups    = @(
                @{ Field = 'Family'; Descending = $true
                   Sort = '=IIf(Sum(Fields!HasHealth.Value) = 0, -1.0, 1.0 * Sum(Fields!IsWorn.Value) / Sum(Fields!HasHealth.Value))' }
                @{ Field = 'Generation'; Label = '=Fields!Model.Value'; Descending = $true
                   Sort = '=IIf(Sum(Fields!HasHealth.Value) = 0, -1.0, 1.0 * Sum(Fields!IsWorn.Value) / Sum(Fields!HasHealth.Value))' }
            )
            DetailSort = '=Fields!StatusOrder.Value'
            Total     = $true
            Columns   = @(
                @{ Field = 'Device';       Header = 'Family / model / device'; Width = 1.8
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Key = 'Count';          Header = 'Laptops'; Agg = 'Count'; Detail = '=""'; Format = 'N0'; Width = 0.75; Set = @{ Show = 'All' } }
                @{ Field = 'Status';       Header = 'Worn';    Agg = '=Sum(Fields!IsWorn.Value)'; Format = 'N0'; Width = 0.7; Set = @{ Show = 'Worn' } }
                @{ Key = 'WornShare';      Header = 'Worn %';  Agg = '=IIf(Sum(Fields!HasHealth.Value) = 0, Nothing, 100.0 * Sum(Fields!IsWorn.Value) / Sum(Fields!HasHealth.Value))'; Detail = '=""'; Format = '0'; Width = 0.6 }
                @{ Key = 'Watch';          Header = 'Watch';   Agg = '=Sum(Fields!IsWatch.Value)'; Detail = '=""'; Format = 'N0'; Width = 0.65; Set = @{ Show = 'Watch' } }
                @{ Key = 'NoFig';          Header = 'No figure'; Agg = '=Sum(Fields!IsNoFigure.Value)'; Detail = '=""'; Format = 'N0'; Width = 0.65; Set = @{ Show = 'NoFigure' } }
                @{ Field = 'Health';       Header = 'Health %'; Agg = '=IIf(IsNothing(Avg(Fields!Health.Value)), Nothing, "avg " & Format(Avg(Fields!Health.Value), "0"))'; Format = '0'; Width = 0.7; SortBy = '=Avg(Fields!Health.Value)' }
                @{ Key = 'Lowest';         Header = 'Lowest %'; Agg = '=Min(Fields!Health.Value)'; Detail = '=""'; Format = '0'; Width = 0.7 }
                @{ Field = 'Lost';         Header = 'Lost (pts)'; Agg = '=IIf(IsNothing(Avg(Fields!Lost.Value)), Nothing, "avg " & Format(Avg(Fields!Lost.Value), "0.0"))'; Format = '0.0'; Width = 0.7; SortBy = '=Avg(Fields!Lost.Value)' }
                @{ Field = 'Cycles';       Header = 'Cycles';  Agg = '=IIf(IsNothing(Avg(Fields!Cycles.Value)), Nothing, "avg " & Format(Avg(Fields!Cycles.Value), "N0"))'; Format = 'N0'; Width = 0.65; SortBy = '=Avg(Fields!Cycles.Value)' }
                @{ Field = 'Note';         Header = 'Note';    Width = 1.1 }
                @{ Field = 'Inventoried';  Header = 'Inventoried'; Agg = 'Max'; Format = 'd'; Width = 1.0 }
            )
        }
    )
}
