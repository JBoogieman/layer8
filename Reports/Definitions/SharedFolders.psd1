# Shared folders: devices sharing folders over the network. Build-Layer8Reports.ps1 turns this into Rdl\Shared folders.rdl.
@{
    Name        = 'Shared folders'
    Description = 'Folders shared from these devices, whole drives first.'
    Setup       = 'Needs the Shares class, which is off by default: tick it in Default Client Settings, Hardware Inventory, Set Classes.'
    Help        = @(
        'Windows'' own shares (ADMIN$, C$) are left out unless you ask for them. A share name ending in $ is hidden from browsing, not protected.'
        'Who may open a share is not in hardware inventory.'
        'The tiles count the whole collection, whatever you type above.'
    )
    Parameters  = @(
        @{ Name = 'Folder'; Prompt = 'Share, path or description contains'; Default = ''; AllowBlank = $true }
        @{ Name = 'Show'; Prompt = 'Show'; Default = 'Made'
           Values = @(@('Made', 'Shares people or programs made'), @('Drive', 'Whole drives'), @('All', 'Windows'' own too')) }
    )
    DataSets    = @(
        @{
            Name  = 'Summary'
            Query = 'SharedFolders\Summary.sql'
            Show  = 'Tiles'
            Tiles = @(
                @{ Field = 'Devices';    Caption = 'Devices'; Drill = @{ Report = 'Client health'; Params = @{ Filter = 'All' } } }
                @{ Field = 'WithData';   Caption = 'Reporting shares'; Drill = @{ Self = @{ Show = 'All' } } }
                @{ Field = 'Sharing';    Caption = 'Sharing a folder'; Drill = @{ Self = @{ Show = 'Made' } } }
                @{ Field = 'Shares';     Caption = 'Shared folders'; Drill = @{ Self = @{ Show = 'Made' } } }
                @{ Field = 'WholeDrive'; Caption = 'Sharing a whole drive'; Target = 0; Amber = 5; LowerIsBetter = $true; Drill = @{ Self = @{ Show = 'Drive' } } }
            )
        }
        @{
            Name      = 'List'
            List      = $true
            Query     = 'SharedFolders\Shares.sql'
            Heading   = '=IIf(Parameters!Folder.Value = "", "Shared folders: " & Parameters!Show.Label, "Shares matching: " & Parameters!Folder.Value)'
            EmptyText = '=IIf(First(Fields!WithData.Value, "Summary") > 0, "No shared folder that matches.", "No shares reported. Tick Shares in Default Client Settings > Hardware Inventory > Set Classes, then wait for the next hardware inventory.")'
            Cap       = 5000
            Per       = @{ Field = 'Device'; Rows = 'shares'; Of = 'devices' }
            Columns   = @(
                @{ Field = 'Device'; Header = 'Device'; Width = 1.4
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Field = 'Kind';        Header = 'Kind';        Width = 1.0; Tone = @{ Bad = 'Whole drive*' } }
                @{ Field = 'ShareName';   Header = 'Share';       Width = 1.4 }
                @{ Field = 'Path';        Header = 'Folder';      Width = 2.3 }
                @{ Field = 'Description'; Header = 'Description'; Width = 1.4 }
                @{ Field = 'TopUser';     Header = 'Top user';    Width = 1.3; User = $true }
                @{ Field = 'Inventoried'; Header = 'Inventoried'; Format = 'd'; Width = 0.95; Hover = 'g' }
            )
        }
    )
}
