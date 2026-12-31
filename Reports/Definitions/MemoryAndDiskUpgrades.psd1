# Memory and disk upgrades: devices a cheap part would speed up. Build-Layer8Reports.ps1 turns this into Rdl\Memory and disk upgrades.rdl.
@{
    Name        = 'Memory and disk upgrades'
    Description = 'Devices a cheap part would speed up instead of a replacement: too little memory, or only a spinning disk.'
    Help        = @(
        'Inventory doesn''t say whether a slot is free or the memory is soldered on, so check the model before buying.'
        'Virtual machines are left out.'
    )
    Parameters  = @(
        @{ Name = 'MinRam'; Prompt = 'Needs memory below'; Default = '16'
           Values = @(@('8', '8 GB'), @('16', '16 GB'), @('32', '32 GB')) }
        @{ Name = 'Show'; Prompt = 'Show'; Default = 'Any'
           Values = @(@('Any', 'Any upgrade'), @('Memory', 'Needs memory'), @('Ssd', 'Needs an SSD'), @('Both', 'Needs both'), @('NoData', 'No data'), @('All', 'All devices')) }
    )
    DataSets    = @(
        @{
            Name  = 'Devices'
            Query = 'MemoryAndDiskUpgrades\Devices.sql'
            Show  = 'Tiles'
            Tiles = @(
                @{ Name = 'Devices'; Expr = 'CountRows("Devices")'; Caption = 'Physical devices'; Drill = @{ Self = @{ Show = 'All' } } }
                @{ Name = 'Upgrade'; Expr = 'Sum(Fields!NeedsUpgrade.Value, "Devices")'; Caption = 'Would gain from an upgrade'; Drill = @{ Self = @{ Show = 'Any' } } }
                @{ Name = 'Memory'; Expr = 'Sum(Fields!NeedsMemory.Value, "Devices")'; Caption = 'Need memory'; Drill = @{ Self = @{ Show = 'Memory' } } }
                @{ Name = 'Ssd'; Expr = 'Sum(Fields!NeedsSsd.Value, "Devices")'; Caption = 'Need an SSD'; Target = 0; Amber = 10; LowerIsBetter = $true; Drill = @{ Self = @{ Show = 'Ssd' } } }
                @{ Name = 'Both'; Expr = 'Sum(Fields!NeedsBoth.Value, "Devices")'; Caption = 'Need both'; Drill = @{ Self = @{ Show = 'Both' } } }
                @{ Name = 'NoData'; Expr = 'Sum(Fields!IsNoData.Value, "Devices")'; Caption = 'No data'; Drill = @{ Self = @{ Show = 'NoData' } } }
            )
        }
        @{
            Name      = 'ByModel'
            Source    = 'Devices'
            Show      = 'Grouped'
            Heading   = 'What to buy, by model'
            Filter    = '=Fields!NeedsUpgrade.Value'
            EmptyText = 'No device in this collection needs memory or an SSD.'
            Pick      = $true
            Groups    = @(
                @{ Field = 'Model'; Sort = '=CountRows()'; Descending = $true }
                @{ Field = 'Fitted'; Label = '=IIf(IsNothing(Fields!Fitted.Value), "Memory not reported", Fields!Fitted.Value & " fitted")' }
            )
            Details   = $false
            Columns   = @(
                @{ Field = 'Model'; Header = 'Model / memory fitted'; Width = 3.2 }
                @{ Key = 'Count'; Header = 'Devices'; Agg = 'Count'; Format = 'N0'; Width = 0.8; Set = @{ Show = 'Any' } }
                @{ Field = 'NeedsMemory'; Header = 'Need memory'; Agg = 'Sum'; Format = 'N0'; Width = 1.0; Set = @{ Show = 'Memory' } }
                @{ Field = 'NeedsSsd'; Header = 'Need an SSD'; Agg = 'Sum'; Format = 'N0'; Width = 1.0; Set = @{ Show = 'Ssd' } }
                @{ Field = 'MemorySpeed'; Header = 'Fastest stick, MT/s'; Agg = 'Max'; Format = '0'; Width = 1.3 }
            )
        }
        @{
            Name      = 'List'
            List      = $true
            Source    = 'Devices'
            Heading   = 'Devices'
            Filter    = '=IIf(Parameters!Show.Value = "Any", Fields!NeedsUpgrade.Value, IIf(Parameters!Show.Value = "Memory", Fields!NeedsMemory.Value, IIf(Parameters!Show.Value = "Ssd", Fields!NeedsSsd.Value, IIf(Parameters!Show.Value = "Both", Fields!NeedsBoth.Value, IIf(Parameters!Show.Value = "NoData", Fields!IsNoData.Value, 1)))))'
            EmptyText = 'No devices to show for this choice.'
            Picked    = 'ByModel'
            Columns   = @(
                @{ Field = 'Device'; Header = 'Device'; Width = 1.2
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Field = 'Upgrade'; Header = 'Upgrade'; Width = 1.15 }
                @{ Field = 'MemoryGB'; Header = 'Memory GB'; Format = '0'; Width = 0.8 }
                @{ Field = 'Fitted'; Header = 'Fitted'; Width = 1.3 }
                @{ Field = 'Disks'; Header = 'Disks'; Width = 1.1 }
                @{ Field = 'DiskGB'; Header = 'Disk GB'; Format = 'N0'; Width = 0.65 }
                @{ Field = 'Model'; Header = 'Model'; Width = 1.7 }
                @{ Field = 'InventoryAt'; Header = 'Inventory'; Format = 'd'; Width = 0.9; Hover = 'g' }
                @{ Field = 'TopUser'; Header = 'Top user'; Width = 1.2; User = $true }
            )
        }
    )
}
