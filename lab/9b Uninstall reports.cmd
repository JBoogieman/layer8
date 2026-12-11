@echo off
rem Removes ConfigMgr_LAB/Layer8 from CM01's report server (asks y/n). Undo for 3.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%USERPROFILE%\source\repos\layer8\Reports\Deploy-Layer8Reports.ps1" -SiteServer CM01.lab.internal -Uninstall
pause
