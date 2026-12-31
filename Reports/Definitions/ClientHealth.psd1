# Client health: every client in a collection, worst first. Build-Layer8Reports.ps1 turns this into Rdl\Client health.rdl.
@{
    Name        = 'Client health'
    Description = 'Every client in the collection with its status and last contact, worst first.'
    Help        = @(
        'Active: the client contacted the site within the days set in Client Status Settings.'
        'Client state: active or not, then whether it passed its last health check. Failed client checks shows which check fails.'
    )
    Parameters  = @(
        @{ Name = 'Filter'; Prompt = 'Show'; Default = 'All'
           Values = @(@('All', 'All devices'), @('Active', 'Active'), @('Inactive', 'Inactive or no health data'), @('InactiveOnly', 'Inactive'), @('NoData', 'No health data'), @('Failing', 'Failing health checks'), @('NotSeen30', 'Not seen in 30 days')) }
    )
    DataSets    = @(
        @{
            Name      = 'Devices'
            List      = $true
            Query     = 'ClientHealth\Devices.sql'
            Heading   = 'Devices'
            EmptyText = 'No devices match this filter in this collection.'
            Columns   = @(
                @{ Field = 'Device'; Header = 'Device'; Width = 1.15
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Field = 'Activity';              Header = 'Activity';        Width = 0.9; Tone = @{ Warn = 'Inactive'; Good = 'Active' } }
                @{ Field = 'ClientState';           Header = 'Client state';    Width = 1.0; Tone = @{ Bad = 'Active/Fail*', 'Inactive/Fail*'; Warn = 'Inactive/*' } }
                @{ Field = 'ClientVersion';         Header = 'Client version';  Width = 1.05 }
                @{ Field = 'LastActive';            Header = 'Last active';     Format = 'd'; Width = 0.9; Hover = 'g' }
                @{ Field = 'LastPolicyRequest';     Header = 'Last policy';     Format = 'd'; Width = 0.9; Hover = 'g' }
                @{ Field = 'LastHardwareInventory'; Header = 'Last hardware inv.'; Format = 'd'; Width = 1.15; Hover = 'g' }
                @{ Field = 'LastSoftwareInventory'; Header = 'Last software inv.'; Format = 'd'; Width = 1.1; Hover = 'g' }
                @{ Field = 'LastHeartbeat';         Header = 'Last heartbeat';  Format = 'd'; Width = 0.9; Hover = 'g' }
                @{ Field = 'LastHealthCheck';       Header = 'Last health check'; Format = 'd'; Width = 0.9; Hover = 'g' }
            )
        }
    )
}
