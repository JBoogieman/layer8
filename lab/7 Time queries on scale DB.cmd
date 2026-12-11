@echo off
rem Times every report query against Layer8Scale. Numbers only. Read-only.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%USERPROFILE%\source\repos\layer8\Reports\Test\Invoke-Layer8Queries.ps1" -SqlServer CM01.lab.internal -Database Layer8Scale
pause
