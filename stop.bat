@echo off
chcp 65001 >nul
setlocal enabledelayedexpansion

title TestHub Stopper

set "ROOT_DIR=%~dp0"
set "ROOT_DIR=%ROOT_DIR:~0,-1%"
cd /d "%ROOT_DIR%"

set "BACKEND_PORT=8000"
set "FRONTEND_PORT=3000"
set "REDIS_PORT=6379"
set "REDIS_PATH=D:\Redis\Redis-x64-5.0.10"
set "REDIS_CLI=%REDIS_PATH%\redis-cli.exe"
set "POWERSHELL_EXE=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"

if not exist "%POWERSHELL_EXE%" set "POWERSHELL_EXE=powershell"

echo ============================================
echo             TestHub Stopper
echo ============================================
echo Project: %ROOT_DIR%
echo.

call :stop_celery
call :stop_backend
call :stop_frontend
call :stop_redis
call :stop_wrappers
call :stop_testhub_windows
call :show_status

echo.
echo ============================================
echo              Stop complete
echo ============================================
echo.
call :wait_if_interactive
exit /b 0

:stop_celery
echo [1/4] Stopping Celery worker...
"%POWERSHELL_EXE%" -NoProfile -ExecutionPolicy Bypass -Command ^
  "$root=$env:ROOT_DIR; $targets=Get-CimInstance Win32_Process -ErrorAction SilentlyContinue | Where-Object { $_.Name -in @('cmd.exe','python.exe') -and $_.CommandLine -like '*celery*' -and $_.CommandLine -like '*-A backend*' -and $_.CommandLine -like ('*' + $root + '*') }; if (-not $targets) { Write-Host 'No Celery worker found.'; exit 0 }; foreach ($p in $targets) { Write-Host ('Stopping Celery PID ' + $p.ProcessId); Stop-Process -Id $p.ProcessId -Force -ErrorAction SilentlyContinue }"
exit /b 0

:stop_backend
echo.
echo [2/4] Stopping Django backend...
call :stop_port %BACKEND_PORT% "manage.py"
exit /b 0

:stop_frontend
echo.
echo [3/4] Stopping Vue frontend...
call :stop_port %FRONTEND_PORT% "vite"
exit /b 0

:stop_redis
echo.
echo [4/4] Stopping Redis...
if exist "%REDIS_CLI%" (
    "%REDIS_CLI%" -h 127.0.0.1 -p %REDIS_PORT% shutdown >nul 2>nul
    call :sleep 1
)
call :is_port_listening %REDIS_PORT%
if errorlevel 1 (
    echo Redis is stopped or was not running.
    exit /b 0
)
"%POWERSHELL_EXE%" -NoProfile -ExecutionPolicy Bypass -Command ^
  "$redisPath=$env:REDIS_PATH; $targets=Get-CimInstance Win32_Process -ErrorAction SilentlyContinue | Where-Object { $_.Name -eq 'redis-server.exe' -and ($_.ExecutablePath -like ($redisPath + '*') -or $_.CommandLine -like ('*' + $redisPath + '*')) }; if (-not $targets) { Write-Host 'Redis port is still in use, but it was not started from the configured Redis path.'; exit 0 }; foreach ($p in $targets) { Write-Host ('Stopping Redis PID ' + $p.ProcessId); Stop-Process -Id $p.ProcessId -Force -ErrorAction SilentlyContinue }"
exit /b 0

:stop_port
set "TARGET_PORT=%~1"
set "MATCH_TEXT=%~2"
set "FOUND_PORT_PROCESS=0"
for /f "tokens=5" %%p in ('netstat -ano ^| findstr ":%TARGET_PORT%" ^| findstr "LISTENING"') do (
    set "FOUND_PORT_PROCESS=1"
    echo Stopping port %TARGET_PORT% PID %%p
    taskkill /PID %%p /F /T >nul 2>nul
)
if "%FOUND_PORT_PROCESS%"=="0" echo Port %TARGET_PORT% is not listening.
exit /b 0

:stop_wrappers
echo.
echo Cleaning startup wrapper processes...
"%POWERSHELL_EXE%" -NoProfile -ExecutionPolicy Bypass -Command ^
  "$root=$env:ROOT_DIR; $redisPath=$env:REDIS_PATH; $targets=Get-CimInstance Win32_Process -ErrorAction SilentlyContinue | Where-Object { $_.Name -eq 'cmd.exe' -and (($_.CommandLine -like ('*' + $root + '*') -and ($_.CommandLine -like '*manage.py runserver*' -or $_.CommandLine -like '*npm.cmd*run dev*' -or $_.CommandLine -like '*celery*')) -or ($_.CommandLine -like ('*' + $redisPath + '*') -and $_.CommandLine -like '*redis-server.exe*')) }; if (-not $targets) { Write-Host 'No startup wrappers found.'; exit 0 }; foreach ($p in $targets) { Write-Host ('Stopping wrapper PID ' + $p.ProcessId); Stop-Process -Id $p.ProcessId -Force -ErrorAction SilentlyContinue }"
exit /b 0

:stop_testhub_windows
echo.
echo Closing remaining TestHub command windows...
"%POWERSHELL_EXE%" -NoProfile -ExecutionPolicy Bypass -Command ^
  "$targets=Get-Process cmd -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowTitle -like 'TestHub Redis*' -or $_.MainWindowTitle -like 'TestHub Celery*' -or $_.MainWindowTitle -like 'TestHub Backend*' -or $_.MainWindowTitle -like 'TestHub Frontend*' }; if (-not $targets) { Write-Host 'No TestHub service windows found.'; exit 0 }; foreach ($p in $targets) { Write-Host ('Closing window PID ' + $p.Id + ' : ' + $p.MainWindowTitle); Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue }"
exit /b 0

:show_status
echo.
echo Current port status:
netstat -ano | findstr ":%BACKEND_PORT% :%FRONTEND_PORT% :%REDIS_PORT%"
exit /b 0

:is_port_listening
netstat -ano | findstr ":%1" | findstr "LISTENING" >nul 2>nul
if errorlevel 1 exit /b 1
exit /b 0

:sleep
"%POWERSHELL_EXE%" -NoProfile -Command "Start-Sleep -Seconds %1" >nul 2>nul
exit /b 0

:wait_if_interactive
if /i "%TESTHUB_NO_PAUSE%"=="1" exit /b 0
pause
exit /b 0
