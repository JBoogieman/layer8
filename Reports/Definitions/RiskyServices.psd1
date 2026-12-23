# Risky services: Windows services set up in a way an attacker can use. Build-Layer8Reports.ps1 turns this into Rdl\Risky services.rdl.
@{
    Name        = 'Risky services'
    Description = 'Windows services set up in a way an attacker can use: a program path with a space and no quotes, a program in a folder people can write to, or a real account instead of a built-in one. Click a number for its devices.'
    Parameters  = @(
        @{ Name = 'Filter'; Prompt = 'Problem'; Default = 'All'
           Values = @(@('All', 'Every problem'), @('Unquoted', 'Path has no quotes'), @('UserFolder', 'Runs from a user folder'), @('Account', 'Runs as an account')) }
        @{ Name = 'Program'; Prompt = 'Service or path contains'; Default = ''; AllowBlank = $true }
    )
    DataSets    = @(
        @{
            Name      = 'Tiles'
            Query     = 'RiskyServices\Services.sql'
            Show      = 'Tiles'
            Tiles     = @(
                @{ Name = 'Devices'; Expr = 'Max(Fields!AllDevices.Value, "Tiles")'; Caption = 'Devices'; NoData = '-'; Drill = @{ Report = 'Client health'; Params = @{ Filter = 'All' } } }
                @{ Name = 'Reporting'; Expr = 'Max(Fields!Reporting.Value, "Tiles")'; Caption = 'Reporting services'; NoData = '0' }
                @{ Name = 'UserFolder'; Expr = 'Max(Fields!UserFolder.Value, "Tiles")'; Caption = 'Service in a user folder'; Target = 0; Amber = 2; LowerIsBetter = $true; NoData = 'no data'; Drill = @{ Report = 'Risky services'; Params = @{ CollID = '=Parameters!CollID.Value'; Filter = 'UserFolder' } } }
                @{ Name = 'Unquoted'; Expr = 'Max(Fields!Unquoted.Value, "Tiles")'; Caption = 'Path without quotes'; Target = 0; Amber = 10; LowerIsBetter = $true; NoData = 'no data'; Drill = @{ Report = 'Risky services'; Params = @{ CollID = '=Parameters!CollID.Value'; Filter = 'Unquoted' } } }
                @{ Name = 'Account'; Expr = 'Max(Fields!Account.Value, "Tiles")'; Caption = 'Service run as an account'; NoData = 'no data'; Drill = @{ Report = 'Risky services'; Params = @{ CollID = '=Parameters!CollID.Value'; Filter = 'Account' } } }
            )
        }
        @{
            Name      = 'Services'
            Source    = 'Tiles'
            Heading   = 'Services to look at'
            Note      = 'No quotes: Windows can start another program placed earlier in the path; fix it by adding quotes to ImagePath in the registry. User folder: anyone who can write there can swap the program. Account: its password is stored on every one of these devices; use a managed service account.'
            Filter    = '=IIf(Fields!Section.Value = "Service" AndAlso (Parameters!Filter.Value = "All" OrElse Fields!IssueKey.Value = Parameters!Filter.Value), 1, 0)'
            EmptyText = 'No service with this problem.'
            Columns   = @(
                @{ Field = 'Problem'; Header = 'Problem'; Width = 1.5 }
                @{ Field = 'Service'; Header = 'Service'; Width = 2.3 }
                @{ Field = 'Name'; Header = 'Name'; Width = 1.3 }
                @{ Field = 'Devices'; Header = 'Devices'; Width = 0.7; Format = 'N0'
                   Drill = @{ Report = 'Risky services'; Params = @{ CollID = '=Parameters!CollID.Value'; Filter = '=Fields!IssueKey.Value'; Program = '="""" & Fields!Name.Value & """"' } } }
                @{ Field = 'Detail'; Header = 'Path or account'; Width = 4.2 }
            )
        }
        @{
            Name      = 'Devices'
            Query     = 'RiskyServices\Devices.sql'
            Heading   = 'Devices'
            Note      = 'One row per device and service.'
            EmptyText = 'No device in this collection has a matching service.'
            Cap       = 5000
            Columns   = @(
                @{ Field = 'Device'; Header = 'Device'; Width = 1.3
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Field = 'Problem'; Header = 'Problem'; Width = 1.4 }
                @{ Field = 'Service'; Header = 'Service'; Width = 1.8 }
                @{ Field = 'Account'; Header = 'Runs as'; Width = 1.3 }
                @{ Field = 'StartMode'; Header = 'Start'; Width = 0.7 }
                @{ Field = 'PathName'; Header = 'Path'; Width = 2.4 }
                @{ Field = 'InventoryAt'; Header = 'Inventory'; Width = 1.1; Format = 'g' }
            )
        }
    )
}
