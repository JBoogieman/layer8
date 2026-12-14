# BIOS versions: ported from layer8-reports. Build-Layer8Reports.ps1 turns this into Rdl\BIOS versions.rdl.
@{
    Name        = 'BIOS versions'
    Description = 'The BIOS versions in a collection by model: how many versions each model runs, how old the installed firmware is, and the devices behind the newest seen on their model. Newest means the newest seen in this site on that exact model, by release date (vendors'' version strings don''t compare, and no vendor catalog is used). Click a family to open it.'
    DataSets    = @(
        @{
            Name      = 'Devices'
            Query     = 'BiosVersions\Devices.sql'
            Show      = 'Grouped'
            Heading   = 'Versions by model, newest first'
            EmptyText = 'No devices with a ConfigMgr client in this collection.'
            Tiles     = @(
                @{ Name = 'Devices'; Expr = 'CountRows("Devices")'; Caption = 'Devices' }
                @{ Name = 'Newest';  Expr = 'Sum(Fields!IsNewest.Value, "Devices")'; Caption = 'On the newest seen' }
                @{ Name = 'Behind';  Expr = 'Sum(Fields!IsBehind.Value, "Devices")'; Caption = 'Behind'; Target = 0; Amber = 25; LowerIsBetter = $true }
                @{ Name = 'Age';     Expr = 'First(Fields!AllMedianAge.Value, "Devices")'; Caption = 'Years since release, the median'; Format = '0.0' }
                @{ Name = 'NoData';  Expr = 'Sum(Fields!IsNoData.Value, "Devices")'; Caption = 'No BIOS data' }
            )
            Groups    = @(
                @{ Field = 'Model' }
                @{ Field = 'BiosVersion'; Sort = '=Min(Fields!VersionSort.Value)' }
            )
            Details   = $false
            Open      = $true
            Columns   = @(
                @{ Field = 'Model';      Header = 'Model / version'; Width = 3.0 }
                @{ Field = 'BiosDate';   Header = 'Released';  Agg = '=IIf(CountDistinct(Fields!BiosVersion.Value) = 1, Format(Max(Fields!BiosDate.Value), "d"), CountDistinct(Fields!BiosVersion.Value) & " versions")'; Width = 1.2 }
                @{ Field = 'AgeYears';   Header = 'Age (years)'; Agg = '=IIf(CountDistinct(Fields!BiosVersion.Value) = 1, Format(Max(Fields!AgeYears.Value), "0.0"), Format(First(Fields!GenMedianAge.Value), "0.0") & " median")'; Width = 1.2 }
                @{ Key = 'Count';        Header = 'Devices';   Agg = 'Count'; Format = 'N0'; Width = 0.8 }
                @{ Field = 'IsBehind';   Header = 'Behind';    Agg = 'Sum'; Format = 'N0'; Width = 0.8 }
                @{ Field = 'NewestVersion'; Header = 'Newest on the model'; Agg = '=First(Fields!NewestVersion.Value) & IIf(IsNothing(First(Fields!NewestDate.Value)), "", " (" & Format(First(Fields!NewestDate.Value), "d") & ")")'; Width = 3.0 }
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
            Groups    = @(
                @{ Field = 'Family' }
                @{ Field = 'Generation'; Label = '=Fields!Model.Value' }
            )
            DetailSort = '=Fields!Device.Value'
            Columns   = @(
                @{ Field = 'Device';      Header = 'Family / model / device'; Width = 2.4
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Key = 'Count';         Header = 'Devices';   Agg = 'Count'; Detail = '=""'; Format = 'N0'; Width = 0.7 }
                @{ Field = 'BiosVersion'; Header = 'Version';   Agg = 'One'; Width = 1.6 }
                @{ Field = 'BiosDate';    Header = 'Released';  Format = 'd'; Width = 0.9 }
                @{ Field = 'AgeYears';    Header = 'Age';       Format = '0.0'; Width = 0.6 }
                @{ Field = 'NewestVersion'; Header = 'Newest on its model'; Agg = 'One'; Width = 2.0 }
                @{ Field = 'LastActive';  Header = 'Last active'; Agg = 'Max'; Format = 'd'; Width = 0.9 }
            )
        }
    )
}
