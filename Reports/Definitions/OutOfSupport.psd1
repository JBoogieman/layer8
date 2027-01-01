# Out of support: Microsoft products past or near the end of support. Build-Layer8Reports.ps1 turns this into Rdl\Out of support.rdl.
@{
    Name        = 'Out of support'
    Description = 'Microsoft products that no longer get security updates, or will stop getting them soon.'
    Help        = @(
        'It covers Windows, Office, SQL Server and the ConfigMgr client. Dates come from the lifecycle list ConfigMgr keeps.'
        'Ending within: how soon counts as ending soon. Product takes part of a name; leave it blank for all.'
        'Support ends: the end of extended support where Microsoft offers it, without paid extensions (ESU).'
        'A Windows version not in the list is usually newer than the list, not unsupported. Windows releases shows those.'
    )
    Parameters  = @(
        @{ Name = 'Days'; Prompt = 'Ending within'; Default = '365'
           Values = @(@('90', '90 days'), @('180', '6 months'), @('365', '12 months'), @('545', '18 months')) }
        @{ Name = 'Program'; Prompt = 'Product'; Default = ''; AllowBlank = $true }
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
            Filter    = '=IIf(Fields!Section.Value = "Product", 1, 0)'
            EmptyText = 'ConfigMgr found no product from its lifecycle list on these devices.'
            Columns   = @(
                @{ Field = 'Status'; Header = 'Status'; Width = 1.2; Tone = @{ Bad = 'Out of support'; Warn = 'Ending soon' } }
                @{ Field = 'Product'; Header = 'Product'; Width = 4.0; Drill = @{ Self = @{ Program = '="""" & Fields!Product.Value & """"' } } }
                @{ Field = 'Category'; Header = 'Kind'; Width = 1.3 }
                @{ Field = 'Devices'; Header = 'Devices'; Width = 0.8; Format = 'N0'
                   Drill = @{ Report = 'Out of support'; Params = @{ CollID = '=Parameters!CollID.Value'; Days = '=Parameters!Days.Value'; Program = '="""" & Fields!Product.Value & """"' } } }
                @{ Field = 'EndDate'; Header = 'Support ends'; Width = 1.2; Format = 'd' }
                @{ Field = 'DaysLeft'; Header = 'Days left'; Width = 1; Format = '#,0;#,0" ago"' }
            )
        }
        @{
            Name      = 'Devices'
            List      = $true
            Query     = 'OutOfSupport\Devices.sql'
            Heading   = '=IIf(Parameters!Program.Value = "", Parameters!Show.Label, "Devices with: " & Parameters!Program.Value)'
            EmptyText = 'No device to list.'
            Cap       = 5000
            Per       = @{ Field = 'Device'; Rows = 'products'; Of = 'devices' }
            Columns   = @(
                @{ Field = 'Device'; Header = 'Device'; Width = 1.3
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Field = 'Product'; Header = 'Product'; Width = 3.7 }
                @{ Field = 'Status'; Header = 'Status'; Width = 1.1; Tone = @{ Bad = 'Out of support'; Warn = 'Ending soon' } }
                @{ Field = 'EndDate'; Header = 'Support ends'; Width = 1.1; Format = 'd' }
                @{ Field = 'DaysLeft'; Header = 'Days left'; Width = 1; Format = '#,0;#,0" ago"' }
                @{ Field = 'TopUser'; Header = 'Top user'; Width = 1.6; User = $true }
            )
        }
    )
}
