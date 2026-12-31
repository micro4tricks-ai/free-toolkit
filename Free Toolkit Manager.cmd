@echo off
rem Opens the Free Toolkit program manager (tools\add-program.ps1) from wherever this folder is.
powershell -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "%~dp0tools\start-manager.ps1"
