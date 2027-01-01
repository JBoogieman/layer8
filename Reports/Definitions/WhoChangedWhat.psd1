# Who changed what: changes made in the console, by person. Build-Layer8Reports.ps1 turns this into Rdl\Who changed what.rdl.
@{
    Name        = 'Who changed what'
    Description = 'What people created, changed, deployed or deleted in ConfigMgr, newest first.'
    Help        = @(
        'From the site''s own audit messages, for the whole site: the newest 5,000.'
        'Changes made by scripts count too, and the site makes a few itself (NT AUTHORITY\SYSTEM). One click in the console can write several messages.'
        'A type this report doesn''t know shows its message number.'
        'Person at the top takes part of a name; leave it blank for all.'
    )
    Scope       = 'Site'
    Parameters  = @(
        @{ Name = 'Days'; Prompt = 'In the last'; Default = '7'
           Values = @(@('1', '1 day'), @('7', '7 days'), @('30', '30 days'), @('90', '90 days'), @('180', '180 days')) }
        @{ Name = 'Who'; Prompt = 'Person'; Default = ''; AllowBlank = $true }
        @{ Name = 'Show'; Prompt = 'Show'; Default = 'All'
           Values = @(@('All', 'Every change'), @('Deletes', 'Deletions'), @('Deployments', 'Deployments'), @('Settings', 'Settings')) }
    )
    DataSets    = @(
        @{
            Name  = 'Changes'
            Query = 'WhoChangedWhat\Changes.sql'
            Show  = 'Tiles'
            Tiles = @(
                @{ Name = 'All';         Expr = 'CountRows("Changes")'; Caption = 'Changes'; Drill = @{ Self = @{ Show = 'All' } } }
                @{ Name = 'People';      Expr = 'CountDistinct(Fields!Who.Value, "Changes")'; Caption = 'Accounts that made them' }
                @{ Name = 'Deletes';     Expr = 'Sum(Fields!IsDelete.Value, "Changes")'; Caption = 'Deletions'; NoData = '0'; Drill = @{ Self = @{ Show = 'Deletes' } } }
                @{ Name = 'Deployments'; Expr = 'Sum(Fields!IsDeployment.Value, "Changes")'; Caption = 'Deployment changes'; NoData = '0'; Drill = @{ Self = @{ Show = 'Deployments' } } }
                @{ Name = 'Settings';    Expr = 'Sum(Fields!IsSettings.Value, "Changes")'; Caption = 'Site, client and security settings'; NoData = '0'; Drill = @{ Self = @{ Show = 'Settings' } } }
            )
        }
        @{
            Name    = 'ByPerson'
            Source  = 'Changes'
            Show    = 'Grouped'
            Heading = 'By person'
            Details = $false
            EmptyText = 'No changes in this time.'
            Pick      = $true
            Groups  = @(@{ Field = 'Who'; Sort = '=Count(Fields!MessageID.Value)'; Descending = $true })
            Columns = @(
                @{ Key = 'Person';         Header = 'Person';      Width = 3.0 }
                @{ Key = 'Count';          Header = 'Changes';     Format = 'N0'; Agg = 'Count'; Width = 0.9; Set = @{ Show = 'All' } }
                @{ Field = 'IsDelete';     Header = 'Deletions';   Format = 'N0'; Agg = 'Sum'; Width = 0.9; Set = @{ Show = 'Deletes' } }
                @{ Field = 'IsDeployment'; Header = 'Deployments'; Format = 'N0'; Agg = 'Sum'; Width = 1.05; Set = @{ Show = 'Deployments' } }
                @{ Field = 'IsSettings';   Header = 'Settings';    Format = 'N0'; Agg = 'Sum'; Width = 0.9; Set = @{ Show = 'Settings' } }
                @{ Field = 'ChangedAt';    Header = 'Last change'; Format = 'g'; Agg = 'Max'; Width = 1.4 }
            )
        }
        @{
            Name      = 'List'
            List      = $true
            Source    = 'Changes'
            Heading   = 'Changes, newest first'
            Filter    = '=IIf(Parameters!Show.Value = "Deletes", Fields!IsDelete.Value, IIf(Parameters!Show.Value = "Deployments", Fields!IsDeployment.Value, IIf(Parameters!Show.Value = "Settings", Fields!IsSettings.Value, 1)))'
            EmptyText = 'No changes fit. ConfigMgr shows these only to people whose role can read status messages.'
            Picked    = 'ByPerson'
            Columns   = @(
                @{ Field = 'ChangedAt'; Header = 'When';       Format = 'g'; Width = 1.3 }
                @{ Field = 'Who';       Header = 'Who';        Width = 1.5 }
                @{ Field = 'Did';       Header = 'Did';        Width = 0.95; Tone = @{ Bad = 'Deleted' } }
                @{ Field = 'Kind';      Header = 'To a';       Width = 1.0 }
                @{ Field = 'Item';      Header = 'Item';       Width = 2.1 }
                @{ Field = 'Tool';      Header = 'With';       Width = 0.8 }
                @{ Field = 'Details';   Header = 'The message''s own words'; Width = 2.35 }
            )
        }
    )
}
