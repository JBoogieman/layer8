# Shared folders: devices sharing folders over the network. Build-Layer8Reports.ps1 turns this into Rdl\Shared folders.rdl.
@{
    Name        = 'Shared folders'
    Description = 'Folders shared from the devices in the collection: which device, which folder, and any whole drive that is shared. Windows'' own shares (ADMIN$, C$) are left out unless you ask for them. Who may open a share is not in hardware inventory. Needs the Shares class, which is off by default: tick it in Default Client Settings, Hardware Inventory, Set Classes.'
    Parameters  = @(
        @{ Name = 'Folder'; Prompt = 'Share, path or description contains'; Default = ''; AllowBlank = $true }
        @{ Name = 'Show'; Prompt = 'Show'; Default = 'Made'
           Values = @(@('Made', 'Shares people or programs made'), @('All', 'Windows'' own too')) }
    )
    DataSets    = @(
        @{
            Name  = 'Summary'
            Query = 'SharedFolders\Summary.sql'
            Show  = 'Tiles'
            Tiles = @(
                @{ Field = 'Devices';    Caption = 'Devices' }
                @{ Field = 'WithData';   Caption = 'Reporting shares' }
                @{ Field = 'Sharing';    Caption = 'Sharing a folder' }
                @{ Field = 'Shares';     Caption = 'Shared folders' }
                @{ Field = 'WholeDrive'; Caption = 'Sharing a whole drive'; Target = 0; Amber = 5; LowerIsBetter = $true }
            )
        }
        @{
            Name      = 'List'
            Query     = 'SharedFolders\Shares.sql'
            Heading   = '=IIf(Parameters!Folder.Value = "", "Shared folders, whole drives first", "Shares matching: " & Parameters!Folder.Value)'
            Note      = 'At most 5,000 rows. A share name ending in $ is hidden from browsing, not protected. Tiles count the whole collection, whatever you type above.'
            EmptyText = '=IIf(First(Fields!WithData.Value, "Summary") > 0, "No shared folder that matches.", "No shares reported. Tick Shares in Default Client Settings > Hardware Inventory > Set Classes, then wait for the next hardware inventory.")'
            Columns   = @(
                @{ Field = 'Device'; Header = 'Device'; Width = 1.4
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Field = 'Kind';        Header = 'Kind';        Width = 1.0 }
                @{ Field = 'ShareName';   Header = 'Share';       Width = 1.4 }
                @{ Field = 'Path';        Header = 'Folder';      Width = 2.3 }
                @{ Field = 'Description'; Header = 'Description'; Width = 1.4 }
                @{ Field = 'TopUser';     Header = 'Top user';    Width = 1.3 }
                @{ Field = 'Inventoried'; Header = 'Inventoried'; Format = 'g'; Width = 1.2 }
            )
        }
    )
}
