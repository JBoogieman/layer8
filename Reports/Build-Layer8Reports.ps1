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
    A dataset shows as a table (default), a row of tiles, label/value properties, a bar or line chart or a list of
    the other reports (Show = 'Tiles', 'Properties', 'Bar', 'Line', 'Links', 'Strip'); a column, tile, count or bar can
    open another Layer8 report, or the same one on what was clicked (the click-in keys are in STYLE.md). Source + Filter show one dataset several ways (one query for a whole page). Scope = 'Device' makes a
    report about one device (a DeviceName parameter instead of the collection picker), Scope = 'Site' one about the
    whole site (no picker), and Parameters adds
    report-specific choices; each dataset gets every parameter its SQL uses.
    The SQL comes from the .sql files unchanged, minus their header comment, so a query can't drift from its
    report. The built .rdl files are committed, so the reports work straight from a download.

    Read-only: writes only under Reports\Rdl. With -Check it writes nothing and fails if any committed .rdl
    differs from what the definitions build (the linter runs it this way).

.PARAMETER Check
    Compare only. Exit code 1 if an .rdl is missing or stale.

.PARAMETER Brand
    A brand file to build with instead of Reports\brand.psd1 (names in the footer and description, accent colour).
    tools\New-ReportsPackUnbranded.ps1 uses it; needs -OutDir, never writes Reports\Rdl.

.PARAMETER OutDir
    Where to write the .rdl files. Default Reports\Rdl.

.PARAMETER Leave
    Report names to skip (with -OutDir).

.EXAMPLE
    .\Reports\Build-Layer8Reports.ps1
.EXAMPLE
    .\Reports\Build-Layer8Reports.ps1 -Check
#>
[CmdletBinding()]
param([switch]$Check, [string]$Brand, [string]$OutDir, [string[]]$Leave = @())

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2.0
$root = $PSScriptRoot
. (Join-Path $root 'Layer8Reports.Common.ps1')

$version = Get-Layer8Version -RepoRoot (Split-Path $root -Parent)
if ($Brand) {
    if ($Check -or -not $OutDir) { throw '-Brand builds somewhere else: give -OutDir, and not -Check.' }
    $ReportsBrand = Get-Layer8Brand -Path $Brand
}
$accent = $ReportsBrand.AccentColor
# Every colour the reports use. The defaults are Layer8's look; a brand file can override any of them with a
# Theme table (same keys). Title, table headers and bars default to AccentColor.
$Theme = @{ Title = $accent; HeaderBack = $accent; HeaderText = '#FFFFFF'; Text = '#222222'; Link = '#1565C0'; Border = '#C8D3C8'
        Group0 = '#E8F5E9'; Group1 = '#F5F9F5'; Total = '#E8F5E9'; Bar = $accent; Good = '#2E7D32'; Amber = '#F9A825'
        Bad = '#C62828'; Muted = '#9E9E9E'; Neutral = '#455A64'; Subtle = '#555555'; Footer = '#666666' }
if ($ReportsBrand.ContainsKey('Theme')) { foreach ($k in @($ReportsBrand.Theme.Keys)) { if (-not $Theme.ContainsKey($k)) { throw "Theme key '$k' isn't one of: $($Theme.Keys -join ', ')." }; $Theme[$k] = $ReportsBrand.Theme[$k] } }
$ds = 'AutoGen__5C6358F2_4BB6_4a1b_A16E_8D96795D8602_'
$timeout = 300

function X([string]$Text) { [System.Security.SecurityElement]::Escape($Text) }

$bodyWidth = 10.0   # landscape letter less half-inch margins

