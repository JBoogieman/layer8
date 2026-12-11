@echo off
rem Refills Layer8Scale on CM01 with 100,000 devices (asks y/n). Undo: 9 Remove scale DB.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%USERPROFILE%\source\repos\layer8\Reports\Test\Scale\New-Layer8ScaleDb.ps1" -SqlServer CM01.lab.internal -Devices 100000
pause
