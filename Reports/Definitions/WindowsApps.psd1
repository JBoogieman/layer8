# Windows apps: Store apps on Windows devices, and the ones many organisations remove. Build-Layer8Reports.ps1 turns this into Rdl\Windows apps.rdl.
@{
    Name        = 'Windows apps'
    Description = 'Windows (Store) apps: games, news and other consumer apps, apps from other companies, and who has each one.'
    Help        = @(
        'Type part of a name, or click a number, for the devices. The list holds up to 300, on the most devices first.'
        'Consumer: apps many organisations remove from work devices; a suggestion, not a rule. Share: of the devices that report Windows apps.'
        'People: how many accounts on the device have the app installed. 0 means it is on the disk but nobody has it.'
    )
    Parameters  = @(
        @{ Name = 'Filter'; Prompt = 'Show apps'; Default = 'Other'
           Values = @(@('Other', 'Not from Microsoft'), @('Consumer', 'Consumer apps'), @('Microsoft', 'From Microsoft'), @('All', 'All apps, Windows parts too')) }
        @{ Name = 'Program'; Prompt = 'App contains'; Default = ''; AllowBlank = $true }
    )
    DataSets    = @(
        @{
            Name      = 'Tiles'
            Query     = 'WindowsApps\Apps.sql'
            Show      = 'Tiles'
            Tiles     = @(
                @{ Name = 'Devices'; Expr = 'Max(Fields!AllDevices.Value, "Tiles")'; Caption = 'Devices'; NoData = '-'; Drill = @{ Report = 'Client health'; Params = @{ Filter = 'All' } } }
                @{ Name = 'Reporting'; Expr = 'Max(Fields!Reporting.Value, "Tiles")'; Caption = 'Reporting Windows apps'; NoData = '0' }
                @{ Name = 'OtherApps'; Expr = 'Max(Fields!OtherApps.Value, "Tiles")'; Caption = 'Apps not from Microsoft'; NoData = '0'; Drill = @{ Report = 'Windows apps'; Params = @{ CollID = '=Parameters!CollID.Value'; Filter = 'Other' } } }
                @{ Name = 'DevicesConsumer'; Expr = 'Max(Fields!DevicesConsumer.Value, "Tiles")'; Caption = 'Devices with consumer apps'; NoData = '0'; Drill = @{ Report = 'Windows apps'; Params = @{ CollID = '=Parameters!CollID.Value'; Filter = 'Consumer' } } }
            )
        }
        @{
            Name      = 'Apps'
            List      = '=Parameters!Program.Value = "" Or Parameters!View.Value <> "List"'
            Source    = 'Tiles'
            Heading   = '=IIf(Parameters!Program.Value = "", IIf(Parameters!Filter.Value = "Other", "Apps not from Microsoft", IIf(Parameters!Filter.Value = "Microsoft", "Apps from Microsoft", Parameters!Filter.Label)), "Apps matching: " & Parameters!Program.Value)'
            Filter    = '=IIf(Fields!Section.Value = "App", 1, 0)'
            EmptyText = 'No apps to show for this choice.'
            Columns   = @(
                @{ Field = 'AppName'; Header = 'App'; Width = 3.35; Drill = @{ Self = @{ Program = '="""" & Fields!AppName.Value & """"' } } }
                @{ Field = 'Publisher'; Header = 'Publisher'; Width = 2.2 }
                @{ Field = 'Maker'; Header = 'From'; Width = 1.1 }
                @{ Field = 'Consumer'; Header = 'Consumer'; Width = 1.2 }
                @{ Field = 'Devices'; Header = 'Devices'; Width = 0.75; Format = 'N0'
                   Drill = @{ Report = 'Windows apps'; Params = @{ CollID = '=Parameters!CollID.Value'; Filter = '=Parameters!Filter.Value'; Program = '="""" & Fields!AppName.Value & """"' } } }
                @{ Field = 'Share'; Header = 'Share'; Width = 0.6; Format = '0%' }
                @{ Field = 'Versions'; Header = 'Versions'; Width = 0.8; Format = 'N0' }
            )
        }
        @{
            Name      = 'Devices'
            List      = '=Parameters!Program.Value <> ""'
            Query     = 'WindowsApps\Devices.sql'
            Heading   = '=IIf(Parameters!Program.Value = "", "Type an app name above to see its devices", "Devices with: " & Parameters!Program.Value)'
            Per       = @{ Field = 'Device'; Rows = 'installs'; Of = 'devices' }
            EmptyText = '=IIf(Parameters!Program.Value = "", "", "No device in this collection has a matching app.")'
            Cap       = 5000
            Columns   = @(
                @{ Field = 'Device'; Header = 'Device'; Width = 1.3
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Field = 'AppName'; Header = 'App'; Width = 3.2 }
                @{ Field = 'Version'; Header = 'Version'; Width = 1.6 }
                @{ Field = 'People'; Header = 'People'; Width = 0.7; Format = 'N0' }
                @{ Field = 'OnePerson'; Header = 'One of them'; Width = 1.8; User = $true }
                @{ Field = 'InventoryAt'; Header = 'Inventory'; Width = 0.9; Hover = 'g'; Format = 'd' }
            )
        }
    )
}
