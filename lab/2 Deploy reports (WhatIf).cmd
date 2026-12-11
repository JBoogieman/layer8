@echo off
rem Shows what the deploy would do on CM01's reporting point. Changes nothing.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%USERPROFILE%\source\repos\layer8\Reports\Deploy-Layer8Reports.ps1" -SiteServer CM01.lab.internal -WhatIf
pause
