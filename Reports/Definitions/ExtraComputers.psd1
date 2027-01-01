# Extra computers: people with more than one, and which they don't use. Build-Layer8Reports.ps1 turns this into Rdl\Extra computers.rdl.
@{
    Name        = 'Extra computers'
    Description = 'People who are the primary user of more than one computer, and the ones they haven''t signed in to lately.'
    Help        = @(
        'Main: the computer they signed in to last. Not used: no sign-in by them for the days you pick. No sign-in data: the device''s sign-in record is missing or too short to tell.'
        'Only computers in the collection count, so pick a wide one. Their last sign-in is the device''s own time.'
        'Ask before taking one back: a shared or test machine can look unused.'
    )
    Parameters  = @(
        @{ Name = 'Days'; Prompt = 'Not used means'; Default = '30'
           Values = @(@('14', 'No sign-in for 14 days'), @('30', 'No sign-in for 30 days'), @('60', 'No sign-in for 60 days'), @('90', 'No sign-in for 90 days')) }
        @{ Name = 'Virtual'; Prompt = 'Virtual machines'; Default = 'No'
           Values = @(@('No', 'Leave out'), @('Yes', 'Count them too')) }
        @{ Name = 'Show'; Prompt = 'Show'; Default = 'Idle'
           Values = @(@('Idle', 'People with one they don''t use'), @('Extra', 'Extra computers only'), @('IdleOnly', 'Computers not used only'), @('All', 'Everyone with more than one')) }
    )
    DataSets    = @(
        @{
            Name  = 'Devices'
            Query = 'ExtraComputers\Devices.sql'
            Show  = 'Tiles'
            Tiles = @(
                @{ Name = 'People';  Expr = 'CountDistinct(Fields!UserName.Value, "Devices")'; Caption = 'People with more than one computer'; Drill = @{ Self = @{ Show = 'All' } } }
                @{ Name = 'Extra';   Expr = 'Sum(Fields!IsExtra.Value, "Devices")'; Caption = 'Extra computers'; Drill = @{ Self = @{ Show = 'Extra' } } }
                @{ Name = 'Idle';    Expr = 'Sum(Fields!IsIdle.Value, "Devices")'; Caption = 'Of those, not used'; Target = 0; Amber = 25; LowerIsBetter = $true; Drill = @{ Self = @{ Show = 'IdleOnly' } } }
            )
        }
        @{
            Name      = 'ByPerson'
            Source    = 'Devices'
            Show      = 'Grouped'
            Heading   = 'People and their computers'
            Filter    = '=IIf(Parameters!Show.Value = "Idle", IIf(Fields!UserIdle.Value > 0, 1, 0), IIf(Parameters!Show.Value = "Extra", Fields!IsExtra.Value, IIf(Parameters!Show.Value = "IdleOnly", Fields!IsIdle.Value, 1)))'
            EmptyText = 'Nobody in this collection has a computer that fits.'
            Count     = $true
            Groups    = @(@{ Field = 'UserName'; Sort = '=Max(Fields!UserIdle.Value) * 1000 + Max(Fields!Computers.Value)'; Descending = $true })
            DetailSort = '=Fields!Place.Value'
            Per       = @{ Field = 'UserName'; Rows = 'computers'; Of = 'people'; Link = 'of' }
            Columns   = @(
                @{ Field = 'Device'; Header = 'Person / computer'; Width = 2.0
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Key = 'Count';       Header = 'Computers';     Format = 'N0'; Agg = 'Count'; Detail = ''; Width = 0.95 }
                @{ Field = 'IsIdle';    Header = 'Not used';      Format = 'N0'; Agg = 'Sum'; Detail = ''; Width = 0.7 }
                @{ Field = 'Status';    Header = 'Status';        Width = 1.0; Tone = @{ Warn = 'Not used' } }
                @{ Field = 'LastUse';   Header = 'Their last sign-in'; Format = 'd'; Agg = 'Max'; Width = 1.3; Hover = 'g' }
                @{ Field = 'LastActive'; Header = 'Device last active'; Format = 'd'; Width = 0.9; Hover = 'g' }
                @{ Field = 'Model';     Header = 'Model';         Width = 1.8 }
                @{ Field = 'Serial';    Header = 'Serial';        Width = 1.1 }
            )
        }
        @{
            Name      = 'List'
            List      = 'Click'
            Source    = 'Devices'
            Heading   = 'Computers'
            Filter    = '=IIf(Parameters!Show.Value = "Idle", IIf(Fields!UserIdle.Value > 0, 1, 0), IIf(Parameters!Show.Value = "Extra", Fields!IsExtra.Value, IIf(Parameters!Show.Value = "IdleOnly", Fields!IsIdle.Value, 1)))'
            EmptyText = 'Nobody in this collection has a computer that fits.'
            Per       = @{ Field = 'UserName'; Rows = 'computers'; Of = 'people'; Link = 'of' }
            Columns   = @(
                @{ Field = 'UserName';  Header = 'Person';        Width = 1.5; User = $true }
                @{ Field = 'Device'; Header = 'Computer'; Width = 1.35
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Field = 'Status';    Header = 'Status';        Width = 1.0; Tone = @{ Warn = 'Not used' } }
                @{ Field = 'LastUse';   Header = 'Their last sign-in'; Format = 'd'; Width = 1.0; Hover = 'g' }
                @{ Field = 'LastActive'; Header = 'Device last active'; Format = 'd'; Width = 0.95; Hover = 'g' }
                @{ Field = 'Model';     Header = 'Model';         Width = 1.9 }
                @{ Field = 'Serial';    Header = 'Serial';        Width = 1.2 }
                @{ Field = 'Computers'; Header = 'Computers they have'; Format = 'N0'; Width = 1.0 }
            )
        }
    )
}
