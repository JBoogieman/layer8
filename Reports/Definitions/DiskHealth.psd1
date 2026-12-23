# Disk health: failing and spinning disks across a collection. Build-Layer8Reports.ps1 turns this into Rdl\Disk health.rdl.
@{
    Name        = 'Disk health'
    Description = 'Which internal disks Windows says are failing or in trouble, and which devices still run on spinning disks, with the disk''s model and serial number for the warranty claim. It is Windows'' own answer from hardware inventory: it says a disk has trouble now, it doesn''t predict. Click a device name for its one-pager.'
    Parameters  = @(
        @{ Name = 'Show'; Prompt = 'Show'; Default = 'Trouble'
           Values = @(@('Trouble', 'Failing or warning'), @('Spinning', 'Spinning disks'), @('All', 'All disks')) }
    )
    DataSets    = @(
        @{
            Name  = 'Devices'
            Query = 'DiskHealth\Devices.sql'
            Show  = 'Tiles'
            Tiles = @(
                @{ Name = 'Devices'; Expr = 'Sum(Fields!IsDevice.Value, "Devices")'; Caption = 'Devices' }
                @{ Name = 'Failing'; Expr = 'Sum(Fields!IsFailing.Value, "Devices")'; Caption = 'Failing disks'; Target = 0; Amber = 1; LowerIsBetter = $true }
                @{ Name = 'Warning'; Expr = 'Sum(Fields!IsWarning.Value, "Devices")'; Caption = 'Disks with a warning'; Target = 0; Amber = 5; LowerIsBetter = $true }
                @{ Name = 'Spinning'; Expr = 'Sum(Fields!IsSpinning.Value, "Devices")'; Caption = 'Spinning disks' }
                @{ Name = 'NoData'; Expr = 'Sum(Fields!IsNoData.Value, "Devices")'; Caption = 'Devices with no disk data' }
            )
        }
        @{
            Name      = 'List'
            Source    = 'Devices'
            Heading   = 'Disks'
            Note      = 'Back up a failing disk''s device first, then replace the disk. USB sticks and SD cards aren''t counted.'
            Filter    = '=IIf(Parameters!Show.Value = "Trouble", Fields!IsFailing.Value + Fields!IsWarning.Value, IIf(Parameters!Show.Value = "Spinning", Fields!IsSpinning.Value, Fields!HasDisk.Value))'
            EmptyText = 'No disks to show for this choice. Windows reports every internal disk in this collection as healthy, or there is no disk data yet (see the tiles).'
            Columns   = @(
                @{ Field = 'Device'; Header = 'Device'; Width = 1.25
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Field = 'Health'; Header = 'Health'; Width = 0.65 }
                @{ Field = 'DiskModel'; Header = 'Disk'; Width = 1.95 }
                @{ Field = 'SerialNumber'; Header = 'Serial number'; Width = 1.35 }
                @{ Field = 'SizeGB'; Header = 'Size GB'; Format = 'N0'; Width = 0.55 }
                @{ Field = 'DiskType'; Header = 'Type'; Width = 0.65 }
                @{ Field = 'Connection'; Header = 'Connection'; Width = 0.75 }
                @{ Field = 'Model'; Header = 'Device model'; Width = 1.35 }
                @{ Field = 'TopUser'; Header = 'Top user'; Width = 1.25 }
            )
            ExtraFields = @('InventoryAt')
        }
        @{
            Name      = 'ByDisk'
            Source    = 'Devices'
            Show      = 'Grouped'
            Heading   = 'By disk model'
            Note      = 'One disk model or firmware with more trouble than the rest is worth a call to the maker.'
            Filter    = '=Fields!HasDisk.Value'
            EmptyText = 'No device in this collection has sent disk data.'
            Groups    = @(
                @{ Field = 'DiskModel'; Sort = '=Sum(Fields!IsFailing.Value) * 100000 + Sum(Fields!IsWarning.Value) * 1000 + CountRows()'; Descending = $true }
                @{ Field = 'Firmware'; Sort = '=Sum(Fields!IsFailing.Value) * 100000 + Sum(Fields!IsWarning.Value) * 1000 + CountRows()'; Descending = $true }
            )
            Details   = $false
            Columns   = @(
                @{ Field = 'DiskModel'; Header = 'Disk / firmware'; Width = 2.8 }
                @{ Key = 'Count'; Header = 'Disks'; Agg = 'Count'; Format = 'N0'; Width = 0.7 }
                @{ Field = 'IsFailing'; Header = 'Failing'; Agg = 'Sum'; Format = 'N0'; Width = 0.7 }
                @{ Field = 'IsWarning'; Header = 'Warning'; Agg = 'Sum'; Format = 'N0'; Width = 0.7 }
                @{ Field = 'DiskType'; Header = 'Type'; Agg = 'First'; Width = 0.9 }
                @{ Field = 'SizeGB'; Header = 'Largest GB'; Agg = 'Max'; Format = 'N0'; Width = 0.9 }
            )
        }
    )
}
