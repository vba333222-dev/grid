@echo off
REM SSH Remote Client Script using Plink
REM Usage: ssh_remote.bat [host] [username] [password] [commands...]

setlocal enabledelayedexpansion

SET "HOST=%1"
SET "USERNAME=%2"
SET "PASSWORD=%3"
SET "PLINK=C:\Program Files\PuTTY\plink.exe"

if "%HOST%"=="" (
    echo Usage: ssh_remote.bat [host] [username] [password] [commands...]
    echo Example: ssh_remote.bat 100.125.54.116 dec_prx01 mypass "systemctl status nginx"
    exit /b 1
)

if "%USERNAME%"=="" (
    set /p USERNAME="Username: "
)

if "%PASSWORD%"=="" (
    set /p PASSWORD="Password: "
)

REM Build command line
SET "CMD=%USERNAME%@%HOST%"

REM Check if commands are provided
if "%~4"=="" (
    REM Interactive session
    echo Starting interactive SSH session to %CMD%...
    "%PLINK%" -ssh -batch -pw "%PASSWORD%" %CMD%
) else (
    REM Non-interactive with commands
    SET "COMMANDS="
    :collect_args
    if not "%4"=="" (
        if defined COMMANDS (
            SET "COMMANDS=!COMMANDS! && %4"
        ) else (
            SET "COMMANDS=%4"
        )
        shift
        goto collect_args
    )
    
    echo Executing on %CMD%: !COMMANDS!
    echo.
    "%PLINK%" -ssh -batch -pw "%PASSWORD%" %CMD% "!COMMANDS!"
)

endlocal
