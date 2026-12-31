# Executive summary: the one page for management. Build-Layer8Reports.ps1 turns this into Rdl\Executive summary.rdl.
@{
    Name        = 'Executive summary'
    Description = 'The state of the devices in a collection on one page.'
    Help        = @(
        'Green meets the target, amber is close, red needs work.'
    )
    DataAsOf    = @{ DataSet = 'Tiles'; Field = 'NewestHardwareInventory'; Label = 'Newest hardware inventory' }
    DataSets    = @(
        @{
            Name  = 'Tiles'
            Query = 'ExecutiveSummary\Tiles.sql'
            Show  = 'Tiles'
            Tiles = @(
                @{ Field = 'Devices'; Caption = 'Devices'
                   Drill = @{ Report = 'Client health'; Params = @{ CollID = '=Parameters!CollID.Value'; Filter = 'All' } } }
                @{ Field = 'HealthPercent'; Caption = 'Client health (target 95%)'; Format = '0.0'; Suffix = '%'; Target = 95; Amber = 85
                   Drill = @{ Report = 'Client health'; Params = @{ CollID = '=Parameters!CollID.Value'; Filter = 'Inactive' } } }
                @{ Field = 'PatchPercent'; Caption = 'Patched (target 95%)'; OfField = 'PatchReporting'; Format = '0.0'; Suffix = '%'; Target = 95; Amber = 85; NoData = 'no ConfigMgr update data'
                   Drill = @{ Report = 'Software updates'; Params = @{ CollID = '=Parameters!CollID.Value'; Filter = 'MissingDeployed' } } }
                @{ Field = 'Windows11Percent'; Caption = 'Windows 11 (target 100%)'; OfField = 'Workstations'; Format = '0.0'; Suffix = '%'; Target = 100; Amber = 90; NoData = 'no workstations'
                   Drill = @{ Report = 'Windows releases'; Params = @{ CollID = '=Parameters!CollID.Value'; Show = 'Windows10' } } }
                @{ Field = 'BitLockerPercent'; Caption = 'BitLocker on (target 100%)'; OfField = 'BitLockerReporting'; Format = '0.0'; Suffix = '%'; Target = 100; Amber = 90
                   Drill = @{ Report = 'BitLocker and TPM'; Params = @{ CollID = '=Parameters!CollID.Value'; Filter = 'NotProtected' } } }
                @{ Field = 'NotSeen30Days'; Caption = 'Not seen in 30 days'; Target = 0; Amber = 10; LowerIsBetter = $true
                   Drill = @{ Report = 'Client health'; Params = @{ CollID = '=Parameters!CollID.Value'; Filter = 'NotSeen30' } } }
            )
        }
        @{
            Name  = 'OsBuilds'
            Query = 'FleetAtAGlance\OsBuilds.sql'
            Show  = 'Bar'
            Chart = @{ Title = 'Devices by Windows build'; Category = '=Replace(Fields!OperatingSystem.Value, "Microsoft ", "") & " " & Fields!Build.Value'; Value = 'Devices'
                        Drill = @{ Report = 'Windows releases'; Params = @{ CollID = '=Parameters!CollID.Value' } } }
        }
        @{
            Name  = 'ClientStatus'
            Query = 'ExecutiveSummary\ClientStatus.sql'
            Show  = 'Bar'
            Chart = @{ Title = 'Clients by status'; Category = '=Fields!Status.Value'; Value = 'Devices'
                        Drill = @{ Report = 'Client health'; Params = @{ CollID = '=Parameters!CollID.Value'; Filter = '=IIf(Fields!Status.Value = "Active", "Active", IIf(Fields!Status.Value = "Inactive", "InactiveOnly", "NoData"))' } } }
        }
    )
}
