@echo off
rem Renders every report in ConfigMgr_LAB/Layer8 as you and as LAB\l8analyst. Asks for its password. Read-only.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%USERPROFILE%\source\repos\layer8\Reports\Test\Test-Layer8ReportsRender.ps1" -SiteServer CM01.lab.internal
pause
