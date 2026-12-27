@echo off
setlocal
cd /d "%~dp0"
title House Price Predictor (R)

set "RS="
where Rscript >nul 2>nul && set "RS=Rscript"
if not defined RS for /d %%D in ("%ProgramFiles%\R\R-*" "%LOCALAPPDATA%\Programs\R\R-*") do if exist "%%~D\bin\Rscript.exe" set "RS=%%~D\bin\Rscript.exe"
if not defined RS (
  echo R is not installed. Get it from https://cran.r-project.org/bin/windows/base/ and run this again.
  pause
  exit /b 1
)

echo Starting. The first run installs R packages, which can take a few minutes.
"%RS%" run.R
pause
