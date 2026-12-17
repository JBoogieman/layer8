# The unbranded pack's names (tools\New-ReportsPackUnbranded.ps1). Same keys as Reports\brand.psd1. Change the words
# here before building if the pack should carry your team's name; the pack's check still refuses product, author
# and lab names.
@{
    Name              = 'ConfigMgr Reports'
    PackName          = 'ConfigMgr Reports'
    FooterNote        = ''
    FolderName        = 'Custom Reports'
    FolderDescription = 'Custom ConfigMgr reports on the site''s own data.'
    AccentColor       = '#1F4E79'
    LogName           = 'ConfigMgr-Reports-Deploy.log'
    AppName           = 'ConfigMgr report timing'
}
