@echo off
setlocal

rem Companion release 1.0.3; PowerShell STA is required for safe chat-box typing.

rem Require elevation every time this launcher starts.
fltmc >nul 2>&1
if errorlevel 1 (
  powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
  exit /b
)

powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File "%~dp0MechanicBeaconOverlay.ps1"
if errorlevel 1 (
  echo.
  echo Beer And Pretzels Overlay failed to start. The error is shown above.
  pause
)
endlocal

