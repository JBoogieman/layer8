<#
.SYNOPSIS
    Builds Reports\Rdl\*.rdl from Reports\Definitions\*.psd1 and the .sql files in Reports\Queries.

.DESCRIPTION
    Each report is a small definition (title, datasets, columns). This script turns it into an SSRS report
    (RDL 2016 schema) with the same plumbing every Layer8 report needs:
      - the ConfigMgr shared data source ({5C6358F2-4BB6-4a1b-A16E-8D96795D8602}; the deploy script rebinds it),
      - role-based access: UserTokenSIDs (internal, from SrsResources) then UserSIDs (internal, from the AdminID
        dataset). Internal means nobody can pass them on a URL,
      - the collection picker (CollID, only collections the user may see),
      - a header with the collection and the data's newest time, and a footer with the Layer8 version.
    The SQL comes from the .sql files unchanged, minus their header comment, so a query can't drift from its
    report. The built .rdl files are committed, so the reports work straight from a download.

    Read-only: writes only under Reports\Rdl. With -Check it writes nothing and fails if any committed .rdl
    differs from what the definitions build (the linter runs it this way).

.PARAMETER Check
    Compare only. Exit code 1 if an .rdl is missing or stale.

.EXAMPLE
    .\Reports\Build-Layer8Reports.ps1
.EXAMPLE
    .\Reports\Build-Layer8Reports.ps1 -Check
#>
[CmdletBinding()]
param([switch]$Check)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2.0
$root = $PSScriptRoot
. (Join-Path $root 'Layer8Reports.Common.ps1')

$version = Get-Layer8Version -RepoRoot (Split-Path $root -Parent)
$ds = 'AutoGen__5C6358F2_4BB6_4a1b_A16E_8D96795D8602_'
$timeout = 300

function X([string]$Text) { [System.Security.SecurityElement]::Escape($Text) }

function New-Textbox {
    param([string]$Name, [string]$Value, [double]$Top, [double]$Left, [double]$Width, [double]$Height = 0.25,
          [string]$Size = '9pt', [string]$Weight = 'Normal', [string]$Color = '#222222', [string]$Format = '',
          [string]$Back = '', [switch]$Border, [switch]$NoPosition, [string]$Align = '')
    $style = "<FontFamily>Segoe UI</FontFamily><FontSize>$Size</FontSize><FontWeight>$Weight</FontWeight><Color>$Color</Color>"
    if ($Format) { $style += "<Format>$(X $Format)</Format>" }
    $boxStyle = '<PaddingLeft>3pt</PaddingLeft><PaddingRight>3pt</PaddingRight><PaddingTop>2pt</PaddingTop><PaddingBottom>2pt</PaddingBottom>'
    if ($Back) { $boxStyle += "<BackgroundColor>$Back</BackgroundColor>" }
    if ($Border) { $boxStyle += '<Border><Color>#C8D3C8</Color><Style>Solid</Style></Border>' }
    if ($Align) { $boxStyle += "<TextAlign>$Align</TextAlign>" }
    $position = if ($NoPosition) { '' } else { "<Top>$($Top)in</Top><Left>$($Left)in</Left><Height>$($Height)in</Height><Width>$($Width)in</Width>" }
    $paraStyle = if ($Align) { "<Style><TextAlign>$Align</TextAlign></Style>" } else { '<Style />' }
    @"
<Textbox Name="$Name"><CanGrow>true</CanGrow><KeepTogether>true</KeepTogether><Paragraphs><Paragraph><TextRuns><TextRun><Value>$(X $Value)</Value><Style>$style</Style></TextRun></TextRuns>$paraStyle</Paragraph></Paragraphs>$position<Style>$boxStyle</Style></Textbox>
"@
}

function New-Tablix {
    param([hashtable]$DataSet, [double]$Top)
    $name = $DataSet.Name
    $cols = @($DataSet.Columns)
    $width = 0.0
    $colXml = ''; $headXml = ''; $detailXml = ''; $memberXml = ''
    foreach ($c in $cols) {
        $w = if ($c.ContainsKey('Width')) { [double]$c.Width } else { 1.5 }
        $width += $w
        $fmt = if ($c.ContainsKey('Format')) { $c.Format } else { '' }
        $align = if ($fmt) { 'Right' } else { '' }
        $colXml += "<TablixColumn><Width>$($w)in</Width></TablixColumn>"
        $headXml += '<TablixCell><CellContents>' + (New-Textbox -Name "$($name)_h_$($c.Field)" -Value $c.Header -Weight 'Bold' -Color '#FFFFFF' -Back '#2E7D32' -Border -NoPosition -Align $align) + '</CellContents></TablixCell>'
        $detailXml += '<TablixCell><CellContents>' + (New-Textbox -Name "$($name)_$($c.Field)" -Value "=Fields!$($c.Field).Value" -Format $fmt -Border -NoPosition -Align $align) + '</CellContents></TablixCell>'
        $memberXml += '<TablixMember />'
    }
    $xml = @"
<Tablix Name="tbl_$name"><TablixBody><TablixColumns>$colXml</TablixColumns><TablixRows><TablixRow><Height>0.25in</Height><TablixCells>$headXml</TablixCells></TablixRow><TablixRow><Height>0.25in</Height><TablixCells>$detailXml</TablixCells></TablixRow></TablixRows></TablixBody><TablixColumnHierarchy><TablixMembers>$memberXml</TablixMembers></TablixColumnHierarchy><TablixRowHierarchy><TablixMembers><TablixMember><KeepWithGroup>After</KeepWithGroup><RepeatOnNewPage>true</RepeatOnNewPage></TablixMember><TablixMember><Group Name="$($name)_Details" /></TablixMember></TablixMembers></TablixRowHierarchy><NoRowsMessage>No rows for this collection.</NoRowsMessage><DataSetName>$name</DataSetName><Top>$($Top)in</Top><Left>0in</Left><Height>0.5in</Height><Width>$($width)in</Width><Style><Border><Style>None</Style></Border></Style></Tablix>
"@
    [pscustomobject]@{ Xml = $xml; Width = $width }
}

