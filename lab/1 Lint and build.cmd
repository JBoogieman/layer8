@echo off
rem Lints every report query (with the self test), rebuilds the reports and checks the .rdl files match what is committed. Changes nothing on the site.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Check-Branch.ps1" || (pause & exit /b 1)
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%USERPROFILE%\source\repos\layer8\Reports\Test\Test-Layer8ReportsLint.ps1" -SelfTest
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%USERPROFILE%\source\repos\layer8\Reports\Build-Layer8Reports.ps1"
git -C "%USERPROFILE%\source\repos\layer8" status --porcelain Reports/Rdl
echo If any .rdl is listed above, the build differs from the commit: tell Claude.
pause
