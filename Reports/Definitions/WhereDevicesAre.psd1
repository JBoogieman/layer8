# Where devices are: by boundary group, AD site, subnet or OU. Build-Layer8Reports.ps1 turns this into Rdl\Where devices are.rdl.
@{
    Name        = 'Where devices are'
    Description = 'Which boundary group, Active Directory site, subnet or OU each device is in, and how many are online now.'
    Help        = @(
        'Boundary group and online come from the client''s last connection to its management point. OUs need Active Directory System Discovery.'
        'A device on several subnets shows under each but counts once in the tiles.'
        'A client in no boundary group can''t find nearby content, so it may fail to install or use a slow link.'
    )
    Parameters  = @(
        @{ Name = 'GroupBy'; Prompt = 'Group by'; Default = 'BoundaryGroup'
           Values = @(@('BoundaryGroup', 'Boundary group'), @('ADSite', 'Active Directory site'), @('Subnet', 'IP subnet'), @('OU', 'OU')) }
        @{ Name = 'Show'; Prompt = 'Show'; Default = 'All'
           Values = @(@('All', 'All devices'), @('Online', 'Online now'), @('Internet', 'On the internet'), @('NoGroup', 'Active, in no boundary group')) }
    )
    DataSets    = @(
        @{
            Name  = 'Devices'
            Query = 'WhereDevicesAre\Devices.sql'
            Show  = 'Tiles'
            Tiles = @(
                @{ Name = 'Devices';  Expr = 'Sum(Fields!OneRow.Value, "Devices")'; Caption = 'Devices'; Drill = @{ Self = @{ Show = 'All' } } }
                @{ Name = 'Places';   Expr = 'CountDistinct(Fields!Place.Value, "Devices")'; Caption = 'Places' }
                @{ Name = 'Online';   Expr = 'Sum(Fields!OnlineOnce.Value, "Devices")'; Caption = 'Online now'; Drill = @{ Self = @{ Show = 'Online' } } }
                @{ Name = 'Internet'; Expr = 'Sum(Fields!InternetOnce.Value, "Devices")'; Caption = 'On the internet'; Drill = @{ Self = @{ Show = 'Internet' } } }
                @{ Name = 'NoGroup';  Expr = 'Sum(Fields!NoGroupOnce.Value, "Devices")'; Caption = 'Active, in no boundary group'; Target = 0; Amber = 50; LowerIsBetter = $true; Drill = @{ Self = @{ Show = 'NoGroup' } } }
            )
        }
        @{
            Name      = 'ByPlace'
            Source    = 'Devices'
            Show      = 'Grouped'
            Heading   = 'Places and their devices'
            EmptyText = 'No devices in this collection.'
            Filter    = '=IIf(Parameters!Show.Value = "Online", Fields!IsOnline.Value, IIf(Parameters!Show.Value = "Internet", Fields!IsInternet.Value, IIf(Parameters!Show.Value = "NoGroup", Fields!IsNoGroup.Value, 1)))'
            Pick      = $true
            Count     = $true
            Groups    = @(@{ Field = 'Place'; Sort = '=Count(Fields!Device.Value)'; Descending = $true })
            DetailSort = '=Fields!Device.Value'
            Columns   = @(
                @{ Field = 'Device'; Header = 'Place / device'; Width = 3.0
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Key = 'Count';           Header = 'Devices';        Format = 'N0'; Agg = 'Count'; Detail = ''; Width = 0.75; Set = @{ Show = 'All' } }
                @{ Field = 'IsOnline';      Header = 'Online';         Format = 'N0'; Agg = 'Sum'; Detail = ''; Width = 0.7; Set = @{ Show = 'Online' } }
                @{ Field = 'OnlineNow';     Header = 'Now';            Width = 0.7; Tone = @{ Good = 'Online' } }
                @{ Field = 'Internet';      Header = 'Internet';       Width = 0.65 }
                @{ Field = 'BoundaryGroups'; Header = 'Boundary groups'; Width = 1.5 }
                @{ Field = 'ADSite';        Header = 'AD site';        Width = 1.0 }
                @{ Field = 'LastActive';    Header = 'Last active';    Format = 'd'; Agg = 'Max'; Width = 0.9; Hover = 'g' }
                @{ Field = 'LastUser';      Header = 'Last user';      Width = 0.75; Drill = @{ Report = 'Users and devices'; Params = @{ UserName = '=Fields!LastUser.Value' } } }
            )
        }
        @{
            Name      = 'List'
            List      = 'Click'
            Source    = 'Devices'
            Heading   = 'Devices'
            Filter    = '=IIf(Parameters!Show.Value = "Online", Fields!IsOnline.Value, IIf(Parameters!Show.Value = "Internet", Fields!IsInternet.Value, IIf(Parameters!Show.Value = "NoGroup", Fields!IsNoGroup.Value, 1)))'
            EmptyText = 'No devices in this collection.'
            Picked    = 'ByPlace'
            Per       = @{ Field = 'Device'; Rows = 'places'; Of = 'devices'; Link = 'for' }
            OrderBy   = @('=Fields!Place.Value', '=Fields!Device.Value')
            Columns   = @(
                @{ Field = 'Device'; Header = 'Device'; Width = 1.25
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Field = 'Place';         Header = 'Place';          Width = 1.7 }
                @{ Field = 'OnlineNow';     Header = 'Now';            Width = 0.8; Tone = @{ Good = 'Online' } }
                @{ Field = 'Internet';      Header = 'Internet';       Width = 0.85 }
                @{ Field = 'BoundaryGroups'; Header = 'Boundary groups'; Width = 1.8 }
                @{ Field = 'ADSite';        Header = 'AD site';        Width = 1.2 }
                @{ Field = 'LastActive';    Header = 'Last active';    Format = 'd'; Width = 0.9; Hover = 'g' }
                @{ Field = 'LastUser';      Header = 'Last user';      Width = 1.5; Drill = @{ Report = 'Users and devices'; Params = @{ UserName = '=Fields!LastUser.Value' } } }
            )
        }
    )
}
