# Failing apps: every app deployment that fails here, and the errors behind it. Build-Layer8Reports.ps1 turns this into Rdl\Failing apps.rdl.
@{
    Name        = 'Failing apps'
    Description = 'Every application deployment that fails on devices in the collection, whichever collection it was sent to, with the most common error in plain words. Click an app for its failed devices.'
    Parameters  = @(
        @{ Name = 'ErrorCode'; Prompt = 'Error code (blank for all)'; Default = ''; AllowBlank = $true }
    )
    DataSets    = @(
        @{
            Name      = 'Tiles'
            Query     = 'FailingApps\Apps.sql'
            Show      = 'Tiles'
            Tiles     = @(
                @{ Name = 'Devices'; Expr = 'Max(Fields!AllDevices.Value, "Tiles")'; Caption = 'Devices'; NoData = '-'; Drill = @{ Report = 'Client health'; Params = @{ Filter = 'All' } } }
                @{ Name = 'DevicesFailed'; Expr = 'Max(Fields!DevicesFailed.Value, "Tiles")'; Caption = 'With a failed app'; Target = 0; Amber = 10; LowerIsBetter = $true; NoData = '-' }
                @{ Name = 'AppsFailing'; Expr = 'Max(Fields!AppsFailing.Value, "Tiles")'; Caption = 'Apps failing'; NoData = '-' }
                @{ Name = 'Deployments'; Expr = 'Max(Fields!Deployments.Value, "Tiles")'; Caption = 'Deployments failing'; NoData = '-' }
            )
        }
        @{
            Name      = 'Apps'
            Source    = 'Tiles'
            Heading   = 'Apps that fail'
            Note      = 'Up to 300, on the most devices first. Failed here: devices in this collection. Failed in all and Installed: the whole deployment, from ConfigMgrs own summary, which can be a few hours old.'
            Filter    = '=IIf(Fields!Section.Value = "App", 1, 0)'
            EmptyText = 'No application deployment has failed on these devices.'
            Columns   = @(
                @{ Field = 'AppName'; Header = 'App'; Width = 1.9
                   Drill = @{ Report = 'Application deployments'; Params = @{ CollID = '=Fields!TargetID.Value'; AssignmentID = '=Fields!AssignmentID.Value'; Filter = 'Failed' } } }
                @{ Field = 'TargetName'; Header = 'Deployed to'; Width = 1.5 }
                @{ Field = 'Intent'; Header = 'Purpose'; Width = 0.8 }
                @{ Field = 'Devices'; Header = 'Failed here'; Width = 0.8; Format = 'N0' }
                @{ Field = 'FailedAnywhere'; Header = 'Failed in all'; Width = 0.8; Format = 'N0' }
                @{ Field = 'SuccessRate'; Header = 'Installed'; Width = 0.7; Format = '0%' }
                @{ Field = 'ErrorCode'; Header = 'Most common error'; Width = 1.4 }
                @{ Field = 'Words'; Header = 'What it means'; Width = 2.1 }
            )
        }
        @{
            Name      = 'Errors'
            Source    = 'Tiles'
            Heading   = 'The errors behind them'
            Note      = 'Codes under 65536 are the installers own exit code; the rest are Windows or ConfigMgr errors.'
            Filter    = '=IIf(Fields!Section.Value = "Error", 1, 0)'
            EmptyText = 'No errors.'
            Columns   = @(
                @{ Field = 'ErrorCode'; Header = 'Error'; Width = 1.3; Drill = @{ Self = @{ ErrorCode = '=IIf(Fields!ErrorCode.Value & "" = "", "(none)", Fields!ErrorCode.Value)' } } }
                @{ Field = 'Devices'; Header = 'Devices'; Width = 0.8; Format = 'N0'; Drill = @{ Self = @{ ErrorCode = '=IIf(Fields!ErrorCode.Value & "" = "", "(none)", Fields!ErrorCode.Value)' } } }
                @{ Field = 'Apps'; Header = 'Apps'; Width = 0.7; Format = 'N0' }
                @{ Field = 'Words'; Header = 'What it means'; Width = 6.0 }
            )
        }
        @{
            Name      = 'Devices'
            Query     = 'FailingApps\Devices.sql'
            Heading   = '=IIf(Parameters!ErrorCode.Value = "", "Devices with the most failed apps", "Devices with error " & Parameters!ErrorCode.Value)'
            Note      = 'A device failing many apps usually has a client, disk or network problem of its own.'
            EmptyText = 'No device in this collection has a failed app.'
            Cap       = 5000
            Columns   = @(
                @{ Field = 'Device'; Header = 'Device'; Width = 1.3
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Field = 'Apps'; Header = 'Apps failed'; Width = 0.8; Format = 'N0' }
                @{ Field = 'Deployments'; Header = 'Deployments failed'; Width = 1.2; Format = 'N0' }
                @{ Field = 'AppNames'; Header = 'Which'; Width = 5.1 }
                @{ Field = 'TopUser'; Header = 'Top user'; Width = 1.5; User = $true }
            )
        }
    )
}
