# Hardware lifecycle: ported from layer8-reports. Build-Layer8Reports.ps1 turns this into Rdl\Hardware lifecycle.rdl.
@{
    Name        = 'Hardware lifecycle'
    Description = 'How old each model is, how many devices went quiet lately, and what likely replaced them.'
    Help        = @(
        'ConfigMgr deletes devices that stop checking in, so this counts what went quiet in the window, out of what was there when it began. Set the window to the site''s Delete Aged Discovery Data setting; its default is 90 days.'
        'Per year: the share of those here at the start that went quiet, scaled to a year.'
        'Likely replaced: its top user got a device in the window that is still active, paired one to one by the closest dates.'
        'Age: years since the site first saw the device (its serial number''s earliest record), not since it was bought. A device older than the site counts as younger than it is.'
        'Gone quiet: no contact for 30 days. At the top, Replace is the age a device is due for replacement, and Price what one costs (leave it blank for counts only).'
    )
    Parameters  = @(
        @{ Name = 'IdleDays'; Prompt = 'Quiet'; Default = '30'; Hidden = $true
           Values = @(@('14', '14 days'), @('30', '30 days'), @('60', '60 days')) }
        @{ Name = 'WindowDays'; Prompt = 'Window'; Default = '90'
           Values = @(@('60', '60 days'), @('90', '90 days'), @('120', '120 days'), @('180', '180 days')) }
        @{ Name = 'ReplaceYears'; Prompt = 'Replace'; Default = '5'
           Values = @(@('3', '3 years'), @('4', '4 years'), @('5', '5 years'), @('6', '6 years'), @('7', '7 years')) }
        @{ Name = 'Price'; Prompt = 'Price'; Default = ''; AllowBlank = $true }
        @{ Name = 'Show'; Prompt = 'Show'; Default = 'No'
           Values = @(@('No', 'Summary only'), @('All', 'All devices'), @('Departed', 'Gone quiet'), @('Replaced', 'Likely replaced'), @('Arrived', 'Arrived'), @('Forecast', 'In the forecast'), @('DueNow', 'Due now'), @('DueYear', 'Due within a year')) }
    )
    DataSets    = @(
        @{
            Name      = 'Devices'
            Query     = 'HardwareLifecycle\Devices.sql'
            Show      = 'Grouped'
            Heading   = 'By model'
            Note      = '="Gone quiet: here when the window began, and no contact with the site for " & First(Fields!IdleDaysUsed.Value, "Devices") & " days. Per year is worked out from the " & First(Fields!SpanDays.Value, "Devices") & " days it measures."'
            EmptyText = 'No devices with a ConfigMgr client in this collection.'
            Tiles     = @(
                @{ Name = 'Devices';  Expr = 'CountRows("Devices")'; Caption = 'Devices'; Drill = @{ Self = @{ Show = 'All' } } }
                @{ Name = 'Departed'; Expr = 'Sum(Fields!Departed.Value, "Devices")'; Caption = 'Gone quiet in the window'; Drill = @{ Self = @{ Show = 'Departed' } } }
                @{ Name = 'PerYear';  Expr = 'IIf(Sum(Fields!AtStart.Value, "Devices") = 0 Or First(Fields!SpanDays.Value, "Devices") <= 0, Nothing, 100 * Sum(Fields!Departed.Value, "Devices") / Sum(Fields!AtStart.Value, "Devices") * 365 / First(Fields!SpanDays.Value, "Devices"))'; Caption = 'Gone quiet per year'; Format = '0.0'; Suffix = '%'; NoData = '-' }
                @{ Name = 'Replaced'; Expr = 'Sum(Fields!Replaced.Value, "Devices")'; Caption = 'Of those, likely replaced'; Drill = @{ Self = @{ Show = 'Replaced' } } }
                @{ Name = 'Arrived';  Expr = 'Sum(Fields!Arrived.Value, "Devices")'; Caption = 'Arrived in the window'; Drill = @{ Self = @{ Show = 'Arrived' } } }
            )
            Pick      = $true
            Groups    = @(
                @{ Field = 'Family' }
                @{ Field = 'Generation'; Label = '=Fields!Model.Value' }
            )
            DetailSort = '=Fields!Device.Value'
            Total     = $true
            Columns   = @(
                @{ Field = 'Device';     Header = 'Family / model / device'; Width = 1.55
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Key = 'Count';        Header = 'Devices';   Agg = 'Count'; Detail = '=""'; Format = 'N0'; Width = 0.75; Set = @{ Show = 'All' } }
                @{ Field = 'AgeYears';   Header = 'Age';       Agg = '=IIf(Min(Fields!GenMedianAge.Value) = Max(Fields!GenMedianAge.Value), Format(Min(Fields!GenMedianAge.Value), "0.0"), Format(Min(Fields!GenMedianAge.Value), "0.0") & "-" & Format(Max(Fields!GenMedianAge.Value), "0.0")) & " median"'; Format = '0.0'; Width = 0.9; SortBy = '=Min(Fields!GenMedianAge.Value)' }
                @{ Field = 'AtStart';    Header = 'At start';  Agg = 'Sum'; Detail = '=IIf(Fields!AtStart.Value = 1, "Yes", "")'; Width = 0.6; Format = 'N0' }
                @{ Field = 'Departed';   Header = 'Gone quiet'; Agg = 'Sum'; Detail = '=IIf(Fields!Departed.Value = 1, "Yes", "")'; Width = 0.7; Set = @{ Show = 'Departed' }; Format = 'N0' }
                @{ Key = 'PerYear';      Header = 'Per year';  Agg = '=IIf(Sum(Fields!AtStart.Value) = 0 Or First(Fields!SpanDays.Value) <= 0, "-", CDbl(Sum(Fields!Departed.Value)) / IIf(Sum(Fields!AtStart.Value) = 0, 1, Sum(Fields!AtStart.Value)) * 365 / IIf(First(Fields!SpanDays.Value) <= 0, 1, First(Fields!SpanDays.Value)))'; Detail = '=""'; Width = 0.7; SortBy = '=IIf(Sum(Fields!AtStart.Value) = 0, -1.0, 1.0 * Sum(Fields!Departed.Value) / IIf(Sum(Fields!AtStart.Value) = 0, 1, Sum(Fields!AtStart.Value)))'; Format = '0.0%' }
                @{ Field = 'Arrived';    Header = 'Arrived';   Agg = 'Sum'; Detail = '=IIf(Fields!Arrived.Value = 1, "Yes", "")'; Width = 0.75; Set = @{ Show = 'Arrived' }; Format = 'N0' }
                @{ Field = 'Rebuilt';    Header = 'Rebuilt';   Agg = 'Sum'; Detail = '=IIf(Fields!Rebuilt.Value = 1, "Yes", "")'; Width = 0.7; Format = 'N0' }
                @{ Field = 'Lifecycle';  Header = 'State';     Width = 0.7 }
                @{ Field = 'LastActive'; Header = 'Last active'; Agg = 'Max'; Format = 'd'; Width = 0.8 }
                @{ Field = 'TopUser';    Header = 'Top user';  Width = 0.75; User = $true }
                @{ Field = 'ReplacedBy'; Header = 'Likely replaced by'; Agg = '=IIf(Sum(Fields!Replaced.Value) = 0, "", Sum(Fields!Replaced.Value) & " replaced")'; Detail = '=IIf(IsNothing(Fields!ReplacedBy.Value), "", Fields!ReplacedBy.Value & " (" & Fields!ReplacedByModel.Value & ")")'; Width = 1.1; Set = @{ Show = 'Replaced' }; SortBy = '=Sum(Fields!Replaced.Value)' }
            )
            ExtraFields = @('Status', 'Serial', 'Manufacturer', 'FirstSeenEver', 'OSInstalled', 'BiosVersion', 'Records', 'WindowDaysUsed', 'GenDepartedPerYear',
                            'InForecast', 'ReplaceDue', 'ReplaceDueSort', 'IsDueNow', 'IsDueYear', 'CostYear', 'PriceUsed', 'ReplaceYearsUsed')
        }
        @{
            Name      = 'Replacements'
            Source    = 'Devices'
            Show      = 'Grouped'
            Heading   = 'Likely replacements, most common first'
            Filter    = '=Fields!Replaced.Value'
            EmptyText = 'No likely replacements in the window.'
            Pick      = $true
            Groups    = @(
                @{ Field = 'ModelName'; Sort = '=CountRows()'; Descending = $true }
                @{ Field = 'ReplacedByModel'; Label = '="replaced by " & Fields!ReplacedByModel.Value'; Sort = '=CountRows()'; Descending = $true }
            )
            Details   = $false
            Columns   = @(
                @{ Field = 'ModelName'; Header = 'Old model / replaced by'; Width = 4.0 }
                @{ Key = 'Count';       Header = 'Devices'; Agg = 'Count'; Format = 'N0'; Width = 0.8; Set = @{ Show = 'Replaced' } }
            )
        }
        @{
            Name      = 'Forecast'
            Source    = 'Devices'
            Show      = 'Grouped'
            Together  = $true
            Heading   = 'Replacement forecast'
            Note      = '="Active devices by when they reach " & First(Fields!ReplaceYearsUsed.Value, "Devices") & " years old." & IIf(IsNothing(First(Fields!PriceUsed.Value, "Devices")), " Type a price per device to see the cost.", "")'
            Filter    = '=Fields!InForecast.Value'
            EmptyText = 'No active devices in this collection.'
            Pick      = $true
            Tiles     = @(
                @{ Name = 'DueNow';  Expr = 'Sum(Fields!IsDueNow.Value, "Devices")'; Caption = 'Due now'; Drill = @{ Self = @{ Show = 'DueNow' } } }
                @{ Name = 'DueYear'; Expr = 'Sum(Fields!IsDueYear.Value, "Devices")'; Caption = 'Due within a year, including now'; Drill = @{ Self = @{ Show = 'DueYear' } } }
                @{ Name = 'Cost';    Expr = 'Sum(Fields!CostYear.Value, "Devices")'; Caption = 'Cost within a year'; Format = 'N0'; NoData = '-' }
            )
            Groups    = @(
                @{ Field = 'ReplaceDue'; Sort = '=Min(Fields!ReplaceDueSort.Value)' }
                @{ Field = 'ModelName' }
            )
            Details   = $false
            Columns   = @(
                @{ Field = 'ReplaceDue'; Header = 'When / model'; Width = 3.0 }
                @{ Key = 'Count';        Header = 'Devices'; Agg = 'Count'; Format = 'N0'; Width = 0.8; Set = @{ Show = 'Forecast' } }
                @{ Key = 'Cost';         Header = 'Cost';    Agg = '=IIf(IsNothing(First(Fields!PriceUsed.Value)), "", Format(Count(Fields!Device.Value) * First(Fields!PriceUsed.Value), "N0"))'; Width = 1.2; SortBy = '=CountRows()' }
            )
        }
        @{
            Name      = 'List'
            List      = $true
            Source    = 'Devices'
            Picked    = @('Devices', 'Replacements', 'Forecast')
            Heading   = 'Devices'
            Filter    = '=IIf(Parameters!Show.Value = "No", 0, IIf(Parameters!Show.Value = "Departed", Fields!Departed.Value, IIf(Parameters!Show.Value = "Replaced", Fields!Replaced.Value, IIf(Parameters!Show.Value = "Arrived", Fields!Arrived.Value, IIf(Parameters!Show.Value = "Forecast", Fields!InForecast.Value, IIf(Parameters!Show.Value = "DueNow", Fields!IsDueNow.Value, IIf(Parameters!Show.Value = "DueYear", Fields!IsDueYear.Value, 1)))))))'
            Hint      = @{ When = '=Parameters!Show.Value = "No"'; Text = 'Devices: click a number above, or pick a list under Show at the top.' }
            EmptyText = 'No device in this collection fits.'
            Columns   = @(
                @{ Field = 'Device'; Header = 'Device'; Width = 1.4
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Field = 'ModelName'; Header = 'Model'; Width = 1.8 }
                @{ Field = 'AgeYears'; Header = 'Age'; Format = '0.0'; Width = 0.5 }
                @{ Field = 'Lifecycle'; Header = 'State'; Width = 1.0; Tone = @{ Warn = 'Gone quiet' } }
                @{ Field = 'ReplaceDue'; Header = 'Replace'; Width = 1.3; Tone = @{ Bad = 'Due now'; Warn = 'In the next 3 months' } }
                @{ Field = 'LastActive'; Header = 'Last active'; Format = 'd'; Width = 0.9 }
                @{ Field = 'TopUser'; Header = 'Top user'; Width = 1.4; User = $true }
                @{ Field = 'ReplacedBy'; Header = 'Likely replaced by'; Width = 1.4 }
            )
        }
    )
}
