# Out of support: Microsoft products past or near the end of support. Build-Layer8Reports.ps1 turns this into Rdl\Out of support.rdl.
@{
    Name        = 'Out of support'
    Description = 'Microsoft products on the devices in the collection that no longer get security updates, or will stop getting them soon: Windows, Office, SQL Server and the ConfigMgr client. Dates come from the lifecycle list ConfigMgr keeps. Click a number for its devices.'
    Parameters  = @(
        @{ Name = 'Days'; Prompt = 'Ending soon means within'; Default = '365'
           Values = @(@('90', '90 days'), @('180', '6 months'), @('365', '12 months'), @('545', '18 months')) }
        @{ Name = 'Program'; Prompt = 'Product contains'; Default = ''; AllowBlank = $true }
        @{ Name = 'Show'; Prompt = 'Devices'; Default = 'Both'
           Values = @(@('Both', 'Out of support or ending soon'), @('Out', 'Out of support'), @('Soon', 'Ending soon')) }
    )
    DataSets    = @(
        @{
            Name      = 'Tiles'
            Query     = 'OutOfSupport\Products.sql'
            Show      = 'Tiles'
            Tiles     = @(
                @{ Name = 'Devices'; Expr = 'Max(Fields!AllDevices.Value, "Tiles")'; Caption = 'Devices'; NoData = '-'; Drill = @{ Report = 'Client health'; Params = @{ Filter = 'All' } } }
                @{ Name = 'DevicesOut'; Expr = 'Max(Fields!DevicesOut.Value, "Tiles")'; Caption = 'With something out of support'; Target = 0; Amber = 5; LowerIsBetter = $true; NoData = 'no data'; Drill = @{ Self = @{ Show = 'Out'; Program = '' } } }
                @{ Name = 'DevicesSoon'; Expr = 'Max(Fields!DevicesSoon.Value, "Tiles")'; Caption = 'With something ending soon'; NoData = 'no data'; Drill = @{ Self = @{ Show = 'Soon'; Program = '' } } }
                @{ Name = 'NotListed'; Expr = 'Max(Fields!WindowsNotListed.Value, "Tiles")'; Caption = 'Windows version not in the list'; NoData = '-' }
            )
        }
        @{
            Name      = 'Products'
            Source    = 'Tiles'
            Heading   = 'Products'
            Note      = 'Support ends: the end of extended support where Microsoft offers it, without paid extensions (ESU). A Windows version not in the list is usually newer than the list, not unsupported; Windows releases shows those.'
            Filter    = '=IIf(Fields!Section.Value = "Product", 1, 0)'
            EmptyText = 'ConfigMgr found no product from its lifecycle list on these devices.'
            Columns   = @(
                @{ Field = 'Status'; Header = 'Status'; Width = 1.2 }
                @{ Field = 'Product'; Header = 'Product'; Width = 4.0; Drill = @{ Self = @{ Program = '="""" & Fields!Product.Value & """"' } } }
                @{ Field = 'Category'; Header = 'Kind'; Width = 1.3 }
                @{ Field = 'Devices'; Header = 'Devices'; Width = 0.8; Format = 'N0'
                   Drill = @{ Report = 'Out of support'; Params = @{ CollID = '=Parameters!CollID.Value'; Days = '=Parameters!Days.Value'; Program = '="""" & Fields!Product.Value & """"' } } }
                @{ Field = 'EndDate'; Header = 'Support ends'; Width = 1.2; Format = 'd' }
                @{ Field = 'DaysLeft'; Header = 'Days left'; Width = 0.9; Format = 'N0' }
            )
        }
        @{
            Name      = 'Devices'
            Query     = 'OutOfSupport\Devices.sql'
            Heading   = '=IIf(Parameters!Program.Value = "", "Devices with something: " & Parameters!Show.Label, "Devices with: " & Parameters!Program.Value)'
            Note      = 'Longest out of support first.'
            EmptyText = 'No device to list.'
            Cap       = 5000
            Columns   = @(
                @{ Field = 'Device'; Header = 'Device'; Width = 1.3
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Field = 'Product'; Header = 'Product'; Width = 3.7 }
                @{ Field = 'Status'; Header = 'Status'; Width = 1.1 }
                @{ Field = 'EndDate'; Header = 'Support ends'; Width = 1.1; Format = 'd' }
                @{ Field = 'DaysLeft'; Header = 'Days left'; Width = 0.8; Format = 'N0' }
                @{ Field = 'TopUser'; Header = 'Top user'; Width = 1.6; User = $true }
            )
        }
    )
}
