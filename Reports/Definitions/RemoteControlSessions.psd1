# Remote control sessions: who connected to which device, when and for how long. Build-Layer8Reports.ps1 turns this into Rdl\Remote control sessions.rdl.
@{
    Name        = 'Remote control sessions'
    Description = 'Who used ConfigMgr remote control, on which device, when, for how long, and which attempts failed.'
    Help        = @(
        'From the site''s own audit messages, for the whole site. The site keeps them 180 days unless someone changed that. The newest 50,000 show.'
        'Only ConfigMgr''s own remote control is recorded. Remote Desktop, Remote Assistance and other tools don''t write these messages.'
        'May still be connected: started in the last 12 hours, with no end message and nothing newer from that person to that device. No end recorded: older than that, or a newer one followed; a viewer that crashed can leave it. Neither has a length.'
        'Not recorded: whether the person at the device agreed, whether anyone was there, and what was done. A refused request looks like a very short session, so one under 30 seconds says maybe refused. The length starts before the person is asked.'
        'A failed attempt is recorded when its window is closed, so its time can be later than the attempt, and one with its window still open doesn''t show yet.'
        'Last user and Online now are the device''s state today, not at the time of the session. They''re blank for a device your role can''t see, or one that was typed as an address.'
        'Person and Device at the top take part of a name; leave them blank for all.'
    )
    Scope       = 'Site'
    Parameters  = @(
        @{ Name = 'Days'; Prompt = 'In the last'; Default = '30'
           Values = @(@('1', '1 day'), @('7', '7 days'), @('30', '30 days'), @('90', '90 days'), @('180', '180 days')) }
        @{ Name = 'Who'; Prompt = 'Person'; Default = ''; AllowBlank = $true }
        @{ Name = 'Device'; Prompt = 'Device'; Default = ''; AllowBlank = $true }
        @{ Name = 'Show'; Prompt = 'Show'; Default = 'All'
           Values = @(@('All', 'Sessions and failed attempts'), @('Sessions', 'Sessions'), @('Now', 'May still be connected'), @('NoEnd', 'No end recorded'), @('Failed', 'Failed attempts')) }
    )
    DataSets    = @(
        @{
            Name   = 'Sessions'
            Query  = 'RemoteControlSessions\Sessions.sql'
            Show   = 'Tiles'
            Tiles  = @(
                @{ Name = 'All';      Expr = 'Sum(Fields!IsSession.Value, "Sessions")'; Caption = 'Sessions'; NoData = '0'; Drill = @{ Self = @{ Show = 'Sessions' } } }
                @{ Name = 'Now';      Expr = 'Sum(Fields!IsNow.Value, "Sessions")'; Caption = 'May still be connected'; NoData = '0'; Drill = @{ Self = @{ Show = 'Now' } } }
                @{ Name = 'NoEnd';    Expr = 'Sum(Fields!IsNoEnd.Value, "Sessions")'; Caption = 'No end recorded'; NoData = '0'; Drill = @{ Self = @{ Show = 'NoEnd' } } }
                @{ Name = 'Failed';   Expr = 'Sum(Fields!IsFailed.Value, "Sessions")'; Caption = 'Failed attempts'; NoData = '0'; Drill = @{ Self = @{ Show = 'Failed' } } }
                @{ Name = 'People';   Expr = 'CountDistinct(Fields!Who.Value, "Sessions")'; Caption = 'People'; NoData = '0' }
                @{ Name = 'Devices';  Expr = 'CountDistinct(Fields!Device.Value, "Sessions")'; Caption = 'Devices'; NoData = '0' }
                @{ Name = 'Hours';    Expr = 'Sum(Fields!Minutes.Value, "Sessions") / 60'; Caption = 'Hours connected'; NoData = '0'; Format = 'N1' }
            )
        }
        @{
            Name   = 'ByDay'
            Source = 'Sessions'
            Show   = 'Line'
            Filter = '=IIf(Fields!Section.Value = "Day", 1, 0)'
            Chart  = @{ Title = 'Sessions per day (per week over 30 days)'; Category = '=Format(Fields!Day.Value, "MMM d")'; Value = 'DaySessions'; Format = '0'; Width = 10.0; Height = 2.0; Empty = 'No sessions in this time' }
        }
        @{
            Name      = 'ByPerson'
            Source    = 'Sessions'
            Show      = 'Grouped'
            Heading   = 'By person'
            Filter    = '=IIf(Fields!Section.Value = "Session", 1, 0)'
            Details   = $false
            EmptyText = 'No remote control in this time.'
            Pick      = $true
            Groups    = @(@{ Field = 'Who'; Sort = '=Sum(Fields!IsSession.Value)'; Descending = $true })
            Columns   = @(
                @{ Key = 'Person';       Header = 'Person';          Width = 2.8 }
                @{ Field = 'IsSession';  Header = 'Sessions';        Format = 'N0'; Agg = 'Sum'; Width = 0.9; Set = @{ Show = 'Sessions' } }
                @{ Field = 'Device';     Header = 'Devices';         Format = 'N0'; Agg = 'Distinct'; Width = 0.9 }
                @{ Field = 'Minutes';    Header = 'Minutes in all';  Format = 'N0'; Agg = 'Sum'; Width = 0.9 }
                @{ Key = 'Longest';      Header = 'Longest, minutes'; Format = 'N0'; Agg = '=Max(Fields!Minutes.Value)'; Width = 0.9 }
                @{ Field = 'IsNoEnd';    Header = 'No end recorded'; Format = 'N0'; Agg = 'Sum'; Width = 0.95; Set = @{ Show = 'NoEnd' } }
                @{ Field = 'IsFailed';   Header = 'Failed';          Format = 'N0'; Agg = 'Sum'; Width = 0.8; Set = @{ Show = 'Failed' } }
                @{ Field = 'EventAt';    Header = 'Last one';        Format = 'g'; Agg = 'Max'; Width = 1.4 }
            )
        }
        @{
            Name      = 'ByDevice'
            Source    = 'Sessions'
            Show      = 'Grouped'
            Heading   = 'By device'
            Filter    = '=IIf(Fields!Section.Value = "Session", 1, 0)'
            Details   = $false
            EmptyText = 'No remote control in this time.'
            Pick      = $true
            Groups    = @(@{ Field = 'Device'; Sort = '=Sum(Fields!IsSession.Value)'; Descending = $true })
            Columns   = @(
                @{ Key = 'DeviceName';   Header = 'Device';          Width = 1.6 }
                @{ Field = 'Model';      Header = 'Model';           Agg = 'First'; Width = 2.0 }
                @{ Field = 'IsSession';  Header = 'Sessions';        Format = 'N0'; Agg = 'Sum'; Width = 0.9; Set = @{ Show = 'Sessions' } }
                @{ Field = 'Who';        Header = 'People';          Format = 'N0'; Agg = 'Distinct'; Width = 0.75 }
                @{ Field = 'Minutes';    Header = 'Minutes in all';  Format = 'N0'; Agg = 'Sum'; Width = 0.9 }
                @{ Field = 'IsNoEnd';    Header = 'No end recorded'; Format = 'N0'; Agg = 'Sum'; Width = 0.95; Set = @{ Show = 'NoEnd' } }
                @{ Field = 'IsFailed';   Header = 'Failed';          Format = 'N0'; Agg = 'Sum'; Width = 0.8; Set = @{ Show = 'Failed' } }
                @{ Field = 'EventAt';    Header = 'Last one';        Format = 'g'; Agg = 'Max'; Width = 1.4 }
            )
        }
        @{
            Name      = 'List'
            List      = $true
            Source    = 'Sessions'
            Picked    = @('ByPerson', 'ByDevice')
            Heading   = 'Connections, newest first'
            Filter    = '=IIf(Fields!Section.Value <> "Session", 0, IIf(Parameters!Show.Value = "Sessions", Fields!IsSession.Value, IIf(Parameters!Show.Value = "Now", Fields!IsNow.Value, IIf(Parameters!Show.Value = "NoEnd", Fields!IsNoEnd.Value, IIf(Parameters!Show.Value = "Failed", Fields!IsFailed.Value, 1)))))'
            EmptyText = 'Nothing fits these choices. If the whole report is empty, your role may not be allowed to read status messages.'
            Columns   = @(
                @{ Field = 'EventAt';      Header = 'When';       Format = 'g'; Width = 1.3 }
                @{ Field = 'EndedAt';      Header = 'Ended';      Format = 't'; Width = 0.75 }
                @{ Field = 'Length';       Header = 'Length';     Width = 0.85 }
                @{ Field = 'Who';          Header = 'Who';        Width = 1.35 }
                @{ Field = 'FromComputer'; Header = 'From';       Width = 1.3 }
                @{ Field = 'Device';       Header = 'Device';     Width = 1.3
                   Drill = @{ Report = 'Device one-pager'; When = '=Not IsNothing(Fields!SiteName.Value)'; Params = @{ DeviceName = '=Fields!SiteName.Value' } } }
                @{ Field = 'Result';       Header = 'Result';     Width = 1.15; Tone = @{ Bad = 'Failed*'; Warn = 'No end recorded', 'May still be connected', 'Under 30 s*' } }
                @{ Field = 'LastUser';     Header = 'Last user';  Width = 1.35 }
                @{ Field = 'OnlineNow';    Header = 'Online now'; Width = 0.65 }
            )
        }
    )
}
