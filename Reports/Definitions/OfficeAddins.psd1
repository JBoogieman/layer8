# Office add-ins: add-ins in Office, which ones cause trouble, and macro use. Build-Layer8Reports.ps1 turns this into Rdl\Office add-ins.rdl.
@{
    Name        = 'Office add-ins'
    Description = 'Office add-ins: how many devices have each one, and which crash, fail to load or slow Office down.'
    Help        = @(
        'Type part of an add-in''s name for its devices. The list holds up to 300, the troublesome ones first.'
        'Starts with Office: loads every time the app opens. Load time: the average the devices recorded.'
        'Files with macros: from the documents each device has opened. Useful before blocking macros: these are the devices that will notice.'
        'Add-in finds part of an add-in or company name, for the device list. Leave it and Office app blank for all.'
    )
    Parameters  = @(
        @{ Name = 'Filter'; Prompt = 'Show'; Default = 'Other'
           Values = @(@('Other', 'Not from Microsoft'), @('Problems', 'With problems'), @('Slow', 'Over 1 second to load'), @('All', 'All add-ins')) }
        @{ Name = 'Program'; Prompt = 'Add-in'; Default = ''; AllowBlank = $true }
        @{ Name = 'App'; Prompt = 'Office app'; Default = ''; AllowBlank = $true }
    )
    DataSets    = @(
        @{
            Name      = 'Tiles'
            Query     = 'OfficeAddins\Addins.sql'
            Show      = 'Tiles'
            Tiles     = @(
                @{ Name = 'Devices'; Expr = 'Max(Fields!AllDevices.Value, "Tiles")'; Caption = 'Devices'; NoData = '-'; Drill = @{ Report = 'Client health'; Params = @{ Filter = 'All' } } }
                @{ Name = 'Reporting'; Expr = 'Max(Fields!Reporting.Value, "Tiles")'; Caption = 'Reporting add-ins'; NoData = '0' }
                @{ Name = 'OtherAddins'; Expr = 'Max(Fields!OtherAddins.Value, "Tiles")'; Caption = 'Add-ins not from Microsoft'; NoData = '0'; Drill = @{ Self = @{ Filter = 'Other'; Program = ''; App = '' } } }
                @{ Name = 'DevicesProblem'; Expr = 'Max(Fields!DevicesProblem.Value, "Tiles")'; Caption = 'With an add-in crash or failure'; Target = 0; Amber = 5; LowerIsBetter = $true; NoData = 'no data'; Drill = @{ Self = @{ Filter = 'Problems'; Program = ''; App = '' } } }
                @{ Name = 'DevicesSlow'; Expr = 'Max(Fields!DevicesSlow.Value, "Tiles")'; Caption = 'With an add-in over 1 second'; NoData = 'no data'; Drill = @{ Self = @{ Filter = 'Slow'; Program = ''; App = '' } } }
                @{ Name = 'DevicesMacros'; Expr = 'Max(Fields!DevicesMacros.Value, "Tiles")'; Caption = 'Opening files with macros'; NoData = 'no data' }
            )
        }
        @{
            Name      = 'Addins'
            List      = '=Parameters!View.Value <> "List" Or (Parameters!Program.Value = "" And (Parameters!Filter.Value = "Other" Or Parameters!Filter.Value = "All"))'
            Source    = 'Tiles'
            Heading   = '=IIf(Parameters!Filter.Value = "All", "All add-ins", IIf(Parameters!Filter.Value = "Other", "Add-ins not from Microsoft", IIf(Parameters!Filter.Value = "Slow", "Add-ins over 1 second to load", "Add-ins with crashes, failures or slow starts")))'
            Filter    = '=IIf(Fields!Section.Value = "Addin", 1, 0)'
            EmptyText = 'No add-ins to show for this choice.'
            Columns   = @(
                @{ Field = 'Addin'; Header = 'Add-in'; Width = 2.4; Drill = @{ Self = @{ App = '=Fields!OfficeApp.Value'; Program = '="""" & Fields!Addin.Value & """"' } } }
                @{ Field = 'OfficeApp'; Header = 'App'; Width = 0.9 }
                @{ Field = 'Company'; Header = 'Company'; Width = 1.5 }
                @{ Field = 'Devices'; Header = 'Devices'; Width = 0.75; Format = 'N0'
                   Drill = @{ Report = 'Office add-ins'; Params = @{ CollID = '=Parameters!CollID.Value'; Filter = '=Parameters!Filter.Value'; App = '=Fields!OfficeApp.Value'; Program = '="""" & Fields!Addin.Value & """"' } } }
                @{ Field = 'StartsWithOffice'; Header = 'Starts with Office'; Width = 1.1; Format = 'N0' }
                @{ Field = 'Versions'; Header = 'Versions'; Width = 0.8; Format = 'N0' }
                @{ Field = 'Crashes'; Header = 'Crashes'; Width = 0.75; Format = 'N0' }
                @{ Field = 'LoadFails'; Header = 'Load failures'; Width = 0.9; Format = 'N0' }
                @{ Field = 'LoadSeconds'; Header = 'Load time (s)'; Width = 0.9; Format = '0.0' }
            )
        }
        @{
            Name      = 'Macros'
            Source    = 'Tiles'
            Heading   = 'Files with macros'
            Filter    = '=IIf(Fields!Section.Value = "Docs", 1, 0)'
            EmptyText = 'No document data for these devices.'
            Columns   = @(
                @{ Field = 'OfficeApp'; Header = 'App'; Width = 2.0 }
                @{ Field = 'Devices'; Header = 'Devices opening macro files'; Width = 2.0; Format = 'N0' }
                @{ Field = 'MacroDocs'; Header = 'Files with macros'; Width = 1.5; Format = 'N0' }
                @{ Field = 'Docs'; Header = 'All files'; Width = 1.5; Format = 'N0' }
            )
        }
        @{
            Name      = 'Devices'
            List      = '=Parameters!View.Value <> "List" Or Parameters!Program.Value <> "" Or Parameters!Filter.Value = "Problems" Or Parameters!Filter.Value = "Slow"'
            Query     = 'OfficeAddins\Devices.sql'
            Heading   = '=IIf(Parameters!Program.Value = "", IIf(Parameters!Filter.Value = "Slow", "Devices with an add-in over 1 second", "Devices where an add-in crashed or failed to load"), "Devices with: " & Parameters!Program.Value & IIf(Parameters!App.Value = "", "", ", in " & Parameters!App.Value))'
            Per       = @{ Field = 'Device'; Rows = 'add-ins'; Of = 'devices' }
            EmptyText = 'No device to list.'
            Cap       = 5000
            Columns   = @(
                @{ Field = 'Device'; Header = 'Device'; Width = 1.3
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Field = 'Addin'; Header = 'Add-in'; Width = 2.2 }
                @{ Field = 'OfficeApp'; Header = 'App'; Width = 0.8 }
                @{ Field = 'Version'; Header = 'Version'; Width = 1.0 }
                @{ Field = 'StartsWithOffice'; Header = 'Starts with Office'; Width = 0.9 }
                @{ Field = 'Crashes'; Header = 'Crashes'; Width = 0.75; Format = 'N0' }
                @{ Field = 'LoadFails'; Header = 'Load failures'; Width = 0.7; Format = 'N0' }
                @{ Field = 'LoadSeconds'; Header = 'Load time (s)'; Width = 0.7; Format = '0.0' }
                @{ Field = 'TopUser'; Header = 'Top user'; Width = 1.5; User = $true }
            )
        }
    )
}
