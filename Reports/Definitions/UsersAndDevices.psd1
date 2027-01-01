# Users and devices: who uses which computer. Build-Layer8Reports.ps1 turns this into Rdl\Users and devices.rdl.
@{
    Name        = 'Users and devices'
    Description = 'Each device with its primary users, last signed-in user and top console user.'
    Help        = @(
        'User finds a person''s computers by part of the user name; Device finds a device by part of its name, model or serial number. Use All Systems to search everywhere you can see.'
        'Shared: two or more people sign in at the console and nobody has two thirds of the time. People: how many have signed in there. Last console use is the device''s own time.'
    )
    Parameters  = @(
        @{ Name = 'UserName'; Prompt = 'User'; Default = ''; AllowBlank = $true }
        @{ Name = 'Find'; Prompt = 'Device'; Default = ''; AllowBlank = $true }
        @{ Name = 'Show'; Prompt = 'Devices'; Default = 'All'
           Values = @(@('All', 'All'), @('Shared', 'Shared by several people'), @('NoUser', 'No console user known')) }
    )
    DataSets    = @(
        @{
            Name      = 'Tiles'
            Query     = 'UsersAndDevices\Devices.sql'
            Show      = 'Tiles'
            Tiles     = @(
                @{ Name = 'Devices'; Expr = 'Max(Fields!AllDevices.Value, "Tiles")'; Caption = 'Devices'; NoData = '-'; Drill = @{ Self = @{ Show = 'All'; UserName = ''; Find = '' } } }
                @{ Name = 'Shared'; Expr = 'Max(Fields!SharedDevices.Value, "Tiles")'; Caption = 'Shared by several people'; NoData = '0'; Drill = @{ Self = @{ Show = 'Shared'; UserName = ''; Find = '' } } }
                @{ Name = 'NoUser'; Expr = 'Max(Fields!NoUserDevices.Value, "Tiles")'; Caption = 'No console user known'; NoData = '0'; Drill = @{ Self = @{ Show = 'NoUser'; UserName = ''; Find = '' } } }
            )
        }
        @{
            Name      = 'Devices'
            List      = $true
            Source    = 'Tiles'
            Heading   = '=IIf(Parameters!Show.Value = "All", "Devices", "Devices: " & Parameters!Show.Label)'
            Filter    = '=IIf(Fields!Section.Value = "Device", 1, 0)'
            EmptyText = 'No devices in this collection match.'
            Cap       = 5000
            Columns   = @(
                @{ Field = 'Device'; Header = 'Device'; Width = 1.2
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Field = 'PrimaryUsers';   Header = 'Primary users';        Width = 1.6 }
                @{ Field = 'LastUser';       Header = 'Last signed-in user';  Width = 1.3; User = $true }
                @{ Field = 'TopConsoleUser'; Header = 'Top console user';     Width = 1.3; User = $true }
                @{ Field = 'TopShare';       Header = 'Share of time';        Width = 0.7; Format = '0%' }
                @{ Field = 'People';         Header = 'People';               Width = 0.7; Format = 'N0'
                   Drill = @{ Report = 'Device details'; Params = @{ DeviceName = '=Fields!Device.Value'; Part = 'People' } } }
                @{ Field = 'LastConsoleUse'; Header = 'Last console use'; Format = 'd'; Width = 0.9; Hover = 'g' }
                @{ Field = 'Model';          Header = 'Model';                Width = 1.3; Drill = @{ Self = @{ Show = 'All'; UserName = ''; Find = '="""" & Fields!Model.Value & """"' } } }
                @{ Field = 'Serial';         Header = 'Serial number';        Width = 1.0 }
            )
        }
    )
}
