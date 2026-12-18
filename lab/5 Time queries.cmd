@echo off
rem Times every report query on CM_LAB: names, row counts and timings only. Read-only.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%USERPROFILE%\source\repos\layer8\Reports\Test\Invoke-Layer8Queries.ps1" -SqlServer CM01 -Database CM_LAB
pause
