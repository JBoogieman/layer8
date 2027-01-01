# Software usage: programs installed and run, and where nobody runs them any more. Build-Layer8Reports.ps1 turns this into Rdl\Software usage.rdl.
@{
    Name        = 'Software usage'
    Description = 'Which programs people run, and on how many devices nobody has run them lately: the list for taking back licences.'
    Setup       = 'Needs the Recently Used Applications class, which is off by default: tick it in Default Client Settings, Hardware Inventory, Set Classes.'
    Help        = @(
        'Type part of a program''s name for its devices and people, or a person''s name for what they run. Add how many licences you own to see too few or to spare.'
        'It lists the programs each device has run. A program installed but never run is not in the list. Without a name it shows the 200 with the most copies not used.'
        'Not used: run on the device before, but not in the days you pick under Unused for.'
        'Program finds part of a program, file or publisher name, and Person part of a person''s name. Leave Licences and Price each blank to skip them.'
    )
    Parameters  = @(
        @{ Name = 'Program'; Prompt = 'Program'; Default = ''; AllowBlank = $true }
        @{ Name = 'Days'; Prompt = 'Unused for'; Default = '90'
           Values = @(@('30', '30 days'), @('60', '60 days'), @('90', '90 days'), @('180', '180 days')) }
        @{ Name = 'Show'; Prompt = 'Devices'; Default = 'All'
           Values = @(@('All', 'that have run it'), @('Used', 'that used it'), @('NotUsed', 'that did not use it')) }
        @{ Name = 'Person'; Prompt = 'Person'; Default = ''; AllowBlank = $true }
        @{ Name = 'Owned'; Prompt = 'Licences'; Default = ''; AllowBlank = $true }
        @{ Name = 'Price'; Prompt = 'Price each'; Default = ''; AllowBlank = $true }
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
            List      = '=Parameters!View.Value <> "List" Or Parameters!Person.Value <> ""'
            Source    = 'Programs'
            Heading   = '=IIf(Parameters!Program.Value = "", "Programs, the most unused copies first", "Programs matching: " & Parameters!Program.Value) & IIf(Parameters!Person.Value = "", "", ", run by " & Parameters!Person.Value)'
            EmptyText = 'No program use found. If you expected some, tick Recently Used Applications in Default Client Settings > Hardware Inventory > Set Classes, then wait for the next hardware inventory.'
            Columns   = @(
                @{ Field = 'Program';      Header = 'Program';   Width = 2.4; Drill = @{ Self = @{ Program = '="""" & Fields!Program.Value & """"'; Show = 'All' } } }
                @{ Field = 'Publisher';    Header = 'Publisher'; Width = 1.6 }
                @{ Field = 'FileName';     Header = 'File';      Width = 1.3 }
                @{ Field = 'Devices';      Header = 'Devices';   Format = 'N0'; Width = 0.75; Drill = @{ Self = @{ Program = '="""" & Fields!Program.Value & """"'; Show = 'All' } } }
                @{ Field = 'Used';         Header = 'Used';      Format = 'N0'; Width = 0.6; Drill = @{ Self = @{ Program = '="""" & Fields!Program.Value & """"'; Show = 'Used' } } }
                @{ Field = 'NotUsed';      Header = 'Not used';  Format = 'N0'; Width = 0.7; Drill = @{ Self = @{ Program = '="""" & Fields!Program.Value & """"'; Show = 'NotUsed' } } }
                @{ Field = 'NotUsedShare'; Header = 'Not used share'; Format = '0%'; Width = 0.9 }
                @{ Field = 'LastUsed';     Header = 'Last run anywhere'; Format = 'd'; Width = 1.1 }
            )
            ExtraFields = @('DaysUsed')
        }
        @{
            Name       = 'Licences'
            List       = '=Parameters!Program.Value <> "" And (Parameters!Owned.Value <> "" Or Parameters!View.Value <> "List")'
            Query      = 'SoftwareUsage\Licences.sql'
            Show       = 'Properties'
            Heading    = '=IIf(Parameters!Program.Value = "", "Licences", "Licences: " & Parameters!Program.Value)'
            EmptyText  = 'Type a program name above, and how many licences you own, to compare them.'
            Properties = @(
                @{ Field = 'HaveIt';       Label = 'Devices that have it'; Format = 'N0' }
                @{ Field = 'Installed';    Label = 'Listed as installed';  Format = 'N0' }
                @{ Field = 'UsedIt';       Label = 'Used in the window';   Format = 'N0' }
                @{ Field = 'NotUsed';      Label = 'Not used, or never run'; Format = 'N0' }
                @{ Field = 'NoData';       Label = 'No program use reported'; Format = 'N0' }
                @{ Field = 'Owned';        Label = 'Licences you own';     Format = 'N0' }
                @{ Field = 'TooFew';       Label = 'Too few by';           Format = 'N0' }
                @{ Field = 'Spare';        Label = 'To spare';             Format = 'N0' }
                @{ Field = 'NotUsedWorth'; Label = 'Unused copies are worth'; Format = 'N0' }
                @{ Field = 'TooFewCost';   Label = 'Missing ones would cost'; Format = 'N0' }
            )
        }
        @{
            Name      = 'People'
            List      = '=Parameters!View.Value <> "List" Or Parameters!Person.Value <> ""'
            Query     = 'SoftwareUsage\People.sql'
            Heading   = '=IIf(Parameters!Program.Value = "" And Parameters!Person.Value = "", "Type a program or a person above to see who runs what", "People")'
            Note      = 'Latest first, at most 1,000.'
            EmptyText = '=IIf(Parameters!Program.Value = "" And Parameters!Person.Value = "", "", "Nobody in this collection has run a matching program.")'
            Columns   = @(
                @{ Field = 'Person';   Header = 'Person';    Width = 2.4; Drill = @{ Self = @{ Program = ''; Show = 'All'; Person = '="""" & Fields!Person.Value & """"' } } }
                @{ Field = 'Status';   Header = 'Status';    Width = 0.8; Tone = @{ Warn = 'Not used' } }
                @{ Field = 'Programs'; Header = 'Programs';  Width = 0.85; Format = 'N0' }
                @{ Field = 'Devices';  Header = 'Devices';   Width = 0.8; Format = 'N0' }
                @{ Field = 'LastUsed'; Header = 'Last run';  Width = 1.0; Format = 'd' }
                @{ Field = 'Launches'; Header = 'Times run'; Width = 0.9; Format = 'N0' }
            )
        }
        @{
            Name      = 'Devices'
            List      = $true
            Query     = 'SoftwareUsage\Devices.sql'
            Heading   = '=IIf(Parameters!Program.Value = "" And Parameters!Person.Value = "", "Type a program or a person above to see each device", Replace(IIf(Parameters!Show.Value = "Used", "Devices that used it in the window", IIf(Parameters!Show.Value = "NotUsed", "Devices that have run it, but not in the window", "Devices that have run it, not used first")), " it", " " & IIf(Parameters!Program.Value = "", "it", Parameters!Program.Value)))'
            Per       = @{ Field = 'Device'; Rows = 'programs'; Of = 'devices' }
            EmptyText = '=IIf(Parameters!Program.Value = "" And Parameters!Person.Value = "", "", "No device in this collection has run a matching program.")'
            Cap       = 5000
            Columns   = @(
                @{ Field = 'Device'; Header = 'Device'; Width = 1.4
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Field = 'Status';   Header = 'Status';    Width = 0.8; Tone = @{ Warn = 'Not used' } }
                @{ Field = 'Program';  Header = 'Program';   Width = 2.6 }
                @{ Field = 'LastUsed'; Header = 'Last run';  Format = 'd'; Width = 1.0 }
                @{ Field = 'LastUser'; Header = 'Last run by'; Width = 1.8; User = $true }
                @{ Field = 'Launches'; Header = 'Times run'; Format = 'N0'; Width = 0.8 }
            )
            ExtraFields = @('IsNotUsed')
        }
    )
}