function New-DataSet {
    param([string]$Name, [string]$Sql, [string[]]$Params, [string[]]$Fields)
    $qp = ($Params | ForEach-Object { "<QueryParameter Name=`"@$_`"><Value>=Parameters!$_.Value</Value></QueryParameter>" }) -join ''
    $fx = ($Fields | ForEach-Object { "<Field Name=`"$_`"><DataField>$_</DataField></Field>" }) -join ''
    "<DataSet Name=`"$Name`"><Query><DataSourceName>$ds</DataSourceName><QueryParameters>$qp</QueryParameters><CommandText>$(X $Sql)</CommandText><Timeout>$timeout</Timeout></Query><Fields>$fx</Fields></DataSet>"
}

function Build-Report {
    param([string]$DefinitionPath)
    $def = Import-PowerShellDataFile -LiteralPath $DefinitionPath
    $shared = Join-Path $root 'Queries\_Shared'
    $sets = @()
    $sets += New-DataSet -Name 'AdminID' -Sql (Read-Layer8Query (Join-Path $shared 'AdminID.sql')) -Params @('UserTokenSIDs') -Fields @('UserSIDs')
    $sets += New-DataSet -Name 'Collections' -Sql (Read-Layer8Query (Join-Path $shared 'Collections.sql')) -Params @('UserSIDs') -Fields @('CollectionID', 'Label')
    $sets += New-DataSet -Name 'CollectionInfo' -Sql (Read-Layer8Query (Join-Path $shared 'CollectionInfo.sql')) -Params @('UserSIDs', 'CollID') -Fields @('CollectionName', 'MemberCount')

    $body = ''
    $top = 0.0
    $body += New-Textbox -Name 'Title' -Value $def.Name -Top $top -Left 0 -Width 7.5 -Height 0.4 -Size '16pt' -Weight 'Bold' -Color '#2E7D32'
    $top += 0.45
    $body += New-Textbox -Name 'Scope' -Value '="Collection: " & First(Fields!CollectionName.Value, "CollectionInfo") & " (" & Parameters!CollID.Value & "), " & Format(First(Fields!MemberCount.Value, "CollectionInfo"), "N0") & " members"' -Top $top -Left 0 -Width 7.5
    $top += 0.25
    if ($def.ContainsKey('DataAsOf')) {
        $a = $def.DataAsOf
        $body += New-Textbox -Name 'DataAsOf' -Value "=`"$($a.Label): `" & Format(First(Fields!$($a.Field).Value, `"$($a.DataSet)`"), `"g`")" -Top $top -Left 0 -Width 7.5 -Color '#555555'
        $top += 0.25
    }
    $body += New-Textbox -Name 'About' -Value $def.Description -Top $top -Left 0 -Width 7.5 -Color '#555555'
    $top += 0.4
    $maxWidth = 7.5
    foreach ($d in $def.DataSets) {
        $sql = Read-Layer8Query (Join-Path $root ('Queries\' + $d.Query))
        $fields = @(@($d.Columns) | ForEach-Object { $_.Field })
        # A field the header uses (DataAsOf) must be declared too, even if no column shows it.
        if ($def.ContainsKey('DataAsOf') -and $def.DataAsOf.DataSet -eq $d.Name -and $fields -notcontains $def.DataAsOf.Field) { $fields += $def.DataAsOf.Field }
        $sets += New-DataSet -Name $d.Name -Sql $sql -Params @('UserSIDs', 'CollID') -Fields $fields
        $body += New-Textbox -Name "head_$($d.Name)" -Value $d.Heading -Top $top -Left 0 -Width 7.5 -Height 0.3 -Size '11pt' -Weight 'Bold'
        $top += 0.32
        $t = New-Tablix -DataSet $d -Top $top
        $body += $t.Xml
        if ($t.Width -gt $maxWidth) { $maxWidth = $t.Width }
        $top += 0.75
    }

    $footer = New-Textbox -Name 'Footer' -Value ('="Layer8 ' + $version + '  |  free and open source: github.com/JBoogieman/layer8  |  run " & Format(Globals!ExecutionTime, "g") & "  |  page " & Globals!PageNumber & " of " & Globals!TotalPages') -Top 0.05 -Left 0 -Width 7.5 -Color '#666666' -Size '8pt'

    $params = @"
<ReportParameters>
<ReportParameter Name="UserTokenSIDs"><DataType>String</DataType><DefaultValue><Values><Value>=SrsResources.UserIdentity.GetUserSIDs(User!UserID)</Value></Values></DefaultValue></ReportParameter>
<ReportParameter Name="UserSIDs"><DataType>String</DataType><DefaultValue><DataSetReference><DataSetName>AdminID</DataSetName><ValueField>UserSIDs</ValueField></DataSetReference></DefaultValue></ReportParameter>
<ReportParameter Name="CollID"><DataType>String</DataType><DefaultValue><Values><Value>SMS00001</Value></Values></DefaultValue><Prompt>Collection</Prompt><ValidValues><DataSetReference><DataSetName>Collections</DataSetName><ValueField>CollectionID</ValueField><LabelField>Label</LabelField></DataSetReference></ValidValues></ReportParameter>
</ReportParameters>
<ReportParametersLayout><GridLayoutDefinition><NumberOfColumns>3</NumberOfColumns><NumberOfRows>1</NumberOfRows><CellDefinitions><CellDefinition><ColumnIndex>0</ColumnIndex><RowIndex>0</RowIndex><ParameterName>UserTokenSIDs</ParameterName></CellDefinition><CellDefinition><ColumnIndex>1</ColumnIndex><RowIndex>0</RowIndex><ParameterName>UserSIDs</ParameterName></CellDefinition><CellDefinition><ColumnIndex>2</ColumnIndex><RowIndex>0</RowIndex><ParameterName>CollID</ParameterName></CellDefinition></CellDefinitions></GridLayoutDefinition></ReportParametersLayout>
"@

    $rdl = @"
<?xml version="1.0" encoding="utf-8"?>
<Report xmlns="http://schemas.microsoft.com/sqlserver/reporting/2016/01/reportdefinition" xmlns:rd="http://schemas.microsoft.com/SQLServer/reporting/reportdesigner">
<Description>$(X "Layer8 $version. $($def.Description)")</Description>
<AutoRefresh>0</AutoRefresh>
<DataSources><DataSource Name="$ds"><DataSourceReference>{5C6358F2-4BB6-4a1b-A16E-8D96795D8602}</DataSourceReference><rd:SecurityType>None</rd:SecurityType><rd:DataSourceID>5c6358f2-4bb6-4a1b-a16e-8d96795d8602</rd:DataSourceID></DataSource></DataSources>
<DataSets>
$($sets -join "`r`n")
</DataSets>
<ReportSections><ReportSection><Body><ReportItems>
$body
</ReportItems><Height>$($top + 0.2)in</Height><Style /></Body><Width>$($maxWidth)in</Width><Page><PageFooter><Height>0.35in</Height><PrintOnFirstPage>true</PrintOnFirstPage><PrintOnLastPage>true</PrintOnLastPage><ReportItems>$footer</ReportItems><Style /></PageFooter><PageHeight>8.5in</PageHeight><PageWidth>11in</PageWidth><LeftMargin>0.5in</LeftMargin><RightMargin>0.5in</RightMargin><TopMargin>0.5in</TopMargin><BottomMargin>0.5in</BottomMargin><Style /></Page></ReportSection></ReportSections>
$params
<CodeModules><CodeModule>SrsResources, culture=neutral</CodeModule></CodeModules>
<Language>=User!Language</Language>
<ConsumeContainerWhitespace>true</ConsumeContainerWhitespace>
<rd:ReportUnitType>Inch</rd:ReportUnitType>
</Report>
"@
    [pscustomobject]@{ Name = $def.Name; Rdl = ($rdl -replace "`r?`n", "`r`n") }
}

$outDir = Join-Path $root 'Rdl'
$stale = 0
foreach ($file in Get-ChildItem -LiteralPath (Join-Path $root 'Definitions') -Filter '*.psd1' | Sort-Object Name) {
    $report = Build-Report -DefinitionPath $file.FullName
    $null = [xml]$report.Rdl   # must parse
    $target = Join-Path $outDir ($report.Name + '.rdl')
    if ($Check) {
        $current = if (Test-Path -LiteralPath $target) { ([System.IO.File]::ReadAllText($target)) -replace "`r?`n", "`r`n" } else { $null }
        if ($current -ceq $report.Rdl) { Write-Host "Up to date: $($report.Name).rdl" }
        else { Write-Host "STALE or missing: $($report.Name).rdl (run Build-Layer8Reports.ps1)" -ForegroundColor Red; $stale++ }
    } else {
        [System.IO.File]::WriteAllText($target, $report.Rdl, (New-Object System.Text.UTF8Encoding($false)))
        Write-Host "Built: $($report.Name).rdl"
    }
}
if ($Check) { exit $stale }
