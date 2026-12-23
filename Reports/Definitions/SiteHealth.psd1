# Site health: components, site systems and the backup. Build-Layer8Reports.ps1 turns this into Rdl\Site health.rdl.
@{
    Name        = 'Site health'
    Description = 'What needs a look on the site''s own servers: components with errors or warnings since midnight, site system roles and their disk space, the site backup, and the errors written most in the last 7 days. Covers the whole site. Only people whose ConfigMgr role can read the site see anything here. Component and site system times are the site server''s own.'
    Scope       = 'Site'
    Parameters  = @(
        @{ Name = 'Show'; Prompt = 'Show'; Default = 'Problems'
           Values = @(@('Problems', 'Problems only'), @('Critical', 'Critical'), @('Warning', 'Warnings'), @('Components', 'Components with a problem'), @('Systems', 'Site system roles with a problem'), @('All', 'Everything')) }
        @{ Name = 'Component'; Prompt = 'Messages from component (a click fills this in)'; Default = ''; AllowBlank = $true }
        @{ Name = 'MessageID'; Prompt = 'Message ID (blank for all)'; Default = ''; AllowBlank = $true }
    )
    DataSets    = @(
        @{
            Name  = 'Parts'
            Query = 'SiteHealth\Parts.sql'
            Show  = 'Tiles'
            Tiles = @(
                @{ Name = 'Critical';   Expr = 'Sum(Fields!IsCritical.Value, "Parts")'; Caption = 'Critical'; Target = 0; Amber = 0; LowerIsBetter = $true; Drill = @{ Self = @{ Show = 'Critical' } } }
                @{ Name = 'Warning';    Expr = 'Sum(Fields!IsWarning.Value, "Parts")'; Caption = 'Warnings'; Target = 0; Amber = 5; LowerIsBetter = $true; Drill = @{ Self = @{ Show = 'Warning' } } }
                @{ Name = 'Components'; Expr = 'Sum(Fields!IsBadComponent.Value, "Parts")'; Caption = 'Components with a problem'; Drill = @{ Self = @{ Show = 'Components' } } }
                @{ Name = 'Systems';    Expr = 'Sum(Fields!IsBadSystem.Value, "Parts")'; Caption = 'Site system roles with a problem'; Drill = @{ Self = @{ Show = 'Systems' } } }
                @{ Name = 'Backup';     Expr = 'Max(Fields!BackupDays.Value, "Parts")'; Caption = 'Days since the site backup'; Target = 2; Amber = 7; LowerIsBetter = $true; NoData = 'none' }
            )
        }
        @{
            Name      = 'List'
            Source    = 'Parts'
            Heading   = 'Components, site systems and backup'
            Filter    = '=IIf(Parameters!Show.Value = "Problems", IIf(Fields!Level.Value > 0 Or Fields!Status.Value = "Never run", 1, 0), IIf(Parameters!Show.Value = "Critical", Fields!IsCritical.Value, IIf(Parameters!Show.Value = "Warning", Fields!IsWarning.Value, IIf(Parameters!Show.Value = "Components", Fields!IsBadComponent.Value, IIf(Parameters!Show.Value = "Systems", Fields!IsBadSystem.Value, 1)))))'
            EmptyText = 'No problems found, or your ConfigMgr role can''t read the site.'
            Columns   = @(
                @{ Field = 'Part';      Header = 'Part';          Width = 0.95 }
                @{ Field = 'Name';      Header = 'Name';          Width = 2.5; Drill = @{ Self = @{ Component = '=Fields!Name.Value'; MessageID = '' }; When = '=Fields!Part.Value = "Component"' } }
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
                @{ Field = 'Component'; Header = 'Component';  Width = 3.2; Drill = @{ Self = @{ Component = '=Fields!Component.Value'; MessageID = '' } } }
                @{ Field = 'Server';    Header = 'Server';     Width = 2.0 }
                @{ Field = 'MessageID'; Header = 'Message ID'; Width = 1.0; Drill = @{ Self = @{ Component = '=Fields!Component.Value'; MessageID = '=Fields!MessageID.Value & ""' } } }
                @{ Field = 'Times';     Header = 'Times';      Format = 'N0'; Width = 0.8; Drill = @{ Self = @{ Component = '=Fields!Component.Value'; MessageID = '=Fields!MessageID.Value & ""' } } }
                @{ Field = 'LastSeen';  Header = 'Last seen';  Format = 'g'; Width = 1.4 }
            )
        }
        @{
            Name      = 'Messages'
            Query     = 'SiteHealth\Messages.sql'
            Heading   = '="Errors and warnings, last 7 days" & IIf(Parameters!Component.Value = "", "", ": " & Parameters!Component.Value & IIf(Parameters!MessageID.Value = "", "", ", message " & Parameters!MessageID.Value))'
            Note      = 'At most the newest 500. Details are the values in the message; the site keeps its sentence on the site server, not in the database.'
            EmptyText = '=IIf(Parameters!Component.Value = "", "Click a component above to see what it wrote.", "No errors or warnings from this component in the last 7 days.")'
            Columns   = @(
                @{ Field = 'WrittenAt'; Header = 'When';       Format = 'g'; Width = 1.3 }
                @{ Field = 'Severity';  Header = 'Level';      Width = 0.7 }
                @{ Field = 'MessageID'; Header = 'Message ID'; Width = 0.9 }
                @{ Field = 'Server';    Header = 'Server';     Width = 1.5 }
                @{ Field = 'Details';   Header = 'Details';    Width = 5.5 }
            )
        }
    )
}
