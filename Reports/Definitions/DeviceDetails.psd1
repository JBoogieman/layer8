# Device details: everything listed for one device, one list at a time. Build-Layer8Reports.ps1 turns this into Rdl\Device details.rdl.
@{
    Name        = 'Device details'
    Description = 'One device''s lists: programs, updates, app deployments, services, startup programs, collections and people.'
    Help        = @(
        'Pick a list at the top. A link in a row opens every other device with the same thing.'
    )
    Scope       = 'Device'
    Parameters  = @(
        @{ Name = 'Part'; Prompt = 'Show'; Default = 'Programs'
           Values = @(@('Programs', 'Installed programs'), @('Used', 'Programs it ran'), @('Missing', 'Updates missing'), @('Updates', 'Installed Windows updates'), @('Apps', 'App deployments'), @('Services', 'Services'), @('Startup', 'Startup programs'), @('Collections', 'Collections it is in'), @('People', 'People who signed in')) }
    )
    DataSets    = @(
        @{
            Name      = 'Programs'
            Query     = 'DeviceDetails\Lists.sql'
            ShowWhen  = @{ Part = 'Programs' }
            Heading   = '=Parameters!Part.Label'
            EmptyText = 'No programs, no hardware inventory yet, or no device by that name that you can see.'
            Columns   = @(
                @{ Field = 'Name';      Header = 'Program';   Width = 4.4; Drill = @{ Report = 'Installed software'; Params = @{ Software = '="""" & Fields!Name.Value & """"'; Filter = 'Has' } } }
                @{ Field = 'Detail';    Header = 'Version';   Width = 1.6; Drill = @{ Report = 'Installed software'; Params = @{ Software = '="""" & Fields!Name.Value & """"'; Version = '=IIf(Fields!Detail.Value & "" = "", "(none)", Fields!Detail.Value)'; Filter = 'Has' } } }
                @{ Field = 'Extra';     Header = 'Publisher'; Width = 2.6 }
                @{ Field = 'Status';    Header = 'Installed'; Width = 1.1 }
            )
        }
        @{
            Name      = 'Used'
            Source    = 'Programs'
            ShowWhen  = @{ Part = 'Used' }
            EmptyText = 'No program use for this device. It needs the Recently Used Applications class: tick it in Default Client Settings > Hardware Inventory > Set Classes.'
            Columns   = @(
                @{ Field = 'Name';   Header = 'Program';     Width = 3.4; Drill = @{ Report = 'Software usage'; Params = @{ Program = '="""" & Fields!Name.Value & """"' } } }
                @{ Field = 'Detail'; Header = 'File';        Width = 1.8 }
                @{ Field = 'At';     Header = 'Last run';    Format = 'd'; Width = 1.1 }
                @{ Field = 'Extra';  Header = 'Last run by'; Width = 2.2; User = $true }
                @{ Field = 'Number'; Header = 'Times run';   Format = 'N0'; Width = 0.9 }
            )
        }
        @{
            Name      = 'Missing'
            Source    = 'Programs'
            ShowWhen  = @{ Part = 'Missing' }
            EmptyText = 'None missing, or ConfigMgr has no update scan from this device (updates from WSUS alone or Intune).'
            Columns   = @(
                @{ Field = 'Name';   Header = 'Update';   Width = 5.6; Drill = @{ Report = 'Software updates'; Params = @{ Filter = 'All'; UpdateID = '=Fields!ItemID.Value' } } }
                @{ Field = 'Detail'; Header = 'KB';       Width = 1.0 }
                @{ Field = 'Extra';  Header = 'Severity'; Width = 1.0 }
                @{ Field = 'At';     Header = 'Released'; Format = 'd'; Width = 1.0 }
                @{ Field = 'Status'; Header = 'Deployed'; Width = 0.9 }
            )
        }
        @{
            Name      = 'Updates'
            Source    = 'Programs'
            ShowWhen  = @{ Part = 'Updates' }
            EmptyText = 'No installed updates for this device. It needs the Quick Fix Engineering class: tick it in Default Client Settings > Hardware Inventory > Set Classes.'
            Columns   = @(
                @{ Field = 'Name';   Header = 'KB';        Width = 1.4; Drill = @{ Report = 'Installed updates'; Params = @{ KB = '="""" & Fields!Name.Value & """"'; Show = 'Listed' } } }
                @{ Field = 'Detail'; Header = 'Kind';      Width = 2.4 }
                @{ Field = 'At';     Header = 'Installed'; Format = 'd'; Width = 1.2 }
            )
        }
        @{
            Name      = 'Apps'
            Source    = 'Programs'
            ShowWhen  = @{ Part = 'Apps' }
            EmptyText = 'No application is deployed to this device.'
            Columns   = @(
                @{ Field = 'Name';   Header = 'App';         Width = 3.4; Drill = @{ Report = 'Application deployments'; Params = @{ CollID = '=Fields!Extra.Value'; AssignmentID = '=Fields!ItemID.Value'; Filter = 'All' } } }
                @{ Field = 'Detail'; Header = 'Deployed to'; Width = 3.0 }
                @{ Field = 'Status'; Header = 'State';       Width = 1.8; Tone = @{ Bad = 'Failed'; Warn = 'Requirements not met'; Good = 'Installed' } }
            )
        }
        @{
            Name      = 'Services'
            Source    = 'Programs'
            ShowWhen  = @{ Part = 'Services' }
            EmptyText = 'No services in inventory for this device.'
            Columns   = @(
                @{ Field = 'Name';   Header = 'Service';    Width = 3.8 }
                @{ Field = 'ItemID'; Header = 'Short name'; Width = 2.2 }
                @{ Field = 'Detail'; Header = 'Starts';     Width = 0.9 }
                @{ Field = 'Status'; Header = 'State';      Width = 0.9; Drill = @{ Report = 'Stopped services'; When = '=Fields!Status.Value <> "" And Fields!Status.Value <> "Running" And Fields!Detail.Value = "Auto"'; Params = @{ Service = '="""" & Fields!ItemID.Value & """"'; Show = 'All' } } }
                @{ Field = 'Extra';  Header = 'Runs as';    Width = 2.0 }
            )
        }
        @{
            Name      = 'Startup'
            Source    = 'Programs'
            ShowWhen  = @{ Part = 'Startup' }
            EmptyText = 'No startup programs for this device. It needs the AutoStart Software class: tick it in Default Client Settings > Hardware Inventory > Set Classes.'
            Columns   = @(
                @{ Field = 'Name';   Header = 'Program';     Width = 3.0; Drill = @{ Report = 'Startup programs'; Params = @{ Program = '="""" & Fields!Name.Value & """"' } } }
                @{ Field = 'Status'; Header = 'Publisher';   Width = 2.0 }
                @{ Field = 'Detail'; Header = 'File';        Width = 1.6 }
                @{ Field = 'Extra';  Header = 'Starts from'; Width = 3.2 }
            )
        }
        @{
            Name      = 'Collections'
            Source    = 'Programs'
            ShowWhen  = @{ Part = 'Collections' }
            EmptyText = 'In no collection you can see.'
            Columns   = @(
                @{ Field = 'Name';   Header = 'Collection'; Width = 5.0; Drill = @{ Report = 'Client health'; Params = @{ CollID = '=Fields!ItemID.Value'; Filter = 'All' } } }
                @{ Field = 'ItemID'; Header = 'ID';         Width = 1.2 }
                @{ Field = 'Number'; Header = 'Members';    Format = 'N0'; Width = 1.0 }
            )
        }
        @{
            Name      = 'People'
            Source    = 'Programs'
            ShowWhen  = @{ Part = 'People' }
            EmptyText = 'No sign-in records for this device.'
            Columns   = @(
                @{ Field = 'Name';   Header = 'Person';       Width = 3.4; User = $true }
                @{ Field = 'At';     Header = 'Last sign-in (device time)'; Format = 'g'; Width = 2.0 }
                @{ Field = 'Number'; Header = 'Sign-ins';     Format = 'N0'; Width = 1.0 }
                @{ Field = 'Detail'; Header = 'Hours signed in'; Width = 1.3 }
            )
        }
    )
}
