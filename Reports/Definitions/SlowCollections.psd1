# Slow collections: which cost the site the most time. Build-Layer8Reports.ps1 turns this into Rdl\Slow collections.rdl.
@{
    Name        = 'Slow collections'
    Description = 'How long the site takes to work out each collection''s members, and what would make it cheaper.'
    Help        = @(
        'Times are from each collection''s last run and move with how busy the site is.'
        'Incremental ones are checked every few minutes, so Microsoft advises about 200 at most.'
        'It covers the whole site and lists the collections your role can see.'
    )
    Scope       = 'Site'
    Parameters  = @(
        @{ Name = 'Seconds'; Prompt = 'Slow means'; Default = '10'
           Values = @(@('5', '5 seconds or more'), @('10', '10 seconds or more'), @('30', '30 seconds or more'), @('60', '1 minute or more')) }
        @{ Name = 'Show'; Prompt = 'Show'; Default = 'All'
           Values = @(@('All', 'All collections'), @('Slow', 'Slow ones'), @('Inc', 'Incremental ones'), @('Idle', 'Incremental, no change in 90 days'), @('Advice', 'Ones to change')) }
    )
    DataSets    = @(
        @{
            Name  = 'Collections'
            Query = 'SlowCollections\Collections.sql'
            Show  = 'Tiles'
            Tiles = @(
                @{ Name = 'All';     Expr = 'CountRows("Collections")'; Caption = 'Collections'; Drill = @{ Self = @{ Show = 'All' } } }
                @{ Name = 'Slow';    Expr = 'Sum(Fields!IsSlow.Value, "Collections")'; Caption = 'Slow'; Target = 0; Amber = 10; LowerIsBetter = $true; Drill = @{ Self = @{ Show = 'Slow' } } }
                @{ Name = 'Inc';     Expr = 'Sum(Fields!IsInc.Value, "Collections")'; Caption = 'Incremental (about 200 at most)'; Target = 200; Amber = 300; LowerIsBetter = $true; Drill = @{ Self = @{ Show = 'Inc' } } }
                @{ Name = 'Round';   Expr = 'Sum(Fields!IncSeconds.Value, "Collections")'; Caption = 'Seconds to run every incremental one'; NoData = 'none'; Drill = @{ Self = @{ Show = 'Inc' } } }
                @{ Name = 'Idle';    Expr = 'Sum(Fields!IsIdleInc.Value, "Collections")'; Caption = 'Incremental, no change in 90 days'; Target = 0; Amber = 25; LowerIsBetter = $true; Drill = @{ Self = @{ Show = 'Idle' } } }
            )
        }
        @{
            Name      = 'List'
            List      = $true
            Source    = 'Collections'
            Heading   = 'Collections, slowest first'
            Filter    = '=IIf(Parameters!Show.Value = "Slow", Fields!IsSlow.Value, IIf(Parameters!Show.Value = "Inc", Fields!IsInc.Value, IIf(Parameters!Show.Value = "Idle", Fields!IsIdleInc.Value, IIf(Parameters!Show.Value = "Advice", IIf(Fields!Advice.Value = "" Or Fields!Advice.Value = "ConfigMgr''s own", 0, 1), 1))))'
            EmptyText = 'No collection fits.'
            Columns   = @(
                @{ Field = 'CollectionName'; Header = 'Collection';       Width = 1.6; Drill = @{ Report = 'Client health'; When = '=Fields!Kind.Value = "Devices" And Fields!Members.Value > 0'; Params = @{ CollID = '=Fields!CollectionID.Value'; Filter = 'All' } } }
                @{ Field = 'CollectionID';   Header = 'ID';               Width = 0.75 }
                @{ Field = 'Kind';           Header = 'Of';               Width = 0.65 }
                @{ Field = 'Members';        Header = 'Members';          Format = 'N0'; Width = 0.85 }
                @{ Field = 'FullSeconds';    Header = 'Full, seconds';    Format = 'N1'; Width = 0.75 }
                @{ Field = 'IncSeconds';     Header = 'Incremental, seconds'; Format = 'N1'; Width = 1.05 }
                @{ Field = 'Updates';        Header = 'Updates by';       Width = 0.85 }
                @{ Field = 'LimitedTo';      Header = 'Limited to';       Width = 0.95 }
                @{ Field = 'LastChange';     Header = 'Members changed';  Format = 'd'; Width = 0.85 }
                @{ Field = 'Advice';         Header = 'What to do';       Width = 1.7 }
            )
        }
    )
}
