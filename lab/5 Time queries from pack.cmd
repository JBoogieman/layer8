@echo off
rem Runs the pack's timing script against CM_LAB, the way it would run at work. Numbers only. Read-only.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%USERPROFILE%\source\layer8-unbranded\pack\Reports\Tools\Test-QueryTimings.ps1" -SqlServer CM01.lab.internal -Database CM_LAB
pause
