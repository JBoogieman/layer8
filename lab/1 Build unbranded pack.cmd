@echo off
rem Builds the unbranded reports pack from the repo (temp folder and Build\Release only), checks it, then unpacks it
rem into source\layer8-unbranded\pack for the next steps. Changes nothing on the site.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%USERPROFILE%\source\repos\layer8\tools\New-ReportsPackUnbranded.ps1" -SelfTest
if errorlevel 1 (echo Pack checks failed. Not unpacking. & pause & exit /b 1)
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Expand-Pack.ps1"
pause
