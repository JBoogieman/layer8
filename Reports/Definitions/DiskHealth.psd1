# Disk health: failing and spinning disks across a collection. Build-Layer8Reports.ps1 turns this into Rdl\Disk health.rdl.
@{
    Name        = 'Disk health'
    Description = 'Internal disks that Windows says are failing or in trouble, and devices still on spinning disks.'
    Help        = @(
        'It is Windows'' own answer from hardware inventory: it says a disk has trouble now, it doesn''t predict.'
        'Back up a failing disk''s device first, then replace the disk. The disk''s model and serial number are there for the warranty claim.'
        'USB sticks and SD cards aren''t counted.'
    )
    Parameters  = @(
        @{ Name = 'Show'; Prompt = 'Show'; Default = 'Trouble'
           Values = @(@('Trouble', 'Failing or warning'), @('Failing', 'Failing'), @('Warning', 'Warning'), @('Spinning', 'Spinning disks'), @('NoData', 'Devices with no disk data'), @('All', 'All devices and disks')) }
    )
    DataSets    = @(
        @{
            Name  = 'Devices'
            Query = 'DiskHealth\Devices.sql'
            Show  = 'Tiles'
            Tiles = @(
                @{ Name = 'Devices'; Expr = 'Sum(Fields!IsDevice.Value, "Devices")'; Caption = 'Devices'; Drill = @{ Self = @{ Show = 'All' } } }
                @{ Name = 'Failing'; Expr = 'Sum(Fields!IsFailing.Value, "Devices")'; Caption = 'Failing disks'; Target = 0; Amber = 1; LowerIsBetter = $true; Drill = @{ Self = @{ Show = 'Failing' } } }
                @{ Name = 'Warning'; Expr = 'Sum(Fields!IsWarning.Value, "Devices")'; Caption = 'Disks with a warning'; Target = 0; Amber = 5; LowerIsBetter = $true; Drill = @{ Self = @{ Show = 'Warning' } } }
                @{ Name = 'Spinning'; Expr = 'Sum(Fields!IsSpinning.Value, "Devices")'; Caption = 'Spinning disks'; Drill = @{ Self = @{ Show = 'Spinning' } } }
                @{ Name = 'NoData'; Expr = 'Sum(Fields!IsNoData.Value, "Devices")'; Caption = 'Devices with no disk data'; Drill = @{ Self = @{ Show = 'NoData' } } }
            )
        }
        @{
            Name      = 'List'
            List      = $true
            Source    = 'Devices'
            Heading   = 'Disks'
            Filter    = '=IIf(Parameters!Show.Value = "Trouble", Fields!IsFailing.Value + Fields!IsWarning.Value, IIf(Parameters!Show.Value = "Failing", Fields!IsFailing.Value, IIf(Parameters!Show.Value = "Warning", Fields!IsWarning.Value, IIf(Parameters!Show.Value = "Spinning", Fields!IsSpinning.Value, IIf(Parameters!Show.Value = "NoData", Fields!IsNoData.Value, 1)))))'
            EmptyText = 'No disks to show for this choice. Windows reports every internal disk in this collection as healthy, or there is no disk data yet (see the tiles).'
            Picked    = 'ByDisk'
            Per       = @{ Field = 'Device'; Rows = 'disks'; Of = 'devices' }
            Columns   = @(
                @{ Field = 'Device'; Header = 'Device'; Width = 1.25
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Field = 'Health'; Header = 'Health'; Width = 0.7; Tone = @{ Bad = 'Failing'; Warn = 'Warning'; Good = 'Healthy' } }
                @{ Field = 'DiskModel'; Header = 'Disk'; Width = 2.15 }
                @{ Field = 'SerialNumber'; Header = 'Serial number'; Width = 1.25 }
                @{ Field = 'SizeGB'; Header = 'Size GB'; Format = 'N0'; Width = 0.55 }
                @{ Field = 'DiskType'; Header = 'Type'; Width = 0.65 }
                @{ Field = 'Connection'; Header = 'Connection'; Width = 0.95 }
                @{ Field = 'Model'; Header = 'Device model'; Width = 1.35 }
                @{ Field = 'TopUser'; Header = 'Top user'; Width = 1.15; User = $true }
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
            Pick      = $true
            Groups    = @(
                @{ Field = 'DiskModel'; Sort = '=Sum(Fields!IsFailing.Value) * 100000 + Sum(Fields!IsWarning.Value) * 1000 + CountRows()'; Descending = $true }
                @{ Field = 'Firmware'; Sort = '=Sum(Fields!IsFailing.Value) * 100000 + Sum(Fields!IsWarning.Value) * 1000 + CountRows()'; Descending = $true }
            )
            Details   = $false
            Columns   = @(
                @{ Field = 'DiskModel'; Header = 'Disk / firmware'; Width = 2.8 }
                @{ Key = 'Count'; Header = 'Disks'; Agg = 'Count'; Format = 'N0'; Width = 0.7; Set = @{ Show = 'All' } }
                @{ Field = 'IsFailing'; Header = 'Failing'; Agg = 'Sum'; Format = 'N0'; Width = 0.7; Set = @{ Show = 'Failing' } }
                @{ Field = 'IsWarning'; Header = 'Warning'; Agg = 'Sum'; Format = 'N0'; Width = 0.7; Set = @{ Show = 'Warning' } }
                @{ Field = 'DiskType'; Header = 'Type'; Agg = 'First'; Width = 0.9 }
                @{ Field = 'SizeGB'; Header = 'Largest GB'; Agg = 'Max'; Format = 'N0'; Width = 0.9 }
            )
        }
    )
}
