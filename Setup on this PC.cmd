@echo off
rem Copies the manager (and the downloads cache beside it, if any) to this PC and adds a desktop shortcut.
powershell -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "%~dp0tools\setup-kit.ps1"
