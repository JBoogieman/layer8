# Software updates: patch state of a collection. Build-Layer8Reports.ps1 turns this into Rdl\Software updates.rdl.
@{
    Name        = 'Software updates'
    Description = 'How patched these devices are: the updates missing on the most devices, and each device, worst first.'
    Help        = @(
        'Patched: no deployed update is still required.'
        'Where updates come from WSUS alone or Intune there is no ConfigMgr scan data, and the report says so.'
        'Missing update is filled in by a click on an update; clear it for all of them.'
    )
    DataAsOf    = @{ DataSet = 'Tiles'; Field = 'OldestScan'; Label = 'Oldest last update scan' }
    Parameters  = @(
        @{ Name = 'Filter'; Prompt = 'Show'; Default = 'All'
           Values = @(@('All', 'All devices'), @('MissingDeployed', 'Missing deployed updates'), @('NoScan', 'No scan data')) }
        @{ Name = 'UpdateID'; Prompt = 'Missing update'; Default = ''; AllowBlank = $true }
    )
    DataSets    = @(
        @{
            Name  = 'Tiles'
            Query = 'SoftwareUpdates\Tiles.sql'
            Show  = 'Tiles'
            Tiles = @(
                @{ Field = 'Devices'; Caption = 'Devices'; Drill = @{ Self = @{ Filter = 'All'; UpdateID = '' } } }
                @{ Field = 'PatchPercent'; Caption = 'Patched (target 95%)'; OfField = 'PatchReporting'; Format = '0.0'; Suffix = '%'; Target = 95; Amber = 85; NoData = 'no ConfigMgr update data' }
                @{ Field = 'MissingDeployedDevices'; Caption = 'Missing deployed updates'; Target = 0; Amber = 5; LowerIsBetter = $true
                   Drill = @{ Report = 'Software updates'; Params = @{ CollID = '=Parameters!CollID.Value'; Filter = 'MissingDeployed' } } }
                @{ Field = 'NoScanData'; Caption = 'No scan data'; Target = 0; Amber = 5; LowerIsBetter = $true
                   Drill = @{ Report = 'Software updates'; Params = @{ CollID = '=Parameters!CollID.Value'; Filter = 'NoScan' } } }
            )
        }
        @{
            Name      = 'TopMissing'
            Query     = 'SoftwareUpdates\TopMissing.sql'
            Heading   = 'Updates missing on the most devices'
            EmptyText = 'No required updates are missing on these devices, or there is no ConfigMgr update data.'
            Columns   = @(
                @{ Field = 'UpdateTitle'; Header = 'Update';   Width = 4.6; Drill = @{ Self = @{ Filter = 'All'; UpdateID = '=Fields!UpdateID.Value & ""' } } }
                @{ Field = 'KB';          Header = 'KB';       Width = 1.0 }
                @{ Field = 'Severity';    Header = 'Severity'; Width = 1.0; Tone = @{ Bad = 'Critical'; Warn = 'Important' } }
                @{ Field = 'Released';    Header = 'Released'; Format = 'd'; Width = 1.0 }
                @{ Field = 'Devices';     Header = 'Devices missing it'; Format = 'N0'; Width = 1.35; Drill = @{ Self = @{ Filter = 'All'; UpdateID = '=Fields!UpdateID.Value & ""' } } }
                @{ Field = 'Deployed';    Header = 'Deployed'; Width = 0.9 }
            )
        }
        @{
            Name      = 'Devices'
            List      = $true
            Query     = 'SoftwareUpdates\Devices.sql'
            Heading   = '=IIf(Parameters!UpdateID.Value = "", IIf(Parameters!Filter.Value = "All", "Devices", "Devices: " & Parameters!Filter.Label), "Devices missing: " & First(Fields!PickedUpdate.Value, "Devices"))'
            EmptyText = 'No devices match this filter in this collection.'
            Columns   = @(
                @{ Field = 'Device'; Header = 'Device'; Width = 1.6
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Field = 'UpdateState';     Header = 'State';                 Width = 2.0; Tone = @{ Bad = 'Missing deployed updates'; Warn = 'Missing updates not deployed'; Good = 'Patched' } }
                @{ Field = 'MissingRequired'; Header = 'Required missing';      Format = 'N0'; Width = 1.1 }
                @{ Field = 'MissingDeployed'; Header = 'Deployed missing';      Format = 'N0'; Width = 1.1 }
                @{ Field = 'LastScan';        Header = 'Last scan';             Format = 'd';  Width = 0.9; Hover = 'g' }
                @{ Field = 'ScanError';       Header = 'Scan error';            Width = 1.1 }
                @{ Field = 'PendingRestart';  Header = 'Restart pending';       Width = 1.1; Tone = @{ Warn = 'Yes' } }
            )
            ExtraFields = @('PickedUpdate')
        }
    )
}
