# Fleet at a glance: the M1 proof report. Build-Layer8Reports.ps1 turns this into Rdl\Fleet at a glance.rdl.
@{
    Name        = 'Fleet at a glance'
    Description = 'How many devices there are, how many are active, and their Windows builds.'
    DataAsOf    = @{ DataSet = 'Summary'; Field = 'NewestHardwareInventory'; Label = 'Newest hardware inventory' }
    DataSets    = @(
        @{
            Name    = 'Summary'
            Query   = 'FleetAtAGlance\Summary.sql'
            Heading = 'Clients'
            Count   = $false
            Columns = @(
                @{ Field = 'ValidDevices';  Header = 'Devices';           Format = 'N0';  Width = 1.1 }
                @{ Field = 'Active';        Header = 'Active';            Format = 'N0';  Width = 1.0 }
                @{ Field = 'Inactive';      Header = 'Inactive';          Format = 'N0';  Width = 1.0 }
                @{ Field = 'NoHealthData';  Header = 'No health data';    Format = 'N0';  Width = 1.3 }
                @{ Field = 'ActivePercent'; Header = 'Active %';          Format = '0.0'; Width = 1.0 }
            )
        }
        @{
            Name    = 'OsBuilds'
            Query   = 'FleetAtAGlance\OsBuilds.sql'
            Heading = 'Windows builds'
            Columns = @(
                @{ Field = 'OperatingSystem'; Header = 'Operating system'; Width = 3.4 }
                @{ Field = 'Build';           Header = 'Build';            Width = 1.4; Drill = @{ Report = 'Windows releases' } }
                @{ Field = 'Devices';         Header = 'Devices';          Format = 'N0'; Width = 1.0 }
            )
        }
    )
}
