# Hardware changes: memory and disks that changed between inventories. Build-Layer8Reports.ps1 turns this into Rdl\Hardware changes.rdl.
@{
    Name        = 'Hardware changes'
    Description = 'Memory that went missing or was added, and disks that were removed, added or replaced, found by comparing hardware inventory with its own history. The site keeps that history for 90 days by default. The date is when inventory noticed, not when it happened. Click a device name for its one-pager.'
    Parameters  = @(
        @{ Name = 'Days'; Prompt = 'In the last'; Default = '90'
           Values = @(@('7', '7 days'), @('30', '30 days'), @('90', '90 days'), @('365', 'All history kept')) }
        @{ Name = 'Show'; Prompt = 'Show'; Default = 'Changes'
           Values = @(@('Changes', 'All changes'), @('Lost', 'Less memory or a disk removed')) }
    )
    DataSets    = @(
        @{
            Name  = 'Devices'
            Query = 'HardwareChanges\Devices.sql'
            Show  = 'Tiles'
            Tiles = @(
                @{ Name = 'Devices'; Expr = 'Sum(Fields!IsDevice.Value, "Devices")'; Caption = 'Devices' }
                @{ Name = 'Less'; Expr = 'Sum(Fields!IsLess.Value, "Devices")'; Caption = 'Lost memory'; Target = 0; Amber = 1; LowerIsBetter = $true }
                @{ Name = 'More'; Expr = 'Sum(Fields!IsMore.Value, "Devices")'; Caption = 'Gained memory' }
                @{ Name = 'Replaced'; Expr = 'Sum(Fields!IsReplaced.Value, "Devices")'; Caption = 'Disk replaced' }
                @{ Name = 'AddedRemoved'; Expr = 'Sum(Fields!IsAddedOrRemoved.Value, "Devices")'; Caption = 'Disk added or removed' }
            )
        }
        @{
            Name      = 'List'
            Source    = 'Devices'
            Heading   = 'Changes'
            Note      = 'Virtual machines change memory often, that is normal. A disk that was removed shows the last time inventory still had it.'
            Filter    = '=IIf(Parameters!Show.Value = "Lost", IIf(Fields!Change.Value = "Less memory" Or Fields!Change.Value = "Disk removed", 1, 0), Fields!IsChange.Value)'
            EmptyText = 'No memory or disk changes seen in this window.'
            Columns   = @(
                @{ Field = 'Device'; Header = 'Device'; Width = 1.25
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Field = 'Change'; Header = 'Change'; Width = 0.95 }
                @{ Field = 'SeenAt'; Header = 'Noticed'; Format = 'g'; Width = 1.05 }
                @{ Field = 'Before'; Header = 'Before'; Width = 2.2 }
                @{ Field = 'Now'; Header = 'Now'; Width = 2.2 }
                @{ Field = 'Model'; Header = 'Model'; Width = 1.25 }
                @{ Field = 'TopUser'; Header = 'Top user'; Width = 1.05 }
            )
            ExtraFields = @('Part')
        }
    )
}
