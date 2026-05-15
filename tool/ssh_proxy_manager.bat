@echo off
REM Proxy Rotator SSH Manager
REM SSH Key: %USERPROFILE%\.ssh\grid_proxy_key
REM Server: dec_prx01@100.125.54.116

setlocal

SET "KEY=%USERPROFILE%\.ssh\grid_proxy_key"
SET "HOST=100.125.54.116"
SET "USER=dec_prx01"

color 0A
title Proxy Rotator SSH Manager

:menu
cls
echo ================================================
echo     PROXY ROTATOR SSH MANAGER
echo ================================================
echo.
echo  [1] Interactive SSH Session
echo  [2] System Status
echo  [3] Network Status
echo  [4] Service Status
echo  [5] View Logs
echo  [6] Connection Test
echo  [0] Exit
echo.
set /p choice="Select: "

if "%choice%"=="1" goto :interactive
if "%choice%"=="2" goto :status
if "%choice%"=="3" goto :network
if "%choice%"=="4" goto :service
if "%choice%"=="5" goto :logs
if "%choice%"=="6" goto :test
if "%choice%"=="0" goto :exit

:interactive
    echo Opening SSH session...
    start "" ssh -i "%KEY%" %USER%@%HOST%
    goto :menu

:status
    ssh -i "%KEY%" %USER%@%HOST% "echo === SYSTEM STATUS === && uptime && echo. && free -h && echo. && df -h && echo. && ps aux --sort=-%mem | head -10"
    pause
    goto :menu

:network
    ssh -i "%KEY%" %USER%@%HOST% "echo === NETWORK STATUS === && ip -br addr show && echo. && ss -tuln | head -20"
    pause
    goto :menu

:service
    ssh -i "%KEY%" %USER%@%HOST% "echo === SERVICES === && systemctl list-units --type=service --state=running --no-pager | grep -iE 'proxy|rotator|3proxy'"
    pause
    goto :menu

:logs
    ssh -i "%KEY%" %USER%@%HOST% "echo === RECENT LOGS === && tail -30 /var/log/syslog | grep -iE 'rotator|proxy|mobile'"
    pause
    goto :menu

:test
    ssh -i "%KEY%" %USER%@%HOST% "echo === CONNECTION TEST === && uptime && echo SUCCESS: SSH Key Login Works!"
    if %errorlevel%==0 (
        echo.
        echo [OK] Connection successful!
    ) else (
        echo.
        echo [ERROR] Connection failed!
    )
    pause
    goto :menu

:exit
endlocal
exit
