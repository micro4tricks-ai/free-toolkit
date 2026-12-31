@echo off
rem Free Toolkit: opens the app without Start.exe. Use this if your antivirus blocks Start.exe
rem (Start.exe is not code-signed, so some machine-learning scanners flag it - a false positive).
rem Windows then asks for admin rights for "Windows PowerShell", which is signed by Microsoft.
start "" /min "%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -STA -File "%~dp0app\FreeToolkit.ps1"
