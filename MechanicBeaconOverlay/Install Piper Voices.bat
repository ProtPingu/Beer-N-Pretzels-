@echo off
setlocal
set "PIPER_ROOT=%APPDATA%\BeerAndPretzelsMechanicOverlay\Piper"
set "VOICE_DIR=%PIPER_ROOT%\voices"
set "PYTHON=%PIPER_ROOT%\venv\Scripts\python.exe"

if not exist "%PYTHON%" (
  set "PYTHON=%LOCALAPPDATA%\Programs\Python\Python312\python.exe"
)
if not exist "%PYTHON%" (
  echo Installing Python 3.12 for the local Piper voice engine...
  winget install --id Python.Python.3.12 --exact --scope user --silent --accept-source-agreements --accept-package-agreements
  set "PYTHON=%LOCALAPPDATA%\Programs\Python\Python312\python.exe"
)
if not exist "%PYTHON%" (
  echo Python installation was not found. Install Python 3.12 and run this file again.
  pause
  exit /b 1
)

if not exist "%PIPER_ROOT%\venv\Scripts\python.exe" (
  "%PYTHON%" -m venv "%PIPER_ROOT%\venv"
  if errorlevel 1 goto failed
  set "PYTHON=%PIPER_ROOT%\venv\Scripts\python.exe"
) else (
  set "PYTHON=%PIPER_ROOT%\venv\Scripts\python.exe"
)

if not exist "%VOICE_DIR%" mkdir "%VOICE_DIR%"
echo Installing or updating the local Piper engine...
"%PYTHON%" -m pip install --upgrade piper-tts
if errorlevel 1 goto failed

echo Downloading the English female and male medium voice models...
"%PYTHON%" -m piper_tts.download_voices --download-dir "%VOICE_DIR%" en_US-hfc_female-medium en_US-hfc_male-medium
if errorlevel 1 goto failed

curl.exe -L --fail --silent --show-error "https://huggingface.co/rhasspy/piper-voices/resolve/main/en/en_US/hfc_female/medium/MODEL_CARD" -o "%VOICE_DIR%\en_US-hfc_female-medium.MODEL_CARD"
curl.exe -L --fail --silent --show-error "https://huggingface.co/rhasspy/piper-voices/resolve/main/en/en_US/hfc_male/medium/MODEL_CARD" -o "%VOICE_DIR%\en_US-hfc_male-medium.MODEL_CARD"
echo %PYTHON%>"%PIPER_ROOT%\piper-python-path.txt"
echo Piper is ready. Restart the companion and choose a Piper voice.
echo Voice models are local and will work offline after this setup.
pause
exit /b 0

:failed
echo Piper setup failed. Check the messages above and try again.
pause
exit /b 1
