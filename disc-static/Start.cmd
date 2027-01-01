@echo off
rem Free Toolkit: opens the app without Start.exe. Use this if your antivirus blocks Start.exe
rem (Start.exe is not code-signed, so some machine-learning scanners flag it - a false positive).
rem Windows then asks for admin rights for "Windows PowerShell", which is signed by Microsoft.
if not exist "%~dp0app\FreeToolkit.ps1" (
  rem Started from inside the zip file: Windows takes out only this one file.
  chcp 65001 >nul
  echo.
  echo   Extract the whole zip file first: right-click it, choose "Extract All", then run Start.cmd from the new folder.
  echo.
  echo   فُكّ ضغط الملف كله أولًا: انقر عليه بالزر الأيمن واختر «استخراج الكل»، ثم شغّل Start.cmd من المجلد الجديد.
  echo.
  pause
  exit /b 1
)
start "" /min "%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -STA -File "%~dp0app\FreeToolkit.ps1"
