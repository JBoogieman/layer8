# BitLocker and TPM: encryption and its hardware. Build-Layer8Reports.ps1 turns this into Rdl\BitLocker and TPM.rdl.
@{
    Name        = 'BitLocker and TPM'
    Description = 'BitLocker on each device''s Windows drive, with its TPM, Secure Boot and firmware.'
    Help        = @(
        'BitLocker comes from ConfigMgr BitLocker management, or from the Encryptable Volume inventory class. With neither it says no data.'
        'This report never shows recovery keys.'
    )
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
            List      = $true
            Query     = 'BitLockerAndTpm\Devices.sql'
            Heading   = 'Devices'
            EmptyText = 'No devices match this filter in this collection.'
            Columns   = @(
                @{ Field = 'Device'; Header = 'Device'; Width = 1.3
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Field = 'WindowsDrive';     Header = 'Drive';        Width = 0.6 }
                @{ Field = 'BitLocker';        Header = 'BitLocker';    Width = 0.85; Tone = @{ Bad = 'Off'; Good = 'On' } }
                @{ Field = 'EncryptionMethod'; Header = 'Method';       Width = 1 }
                @{ Field = 'Conversion';       Header = 'Encryption';   Width = 0.95 }
                @{ Field = 'PolicyCompliant';  Header = 'Meets policy'; Width = 0.8; Tone = @{ Bad = 'No' } }
                @{ Field = 'Source';           Header = 'From';         Width = 1.4 }
                @{ Field = 'Tpm';              Header = 'TPM';          Width = 0.8; Tone = @{ Warn = 'None found', '1.2' } }
                @{ Field = 'TpmState';         Header = 'TPM state';    Width = 0.7 }
                @{ Field = 'SecureBoot';       Header = 'Secure Boot';  Width = 0.7; Tone = @{ Warn = 'Off' } }
                @{ Field = 'Firmware';         Header = 'Firmware';     Width = 0.9; Tone = @{ Warn = 'Legacy BIOS' } }
            )
        }
    )
}
