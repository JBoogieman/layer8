# Installed software: who has a program and who doesn't. Build-Layer8Reports.ps1 turns this into Rdl\Installed software.rdl.
@{
    Name        = 'Installed software'
    Description = 'Which programs and versions are installed, and the devices that have one, or do not.'
    Help        = @(
        'Type part of a program name at the top. Left blank, it shows the 200 programs on the most devices. Version is the same: blank for all.'
        'Click a program for every device that has it, or a number for the devices on that version.'
        'From Add/Remove Programs, 32 and 64-bit.'
    )
    Parameters  = @(
        @{ Name = 'Software'; Prompt = 'Program'; Default = ''; AllowBlank = $true }
        @{ Name = 'Version'; Prompt = 'Version'; Default = ''; AllowBlank = $true }
        @{ Name = 'Filter'; Prompt = 'Devices'; Default = 'Has'
           Values = @(@('Has', 'that have it'), @('Missing', 'that do not have it')) }
    )
    DataSets    = @(
        @{
            Name      = 'Titles'
            List      = 'Typed'
            Query     = 'InstalledSoftware\Titles.sql'
            Heading   = 'Programs and versions'
            EmptyText = 'No program by that name on these devices.'
            Columns   = @(
                @{ Field = 'Title';     Header = 'Program';   Width = 4.4; Drill = @{ Self = @{ Software = '="""" & Fields!Title.Value & """"'; Version = ''; Filter = 'Has' } } }
                @{ Field = 'Version';   Header = 'Version';   Width = 1.6 }
                @{ Field = 'Publisher'; Header = 'Publisher'; Width = 2.4 }
                @{ Field = 'Devices';   Header = 'Devices';   Format = 'N0'; Width = 0.9; Drill = @{ Self = @{ Software = '="""" & Fields!Title.Value & """"'; Version = '=IIf(Fields!Version.Value & "" = "", "(none)", Fields!Version.Value)'; Filter = 'Has' } } }
            )
        }
        @{
            Name      = 'Devices'
            List      = $true
            Query     = 'InstalledSoftware\Devices.sql'
            Heading   = '="Devices" & IIf(Parameters!Software.Value = "", "", IIf(Parameters!Filter.Value = "Has", " with: ", " without: ") & Parameters!Software.Value & IIf(Parameters!Version.Value = "", "", ", version " & Parameters!Version.Value))'
            Per       = @{ Field = 'Device'; Rows = 'installs'; Of = 'devices' }
            EmptyText = 'Nothing to list. Type part of a program name above to list the devices that have it, or do not.'
            Cap       = 5000
            Columns   = @(
                @{ Field = 'Device'; Header = 'Device'; Width = 1.6
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Field = 'Title';       Header = 'Program';      Width = 3.2 }
                @{ Field = 'Version';     Header = 'Version';      Width = 1.3 }
                @{ Field = 'Publisher';   Header = 'Publisher';    Width = 1.6 }
                @{ Field = 'InstallDate'; Header = 'Installed';    Width = 0.9 }
                @{ Field = 'LastHardwareInventory'; Header = 'Inventoried'; Format = 'd'; Width = 1; Hover = 'g' }
            )
        }
    )
}
