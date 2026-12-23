# Client health: every client in a collection, worst first. Build-Layer8Reports.ps1 turns this into Rdl\Client health.rdl.
@{
    Name        = 'Client health'
    Description = 'Every client device in the collection with its status and last contact, worst first. Click a device name for its one-pager.'
    Parameters  = @(
        @{ Name = 'Filter'; Prompt = 'Show'; Default = 'All'
           Values = @(@('All', 'All devices'), @('Active', 'Active'), @('Inactive', 'Inactive or no health data'), @('InactiveOnly', 'Inactive'), @('NoData', 'No health data'), @('Failing', 'Failing health checks'), @('NotSeen30', 'Not seen in 30 days')) }
    )
    DataSets    = @(
        @{
            Name      = 'Devices'
            Query     = 'ClientHealth\Devices.sql'
            Heading   = 'Devices'
            EmptyText = 'No devices match this filter in this collection.'
            Columns   = @(
                @{ Field = 'Device'; Header = 'Device'; Width = 1.25
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Field = 'Activity';              Header = 'Activity';        Width = 0.9 }
                @{ Field = 'ClientState';           Header = 'Client state';    Width = 1.0 }
                @{ Field = 'ClientVersion';         Header = 'Client version';  Width = 1.05 }
                @{ Field = 'LastActive';            Header = 'Last active';     Format = 'g'; Width = 0.95 }
                @{ Field = 'LastPolicyRequest';     Header = 'Last policy';     Format = 'g'; Width = 0.95 }
                @{ Field = 'LastHardwareInventory'; Header = 'Last hardware inv.'; Format = 'g'; Width = 0.95 }
                @{ Field = 'LastSoftwareInventory'; Header = 'Last software inv.'; Format = 'g'; Width = 0.95 }
                @{ Field = 'LastHeartbeat';         Header = 'Last heartbeat';  Format = 'g'; Width = 0.95 }
                @{ Field = 'LastHealthCheck';       Header = 'Last health check'; Format = 'g'; Width = 0.95 }
            )
        }
    )
}
