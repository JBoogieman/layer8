# Microsoft 365 Apps: Office version and update channel per device. Build-Layer8Reports.ps1 turns this into Rdl\Microsoft 365 Apps.rdl.
@{
    Name        = 'Microsoft 365 Apps'
    Description = 'Which Microsoft 365 Apps version and channel each device runs, and which are behind the newest on their channel.'
    Help        = @(
        'No internet lookup: newest is the newest build seen on that channel in this collection, so if every device is behind, they all look current.'
        'Channel comes from the device''s update channel setting, its policy or its install source, in that order.'
    )
    Parameters  = @(
        @{ Name = 'Show'; Prompt = 'Show'; Default = 'Behind'
           Values = @(@('Behind', 'Behind on their channel'), @('Office', 'With Microsoft 365 Apps'), @('UpdatesOff', 'Office updates turned off'), @('NotFound', 'No Microsoft 365 Apps found'), @('All', 'All devices')) }
    )
    DataSets    = @(
        @{
            Name  = 'Devices'
            Query = 'Microsoft365Apps\Devices.sql'
            Show  = 'Tiles'
            Tiles = @(
                @{ Name = 'Devices';    Expr = 'CountRows("Devices")'; Caption = 'Devices'; Drill = @{ Self = @{ Show = 'All' } } }
                @{ Name = 'Office';     Expr = 'Sum(Fields!HasOffice.Value, "Devices")'; Caption = 'With Microsoft 365 Apps'; Drill = @{ Self = @{ Show = 'Office' } } }
                @{ Name = 'Newest';     Expr = 'IIf(Sum(Fields!HasOffice.Value, "Devices") = 0, Nothing, Sum(Fields!IsNewest.Value, "Devices") / IIf(Sum(Fields!HasOffice.Value, "Devices") = 0, 1, Sum(Fields!HasOffice.Value, "Devices")))'; Caption = 'On the newest build seen for their channel'; Format = '0%'; Target = 0.95; Amber = 0.8 }
                @{ Name = 'Behind';     Expr = 'Sum(Fields!IsBehind.Value, "Devices")'; Caption = 'Behind'; Target = 0; Amber = 50; LowerIsBetter = $true; Drill = @{ Self = @{ Show = 'Behind' } } }
                @{ Name = 'UpdatesOff'; Expr = 'Sum(Fields!IsUpdatesOff.Value, "Devices")'; Caption = 'Office updates turned off'; Target = 0; Amber = 5; LowerIsBetter = $true; Drill = @{ Self = @{ Show = 'UpdatesOff' } } }
                @{ Name = 'NotFound';   Expr = 'Sum(Fields!IsNotFound.Value, "Devices")'; Caption = 'No Microsoft 365 Apps found'; Drill = @{ Self = @{ Show = 'NotFound' } } }
            )
        }
        @{
            Name      = 'Versions'
            Source    = 'Devices'
            Show      = 'Grouped'
            Heading   = 'Channels and versions'
            Filter    = '=Fields!HasOffice.Value'
            EmptyText = 'No device in this collection reports Microsoft 365 Apps.'
            Pick      = $true
            Groups    = @(
                @{ Field = 'Channel' }
                @{ Field = 'Version' }
            )
            Details   = $false
            Columns   = @(
                @{ Field = 'Channel'; Header = 'Channel / version'; Width = 3.0 }
                @{ Key = 'Count';     Header = 'Devices'; Agg = 'Count'; Format = 'N0'; Width = 0.8; Set = @{ Show = 'Office' } }
                @{ Field = 'IsBehind'; Header = 'Behind'; Agg = 'Sum'; Format = 'N0'; Width = 0.8; Set = @{ Show = 'Behind' } }
                @{ Field = 'NewestVersion'; Header = 'Newest seen on channel'; Agg = 'First'; Width = 1.6 }
                @{ Field = 'IsUpdatesOff'; Header = 'Updates off'; Agg = 'Sum'; Format = 'N0'; Width = 0.9; Set = @{ Show = 'UpdatesOff' } }
            )
        }
        @{
            Name      = 'List'
            List      = $true
            Source    = 'Devices'
            Heading   = 'Devices'
            Filter    = '=IIf(Parameters!Show.Value = "Behind", Fields!IsBehind.Value, IIf(Parameters!Show.Value = "Office", Fields!HasOffice.Value, IIf(Parameters!Show.Value = "UpdatesOff", Fields!IsUpdatesOff.Value, IIf(Parameters!Show.Value = "NotFound", Fields!IsNotFound.Value, 1))))'
            EmptyText = 'No device in this collection is behind the newest build seen on its channel.'
            Picked    = 'Versions'
            Columns   = @(
                @{ Field = 'Device'; Header = 'Device'; Width = 1.3
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Field = 'Status';         Header = 'Status';     Width = 0.9; Tone = @{ Warn = 'Behind'; Good = 'Newest seen' } }
                @{ Field = 'Channel';        Header = 'Channel';    Width = 1.7 }
                @{ Field = 'Version';        Header = 'Version';    Width = 1.2 }
                @{ Field = 'NewestVersion';  Header = 'Newest seen'; Width = 1.2 }
                @{ Field = 'UpdatesEnabled'; Header = 'Updates on'; Width = 0.75 }
                @{ Field = 'Platform';       Header = 'Bits';       Width = 0.5 }
                @{ Field = 'InventoryAt';    Header = 'Inventory';  Format = 'd'; Width = 0.9; Hover = 'g' }
                @{ Field = 'TopUser';        Header = 'Top user';   Width = 1.4; User = $true }
            )
            ExtraFields = @('Model', 'SharedComputerLicensing')
        }
    )
}
