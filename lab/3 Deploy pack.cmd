@echo off
rem Uploads the unbranded pack to ConfigMgr_LAB/Custom Reports on CM01 (asks y/n first). The Layer8 folder is not touched.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%USERPROFILE%\source\layer8-unbranded\pack\Reports\Deploy-Reports.ps1" -SiteServer CM01.lab.internal
pause
