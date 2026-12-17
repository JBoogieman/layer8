@echo off
rem Removes the unbranded pack's reports from ConfigMgr_LAB/Custom Reports (asks y/n first). The Layer8 folder stays.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%USERPROFILE%\source\layer8-unbranded\pack\Reports\Deploy-Reports.ps1" -SiteServer CM01.lab.internal -Uninstall
pause
