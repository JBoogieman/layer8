# Update scan errors: why devices fail to scan for updates. Build-Layer8Reports.ps1 turns this into Rdl\Update scan errors.rdl.
@{
    Name        = 'Update scan errors'
    Description = 'Devices whose scan for updates fails, with what the error means and what to try.'
    Help        = @(
        'A device that can''t scan can''t patch. It also finds devices that haven''t scanned in 14 days.'
        'Empty where updates don''t come from ConfigMgr (plain WSUS, Windows Update or Intune).'
    )
    Parameters  = @(
        @{ Name = 'Show'; Prompt = 'Show'; Default = 'Failed'
           Values = @(@('Failed', 'Scan failed'), @('Old', 'Not scanned in 14 days'), @('NoData', 'No scan data'), @('All', 'All devices')) }
    )
    DataSets    = @(
        @{
            Name  = 'Devices'
            Query = 'UpdateScanErrors\Devices.sql'
            Show  = 'Tiles'
            Tiles = @(
                @{ Name = 'Devices'; Expr = 'CountRows("Devices")'; Caption = 'Devices'; Drill = @{ Self = @{ Show = 'All' } } }
                @{ Name = 'Ok'; Expr = 'IIf((CountRows("Devices") - Sum(Fields!IsNoData.Value, "Devices")) = 0, Nothing, Sum(Fields!IsOk.Value, "Devices") / IIf((CountRows("Devices") - Sum(Fields!IsNoData.Value, "Devices")) = 0, 1, (CountRows("Devices") - Sum(Fields!IsNoData.Value, "Devices"))))'; Caption = 'Scanned in 14 days, no error'; Format = '0%'; Target = 0.95; Amber = 0.85 }
                @{ Name = 'Failed'; Expr = 'Sum(Fields!IsFailed.Value, "Devices")'; Caption = 'Scan failed'; Target = 0; Amber = 25; LowerIsBetter = $true; Drill = @{ Self = @{ Show = 'Failed' } } }
                @{ Name = 'Old'; Expr = 'Sum(Fields!IsOld.Value, "Devices")'; Caption = 'Not scanned in 14 days'; Target = 0; Amber = 25; LowerIsBetter = $true; Drill = @{ Self = @{ Show = 'Old' } } }
                @{ Name = 'NoData'; Expr = 'Sum(Fields!IsNoData.Value, "Devices")'; Caption = 'No scan data'; Drill = @{ Self = @{ Show = 'NoData' } } }
            )
        }
        @{
            Name      = 'ByError'
            Source    = 'Devices'
            Show      = 'Grouped'
            Heading   = 'Errors'
            Filter    = '=Fields!IsFailed.Value'
            EmptyText = 'No failed scans. If every device shows no scan data, this site''s updates don''t come from ConfigMgr.'
            Pick      = $true
            Groups    = @(
                @{ Field = 'ErrorCode'; Sort = '=CountRows()'; Descending = $true }
                @{ Field = 'ScanServer'; Label = '=IIf(IsNothing(Fields!ScanServer.Value), "Server not reported", Fields!ScanServer.Value)' }
            )
            Details   = $false
            Columns   = @(
                @{ Field = 'ErrorCode'; Header = 'Error / update server'; Width = 3.0 }
                @{ Key = 'Count'; Header = 'Devices'; Agg = 'Count'; Format = 'N0'; Width = 0.75; Set = @{ Show = 'Failed' } }
                @{ Field = 'Meaning'; Header = 'What it means'; Agg = 'One'; Width = 2.6 }
                @{ Field = 'Fix'; Header = 'What to try'; Agg = 'One'; Width = 3.2 }
            )
        }
        @{
            Name      = 'List'
            List      = $true
            Source    = 'Devices'
            Heading   = 'Devices'
            Filter    = '=IIf(Parameters!Show.Value = "Failed", Fields!IsFailed.Value, IIf(Parameters!Show.Value = "Old", Fields!IsOld.Value, IIf(Parameters!Show.Value = "NoData", Fields!IsNoData.Value, 1)))'
            EmptyText = 'No devices to show for this choice.'
            Picked    = 'ByError'
            Columns   = @(
                @{ Field = 'Device'; Header = 'Device'; Width = 1.25
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Field = 'Status'; Header = 'Status'; Width = 1.15; Tone = @{ Bad = 'Failed'; Warn = 'Not scanned*', 'Never finished*'; Good = 'Scanned' } }
                @{ Field = 'ErrorCode'; Header = 'Error'; Width = 0.85 }
                @{ Field = 'Meaning'; Header = 'What it means'; Width = 2.1 }
                @{ Field = 'LastScan'; Header = 'Last scan'; Format = 'd'; Width = 0.9; Hover = 'g' }
                @{ Field = 'ScanState'; Header = 'Last state'; Width = 1.05 }
                @{ Field = 'Model'; Header = 'Model'; Width = 1.25 }
                @{ Field = 'TopUser'; Header = 'Top user'; Width = 1.15; User = $true }
            )
            ExtraFields = @('AgentVersion', 'IsOk')
        }
    )
}
