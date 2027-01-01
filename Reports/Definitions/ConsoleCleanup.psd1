# Console cleanup: what nothing seems to use. Build-Layer8Reports.ps1 turns this into Rdl\Console cleanup.rdl.
@{
    Name        = 'Console cleanup'
    Description = 'Empty collections, deployments aimed at nobody, and content that is deployed nowhere, across the whole site.'
    Help        = @(
        'These are leads, not a list to delete: check that no collection includes an empty one, that no client settings are deployed to it, and that nobody keeps the item for something else.'
        'Run it as a full administrator, because it only knows what your role can see.'
    )
    Scope       = 'Site'
    Parameters  = @(
        @{ Name = 'Days'; Prompt = 'Not changed for'; Default = '90'
           Values = @(@('0', 'Any time'), @('30', '30 days'), @('90', '90 days'), @('180', '180 days'), @('365', '1 year')) }
        @{ Name = 'Show'; Prompt = 'Show'; Default = 'All'
           Values = @(@('All', 'Everything'), @('Collections', 'Empty collections'), @('Deployments', 'Deployments to nobody'), @('Apps', 'Applications'), @('Packages', 'Packages'), @('TaskSequences', 'Task sequences')) }
    )
    DataSets    = @(
        @{
            Name  = 'Leftovers'
            Query = 'ConsoleCleanup\Leftovers.sql'
            Show  = 'Tiles'
            Tiles = @(
                @{ Name = 'All';           Expr = 'CountRows("Leftovers")'; Caption = 'Things to look at'; Drill = @{ Self = @{ Show = 'All' } } }
                @{ Name = 'Collections';   Expr = 'Sum(Fields!IsCollection.Value, "Leftovers")'; Caption = 'Empty collections'; NoData = '0'; Drill = @{ Self = @{ Show = 'Collections' } } }
                @{ Name = 'Deployments';   Expr = 'Sum(Fields!IsDeployment.Value, "Leftovers")'; Caption = 'Deployments to nobody'; NoData = '0'; Drill = @{ Self = @{ Show = 'Deployments' } } }
                @{ Name = 'Apps';          Expr = 'Sum(Fields!IsApp.Value, "Leftovers")'; Caption = 'Applications'; NoData = '0'; Drill = @{ Self = @{ Show = 'Apps' } } }
                @{ Name = 'Packages';      Expr = 'Sum(Fields!IsPackage.Value, "Leftovers")'; Caption = 'Packages'; NoData = '0'; Drill = @{ Self = @{ Show = 'Packages' } } }
                @{ Name = 'TaskSequences'; Expr = 'Sum(Fields!IsTaskSequence.Value, "Leftovers")'; Caption = 'Task sequences'; NoData = '0'; Drill = @{ Self = @{ Show = 'TaskSequences' } } }
            )
        }
        @{
            Name      = 'ByKind'
            Source    = 'Leftovers'
            Show      = 'Grouped'
            Heading   = 'What to look at'
            Filter    = '=IIf(Parameters!Show.Value = "Collections", Fields!IsCollection.Value, IIf(Parameters!Show.Value = "Deployments", Fields!IsDeployment.Value, IIf(Parameters!Show.Value = "Apps", Fields!IsApp.Value, IIf(Parameters!Show.Value = "Packages", Fields!IsPackage.Value, IIf(Parameters!Show.Value = "TaskSequences", Fields!IsTaskSequence.Value, 1)))))'
            EmptyText = 'Nothing fits. Either the console is tidy, or your role can''t see these items.'
            Count     = $true
            Groups    = @(@{ Field = 'Kind' })
            DetailSort = '=Fields!Changed.Value'
            Columns   = @(
                @{ Field = 'Name';    Header = 'Kind / item';   Width = 3.4 }
                @{ Key = 'Count';     Header = 'Items';         Format = 'N0'; Agg = 'Count'; Detail = ''; Width = 0.6 }
                @{ Field = 'ItemID';  Header = 'ID';            Width = 0.9 }
                @{ Field = 'Changed'; Header = 'Last changed';  Format = 'd'; Agg = 'Min'; Width = 0.95 }
                @{ Field = 'DaysOld'; Header = 'Days ago';      Format = 'N0'; Agg = 'Max'; Width = 0.75 }
                @{ Field = 'Why';     Header = 'Why it''s here'; Width = 3.4 }
            )
        }
        @{
            Name      = 'List'
            List      = 'Click'
            Source    = 'Leftovers'
            Heading   = 'What to look at'
            Filter    = '=IIf(Parameters!Show.Value = "Collections", Fields!IsCollection.Value, IIf(Parameters!Show.Value = "Deployments", Fields!IsDeployment.Value, IIf(Parameters!Show.Value = "Apps", Fields!IsApp.Value, IIf(Parameters!Show.Value = "Packages", Fields!IsPackage.Value, IIf(Parameters!Show.Value = "TaskSequences", Fields!IsTaskSequence.Value, 1)))))'
            EmptyText = 'Nothing fits. Either the console is tidy, or your role can''t see these items.'
            Columns   = @(
                @{ Field = 'Kind';    Header = 'Kind';          Width = 1.8 }
                @{ Field = 'Name';    Header = 'Item';          Width = 2.9 }
                @{ Field = 'ItemID';  Header = 'ID';            Width = 0.9 }
                @{ Field = 'Changed'; Header = 'Last changed';  Format = 'd'; Width = 0.9 }
                @{ Field = 'DaysOld'; Header = 'Days ago';      Format = 'N0'; Width = 0.7 }
                @{ Field = 'Why';     Header = 'Why it''s here'; Width = 2.8 }
            )
        }
    )
}
