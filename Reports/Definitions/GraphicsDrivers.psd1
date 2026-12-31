# Graphics drivers: graphics driver versions per card. Build-Layer8Reports.ps1 turns this into Rdl\Graphics drivers.rdl.
@{
    Name        = 'Graphics drivers'
    Description = 'Which graphics driver each card runs, and which devices are behind the newest one seen on the same card.'
    Help        = @(
        'Old graphics drivers are behind many screen, docking and video call problems.'
        'No internet lookup: newest is the newest in this collection, so if every device is behind, they all look current.'
        'PC makers release their own versions, so the newest seen on one model may not be offered for another.'
    )
    Parameters  = @(
        @{ Name = 'Show'; Prompt = 'Show'; Default = 'Behind'
           Values = @(@('Behind', 'Behind or no driver'), @('BehindOnly', 'Behind'), @('NoDriver', 'No graphics driver'), @('Old', 'Driver over 2 years old'), @('All', 'All devices and cards')) }
    )
    DataSets    = @(
        @{
            Name  = 'Devices'
            Query = 'GraphicsDrivers\Devices.sql'
            Show  = 'Tiles'
            Tiles = @(
                @{ Name = 'Devices'; Expr = 'Sum(Fields!IsDevice.Value, "Devices")'; Caption = 'Devices'; Drill = @{ Self = @{ Show = 'All' } } }
                @{ Name = 'Newest'; Expr = 'IIf(Sum(Fields!HasCard.Value, "Devices") = 0, Nothing, 1 - Sum(Fields!IsBehind.Value, "Devices") / IIf(Sum(Fields!HasCard.Value, "Devices") = 0, 1, Sum(Fields!HasCard.Value, "Devices")))'; Caption = 'Cards on the newest driver seen'; Format = '0%' }
                @{ Name = 'Behind'; Expr = 'Sum(Fields!IsBehind.Value, "Devices")'; Caption = 'Cards behind'; Drill = @{ Self = @{ Show = 'BehindOnly' } } }
                @{ Name = 'Old'; Expr = 'Sum(Fields!IsOld.Value, "Devices")'; Caption = 'Drivers over 2 years old'; Target = 0; Amber = 50; LowerIsBetter = $true; Drill = @{ Self = @{ Show = 'Old' } } }
                @{ Name = 'Basic'; Expr = 'Sum(Fields!IsBasic.Value, "Devices")'; Caption = 'Devices with no graphics driver'; Target = 0; Amber = 5; LowerIsBetter = $true; Drill = @{ Self = @{ Show = 'NoDriver' } } }
            )
        }
        @{
            Name      = 'ByCard'
            Source    = 'Devices'
            Show      = 'Grouped'
            Heading   = 'By graphics card'
            Filter    = '=Fields!HasCard.Value'
            EmptyText = 'No device in this collection reports a graphics card with its own driver (virtual machines have none).'
            Pick      = $true
            Groups    = @(
                @{ Field = 'Card'; Sort = '=Sum(Fields!IsBehind.Value)'; Descending = $true }
                @{ Field = 'Version'; Sort = '=CountDistinct(Fields!Device.Value)'; Descending = $true }
            )
            Details   = $false
            Columns   = @(
                @{ Field = 'Card'; Header = 'Card / driver version'; Width = 3.4 }
                @{ Field = 'Device'; Header = 'Devices'; Agg = 'Distinct'; Format = 'N0'; Width = 0.8; Set = @{ Show = 'All' } }
                @{ Field = 'IsBehind'; Header = 'Behind'; Agg = 'Sum'; Format = 'N0'; Width = 0.8; Set = @{ Show = 'BehindOnly' } }
                @{ Field = 'DriverDate'; Header = 'Newest driver date'; Agg = 'Max'; Format = 'd'; Width = 1.3 }
                @{ Field = 'NewestVersion'; Header = 'Newest version seen'; Agg = 'First'; Width = 1.6 }
            )
        }
        @{
            Name      = 'List'
            List      = $true
            Source    = 'Devices'
            Heading   = 'Devices'
            Filter    = '=IIf(Parameters!Show.Value = "Behind", Fields!NeedsDriver.Value, IIf(Parameters!Show.Value = "BehindOnly", Fields!IsBehind.Value, IIf(Parameters!Show.Value = "NoDriver", Fields!IsBasic.Value, IIf(Parameters!Show.Value = "Old", Fields!IsOld.Value, 1))))'
            EmptyText = 'No devices to show for this choice.'
            Picked    = 'ByCard'
            Per       = @{ Field = 'Device'; Rows = 'cards'; Of = 'devices' }
            Columns   = @(
                @{ Field = 'Device'; Header = 'Device'; Width = 1.25
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Field = 'Status'; Header = 'Status'; Width = 1.25; Tone = @{ Bad = 'No graphics driver'; Warn = 'Behind'; Good = 'Newest seen' } }
                @{ Field = 'Card'; Header = 'Graphics card'; Width = 1.95 }
                @{ Field = 'Version'; Header = 'Driver'; Width = 1.15 }
                @{ Field = 'DriverDate'; Header = 'Driver date'; Format = 'd'; Width = 0.75 }
                @{ Field = 'NewestVersion'; Header = 'Newest seen'; Width = 1.15 }
                @{ Field = 'Model'; Header = 'Model'; Width = 1.35 }
                @{ Field = 'TopUser'; Header = 'Top user'; Width = 1.15; User = $true }
            )
        }
    )
}
