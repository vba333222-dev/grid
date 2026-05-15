@echo off
REM SSH Proxy Rotator Management Script
REM Server: 100.125.54.116
REM User: dec_prx01
REM Modems: 20x 4G

setlocal

SET "KEY=%USERPROFILE%\.ssh\grid_proxy_key"
SET "HOST=100.125.54.116"
SET "USER=dec_prx01"

echo ========================================
echo    Proxy Rotator Management
echo ========================================
echo.

:menu
echo Select option:
echo [1] Interactive SSH Session
echo [2] System Status (uptime, memory, disk)
echo [3] Network Status
echo [4] Modem Status
echo [5] Service Status
echo [6] Restart Proxy Service
echo [7] View Logs
echo [8] Connection Test
echo [0] Exit
echo.
set /p choice="Choice: "

if "%choice%"=="1" goto interactive
if "%choice%"=="2" goto status
if "%choice%"=="3" goto network
if "%choice%"=="4" goto modem
if "%choice%"=="5" goto service
if "%choice%"=="6" goto restart
if "%choice%"=="7" goto logs
if "%choice%"=="8" goto test
if "%choice%"=="0" exit

:interactive
    echo Opening interactive SSH session...
    "%KEY:~0,-13%plink.exe" -ssh -i "%KEY%" %USER%@%HOST%
    goto menu

:status
    echo.
    echo === SYSTEM STATUS ===
    plink -batch -i "%KEY%" %USER%@%HOST% "uptime && echo. && free -h && echo. && df -h"
    goto menu

:network
    echo.
    echo === NETWORK STATUS ===
    plink -batch -i "%KEY%" %USER%@%HOST% "ip addr show && echo. && ip route && echo. && ss -tuln"
    goto menu

:modem
    echo.
    echo === MODEM STATUS ===
    plink -batch -i "%KEY%" %USER%@%HOST% "ls -la /dev/ttyUSB* 2>/dev/null || echo 'No USB modems found' && echo. && sudo systemctl status modem-manager 2>/dev/null | head -20"
    goto menu

:service
    echo.
    echo === SERVICE STATUS ===
    plink -batch -i "%KEY%" %USER%@%HOST% "sudo systemctl status proxy-rotator --no-pager"
    goto menu

:restart
    echo.
    echo Restarting proxy service...
    plink -batch -i "%KEY%" %USER%@%HOST% "echo 'Restarting...' && sudo systemctl restart proxy-rotator && echo 'Service restarted successfully!' && sudo systemctl status proxy-rotator --no-pager"
    goto menu

:logs
    echo.
    echo === RECENT LOGS ===
    plink -batch -i "%KEY%" %USER%@%HOST% "sudo journalctl -u proxy-rotator --no-pager -n 50"
    goto menu

:test
    echo.
    echo Testing connection...
    plink -batch -i "%KEY%" %USER%@%HOST% "echo 'Connection successful!' && uptime"
    goto menu

:end
endlocal
