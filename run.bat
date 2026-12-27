@echo off
setlocal
cd /d "%~dp0"
title India House Price Predictor

call :find_r
if defined RS goto start

echo R is not installed. Installing it now with winget.
echo If Windows asks for permission, choose Yes.
echo.
where winget >nul 2>nul
if errorlevel 1 goto manual
winget install --exact --id RProject.R --source winget
call :find_r
if defined RS goto start

:manual
echo.
echo R could not be installed automatically. Opening the download page.
echo Install R from there, then double-click run.bat again.
start "" "https://cran.r-project.org/bin/windows/base/"
pause
exit /b 1

:start
echo Using "%RS%"
echo Starting. The first run installs R packages, which can take a few minutes.
"%RS%" run.R
pause
exit /b

rem Look for R on the PATH first, then in the usual install folders.
:find_r
set "RS="
where Rscript >nul 2>nul && set "RS=Rscript"
if defined RS exit /b
for /d %%D in ("%ProgramFiles%\R\R-*" "%LOCALAPPDATA%\Programs\R\R-*") do if exist "%%~D\bin\Rscript.exe" set "RS=%%~D\bin\Rscript.exe"
exit /b
