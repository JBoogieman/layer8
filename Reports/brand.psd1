# What the reports and the deploy call themselves (Layer8Reports.Common.ps1 reads this). The unbranded pack for a
# work site swaps in tools\Unbranded\brand.psd1; see tools\New-ReportsPackUnbranded.ps1.
@{
    Name              = 'Layer8'                  # report footer and description: "<Name> <version>"
    PackName          = 'Layer8 reports'          # the deploy script's messages
    FooterNote        = 'free and open source: github.com/JBoogieman/layer8'   # after the version in the footer; '' for none
    FolderName        = 'Layer8'                  # the folder under ConfigMgr_<site>; the console's Reports menu looks here
    FolderDescription = 'Layer8 reports. Free and open source: github.com/JBoogieman/layer8'
    AccentColor       = '#2E7D32'                 # titles, table headers, bars
    LogName           = 'Layer8-Reports-Deploy.log'   # in %TEMP%
    AppName           = 'Layer8 query timing'     # the SQL application name the timing script shows
}
