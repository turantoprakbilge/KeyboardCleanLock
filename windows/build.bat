@echo off
setlocal enabledelayedexpansion

echo ========================================================
echo Building KeyboardCleanLock for Windows
echo ========================================================

cd /d "%~dp0\.."

where cl >nul 2>&1
if %ERRORLEVEL% EQU 0 (
    echo [1/2] Compiling Windows Resources with rc.exe...
    rc /nologo /fo "Sources\KeyboardCleanLockWindows\Resource.res" "Sources\KeyboardCleanLockWindows\Resource.rc"
    if %ERRORLEVEL% NEQ 0 (
        echo Error compiling resources!
        exit /b 1
    )

    echo [2/2] Compiling C++ Win32 application with MSVC (cl.exe)...
    cl /nologo /O2 /W4 /MT /DUNICODE /D_UNICODE ^
       /Fe:KeyboardCleanLock.exe ^
       "Sources\KeyboardCleanLockWindows\main.cpp" ^
       "Sources\KeyboardCleanLockWindows\Resource.res" ^
       /link /SUBSYSTEM:WINDOWS user32.lib gdi32.lib shell32.lib comctl32.lib uxtheme.lib

    if %ERRORLEVEL% EQU 0 (
        echo.
        echo ========================================================
        echo Successfully built KeyboardCleanLock.exe!
        echo Run KeyboardCleanLock.exe to start.
        echo ========================================================
        del /f /q "Sources\KeyboardCleanLockWindows\Resource.res" main.obj 2>nul
        exit /b 0
    ) else (
        echo Compilation failed!
        exit /b 1
    )
)

where g++ >nul 2>&1
if %ERRORLEVEL% EQU 0 (
    echo [1/2] Compiling Windows Resources with windres...
    windres -i "Sources/KeyboardCleanLockWindows/Resource.rc" -o "Sources/KeyboardCleanLockWindows/Resource.o"
    if %ERRORLEVEL% NEQ 0 (
        echo Error compiling resources!
        exit /b 1
    )

    echo [2/2] Compiling C++ Win32 application with MinGW (g++)...
    g++ -O2 -municode -mwindows -static ^
        "Sources/KeyboardCleanLockWindows/main.cpp" ^
        "Sources/KeyboardCleanLockWindows/Resource.o" ^
        -o KeyboardCleanLock.exe ^
        -luser32 -lgdi32 -lshell32 -lcomctl32 -luxtheme

    if %ERRORLEVEL% EQU 0 (
        echo.
        echo ========================================================
        echo Successfully built KeyboardCleanLock.exe!
        echo Run KeyboardCleanLock.exe to start.
        echo ========================================================
        del /f /q "Sources\KeyboardCleanLockWindows\Resource.o" 2>nul
        exit /b 0
    ) else (
        echo Compilation failed!
        exit /b 1
    )
)

echo ERROR: Neither MSVC (cl.exe) nor MinGW (g++) was found in PATH.
echo Please run this script from Visual Studio Developer Command Prompt or install MinGW.
exit /b 1
