# Windows releases: ported from layer8-reports. Build-Layer8Reports.ps1 turns this into Rdl\Windows releases.rdl.
@{
    Name        = 'Windows releases'
    Description = 'The Windows release each device in a collection runs, against a target release (by default the one Windows offers most of them): which devices are behind, and why, from Windows'' own upgrade check on each device. By release, and by model family and generation. Click a family to open it. Servers and LTSC devices are never counted as behind. Patch levels: how many devices of each release are on each monthly update.'
    Parameters  = @(
        @{ Name = 'TargetBuild'; Prompt = 'Target release'; ValuesQuery = 'WindowsReleases\Targets.sql' }
        @{ Name = 'Show'; Prompt = 'Device list'; Default = 'No'
           Values = @(@('No', 'Nothing, until you click a number'), @('All', 'All devices'), @('OnTarget', 'On the target release'), @('Behind', 'Behind'), @('Blocked', 'Behind, blocked by hardware'), @('Windows10', 'Still on Windows 10')) }
    )
    DataSets    = @(
        @{
            Name      = 'Devices'
            Query     = 'WindowsReleases\Devices.sql'
            Show      = 'Grouped'
            Heading   = 'Releases, newest first'
            Note      = 'On target: runs the target release. Behind: runs an older one. Blocked: behind, and Windows'' own check says the hardware stops the update. Why behind (in By model): Hardware = what stops it; Nothing in the way = it just hasn''t been updated; Check first = a verdict Microsoft doesn''t document; Not checked = no result has reached the site.'
            EmptyText = 'No devices with a ConfigMgr client in this collection.'
            Pick      = $true
            Tiles     = @(
                @{ Name = 'Devices';    Expr = 'CountRows("Devices")'; Caption = 'Devices'; Drill = @{ Self = @{ Show = 'All' } } }
                @{ Name = 'OnTarget';   Expr = 'Sum(Fields!IsOnTarget.Value, "Devices")'; Caption = 'On the target release'; Drill = @{ Self = @{ Show = 'OnTarget' } } }
                @{ Name = 'Behind';     Expr = 'Sum(Fields!IsBehind.Value, "Devices")'; Caption = 'Behind'; Target = 0; Amber = 50; LowerIsBetter = $true; Drill = @{ Self = @{ Show = 'Behind' } } }
                @{ Name = 'Blocked';    Expr = 'Sum(Fields!IsBlocked.Value, "Devices")'; Caption = 'Behind, blocked by hardware'; Target = 0; Amber = 10; LowerIsBetter = $true; Drill = @{ Self = @{ Show = 'Blocked' } } }
                @{ Name = 'Windows10';  Expr = 'Sum(Fields!OnWindows10.Value, "Devices")'; Caption = 'Still on Windows 10'; Target = 0; Amber = 10; LowerIsBetter = $true; Drill = @{ Self = @{ Show = 'Windows10' } } }
            )
            Groups    = @(
                @{ Field = 'Release'; Sort = '=Max(Fields!BuildNo.Value)'; Descending = $true }
            )
            Details   = $false
            Total     = $true
            Columns   = @(
                @{ Field = 'Release';   Header = 'Release'; Width = 2.4 }
                @{ Field = 'BuildNo';   Header = 'Build';   Agg = 'Max'; Width = 0.8 }
                @{ Key = 'DeviceCount'; Header = 'Devices'; Agg = 'Count'; Format = 'N0'; Width = 0.9; Set = @{ Show = 'All' } }
                @{ Key = 'Share';       Header = 'Share';   Agg = '=CountRows() / CountRows("Devices")'; Format = '0%'; Width = 0.8 }
                @{ Field = 'Status';    Header = 'Status';  Agg = 'First'; Width = 1.1 }
                @{ Field = 'IsBlocked'; Header = 'Blocked'; Agg = 'Sum'; Format = 'N0'; Width = 0.9; Set = @{ Show = 'Blocked' } }
                @{ Field = 'Model';     Header = 'Models';  Agg = 'Distinct'; Format = 'N0'; Width = 0.9 }
            )
        }
        @{
            Name      = 'PatchLevels'
            Source    = 'Devices'
            Show      = 'Grouped'
            Heading   = 'Patch levels, newest first'
            Note      = 'The patch level (UBR) is the last part of the full build, e.g. 26200.7462: each monthly update raises it. Click a release to see how many devices are on each. It comes from the client''s heartbeat (weekly by default), so a device patched in the last few days can still show its old one; Not reported yet = no full build yet, or it doesn''t match inventory''s build (right after a feature update). A rough state only: Software updates shows compliance.'
            EmptyText = 'No devices with a ConfigMgr client in this collection.'
            Pick      = $true
            Groups    = @(
                @{ Field = 'Release'; Sort = '=Max(Fields!BuildNo.Value)'; Descending = $true }
                @{ Field = 'UBR'; Label = '=IIf(IsNothing(Fields!UBR.Value), "Not reported yet", Fields!FullBuild.Value)'; Sort = '=Fields!UBR.Value'; Descending = $true }
            )
            Details   = $false
            Columns   = @(
                @{ Field = 'FullBuild'; Header = 'Release / patch level'; Width = 2.4 }
                @{ Key = 'DeviceCount'; Header = 'Devices'; Agg = 'Count'; Format = 'N0'; Width = 0.9; Set = @{ Show = 'All' } }
                @{ Key = 'ShareOfRelease'; Header = 'Share of release'; Agg = '=CountRows() / CountRows("PatchLevels_G0")'; Format = '0%'; Width = 1.1 }
                @{ Field = 'IsBehind';  Header = 'Behind';  Agg = 'Sum'; Format = 'N0'; Width = 0.8; Set = @{ Show = 'Behind' } }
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
                @{ Field = 'Device';      Header = 'Family / generation / device'; Width = 1.8
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Key = 'Count';         Header = 'Devices';    Agg = 'Count'; Detail = '=""'; Format = 'N0'; Width = 0.6 }
                @{ Field = 'IsOnTarget';  Header = 'On target';  Agg = 'Sum'; Detail = '=IIf(Fields!IsOnTarget.Value = 1, "Yes", "")'; Width = 0.7 }
                @{ Field = 'IsBehind';    Header = 'Behind';     Agg = 'Sum'; Detail = '=IIf(Fields!IsBehind.Value = 1, "Yes", "")'; Width = 0.6 }
                @{ Field = 'IsBlocked';   Header = 'Blocked';    Agg = 'Sum'; Detail = '=IIf(Fields!IsBlocked.Value = 1, "Yes", "")'; Width = 0.6 }
                @{ Field = 'OnWindows10'; Header = 'Windows 10'; Agg = 'Sum'; Detail = '=IIf(Fields!OnWindows10.Value = 1, "Yes", "")'; Width = 0.7 }
                @{ Field = 'Release';     Header = 'Release';    Agg = 'One'; Width = 1.1 }
                @{ Field = 'FullBuild';   Header = 'Build';      Detail = '=IIf(IsNothing(Fields!FullBuild.Value), "Not reported yet", Fields!FullBuild.Value)'; Width = 0.8 }
                @{ Field = 'OnItSince';   Header = 'On it since'; Format = 'd'; Width = 0.8 }
                @{ Field = 'WhyBehind';   Header = 'Why behind'; Width = 1.5 }
                @{ Field = 'LastActive';  Header = 'Last active'; Agg = 'Max'; Format = 'd'; Width = 0.8 }
            )
            ExtraFields = @('Status', 'CheckedVersion', 'ReasonCodes', 'Manufacturer', 'UBR')
        }
        @{
            Name      = 'List'
            Source    = 'Devices'
            Picked    = @('Devices', 'PatchLevels')
            Heading   = 'Devices'
            Filter    = '=IIf(Parameters!Show.Value = "No", 0, IIf(Parameters!Show.Value = "OnTarget", Fields!IsOnTarget.Value, IIf(Parameters!Show.Value = "Behind", Fields!IsBehind.Value, IIf(Parameters!Show.Value = "Blocked", Fields!IsBlocked.Value, IIf(Parameters!Show.Value = "Windows10", Fields!OnWindows10.Value, 1)))))'
            EmptyText = '=IIf(Parameters!Show.Value = "No", "Click a number above, or pick a device list at the top.", "No device in this collection fits.")'
            Columns   = @(
                @{ Field = 'Device'; Header = 'Device'; Width = 1.4
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Field = 'Model'; Header = 'Model'; Width = 2.0 }
                @{ Field = 'Release'; Header = 'Release'; Width = 1.6 }
                @{ Field = 'FullBuild'; Header = 'Build'; Width = 1.0 }
                @{ Field = 'OnItSince'; Header = 'On it since'; Format = 'd'; Width = 0.9 }
                @{ Field = 'WhyBehind'; Header = 'Why behind'; Width = 2.1 }
                @{ Field = 'LastActive'; Header = 'Last active'; Format = 'd'; Width = 0.9 }
            )
        }
    )
}
