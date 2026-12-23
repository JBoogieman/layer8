# Browsers: which browsers are installed, behind and in use. Build-Layer8Reports.ps1 turns this into Rdl\Browsers.rdl.
@{
    Name        = 'Browsers'
    Description = 'The browsers on the devices in the collection: versions, how many devices are behind, which one opens links and which one people use most. Click a number for its devices.'
    Parameters  = @(
        @{ Name = 'Filter'; Prompt = 'Show'; Default = 'Behind'
           Values = @(@('Behind', 'Devices with a browser behind'), @('All', 'All devices')) }
        @{ Name = 'Program'; Prompt = 'Browser contains'; Default = ''; AllowBlank = $true }
    )
    DataSets    = @(
        @{
            Name      = 'Tiles'
            Query     = 'Browsers\Browsers.sql'
            Show      = 'Tiles'
            Tiles     = @(
                @{ Name = 'Devices'; Expr = 'Max(Fields!AllDevices.Value, "Tiles")'; Caption = 'Devices'; NoData = '-' }
                @{ Name = 'WithBrowser'; Expr = 'Max(Fields!WithBrowser.Value, "Tiles")'; Caption = 'With a browser found'; NoData = '0' }
                @{ Name = 'DevicesBehind'; Expr = 'Max(Fields!DevicesBehind.Value, "Tiles")'; Caption = 'With a browser behind'; NoData = '0' }
                @{ Name = 'DevicesFarBehind'; Expr = 'Max(Fields!DevicesFarBehind.Value, "Tiles")'; Caption = '3 or more versions behind'; Target = 0; Amber = 5; LowerIsBetter = $true; NoData = '0' }
                @{ Name = 'DefaultReporting'; Expr = 'Max(Fields!DefaultReporting.Value, "Tiles")'; Caption = 'Reporting a default browser'; NoData = '0' }
            )
        }
        @{
            Name      = 'Browsers'
            Source    = 'Tiles'
            Heading   = 'Browsers'
            Note      = 'Behind: an older major version than the newest one seen in this collection, so if every device is behind they all look current. A browser somebody installed only for themselves is not in this list. Most used: from ConfigMgrs browser usage data.'
            Filter    = '=IIf(Fields!Section.Value = "Browser", 1, 0)'
            EmptyText = 'No browser data for these devices yet.'
            Columns   = @(
                @{ Field = 'Browser'; Header = 'Browser'; Width = 2.2 }
                @{ Field = 'Devices'; Header = 'Installed on'; Width = 1.0; Format = 'N0'
                   Drill = @{ Report = 'Browsers'; Params = @{ CollID = '=Parameters!CollID.Value'; Filter = 'All'; Program = '=Fields!Browser.Value' } } }
                @{ Field = 'NewestVersion'; Header = 'Newest version'; Width = 1.5 }
                @{ Field = 'Versions'; Header = 'Versions'; Width = 0.8; Format = 'N0' }
                @{ Field = 'Behind'; Header = 'Behind'; Width = 0.8; Format = 'N0'
                   Drill = @{ Report = 'Browsers'; Params = @{ CollID = '=Parameters!CollID.Value'; Filter = 'Behind'; Program = '=Fields!Browser.Value' } } }
                @{ Field = 'FarBehind'; Header = '3 or more behind'; Width = 1.2; Format = 'N0' }
                @{ Field = 'DefaultOn'; Header = 'Default on'; Width = 1.0; Format = 'N0' }
                @{ Field = 'MostUsedOn'; Header = 'Most used on'; Width = 1.1; Format = 'N0' }
            )
        }
        @{
            Name      = 'Devices'
            Query     = 'Browsers\Devices.sql'
            Heading   = '=IIf(Parameters!Program.Value = "", "Devices", "Devices: " & Parameters!Program.Value)'
            Note      = 'Furthest behind first. Lists the first 1,000; pick a smaller collection for the rest.'
            EmptyText = 'No device in this collection has a browser behind the newest one here.'
            Columns   = @(
                @{ Field = 'Device'; Header = 'Device'; Width = 1.3
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Field = 'Installed'; Header = 'Installed'; Width = 4.3 }
                @{ Field = 'MajorsBehind'; Header = 'Versions behind'; Width = 1.0; Format = 'N0' }
                @{ Field = 'DefaultBrowser'; Header = 'Default'; Width = 1.1 }
                @{ Field = 'MostUsed'; Header = 'Most used'; Width = 1.1 }
                @{ Field = 'TopUser'; Header = 'Top user'; Width = 1.2 }
            )
        }
    )
}
