# Secure Boot certificates: who has moved to the 2023 ones. Build-Layer8Reports.ps1 turns this into Rdl\Secure Boot certificates.rdl.
@{
    Name        = 'Secure Boot certificates'
    Description = 'Which devices have moved to the 2023 Secure Boot certificates, before Microsoft''s 2011 ones run out in 2026.'
    Setup       = 'The certificate status needs Reports\Inventory\Secure-Boot-Certificates.mof added once. Without it the report still shows who has Secure Boot off.'
    Help        = @(
        'Read from Windows'' own record in the registry.'
        'The error code can be the firmware''s own: look for a newer BIOS for that model first.'
    )
    Parameters  = @(
        @{ Name = 'Show'; Prompt = 'Show'; Default = 'Todo'
           Values = @(@('Todo', 'Not updated yet'), @('Updated', 'Updated'), @('Waiting', 'Not started or in progress'), @('Error', 'Error'), @('Off', 'Secure Boot off or no UEFI'), @('NoData', 'No certificate data'), @('All', 'All devices')) }
    )
    DataSets    = @(
        @{
            Name  = 'Devices'
            Query = 'SecureBootCertificates\Devices.sql'
            Show  = 'Tiles'
            Tiles = @(
                @{ Name = 'Devices'; Expr = 'CountRows("Devices")'; Caption = 'Devices'; Drill = @{ Self = @{ Show = 'All' } } }
                @{ Name = 'Updated'; Expr = 'Sum(Fields!IsUpdated.Value, "Devices")'; Caption = 'On the 2023 certificates'; NoData = '0'; Drill = @{ Self = @{ Show = 'Updated' } } }
                @{ Name = 'Waiting'; Expr = 'Sum(Fields!IsWaiting.Value, "Devices")'; Caption = 'Not started or in progress'; Target = 0; Amber = 50; LowerIsBetter = $true; Drill = @{ Self = @{ Show = 'Waiting' } } }
                @{ Name = 'Errors';  Expr = 'Sum(Fields!IsError.Value, "Devices")'; Caption = 'Error'; Target = 0; Amber = 10; LowerIsBetter = $true; Drill = @{ Self = @{ Show = 'Error' } } }
                @{ Name = 'Off';     Expr = 'Sum(Fields!IsOff.Value, "Devices")'; Caption = 'Secure Boot off or no UEFI'; Target = 0; Amber = 10; LowerIsBetter = $true; Drill = @{ Self = @{ Show = 'Off' } } }
                @{ Name = 'NoData';  Expr = 'Sum(Fields!IsNoData.Value, "Devices")'; Caption = 'No certificate data'; Drill = @{ Self = @{ Show = 'NoData' } } }
            )
        }
        @{
            Name      = 'ByModel'
            Source    = 'Devices'
            Show      = 'Grouped'
            Heading   = 'By model'
            EmptyText = 'No devices with a ConfigMgr client in this collection.'
            Pick      = $true
            Groups    = @(
                @{ Field = 'Family' }
                @{ Field = 'Generation'; Label = '=Fields!Model.Value' }
            )
            Details   = $false
            Total     = $true
            Columns   = @(
                @{ Key = 'Name';    Header = 'Family / model'; Agg = '=""'; Detail = '=""'; Width = 3.0 }
                @{ Key = 'Count';   Header = 'Devices';    Agg = 'Count'; Detail = '=""'; Format = 'N0'; Width = 0.8; Set = @{ Show = 'All' } }
                @{ Field = 'IsUpdated'; Header = 'Updated';    Agg = 'Sum'; Format = 'N0'; Width = 0.8; Set = @{ Show = 'Updated' } }
                @{ Key = 'Share';   Header = 'Updated %';  Agg = '=1.0 * Sum(Fields!IsUpdated.Value) / Count(Fields!Device.Value)'; Detail = '=""'; Format = '0%'; Width = 0.8 }
                @{ Field = 'IsWaiting'; Header = 'Waiting';    Agg = 'Sum'; Format = 'N0'; Width = 0.8; Set = @{ Show = 'Waiting' } }
                @{ Field = 'IsError';   Header = 'Error';      Agg = 'Sum'; Format = 'N0'; Width = 0.7; Set = @{ Show = 'Error' } }
                @{ Field = 'IsOff';     Header = 'Off or no UEFI'; Agg = 'Sum'; Format = 'N0'; Width = 1.0; Set = @{ Show = 'Off' } }
                @{ Field = 'IsNoData';  Header = 'No data';    Agg = 'Sum'; Format = 'N0'; Width = 0.8; Set = @{ Show = 'NoData' } }
            )
        }
        @{
            Name      = 'List'
            List      = $true
            Source    = 'Devices'
            Heading   = 'Devices, errors first'
            Filter    = '=IIf(Parameters!Show.Value = "Todo", 1 - Fields!IsUpdated.Value, IIf(Parameters!Show.Value = "Updated", Fields!IsUpdated.Value, IIf(Parameters!Show.Value = "Waiting", Fields!IsWaiting.Value, IIf(Parameters!Show.Value = "Error", Fields!IsError.Value, IIf(Parameters!Show.Value = "Off", Fields!IsOff.Value, IIf(Parameters!Show.Value = "NoData", Fields!IsNoData.Value, 1))))))'
            EmptyText = 'Every device in this collection is on the 2023 certificates.'
            Picked    = 'ByModel'
            Columns   = @(
                @{ Field = 'Device'; Header = 'Device'; Width = 1.3
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Field = 'Status';      Header = 'Status';      Width = 1.1; Tone = @{ Bad = 'Error'; Warn = 'Not started', 'Secure Boot off', 'No UEFI'; Good = 'Updated' } }
                @{ Field = 'ErrorCode';   Header = 'Error code';  Width = 0.9 }
                @{ Field = 'Certificate'; Header = 'New certificate'; Width = 1.15 }
                @{ Field = 'Confidence';  Header = 'Microsoft''s confidence'; Width = 1.3 }
                @{ Field = 'Model';       Header = 'Model';       Width = 2 }
                @{ Field = 'TopUser';     Header = 'Top user';    Width = 1.3; User = $true }
                @{ Field = 'Inventoried'; Header = 'Inventoried'; Format = 'd'; Width = 0.95; Hover = 'g' }
            )
            ExtraFields = @('StatusSort')
        }
    )
}
