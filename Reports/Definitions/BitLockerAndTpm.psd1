# BitLocker and TPM: encryption and its hardware. Build-Layer8Reports.ps1 turns this into Rdl\BitLocker and TPM.rdl.
@{
    Name        = 'BitLocker and TPM'
    Description = 'BitLocker on each device''s Windows drive, and its TPM, Secure Boot and firmware. BitLocker comes from ConfigMgr BitLocker management, or the Encryptable Volume inventory class; with neither it says no data. Never shows recovery keys.'
    Parameters  = @(
        @{ Name = 'Filter'; Prompt = 'Show'; Default = 'All'
           Values = @(@('All', 'All devices'), @('NotProtected', 'BitLocker off'), @('NoData', 'No BitLocker data')) }
    )
    DataSets    = @(
        @{
            Name  = 'Tiles'
            Query = 'BitLockerAndTpm\Tiles.sql'
            Show  = 'Tiles'
            Tiles = @(
                @{ Field = 'Devices'; Caption = 'Devices'; Drill = @{ Self = @{ Filter = 'All' } } }
                @{ Field = 'BitLockerPercent'; Caption = 'BitLocker on (target 100%)'; OfField = 'BitLockerReporting'; Format = '0.0'; Suffix = '%'; Target = 100; Amber = 90 }
                @{ Field = 'NotProtected'; Caption = 'BitLocker off'; Target = 0; Amber = 5; LowerIsBetter = $true
                   Drill = @{ Report = 'BitLocker and TPM'; Params = @{ CollID = '=Parameters!CollID.Value'; Filter = 'NotProtected' } } }
                @{ Field = 'NoBitLockerData'; Caption = 'No BitLocker data'
                   Drill = @{ Report = 'BitLocker and TPM'; Params = @{ CollID = '=Parameters!CollID.Value'; Filter = 'NoData' } } }
                @{ Field = 'Tpm20Percent'; Caption = 'TPM 2.0 (target 100%)'; Format = '0.0'; Suffix = '%'; Target = 100; Amber = 90 }
            )
        }
        @{
            Name      = 'Devices'
            Query     = 'BitLockerAndTpm\Devices.sql'
            Heading   = 'Devices'
            EmptyText = 'No devices match this filter in this collection.'
            Columns   = @(
                @{ Field = 'Device'; Header = 'Device'; Width = 1.4
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Field = 'WindowsDrive';     Header = 'Drive';        Width = 0.5 }
                @{ Field = 'BitLocker';        Header = 'BitLocker';    Width = 0.8 }
                @{ Field = 'EncryptionMethod'; Header = 'Method';       Width = 1.1 }
                @{ Field = 'Conversion';       Header = 'Encryption';   Width = 1.0 }
                @{ Field = 'PolicyCompliant';  Header = 'Meets policy'; Width = 0.8 }
                @{ Field = 'Source';           Header = 'From';         Width = 1.2 }
                @{ Field = 'Tpm';              Header = 'TPM';          Width = 0.8 }
                @{ Field = 'TpmState';         Header = 'TPM state';    Width = 0.8 }
                @{ Field = 'SecureBoot';       Header = 'Secure Boot';  Width = 0.7 }
                @{ Field = 'Firmware';         Header = 'Firmware';     Width = 0.9 }
            )
        }
    )
}
