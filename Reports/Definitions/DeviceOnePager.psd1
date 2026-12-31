# Device one-pager: everything about one device. Build-Layer8Reports.ps1 turns this into Rdl\Device one-pager.rdl.
@{
    Name        = 'Device one-pager'
    Description = 'Everything ConfigMgr knows about one device, on one page.'
    Scope       = 'Device'
    DataAsOf    = @{ DataSet = 'Identity'; Field = 'LastHardwareInventory'; Label = 'Last hardware inventory' }
    DataSets    = @(
        @{
            Name       = 'Identity'
            Query      = 'DeviceOnePager\Identity.sql'
            Show       = 'Properties'
            Heading    = 'Device'
            EmptyText  = 'No device by that name that you can see. Check the spelling, or ask for access to a collection it is in.'
            Properties = @(
                @{ Field = 'Device';           Label = 'Name' }
                @{ Field = 'Domain';           Label = 'Domain' }
                @{ Field = 'Manufacturer';     Label = 'Manufacturer' }
                @{ Field = 'Model';            Label = 'Model' }
                @{ Field = 'SerialNumber';     Label = 'Serial number' }
                @{ Field = 'OperatingSystem';  Label = 'Windows' }
                @{ Field = 'Build';            Label = 'Build' }
                @{ Field = 'WindowsInstalled'; Label = 'Windows installed'; Format = 'd' }
                @{ Field = 'LastBoot';         Label = 'Last boot'; Format = 'g' }
                @{ Field = 'MemoryGB';         Label = 'Memory (GB)'; Format = '0.0' }
                @{ Field = 'PrimaryUser';      Label = 'Primary user'; User = $true }
                @{ Field = 'LastUser';         Label = 'Last signed-in user'; User = $true }
                @{ Field = 'TopConsoleUser';   Label = 'Top console user'; User = $true }
                @{ Field = 'Client';           Label = 'ConfigMgr client' }
                @{ Field = 'ClientVersion';    Label = 'Client version' }
                @{ Field = 'ClientState';      Label = 'Client state' }
                @{ Field = 'LastActive';       Label = 'Last active'; Format = 'g' }
                @{ Field = 'LastPolicyRequest'; Label = 'Last policy request'; Format = 'g' }
                @{ Field = 'LastSoftwareInventory'; Label = 'Last software inventory'; Format = 'g' }
                @{ Field = 'LastHeartbeat';    Label = 'Last heartbeat'; Format = 'g' }
                @{ Field = 'Firmware';         Label = 'Firmware' }
                @{ Field = 'SecureBoot';       Label = 'Secure Boot' }
                @{ Field = 'TpmVersion';       Label = 'TPM version' }
                @{ Field = 'BitLockerWindowsDrive'; Label = 'BitLocker (Windows drive)' }
                @{ Field = 'Collections';      Label = 'Collections it is in'; Format = 'N0'; Drill = @{ Report = 'Device details'; Params = @{ DeviceName = '=Parameters!DeviceName.Value'; RecordID = '=Parameters!RecordID.Value'; Part = 'Collections' } } }
                @{ Field = 'Programs';         Label = 'Installed programs'; Format = 'N0'; Drill = @{ Report = 'Device details'; Params = @{ DeviceName = '=Parameters!DeviceName.Value'; RecordID = '=Parameters!RecordID.Value'; Part = 'Programs' } } }
            )
        }
        @{
            Name  = 'More'
            Show  = 'Strip'
            Links = @(
                @{ Text = 'Programs it ran'; Drill = @{ Report = 'Device details'; Params = @{ DeviceName = '=Parameters!DeviceName.Value'; RecordID = '=Parameters!RecordID.Value'; Part = 'Used' } } }
                @{ Text = 'Updates missing'; Drill = @{ Report = 'Device details'; Params = @{ DeviceName = '=Parameters!DeviceName.Value'; RecordID = '=Parameters!RecordID.Value'; Part = 'Missing' } } }
                @{ Text = 'Updates installed'; Drill = @{ Report = 'Device details'; Params = @{ DeviceName = '=Parameters!DeviceName.Value'; RecordID = '=Parameters!RecordID.Value'; Part = 'Updates' } } }
                @{ Text = 'App deployments'; Drill = @{ Report = 'Device details'; Params = @{ DeviceName = '=Parameters!DeviceName.Value'; RecordID = '=Parameters!RecordID.Value'; Part = 'Apps' } } }
                @{ Text = 'Services'; Drill = @{ Report = 'Device details'; Params = @{ DeviceName = '=Parameters!DeviceName.Value'; RecordID = '=Parameters!RecordID.Value'; Part = 'Services' } } }
                @{ Text = 'Startup programs'; Drill = @{ Report = 'Device details'; Params = @{ DeviceName = '=Parameters!DeviceName.Value'; RecordID = '=Parameters!RecordID.Value'; Part = 'Startup' } } }
                @{ Text = 'Who signed in'; Drill = @{ Report = 'Device details'; Params = @{ DeviceName = '=Parameters!DeviceName.Value'; RecordID = '=Parameters!RecordID.Value'; Part = 'People' } } }
            )
        }
        @{
            Name      = 'Disks'
            Query     = 'DeviceOnePager\Disks.sql'
            Heading   = 'Disks'
            EmptyText = 'No disk inventory for this device.'
            Columns   = @(
                @{ Field = 'Drive';       Header = 'Drive';       Width = 0.7 }
                @{ Field = 'Label';       Header = 'Label';       Width = 1.6 }
                @{ Field = 'FileSystem';  Header = 'File system'; Width = 1.0 }
                @{ Field = 'SizeGB';      Header = 'Size GB';     Format = 'N1'; Width = 1.0 }
                @{ Field = 'FreeGB';      Header = 'Free GB';     Format = 'N1'; Width = 1.0 }
                @{ Field = 'FreePercent'; Header = 'Free %';      Format = '0.0'; Width = 0.8 }
                @{ Field = 'BitLocker';   Header = 'BitLocker';   Width = 0.9; Tone = @{ Bad = 'Off'; Good = 'On' } }
            )
        }
        @{
            # No heading: two property lines keep the report on one printed page (a table pushed it to two).
            Name       = 'Battery'
            Query      = 'DeviceOnePager\Battery.sql'
            Show       = 'Properties'
            Properties = @(
                @{ Field = 'Battery';      Label = 'Battery' }
                @{ Field = 'BatteryTrend'; Label = 'Battery trend' }
            )
        }
    )
}
