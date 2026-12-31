# Dashboard: the page to open first. One query feeds every tile, chart and list. Build-Layer8Reports.ps1 turns this into Rdl\Dashboard.rdl.
@{
    Name        = 'Dashboard'
    Description = 'What needs attention today, how Windows 11 is moving, and every other report one click away.'
    Help        = @(
        'Green meets the target, amber is close, red needs work. Up since is the device''s own time.'
    )
    DataAsOf    = @{ DataSet = 'Page'; Field = 'NewestHardwareInventory'; Label = 'Newest hardware inventory' }
    DataSets    = @(
        @{
            Name   = 'Page'
            Query  = 'Dashboard\Page.sql'
            Show   = 'Tiles'
            PerRow = 4
            Tiles  = @(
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
                @{ Field = 'PendingRestart'; Caption = 'Waiting for a restart'; Target = 0; Amber = 50; LowerIsBetter = $true
                   Drill = @{ Report = 'Pending restarts'; Params = @{ CollID = '=Parameters!CollID.Value'; Show = 'Pending' } } }
                @{ Field = 'LowDisk'; Caption = 'Under 10 GB free on C:'; Target = 0; Amber = 10; LowerIsBetter = $true
                   Drill = @{ Report = 'Disk space'; Params = @{ CollID = '=Parameters!CollID.Value'; LowGB = '10'; Show = 'Low' } } }
                @{ Field = 'NotSeen30Days'; Caption = 'Not seen in 30 days'; Target = 0; Amber = 10; LowerIsBetter = $true
                   Drill = @{ Report = 'Client health'; Params = @{ CollID = '=Parameters!CollID.Value'; Filter = 'NotSeen30' } } }
            )
        }
        @{
            Name   = 'Builds'
            Source = 'Page'
            Show   = 'Bar'
            Filter = '=IIf(Fields!Section.Value = "Build", 1, 0)'
            Chart  = @{ Title = 'Devices by Windows release'; Category = '=Fields!Label.Value'; Value = 'Value'
                        Drill = @{ Report = 'Windows releases'; Params = @{ CollID = '=Parameters!CollID.Value' } } }
        }
        @{
            Name   = 'Status'
            Source = 'Page'
            Show   = 'Bar'
            Filter = '=IIf(Fields!Section.Value = "Status", 1, 0)'
            Chart  = @{ Title = 'Clients by status'; Category = '=Fields!Label.Value'; Value = 'Value'
                        Drill = @{ Report = 'Client health'; Params = @{ CollID = '=Parameters!CollID.Value'; Filter = '=Fields!DrillFilter.Value' } } }
        }
        @{
            Name   = 'Age'
            Source = 'Page'
            Show   = 'Bar'
            Filter = '=IIf(Fields!Section.Value = "Age", 1, 0)'
            Chart  = @{ Title = 'Hardware age (since first seen)'; Category = '=Fields!Label.Value'; Value = 'Value'
                        Drill = @{ Report = 'Hardware lifecycle'; Params = @{ CollID = '=Parameters!CollID.Value' } } }
        }
        @{
            Name   = 'Trend'
            Source = 'Page'
            Show   = 'Line'
            Filter = '=IIf(Fields!Section.Value = "Trend", 1, 0)'
            Chart  = @{ Title = 'Windows 11 share of workstations, by week (%)'; Category = '=Format(Fields!At.Value, "MMM d")'; Value = 'Value'; Format = '0'; Max = 100
                        Empty = 'No inventory history yet' }
        }
        @{
            Name      = 'FixHealth'
            Source    = 'Page'
            Heading   = 'Fix these first: client health'
            Filter    = '=IIf(Fields!Section.Value = "FixHealth", 1, 0)'
            EmptyText = 'Every client in this collection is active and passing its health checks.'
            Columns   = @(
                @{ Field = 'Device'; Header = 'Device'; Width = 2.0
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Field = 'Detail'; Header = 'Status';      Width = 2.5 }
                @{ Field = 'At';     Header = 'Last active'; Format = 'd'; Width = 1.2; Hover = 'g' }
            )
        }
        @{
            Name      = 'FixDisk'
            Source    = 'Page'
            Heading   = 'Fix these first: least free space on C:'
            Filter    = '=IIf(Fields!Section.Value = "FixDisk", 1, 0)'
            EmptyText = 'No disk data for this collection.'
            Columns   = @(
                @{ Field = 'Device'; Header = 'Device'; Width = 2.0
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Field = 'Value';  Header = 'GB free'; Format = '0.0'; Width = 1.0 }
                @{ Field = 'Detail'; Header = 'Share';   Width = 3.0 }
            )
        }
        @{
            Name      = 'FixRestart'
            Source    = 'Page'
            Heading   = 'Fix these first: waiting for a restart, up longest'
            Filter    = '=IIf(Fields!Section.Value = "FixRestart", 1, 0)'
            EmptyText = 'No device in this collection is waiting for a restart.'
            Columns   = @(
                @{ Field = 'Device'; Header = 'Device'; Width = 2.0
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Field = 'Detail'; Header = 'Why';     Width = 2.5 }
                @{ Field = 'At';     Header = 'Up since'; Format = 'd'; Width = 1.2; Hover = 'g' }
            )
        }
        @{
            Name    = 'Links'
            Show    = 'Links'
            Heading = 'All reports'
        }
    )
}
