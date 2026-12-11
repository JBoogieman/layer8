@echo off
rem Checks every query and report against the portability rules and proves each rule catches a broken example. Read-only.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%USERPROFILE%\source\repos\layer8\Reports\Test\Test-Layer8ReportsLint.ps1" -SelfTest
pause
