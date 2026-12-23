# Startup programs: what starts with Windows across a collection. Build-Layer8Reports.ps1 turns this into Rdl\Startup programs.rdl.
@{
    Name        = 'Startup programs'
    Description = 'Programs that start with Windows on the devices in the collection, the usual reason sign-in is slow: how many devices run each one and where it starts from. Type part of a name to find the devices that have it. Needs the AutoStart Software class, which is off by default: tick it in Default Client Settings, Hardware Inventory, Set Classes.'
    Parameters  = @(
        @{ Name = 'Program'; Prompt = 'Program, file or publisher contains'; Default = ''; AllowBlank = $true }
    )
    DataSets    = @(
        @{
            Name  = 'Items'
            Query = 'StartupPrograms\Items.sql'
            Show  = 'Tiles'
            Tiles = @(
                @{ Name = 'Devices';   Expr = 'First(Fields!AllDevices.Value, "Items")'; Caption = 'Devices'; NoData = '-'; Drill = @{ Report = 'Client health'; Params = @{ Filter = 'All' } } }
                @{ Name = 'WithData';  Expr = 'First(Fields!DevicesWithData.Value, "Items")'; Caption = 'Reporting startup programs'; NoData = '0' }
                @{ Name = 'PerDevice'; Expr = 'First(Fields!ItemsPerDevice.Value, "Items")'; Caption = 'Startup programs a device, average'; Format = '0.0'; NoData = '-' }
                @{ Name = 'Shown';     Expr = 'CountRows("Items")'; Caption = 'Programs listed' }
            )
        }
        @{
            Name      = 'Programs'
            Source    = 'Items'
            Heading   = '=IIf(Parameters!Program.Value = "", "The 200 startup programs on the most devices", "Startup programs matching: " & Parameters!Program.Value)'
            Note      = 'Name: the file''s product name, else its description, else the file name. Share: of the devices that report startup programs.'
            EmptyText = 'No startup programs found. If you expected some, tick AutoStart Software in Default Client Settings > Hardware Inventory > Set Classes, then wait for the next hardware inventory.'
            Columns   = @(
                @{ Field = 'Program';     Header = 'Program';     Width = 2.2; Drill = @{ Self = @{ Program = '="""" & Fields!Program.Value & """"' } } }
                @{ Field = 'Publisher';   Header = 'Publisher';   Width = 1.5 }
                @{ Field = 'FileName';    Header = 'File';        Width = 1.3 }
                @{ Field = 'Devices';     Header = 'Devices';     Format = 'N0'; Width = 0.7 }
                @{ Field = 'Share';       Header = 'Share';       Format = '0%'; Width = 0.6 }
                @{ Field = 'Location';    Header = 'Starts from'; Width = 2.6 }
                @{ Field = 'StartupType'; Header = 'Type';        Width = 0.9 }
            )
        }
        @{
            Name      = 'Devices'
            Query     = 'StartupPrograms\Devices.sql'
            Heading   = '=IIf(Parameters!Program.Value = "", "The 200 devices with the most startup programs", "Devices with a matching startup program")'
            EmptyText = 'No devices to show.'
            Cap       = 5000
            Columns   = @(
                @{ Field = 'Device'; Header = 'Device'; Width = 1.4
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Field = 'Items';       Header = 'Startup programs'; Format = 'N0'; Width = 1.0 }
                @{ Field = 'Matching';    Header = 'Matching';  Width = 3.6 }
                @{ Field = 'InventoryAt'; Header = 'Inventory'; Format = 'g'; Width = 1.2 }
                @{ Field = 'TopUser';     Header = 'Top user';  Width = 1.8; User = $true }
            )
            ExtraFields = @('Matches')
        }
    )
}
