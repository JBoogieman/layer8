# Old user profiles: whose leftovers are on each device. Build-Layer8Reports.ps1 turns this into Rdl\Old user profiles.rdl.
@{
    Name        = 'Old user profiles'
    Description = 'User profiles on each device whose owner hasn''t signed in there lately, most first, beside the free space on C:. It goes by console sign-ins, so someone who only uses Remote Desktop can look old. Can''t tell means the device''s sign-in record is too short, or a local account may own it. Profile sizes aren''t collected, and nothing here deletes anything. Click a device name for its one-pager.'
    Parameters  = @(
        @{ Name = 'Days'; Prompt = 'Old means'; Default = '60'
           Values = @(@('30', 'No sign-in for 30 days'), @('60', 'No sign-in for 60 days'), @('90', 'No sign-in for 90 days')) }
        @{ Name = 'Show'; Prompt = 'Show'; Default = 'Old'
           Values = @(@('Old', 'Devices with old profiles'), @('Low', 'Old profiles and under 10 GB free'), @('All', 'All devices')) }
    )
    DataSets    = @(
        @{
            Name  = 'Devices'
            Query = 'OldUserProfiles\Devices.sql'
            Show  = 'Tiles'
            Tiles = @(
                @{ Name = 'Devices';  Expr = 'CountRows("Devices")'; Caption = 'Devices' }
                @{ Name = 'HasOld';   Expr = 'Sum(Fields!HasOld.Value, "Devices")'; Caption = 'With old profiles' }
                @{ Name = 'Old';      Expr = 'Sum(Fields!OldProfiles.Value, "Devices")'; Caption = 'Old profiles' }
                @{ Name = 'Low';      Expr = 'Sum(Fields!IsLowDisk.Value, "Devices")'; Caption = 'Old profiles and under 10 GB free'; Target = 0; Amber = 25; LowerIsBetter = $true }
                @{ Name = 'Unknown';  Expr = 'Sum(Fields!UnknownProfiles.Value, "Devices")'; Caption = 'Profiles it can''t tell about' }
                @{ Name = 'NoData';   Expr = 'Sum(Fields!IsNoData.Value, "Devices")'; Caption = 'Devices with no profile data' }
            )
        }
        @{
            Name      = 'List'
            Source    = 'Devices'
            Heading   = 'Devices'
            Filter    = '=IIf(Parameters!Show.Value = "All", 1, IIf(Parameters!Show.Value = "Low", Fields!IsLowDisk.Value, Fields!HasOld.Value))'
            EmptyText = 'No device in this collection fits.'
            Columns   = @(
                @{ Field = 'Device'; Header = 'Device'; Width = 1.3
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Field = 'OldProfiles';     Header = 'Old';               Format = 'N0'; Width = 0.5 }
                @{ Field = 'Profiles';        Header = 'Profiles';          Format = 'N0'; Width = 0.7 }
                @{ Field = 'UnknownProfiles'; Header = 'Can''t tell';       Format = 'N0'; Width = 0.75 }
                @{ Field = 'OldNames';        Header = 'Old profile folders'; Width = 3.4 }
                @{ Field = 'CFreeGB';         Header = 'C: free GB';        Format = 'N1'; Width = 0.8 }
                @{ Field = 'CFreeShare';      Header = 'C: free';           Format = 'P0'; Width = 0.6 }
                @{ Field = 'RecordDays';      Header = 'Sign-in record, days'; Format = 'N0'; Width = 0.85 }
                @{ Field = 'InventoryAt';     Header = 'Inventoried';       Format = 'g'; Width = 1.1 }
            )
        }
    )
}
