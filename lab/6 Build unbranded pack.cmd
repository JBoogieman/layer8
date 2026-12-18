@echo off
rem Builds and checks the unbranded pack (14 reports now, with Battery health and its MOF). Temp folder and Build\Release only.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Check-Branch.ps1" || (pause & exit /b 1)
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%USERPROFILE%\source\repos\layer8\tools\New-ReportsPackUnbranded.ps1" -SelfTest
pause
