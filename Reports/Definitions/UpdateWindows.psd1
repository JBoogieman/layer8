# Update windows: which maintenance windows decide when devices install updates. Build-Layer8Reports.ps1 turns this into Rdl\Update windows.rdl.
@{
    Name        = 'Update windows'
    Description = 'Which maintenance windows decide when each device installs updates, and the devices whose window never comes.'
    Help        = @(
        'All over: its only windows have passed, so updates wait for good. Too short: no window is as long as you picked. No window: a required update installs, and may restart the device, at its deadline.'
        'It looks at every collection the device is in. You only see windows on collections your role can see.'
        'Useful from: the shortest window updates fit in. Set on collection ID shows the windows of one collection; leave it blank for all.'
    )
    Parameters  = @(
        @{ Name = 'MinMinutes'; Prompt = 'Useful from'; Default = '120'
           Values = @(@('60', '1 hour'), @('90', '1.5 hours'), @('120', '2 hours'), @('180', '3 hours'), @('240', '4 hours')) }
        @{ Name = 'Show'; Prompt = 'Show'; Default = 'Problems'
           Values = @(@('Problems', 'All over or too short'), @('Ok', 'With a useful window'), @('Over', 'All over'), @('Short', 'Too short'), @('None', 'No window'), @('All', 'All devices')) }
        @{ Name = 'WindowColl'; Prompt = 'Set on collection ID'; Default = ''; AllowBlank = $true }
    )
    DataSets    = @(
        @{
            Name  = 'Devices'
            Query = 'UpdateWindows\Devices.sql'
            Show  = 'Tiles'
            Tiles = @(
                @{ Name = 'Devices'; Expr = 'CountRows("Devices")'; Caption = 'Devices'; Drill = @{ Self = @{ Show = 'All'; WindowColl = '' } } }
                @{ Name = 'Ok';      Expr = 'Sum(Fields!IsOk.Value, "Devices")'; Caption = 'With a useful window'; Drill = @{ Self = @{ Show = 'Ok'; WindowColl = '' } } }
                @{ Name = 'Over';    Expr = 'Sum(Fields!IsOver.Value, "Devices")'; Caption = 'All over'; Target = 0; Amber = 10; LowerIsBetter = $true; Drill = @{ Self = @{ Show = 'Over'; WindowColl = '' } } }
                @{ Name = 'Short';   Expr = 'Sum(Fields!IsShort.Value, "Devices")'; Caption = 'Too short'; Target = 0; Amber = 10; LowerIsBetter = $true; Drill = @{ Self = @{ Show = 'Short'; WindowColl = '' } } }
                @{ Name = 'None';    Expr = 'Sum(Fields!IsNone.Value, "Devices")'; Caption = 'No window'; Drill = @{ Self = @{ Show = 'None'; WindowColl = '' } } }
            )
        }
        @{
            Name      = 'Windows'
            Query     = 'UpdateWindows\Windows.sql'
            Heading   = 'Windows that reach these devices'
            EmptyText = 'No maintenance window reaches a device in this collection.'
            Columns   = @(
                @{ Field = 'WindowName';     Header = 'Window';        Width = 1.5; Drill = @{ Self = @{ Show = 'All'; WindowColl = '=Fields!CollectionID.Value' } } }
                @{ Field = 'CollectionName'; Header = 'On collection'; Width = 1.8 }
                @{ Field = 'WindowType';     Header = 'For';           Width = 1.2 }
                @{ Field = 'Status';         Header = 'Status';        Width = 0.8; Tone = @{ Bad = 'Over'; Warn = 'Too short', 'Turned off'; Good = 'OK' } }
                @{ Field = 'Schedule';       Header = 'Schedule';      Width = 2.3 }
                @{ Field = 'Clock';          Header = 'Clock';         Width = 0.85 }
                @{ Field = 'Hours';          Header = 'Hours';         Format = 'N1'; Width = 0.65 }
                @{ Field = 'Devices';        Header = 'Devices';       Format = 'N0'; Width = 0.75; Drill = @{ Self = @{ Show = 'All'; WindowColl = '=Fields!CollectionID.Value' } } }
            )
        }
        @{
            Name      = 'List'
            List      = $true
            Source    = 'Devices'
            Heading   = '="Devices" & IIf(Parameters!WindowColl.Value = "", "", " in collection " & Parameters!WindowColl.Value) & IIf(Parameters!Show.Value = "All", "", ": " & Parameters!Show.Label)'
            Filter    = '=IIf(Parameters!WindowColl.Value = "" Or Fields!InWindowColl.Value = 1, IIf(Parameters!Show.Value = "Problems", Fields!IsOver.Value + Fields!IsShort.Value, IIf(Parameters!Show.Value = "Ok", Fields!IsOk.Value, IIf(Parameters!Show.Value = "Over", Fields!IsOver.Value, IIf(Parameters!Show.Value = "Short", Fields!IsShort.Value, IIf(Parameters!Show.Value = "None", Fields!IsNone.Value, 1))))), 0)'
            EmptyText = 'No device in this collection fits.'
            Columns   = @(
                @{ Field = 'Device'; Header = 'Device'; Width = 1.4
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Field = 'Kind';         Header = 'Kind';           Width = 0.95 }
                @{ Field = 'Status';       Header = 'Status';         Width = 0.85; Tone = @{ Bad = 'All over'; Warn = 'Too short'; Good = 'OK' } }
                @{ Field = 'Means';        Header = 'What happens';   Width = 2.25 }
                @{ Field = 'Windows';      Header = 'Windows';        Format = 'N0'; Width = 0.85 }
                @{ Field = 'LongestHours'; Header = 'Longest, hours'; Format = 'N1'; Width = 0.8 }
                @{ Field = 'WindowType';   Header = 'For';            Width = 1.1 }
                @{ Field = 'Names';        Header = 'Which';          Width = 1.8 }
            )
        }
    )
}
