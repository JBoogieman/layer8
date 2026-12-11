@echo off
rem Times every report query against the real lab database. Numbers only. Read-only.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%USERPROFILE%\source\repos\layer8\Reports\Test\Invoke-Layer8Queries.ps1" -SqlServer CM01.lab.internal -Database CM_LAB
pause
