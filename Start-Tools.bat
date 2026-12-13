
@echo off
setlocal EnableExtensions
cd /d "%~dp0"

rem ---------------------------------------------------------------------
rem CONFIGURATION
rem ---------------------------------------------------------------------

set "LOADER=%~dp0ToolLoader.py"

set "PYTHON_DOWNLOAD=https://www.python.org/downloads/windows/"
set "WINGET_DOWNLOAD=https://github.com/microsoft/winget-cli/releases/latest"

set "PYTHON_MINIMUM=3,10"

rem ---------------------------------------------------------------------
rem DEPENDENCY CHECKS
rem ---------------------------------------------------------------------

:CHECK_DEPENDENCIES

call :REFRESH_PATH

call :CHECK_PYTHON
if errorlevel 1 goto PYTHON_MENU

call :CHECK_WINGET
if errorlevel 1 goto WINGET_MENU

goto RUN_LOADER


:CHECK_PYTHON

set "PYTHON_COMMAND="

py -3 -c "import sys; sys.exit(0 if sys.version_info >= (%PYTHON_MINIMUM%) else 1)" >nul 2>&1

if not errorlevel 1 (
    set "PYTHON_COMMAND=py -3"
    exit /b 0
)

python.exe -c "import sys; sys.exit(0 if sys.version_info >= (%PYTHON_MINIMUM%) else 1)" >nul 2>&1

if not errorlevel 1 (
    set "PYTHON_COMMAND=python.exe"
    exit /b 0
)

exit /b 1


:CHECK_WINGET

winget.exe --version >nul 2>&1
exit /b %errorlevel%


rem ---------------------------------------------------------------------
rem PYTHON INSTALLATION MENU
rem ---------------------------------------------------------------------

:PYTHON_MENU

cls
echo ============================================================
echo PYTHON INSTALLATION
echo ============================================================
echo.
echo Python is missing or does not meet the minimum version.
echo.
echo 1. Download and install Python
echo 2. Check again
echo 3. Cancel
echo.

choice /c 123 /n /m "Select an option: "

if errorlevel 255 goto CANCEL
if errorlevel 3 goto CANCEL
if errorlevel 2 goto CHECK_DEPENDENCIES
if errorlevel 1 goto INSTALL_PYTHON_ONLINE

goto CANCEL


:INSTALL_PYTHON_ONLINE

call :CHECK_WINGET

if errorlevel 1 (
    start "" "%PYTHON_DOWNLOAD%"
    echo.
    echo Download and install Python.
    echo Ensure Python is added to PATH.
    pause
    goto CHECK_DEPENDENCIES
)

winget.exe install --id Python.Python.3.13 --exact --accept-package-agreements --accept-source-agreements

if errorlevel 1 (
    echo.
    echo Python installation failed.
    pause
    goto PYTHON_MENU
)

goto CHECK_DEPENDENCIES


rem ---------------------------------------------------------------------
rem WINGET INSTALLATION MENU
rem ---------------------------------------------------------------------

:WINGET_MENU

cls
echo ============================================================
echo WINGET INSTALLATION
echo ============================================================
echo.
echo Windows Package Manager is not available.
echo.
echo 1. Download and install WinGet
echo 2. Check again
echo 3. Cancel
echo.

choice /c 123 /n /m "Select an option: "

if errorlevel 255 goto CANCEL
if errorlevel 3 goto CANCEL
if errorlevel 2 goto CHECK_DEPENDENCIES
if errorlevel 1 goto INSTALL_WINGET_ONLINE

goto CANCEL


:INSTALL_WINGET_ONLINE

powershell.exe -NoLogo -NoProfile -Command "$ErrorActionPreference = 'Stop'; Install-PackageProvider -Name NuGet -Force -Scope CurrentUser; Install-Module -Name Microsoft.WinGet.Client -Force -Scope CurrentUser -Repository PSGallery; Import-Module Microsoft.WinGet.Client; Repair-WinGetPackageManager"

if errorlevel 1 (
    echo.
    echo Automatic WinGet installation failed.
    echo Opening the official WinGet download page.
    start "" "%WINGET_DOWNLOAD%"
    pause
    goto CHECK_DEPENDENCIES
)

goto CHECK_DEPENDENCIES


rem ---------------------------------------------------------------------
rem ENVIRONMENT FUNCTIONS
rem ---------------------------------------------------------------------

:REFRESH_PATH

set "MACHINE_PATH="
set "USER_PATH="

for /f "tokens=2,*" %%A in ('reg query "HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\Environment" /v Path 2^>nul') do set "MACHINE_PATH=%%B"

for /f "tokens=2,*" %%A in ('reg query "HKCU\Environment" /v Path 2^>nul') do set "USER_PATH=%%B"

call set "PATH=%%MACHINE_PATH%%;%%USER_PATH%%"

set "PATH=%PATH%;%LOCALAPPDATA%\Microsoft\WindowsApps;%SystemRoot%\System32;%SystemRoot%"

exit /b 0


rem ---------------------------------------------------------------------
rem APPLICATION LAUNCHER
rem ---------------------------------------------------------------------

:RUN_LOADER

if not exist "%LOADER%" (
    echo.
    echo Python loader not found:
    echo %LOADER%
    pause
    endlocal
    exit /b 1
)

cls
echo ============================================================
echo WINTOOLS
echo ============================================================
echo.

%PYTHON_COMMAND% --version
winget.exe --version

echo.
echo Starting WinTools...
echo.

%PYTHON_COMMAND% "%LOADER%" %*

set "RESULT=%errorlevel%"

pause
endlocal & exit /b %RESULT%


rem ---------------------------------------------------------------------
rem CANCELLATION
rem ---------------------------------------------------------------------

:CANCEL

echo.
echo WinTools startup cancelled.
endlocal
exit /b 0
