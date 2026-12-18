@echo off
rem Uploads every Layer8 report to ConfigMgr_LAB/Layer8 on CM01 (asks y/n first). Battery health replaces the older one there.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Check-Branch.ps1" || (pause & exit /b 1)
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%USERPROFILE%\source\repos\layer8\Reports\Deploy-Layer8Reports.ps1" -SiteServer CM01.lab.internal
pause
