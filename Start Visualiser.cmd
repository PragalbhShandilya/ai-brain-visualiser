@echo off
setlocal DisableDelayedExpansion
cd /d "%~dp0"
rem Read-only enumeration of installed runtimes. Never ask a Python
rem manager/launcher to install or select an unavailable interpreter.
set "PYTHON_MANAGER_AUTOMATIC_INSTALL=false"
set "PYLAUNCHER_ALLOW_INSTALL="
set "PYLAUNCHER_ALWAYS_INSTALL="
set "PYLAUNCHER_DRYRUN="
set "VISUALISER_PY="
if not defined AI_BRAIN_PYTHON goto list
set "candidate=%AI_BRAIN_PYTHON%"
call :candidate
goto launch
:list
where py.exe >nul 2>&1
if errorlevel 1 goto missing
for /f "tokens=1,*" %%A in ('py -0p 2^>nul') do (
  set "candidate=%%B"
  call :candidate
)
:launch
if not defined VISUALISER_PY goto missing
"%VISUALISER_PY%" -I -B portable_app.py %*
exit /b %errorlevel%
:candidate
if defined VISUALISER_PY exit /b 0
if not defined candidate exit /b 0
if "%candidate:~0,1%"=="*" set "candidate=%candidate:~1%"
for /f "tokens=* delims= " %%T in ("%candidate%") do set "candidate=%%T"
if not "%candidate:~1,2%"==":\" exit /b 0
echo "%candidate%" | findstr /I /L /C:"WindowsApps" >nul
if not errorlevel 1 exit /b 0
if not exist "%candidate%" exit /b 0
for %%Q in ("%candidate%") do if /I not "%%~xQ"==".exe" exit /b 0
"%candidate%" -I -B -c "import sys; sys.exit(0 if sys.version_info >= (3,9) else 1)" >nul 2>&1
if errorlevel 1 exit /b 0
set "VISUALISER_PY=%candidate%"
exit /b 0
:missing
echo No known existing Python 3.9+ executable found. Nothing was downloaded.
echo Supply the absolute local python.exe path in AI_BRAIN_PYTHON or run it directly.
exit /b 2
