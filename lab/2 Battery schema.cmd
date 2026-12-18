@echo off
rem Lists the battery views and functions in CM_LAB with their columns and row counts. Read-only. Run before and after the MOF import.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Get-BatterySchema.ps1"
pause
