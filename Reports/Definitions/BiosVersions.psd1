# BIOS versions: ported from layer8-reports. Build-Layer8Reports.ps1 turns this into Rdl\BIOS versions.rdl.
@{
    Name        = 'BIOS versions'
    Description = 'How old the BIOS on each model is, and which devices are behind the newest one seen on their model.'
    Help        = @(
        'Newest: the newest seen in this site on that exact model, by release date. Vendors'' version strings don''t compare, and no vendor catalog is used.'
    )
    Parameters  = @(
        @{ Name = 'Show'; Prompt = 'Show'; Default = 'No'
           Values = @(@('No', 'Summary only'), @('All', 'All devices'), @('Newest', 'On the newest seen'), @('Behind', 'Behind'), @('NoData', 'No BIOS data')) }
    )
    DataSets    = @(
        @{
            Name      = 'Devices'
            Query     = 'BiosVersions\Devices.sql'
            Show      = 'Grouped'
            Heading   = 'Versions by model, newest first'
            EmptyText = 'No devices with a ConfigMgr client in this collection.'
            Pick      = $true
            Tiles     = @(
                @{ Name = 'Devices'; Expr = 'CountRows("Devices")'; Caption = 'Devices'; Drill = @{ Self = @{ Show = 'All' } } }
                @{ Name = 'Newest';  Expr = 'Sum(Fields!IsNewest.Value, "Devices")'; Caption = 'On the newest seen'; Drill = @{ Self = @{ Show = 'Newest' } } }
                @{ Name = 'Behind';  Expr = 'Sum(Fields!IsBehind.Value, "Devices")'; Caption = 'Behind'; Target = 0; Amber = 25; LowerIsBetter = $true; Drill = @{ Self = @{ Show = 'Behind' } } }
                @{ Name = 'Age';     Expr = 'First(Fields!AllMedianAge.Value, "Devices")'; Caption = 'Years since release, the median'; Format = '0.0' }
                @{ Name = 'NoData';  Expr = 'Sum(Fields!IsNoData.Value, "Devices")'; Caption = 'No BIOS data'; Drill = @{ Self = @{ Show = 'NoData' } } }
            )
            Groups    = @(
                @{ Field = 'Model' }
                @{ Field = 'BiosVersion'; Sort = '=Min(Fields!VersionSort.Value)' }
            )
            Details   = $false
            Open      = $true
            Columns   = @(
                @{ Field = 'Model';      Header = 'Model / version'; Width = 3.0 }
                @{ Field = 'BiosDate';   Header = 'Released';  Agg = '=IIf(CountDistinct(Fields!BiosVersion.Value) = 1, Format(Max(Fields!BiosDate.Value), "d"), CountDistinct(Fields!BiosVersion.Value) & " versions")'; Width = 1.2; SortBy = '=Max(Fields!BiosDate.Value)' }
                @{ Field = 'AgeYears';   Header = 'Age (years)'; Agg = '=IIf(CountDistinct(Fields!BiosVersion.Value) = 1, Format(Max(Fields!AgeYears.Value), "0.0"), Format(First(Fields!GenMedianAge.Value), "0.0") & " median")'; Width = 1.2; SortBy = '=Max(Fields!GenMedianAge.Value)' }
                @{ Key = 'Count';        Header = 'Devices';   Agg = 'Count'; Format = 'N0'; Width = 0.8; Set = @{ Show = 'All' } }
                @{ Field = 'IsBehind';   Header = 'Behind';    Agg = 'Sum'; Format = 'N0'; Width = 0.8; Set = @{ Show = 'Behind' } }
                @{ Field = 'NewestVersion'; Header = 'Newest on the model'; Agg = '=First(Fields!NewestVersion.Value) & IIf(IsNothing(First(Fields!NewestDate.Value)), "", " (" & Format(First(Fields!NewestDate.Value), "d") & ")")'; Width = 3.0; SortBy = '=Max(Fields!NewestVersion.Value)' }
            )
            ExtraFields = @('GenMedianAge', 'NewestDate')
        }
        @{
            Name      = 'Behind'
            Source    = 'Devices'
            Show      = 'Grouped'
            Heading   = 'Devices behind the newest seen on their model'
            Filter    = '=Fields!IsBehind.Value'
            EmptyText = 'No device is behind the newest BIOS seen on its model.'
            Pick      = $true
            Groups    = @(
                @{ Field = 'Family' }
                @{ Field = 'Generation'; Label = '=Fields!Model.Value' }
            )
            DetailSort = '=Fields!Device.Value'
            Columns   = @(
                @{ Field = 'Device';      Header = 'Family / model / device'; Width = 2.4
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Key = 'Count';         Header = 'Devices';   Agg = 'Count'; Detail = '=""'; Format = 'N0'; Width = 0.75; Set = @{ Show = 'Behind' } }
                @{ Field = 'BiosVersion'; Header = 'Version';   Agg = 'One'; Width = 1.6 }
                @{ Field = 'BiosDate';    Header = 'Released';  Format = 'd'; Width = 0.9 }
                @{ Field = 'AgeYears';    Header = 'Age';       Format = '0.0'; Width = 0.6 }
                @{ Field = 'NewestVersion'; Header = 'Newest on its model'; Agg = 'One'; Width = 2.0 }
                @{ Field = 'LastActive';  Header = 'Last active'; Agg = 'Max'; Format = 'd'; Width = 0.9 }
            )
        }
        @{
            Name      = 'List'
            List      = $true
            Source    = 'Devices'
            Picked    = @('Devices', 'Behind')
            Heading   = 'Devices'
            Filter    = '=IIf(Parameters!Show.Value = "No", 0, IIf(Parameters!Show.Value = "Newest", Fields!IsNewest.Value, IIf(Parameters!Show.Value = "Behind", Fields!IsBehind.Value, IIf(Parameters!Show.Value = "NoData", Fields!IsNoData.Value, 1))))'
            Hint      = @{ When = '=Parameters!Show.Value = "No"'; Text = 'Devices: click a number above, or pick a list under Show at the top.' }
            EmptyText = 'No device in this collection fits.'
            Columns   = @(
                @{ Field = 'Device'; Header = 'Device'; Width = 1.4
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Field = 'Model'; Header = 'Model'; Width = 2.2 }
                @{ Field = 'BiosVersion'; Header = 'Version'; Width = 1.6 }
                @{ Field = 'BiosDate'; Header = 'Released'; Format = 'd'; Width = 0.9 }
                @{ Field = 'AgeYears'; Header = 'Age'; Format = '0.0'; Width = 0.6 }
                @{ Field = 'NewestVersion'; Header = 'Newest on its model'; Width = 1.8 }
                @{ Field = 'LastActive'; Header = 'Last active'; Format = 'd'; Width = 0.9 }
            )
        }
    )
}
