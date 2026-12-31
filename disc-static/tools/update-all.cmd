@echo off
rem Free Toolkit: update every installed program from its official source (needs internet).
chcp 65001 >nul
where winget >nul 2>nul || (echo WinGet is not installed. Install "App Installer" from the Microsoft Store. & pause & exit /b 1)
winget upgrade --all --silent --accept-source-agreements --accept-package-agreements
echo.
pause
