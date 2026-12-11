@echo off
rem Deletes the fake Layer8Scale database (asks y/n). Undo for 6 and 6b.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%USERPROFILE%\source\repos\layer8\Reports\Test\Scale\Remove-Layer8ScaleDb.ps1" -SqlServer CM01.lab.internal
pause