function Get-Drill {
    # The click-in of a column, tile or property, or nothing. Drill = @{ Report; Params } opens another report.
    # Drill = @{ Self = @{ Show = 'Old' } } opens this one again with every choice as it is now, except the ones
    # named (and Only, which goes back to blank). User = $true opens Users and devices on exactly that person.
    param([hashtable]$Item)
    if ($Item.ContainsKey('User') -and $Item.User) {
        return New-Drill @{ Report = 'Users and devices'; Params = @{ UserName = "=`"`"`"`" & Fields!$($Item.Field).Value & `"`"`"`"" } }
    }
    if (-not $Item.ContainsKey('Drill')) { return '' }
    if ($Item.Drill.ContainsKey('Self')) { return New-SelfDrill $Item.Drill.Self -When $(if ($Item.Drill.ContainsKey('When')) { $Item.Drill.When } else { '' }) }
    New-Drill $Item.Drill
}

function Get-LinkColor {
    param([hashtable]$Item, [string]$Action)
    if (-not $Action) { return $Theme.Text }
    if ($Item.ContainsKey('Drill') -and $Item.Drill.ContainsKey('When')) { return "=IIf($($Item.Drill.When.Substring(1)), `"$($Theme.Link)`", `"$($Theme.Text)`")" }
    $Theme.Link
}

function New-SelfDrill {
    param([hashtable]$Set, [string]$Only = '', [string]$When = '')
    $params = @{}
    foreach ($n in $script:Current.Choices) { $params[$n] = "=Parameters!$n.Value" }
    if ($script:Current.HasOnly) { $params['Only'] = $Only }
    foreach ($n in $Set.Keys) {
        if ($script:Current.Choices -notcontains $n) { throw "$($script:Current.Name): a click sets '$n', which isn't one of its choices." }
        $list = $script:Current.Values[$n]
        if ($list -and $Set[$n] -notmatch '^=' -and $list -notcontains $Set[$n]) { throw "$($script:Current.Name): a click sets $n to '$($Set[$n])', which isn't in its list." }
        $params[$n] = $Set[$n]
    }
    $drill = @{ Report = $script:Current.Name; Params = $params }
    if ($When) { $drill.When = $When }
    New-Drill $drill
}

function New-Drill {
    # Drillthrough to another Layer8 report in the same folder. Only report parameters a person could pick
    # themselves are passed; the role-based ones never are (lint R11).
    # A device report remembers the collection it was opened from (FromColl, hidden), so a click there can go
    # back to a collection report on the same collection.
    param([hashtable]$Drill)
    if (-not $Drill) { return '' }
    $params = @{}
    if ($Drill.ContainsKey('Params')) { foreach ($k in $Drill.Params.Keys) { $params[$k] = $Drill.Params[$k] } }
    $to = $script:AllReports | Where-Object { $_.Name -eq $Drill.Report } | Select-Object -First 1
    if ($to) {
        if ($to.ByDevice -and -not $params.ContainsKey('FromColl')) {
            if ($script:Current.ByDevice) { $params['FromColl'] = '=Parameters!FromColl.Value' }
            elseif (-not $script:Current.BySite) { $params['FromColl'] = '=Parameters!CollID.Value' }
        }
        elseif (-not $to.ByDevice -and -not $to.BySite -and -not $params.ContainsKey('CollID')) {
            if ($script:Current.ByDevice) { $params['CollID'] = '=Parameters!FromColl.Value' }
            elseif (-not $script:Current.BySite) { $params['CollID'] = '=Parameters!CollID.Value' }
        }
    }
    # When = '=condition': only the rows it's true for open anything (no report name, no link).
    $name = if ($Drill.ContainsKey('When')) { "=IIf($($Drill.When.Substring(1)), `"$($Drill.Report)`", Nothing)" } else { $Drill.Report }
    $px = ''
    foreach ($k in ($params.Keys | Sort-Object)) { $px += "<Parameter Name=`"$k`"><Value>$(X $params[$k])</Value></Parameter>" }
    "<ActionInfo><Actions><Action><Drillthrough><ReportName>$(X $name)</ReportName>$(if ($px) { "<Parameters>$px</Parameters>" })</Drillthrough></Action></Actions></ActionInfo>"
}

function Get-PickKey {
    # What a click on a group row puts in Only: the row's own value, with the outer groups' in front of it.
    # A top row passes only its own value: an inner field there would be whichever row came first.
    param([object[]]$Groups, [int]$Level)
    $parts = for ($i = 0; $i -le $Level; $i++) { "IIf(Fields!$($Groups[$i].Field).Value & `"`" = `"`", `"(none)`", Fields!$($Groups[$i].Field).Value & `"`")" }
    @($parts) -join ' & " | " & '
}

function New-Filter {
    # Filter: an expression; only rows where it equals 1 show (a view of a shared dataset, e.g. =Fields!Replaced.Value).
    # In a report whose group rows can be clicked (Pick), the picked table and the parts with Picked also keep
    # to what Only names.
    param([hashtable]$DataSet)
    $f = if ($DataSet.ContainsKey('Filter')) { $DataSet.Filter } else { '' }
    # Picked = the picked table's name, or both names when two tables can be clicked. Then the tables themselves stay whole.
    $from = if ($DataSet.ContainsKey('Pick') -and $DataSet.Pick) { if ($script:Current.PickGroups.Count -eq 1) { @($DataSet.Name) } else { @() } } elseif ($DataSet.ContainsKey('Picked')) { @($DataSet.Picked) } else { @() }
    if ($from) {
        $keys = foreach ($n in $from) {
            if (-not $script:Current.PickGroups.ContainsKey($n)) { throw "$($DataSet.Name): Picked names '$n', which isn't a table with Pick = `$true." }
            $groups = @($script:Current.PickGroups[$n])
            for ($i = 0; $i -lt $groups.Count; $i++) { "UCase($(Get-PickKey $groups $i))" }
        }
        $match = 'Parameters!Only.Value = ""' + (@($keys | Select-Object -Unique | ForEach-Object { " Or $_ = UCase(Parameters!Only.Value)" }) -join '')
        $f = if ($f) { "=IIf(($($f.Substring(1))) = 1 And ($match), 1, 0)" } else { "=IIf($match, 1, 0)" }
    }
    if (-not $f) { return '' }
    "<Filters><Filter><FilterExpression>$(X $f)</FilterExpression><Operator>Equal</Operator><FilterValues><FilterValue>=1</FilterValue></FilterValues></Filter></Filters>"
}

function Get-Hidden {
    # ShowWhen = @{ Part = 'Programs' }: the part shows only while that choice has that value.
    param([hashtable]$DataSet)
    if (-not $DataSet.ContainsKey('ShowWhen')) { return '' }
    $k = @($DataSet.ShowWhen.Keys)[0]
    "=Parameters!$k.Value <> `"$($DataSet.ShowWhen[$k])`""
}

function Get-SetName {
    # The dataset a part reads: its own, or the earlier one named by Source.
    param([hashtable]$DataSet)
    if ($DataSet.ContainsKey('Source')) { $DataSet.Source } else { $DataSet.Name }
}

function New-Textbox {
    param([string]$Name, [string]$Value, [double]$Top, [double]$Left, [double]$Width, [double]$Height = 0.25,
          [string]$Size = '9pt', [string]$Weight = 'Normal', [string]$Color = $Theme.Text, [string]$Format = '',
          [string]$Back = '', [switch]$Border, [switch]$NoPosition, [string]$Align = '', [string]$Action = '',
          [string]$Hidden = '', [string]$VAlign = '', [switch]$NoGrow, [int]$Indent = 0)
    $style = "<FontFamily>Segoe UI</FontFamily><FontSize>$Size</FontSize><FontWeight>$Weight</FontWeight><Color>$(X $Color)</Color>"
    if ($Format) { $style += "<Format>$(X $Format)</Format>" }
    if ($Action) { $style += '<TextDecoration>Underline</TextDecoration>' }
    $boxStyle = "<PaddingLeft>$(3 + 12 * $Indent)pt</PaddingLeft>" + '<PaddingRight>3pt</PaddingRight><PaddingTop>2pt</PaddingTop><PaddingBottom>2pt</PaddingBottom>'
    if ($Back) { $boxStyle += "<BackgroundColor>$(X $Back)</BackgroundColor>" }
    if ($Border) { $boxStyle += "<Border><Color>$($Theme.Border)</Color><Style>Solid</Style></Border>" }
    if ($Align) { $boxStyle += "<TextAlign>$Align</TextAlign>" }
    if ($VAlign) { $boxStyle += "<VerticalAlign>$VAlign</VerticalAlign>" }
    $position = if ($NoPosition) { '' } else { "<Top>$($Top)in</Top><Left>$($Left)in</Left><Height>$($Height)in</Height><Width>$($Width)in</Width>" }
    $paraStyle = if ($Align) { "<Style><TextAlign>$Align</TextAlign></Style>" } else { '<Style />' }
    $grow = if ($NoGrow) { 'false' } else { 'true' }
    $vis = if ($Hidden) { "<Visibility><Hidden>$(X $Hidden)</Hidden></Visibility>" } else { '' }
    @"
<Textbox Name="$Name"><CanGrow>$grow</CanGrow><KeepTogether>true</KeepTogether><Paragraphs><Paragraph><TextRuns><TextRun><Value>$(X $Value)</Value><Style>$style</Style></TextRun></TextRuns>$paraStyle</Paragraph></Paragraphs>$Action$vis$position<Style>$boxStyle</Style></Textbox>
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
        $align = if ($fmt -and $fmt -notmatch '^[gGdDtTfF]$') { 'Right' } else { '' }
        $action = Get-Drill $c
        $color = Get-LinkColor $c $action
        $colXml += "<TablixColumn><Width>$($w)in</Width></TablixColumn>"
        $headXml += '<TablixCell><CellContents>' + (New-Textbox -Name "$($name)_h_$($c.Field)" -Value $c.Header -Weight 'Bold' -Color $Theme.HeaderText -Back $Theme.HeaderBack -Border -NoPosition -Align $align) + '</CellContents></TablixCell>'
        $detailXml += '<TablixCell><CellContents>' + (New-Textbox -Name "$($name)_$($c.Field)" -Value "=Fields!$($c.Field).Value" -Format $fmt -Border -NoPosition -Align $align -Action $action -Color $color) + '</CellContents></TablixCell>'
        $memberXml += '<TablixMember />'
    }
    $empty = if ($DataSet.ContainsKey('EmptyText')) { $DataSet.EmptyText } else { 'No rows for this collection.' }
    $hide = Get-Hidden $DataSet
    $vis = if ($hide) { "<Visibility><Hidden>$(X $hide)</Hidden></Visibility>" } else { '' }
    $xml = @"
<Tablix Name="tbl_$name"><TablixBody><TablixColumns>$colXml</TablixColumns><TablixRows><TablixRow><Height>0.25in</Height><TablixCells>$headXml</TablixCells></TablixRow><TablixRow><Height>0.25in</Height><TablixCells>$detailXml</TablixCells></TablixRow></TablixRows></TablixBody><TablixColumnHierarchy><TablixMembers>$memberXml</TablixMembers></TablixColumnHierarchy><TablixRowHierarchy><TablixMembers><TablixMember><KeepWithGroup>After</KeepWithGroup><RepeatOnNewPage>true</RepeatOnNewPage></TablixMember><TablixMember><Group Name="$($name)_Details" /></TablixMember></TablixMembers></TablixRowHierarchy><NoRowsMessage>$(X $empty)</NoRowsMessage><DataSetName>$(Get-SetName $DataSet)</DataSetName>$(New-Filter $DataSet)<Top>$($Top)in</Top><Left>0in</Left><Height>0.5in</Height><Width>$($width)in</Width>$vis<Style><Border><Style>None</Style></Border><FontFamily>Segoe UI</FontFamily><FontSize>9pt</FontSize><Color>$($Theme.Subtle)</Color><PaddingLeft>3pt</PaddingLeft><PaddingTop>2pt</PaddingTop></Style></Tablix>
"@
    $fields = @($cols | ForEach-Object { $_.Field }) + @(Get-OwnFields $xml $name)
    [pscustomobject]@{ Xml = $xml; Width = $width; Height = 0.75; Fields = @($fields | Select-Object -Unique) }
}

function Get-OwnFields([string]$Xml, [string]$Name) {
    # The fields a part reads from its own dataset. One that names another dataset, First(Fields!X.Value, "Set"), is
    # that dataset's: declared here too, the report server logs an error for a field the query doesn't return.
    foreach ($m in [regex]::Matches($Xml, 'Fields!(\w+)\.Value(?:,\s*(?:"|&quot;)(\w+)(?:"|&quot;))?')) {
        $set = $m.Groups[2].Value
        if ($set -and $set -ne $Name -and $script:reportSets -contains $set) { continue }
        $m.Groups[1].Value
    }
}

function New-GroupedTablix {
    # Rows grouped by one or more fields (Groups, outer first), each group a row with its totals, and the devices
    # under the innermost group (unless Details = $false). Inner rows start collapsed: click a group's name to open
    # it. A column's Agg is what its group rows show: Count, Sum, Max, Min, Distinct (how many different values),
    # One (the value when the group has one, else "n different"), First, or an expression starting with =.
    # The first column holds the group's name in group rows. Total = $true adds a row for the whole dataset.
    param([hashtable]$DataSet, [double]$Top)
    $name = $DataSet.Name
    $src = if ($DataSet.ContainsKey('Source')) { $DataSet.Source } else { $name }
    $cols = @($DataSet.Columns)
    $groups = @($DataSet.Groups)
    $details = -not ($DataSet.ContainsKey('Details') -and -not $DataSet.Details)
    $collapsed = -not ($DataSet.ContainsKey('Open') -and $DataSet.Open)
    $id = { param($c) if ($c.ContainsKey('Key')) { $c.Key } else { $c.Field } }   # Key names a column with no Field of its own
    $agg = {
        param($c, [string]$Scope)
        if (-not $c.ContainsKey('Agg')) { return '' }
        if ($c.Agg -match '^=') { return $c.Agg }
        $f = if ($c.ContainsKey('Field')) { "Fields!$($c.Field).Value" } elseif ($c.Agg -ne 'Count') { throw "$name, column $($c.Key): Agg $($c.Agg) needs a Field." } else { '' }
        $sc = if ($Scope) { ", `"$Scope`"" } else { '' }
        switch -Regex ($c.Agg) {
            '^=' { $c.Agg; break }
            '^Count$' { "=CountRows($($Scope -replace '^(.+)$', '"$1"'))"; break }
            '^Sum$' { "=Sum($f$sc)"; break }
            '^Max$' { "=Max($f$sc)"; break }
            '^Min$' { "=Min($f$sc)"; break }
            '^First$' { "=First($f$sc)"; break }
            '^Distinct$' { "=CountDistinct($f$sc)"; break }
            '^One$' { "=IIf(CountDistinct($f$sc) = 1, CStr(First($f$sc)), CountDistinct($f$sc) & `" different`")"; break }
            default { throw "$name, column $($c.Field): unknown Agg '$($c.Agg)'" }
        }
    }
    $width = 0.0; $colXml = ''; $headXml = ''; $memberXml = ''
    foreach ($c in $cols) {
        $w = if ($c.ContainsKey('Width')) { [double]$c.Width } else { 1.2 }
        $width += $w
        $colXml += "<TablixColumn><Width>$($w)in</Width></TablixColumn>"
        $fmt = if ($c.ContainsKey('Format')) { $c.Format } else { '' }
        $align = if ($fmt -and $fmt -notmatch '^[gGdDtTfF]$') { 'Right' } else { '' }
        $headXml += '<TablixCell><CellContents>' + (New-Textbox -Name "$($name)_h_$(& $id $c)" -Value $c.Header -Weight 'Bold' -Color $Theme.HeaderText -Back $Theme.HeaderBack -Border -NoPosition -Align $align) + '</CellContents></TablixCell>'
        $memberXml += '<TablixMember />'
    }
    $rowsXml = "<TablixRow><Height>0.25in</Height><TablixCells>$headXml</TablixCells></TablixRow>"
    $shades = @($Theme.Group0, $Theme.Group1, '#FFFFFF')
    for ($g = 0; $g -lt $groups.Count; $g++) {
        $gf = $groups[$g]
        $cells = ''
        for ($i = 0; $i -lt $cols.Count; $i++) {
            $c = $cols[$i]
            $fmt = if ($c.ContainsKey('Format')) { $c.Format } else { '' }
            $align = if ($fmt -and $fmt -notmatch '^[gGdDtTfF]$') { 'Right' } else { '' }
            if ($i -eq 0) {
                $label = if ($gf.ContainsKey('Label')) { $gf.Label } else { "=IIf(Fields!$($gf.Field).Value = `"`", `"(none)`", Fields!$($gf.Field).Value)" }
                $v = $label
                $tb = New-Textbox -Name "$($name)_g$($g)_$(& $id $c)" -Indent $g -Value $v -Weight $(if ($g -eq 0) { 'Bold' } else { 'Normal' }) -Back $shades[[math]::Min($g, 2)] -Border -NoPosition
                $tb = $tb -replace '<KeepTogether>true</KeepTogether>', '<KeepTogether>true</KeepTogether>'
                if ($collapsed -and ($g -lt $groups.Count - 1 -or $details)) { $tb = $tb -replace '</Paragraphs>', '</Paragraphs><ToggleImage><InitialState>false</InitialState></ToggleImage>' }
            } else {
                $v = & $agg $c ''
                # Set = @{ Show = 'All' } (or @{}): the number opens this report on just this row's devices.
                $click = if ($c.ContainsKey('Set')) {
                    if (-not ($DataSet.ContainsKey('Pick') -and $DataSet.Pick)) { throw "$name, column $(& $id $c): Set needs Pick = `$true on its table." }
                    New-SelfDrill $c.Set "=$(Get-PickKey $groups $g)"
                } else { '' }
                $tb = New-Textbox -Name "$($name)_g$($g)_$(& $id $c)" -Value $v -Format $fmt -Action $click -Color $(if ($click) { $Theme.Link } else { $Theme.Text }) -Weight $(if ($g -eq 0) { 'Bold' } else { 'Normal' }) -Back $shades[[math]::Min($g, 2)] -Border -NoPosition -Align $align
            }
            $cells += "<TablixCell><CellContents>$tb</CellContents></TablixCell>"
        }
        $rowsXml += "<TablixRow><Height>0.25in</Height><TablixCells>$cells</TablixCells></TablixRow>"
    }
    if ($details) {
        $cells = ''
        foreach ($c in $cols) {
            $fmt = if ($c.ContainsKey('Format')) { $c.Format } else { '' }
            $align = if ($fmt -and $fmt -notmatch '^[gGdDtTfF]$') { 'Right' } else { '' }
            $action = Get-Drill $c
            $color = Get-LinkColor $c $action
            $v = if ($c.ContainsKey('Detail')) { $c.Detail } else { "=Fields!$($c.Field).Value" }
            $ind = if ($c -eq $cols[0]) { $groups.Count } else { 0 }
            $cells += '<TablixCell><CellContents>' + (New-Textbox -Name "$($name)_$(& $id $c)" -Value $v -Format $fmt -Border -NoPosition -Align $align -Action $action -Color $color -Indent $ind) + '</CellContents></TablixCell>'
        }
        $rowsXml += "<TablixRow><Height>0.25in</Height><TablixCells>$cells</TablixCells></TablixRow>"
    }
    $total = $DataSet.ContainsKey('Total') -and $DataSet.Total
    if ($total) {
        $cells = ''
        for ($i = 0; $i -lt $cols.Count; $i++) {
            $c = $cols[$i]
            $fmt = if ($c.ContainsKey('Format')) { $c.Format } else { '' }
            $align = if ($fmt -and $fmt -notmatch '^[gGdDtTfF]$') { 'Right' } else { '' }
            $v = if ($i -eq 0) { 'All devices' } else { & $agg $c '' }
            $cells += '<TablixCell><CellContents>' + (New-Textbox -Name "$($name)_t_$(& $id $c)" -Value $v -Format $fmt -Weight 'Bold' -Back $Theme.Total -Border -NoPosition -Align $align) + '</CellContents></TablixCell>'
        }
        $rowsXml += "<TablixRow><Height>0.25in</Height><TablixCells>$cells</TablixCells></TablixRow>"
    }

    # Row hierarchy, built inside out: details, then each group around what's below it.
    $first = & $id $cols[0]
    $inner = if ($details) {
        $vis = if ($collapsed) { "<Visibility><Hidden>true</Hidden><ToggleItem>$($name)_g$($groups.Count - 1)_$first</ToggleItem></Visibility>" } else { '' }
        $ds = if ($DataSet.ContainsKey('DetailSort')) { "<SortExpressions><SortExpression><Value>$(X $DataSet.DetailSort)</Value></SortExpression></SortExpressions>" } else { '' }
        "<TablixMember><Group Name=`"$($name)_Details`" />$ds$vis</TablixMember>"
    } else { '' }
    for ($g = $groups.Count - 1; $g -ge 0; $g--) {
        $gf = $groups[$g]
        $sortExpr = if ($gf.ContainsKey('Sort')) { $gf.Sort } else { "=Fields!$($gf.Field).Value" }
        $dir = if ($gf.ContainsKey('Descending') -and $gf.Descending) { '<Direction>Descending</Direction>' } else { '' }
        $vis = if ($collapsed -and $g -gt 0) { "<Visibility><Hidden>true</Hidden><ToggleItem>$($name)_g$($g - 1)_$first</ToggleItem></Visibility>" } else { '' }
        $inner = "<TablixMember><Group Name=`"$($name)_G$g`"><GroupExpressions><GroupExpression>=Fields!$($gf.Field).Value</GroupExpression></GroupExpressions></Group><SortExpressions><SortExpression><Value>$(X $sortExpr)</Value>$dir</SortExpression></SortExpressions><TablixMembers><TablixMember><KeepWithGroup>After</KeepWithGroup></TablixMember>$inner</TablixMembers>$vis</TablixMember>"
    }
    $totalMember = if ($total) { '<TablixMember><KeepWithGroup>Before</KeepWithGroup></TablixMember>' } else { '' }
    $empty = if ($DataSet.ContainsKey('EmptyText')) { $DataSet.EmptyText } else { 'No rows for this collection.' }
    $filter = New-Filter $DataSet
    $xml = @"
<Tablix Name="tbl_$name"><TablixBody><TablixColumns>$colXml</TablixColumns><TablixRows>$rowsXml</TablixRows></TablixBody><TablixColumnHierarchy><TablixMembers>$memberXml</TablixMembers></TablixColumnHierarchy><TablixRowHierarchy><TablixMembers><TablixMember><KeepWithGroup>After</KeepWithGroup><RepeatOnNewPage>true</RepeatOnNewPage></TablixMember>$inner$totalMember</TablixMembers></TablixRowHierarchy><NoRowsMessage>$(X $empty)</NoRowsMessage><DataSetName>$src</DataSetName>$filter<Top>$($Top)in</Top><Left>0in</Left><Height>0.5in</Height><Width>$($width)in</Width><Style><Border><Style>None</Style></Border><FontFamily>Segoe UI</FontFamily><FontSize>9pt</FontSize><Color>$($Theme.Subtle)</Color><PaddingLeft>3pt</PaddingLeft><PaddingTop>2pt</PaddingTop></Style></Tablix>
"@
    $fields = @($groups | ForEach-Object { $_.Field }) + @($cols | Where-Object { $_.ContainsKey('Field') } | ForEach-Object { $_.Field })
    $fields += @(Get-OwnFields $xml $name)
    [pscustomobject]@{ Xml = $xml; Width = $width; Height = 0.25 * (2 + $groups.Count + [int]$total) + 0.1; Fields = @($fields | Select-Object -Unique) }
}

