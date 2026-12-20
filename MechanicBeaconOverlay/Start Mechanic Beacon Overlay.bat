@echo off
setlocal

rem Companion release 1.0.5; run at the same privilege level as WoW for chat input.
where powershell.exe >nul 2>nul
if errorlevel 1 (
  echo Windows PowerShell was not found. The companion needs Windows PowerShell 5.1.
  pause
  exit /b 1
)
if not exist "%~dp0MechanicBeaconOverlay.ps1" (
  echo MechanicBeaconOverlay.ps1 is missing from this folder.
  pause
  exit /b 1
)

powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -STA -File "%~dp0MechanicBeaconOverlay.ps1" -SkipUpdate
if errorlevel 1 (
  echo.
  echo The current companion script failed. Trying the previous known backup...
  if exist "%~dp0MechanicBeaconOverlay.ps1.bak" (
    powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -STA -File "%~dp0MechanicBeaconOverlay.ps1.bak" -SkipUpdate
    if not errorlevel 1 goto :done
  )
  echo.
  echo Startup failed. Check %%APPDATA%%\BeerAndPretzelsMechanicOverlay\startup-errors.log
  pause
  exit /b 1
)
:done
endlocal

