# Days to patch: how many days devices take to get each month's Windows update. Build-Layer8Reports.ps1 turns this into Rdl\Days to patch.rdl.
@{
    Name        = 'Days to patch'
    Description = 'How many days devices take to get each month''s Windows update, and which ones hold it back.'
    Setup       = 'Needs the Quick Fix Engineering class, which is off by default: tick it in client settings, Hardware Inventory, Set Classes.'
    Help        = @(
        'Days count from the second Tuesday, when Microsoft releases the month''s update, to the day Windows says it was installed. It works when updates come from WSUS or Intune too.'
        'A newer update counts for the months before it, because it contains them. The date can be late, never early: an update replaced between two inventories isn''t seen, and an evening install can count a day late because Windows notes the day in UTC.'
        'Half patched by day: half the counted devices had it by then. Waiting devices count too, so slow ones can''t make the number look good. A dash: not that many have it yet, or the goal''s days haven''t passed.'
        'Counted: patched with a date, or still waiting at the last inventory. Not counted: everything else, with the reason in the list. The newest month runs up to a week behind, because inventory does.'
        'Only months from the last 90 days: inventory history goes back that far, and older months would show only the slow devices. Windows 10 and 11, not servers.'
        'Estimated: that month came out after this report''s list of Microsoft''s updates, so the update was worked out from the devices. Needs a newer list: it couldn''t be worked out. A newer version of this report has it.'
    )
    Parameters  = @(
        @{ Name = 'Month'; Prompt = 'Month'; ValuesQuery = 'DaysToPatch\MonthList.sql' }
        @{ Name = 'Goal'; Prompt = 'Goal'; Default = '14'
           Values = @(@('7', '7 days'), @('14', '14 days'), @('21', '21 days'), @('30', '30 days')) }
        @{ Name = 'Show'; Prompt = 'Show'; Default = 'No'
           Values = @(@('No', 'Summary only'), @('Waiting', 'Not patched yet'), @('Over', 'Patched after the goal'), @('InGoal', 'Patched within the goal'), @('Patched', 'Patched'), @('Counted', 'Counted'), @('NotCounted', 'Not counted'), @('All', 'All devices')) }
    )
    DataSets    = @(
        @{
            Name  = 'Devices'
            Query = 'DaysToPatch\Devices.sql'
            Show  = 'Tiles'
            Tiles = @(
                @{ Name = 'Half';       Expr = 'First(Fields!HalfDays.Value, "Devices")'; Caption = 'Half patched by day'; Format = 'N0'; NoData = '-' }
                @{ Name = 'Ninety';     Expr = 'First(Fields!NinetyDays.Value, "Devices")'; Caption = '90% patched by day'; Format = 'N0'; NoData = '-' }
                @{ Name = 'InGoal';     Expr = 'First(Fields!InGoalShare.Value, "Devices")'; Caption = 'Patched within the goal'; Format = '0%'; NoData = '-'; Target = 0.9; Amber = 0.75; Drill = @{ Self = @{ Show = 'InGoal' } } }
                @{ Name = 'Waiting';    Expr = 'Sum(Fields!IsWaiting.Value, "Devices")'; Caption = 'Not patched yet'; Drill = @{ Self = @{ Show = 'Waiting' } } }
                @{ Name = 'NotCounted'; Expr = 'Sum(Fields!IsNotCounted.Value, "Devices")'; Caption = 'Not counted'; Drill = @{ Self = @{ Show = 'NotCounted' } } }
            )
        }
        @{
            Name   = 'Lines'
            Query  = 'DaysToPatch\Months.sql'
            Show   = 'Line'
            Filter = '=IIf(Fields!Part.Value = "Line", 1, 0)'
            Chart  = @{ Title = 'Devices patched, by days since the release (%)'; Category = '=Fields!Day.Value'; Value = 'SharePercent'; Format = '0'; Max = 100; Width = 10; Height = 2.8
                        Axis = 'Days since the release'; Series = '=Fields!MonthName.Value'; SeriesSort = '=Fields!Nr.Value'
                        SeriesColor = '=Choose(Fields!Nr.Value + 1, "#1B5E20", "#EF6C00", "#90A4AE")'
                        Empty = 'No installed updates reported' }
        }
        @{
            Name      = 'Months'
            Source    = 'Lines'
            Heading   = 'Month by month'
            Filter    = '=IIf(Fields!Part.Value = "Month", 1, 0)'
            EmptyText = 'No devices with a ConfigMgr client in this collection.'
            Columns   = @(
                @{ Field = 'MonthName';    Header = 'Month'; Width = 2.0; Drill = @{ Self = @{ Month = '=Fields!MonthNr.Value'; Show = 'No' } } }
                @{ Field = 'Released';     Header = 'Released'; Format = 'd'; Width = 1.0 }
                @{ Field = 'HalfDays';     Header = 'Half by day'; Format = 'N0'; Width = 0.9 }
                @{ Field = 'NinetyDays';   Header = '90% by day'; Format = 'N0'; Width = 0.9 }
                @{ Field = 'InGoalShare';  Header = 'Within the goal'; Format = '0%'; Width = 1.0; Drill = @{ Self = @{ Month = '=Fields!MonthNr.Value'; Show = 'InGoal' } } }
                @{ Field = 'PatchedShare'; Header = 'Patched so far'; Format = '0%'; Width = 1.0 }
                @{ Field = 'Patched';      Header = 'Patched'; Format = 'N0'; Width = 0.9; Drill = @{ Self = @{ Month = '=Fields!MonthNr.Value'; Show = 'Patched' } } }
                @{ Field = 'Waiting';      Header = 'Not patched yet'; Format = 'N0'; Width = 1.0; Drill = @{ Self = @{ Month = '=Fields!MonthNr.Value'; Show = 'Waiting' } } }
                @{ Field = 'NotCounted';   Header = 'Not counted'; Format = 'N0'; Width = 0.9; Drill = @{ Self = @{ Month = '=Fields!MonthNr.Value'; Show = 'NotCounted' } } }
            )
        }
        @{
            Name      = 'ByModel'
            Source    = 'Devices'
            Show      = 'Grouped'
            Heading   = '="By model" & IIf(CountRows("Devices") = 0, "", ": " & First(Fields!MonthName.Value, "Devices"))'
            EmptyText = 'No devices with a ConfigMgr client in this collection.'
            Pick      = $true
            Groups    = @(
                @{ Field = 'Family' }
                @{ Field = 'Generation'; Label = '=Fields!Model.Value' }
            )
            Details   = $false
            Columns   = @(
                @{ Field = 'Model';         Header = 'Family / model';  Width = 2.8 }
                @{ Field = 'IsCounted';     Header = 'Counted';         Agg = 'Sum'; Format = 'N0'; Width = 0.9; Set = @{ Show = 'Counted' } }
                @{ Field = 'ModelHalfDays'; Header = 'Half by day';     Agg = 'Range'; Format = '0'; Width = 1.0 }
                @{ Field = 'IsInGoal';      Header = 'Within the goal'; Agg = 'Sum'; Format = 'N0'; Width = 1.0; Set = @{ Show = 'InGoal' } }
                @{ Field = 'IsOverGoal';    Header = 'After the goal';  Agg = 'Sum'; Format = 'N0'; Width = 1.0; Set = @{ Show = 'Over' } }
                @{ Field = 'IsWaiting';     Header = 'Not patched yet'; Agg = 'Sum'; Format = 'N0'; Width = 1.0; Set = @{ Show = 'Waiting' } }
                @{ Field = 'IsNotCounted';  Header = 'Not counted';     Agg = 'Sum'; Format = 'N0'; Width = 0.95; Set = @{ Show = 'NotCounted' } }
            )
        }
        @{
            Name      = 'List'
            List      = $true
            Source    = 'Devices'
            Picked    = 'ByModel'
            Heading   = '="Devices" & IIf(CountRows("Devices") = 0, "", ", " & First(Fields!MonthName.Value, "Devices"))'
            Filter    = '=IIf(Parameters!Show.Value = "No", 0, IIf(Parameters!Show.Value = "Waiting", Fields!IsWaiting.Value, IIf(Parameters!Show.Value = "Over", Fields!IsOverGoal.Value, IIf(Parameters!Show.Value = "InGoal", Fields!IsInGoal.Value, IIf(Parameters!Show.Value = "Patched", Fields!IsPatched.Value, IIf(Parameters!Show.Value = "Counted", Fields!IsCounted.Value, IIf(Parameters!Show.Value = "NotCounted", Fields!IsNotCounted.Value, 1)))))))'
            EmptyText = 'No device in this collection fits.'
            Hint      = @{ When = '=Parameters!Show.Value = "No"'; Text = 'Devices: click a number above, or pick a list under Show at the top.' }
            Columns   = @(
                @{ Field = 'Device'; Header = 'Device'; Width = 1.1
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Field = 'Model';         Header = 'Model';         Width = 1.4 }
                @{ Field = 'Status';        Header = 'Status';        Width = 1.05; Tone = @{ Bad = 'Not patched yet'; Good = 'Patched' } }
                @{ Field = 'Days';          Header = 'Days';          Format = 'N0'; Width = 0.6 }
                @{ Field = 'InstalledOn';   Header = 'Installed';     Format = 'd'; Width = 0.8 }
                @{ Field = 'KB';            Header = 'Update';        Width = 0.8 }
                @{ Field = 'Reason';        Header = 'Why not counted'; Width = 1.35 }
                @{ Field = 'Build';         Header = 'Windows build'; Width = 0.9 }
                @{ Field = 'TopUser';       Header = 'Top user';      Width = 1.15; User = $true }
                @{ Field = 'LastInventory'; Header = 'Inventory';     Format = 'd'; Width = 0.85; Hover = 'g' }
            )
        }
    )
}
