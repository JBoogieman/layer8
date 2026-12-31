# Virtual machines: which, on what, and which went quiet. Build-Layer8Reports.ps1 turns this into Rdl\Virtual machines.rdl.
@{
    Name        = 'Virtual machines'
    Description = 'Virtual machines by platform and host, with Windows, processors, memory and whether they still check in.'
    Help        = @(
        'Virtual means the site says so or the hardware name belongs to a hypervisor. Only Hyper-V tells its machines which host they run on, so others show no host.'
        'Quiet: no contact with the site for the days you pick. It may be off or forgotten.'
    )
    Parameters  = @(
        @{ Name = 'IdleDays'; Prompt = 'Quiet means'; Default = '30'
           Values = @(@('14', 'No contact for 14 days'), @('30', 'No contact for 30 days'), @('60', 'No contact for 60 days'), @('90', 'No contact for 90 days')) }
        @{ Name = 'Show'; Prompt = 'Show'; Default = 'All'
           Values = @(@('All', 'Every virtual machine'), @('Servers', 'Servers'), @('Desktops', 'Desktops'), @('Quiet', 'Quiet ones')) }
    )
    DataSets    = @(
        @{
            Name  = 'Devices'
            Query = 'VirtualMachines\Devices.sql'
            Show  = 'Tiles'
            Tiles = @(
                @{ Name = 'Devices';  Expr = 'CountRows("Devices")'; Caption = 'Virtual machines'; Drill = @{ Self = @{ Show = 'All' } } }
                @{ Name = 'Servers';  Expr = 'Sum(Fields!IsServer.Value, "Devices")'; Caption = 'Servers'; Drill = @{ Self = @{ Show = 'Servers' } } }
                @{ Name = 'Desktops'; Expr = 'Sum(Fields!IsDesktop.Value, "Devices")'; Caption = 'Desktops'; Drill = @{ Self = @{ Show = 'Desktops' } } }
                @{ Name = 'Quiet';    Expr = 'Sum(Fields!IsQuiet.Value, "Devices")'; Caption = 'Quiet'; Target = 0; Amber = 25; LowerIsBetter = $true; Drill = @{ Self = @{ Show = 'Quiet' } } }
                @{ Name = 'Cpus';     Expr = 'Sum(Fields!Cpus.Value, "Devices")'; Caption = 'Processors given out' }
                @{ Name = 'Ram';      Expr = 'Sum(Fields!RamGB.Value, "Devices")'; Caption = 'Memory given out'; Suffix = ' GB' }
            )
        }
        @{
            Name      = 'List'
            List      = $true
            Source    = 'Devices'
            Show      = 'Grouped'
            Heading   = 'Platforms, hosts and machines'
            Filter    = '=IIf(Parameters!Show.Value = "Servers", Fields!IsServer.Value, IIf(Parameters!Show.Value = "Desktops", Fields!IsDesktop.Value, IIf(Parameters!Show.Value = "Quiet", Fields!IsQuiet.Value, 1)))'
            EmptyText = 'No virtual machine in this collection fits.'
            Groups    = @(@{ Field = 'Platform'; Sort = '=Count(Fields!Device.Value)'; Descending = $true }, @{ Field = 'HostName' })
            DetailSort = '=Fields!Device.Value'
            Columns   = @(
                @{ Field = 'Device'; Header = 'Platform / host / machine'; Width = 2.3
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Key = 'Count';       Header = 'Machines';    Format = 'N0'; Agg = 'Count'; Detail = ''; Width = 0.75 }
                @{ Field = 'IsQuiet';   Header = 'Quiet';       Format = 'N0'; Agg = 'Sum'; Detail = ''; Width = 0.6 }
                @{ Field = 'Cpus';      Header = 'Processors';  Format = 'N0'; Agg = 'Sum'; Width = 0.85 }
                @{ Field = 'RamGB';     Header = 'Memory GB';   Format = 'N0'; Agg = 'Sum'; Width = 0.85 }
                @{ Field = 'Windows';   Header = 'Windows';     Width = 1.8 }
                @{ Field = 'Status';    Header = 'Status';      Width = 0.95; Tone = @{ Warn = 'Quiet' } }
                @{ Field = 'LastActive'; Header = 'Last active'; Format = 'd'; Agg = 'Max'; Width = 0.9; Hover = 'g' }
            )
        }
    )
}
