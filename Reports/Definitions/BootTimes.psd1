# Boot times and crashes: ported from layer8-reports. Build-Layer8Reports.ps1 turns this into Rdl\Boot times and crashes.rdl.
@{
    Name        = 'Boot times and crashes'
    # Needs: something beyond default inventory. The unbranded pack leaves out every report that has it.
    Needs       = 'the Layer8 boot and crash collector on the devices and its two hardware inventory classes'
    Description = 'How long devices take to start, and how often they stopped unexpectedly, by model and BIOS version.'
    Setup       = 'Needs the Layer8 boot and crash collector on the devices (Reports\Collector in the Layer8 download).'
    Help        = @(
        'Boot time is Windows'' own figure: from power on until the desktop is ready and startup has settled. Windows doesn''t time every boot.'
    )
    Parameters  = @(
        @{ Name = 'Days'; Prompt = 'Look back'; Default = '30'
           Values = @(@('7', '7 days'), @('14', '14 days'), @('30', '30 days (as far as the collector keeps by default)'), @('60', '60 days'), @('90', '90 days')) }
    )
    DataSets    = @(
        @{
            Name      = 'Devices'
            Query     = 'BootTimes\Devices.sql'
            Show      = 'Grouped'
            Heading   = 'By model and BIOS version'
            EmptyText = 'No boot data. This report needs the Layer8 boot and crash collector: see Reports\Collector\README.md in the Layer8 download for how to add it to hardware inventory.'
            Tiles     = @(
                @{ Name = 'Devices';     Expr = 'CountRows("Devices")'; Caption = 'Devices' }
                @{ Name = 'Reporting';   Expr = 'Sum(Fields!IsReporting.Value, "Devices")'; Caption = 'Sending boot data' }
                @{ Name = 'MedianBoot';  Expr = 'First(Fields!FleetMedian.Value, "Devices")'; Caption = 'Seconds to start, the median'; Format = '0.0'; NoData = 'no timed boots' }
                @{ Name = 'BlueScreens'; Expr = 'Sum(Fields!BlueScreens.Value, "Devices")'; Caption = 'Blue screens'; Target = 0; Amber = 5; LowerIsBetter = $true }
                @{ Name = 'PowerLosses'; Expr = 'Sum(Fields!PowerLosses.Value, "Devices")'; Caption = 'Stops with no blue screen'; Target = 0; Amber = 10; LowerIsBetter = $true }
            )
            Groups    = @(
                @{ Field = 'Model' }
                @{ Field = 'BiosVersion' }
            )
            DetailSort = '=Fields!Device.Value'
            Columns   = @(
                @{ Field = 'Device';      Header = 'Model / BIOS / device'; Width = 2.2
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Key = 'Count';         Header = 'Devices';   Agg = 'Count'; Detail = '=""'; Format = 'N0'; Width = 0.75 }
                @{ Field = 'Boots';       Header = 'Boots';     Agg = 'Sum'; Format = 'N0'; Width = 0.65 }
                @{ Field = 'MedianBoot';  Header = 'Median s';  Agg = '=IIf(InScope("Devices_G1"), First(Fields!BiosMedian.Value), First(Fields!ModelMedian.Value))'; Format = '0.0'; Width = 0.8; SortBy = '=Max(Fields!ModelMedian.Value)' }
                @{ Key = 'P90';           Header = 'Slow 10% s'; Agg = '=IIf(InScope("Devices_G1"), First(Fields!BiosP90.Value), First(Fields!ModelP90.Value))'; Detail = '=Fields!SlowestBoot.Value'; Format = '0.0'; Width = 0.8; SortBy = '=Max(Fields!ModelP90.Value)' }
                @{ Field = 'BlueScreens'; Header = 'Blue screens'; Agg = 'Sum'; Format = 'N0'; Width = 0.8 }
                @{ Field = 'PowerLosses'; Header = 'No blue screen'; Agg = 'Sum'; Format = 'N0'; Width = 0.9 }
                @{ Field = 'TopBugcheck'; Header = 'Top code'; Width = 0.9 }
                @{ Field = 'LastCrash';   Header = 'Last crash'; Agg = 'Max'; Format = 'd'; Width = 0.8 }
                @{ Field = 'Windows';     Header = 'Windows';   Agg = 'One'; Width = 1.4 }
            )
            ExtraFields = @('Manufacturer', 'DataStatus', 'TimedBoots', 'LastBoot', 'BootDataFrom')
        }
        @{
            Name      = 'Crashes'
            Query     = 'BootTimes\Crashes.sql'
            Heading   = 'Unexpected stops, newest first (up to 500)'
            EmptyText = 'No unexpected stops in this period, or no collector data.'
            Columns   = @(
                @{ Field = 'DetectedAt';   Header = 'When';    Format = 'd'; Width = 1.3; Hover = 'g' }
                @{ Field = 'Device';       Header = 'Device';  Width = 1.5
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Field = 'Model';        Header = 'Model';   Width = 1.8 }
                @{ Field = 'BiosVersion';  Header = 'BIOS';    Width = 1.0 }
                @{ Field = 'Kind';         Header = 'Kind';    Width = 1.0 }
                @{ Field = 'BugcheckCode'; Header = 'Code';    Width = 0.9 }
                @{ Field = 'BugcheckName'; Header = 'Name';    Width = 2.5 }
            )
        }
    )
}
