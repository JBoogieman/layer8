@echo off
rem Shows what the unbranded pack would upload to ConfigMgr_LAB/Custom Reports. Changes nothing.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%USERPROFILE%\source\layer8-unbranded\pack\Reports\Deploy-Reports.ps1" -SiteServer CM01.lab.internal -WhatIf
pause
