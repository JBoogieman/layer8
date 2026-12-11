@echo off
rem Uploads the Layer8 reports to ConfigMgr_LAB/Layer8 on CM01 (asks y/n first).
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%USERPROFILE%\source\repos\layer8\Reports\Deploy-Layer8Reports.ps1" -SiteServer CM01.lab.internal
pause
