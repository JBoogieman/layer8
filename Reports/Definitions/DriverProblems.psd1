# Driver problems: parts Device Manager reports a problem with. Build-Layer8Reports.ps1 turns this into Rdl\Driver problems.rdl.
@{
    Name        = 'Driver problems'
    Description = 'Hardware that Device Manager shows with a warning, on which models, and what to try.'
    Help        = @(
        'By hardware shows which driver to add for which model, so one fix covers them all.'
        'Search the hardware ID at the PC maker''s site to find the driver.'
    )
    Parameters  = @(
        @{ Name = 'Show'; Prompt = 'Show'; Default = 'Problems'
           Values = @(@('Problems', 'Parts with a problem'), @('NoDriver', 'Parts with no driver'), @('Off', 'Parts turned off'), @('NoData', 'Devices with no driver data'), @('All', 'All devices')) }
    )
    DataSets    = @(
        @{
            Name  = 'Devices'
            Query = 'DriverProblems\Devices.sql'
            Show  = 'Tiles'
            Tiles = @(
                @{ Name = 'Devices'; Expr = 'Sum(Fields!IsDevice.Value, "Devices")'; Caption = 'Devices'; Drill = @{ Self = @{ Show = 'All' } } }
                @{ Name = 'WithProblem'; Expr = 'Sum(Fields!IsProblemDevice.Value, "Devices")'; Caption = 'Devices with a problem'; Target = 0; Amber = 25; LowerIsBetter = $true; Drill = @{ Self = @{ Show = 'Problems' } } }
                @{ Name = 'NoDriver'; Expr = 'Sum(Fields!IsNoDriver.Value, "Devices")'; Caption = 'Parts with no driver'; Target = 0; Amber = 25; LowerIsBetter = $true; Drill = @{ Self = @{ Show = 'NoDriver' } } }
                @{ Name = 'Disabled'; Expr = 'Sum(Fields!IsDisabled.Value, "Devices")'; Caption = 'Parts turned off'; Drill = @{ Self = @{ Show = 'Off' } } }
                @{ Name = 'NoData'; Expr = 'Sum(Fields!IsNoData.Value, "Devices")'; Caption = 'Devices with no driver data'; Drill = @{ Self = @{ Show = 'NoData' } } }
            )
        }
        @{
            Name      = 'ByPart'
            Source    = 'Devices'
            Show      = 'Grouped'
            Heading   = 'By hardware'
            Filter    = '=Fields!IsProblem.Value'
            EmptyText = 'No device in this collection reports a part with a problem.'
            Pick      = $true
            Groups    = @(
                @{ Field = 'HardwareId'; Label = '=First(Fields!PartName.Value) & "  " & Fields!HardwareId.Value'; Sort = '=CountDistinct(Fields!Device.Value)'; Descending = $true }
                @{ Field = 'Model'; Sort = '=CountDistinct(Fields!Device.Value)'; Descending = $true }
            )
            Details   = $false
            Columns   = @(
                @{ Field = 'HardwareId'; Header = 'Part and hardware ID / device model'; Width = 4.2 }
                @{ Field = 'Device'; Header = 'Devices'; Agg = 'Distinct'; Format = 'N0'; Width = 0.75; Set = @{ Show = 'Problems' } }
                @{ Field = 'Problem'; Header = 'Problem'; Agg = 'One'; Width = 2.2 }
                @{ Field = 'Fix'; Header = 'What to try'; Agg = 'One'; Width = 2.6 }
            )
        }
        @{
            Name      = 'List'
            List      = $true
            Source    = 'Devices'
            Heading   = 'Devices'
            Filter    = '=IIf(Parameters!Show.Value = "Problems", Fields!IsProblem.Value, IIf(Parameters!Show.Value = "NoDriver", Fields!IsNoDriver.Value, IIf(Parameters!Show.Value = "Off", Fields!IsDisabled.Value, IIf(Parameters!Show.Value = "NoData", Fields!IsNoData.Value, 1))))'
            EmptyText = 'No parts to show for this choice.'
            Picked    = 'ByPart'
            Per       = @{ Field = 'Device'; Rows = 'parts'; Of = 'devices' }
            Columns   = @(
                @{ Field = 'Device'; Header = 'Device'; Width = 1.1
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Field = 'Model'; Header = 'Model'; Width = 1.3 }
                @{ Field = 'PartName'; Header = 'Part'; Width = 1.5 }
                @{ Field = 'HardwareId'; Header = 'Hardware ID'; Width = 1.65 }
                @{ Field = 'Problem'; Header = 'Problem'; Width = 1.45; Tone = @{ Bad = 'Can''t start', 'No driver installed', 'Stopped*' } }
                @{ Field = 'Fix'; Header = 'What to try'; Width = 1.75 }
                @{ Field = 'TopUser'; Header = 'Top user'; Width = 1.25; User = $true }
            )
            ExtraFields = @('Code', 'InventoryAt')
        }
    )
}