function New-Tiles {
    # A row of big numbers from a one-row dataset (with Source: the first row of a shared dataset). Colour: green
    # at or past Target, amber up to Amber, red beyond; grey when the value is empty (the NoData text shows
    # instead). No Target: plain slate. PerRow = n wraps the tiles into rows of n.
    param([hashtable]$DataSet, [double]$Top)
    $name = Get-SetName $DataSet
    $tiles = @($DataSet.Tiles)
    $gap = 0.1
    $perRow = if ($DataSet.ContainsKey('PerRow')) { [int]$DataSet.PerRow } else { $tiles.Count }
    $w = [math]::Round(($bodyWidth - $gap * ($perRow - 1)) / $perRow, 3)
    $rowTop = $Top
    $xml = ''; $fields = @(); $i = 0
    foreach ($t in $tiles) {
        # A tile shows a field of a one-row dataset, or Expr: an aggregate over a dataset of many rows
        # (Sum(Fields!IsBehind.Value, "Devices")), named by Name.
        if ($t.ContainsKey('Expr')) { $v = "($($t.Expr))"; $tileName = $t.Name; $fields += @([regex]::Matches($t.Expr, 'Fields!(\w+)\.Value') | ForEach-Object { $_.Groups[1].Value }) }
        else { $v = "First(Fields!$($t.Field).Value, `"$name`")"; $tileName = $t.Field; $fields += $t.Field }
        $fmt = if ($t.ContainsKey('Format')) { $t.Format } else { 'N0' }
        $suffix = if ($t.ContainsKey('Suffix')) { $t.Suffix } else { '' }
        $noData = if ($t.ContainsKey('NoData')) { $t.NoData } else { 'no data' }
        $valueExpr = "=IIf(IsNothing($v), `"$noData`", Format($v, `"$fmt`") & `"$suffix`")"
        if ($t.ContainsKey('Target')) {
            $higher = -not ($t.ContainsKey('LowerIsBetter') -and $t.LowerIsBetter)
            $op = if ($higher) { '>=' } else { '<=' }
            $back = "=IIf(IsNothing($v), `"$($Theme.Muted)`", IIf($v $op $($t.Target), `"$($Theme.Good)`", IIf($v $op $($t.Amber), `"$($Theme.Amber)`", `"$($Theme.Bad)`")))"
        } else { $back = $Theme.Neutral }
        $caption = $t.Caption
        if ($t.ContainsKey('OfField')) {
            $fields += $t.OfField
            $caption = "=`"$($t.Caption) (`" & Format(First(Fields!$($t.OfField).Value, `"$name`"), `"N0`") & `" reporting)`""
        }
        $action = Get-Drill $t
        $left = [math]::Round(($i % $perRow) * ($w + $gap), 3)
        $Top = $rowTop + [math]::Floor($i / $perRow) * 1.15
        $xml += New-Textbox -Name "tile_$tileName" -Value $valueExpr -Top $Top -Left $left -Width $w -Height 0.6 -Size '22pt' -Weight 'Bold' -Color '#FFFFFF' -Back $back -Align 'Center' -VAlign 'Middle' -Action $action -NoGrow
        $xml += New-Textbox -Name "tile_$($tileName)_caption" -Value $caption -Top ($Top + 0.6) -Left $left -Width $w -Height 0.4 -Size '8pt' -Color '#FFFFFF' -Back $back -Align 'Center' -Action $action -NoGrow
        $i++
    }
    [pscustomobject]@{ Xml = $xml; Width = $bodyWidth; Height = 1.1 + 1.15 * ([math]::Ceiling($tiles.Count / $perRow) - 1); Fields = $fields }
}

function New-Properties {
    # Label and value pairs from a one-row dataset, in two columns. EmptyText shows when the dataset has no row.
    param([hashtable]$DataSet, [double]$Top)
    $name = $DataSet.Name
    $props = @($DataSet.Properties)
    $half = [math]::Ceiling($props.Count / 2)
    $xml = ''; $fields = @()
    for ($i = 0; $i -lt $props.Count; $i++) {
        $p = $props[$i]
        $fields += $p.Field
        $col = [math]::Floor($i / $half); $row = $i % $half
        $left = $col * 5.1; $y = [math]::Round($Top + $row * 0.25, 3)
        $fmt = if ($p.ContainsKey('Format')) { $p.Format } else { '' }
        # Outside a table a field needs its dataset named.
        $action = (Get-Drill $p) -replace 'Fields!(\w+)\.Value', "First(Fields!`$1.Value, &quot;$name&quot;)"
        $hide = if ($DataSet.ContainsKey('EmptyText')) { "=CountRows(`"$name`") = 0" } else { '' }
        $xml += New-Textbox -Name "$($name)_l_$($p.Field)" -Value $p.Label -Top $y -Left $left -Width 1.8 -Color $Theme.Subtle -NoGrow -Hidden $hide
        $xml += New-Textbox -Name "$($name)_$($p.Field)" -Value "=First(Fields!$($p.Field).Value, `"$name`")" -Top $y -Left ($left + 1.8) -Width 3.1 -Weight 'Bold' -Format $fmt -NoGrow -Hidden $hide -Action $action -Color $(if ($action) { $Theme.Link } else { $Theme.Text })
    }
    $height = $half * 0.25
    if ($DataSet.ContainsKey('EmptyText')) {
        $xml += New-Textbox -Name "$($name)_empty" -Value $DataSet.EmptyText -Top $Top -Left 0 -Width $bodyWidth -Height 0.3 -Weight 'Bold' -Color $Theme.Bad -Back '#FFFFFF' -Hidden "=CountRows(`"$name`") > 0"
    }
    [pscustomobject]@{ Xml = $xml; Width = $bodyWidth; Height = $height + 0.1; Fields = $fields }
}

function New-BarChart {
    # One horizontal bar per row, in the query's order, with the value printed on the bar. -Line: a line chart
    # over the rows in order (a trend), the value axis shown, Chart.Format for its labels. Chart.Drill makes
    # each bar (or point) open another report; its Params can use the row's fields.
    param([hashtable]$DataSet, [double]$Top, [double]$Left = 0, [double]$Width = 4.9, [switch]$Line)
    $name = $DataSet.Name
    $c = $DataSet.Chart
    $cat = $c.Category; $val = $c.Value
    $type = if ($Line) { 'Line' } else { 'Bar' }
    $reverse = if ($Line) { 'false' } else { 'true' }
    $valueVisible = if ($Line) { 'True' } else { 'False' }
    $labelFmt = if ($c.ContainsKey('Format')) { "<Format>$(X $c.Format)</Format>" } else { '' }
    $action = Get-Drill $c
    $marker = if ($Line) { '<ChartMarker><Type>Circle</Type><Size>5pt</Size><Style><Color>' + $Theme.Bar + '</Color></Style></ChartMarker>' } else { '<ChartMarker><Style /></ChartMarker>' }
    $seriesStyle = if ($Line) { "<Style><Border><Color>$($Theme.Bar)</Color><Width>2pt</Width></Border><Color>$($Theme.Bar)</Color></Style>" } else { "<Style><Color>$($Theme.Bar)</Color></Style>" }
    $valueRange = if ($c.ContainsKey('Max')) { "<CrossAt>NaN</CrossAt><Minimum>0</Minimum><Maximum>$($c.Max)</Maximum>" } else { '<CrossAt>NaN</CrossAt><Minimum>NaN</Minimum><Maximum>NaN</Maximum>' }
    $height = if ($c.ContainsKey('Height')) { [double]$c.Height } else { 2.4 }
    $axisOff = '<ChartMajorGridLines><Enabled>False</Enabled><Style><Border><Color>Gainsboro</Color></Border></Style></ChartMajorGridLines><ChartMinorGridLines><Style><Border><Color>Gainsboro</Color><Style>Dotted</Style></Border></Style></ChartMinorGridLines><ChartMinorTickMarks><Length>0.5</Length></ChartMinorTickMarks><CrossAt>NaN</CrossAt><Minimum>NaN</Minimum><Maximum>NaN</Maximum><ChartAxisScaleBreak><Style /></ChartAxisScaleBreak>'
    $xml = @"
<Chart Name="chart_$name"><ChartCategoryHierarchy><ChartMembers><ChartMember><Group Name="$($name)_Category"><GroupExpressions><GroupExpression>$(X $cat)</GroupExpression></GroupExpressions></Group><Label>$(X $cat)</Label></ChartMember></ChartMembers></ChartCategoryHierarchy><ChartSeriesHierarchy><ChartMembers><ChartMember><Label>$(X $c.Title)</Label></ChartMember></ChartMembers></ChartSeriesHierarchy><ChartData><ChartSeriesCollection><ChartSeries Name="$($name)_Series"><ChartDataPoints><ChartDataPoint><ChartDataPointValues><Y>=Sum(Fields!$val.Value)</Y></ChartDataPointValues><ChartDataLabel><Style><FontFamily>Segoe UI</FontFamily><FontSize>8pt</FontSize>$labelFmt</Style><UseValueAsLabel>true</UseValueAsLabel><Visible>true</Visible></ChartDataLabel>$action$seriesStyle$marker<DataElementOutput>Output</DataElementOutput></ChartDataPoint></ChartDataPoints><Type>$type</Type><Style /><ChartEmptyPoints><Style /><ChartMarker><Style /></ChartMarker><ChartDataLabel><Style /></ChartDataLabel></ChartEmptyPoints><ValueAxisName>Primary</ValueAxisName><CategoryAxisName>Primary</CategoryAxisName><ChartSmartLabel><CalloutLineColor>Black</CalloutLineColor><MinMovingDistance>0pt</MinMovingDistance></ChartSmartLabel></ChartSeries></ChartSeriesCollection></ChartData><ChartAreas><ChartArea Name="Default"><ChartCategoryAxes><ChartAxis Name="Primary"><Style><FontFamily>Segoe UI</FontFamily><FontSize>8pt</FontSize></Style><ChartAxisTitle><Caption /><Style><FontSize>8pt</FontSize></Style></ChartAxisTitle><Interval>1</Interval>$axisOff<Reverse>$reverse</Reverse></ChartAxis></ChartCategoryAxes><ChartValueAxes><ChartAxis Name="Primary"><Style><FontFamily>Segoe UI</FontFamily><FontSize>8pt</FontSize>$labelFmt</Style><ChartAxisTitle><Caption /><Style><FontSize>8pt</FontSize></Style></ChartAxisTitle>$($axisOff.Replace('<CrossAt>NaN</CrossAt><Minimum>NaN</Minimum><Maximum>NaN</Maximum>', $valueRange))<Visible>$valueVisible</Visible></ChartAxis></ChartValueAxes><Style><BackgroundColor>#FFFFFF</BackgroundColor></Style></ChartArea></ChartAreas><ChartLegends><ChartLegend Name="Default"><Hidden>true</Hidden><Style /><ChartLegendTitle><Caption /><Style /></ChartLegendTitle></ChartLegend></ChartLegends><ChartTitles><ChartTitle Name="Default"><Caption>$(X $c.Title)</Caption><Style><FontFamily>Segoe UI</FontFamily><FontSize>10pt</FontSize><FontWeight>Bold</FontWeight></Style></ChartTitle></ChartTitles><Palette>BrightPastel</Palette><ChartBorderSkin><Style><BackgroundColor>Gray</BackgroundColor><BackgroundGradientType>None</BackgroundGradientType><Color>White</Color></Style></ChartBorderSkin><ChartNoDataMessage Name="NoDataMessage"><Caption>$(X $(if ($c.ContainsKey('Empty')) { $c.Empty } else { 'No devices' }))</Caption><Style /></ChartNoDataMessage><DataSetName>$(Get-SetName $DataSet)</DataSetName>$(New-Filter $DataSet)<Top>$($Top)in</Top><Left>$($Left)in</Left><Height>$($height)in</Height><Width>$($Width)in</Width><Style><Border><Style>None</Style></Border></Style></Chart>
"@
    $fields = @([regex]::Matches($cat + ' ' + "Fields!$val.Value " + $action + ' ' + $(if ($DataSet.ContainsKey('Filter')) { $DataSet.Filter } else { '' }), 'Fields!(\w+)\.Value') | ForEach-Object { $_.Groups[1].Value } | Select-Object -Unique)
    [pscustomobject]@{ Xml = $xml; Width = $Width; Height = $height + 0.15; Fields = $fields }
}

function New-Strip {
    # One line of links: Links = @( @{ Text; Drill } ). No query of its own.
    param([hashtable]$DataSet, [double]$Top)
    $links = @($DataSet.Links); $w = [math]::Floor($bodyWidth / $links.Count * 100) / 100
    $xml = ''; $i = 0
    foreach ($l in $links) {
        $xml += New-Textbox -Name "$($DataSet.Name)_$i" -Value $l.Text -Top $Top -Left ([math]::Round($i * $w, 2)) -Width $w -Color $Theme.Link -Action (Get-Drill $l) -NoGrow
        $i++
    }
    [pscustomobject]@{ Xml = $xml; Width = $bodyWidth; Height = 0.25; Fields = @() }
}

function New-Links {
    # Every other collection or whole-site report in this build, a link each (collection reports open on the same
    # collection) with its description. Built from the definitions, so it can't go stale; a report left out of a pack isn't listed.
    # Device reports open from a device name in any report, so they're named in one line instead.
    param([hashtable]$DataSet, [double]$Top, [string]$Self)
    $xml = ''; $y = $Top; $i = 0
    $list = @($script:AllReports | Where-Object { $_.Name -ne $Self -and -not $_.ByDevice } | Sort-Object Name)
    foreach ($r in $list) {
        $drill = New-Drill @{ Report = $r.Name; Params = $(if ($r.BySite) { @{} } else { @{ CollID = '=Parameters!CollID.Value' } }) }
        $xml += New-Textbox -Name "link_$i" -Value $r.Name -Top $y -Left 0 -Width 2.4 -Weight 'Bold' -Color $Theme.Link -Action $drill -NoGrow
        $about = ($r.Description -split '(?<=\.)\s+', 2)[0]   # its first sentence
        $xml += New-Textbox -Name "link_$($i)_about" -Value $about -Top $y -Left 2.4 -Width ($bodyWidth - 2.4) -Height 0.25 -Color $Theme.Subtle
        $y += 0.3; $i++
    }
    $dev = @($script:AllReports | Where-Object { $_.ByDevice } | ForEach-Object { $_.Name } | Sort-Object)
    if ($dev) {
        $xml += New-Textbox -Name 'link_devices' -Value ('About one device: ' + ($dev -join ', ') + '. Click a device name in any report to open it.') -Top $y -Left 0 -Width $bodyWidth -Color $Theme.Subtle
        $y += 0.3
    }
    [pscustomobject]@{ Xml = $xml; Width = $bodyWidth; Height = $y - $Top; Fields = @() }
}

function New-DataSet {
    param([string]$Name, [string]$Sql, [string[]]$Params, [string[]]$Fields)
    $qp = ($Params | ForEach-Object { "<QueryParameter Name=`"@$_`"><Value>=Parameters!$_.Value</Value></QueryParameter>" }) -join ''
    $fx = ($Fields | ForEach-Object { "<Field Name=`"$_`"><DataField>$_</DataField></Field>" }) -join ''
    "<DataSet Name=`"$Name`"><Query><DataSourceName>$ds</DataSourceName><QueryParameters>$qp</QueryParameters><CommandText>$(X $Sql)</CommandText><Timeout>$timeout</Timeout></Query><Fields>$fx</Fields></DataSet>"
}

function New-ReportParameter {
    # A parameter a person picks: Name, Prompt, optional Default and Values (@(value, label) pairs).
    # AllowBlank = $true for free text that may be left empty. ValuesQuery = a .sql returning Value and Label:
    # the choices come from the site (dataset Values_<Name>), and the first row is the default unless Default is set.
    param([hashtable]$P)
    $x = "<ReportParameter Name=`"$($P.Name)`"><DataType>String</DataType>"
    if ($P.ContainsKey('Default')) { $x += "<DefaultValue><Values><Value>$(X $P.Default)</Value></Values></DefaultValue>" }
    elseif ($P.ContainsKey('ValuesQuery')) { $x += "<DefaultValue><DataSetReference><DataSetName>Values_$($P.Name)</DataSetName><ValueField>Value</ValueField></DataSetReference></DefaultValue>" }
    if ($P.ContainsKey('AllowBlank') -and $P.AllowBlank) { $x += '<AllowBlank>true</AllowBlank>' }
    $x += "<Prompt>$(X $P.Prompt)</Prompt>"
    if ($P.ContainsKey('Hidden') -and $P.Hidden) { $x += '<Hidden>true</Hidden>' }
    if ($P.ContainsKey('ValuesQuery')) {
        $x += "<ValidValues><DataSetReference><DataSetName>Values_$($P.Name)</DataSetName><ValueField>Value</ValueField><LabelField>Label</LabelField></DataSetReference></ValidValues>"
    }
    elseif ($P.ContainsKey('Values')) {
        $x += '<ValidValues><ParameterValues>' + ((@($P.Values) | ForEach-Object { "<ParameterValue><Value>$(X $_[0])</Value><Label>$(X $_[1])</Label></ParameterValue>" }) -join '') + '</ParameterValues></ValidValues>'
    }
    $x + '</ReportParameter>'
}

function Build-Report {
    param([string]$DefinitionPath)
    $def = Import-PowerShellDataFile -LiteralPath $DefinitionPath
    $byDevice = $def.ContainsKey('Scope') -and $def.Scope -eq 'Device'
    $bySite = $def.ContainsKey('Scope') -and $def.Scope -eq 'Site'
    if ($def.ContainsKey('Scope') -and -not ($byDevice -or $bySite)) { throw "$($def.Name): Scope is '$($def.Scope)'; it can be Device or Site." }
    $shared = Join-Path $root 'Queries\_Shared'
    $sets = @()
    $sets += New-DataSet -Name 'AdminID' -Sql (Read-Layer8Query (Join-Path $shared 'AdminID.sql')) -Params @('UserTokenSIDs') -Fields @('UserSIDs')

    # Parameters a person picks. Collection reports start with the collection picker, device reports with the name; whole-site reports have neither.
    $picked = @()
    if ($byDevice) {
        $picked += @{ Name = 'DeviceName'; Prompt = 'Device name' }
        # Hidden, and set by the click that opened the report: its collection, and the record's own ID (two records
        # can share a name). The queries use the ID only while it belongs to DeviceName, so typing another name works.
        $picked += @{ Name = 'FromColl'; Prompt = 'Opened from'; Default = 'SMS00001'; Hidden = $true }
        $picked += @{ Name = 'RecordID'; Prompt = 'Record'; Default = ''; AllowBlank = $true; Hidden = $true }
    }
    elseif (-not $bySite) {
        $sets += New-DataSet -Name 'Collections' -Sql (Read-Layer8Query (Join-Path $shared 'Collections.sql')) -Params @('UserSIDs') -Fields @('CollectionID', 'Label')
        $sets += New-DataSet -Name 'CollectionInfo' -Sql (Read-Layer8Query (Join-Path $shared 'CollectionInfo.sql')) -Params @('UserSIDs', 'CollID') -Fields @('CollectionName', 'MemberCount')
    }
    if ($def.ContainsKey('Parameters')) { $picked += @($def.Parameters) }
    $pickGroups = @{}
    foreach ($d in $def.DataSets) { if ($d.ContainsKey('Pick') -and $d.Pick) { $pickGroups[$d.Name] = @($d.Groups) } }
    if ($pickGroups.Count) { $picked += @{ Name = 'Only'; Prompt = 'Only (a click fills this in, clear it for all)'; Default = ''; AllowBlank = $true } }
    $values = @{}
    foreach ($p in $picked) { if ($p.ContainsKey('Values')) { $values[$p.Name] = @($p.Values | ForEach-Object { $_[0] }) } }
    $script:Current = [pscustomobject]@{ Name = $def.Name; ByDevice = $byDevice; BySite = $bySite; HasOnly = [bool]$pickGroups.Count; PickGroups = $pickGroups; Values = $values
        Choices = @(@($(if (-not $byDevice -and -not $bySite) { 'CollID' })) + @($picked | Where-Object { $_.Name -ne 'Only' } | ForEach-Object { $_.Name }) | Where-Object { $_ }) }
    # Choices that come from the site: one dataset per such parameter, given the parameters picked before it.
    $before = @('CollID')
    foreach ($p in $picked) {
        if ($p.ContainsKey('ValuesQuery')) {
            $vsql = Read-Layer8Query (Join-Path $root ('Queries\' + $p.ValuesQuery))
            $vparams = @('UserSIDs') + @($before | Where-Object { $vsql -match "@$_\b" })
            $sets += New-DataSet -Name "Values_$($p.Name)" -Sql $vsql -Params $vparams -Fields @('Value', 'Label')
        }
        $before += $p.Name
    }

    $body = ''
    $top = 0.0
    $body += New-Textbox -Name 'Title' -Value $def.Name -Top $top -Left 0 -Width $bodyWidth -Height 0.4 -Size '16pt' -Weight 'Bold' -Color $Theme.Title
    $top += 0.45
    $scope = if ($byDevice) { '="Device: " & Parameters!DeviceName.Value' }
             elseif ($bySite) { 'Whole site' }
             else { '="Collection: " & First(Fields!CollectionName.Value, "CollectionInfo") & " (" & Parameters!CollID.Value & "), " & Format(First(Fields!MemberCount.Value, "CollectionInfo"), "N0") & " members"' }
    $body += New-Textbox -Name 'Scope' -Value $scope -Top $top -Left 0 -Width $bodyWidth
    $top += 0.25
    if ($def.ContainsKey('DataAsOf')) {
        $a = $def.DataAsOf
        $body += New-Textbox -Name 'DataAsOf' -Value "=`"$($a.Label): `" & Format(First(Fields!$($a.Field).Value, `"$($a.DataSet)`"), `"g`")" -Top $top -Left 0 -Width $bodyWidth -Color $Theme.Subtle
        $top += 0.25
    }
    $body += New-Textbox -Name 'About' -Value $def.Description -Top $top -Left 0 -Width $bodyWidth -Color $Theme.Subtle
    $top += 0.4

    $maxWidth = $bodyWidth
    $chartLeft = $null; $chartHeight = 0   # bar charts sit two to a row
    $script:reportSets = @($def.DataSets | ForEach-Object { $_.Name })
    $setOrder = @(); $setFields = @{}; $setSql = @{}; $noteRefs = @()
    foreach ($d in $def.DataSets) {
        if ($d.ContainsKey('Source')) {
            if (-not $setFields.ContainsKey($d.Source)) { throw "$($def.Name): dataset $($d.Name) has Source '$($d.Source)', which isn't an earlier dataset." }
            $sql = $null
        } elseif ($d.ContainsKey('Query')) { $sql = Read-Layer8Query (Join-Path $root ('Queries\' + $d.Query)) }
        else { $sql = $null }
        $show = if ($d.ContainsKey('Show')) { $d.Show } else { 'Table' }
        $isChart = $show -in 'Bar', 'Line'
        if (-not $isChart -and $null -ne $chartLeft) { $top += $chartHeight; $chartLeft = $null }
        $hasHeading = $d.ContainsKey('Heading') -and -not $isChart
        if ($hasHeading) {
            $heading = $d.Heading
            if ($d.ContainsKey('Picked') -and $d.Picked) {
                $base = if ($heading -match '^=') { "($($heading.Substring(1)))" } else { '"' + $heading.Replace('"', '""') + '"' }
                $heading = "=$base & IIf(Parameters!Only.Value = `"`", `"`", `": `" & Parameters!Only.Value)"
            }
            $body += New-Textbox -Name "head_$($d.Name)" -Value $heading -Top $top -Left 0 -Width $bodyWidth -Height 0.3 -Size '11pt' -Weight 'Bold'
            $top += 0.32
        }
        if ($d.ContainsKey('Note')) {
            $noteRefs += @([regex]::Matches($d.Note, 'Fields!(\w+)\.Value,\s*"(\w+)"'))
            $body += New-Textbox -Name "note_$($d.Name)" -Value $d.Note -Top $top -Left 0 -Width $bodyWidth -Height 0.3 -Size '8pt' -Color $Theme.Subtle
            $top += 0.35
        }
        if ($d.ContainsKey('Cap')) {
            # The query stops at Cap rows: say so when it did. Two or more parts can share the dataset, so it counts that.
            $body += New-Textbox -Name "cap_$($d.Name)" -Value "=IIf(CountRows(`"$(Get-SetName $d)`") >= $($d.Cap), `"The first $('{0:N0}' -f $d.Cap) rows. Pick a smaller collection, or type more of the name, to see the rest.`", `"`")" -Top $top -Left 0 -Width $bodyWidth -Height 0.2 -Size '8pt' -Color $Theme.Bad
            $top += 0.22
        }
        switch ($show) {
            'Grouped'    {
                if ($d.ContainsKey('Tiles')) {
                    $tilePart = New-Tiles -DataSet $d -Top $top
                    $body += $tilePart.Xml
                    $top += $tilePart.Height + 0.15
                    $tileFields = $tilePart.Fields
                } else { $tileFields = @() }
                $part = New-GroupedTablix -DataSet $d -Top $top
                $part.Fields = @($part.Fields) + @($tileFields)
            }
            'Table'      { $part = New-Tablix -DataSet $d -Top $top }
            'Tiles'      { $part = New-Tiles -DataSet $d -Top $top }
            'Properties' { $part = New-Properties -DataSet $d -Top $top }
            'Strip'      { $part = New-Strip -DataSet $d -Top $top }
            'Links'      { $part = New-Links -DataSet $d -Top $top -Self $def.Name }
            { $_ -in 'Bar', 'Line' } {
                $left = if ($null -eq $chartLeft) { 0 } else { 5.1 }
                $part = New-BarChart -DataSet $d -Top $top -Left $left -Line:($show -eq 'Line')
                if ($null -eq $chartLeft) { $chartLeft = $left; $chartHeight = $part.Height } else { $top += [math]::Max($chartHeight, $part.Height); $chartLeft = $null }
            }
            default      { throw "$($def.Name): dataset $($d.Name) has an unknown Show '$show'." }
        }
        # Wider than the page between its margins, the last columns print on a page of their own (PDF, print, image).
        if ($part.Width -gt $bodyWidth + 0.001) { throw "$($def.Name): dataset $($d.Name) is $($part.Width) in wide; the page holds $bodyWidth in. Narrow its columns." }
        $fields = @($part.Fields)
        if ($d.ContainsKey('ExtraFields')) { $fields += @($d.ExtraFields) }
        if ($d.ContainsKey('Source')) {
            # Another view of an earlier dataset: no query of its own, its fields join that dataset's.
            $setFields[$d.Source] = @($setFields[$d.Source]) + $fields
            $body += $part.Xml
            if ($part.Width -gt $maxWidth) { $maxWidth = $part.Width }
            # Parts that take turns (ShowWhen) sit right under each other, so the hidden ones leave no gap.
            if (-not $isChart) { $top += $(if ($d.ContainsKey('ShowWhen')) { 0.5 } else { $part.Height + 0.15 }) }
            continue
        }
        if ($null -eq $sql) {
            # No query of its own (Links): layout only.
            $body += $part.Xml
            $top += $part.Height + 0.15
            continue
        }
        # A field the header uses (DataAsOf) must be declared too, even if nothing else shows it.
        if ($def.ContainsKey('DataAsOf') -and $def.DataAsOf.DataSet -eq $d.Name) { $fields += $def.DataAsOf.Field }
        $setOrder += $d.Name; $setFields[$d.Name] = @($fields); $setSql[$d.Name] = $sql
        $body += $part.Xml
        if ($part.Width -gt $maxWidth) { $maxWidth = $part.Width }
        if (-not $isChart) { $top += $part.Height + 0.15 }
    }
    if ($null -ne $chartLeft) { $top += $chartHeight }
    # A part's text can read another dataset too (EmptyText does): First(Fields!X.Value, "Set") is Set's field.
    $noteRefs += @([regex]::Matches(($body -join ''), 'Fields!(\w+)\.Value,\s*&quot;(\w+)&quot;') | Where-Object { $setFields.ContainsKey($_.Groups[2].Value) })
    foreach ($m in $noteRefs) { $setFields[$m.Groups[2].Value] = @($setFields[$m.Groups[2].Value]) + $m.Groups[1].Value }
    foreach ($n in $setOrder) {
        $sql = $setSql[$n]
        # Each dataset gets UserSIDs plus every picked parameter its SQL uses.
        $params = @('UserSIDs')
        foreach ($pn in @('CollID') + @($picked | ForEach-Object { $_.Name })) { if ($sql -match "@$pn\b" -and $params -notcontains $pn) { $params += $pn } }
        $sets += New-DataSet -Name $n -Sql $sql -Params $params -Fields @($setFields[$n] | Select-Object -Unique)
    }

    $footerText = if ($footerLead) { '="' + $footerLead + '  |  run " & Format(Globals!ExecutionTime, "g") & "  |  page " & Globals!PageNumber & " of " & Globals!TotalPages' }
                  else { '="Run " & Format(Globals!ExecutionTime, "g") & "  |  Page " & Globals!PageNumber & " of " & Globals!TotalPages' }
    $footer = New-Textbox -Name 'Footer' -Value $footerText -Top 0.05 -Left 0 -Width $bodyWidth -Color $Theme.Footer -Size '8pt'

    $pickedXml = @($picked | ForEach-Object { New-ReportParameter $_ })
    $names = @('UserTokenSIDs', 'UserSIDs')
    if (-not $byDevice -and -not $bySite) {
        $pickedXml = @('<ReportParameter Name="CollID"><DataType>String</DataType><DefaultValue><Values><Value>SMS00001</Value></Values></DefaultValue><Prompt>Collection</Prompt><ValidValues><DataSetReference><DataSetName>Collections</DataSetName><ValueField>CollectionID</ValueField><LabelField>Label</LabelField></DataSetReference></ValidValues></ReportParameter>') + $pickedXml
        $names += 'CollID'
    }
    $names += @($picked | ForEach-Object { $_.Name })
    # The report server takes 8 columns at most; more parameters go on a second row.
    $cells = ''
    $columns = [math]::Min(8, $names.Count)
    $rows = [math]::Ceiling($names.Count / 8)
    for ($i = 0; $i -lt $names.Count; $i++) { $cells += "<CellDefinition><ColumnIndex>$($i % 8)</ColumnIndex><RowIndex>$([math]::Floor($i / 8))</RowIndex><ParameterName>$($names[$i])</ParameterName></CellDefinition>" }
    $params = @"
<ReportParameters>
<ReportParameter Name="UserTokenSIDs"><DataType>String</DataType><DefaultValue><Values><Value>=SrsResources.UserIdentity.GetUserSIDs(User!UserID)</Value></Values></DefaultValue></ReportParameter>
<ReportParameter Name="UserSIDs"><DataType>String</DataType><DefaultValue><DataSetReference><DataSetName>AdminID</DataSetName><ValueField>UserSIDs</ValueField></DataSetReference></DefaultValue></ReportParameter>
$($pickedXml -join "`r`n")
</ReportParameters>
<ReportParametersLayout><GridLayoutDefinition><NumberOfColumns>$columns</NumberOfColumns><NumberOfRows>$rows</NumberOfRows><CellDefinitions>$cells</CellDefinitions></GridLayoutDefinition></ReportParametersLayout>
"@

    $rdl = @"
<?xml version="1.0" encoding="utf-8"?>
<Report xmlns="http://schemas.microsoft.com/sqlserver/reporting/2016/01/reportdefinition" xmlns:rd="http://schemas.microsoft.com/SQLServer/reporting/reportdesigner">
<Description>$(X $(if ($ReportsBrand.Name) { "$($ReportsBrand.Name) $version. $($def.Description)" } else { $def.Description }))</Description>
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

$footerLead = @($(if ($ReportsBrand.Name) { "$($ReportsBrand.Name) $version" }), $(if ($ReportsBrand.FooterNote) { $ReportsBrand.FooterNote })) | Where-Object { $_ }
$footerLead = $footerLead -join '  |  '
$footerLead = $footerLead.Replace('"', '""')
$outDir = if ($OutDir) { $OutDir } else { Join-Path $root 'Rdl' }
if (-not (Test-Path -LiteralPath $outDir)) { $null = New-Item -ItemType Directory -Path $outDir }
$stale = 0
# Every report in this build (for Links): name, description, and whether it's about one device.
$script:AllReports = @(foreach ($file in Get-ChildItem -LiteralPath (Join-Path $root 'Definitions') -Filter '*.psd1') {
    $d = Import-PowerShellDataFile -LiteralPath $file.FullName
    if ($Leave -contains $d.Name) { continue }
    [pscustomobject]@{ Name = $d.Name; Description = $d.Description; ByDevice = ($d.ContainsKey('Scope') -and $d.Scope -eq 'Device'); BySite = ($d.ContainsKey('Scope') -and $d.Scope -eq 'Site') }
})
foreach ($file in Get-ChildItem -LiteralPath (Join-Path $root 'Definitions') -Filter '*.psd1' | Sort-Object Name) {
    $report = Build-Report -DefinitionPath $file.FullName
    if ($Leave -contains $report.Name) { Write-Host "Left out: $($report.Name)"; continue }
    $null = [xml]$report.Rdl   # must parse
    # The report server refuses a description over 512 characters ("The Description field has a value that is not valid", Battery health, Dec 18).
    $desc = ([xml]$report.Rdl).Report.Description
    if ($desc -and $desc.Length -gt 512) { throw "$($report.Name): its description is $($desc.Length) characters with the brand in front; the report server takes 512. Shorten it in its definition." }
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
