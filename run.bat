@echo off
setlocal
cd /d "%~dp0"
title House Price Predictor

if exist ".venv\ready.txt" goto start

echo First run: setting up. This can take a few minutes.
set "PY="
call :try py -3.13
call :try py -3.12
call :try py -3.14
call :try python
call :try "%USERPROFILE%\miniforge3\python.exe"
if defined PY goto venv

if exist "%USERPROFILE%\miniforge3\Scripts\conda.exe" (
  echo No Python 3.12 or newer found. Getting one with Miniforge.
  "%USERPROFILE%\miniforge3\Scripts\conda.exe" create -y -p ".python" python=3.13 || goto failed
  set PY=".python\python.exe"
  goto venv
)
echo Python 3.12 or newer is not installed. Installing it now with winget.
where winget >nul 2>nul
if errorlevel 1 goto manual
winget install --exact --id Python.Python.3.13 --source winget
call :try py -3.13
call :try python
call :try "%LOCALAPPDATA%\Programs\Python\Python313\python.exe"
if defined PY goto venv

:manual
echo Python could not be installed automatically. Install it from https://www.python.org/downloads/ and run this again.
goto failed

:venv
echo Using %PY%
rem Conda-based Pythons need these folders for secure downloads.
set "PATH=%~dp0.python\Library\bin;%PATH%;%USERPROFILE%\miniforge3\Library\bin"
%PY% -m venv .venv || goto failed
".venv\Scripts\python.exe" -m pip install -r requirements.txt || goto failed
echo ok> ".venv\ready.txt"

:start
echo.
echo Opening http://127.0.0.1:8000 - keep this window open. Press Ctrl+C to stop.
start "" /b ".venv\Scripts\python.exe" -c "import time,urllib.request as u,webbrowser as w;exec('for i in range(60):\n try:\n  u.urlopen(\'http://127.0.0.1:8000/api/health\',timeout=2);w.open(\'http://127.0.0.1:8000\');break\n except Exception: time.sleep(1)')"
".venv\Scripts\python.exe" -m uvicorn backend.app:app --port 8000
pause
exit /b

:try
if defined PY exit /b
%* -c "import sys;sys.exit(sys.version_info<(3,12))" >nul 2>nul && set PY=%*
exit /b

:failed
echo.
echo Setup did not finish. The message above says why.
pause
exit /b 1
