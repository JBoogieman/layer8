# Stopped services: automatic services that weren't running. Build-Layer8Reports.ps1 turns this into Rdl\Stopped services.rdl.
@{
    Name        = 'Stopped services'
    Description = 'Services set to start with Windows that were not running at the last hardware inventory.'
    Setup       = 'Needs State ticked under the Services class, which is off by default: Default Client Settings, Hardware Inventory, Set Classes.'
    Help        = @(
        'By default only the unusual ones: stopped here, but running on at least 80% of the devices that have the service. Type part of a service name to find it.'
        'It is the state when hardware inventory ran, not now. Many automatic services stop by themselves when they have nothing to do.'
    )
    Parameters  = @(
        @{ Name = 'Service'; Prompt = 'Service name contains'; Default = ''; AllowBlank = $true }
        @{ Name = 'Show'; Prompt = 'Show'; Default = 'Unusual'
           Values = @(@('Unusual', 'Unusual ones'), @('All', 'Every stopped automatic service')) }
    )
    DataSets    = @(
        @{
            Name  = 'Services'
            Query = 'StoppedServices\Services.sql'
            Show  = 'Tiles'
            Tiles = @(
                @{ Name = 'Devices';  Expr = 'First(Fields!AllDevices.Value, "Services")'; Caption = 'Devices'; Drill = @{ Report = 'Client health'; Params = @{ Filter = 'All' } } }
                @{ Name = 'WithData'; Expr = 'First(Fields!DevicesWithData.Value, "Services")'; Caption = 'Reporting service states' }
                @{ Name = 'Listed';   Expr = 'Count(Fields!HasRow.Value, "Services")'; Caption = 'Services listed' }
                @{ Name = 'Stopped';  Expr = 'Sum(Fields!Stopped.Value, "Services")'; Caption = 'Times one was stopped'; NoData = '0' }
            )
        }
        @{
            Name      = 'List'
            List      = 'Typed'
            Source    = 'Services'
            Heading   = 'By service, stopped on the most devices first'
            Filter    = '=IIf(IsNothing(Fields!HasRow.Value), 0, 1)'
            EmptyText = '=IIf(First(Fields!DevicesWithData.Value, "Services") > 0, "None stopped that match.", "No service states reported. Tick State under Services in Default Client Settings > Hardware Inventory > Set Classes, then wait for the next hardware inventory.")'
            Columns   = @(
                @{ Field = 'Service';      Header = 'Service';           Width = 3.4; Drill = @{ Self = @{ Service = '="""" & Fields!Name.Value & """"' } } }
                @{ Field = 'Name';         Header = 'Short name';        Width = 2.2 }
                @{ Field = 'Stopped';      Header = 'Stopped on';        Format = 'N0'; Width = 0.9; Drill = @{ Self = @{ Service = '="""" & Fields!Name.Value & """"' } } }
                @{ Field = 'Devices';      Header = 'Devices with it';   Format = 'N0'; Width = 1.0 }
                @{ Field = 'RunningShare'; Header = 'Running on';        Format = '0.0%'; Width = 0.9 }
            )
        }
        @{
            Name      = 'Devices'
            List      = $true
            Query     = 'StoppedServices\Devices.sql'
            Heading   = '=IIf(Parameters!Service.Value = "", "By device: " & Parameters!Show.Label, "Devices with " & Parameters!Service.Value & " stopped")'
            Cap       = 5000
            EmptyText = 'No devices to show.'
            Per       = @{ Field = 'Device'; Rows = 'services'; Of = 'devices' }
            Columns   = @(
                @{ Field = 'Device'; Header = 'Device'; Width = 1.4
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Field = 'OnDevice';    Header = 'Stopped here'; Format = 'N0'; Width = 0.8 }
                @{ Field = 'Service';     Header = 'Service';      Width = 2.8 }
                @{ Field = 'Name';        Header = 'Short name';   Width = 1.5 }
                @{ Field = 'State';       Header = 'State';        Width = 0.8 }
                @{ Field = 'RunsAs';      Header = 'Runs as';      Width = 1.4 }
                @{ Field = 'Inventoried'; Header = 'Inventoried';  Format = 'd'; Width = 0.95; Hover = 'g' }
            )
        }
    )
}
