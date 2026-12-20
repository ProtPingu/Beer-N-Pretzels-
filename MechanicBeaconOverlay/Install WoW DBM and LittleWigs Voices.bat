@echo off
setlocal
set "ADDONS=G:\World of Warcraft\_forever_\Interface\AddOns"
if not exist "%ADDONS%" (
  echo Could not find the default WoW Forever AddOns folder.
  set /p "ADDONS=Paste your WoW Forever Interface\AddOns folder path: "
)
if not exist "%ADDONS%" (
  echo The AddOns folder does not exist: "%ADDONS%"
  pause
  exit /b 1
)

set "ZIP=%TEMP%\BBVoicePack-v1.5.0-forever.zip"
echo Downloading the WoW Forever voice pack from CurseForge...
curl.exe -L --fail --retry 2 --silent --show-error "https://www.curseforge.com/api/v1/mods/1790725/files/9804724/download" -o "%ZIP%"
if errorlevel 1 (
  echo Download failed. Check your connection and try again.
  pause
  exit /b 1
)

echo Installing the DBM and BigWigs voice folders into:
echo %ADDONS%
set "MB_ADDONS=%ADDONS%"
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -Command "$ErrorActionPreference='Stop'; $zip=Join-Path $env:TEMP 'BBVoicePack-v1.5.0-forever.zip'; Expand-Archive -LiteralPath $zip -DestinationPath $env:MB_ADDONS -Force"
if errorlevel 1 (
  echo Installation failed. The downloaded ZIP is still at %ZIP%
  pause
  exit /b 1
)

del "%ZIP%" >nul 2>&1
echo Installed. Restart WoW completely, then choose a BB voice in DBM or BigWigs.
echo LittleWigs uses BigWigs' voice settings. These are preset game callout clips.
pause
endlocal
