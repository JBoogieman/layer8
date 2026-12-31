# Update source: which devices use an update server and which go to Microsoft. Build-Layer8Reports.ps1 turns this into Rdl\Update source.rdl.
@{
    Name        = 'Update source'
    Description = 'Which devices are pointed at an update server, and which may be getting updates straight from Microsoft.'
    Help        = @(
        'Inventory holds the policy''s switch, not the server''s name, so a device pointed at the wrong server still counts as using one.'
        'Devices that Intune or Autopatch updates rightly have no policy here.'
    )
    Parameters  = @(
        @{ Name = 'Show'; Prompt = 'Show'; Default = 'NotServer'
           Values = @(@('NotServer', 'Not using an update server'), @('Off', 'Policy switched off'), @('NoPolicy', 'No policy'), @('NoData', 'No data'), @('All', 'All devices')) }
    )
    DataSets    = @(
        @{
            Name  = 'Devices'
            Query = 'UpdateSource\Devices.sql'
            Show  = 'Tiles'
            Tiles = @(
                @{ Name = 'Devices'; Expr = 'CountRows("Devices")'; Caption = 'Devices'; Drill = @{ Self = @{ Show = 'All' } } }
                @{ Name = 'Server'; Expr = 'IIf((CountRows("Devices") - Sum(Fields!IsNoData.Value, "Devices")) = 0, Nothing, Sum(Fields!IsServer.Value, "Devices") / IIf((CountRows("Devices") - Sum(Fields!IsNoData.Value, "Devices")) = 0, 1, (CountRows("Devices") - Sum(Fields!IsNoData.Value, "Devices"))))'; Caption = 'Using an update server'; Format = '0%' }
                @{ Name = 'Off'; Expr = 'Sum(Fields!IsOff.Value, "Devices")'; Caption = 'Policy switched off'; Target = 0; Amber = 10; LowerIsBetter = $true; Drill = @{ Self = @{ Show = 'Off' } } }
                @{ Name = 'NoPolicy'; Expr = 'Sum(Fields!IsNoPolicy.Value, "Devices")'; Caption = 'No policy'; Target = 0; Amber = 25; LowerIsBetter = $true; Drill = @{ Self = @{ Show = 'NoPolicy' } } }
                @{ Name = 'NoData'; Expr = 'Sum(Fields!IsNoData.Value, "Devices")'; Caption = 'No data'; Drill = @{ Self = @{ Show = 'NoData' } } }
            )
        }
        @{
            Name      = 'BySource'
            Source    = 'Devices'
            Show      = 'Grouped'
            Heading   = 'By source'
            Filter    = '=1'
            EmptyText = 'No devices in this collection.'
            Pick      = $true
            Groups    = @(
                @{ Field = 'Source'; Sort = '=CountRows()'; Descending = $true }
                @{ Field = 'OperatingSystem'; Sort = '=CountRows()'; Descending = $true }
            )
            Details   = $false
            Columns   = @(
                @{ Field = 'Source'; Header = 'Source / Windows'; Width = 2.8 }
                @{ Key = 'Count'; Header = 'Devices'; Agg = 'Count'; Format = 'N0'; Width = 0.8; Set = @{ Show = 'All' } }
                @{ Field = 'GetsUpdatesFrom'; Header = 'Gets updates from'; Agg = 'One'; Width = 4.6 }
            )
        }
        @{
            Name      = 'List'
            List      = $true
            Source    = 'Devices'
            Heading   = 'Devices'
            Filter    = '=IIf(Parameters!Show.Value = "NotServer", Fields!IsNotServer.Value, IIf(Parameters!Show.Value = "Off", Fields!IsOff.Value, IIf(Parameters!Show.Value = "NoPolicy", Fields!IsNoPolicy.Value, IIf(Parameters!Show.Value = "NoData", Fields!IsNoData.Value, 1))))'
            EmptyText = 'Every device in this collection that sent data uses an update server.'
            Picked    = 'BySource'
            Columns   = @(
                @{ Field = 'Device'; Header = 'Device'; Width = 1.3
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Field = 'Source'; Header = 'Source'; Width = 1.2; Tone = @{ Warn = 'No policy', 'Policy switched off'; Good = 'Update server' } }
                @{ Field = 'OperatingSystem'; Header = 'Windows'; Width = 1.95 }
                @{ Field = 'AgentVersion'; Header = 'Update agent'; Width = 1.3 }
                @{ Field = 'InventoryAt'; Header = 'Inventory'; Format = 'd'; Width = 0.9; Hover = 'g' }
                @{ Field = 'Model'; Header = 'Model'; Width = 1.8 }
                @{ Field = 'TopUser'; Header = 'Top user'; Width = 1.4; User = $true }
            )
        }
    )
}
