@echo off
setlocal EnableExtensions DisableDelayedExpansion
cd /d "%~dp0"

rem Usage: dist.bat [Release^|Debug]   (default: Release)
rem   Release -> dist\bin\*.exe         launcher without -Debug
rem   Debug   -> dist_debug\bin\Debug\* launcher with -Debug
rem Build ALL_BUILD first, then run this; it only packages.

set "CONFIG=%~1"
if "%CONFIG%"=="" set "CONFIG=Release"
if /i "%CONFIG%"=="release" set "CONFIG=Release"
if /i "%CONFIG%"=="debug"   set "CONFIG=Debug"
if /i not "%CONFIG%"=="Release" if /i not "%CONFIG%"=="Debug" goto :bad_usage

set "DISTDIR=dist"
set "BINDIR=bin"
set "LAUNCHER_EXE=bin\cxluax.exe"
set "LAUNCHER_FLAGS="
if /i "%CONFIG%"=="Debug" set "DISTDIR=dist_debug"
if /i "%CONFIG%"=="Debug" set "BINDIR=bin\Debug"
if /i "%CONFIG%"=="Debug" set "LAUNCHER_EXE=bin\Debug\cxluax.exe"
if /i "%CONFIG%"=="Debug" set "LAUNCHER_FLAGS= -Debug"

rem Absolute repo root (no trailing backslash); the repo data\ may itself be a junction.
for %%I in ("%~dp0.") do set "ROOT=%%~fI"
set "DATA_TARGET=%ROOT%\data"

echo === Preflight (%CONFIG%) ===
for %%F in (CXEngine.exe CXServer.exe cxluax.exe cxluadbg.dll) do (
    if not exist "bin\%CONFIG%\%%F" (
        echo [ERROR] bin\%CONFIG%\%%F not found - build the %CONFIG% configuration first.
        goto :fail
    )
)
for %%D in (font icon shader storage tables) do (
    if not exist "assets\%%D\" (
        echo [ERROR] assets\%%D not found.
        goto :fail
    )
)
if not exist "assets\font\simsun.ttc" (
    echo [ERROR] assets\font\simsun.ttc not found - the launcher cannot create its font.
    goto :fail
)
if not exist "scripts\" (
    echo [ERROR] scripts\ not found.
    goto :fail
)
if not exist "data\" echo [WARN] repo data\ not found - %DISTDIR% will have no data junction.

echo === Cleaning %DISTDIR% ===
rem Remove a previous data junction with plain rmdir (deletes only the link,
rem never the target) before rmdir /s, then verify. Never rmdir /s a tree
rem that still contains a junction.
fsutil reparsepoint query "%DISTDIR%\data" >nul 2>&1
if not errorlevel 1 (
    echo Removing junction %DISTDIR%\data ...
    rmdir "%DISTDIR%\data"
    if errorlevel 1 (
        echo [ERROR] cannot remove junction %DISTDIR%\data.
        echo         Close any running launcher/client/server and retry.
        goto :fail
    )
    fsutil reparsepoint query "%DISTDIR%\data" >nul 2>&1
    if not errorlevel 1 (
        echo [ERROR] %DISTDIR%\data is still a reparse point after rmdir - aborting for safety.
        goto :fail
    )
)
if exist "%DISTDIR%\" rmdir /s /q "%DISTDIR%"
if exist "%DISTDIR%\" (
    echo [ERROR] cannot remove %DISTDIR% - close any running launcher/client/server and retry.
    goto :fail
)

echo === Binaries (%CONFIG%) ===
mkdir "%DISTDIR%\%BINDIR%" 2>nul
for %%F in (CXEngine.exe CXServer.exe cxluax.exe cxluadbg.dll) do (
    copy /y "bin\%CONFIG%\%%F" "%DISTDIR%\%BINDIR%\" >nul || goto :fail
)

echo === Assets ===
for %%D in (font icon shader storage tables) do (
    call :copydir "assets\%%D" "%DISTDIR%\assets\%%D"
    if errorlevel 1 goto :fail
)

echo === Scripts ===
call :copydir "scripts" "%DISTDIR%\scripts"
if errorlevel 1 goto :fail

echo === Data (junction) ===
if exist "data\" (
    mklink /J "%DISTDIR%\data" "%DATA_TARGET%"
    if errorlevel 1 (
        echo [WARN] mklink /J failed - %DISTDIR%\data not created.
    ) else (
        echo [OK] %DISTDIR%\data -^> %DATA_TARGET%
    )
) else (
    echo [WARN] skipping junction - repo data\ is missing.
)

echo === Launcher ===
(
    echo @echo off
    echo cd /d "%%~dp0"
    echo start "" "%LAUNCHER_EXE%" "--cwd=%%cd%%/" --script_path=scripts/launcher/%LAUNCHER_FLAGS%
) > "%DISTDIR%\launcher.bat"
if errorlevel 1 goto :fail

echo.
echo Done: %DISTDIR%\ (%CONFIG%)
echo Run:  %DISTDIR%\launcher.bat
echo Note: %DISTDIR%\assets\storage was reset from the repo sample files.
echo       Close all clients/servers started from %DISTDIR% before re-running.
exit /b 0

:bad_usage
echo Usage: dist.bat [Release^|Debug]
exit /b 2

:fail
echo.
echo [ERROR] dist.bat failed - %DISTDIR% may be incomplete.
exit /b 1

:copydir
if not exist "%~1\" (
    echo [ERROR] missing directory: %~1
    exit /b 1
)
xcopy /e /i /y /q "%~1" "%~2" >nul
if errorlevel 1 (
    echo [ERROR] xcopy failed: %~1 -^> %~2
    exit /b 1
)
exit /b 0
