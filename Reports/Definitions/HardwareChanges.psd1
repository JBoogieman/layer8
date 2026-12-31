# Hardware changes: memory and disks that changed between inventories. Build-Layer8Reports.ps1 turns this into Rdl\Hardware changes.rdl.
@{
    Name        = 'Hardware changes'
    Description = 'Memory that went missing or was added, and disks that were removed, added or replaced.'
    Help        = @(
        'It compares hardware inventory with its own history, which the site keeps for 90 days by default.'
        'Noticed is when inventory saw the change, not when it happened. A disk that was removed shows the last time inventory still had it.'
        'Virtual machines change memory often, that is normal.'
    )
    Parameters  = @(
        @{ Name = 'Days'; Prompt = 'In the last'; Default = '90'
           Values = @(@('7', '7 days'), @('30', '30 days'), @('90', '90 days'), @('365', 'All history kept')) }
        @{ Name = 'Show'; Prompt = 'Show'; Default = 'Changes'
           Values = @(@('Changes', 'All changes'), @('Lost', 'Less memory or a disk removed'), @('Less', 'Less memory'), @('More', 'More memory'), @('Replaced', 'Disk replaced'), @('AddedRemoved', 'Disk added or removed')) }
    )
    DataSets    = @(
        @{
            Name  = 'Devices'
            Query = 'HardwareChanges\Devices.sql'
            Show  = 'Tiles'
            Tiles = @(
                @{ Name = 'Devices'; Expr = 'Sum(Fields!IsDevice.Value, "Devices")'; Caption = 'Devices'; Drill = @{ Report = 'Client health'; Params = @{ Filter = 'All' } } }
                @{ Name = 'Less'; Expr = 'Sum(Fields!IsLess.Value, "Devices")'; Caption = 'Lost memory'; Target = 0; Amber = 1; LowerIsBetter = $true; Drill = @{ Self = @{ Show = 'Less' } } }
                @{ Name = 'More'; Expr = 'Sum(Fields!IsMore.Value, "Devices")'; Caption = 'Gained memory'; Drill = @{ Self = @{ Show = 'More' } } }
                @{ Name = 'Replaced'; Expr = 'Sum(Fields!IsReplaced.Value, "Devices")'; Caption = 'Disk replaced'; Drill = @{ Self = @{ Show = 'Replaced' } } }
                @{ Name = 'AddedRemoved'; Expr = 'Sum(Fields!IsAddedOrRemoved.Value, "Devices")'; Caption = 'Disk added or removed'; Drill = @{ Self = @{ Show = 'AddedRemoved' } } }
            )
        }
        @{
            Name      = 'List'
            List      = $true
            Source    = 'Devices'
            Heading   = 'Changes'
            Filter    = '=IIf(Parameters!Show.Value = "Lost", IIf(Fields!Change.Value = "Less memory" Or Fields!Change.Value = "Disk removed", 1, 0), IIf(Parameters!Show.Value = "Less", Fields!IsLess.Value, IIf(Parameters!Show.Value = "More", Fields!IsMore.Value, IIf(Parameters!Show.Value = "Replaced", Fields!IsReplaced.Value, IIf(Parameters!Show.Value = "AddedRemoved", Fields!IsAddedOrRemoved.Value, Fields!IsChange.Value)))))'
            EmptyText = 'No memory or disk changes seen in this window.'
            Per       = @{ Field = 'Device'; Rows = 'changes'; Of = 'devices' }
            Columns   = @(
                @{ Field = 'Device'; Header = 'Device'; Width = 1.25
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Field = 'Change'; Header = 'Change'; Width = 0.95; Tone = @{ Warn = 'Less memory', 'Disk removed' } }
                @{ Field = 'SeenAt'; Header = 'Noticed'; Format = 'd'; Width = 0.9; Hover = 'g' }
                @{ Field = 'Before'; Header = 'Before'; Width = 2.2 }
                @{ Field = 'Now'; Header = 'Now'; Width = 2.2 }
                @{ Field = 'Model'; Header = 'Model'; Width = 1.25 }
                @{ Field = 'TopUser'; Header = 'Top user'; Width = 1.05; User = $true }
            )
            ExtraFields = @('Part')
        }
    )
}
