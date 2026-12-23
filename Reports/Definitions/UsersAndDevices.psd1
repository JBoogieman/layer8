# Users and devices: who uses which computer. Build-Layer8Reports.ps1 turns this into Rdl\Users and devices.rdl.
@{
    Name        = 'Users and devices'
    Description = 'Each device with its primary users, last signed-in user and top console user. Type part of a user name to find their computers; use All Systems to search everywhere you can see.'
    Parameters  = @(
        @{ Name = 'UserName'; Prompt = 'User name contains'; Default = ''; AllowBlank = $true }
    )
    DataSets    = @(
        @{
            Name      = 'Devices'
            Query     = 'UsersAndDevices\Devices.sql'
            Heading   = 'Devices'
            EmptyText = 'No devices in this collection match that user name.'
            Columns   = @(
                @{ Field = 'Device'; Header = 'Device'; Width = 1.6
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Field = 'PrimaryUsers';   Header = 'Primary users';        Width = 2.6 }
                @{ Field = 'LastUser';       Header = 'Last signed-in user';  Width = 1.8; User = $true }
                @{ Field = 'TopConsoleUser'; Header = 'Top console user';     Width = 1.8; User = $true }
                @{ Field = 'LastConsoleUse'; Header = 'Last console use (device time)'; Format = 'g'; Width = 1.6 }
            )
        }
    )
}
