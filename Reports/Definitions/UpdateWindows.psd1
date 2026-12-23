# Update windows: which maintenance windows decide when devices install updates. Build-Layer8Reports.ps1 turns this into Rdl\Update windows.rdl.
@{
    Name        = 'Update windows'
    Description = 'Which maintenance windows decide when each device in the collection installs updates, from every collection the device is in. All over: its only windows have passed, so updates wait for good. Too short: no window is as long as you picked. No window: a required update installs, and may restart the device, at its deadline. You only see windows on collections your role can see. Click a device name for its one-pager.'
    Parameters  = @(
        @{ Name = 'MinMinutes'; Prompt = 'Shortest useful window'; Default = '120'
           Values = @(@('60', '1 hour'), @('90', '1.5 hours'), @('120', '2 hours'), @('180', '3 hours'), @('240', '4 hours')) }
        @{ Name = 'Show'; Prompt = 'Show'; Default = 'Problems'
           Values = @(@('Problems', 'All over or too short'), @('None', 'No window'), @('All', 'All devices')) }
    )
    DataSets    = @(
        @{
            Name  = 'Devices'
            Query = 'UpdateWindows\Devices.sql'
            Show  = 'Tiles'
            Tiles = @(
                @{ Name = 'Devices'; Expr = 'CountRows("Devices")'; Caption = 'Devices' }
                @{ Name = 'Ok';      Expr = 'Sum(Fields!IsOk.Value, "Devices")'; Caption = 'With a useful window' }
                @{ Name = 'Over';    Expr = 'Sum(Fields!IsOver.Value, "Devices")'; Caption = 'All over'; Target = 0; Amber = 10; LowerIsBetter = $true }
                @{ Name = 'Short';   Expr = 'Sum(Fields!IsShort.Value, "Devices")'; Caption = 'Too short'; Target = 0; Amber = 10; LowerIsBetter = $true }
                @{ Name = 'None';    Expr = 'Sum(Fields!IsNone.Value, "Devices")'; Caption = 'No window' }
            )
        }
        @{
            Name      = 'Windows'
            Query     = 'UpdateWindows\Windows.sql'
            Heading   = 'Windows that reach these devices'
            EmptyText = 'No maintenance window reaches a device in this collection.'
            Columns   = @(
                @{ Field = 'WindowName';     Header = 'Window';        Width = 1.5 }
                @{ Field = 'CollectionName'; Header = 'On collection'; Width = 1.8 }
                @{ Field = 'WindowType';     Header = 'For';           Width = 1.2 }
                @{ Field = 'Status';         Header = 'Status';        Width = 0.8 }
                @{ Field = 'Schedule';       Header = 'Schedule';      Width = 2.3 }
                @{ Field = 'Clock';          Header = 'Clock';         Width = 0.85 }
                @{ Field = 'Hours';          Header = 'Hours';         Format = 'N1'; Width = 0.6 }
                @{ Field = 'Devices';        Header = 'Devices';       Format = 'N0'; Width = 0.7 }
            )
        }
        @{
            Name      = 'List'
            Source    = 'Devices'
            Heading   = 'Devices'
            Filter    = '=IIf(Parameters!Show.Value = "All", 1, IIf(Parameters!Show.Value = "None", Fields!IsNone.Value, Fields!IsOver.Value + Fields!IsShort.Value))'
            EmptyText = 'No device in this collection fits.'
            Columns   = @(
                @{ Field = 'Device'; Header = 'Device'; Width = 1.4
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Field = 'Kind';         Header = 'Kind';           Width = 0.95 }
                @{ Field = 'Status';       Header = 'Status';         Width = 0.85 }
                @{ Field = 'Means';        Header = 'What happens';   Width = 2.4 }
                @{ Field = 'Windows';      Header = 'Windows';        Format = 'N0'; Width = 0.7 }
                @{ Field = 'LongestHours'; Header = 'Longest, hours'; Format = 'N1'; Width = 0.7 }
                @{ Field = 'WindowType';   Header = 'For';            Width = 1.1 }
                @{ Field = 'Names';        Header = 'Which';          Width = 1.8 }
            )
        }
    )
}
