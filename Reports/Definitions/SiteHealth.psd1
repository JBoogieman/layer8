# Site health: components, site systems and the backup. Build-Layer8Reports.ps1 turns this into Rdl\Site health.rdl.
@{
    Name        = 'Site health'
    Description = 'What needs a look on the site''s own servers: components with errors or warnings since midnight, site system roles and their disk space, the site backup, and the errors written most in the last 7 days. Covers the whole site. Only people whose ConfigMgr role can read the site see anything here. Component and site system times are the site server''s own.'
    Scope       = 'Site'
    Parameters  = @(
        @{ Name = 'Show'; Prompt = 'Show'; Default = 'Problems'
           Values = @(@('Problems', 'Problems only'), @('All', 'Everything')) }
    )
    DataSets    = @(
        @{
            Name  = 'Parts'
            Query = 'SiteHealth\Parts.sql'
            Show  = 'Tiles'
            Tiles = @(
                @{ Name = 'Critical';   Expr = 'Sum(Fields!IsCritical.Value, "Parts")'; Caption = 'Critical'; Target = 0; Amber = 0; LowerIsBetter = $true }
                @{ Name = 'Warning';    Expr = 'Sum(Fields!IsWarning.Value, "Parts")'; Caption = 'Warnings'; Target = 0; Amber = 5; LowerIsBetter = $true }
                @{ Name = 'Components'; Expr = 'Sum(Fields!IsBadComponent.Value, "Parts")'; Caption = 'Components with a problem' }
                @{ Name = 'Systems';    Expr = 'Sum(Fields!IsBadSystem.Value, "Parts")'; Caption = 'Site system roles with a problem' }
                @{ Name = 'Backup';     Expr = 'Max(Fields!BackupDays.Value, "Parts")'; Caption = 'Days since the site backup'; Target = 2; Amber = 7; LowerIsBetter = $true; NoData = 'none' }
            )
        }
        @{
            Name      = 'List'
            Source    = 'Parts'
            Heading   = 'Components, site systems and backup'
            Filter    = '=IIf(Parameters!Show.Value = "All" Or Fields!Level.Value > 0 Or Fields!Status.Value = "Never run", 1, 0)'
            EmptyText = 'No problems found, or your ConfigMgr role can''t read the site.'
            Columns   = @(
                @{ Field = 'Part';      Header = 'Part';          Width = 0.95 }
                @{ Field = 'Name';      Header = 'Name';          Width = 2.5 }
                @{ Field = 'Server';    Header = 'Server';        Width = 1.4 }
                @{ Field = 'Status';    Header = 'Status';        Width = 0.75 }
                @{ Field = 'Problem';   Header = 'What''s wrong'; Width = 1.5 }
                @{ Field = 'Errors';    Header = 'Errors';        Format = 'N0'; Width = 0.55 }
                @{ Field = 'Warnings';  Header = 'Warnings';      Format = 'N0'; Width = 0.7 }
                @{ Field = 'FreeShare'; Header = 'Free';          Format = 'P0'; Width = 0.5 }
                @{ Field = 'LastSeen';  Header = 'Last seen';     Format = 'g'; Width = 1.1 }
            )
        }
        @{
            Name      = 'Errors'
            Query     = 'SiteHealth\Errors.sql'
            Heading   = 'Errors written most, last 7 days'
            Note      = 'Look a message ID up in the console: Monitoring, System Status, Status Message Queries.'
            EmptyText = 'No errors from the site''s components in the last 7 days, or your role can''t read status messages.'
            Columns   = @(
                @{ Field = 'Component'; Header = 'Component';  Width = 3.2 }
                @{ Field = 'Server';    Header = 'Server';     Width = 2.0 }
                @{ Field = 'MessageID'; Header = 'Message ID'; Width = 1.0 }
                @{ Field = 'Times';     Header = 'Times';      Format = 'N0'; Width = 0.8 }
                @{ Field = 'LastSeen';  Header = 'Last seen';  Format = 'g'; Width = 1.4 }
            )
        }
    )
}
