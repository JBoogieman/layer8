@echo off
rem Renders every report as you and as LAB\l8analyst and checks role-based access. Asks for l8analyst's password. Read-only.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%USERPROFILE%\source\repos\layer8\Reports\Test\Test-Layer8ReportsRender.ps1" -SiteServer CM01.lab.internal
pause
