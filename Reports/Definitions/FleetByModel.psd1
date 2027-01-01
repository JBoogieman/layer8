# Fleet by model: ported from layer8-reports. Build-Layer8Reports.ps1 turns this into Rdl\Fleet by model.rdl.
@{
    Name        = 'Fleet by model'
    Description = 'How many devices of each model are in use, unused or not seen, with their Windows release, memory, disk and BIOS.'
    Help        = @(
        'In use: someone signed in at it recently. Unused: it checks in with the site, but nobody signed in (the ones to reclaim). Not seen: no recent contact.'
        'Unknown: no sign-in data from it.'
    )
    Parameters  = @(
        @{ Name = 'IdleDays'; Prompt = 'Recent means the last'; Default = '30'
           Values = @(@('7', '7 days'), @('14', '14 days'), @('30', '30 days'), @('60', '60 days'), @('90', '90 days')) }
        @{ Name = 'Show'; Prompt = 'Show'; Default = 'All'
           Values = @(@('All', 'All devices'), @('InUse', 'In use'), @('Unused', 'Unused (to reclaim)'), @('NotSeen', 'Not seen'), @('Unknown', 'No sign-in data')) }
    )
    DataSets    = @(
        @{
            Name      = 'Devices'
            Query     = 'FleetByModel\Devices.sql'
            Show      = 'Grouped'
            Heading   = 'By model'
            EmptyText = 'No devices with a ConfigMgr client in this collection.'
            Filter    = '=IIf(Parameters!Show.Value = "InUse", Fields!IsInUse.Value, IIf(Parameters!Show.Value = "Unused", Fields!IsUnused.Value, IIf(Parameters!Show.Value = "NotSeen", Fields!IsNotSeen.Value, IIf(Parameters!Show.Value = "Unknown", 1 - Fields!IsInUse.Value - Fields!IsUnused.Value - Fields!IsNotSeen.Value, 1))))'
            Tiles     = @(
                @{ Name = 'Devices';  Expr = 'CountRows("Devices")'; Caption = 'Devices'; Drill = @{ Self = @{ Show = 'All' } } }
                @{ Name = 'InUse';    Expr = 'Sum(Fields!IsInUse.Value, "Devices")'; Caption = 'In use'; Drill = @{ Self = @{ Show = 'InUse' } } }
                @{ Name = 'Unused';   Expr = 'Sum(Fields!IsUnused.Value, "Devices")'; Caption = 'Unused (to reclaim)'; Drill = @{ Self = @{ Show = 'Unused' } } }
                @{ Name = 'NotSeen';  Expr = 'Sum(Fields!IsNotSeen.Value, "Devices")'; Caption = 'Not seen'; Drill = @{ Self = @{ Show = 'NotSeen' } } }
                @{ Name = 'Unknown';  Expr = 'CountRows("Devices") - Sum(Fields!IsInUse.Value, "Devices") - Sum(Fields!IsUnused.Value, "Devices") - Sum(Fields!IsNotSeen.Value, "Devices")'; Caption = 'No sign-in data'; Drill = @{ Self = @{ Show = 'Unknown' } } }
            )
            Pick      = $true
            Groups    = @(
                @{ Field = 'Family' }
                @{ Field = 'Generation'; Label = '=Fields!Model.Value' }
            )
            DetailSort = '=Fields!Device.Value'
            Total     = $true
            Columns   = @(
                @{ Field = 'Device'; Header = 'Family / model / device'; Width = 2.0
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Key = 'Count';      Header = 'Devices'; Agg = 'Count'; Detail = '=""'; Format = 'N0'; Width = 0.75; Set = @{ Show = 'All' } }
                @{ Key = 'InUse';      Header = 'In use';  Agg = '=Sum(Fields!IsInUse.Value)'; Detail = '=IIf(Fields!Status.Value = "In use", "Yes", "")'; Width = 0.6; Set = @{ Show = 'InUse' }; Format = 'N0' }
                @{ Key = 'Unused';     Header = 'Unused';  Agg = '=Sum(Fields!IsUnused.Value)'; Detail = '=IIf(Fields!Status.Value = "Unused", "Yes", "")'; Width = 0.75; Set = @{ Show = 'Unused' }; Format = 'N0' }
                @{ Key = 'NotSeen';    Header = 'Not seen'; Agg = '=Sum(Fields!IsNotSeen.Value)'; Detail = '=IIf(Fields!Status.Value = "Not seen", "Yes", "")'; Width = 0.65; Set = @{ Show = 'NotSeen' }; Format = 'N0' }
                @{ Field = 'Windows';  Header = 'Windows';  Agg = 'One'; Width = 1.2 }
                @{ Field = 'RamGB';    Header = 'RAM GB';   Agg = '=IIf(Min(Fields!RamGB.Value) = Max(Fields!RamGB.Value), CStr(Min(Fields!RamGB.Value)), Min(Fields!RamGB.Value) & "-" & Max(Fields!RamGB.Value))'; Width = 0.65; SortBy = '=Max(Fields!RamGB.Value)' }
                @{ Field = 'CFreeGB';  Header = 'C: free GB'; Agg = '=IIf(IsNothing(Min(Fields!CFreeGB.Value)), Nothing, "min " & Format(Min(Fields!CFreeGB.Value), "0.0"))'; Format = '0.0'; Width = 0.8; SortBy = '=Min(Fields!CFreeGB.Value)' }
                @{ Field = 'BiosVersion'; Header = 'BIOS'; Agg = 'One'; Width = 0.9 }
                @{ Field = 'LastSignIn'; Header = 'Last sign-in'; Agg = 'Max'; Format = 'd'; Width = 0.8 }
                @{ Field = 'TopUser';  Header = 'Top user'; Width = 0.9; User = $true }
            )
            ExtraFields = @('Status', 'Serial', 'Manufacturer', 'LastActive', 'Virtual', 'IdleDaysUsed')
        }
        @{
            Name      = 'List'
            List      = 'Click'
            Source    = 'Devices'
            Heading   = 'Devices'
            Filter    = '=IIf(Parameters!Show.Value = "InUse", Fields!IsInUse.Value, IIf(Parameters!Show.Value = "Unused", Fields!IsUnused.Value, IIf(Parameters!Show.Value = "NotSeen", Fields!IsNotSeen.Value, IIf(Parameters!Show.Value = "Unknown", 1 - Fields!IsInUse.Value - Fields!IsUnused.Value - Fields!IsNotSeen.Value, 1))))'
            EmptyText = 'None.'
            Picked    = 'Devices'
            Columns   = @(
                @{ Field = 'Device'; Header = 'Device'; Width = 1.3
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Field = 'Model';      Header = 'Model';     Width = 1.9 }
                @{ Field = 'Status';     Header = 'Status';    Width = 1.0; Tone = @{ Warn = 'Unused' } }
                @{ Field = 'Windows';    Header = 'Windows';   Width = 1.3 }
                @{ Field = 'RamGB';      Header = 'RAM GB';    Format = 'N0'; Width = 0.65 }
                @{ Field = 'CFreeGB';    Header = 'C: free GB'; Format = '0.0'; Width = 0.75 }
                @{ Field = 'BiosVersion'; Header = 'BIOS';     Width = 1.0 }
                @{ Field = 'LastSignIn'; Header = 'Last sign-in'; Format = 'd'; Width = 0.85 }
                @{ Field = 'TopUser';    Header = 'Top user';  Width = 1.25; User = $true }
            )
        }
    )
}
