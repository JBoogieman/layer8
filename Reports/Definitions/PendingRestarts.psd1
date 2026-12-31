# Pending restarts: who is waiting for a restart and why. Build-Layer8Reports.ps1 turns this into Rdl\Pending restarts.rdl.
@{
    Name        = 'Pending restarts'
    Description = 'Devices waiting for a restart, why, and how long Windows has been up, longest first.'
    Help        = @(
        'Why: ConfigMgr, Windows Update, a file rename or a Windows feature.'
        'Up since is the device''s own time from its last hardware inventory.'
    )
    Parameters  = @(
        @{ Name = 'Show'; Prompt = 'Show'; Default = 'Pending'
           Values = @(@('Pending', 'Waiting for a restart'), @('Week', 'Waiting, up 7 days or more'), @('ConfigMgr', 'For a ConfigMgr install'), @('WU', 'For Windows Update'), @('NoData', 'No restart data'), @('All', 'All devices')) }
    )
    DataSets    = @(
        @{
            Name  = 'Devices'
            Query = 'PendingRestarts\Devices.sql'
            Show  = 'Tiles'
            Tiles = @(
                @{ Name = 'Devices';  Expr = 'CountRows("Devices")'; Caption = 'Devices'; Drill = @{ Self = @{ Show = 'All' } } }
                @{ Name = 'Pending';  Expr = 'Sum(Fields!IsPending.Value, "Devices")'; Caption = 'Waiting for a restart'; Target = 0; Amber = 50; LowerIsBetter = $true; Drill = @{ Self = @{ Show = 'Pending' } } }
                @{ Name = 'Week';     Expr = 'Sum(Fields!IsPendingWeek.Value, "Devices")'; Caption = 'Waiting, up 7 days or more'; Target = 0; Amber = 10; LowerIsBetter = $true; Drill = @{ Self = @{ Show = 'Week' } } }
                @{ Name = 'ConfigMgr'; Expr = 'Sum(Fields!IsConfigMgr.Value, "Devices")'; Caption = 'For a ConfigMgr install'; Drill = @{ Self = @{ Show = 'ConfigMgr' } } }
                @{ Name = 'WU';       Expr = 'Sum(Fields!IsWindowsUpdate.Value, "Devices")'; Caption = 'For Windows Update'; Drill = @{ Self = @{ Show = 'WU' } } }
                @{ Name = 'NoData';   Expr = 'Sum(Fields!IsNoData.Value, "Devices")'; Caption = 'No restart data'; Drill = @{ Self = @{ Show = 'NoData' } } }
            )
        }
        @{
            Name      = 'List'
            List      = $true
            Source    = 'Devices'
            Heading   = 'Devices'
            Filter    = '=IIf(Parameters!Show.Value = "Pending", Fields!IsPending.Value, IIf(Parameters!Show.Value = "Week", Fields!IsPendingWeek.Value, IIf(Parameters!Show.Value = "ConfigMgr", Fields!IsConfigMgr.Value, IIf(Parameters!Show.Value = "WU", Fields!IsWindowsUpdate.Value, IIf(Parameters!Show.Value = "NoData", Fields!IsNoData.Value, 1)))))'
            EmptyText = 'No device in this collection is waiting for a restart.'
            Columns   = @(
                @{ Field = 'Device'; Header = 'Device'; Width = 1.3
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Field = 'Pending';         Header = 'Pending';       Width = 0.8; Tone = @{ Warn = 'Yes' } }
                @{ Field = 'Reasons';         Header = 'Why';           Width = 2 }
                @{ Field = 'LastBoot';        Header = 'Up since'; Format = 'd'; Width = 0.9; Hover = 'g' }
                @{ Field = 'DaysUp';          Header = 'Days up';       Format = 'N0'; Width = 0.6 }
                @{ Field = 'LastActive';      Header = 'Last active';   Format = 'd'; Width = 0.9; Hover = 'g' }
                @{ Field = 'TopUser';         Header = 'Top user';      Width = 1.55; User = $true }
                @{ Field = 'OperatingSystem'; Header = 'Windows';       Width = 1.95 }
            )
        }
    )
}
