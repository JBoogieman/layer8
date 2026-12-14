# Windows releases: ported from layer8-reports. Build-Layer8Reports.ps1 turns this into Rdl\Windows releases.rdl.
@{
    Name        = 'Windows releases'
    Description = 'The Windows release each device in a collection runs, against a target release (by default the one Windows offers most of them): which devices are behind, and why, from Windows'' own upgrade check on each device. By release, and by model family and generation. Click a family to open it. Servers and LTSC devices are never counted as behind.'
    Parameters  = @(
        @{ Name = 'TargetBuild'; Prompt = 'Target release'; Default = '0'; ValuesQuery = 'WindowsReleases\Targets.sql' }
    )
    DataSets    = @(
        @{
            Name      = 'Devices'
            Query     = 'WindowsReleases\Devices.sql'
            Show      = 'Grouped'
            Heading   = 'Releases, newest first'
            Note      = 'On target: runs the target release. Behind: runs an older one. Blocked: behind, and Windows'' own check says the hardware stops the update. Why behind (in By model): Hardware = what stops it; Nothing in the way = it just hasn''t been updated; Check first = a verdict Microsoft doesn''t document; Not checked = no result has reached the site.'
            EmptyText = 'No devices with a ConfigMgr client in this collection.'
            Tiles     = @(
                @{ Name = 'Devices';    Expr = 'CountRows("Devices")'; Caption = 'Devices' }
                @{ Name = 'OnTarget';   Expr = 'Sum(Fields!IsOnTarget.Value, "Devices")'; Caption = 'On the target release' }
                @{ Name = 'Behind';     Expr = 'Sum(Fields!IsBehind.Value, "Devices")'; Caption = 'Behind'; Target = 0; Amber = 50; LowerIsBetter = $true }
                @{ Name = 'Blocked';    Expr = 'Sum(Fields!IsBlocked.Value, "Devices")'; Caption = 'Behind, blocked by hardware'; Target = 0; Amber = 10; LowerIsBetter = $true }
                @{ Name = 'Windows10';  Expr = 'Sum(Fields!OnWindows10.Value, "Devices")'; Caption = 'Still on Windows 10'; Target = 0; Amber = 10; LowerIsBetter = $true }
            )
            Groups    = @(
                @{ Field = 'Release'; Sort = '=Max(Fields!BuildNo.Value)'; Descending = $true }
            )
            Details   = $false
            Total     = $true
            Columns   = @(
                @{ Field = 'Release';   Header = 'Release'; Width = 2.4 }
                @{ Field = 'BuildNo';   Header = 'Build';   Agg = 'Max'; Width = 0.8 }
                @{ Key = 'DeviceCount'; Header = 'Devices'; Agg = 'Count'; Format = 'N0'; Width = 0.9 }
                @{ Key = 'Share';       Header = 'Share';   Agg = '=CountRows() / CountRows("Devices")'; Format = '0%'; Width = 0.8 }
                @{ Field = 'Status';    Header = 'Status';  Agg = 'First'; Width = 1.1 }
                @{ Field = 'IsBlocked'; Header = 'Blocked'; Agg = 'Sum'; Format = 'N0'; Width = 0.9 }
                @{ Field = 'Model';     Header = 'Models';  Agg = 'Distinct'; Format = 'N0'; Width = 0.9 }
            )
        }
        @{
            Name      = 'ByModel'
            Source    = 'Devices'
            Show      = 'Grouped'
            Heading   = 'By model'
            Note      = '=First(Fields!TargetRelease.Value, "Devices") & " (build " & First(Fields!TargetBuildNo.Value, "Devices") & ") is the target." & IIf(Parameters!TargetBuild.Value = "0", " It''s the release Windows offers most of these devices; pick another in Target release.", "")'
            EmptyText = 'No devices with a ConfigMgr client in this collection.'
            Groups    = @(
                @{ Field = 'Family' }
                @{ Field = 'Generation'; Label = '=Fields!Model.Value' }
            )
            DetailSort = '=Fields!Device.Value'
            Columns   = @(
                @{ Field = 'Device';      Header = 'Family / generation / device'; Width = 2.0
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Key = 'Count';         Header = 'Devices';    Agg = 'Count'; Detail = '=""'; Format = 'N0'; Width = 0.6 }
                @{ Field = 'IsOnTarget';  Header = 'On target';  Agg = 'Sum'; Detail = '=IIf(Fields!IsOnTarget.Value = 1, "Yes", "")'; Width = 0.7 }
                @{ Field = 'IsBehind';    Header = 'Behind';     Agg = 'Sum'; Detail = '=IIf(Fields!IsBehind.Value = 1, "Yes", "")'; Width = 0.6 }
                @{ Field = 'IsBlocked';   Header = 'Blocked';    Agg = 'Sum'; Detail = '=IIf(Fields!IsBlocked.Value = 1, "Yes", "")'; Width = 0.6 }
                @{ Field = 'OnWindows10'; Header = 'Windows 10'; Agg = 'Sum'; Detail = '=IIf(Fields!OnWindows10.Value = 1, "Yes", "")'; Width = 0.7 }
                @{ Field = 'Release';     Header = 'Release';    Agg = 'One'; Width = 1.3 }
                @{ Field = 'OnItSince';   Header = 'On it since'; Format = 'd'; Width = 0.8 }
                @{ Field = 'WhyBehind';   Header = 'Why behind'; Width = 1.9 }
                @{ Field = 'LastActive';  Header = 'Last active'; Agg = 'Max'; Format = 'd'; Width = 0.8 }
            )
            ExtraFields = @('Status', 'CheckedVersion', 'ReasonCodes', 'Manufacturer')
        }
    )
}
