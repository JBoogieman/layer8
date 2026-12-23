# Client health trend: active and healthy clients day by day. Build-Layer8Reports.ps1 turns this into Rdl\Client health trend.rdl.
@{
    Name        = 'Client health trend'
    Description = 'Whether clients in the collection are getting healthier or worse: active clients, and clients passing their checks, day by day for as long as the site keeps client status (31 days unless changed in Client Status Settings).'
    DataSets    = @(
        @{
            Name  = 'Days'
            Query = 'ClientHealthTrend\Days.sql'
            Show  = 'Tiles'
            Tiles = @(
                @{ Name = 'Devices'; Expr = 'First(Fields!Clients.Value, "Days")'; Caption = 'Clients on the newest day'; Format = 'N0' }
                @{ Name = 'Active'; Expr = 'First(Fields!ActiveShare.Value, "Days")'; Caption = 'Active'; Format = '0.0%'; Target = 0.95; Amber = 0.85 }
                @{ Name = 'ActiveChange'; Expr = 'First(Fields!ActiveChange.Value, "Days")'; Caption = 'Active, change since the oldest day'; Format = '+0.0%;-0.0%;0.0%' }
                @{ Name = 'Healthy'; Expr = 'First(Fields!HealthyShare.Value, "Days")'; Caption = 'Passing their checks'; Format = '0.0%'; Target = 0.95; Amber = 0.85 }
                @{ Name = 'HealthyChange'; Expr = 'First(Fields!HealthyChange.Value, "Days")'; Caption = 'Passing, change since the oldest day'; Format = '+0.0%;-0.0%;0.0%' }
            )
        }
        @{
            Name   = 'ActiveLine'
            Source = 'Days'
            Show   = 'Line'
            Filter = '=IIf(Fields!Part.Value = "Chart", 1, 0)'
            Chart  = @{ Title = 'Active clients, every third day (%)'; Category = '=Format(Fields!Day.Value, "MMM d")'; Value = 'ActivePercent'; Format = '0'; Max = 100
                        Empty = 'No client status history for this collection' }
        }
        @{
            Name   = 'HealthyLine'
            Source = 'Days'
            Show   = 'Line'
            Filter = '=IIf(Fields!Part.Value = "Chart", 1, 0)'
            Chart  = @{ Title = 'Clients passing their checks, every third day (%)'; Category = '=Format(Fields!Day.Value, "MMM d")'; Value = 'HealthyPercent'; Format = '0'; Max = 100
                        Empty = 'No client status history for this collection' }
        }
        @{
            Name      = 'Table'
            Source    = 'Days'
            Heading   = 'Day by day'
            Note      = 'Shares are out of active and inactive clients. Active means the client contacted the site within the days set in Client Status Settings.'
            Filter    = '=IIf(Fields!Part.Value = "Table", 1, 0)'
            EmptyText = 'The site has no client status history for this collection. Pick All Desktop and Server Clients, or look in the console under Monitoring, Client Status.'
            Columns   = @(
                @{ Field = 'Day'; Header = 'Day'; Format = 'd'; Width = 1.1 }
                @{ Field = 'Clients'; Header = 'Clients'; Format = 'N0'; Width = 0.8 }
                @{ Field = 'ClientsActive'; Header = 'Active'; Format = 'N0'; Width = 0.8 }
                @{ Field = 'ClientsInactive'; Header = 'Inactive'; Format = 'N0'; Width = 0.8 }
                @{ Field = 'ActiveShare'; Header = 'Active'; Format = '0.0%'; Width = 0.7 }
                @{ Field = 'HealthyShare'; Header = 'Passing checks'; Format = '0.0%'; Width = 0.9 }
                @{ Field = 'ClientsUnhealthy'; Header = 'Failing checks'; Format = 'N0'; Width = 0.9 }
                @{ Field = 'ClientsHealthUnknown'; Header = 'Not checked'; Format = 'N0'; Width = 0.8 }
                @{ Field = 'PolicyShare'; Header = 'Asked for policy'; Format = '0.0%'; Width = 0.9 }
                @{ Field = 'HeartbeatShare'; Header = 'Heartbeat'; Format = '0.0%'; Width = 0.8 }
                @{ Field = 'InventoryShare'; Header = 'Hardware inventory'; Format = '0.0%'; Width = 0.9 }
            )
        }
    )
}
