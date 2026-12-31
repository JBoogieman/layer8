# USB devices and printers. Build-Layer8Reports.ps1 turns this into Rdl\USB devices and printers.rdl.
@{
    Name        = 'USB devices and printers'
    Description = 'USB devices and printers, and how many devices have each. USB storage is listed by device.'
    Setup       = 'Needs the USB Device and Printer Device classes, which are off by default: tick them in Default Client Settings, Hardware Inventory, Set Classes.'
    Help        = @(
        'Type part of a name to find anything else. Without a name it shows the 300 on the most devices, USB storage first. It is what was there when hardware inventory ran, so a stick plugged in for an hour can be missed.'
        'A printer is named by its driver. Printers a user added just for themselves can be missing: inventory runs as the system.'
    )
    Parameters  = @(
        @{ Name = 'Item'; Prompt = 'Name, maker or port contains'; Default = ''; AllowBlank = $true }
        @{ Name = 'Show'; Prompt = 'Show'; Default = 'Useful'
           Values = @(@('Useful', 'Leave out hubs and Windows'' own printers'), @('All', 'Everything')) }
    )
    DataSets    = @(
        @{
            Name  = 'Items'
            Query = 'UsbAndPrinters\Items.sql'
            Show  = 'Tiles'
            Tiles = @(
                @{ Name = 'Devices'; Expr = 'First(Fields!AllDevices.Value, "Items")'; Caption = 'Devices'; Drill = @{ Report = 'Client health'; Params = @{ Filter = 'All' } } }
                @{ Name = 'Usb';     Expr = 'First(Fields!WithUsb.Value, "Items")'; Caption = 'Reporting USB devices' }
                @{ Name = 'Printer'; Expr = 'First(Fields!WithPrinter.Value, "Items")'; Caption = 'Reporting printers' }
                @{ Name = 'Storage'; Expr = 'First(Fields!WithStorage.Value, "Items")'; Caption = 'With USB storage plugged in'; Drill = @{ Self = @{ Item = '' } } }
            )
        }
        @{
            Name      = 'List'
            List      = 'Typed'
            Source    = 'Items'
            Heading   = '=IIf(Parameters!Item.Value = "", "USB devices and printers, on the most devices first", "Items matching: " & Parameters!Item.Value)'
            Filter    = '=IIf(IsNothing(Fields!Kind.Value), 0, 1)'
            EmptyText = '=IIf(First(Fields!WithUsb.Value, "Items") + First(Fields!WithPrinter.Value, "Items") > 0, "Nothing that matches.", "No USB devices or printers reported. Tick USB Device and Printer Device in Default Client Settings > Hardware Inventory > Set Classes, then wait for the next hardware inventory.")'
            Columns   = @(
                @{ Field = 'Kind';    Header = 'Kind';    Width = 1.2 }
                @{ Field = 'Item';    Header = 'Name';    Width = 4.0; Drill = @{ Self = @{ Item = '="""" & Fields!Item.Value & """"' } } }
                @{ Field = 'Maker';   Header = 'Maker';   Width = 2.4 }
                @{ Field = 'Devices'; Header = 'Devices'; Format = 'N0'; Width = 0.9; Drill = @{ Self = @{ Item = '="""" & Fields!Item.Value & """"' } } }
            )
        }
        @{
            Name      = 'Devices'
            List      = $true
            Query     = 'UsbAndPrinters\Devices.sql'
            Heading   = '=IIf(Parameters!Item.Value = "", "Devices with USB storage", "Devices with: " & Parameters!Item.Value)'
            Cap       = 5000
            EmptyText = 'No devices to show.'
            Per       = @{ Field = 'Device'; Rows = 'items'; Of = 'devices' }
            Columns   = @(
                @{ Field = 'Device'; Header = 'Device'; Width = 1.4
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Field = 'Kind';        Header = 'Kind';           Width = 1.0 }
                @{ Field = 'Item';        Header = 'Name';           Width = 2.6 }
                @{ Field = 'Detail';      Header = 'Printer and port'; Width = 2.2 }
                @{ Field = 'TopUser';     Header = 'Top user';       Width = 1.5; User = $true }
                @{ Field = 'Inventoried'; Header = 'Inventoried';    Format = 'd'; Width = 0.95; Hover = 'g' }
            )
        }
    )
}
