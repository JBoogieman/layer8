# Secure Boot certificates: who has moved to the 2023 ones. Build-Layer8Reports.ps1 turns this into Rdl\Secure Boot certificates.rdl.
@{
    Name        = 'Secure Boot certificates'
    Description = 'Microsoft''s 2011 Secure Boot certificates run out in 2026. Shows which devices in the collection have moved to the 2023 ones, which are waiting, which hit an error and which have Secure Boot off, by model. Read from Windows'' own record in the registry. The certificate status needs Reports\Inventory\Secure-Boot-Certificates.mof added once; without it the report still shows who has Secure Boot off.'
    Parameters  = @(
        @{ Name = 'Show'; Prompt = 'Show'; Default = 'Todo'
           Values = @(@('Todo', 'Not updated yet'), @('All', 'All devices')) }
    )
    DataSets    = @(
        @{
            Name  = 'Devices'
            Query = 'SecureBootCertificates\Devices.sql'
            Show  = 'Tiles'
            Tiles = @(
                @{ Name = 'Devices'; Expr = 'CountRows("Devices")'; Caption = 'Devices' }
                @{ Name = 'Updated'; Expr = 'Sum(Fields!IsUpdated.Value, "Devices")'; Caption = 'On the 2023 certificates'; NoData = '0' }
                @{ Name = 'Waiting'; Expr = 'Sum(Fields!IsWaiting.Value, "Devices")'; Caption = 'Not started or in progress'; Target = 0; Amber = 50; LowerIsBetter = $true }
                @{ Name = 'Errors';  Expr = 'Sum(Fields!IsError.Value, "Devices")'; Caption = 'Error'; Target = 0; Amber = 10; LowerIsBetter = $true }
                @{ Name = 'Off';     Expr = 'Sum(Fields!IsOff.Value, "Devices")'; Caption = 'Secure Boot off or no UEFI'; Target = 0; Amber = 10; LowerIsBetter = $true }
                @{ Name = 'NoData';  Expr = 'Sum(Fields!IsNoData.Value, "Devices")'; Caption = 'No certificate data' }
            )
        }
        @{
            Name      = 'ByModel'
            Source    = 'Devices'
            Show      = 'Grouped'
            Heading   = 'By model'
            EmptyText = 'No devices with a ConfigMgr client in this collection.'
            Groups    = @(
                @{ Field = 'Family' }
                @{ Field = 'Generation'; Label = '=Fields!Model.Value' }
            )
            Details   = $false
            Total     = $true
            Columns   = @(
                @{ Key = 'Name';    Header = 'Family / model'; Agg = '=""'; Detail = '=""'; Width = 3.0 }
                @{ Key = 'Count';   Header = 'Devices';    Agg = 'Count'; Detail = '=""'; Format = 'N0'; Width = 0.8 }
                @{ Field = 'IsUpdated'; Header = 'Updated';    Agg = 'Sum'; Format = 'N0'; Width = 0.8 }
                @{ Key = 'Share';   Header = 'Updated %';  Agg = '=1.0 * Sum(Fields!IsUpdated.Value) / Count(Fields!Device.Value)'; Detail = '=""'; Format = '0%'; Width = 0.8 }
                @{ Field = 'IsWaiting'; Header = 'Waiting';    Agg = 'Sum'; Format = 'N0'; Width = 0.8 }
                @{ Field = 'IsError';   Header = 'Error';      Agg = 'Sum'; Format = 'N0'; Width = 0.7 }
                @{ Field = 'IsOff';     Header = 'Off or no UEFI'; Agg = 'Sum'; Format = 'N0'; Width = 1.0 }
                @{ Field = 'IsNoData';  Header = 'No data';    Agg = 'Sum'; Format = 'N0'; Width = 0.8 }
            )
        }
        @{
            Name      = 'List'
            Source    = 'Devices'
            Heading   = 'Devices, errors first'
            Note      = 'The error code can be the firmware''s own: look for a newer BIOS for that model first.'
            Filter    = '=IIf(Parameters!Show.Value = "All", 1, 1 - Fields!IsUpdated.Value)'
            EmptyText = 'Every device in this collection is on the 2023 certificates.'
            Columns   = @(
                @{ Field = 'Device'; Header = 'Device'; Width = 1.3
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Field = 'Status';      Header = 'Status';      Width = 1.1 }
                @{ Field = 'ErrorCode';   Header = 'Error code';  Width = 0.9 }
                @{ Field = 'Certificate'; Header = 'New certificate'; Width = 1.3 }
                @{ Field = 'Confidence';  Header = 'Microsoft''s confidence'; Width = 1.3 }
                @{ Field = 'Model';       Header = 'Model';       Width = 1.6 }
                @{ Field = 'TopUser';     Header = 'Top user';    Width = 1.3 }
                @{ Field = 'Inventoried'; Header = 'Inventoried'; Format = 'g'; Width = 1.2 }
            )
            ExtraFields = @('StatusSort')
        }
    )
}
