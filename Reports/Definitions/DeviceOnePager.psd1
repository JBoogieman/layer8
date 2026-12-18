# Device one-pager: everything about one device. Build-Layer8Reports.ps1 turns this into Rdl\Device one-pager.rdl.
@{
    Name        = 'Device one-pager'
    Description = 'Everything ConfigMgr knows about one device on one page. Type its name.'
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
                @{ Field = 'PrimaryUser';      Label = 'Primary user' }
                @{ Field = 'LastUser';         Label = 'Last signed-in user' }
                @{ Field = 'TopConsoleUser';   Label = 'Top console user' }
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
                @{ Field = 'Collections';      Label = 'Collections it is in'; Format = 'N0' }
                @{ Field = 'Programs';         Label = 'Installed programs'; Format = 'N0' }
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
                @{ Field = 'BitLocker';   Header = 'BitLocker';   Width = 0.9 }
            )
        }
        @{
            Name      = 'Battery'
            Query     = 'DeviceOnePager\Battery.sql'
            Heading   = 'Battery'
            Note      = 'Health is what the battery holds now over what it held new. Worn under 60%, watch under 80%. Lost: points in the last 90 days.'
            EmptyText = 'No battery reported: a desktop or virtual machine, or battery wear isn''t collected (Reports\Inventory\Battery-Health.mof).'
            Columns   = @(
                @{ Field = 'Status';        Header = 'Status';   Width = 0.9 }
                @{ Field = 'Health';        Header = 'Health %'; Format = '0'; Width = 0.7 }
                @{ Field = 'FullWh';        Header = 'Holds Wh'; Format = '0.0'; Width = 0.7 }
                @{ Field = 'DesignWh';      Header = 'New Wh';   Format = '0.0'; Width = 0.65 }
                @{ Field = 'Lost';          Header = 'Lost (pts)'; Format = '0.0'; Width = 0.7 }
                @{ Field = 'Cycles';        Header = 'Cycles';   Format = 'N0'; Width = 0.6 }
                @{ Field = 'BatteryMaker';  Header = 'Battery maker'; Width = 1.1 }
                @{ Field = 'BatterySerial'; Header = 'Battery serial'; Width = 1.1 }
                @{ Field = 'Inventoried';   Header = 'Inventoried'; Format = 'd'; Width = 0.8 }
            )
        }
    )
}
