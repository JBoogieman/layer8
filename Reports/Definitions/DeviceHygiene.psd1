# Device hygiene: records to clean up before other numbers can be trusted. Build-Layer8Reports.ps1 turns this into Rdl\Device hygiene.rdl.
@{
    Name        = 'Device hygiene'
    Description = 'Device records that need a look: no client, obsolete, duplicate, inactive, or silent for too long.'
    Help        = @(
        'Duplicate: the same name or serial number on more than one record, counted across the whole site.'
        'A finding is a lead, not a verdict: a rebuilt PC keeps its old record until the site''s cleanup tasks remove it.'
    )
    Parameters  = @(
        @{ Name = 'Show'; Prompt = 'Show'; Default = 'All'
           Values = @(@('All', 'Every record with an issue'), @('NoClient', 'No client'), @('Duplicates', 'Duplicate names or serials'), @('Stale', 'Inactive or no contact'), @('Obsolete', 'Obsolete or decommissioned')) }
        @{ Name = 'Days'; Prompt = 'No contact means'; Default = '90'
           Values = @(@('30', '30 days'), @('60', '60 days'), @('90', '90 days'), @('180', '180 days')) }
    )
    DataSets    = @(
        @{
            Name  = 'Records'
            Query = 'DeviceHygiene\Records.sql'
            Show  = 'Tiles'
            Tiles = @(
                @{ Name = 'Records';   Expr = 'CountRows("Records")'; Caption = 'Records with an issue'; Target = 0; Amber = 100; LowerIsBetter = $true; Drill = @{ Self = @{ Show = 'All' } } }
                @{ Name = 'NoClient';  Expr = 'Sum(Fields!IsNoClient.Value, "Records")'; Caption = 'No client'; Drill = @{ Self = @{ Show = 'NoClient' } } }
                @{ Name = 'Dupes';     Expr = 'Sum(Fields!IsDuplicate.Value, "Records")'; Caption = 'Duplicate name or serial'; Drill = @{ Self = @{ Show = 'Duplicates' } } }
                @{ Name = 'Stale';     Expr = 'Sum(Fields!IsStale.Value, "Records")'; Caption = 'Inactive or no contact'; Drill = @{ Self = @{ Show = 'Stale' } } }
                @{ Name = 'Obsolete';  Expr = 'Sum(Fields!IsObsolete.Value, "Records")'; Caption = 'Obsolete or decommissioned'; Drill = @{ Self = @{ Show = 'Obsolete' } } }
            )
        }
        @{
            Name      = 'List'
            List      = $true
            Source    = 'Records'
            Heading   = 'Records'
            Filter    = '=IIf(Parameters!Show.Value = "NoClient", Fields!IsNoClient.Value, IIf(Parameters!Show.Value = "Duplicates", Fields!IsDuplicate.Value, IIf(Parameters!Show.Value = "Stale", Fields!IsStale.Value, IIf(Parameters!Show.Value = "Obsolete", Fields!IsObsolete.Value, 1))))'
            EmptyText = 'No record in this collection has this issue.'
            Columns   = @(
                @{ Field = 'Device'; Header = 'Device'; Width = 1.2
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value'; RecordID = '=Fields!ResourceID.Value & ""' } } }
                @{ Field = 'Issues';      Header = 'Issues';        Width = 2.6 }
                @{ Field = 'LastActive';  Header = 'Last active';   Format = 'd'; Width = 0.9; Hover = 'g' }
                @{ Field = 'ADLastLogon'; Header = 'AD sign-in';    Format = 'd'; Width = 0.9 }
                @{ Field = 'Created';     Header = 'Created';       Format = 'd'; Width = 0.8 }
                @{ Field = 'Serial';      Header = 'Serial';        Width = 1.2 }
                @{ Field = 'Kind';        Header = 'Kind';          Width = 0.85 }
                @{ Field = 'Domain';      Header = 'Domain';        Width = 0.75 }
                @{ Field = 'ResourceID';  Header = 'Resource ID';   Width = 0.8 }
            )
        }
    )
}
