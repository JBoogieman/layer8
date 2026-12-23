# The unbranded pack's look (tools\New-ReportsPackUnbranded.ps1). Same keys as Reports\brand.psd1. Name and
# FooterNote empty: the reports carry no product name or version at all; the footer is just run time and page.
# Theme: a neutral slate look; change the colours here and rebuild. The pack's check still refuses product,
# author and lab names.
@{
    Name              = ''
    PackName          = 'ConfigMgr Reports'
    FooterNote        = ''
    FolderName        = 'Custom Reports'
    FolderDescription = 'Custom ConfigMgr reports on the site''s own data.'
    AccentColor       = '#1E293B'
    LogName           = 'ConfigMgr-Reports-Deploy.log'
    AppName           = 'ConfigMgr report timing'
    Theme             = @{
        Title      = '#0F172A'   # report title
        HeaderBack = '#1E293B'   # table header row
        HeaderText = '#FFFFFF'
        Text       = '#1E293B'
        Link       = '#2563EB'   # drill-through links
        Border     = '#E2E8F0'   # cell lines
        Group0     = '#E2E8F0'   # grouped tables, first level
        Group1     = '#F1F5F9'   # second level
        Total      = '#E2E8F0'
        Bar        = '#3B82F6'   # bar charts
        Good       = '#15803D'   # tiles: on target
        Amber      = '#B45309'   # tiles: close
        Bad        = '#B91C1C'   # tiles: off target, empty-report text
        Muted      = '#94A3B8'   # tiles: no data
        Neutral    = '#475569'   # tiles without a target
        Subtle     = '#64748B'   # descriptions, labels, notes
        Footer     = '#94A3B8'
    }
}
