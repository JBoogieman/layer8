<#
    Lists every view and function in the site database whose name mentions BATTERY, with its columns, and a row count
    for each view. Run before and after importing Battery-Health.mof (and after one hardware inventory) to see the
    names ConfigMgr gave the three classes and whether it made fn_rbac_ versions. Read-only: catalog queries and
    COUNT(*) only. Writes Reports\Test\Results\BatterySchema-<time>.md in the repo.
#>
param([string]$SqlServer = 'CM01', [string]$Database = 'CM_LAB')
$ErrorActionPreference = 'Stop'
$b = New-Object System.Data.SqlClient.SqlConnectionStringBuilder
$b['Data Source'] = $SqlServer; $b['Initial Catalog'] = $Database; $b['Integrated Security'] = $true; $b['ApplicationIntent'] = 'ReadOnly'
$c = New-Object System.Data.SqlClient.SqlConnection $b.ConnectionString; $c.Open()
function Q([string]$Sql) { $cmd = $c.CreateCommand(); $cmd.CommandTimeout = 120; $cmd.CommandText = $Sql; $t = New-Object System.Data.DataTable; $t.Load($cmd.ExecuteReader()); ,$t }
$lines = New-Object System.Collections.Generic.List[string]
$lines.Add("# Battery objects in $Database, $(Get-Date -Format 'yyyy-MM-dd HH:mm')"); $lines.Add('')
$objs = Q "SELECT SCHEMA_NAME(o.schema_id) AS sch, o.name, o.type_desc FROM sys.objects AS o WHERE o.name LIKE N'%BATTER%' AND o.type IN ('V', 'IF', 'TF', 'U') ORDER BY o.name, sch"
if (-not $objs.Rows.Count) { $lines.Add('None.') }
foreach ($o in $objs.Rows) {
    $cols = Q "SELECT c.name + ' ' + t.name AS c FROM sys.columns AS c JOIN sys.types AS t ON t.user_type_id = c.user_type_id WHERE c.object_id = OBJECT_ID(N'[$($o.sch)].[$($o.name)]') ORDER BY c.column_id"
    $count = ''
    if ($o.type_desc -eq 'VIEW') { $count = ', rows: ' + (Q "SELECT COUNT(*) AS n FROM [$($o.sch)].[$($o.name)]").Rows[0].n }
    $lines.Add("- **$($o.sch).$($o.name)** ($($o.type_desc)$count): " + (($cols.Rows | ForEach-Object { $_.c }) -join ', '))
}
$c.Close()
$out = Join-Path $HOME ('source\repos\layer8\Reports\Test\Results\BatterySchema-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.md')
$null = New-Item -ItemType Directory -Path (Split-Path $out) -Force
$lines | Set-Content -Path $out -Encoding UTF8
$lines | Out-Host
Write-Host "Written: $out" -ForegroundColor Green
