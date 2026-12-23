# Software usage: programs installed and run, and where nobody runs them any more. Build-Layer8Reports.ps1 turns this into Rdl\Software usage.rdl.
@{
    Name        = 'Software usage'
    Description = 'Which programs people run on the devices in the collection, and on how many devices a program has not been run in the chosen days: the list for taking back licences. Type part of a name to see each device, when it was last run there and by whom. Needs the Recently Used Applications class, which is off by default: tick it in Default Client Settings, Hardware Inventory, Set Classes.'
    Parameters  = @(
        @{ Name = 'Program'; Prompt = 'Program, file or publisher contains'; Default = ''; AllowBlank = $true }
        @{ Name = 'Days'; Prompt = 'Not used means not run for'; Default = '90'
           Values = @(@('30', '30 days'), @('60', '60 days'), @('90', '90 days'), @('180', '180 days')) }
        @{ Name = 'Show'; Prompt = 'Devices'; Default = 'All'
           Values = @(@('All', 'that have run it'), @('Used', 'that used it in the window'), @('NotUsed', 'that did not use it in the window')) }
    )
    DataSets    = @(
        @{
            Name  = 'Programs'
            Query = 'SoftwareUsage\Programs.sql'
            Show  = 'Tiles'
            Tiles = @(
                @{ Name = 'Devices';  Expr = 'First(Fields!AllDevices.Value, "Programs")'; Caption = 'Devices'; NoData = '-'; Drill = @{ Report = 'Client health'; Params = @{ Filter = 'All' } } }
                @{ Name = 'WithData'; Expr = 'First(Fields!DevicesWithData.Value, "Programs")'; Caption = 'Reporting program use'; NoData = '0' }
                @{ Name = 'Listed';   Expr = 'CountRows("Programs")'; Caption = 'Programs listed' }
                @{ Name = 'NotUsed';  Expr = 'Sum(Fields!NotUsed.Value, "Programs")'; Caption = 'Program copies not used in the window'; NoData = '0' }
            )
        }
        @{
            Name      = 'List'
            Source    = 'Programs'
            Heading   = '=IIf(Parameters!Program.Value = "", "The 200 programs with the most devices not using them", "Programs matching: " & Parameters!Program.Value)'
            Note      = 'From the programs each device has run. A program installed but never run is not listed. Not used: run on the device before, but not in the window.'
            EmptyText = 'No program use found. If you expected some, tick Recently Used Applications in Default Client Settings > Hardware Inventory > Set Classes, then wait for the next hardware inventory.'
            Columns   = @(
                @{ Field = 'Program';      Header = 'Program';   Width = 2.4; Drill = @{ Self = @{ Program = '="""" & Fields!Program.Value & """"'; Show = 'All' } } }
                @{ Field = 'Publisher';    Header = 'Publisher'; Width = 1.6 }
                @{ Field = 'FileName';     Header = 'File';      Width = 1.3 }
                @{ Field = 'Devices';      Header = 'Devices';   Format = 'N0'; Width = 0.7; Drill = @{ Self = @{ Program = '="""" & Fields!Program.Value & """"'; Show = 'All' } } }
                @{ Field = 'Used';         Header = 'Used';      Format = 'N0'; Width = 0.6; Drill = @{ Self = @{ Program = '="""" & Fields!Program.Value & """"'; Show = 'Used' } } }
                @{ Field = 'NotUsed';      Header = 'Not used';  Format = 'N0'; Width = 0.7; Drill = @{ Self = @{ Program = '="""" & Fields!Program.Value & """"'; Show = 'NotUsed' } } }
                @{ Field = 'NotUsedShare'; Header = 'Not used share'; Format = '0%'; Width = 0.9 }
                @{ Field = 'LastUsed';     Header = 'Last run anywhere'; Format = 'd'; Width = 1.1 }
            )
            ExtraFields = @('DaysUsed')
        }
        @{
            Name      = 'Devices'
            Query     = 'SoftwareUsage\Devices.sql'
            Heading   = '=IIf(Parameters!Program.Value = "", "Type a program name above to see each device", IIf(Parameters!Show.Value = "Used", "Devices that used it in the window", IIf(Parameters!Show.Value = "NotUsed", "Devices that have run it, but not in the window", "Devices that have run it, not used first")))'
            EmptyText = '=IIf(Parameters!Program.Value = "", "", "No device in this collection has run a matching program.")'
            Cap       = 5000
            Columns   = @(
                @{ Field = 'Device'; Header = 'Device'; Width = 1.4
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Field = 'Status';   Header = 'Status';    Width = 0.8 }
                @{ Field = 'Program';  Header = 'Program';   Width = 2.6 }
                @{ Field = 'LastUsed'; Header = 'Last run';  Format = 'd'; Width = 1.0 }
                @{ Field = 'LastUser'; Header = 'Last run by'; Width = 1.8; User = $true }
                @{ Field = 'Launches'; Header = 'Times run'; Format = 'N0'; Width = 0.8 }
            )
            ExtraFields = @('IsNotUsed')
        }
    )
}
