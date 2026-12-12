# Installed software: who has a program and who doesn't. Build-Layer8Reports.ps1 turns this into Rdl\Installed software.rdl.
@{
    Name        = 'Installed software'
    Description = 'Type part of a program name to see its versions, the devices that have it, or the devices that do not. Leave it blank for the 200 programs on the most devices. From Add/Remove Programs, 32 and 64-bit.'
    Parameters  = @(
        @{ Name = 'Software'; Prompt = 'Program name contains'; Default = ''; AllowBlank = $true }
        @{ Name = 'Filter'; Prompt = 'Devices'; Default = 'Has'
           Values = @(@('Has', 'that have it'), @('Missing', 'that do not have it')) }
    )
    DataSets    = @(
        @{
            Name      = 'Titles'
            Query     = 'InstalledSoftware\Titles.sql'
            Heading   = 'Programs and versions'
            EmptyText = 'No program by that name on these devices.'
            Columns   = @(
                @{ Field = 'Title';     Header = 'Program';   Width = 4.4 }
                @{ Field = 'Version';   Header = 'Version';   Width = 1.6 }
                @{ Field = 'Publisher'; Header = 'Publisher'; Width = 2.4 }
                @{ Field = 'Devices';   Header = 'Devices';   Format = 'N0'; Width = 0.9 }
            )
        }
        @{
            Name      = 'Devices'
            Query     = 'InstalledSoftware\Devices.sql'
            Heading   = 'Devices'
            EmptyText = 'Nothing to list. Type part of a program name above to list the devices that have it, or do not.'
            Columns   = @(
                @{ Field = 'Device'; Header = 'Device'; Width = 1.6
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Field = 'Title';       Header = 'Program';      Width = 3.2 }
                @{ Field = 'Version';     Header = 'Version';      Width = 1.3 }
                @{ Field = 'Publisher';   Header = 'Publisher';    Width = 1.6 }
                @{ Field = 'InstallDate'; Header = 'Installed';    Width = 0.9 }
                @{ Field = 'LastHardwareInventory'; Header = 'Last hardware inv.'; Format = 'g'; Width = 1.1 }
            )
        }
    )
}
