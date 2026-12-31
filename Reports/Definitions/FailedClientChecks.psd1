# Failed client checks: why ConfigMgr clients are unhealthy. Build-Layer8Reports.ps1 turns this into Rdl\Failed client checks.rdl.
@{
    Name        = 'Failed client checks'
    Description = 'Why clients are unhealthy: which of the client''s own daily checks fail, with the error, and on which devices.'
    Help        = @(
        'Client health says who is failing, this says why.'
        'The site keeps only each client''s latest run, so a check that failed last week and passes now isn''t here.'
    )
    Parameters  = @(
        @{ Name = 'Show'; Prompt = 'Show'; Default = 'Failed'
           Values = @(@('Failed', 'Failed checks'), @('Fixed', 'Checks that fixed themselves'), @('NoResult', 'Devices with no result'), @('All', 'All devices')) }
    )
    DataSets    = @(
        @{
            Name  = 'Devices'
            Query = 'FailedClientChecks\Devices.sql'
            Show  = 'Tiles'
            Tiles = @(
                @{ Name = 'Devices'; Expr = 'Sum(Fields!IsDevice.Value, "Devices")'; Caption = 'Devices'; Drill = @{ Self = @{ Show = 'All' } } }
                @{ Name = 'Passed'; Expr = 'IIf(Sum(Fields!IsDevice.Value, "Devices") = 0, Nothing, Sum(Fields!IsPassed.Value, "Devices") / IIf(Sum(Fields!IsDevice.Value, "Devices") = 0, 1, Sum(Fields!IsDevice.Value, "Devices")))'; Caption = 'Passed every check'; Format = '0%'; Target = 0.95; Amber = 0.8 }
                @{ Name = 'Failed'; Expr = 'Sum(Fields!IsFailedDevice.Value, "Devices")'; Caption = 'Devices failing a check'; Target = 0; Amber = 10; LowerIsBetter = $true; Drill = @{ Self = @{ Show = 'Failed' } } }
                @{ Name = 'Fixed'; Expr = 'Sum(Fields!IsFixedDevice.Value, "Devices")'; Caption = 'Fixed themselves'; Drill = @{ Self = @{ Show = 'Fixed' } } }
                @{ Name = 'NoResult'; Expr = 'Sum(Fields!IsNoResult.Value, "Devices")'; Caption = 'No result yet'; Target = 0; Amber = 25; LowerIsBetter = $true; Drill = @{ Self = @{ Show = 'NoResult' } } }
            )
        }
        @{
            Name      = 'ByCheck'
            Source    = 'Devices'
            Show      = 'Grouped'
            Heading   = 'Checks that fail'
            Filter    = '=Fields!IsFailed.Value'
            EmptyText = 'No device in this collection fails a client check.'
            Pick      = $true
            Groups    = @(
                @{ Field = 'CheckName'; Sort = '=CountDistinct(Fields!Device.Value)'; Descending = $true }
                @{ Field = 'ErrorCode'; Label = '=IIf(IsNothing(Fields!ErrorCode.Value), "No error code", Fields!ErrorCode.Value)' }
            )
            Details   = $false
            Columns   = @(
                @{ Field = 'CheckName'; Header = 'Check / error'; Width = 4.5 }
                @{ Field = 'Device'; Header = 'Devices'; Agg = 'Distinct'; Format = 'N0'; Width = 0.8; Set = @{ Show = 'Failed' } }
                @{ Field = 'Outcome'; Header = 'How it ended'; Agg = 'One'; Width = 2.6 }
            )
        }
        @{
            Name      = 'List'
            List      = $true
            Source    = 'Devices'
            Heading   = 'Devices'
            Filter    = '=IIf(Parameters!Show.Value = "Failed", Fields!IsFailed.Value, IIf(Parameters!Show.Value = "Fixed", Fields!IsFixed.Value, IIf(Parameters!Show.Value = "NoResult", Fields!IsNoResult.Value, 1)))'
            EmptyText = 'No devices to show for this choice.'
            Picked    = 'ByCheck'
            Per       = @{ Field = 'Device'; Rows = 'checks'; Of = 'devices' }
            Columns   = @(
                @{ Field = 'Device'; Header = 'Device'; Width = 1.25
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Field = 'Activity'; Header = 'Client'; Width = 0.75; Tone = @{ Warn = 'Inactive' } }
                @{ Field = 'CheckName'; Header = 'Check'; Width = 2.6 }
                @{ Field = 'Outcome'; Header = 'How it ended'; Width = 1.45; Tone = @{ Bad = 'Failed', 'Couldn''t be fixed'; Good = 'Fixed itself' } }
                @{ Field = 'ErrorCode'; Header = 'Error'; Width = 0.85 }
                @{ Field = 'CheckedAt'; Header = 'Checked'; Format = 'd'; Width = 0.9; Hover = 'g' }
                @{ Field = 'ClientVersion'; Header = 'Client version'; Width = 1.05 }
                @{ Field = 'TopUser'; Header = 'Top user'; Width = 1.15; User = $true }
            )
            ExtraFields = @('Model', 'Detail')
        }
    )
}
