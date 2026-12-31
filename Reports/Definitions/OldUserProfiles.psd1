# Old user profiles: whose leftovers are on each device. Build-Layer8Reports.ps1 turns this into Rdl\Old user profiles.rdl.
@{
    Name        = 'Old user profiles'
    Description = 'User profiles whose owner hasn''t signed in to the device lately, beside the free space on C:.'
    Help        = @(
        'It goes by console sign-ins, so someone who only uses Remote Desktop can look old.'
        'Can''t tell: the device''s sign-in record is too short, or a local account may own the profile.'
        'Profile sizes aren''t collected, and nothing here deletes anything.'
    )
    Parameters  = @(
        @{ Name = 'Days'; Prompt = 'Old means'; Default = '60'
           Values = @(@('30', 'No sign-in for 30 days'), @('60', 'No sign-in for 60 days'), @('90', 'No sign-in for 90 days')) }
        @{ Name = 'Show'; Prompt = 'Show'; Default = 'Old'
           Values = @(@('Old', 'Devices with old profiles'), @('Low', 'Old profiles and under 10 GB free'), @('Unknown', 'Profiles it can''t tell about'), @('NoData', 'No profile data'), @('All', 'All devices')) }
    )
    DataSets    = @(
        @{
            Name  = 'Devices'
            Query = 'OldUserProfiles\Devices.sql'
            Show  = 'Tiles'
            Tiles = @(
                @{ Name = 'Devices';  Expr = 'CountRows("Devices")'; Caption = 'Devices'; Drill = @{ Self = @{ Show = 'All' } } }
                @{ Name = 'HasOld';   Expr = 'Sum(Fields!HasOld.Value, "Devices")'; Caption = 'With old profiles'; Drill = @{ Self = @{ Show = 'Old' } } }
                @{ Name = 'Old';      Expr = 'Sum(Fields!OldProfiles.Value, "Devices")'; Caption = 'Old profiles'; Drill = @{ Self = @{ Show = 'Old' } } }
                @{ Name = 'Low';      Expr = 'Sum(Fields!IsLowDisk.Value, "Devices")'; Caption = 'Old profiles and under 10 GB free'; Target = 0; Amber = 25; LowerIsBetter = $true; Drill = @{ Self = @{ Show = 'Low' } } }
                @{ Name = 'Unknown';  Expr = 'Sum(Fields!UnknownProfiles.Value, "Devices")'; Caption = 'Profiles it can''t tell about'; Drill = @{ Self = @{ Show = 'Unknown' } } }
                @{ Name = 'NoData';   Expr = 'Sum(Fields!IsNoData.Value, "Devices")'; Caption = 'Devices with no profile data'; Drill = @{ Self = @{ Show = 'NoData' } } }
            )
        }
        @{
            Name      = 'List'
            List      = $true
            Source    = 'Devices'
            Heading   = 'Devices'
            Filter    = '=IIf(Parameters!Show.Value = "Old", Fields!HasOld.Value, IIf(Parameters!Show.Value = "Low", Fields!IsLowDisk.Value, IIf(Parameters!Show.Value = "Unknown", IIf(Fields!UnknownProfiles.Value > 0, 1, 0), IIf(Parameters!Show.Value = "NoData", Fields!IsNoData.Value, 1))))'
            EmptyText = 'No device in this collection fits.'
            Columns   = @(
                @{ Field = 'Device'; Header = 'Device'; Width = 1.3
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Field = 'OldProfiles';     Header = 'Old';               Format = 'N0'; Width = 0.5 }
                @{ Field = 'Profiles';        Header = 'Profiles';          Format = 'N0'; Width = 0.75 }
                @{ Field = 'UnknownProfiles'; Header = 'Can''t tell';       Format = 'N0'; Width = 0.75 }
                @{ Field = 'OldNames';        Header = 'Old profile folders'; Width = 3.4 }
                @{ Field = 'CFreeGB';         Header = 'C: free GB';        Format = 'N1'; Width = 0.8 }
                @{ Field = 'CFreeShare';      Header = 'C: free';           Format = 'P0'; Width = 0.6 }
                @{ Field = 'RecordDays';      Header = 'Sign-in record, days'; Format = 'N0'; Width = 0.85 }
                @{ Field = 'InventoryAt';     Header = 'Inventoried';       Format = 'd'; Width = 0.95; Hover = 'g' }
            )
        }
    )
}
