# Installed Windows updates: which KBs Windows says it has. Build-Layer8Reports.ps1 turns this into Rdl\Installed updates.rdl.
@{
    Name        = 'Installed updates'
    Description = 'The Windows updates each device says it has installed, and how long since the last one.'
    Setup       = 'Needs the Quick Fix Engineering class, which is off by default: tick it in Default Client Settings, Hardware Inventory, Set Classes.'
    Help        = @(
        'Type a KB number to see who lists it, or leave it blank for all. It works when updates come from WSUS or Intune too.'
        'Too long means: no update listed for that many days.'
        'Not listed does not always mean missing: Windows drops an old monthly update from its list when a newer one takes its place. Check the build.'
        'The list of updates holds the 200 newest. Dates are the device''s own. Share: of the devices that report installed updates. Defender, driver, Office and Store updates are not in this list.'
    )
    Parameters  = @(
        @{ Name = 'KB'; Prompt = 'KB number'; Default = ''; AllowBlank = $true }
        @{ Name = 'Days'; Prompt = 'Too long means'; Default = '45'
           Values = @(@('30', '30 days'), @('45', '45 days'), @('60', '60 days'), @('90', '90 days')) }
        @{ Name = 'Show'; Prompt = 'Devices'; Default = 'Problem'
           Values = @(@('Problem', 'With a problem'), @('Old', 'Too long without an update'), @('Listed', 'List the KB'), @('NotListed', 'Do not list the KB'), @('Reporting', 'Reporting installed updates'), @('All', 'All devices')) }
    )
    DataSets    = @(
        @{
            Name  = 'Devices'
            Query = 'InstalledUpdates\Devices.sql'
            Show  = 'Tiles'
            Tiles = @(
                @{ Name = 'Devices';   Expr = 'CountRows("Devices")'; Caption = 'Devices'; Drill = @{ Self = @{ Show = 'All' } } }
                @{ Name = 'WithData';  Expr = 'Sum(Fields!HasData.Value, "Devices")'; Caption = 'Reporting installed updates'; NoData = '0'; Drill = @{ Self = @{ Show = 'Reporting' } } }
                @{ Name = 'Old';       Expr = 'Sum(Fields!IsOld.Value, "Devices")'; Caption = 'Too long without an update'; Target = 0; Amber = 50; LowerIsBetter = $true; Drill = @{ Self = @{ Show = 'Old' } } }
                @{ Name = 'Listed';    Expr = 'IIf(Parameters!KB.Value = "", Nothing, Sum(Fields!IsListed.Value, "Devices"))'; Caption = 'List the KB'; NoData = '-'; Drill = @{ Self = @{ Show = 'Listed' } } }
                @{ Name = 'NotListed'; Expr = 'IIf(Parameters!KB.Value = "", Nothing, Sum(Fields!IsNotListed.Value, "Devices"))'; Caption = 'Do not list the KB'; NoData = '-'; Drill = @{ Self = @{ Show = 'NotListed' } } }
            )
        }
        @{
            Name      = 'List'
            List      = $true
            Source    = 'Devices'
            Heading   = '=IIf(Parameters!Show.Value <> "Problem", Replace("Devices: " & Parameters!Show.Label, ": All devices", "") & IIf(Parameters!KB.Value = "", "", " (" & Parameters!KB.Value & ")"), IIf(Parameters!KB.Value = "", "Too long without an update, the longest first", "Devices that do not list: " & Parameters!KB.Value))'
            Filter    = '=IIf(Parameters!Show.Value = "Problem", Fields!IsProblem.Value, IIf(Parameters!Show.Value = "Old", Fields!IsOld.Value, IIf(Parameters!Show.Value = "Listed", Fields!IsListed.Value, IIf(Parameters!Show.Value = "NotListed", Fields!IsNotListed.Value, IIf(Parameters!Show.Value = "Reporting", Fields!HasData.Value, 1)))))'
            EmptyText = '=IIf(Sum(Fields!HasData.Value, "Devices") > 0, "None. Every device that reports is fine.", "No installed updates reported. Tick Quick Fix Engineering in Default Client Settings > Hardware Inventory > Set Classes, then wait for the next hardware inventory.")'
            Columns   = @(
                @{ Field = 'Device'; Header = 'Device'; Width = 1.4
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Field = 'Status';        Header = 'Status';         Width = 1.0; Tone = @{ Bad = 'Too long ago'; Warn = 'Not listed'; Good = 'Recent', 'Listed' } }
                @{ Field = 'LastInstalled'; Header = 'Last update';    Format = 'd'; Width = 0.95 }
                @{ Field = 'DaysSince';     Header = 'Days since';     Format = 'N0'; Width = 0.75 }
                @{ Field = 'Updates';       Header = 'Updates listed'; Format = 'N0'; Width = 0.75 }
                @{ Field = 'Build';         Header = 'Windows build';  Width = 1.2 }
                @{ Field = 'TopUser';       Header = 'Top user';       Width = 1.7; User = $true }
                @{ Field = 'Inventoried';   Header = 'Inventoried';    Format = 'd'; Width = 0.95; Hover = 'g' }
            )
            ExtraFields = @('KBInstalled')
        }
        @{
            Name      = 'Updates'
            List      = 'Typed'
            Query     = 'InstalledUpdates\Updates.sql'
            Heading   = '=IIf(Parameters!KB.Value = "", "Updates, newest first", "Updates matching: " & Parameters!KB.Value)'
            EmptyText = 'No matching update on any device in this collection.'
            Columns   = @(
                @{ Field = 'KB';             Header = 'KB';              Width = 1.1; Drill = @{ Self = @{ KB = '="""" & Fields!KB.Value & """"'; Show = 'Listed' } } }
                @{ Field = 'Kind';           Header = 'Kind';            Width = 1.8 }
                @{ Field = 'Devices';        Header = 'Devices';         Format = 'N0'; Width = 0.8; Drill = @{ Self = @{ KB = '="""" & Fields!KB.Value & """"'; Show = 'Listed' } } }
                @{ Field = 'Share';          Header = 'Share';           Format = '0%'; Width = 0.7 }
                @{ Field = 'FirstInstalled'; Header = 'First installed'; Format = 'd'; Width = 1.1 }
                @{ Field = 'LastInstalled';  Header = 'Last installed';  Format = 'd'; Width = 1.1 }
            )
        }
    )
}
