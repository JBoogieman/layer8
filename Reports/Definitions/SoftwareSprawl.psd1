# Software sprawl: where the software estate is spreading. Build-Layer8Reports.ps1 turns this into Rdl\Software sprawl.rdl.
@{
    Name        = 'Software sprawl'
    Description = 'Where installed software is spreading: programs with many versions side by side, programs on only a few devices, and programs that first appeared in the last 30 days. Click a program for its versions and devices.'
    Parameters  = @(
        @{ Name = 'Few'; Prompt = 'Only a few devices means'; Default = '2'
           Values = @(@('1', '1 device'), @('2', '2 devices or fewer'), @('5', '5 devices or fewer'), @('10', '10 devices or fewer')) }
    )
    DataSets    = @(
        @{
            Name      = 'Tiles'
            Query     = 'SoftwareSprawl\Programs.sql'
            Show      = 'Tiles'
            Tiles     = @(
                @{ Name = 'Devices'; Expr = 'Max(Fields!AllDevices.Value, "Tiles")'; Caption = 'Devices'; NoData = '-'; Drill = @{ Report = 'Client health'; Params = @{ Filter = 'All' } } }
                @{ Name = 'Programs'; Expr = 'Max(Fields!Programs.Value, "Tiles")'; Caption = 'Different programs'; NoData = '0' }
                @{ Name = 'PerDevice'; Expr = 'Max(Fields!PerDevice.Value, "Tiles")'; Caption = 'Programs a device, average'; Format = '0.0'; NoData = '-' }
                @{ Name = 'ManyVersions'; Expr = 'Max(Fields!ManyVersions.Value, "Tiles")'; Caption = 'In 3 or more versions'; NoData = '0' }
                @{ Name = 'OnFew'; Expr = 'Max(Fields!OnFew.Value, "Tiles")'; Caption = 'On only a few devices'; NoData = '0' }
                @{ Name = 'NewPrograms'; Expr = 'Max(Fields!NewPrograms.Value, "Tiles")'; Caption = 'New in the last 30 days'; NoData = '0' }
            )
        }
        @{
            Name      = 'Versions'
            Source    = 'Tiles'
            Heading   = 'Most versions side by side'
            Note      = 'Up to 100 programs in 3 or more versions. The version number is taken out of a programs name, so 7-Zip 24.08 and 7-Zip 26.06 are one program.'
            Filter    = '=IIf(Fields!Section.Value = "Versions", 1, 0)'
            EmptyText = 'No program is in 3 or more versions.'
            Columns   = @(
                @{ Field = 'Program'; Header = 'Program'; Width = 4.0
                   Drill = @{ Report = 'Installed software'; Params = @{ CollID = '=Parameters!CollID.Value'; Software = '=Fields!SearchText.Value'; Filter = 'Has' } } }
                @{ Field = 'Publisher'; Header = 'Publisher'; Width = 2.5 }
                @{ Field = 'Devices'; Header = 'Devices'; Width = 0.8; Format = 'N0' }
                @{ Field = 'Versions'; Header = 'Versions'; Width = 0.8; Format = 'N0' }
                @{ Field = 'FirstInstalled'; Header = 'First installed'; Width = 1.2; Format = 'd' }
            )
        }
        @{
            Name      = 'Few'
            Source    = 'Tiles'
            Heading   = 'On only a few devices'
            Note      = 'Up to 500 programs. One-off installs are the ones nobody patches: check who needs them.'
            Filter    = '=IIf(Fields!Section.Value = "Few", 1, 0)'
            EmptyText = 'No program is on so few devices.'
            Columns   = @(
                @{ Field = 'Program'; Header = 'Program'; Width = 4.0
                   Drill = @{ Report = 'Installed software'; Params = @{ CollID = '=Parameters!CollID.Value'; Software = '=Fields!SearchText.Value'; Filter = 'Has' } } }
                @{ Field = 'Publisher'; Header = 'Publisher'; Width = 2.5 }
                @{ Field = 'Devices'; Header = 'Devices'; Width = 0.8; Format = 'N0' }
                @{ Field = 'Versions'; Header = 'Versions'; Width = 0.8; Format = 'N0' }
                @{ Field = 'FirstInstalled'; Header = 'First installed'; Width = 1.2; Format = 'd' }
            )
        }
        @{
            Name      = 'New'
            Source    = 'Tiles'
            Heading   = 'New in the last 30 days'
            Note      = 'Up to 200 programs whose earliest install date is in the last 30 days. Only programs where every device gives an install date, so some new ones can be missing.'
            Filter    = '=IIf(Fields!Section.Value = "New", 1, 0)'
            EmptyText = 'No program first installed in the last 30 days.'
            Columns   = @(
                @{ Field = 'Program'; Header = 'Program'; Width = 4.0
                   Drill = @{ Report = 'Installed software'; Params = @{ CollID = '=Parameters!CollID.Value'; Software = '=Fields!SearchText.Value'; Filter = 'Has' } } }
                @{ Field = 'Publisher'; Header = 'Publisher'; Width = 2.5 }
                @{ Field = 'Devices'; Header = 'Devices'; Width = 0.8; Format = 'N0' }
                @{ Field = 'Versions'; Header = 'Versions'; Width = 0.8; Format = 'N0' }
                @{ Field = 'FirstInstalled'; Header = 'First installed'; Width = 1.2; Format = 'd' }
            )
        }
    )
}
