@echo off
chcp 65001 >nul
setlocal enabledelayedexpansion

title TestHub Starter

set "ROOT_DIR=%~dp0"
set "ROOT_DIR=%ROOT_DIR:~0,-1%"
cd /d "%ROOT_DIR%"

set "VENV_PATH=%ROOT_DIR%\venv"
set "PYTHON_PATH=%VENV_PATH%\Scripts\python.exe"
set "BACKEND_PORT=8000"
set "FRONTEND_PORT=3000"
set "FRONTEND_HOST=0.0.0.0"
set "REDIS_PATH=D:\Redis\Redis-x64-5.0.10"
set "REDIS_PORT=6379"
set "LOG_DIR=%ROOT_DIR%\logs\startup"
set "POWERSHELL_EXE=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"

if not exist "%LOG_DIR%" mkdir "%LOG_DIR%" >nul 2>nul
if not exist "%POWERSHELL_EXE%" set "POWERSHELL_EXE=powershell"
for /f %%i in ('""%POWERSHELL_EXE%" -NoProfile -Command "Get-Date -Format yyyyMMdd_HHmmss""') do set "START_TS=%%i"
if not defined START_TS set "START_TS=%RANDOM%%RANDOM%"

echo ============================================
echo             TestHub Starter
echo ============================================
echo Project: %ROOT_DIR%
echo Logs:    %LOG_DIR%
echo.

call :check_python || goto :failed
call :check_node || goto :failed
call :check_backend || goto :failed
call :prepare_database || goto :failed
call :start_redis || goto :failed
call :start_celery || goto :failed
call :start_backend || goto :failed
call :start_frontend || goto :failed

echo.
echo ============================================
echo             Startup complete
echo ============================================
echo Redis:    127.0.0.1:%REDIS_PORT%
echo Backend:  http://127.0.0.1:%BACKEND_PORT%
echo Admin:    http://127.0.0.1:%BACKEND_PORT%/admin/
echo API docs: http://127.0.0.1:%BACKEND_PORT%/api/docs/
echo Frontend: http://127.0.0.1:%FRONTEND_PORT%/
echo.
echo Service logs are in: %LOG_DIR%
echo ============================================
echo.
call :wait_if_interactive
exit /b 0

:check_python
echo [1/7] Checking Python virtual environment...
if not exist "%PYTHON_PATH%" (
    echo Python venv was not found: %PYTHON_PATH%
    call :repair_venv || exit /b 1
)
"%PYTHON_PATH%" --version >nul 2>nul
if errorlevel 1 (
    echo Python venv exists but cannot start. Repairing it...
    call :repair_venv || exit /b 1
)
"%PYTHON_PATH%" --version || exit /b 1
"%PYTHON_PATH%" -m pip check
if errorlevel 1 (
    echo Error: Python dependency conflicts were found.
    exit /b 1
)
"%PYTHON_PATH%" -c "import PIL.Image, pydantic_core, pymysql" >nul 2>nul
if errorlevel 1 (
    echo Error: Required Python packages cannot be imported.
    echo Try: "%PYTHON_PATH%" -m pip install --force-reinstall --no-cache-dir -r requirements.txt
    exit /b 1
)
exit /b 0

:repair_venv
call :find_base_python || (
    echo Error: No usable base Python was found.
    echo Set TESTHUB_PYTHON to a Python 3.12 executable, then run start.bat again.
    exit /b 1
)
echo Using base Python: %BASE_PYTHON%
if exist "%VENV_PATH%" (
    "%BASE_PYTHON%" -m venv --upgrade "%VENV_PATH%"
) else (
    "%BASE_PYTHON%" -m venv "%VENV_PATH%"
)
if errorlevel 1 exit /b 1
exit /b 0

:find_base_python
if defined TESTHUB_PYTHON if exist "%TESTHUB_PYTHON%" (
    set "BASE_PYTHON=%TESTHUB_PYTHON%"
    exit /b 0
)
if exist "D:\python\python3.12.9\python.exe" (
    set "BASE_PYTHON=D:\python\python3.12.9\python.exe"
    exit /b 0
)
for /f "delims=" %%p in ('py -3.12 -c "import sys; print(sys.executable)" 2^>nul') do (
    set "BASE_PYTHON=%%p"
    exit /b 0
)
for /f "delims=" %%p in ('where python 2^>nul') do (
    "%%p" -c "import sys; raise SystemExit(0 if sys.version_info[:2] == (3, 12) else 1)" >nul 2>nul
    if not errorlevel 1 (
        set "BASE_PYTHON=%%p"
        exit /b 0
    )
)
exit /b 1

:check_node
echo.
echo [2/7] Checking Node.js and frontend dependencies...
call :find_npm || exit /b 1
for %%I in ("%NPM_CMD%") do set "NODE_DIR=%%~dpI"
set "PATH=%NODE_DIR%;%PATH%"
node --version || exit /b 1
call "%NPM_CMD%" --version || exit /b 1
if not exist "%ROOT_DIR%\frontend\node_modules" (
    echo frontend\node_modules was not found. Installing frontend dependencies...
    pushd "%ROOT_DIR%\frontend"
    call "%NPM_CMD%" install
    if errorlevel 1 (
        popd
        echo Error: npm install failed.
        exit /b 1
    )
    popd
)
exit /b 0

:find_npm
for /f "delims=" %%p in ('where npm.cmd 2^>nul') do (
    set "NPM_CMD=%%p"
    exit /b 0
)
if exist "D:\node\nodejs\npm.cmd" (
    set "NPM_CMD=D:\node\nodejs\npm.cmd"
    exit /b 0
)
if exist "C:\Program Files\nodejs\npm.cmd" (
    set "NPM_CMD=C:\Program Files\nodejs\npm.cmd"
    exit /b 0
)
for /d %%d in ("%LOCALAPPDATA%\nvm\v*") do if exist "%%d\npm.cmd" (
    set "NPM_CMD=%%d\npm.cmd"
    exit /b 0
)
echo Error: npm.cmd was not found. Install Node.js or add it to PATH.
exit /b 1

:check_backend
echo.
echo [3/7] Running Django checks...
"%PYTHON_PATH%" manage.py check
if errorlevel 1 (
    echo Error: Django check failed.
    exit /b 1
)
exit /b 0

:prepare_database
echo.
echo [4/7] Preparing database...
"%PYTHON_PATH%" -c "from decouple import config; import pymysql; db=config('DB_NAME', default='testhub'); db_safe=db.replace('`','``'); conn=pymysql.connect(host=config('DB_HOST', default='127.0.0.1'), port=int(config('DB_PORT', default='3306')), user=config('DB_USER', default='root'), password=config('DB_PASSWORD', default=''), charset='utf8mb4', autocommit=True); cur=conn.cursor(); cur.execute(f'CREATE DATABASE IF NOT EXISTS `{db_safe}` CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci'); print('Database ready:', db)"
if errorlevel 1 (
    echo Error: database creation/check failed. Verify MySQL is running and .env DB_* settings are correct.
    exit /b 1
)
"%PYTHON_PATH%" manage.py migrate --noinput
if errorlevel 1 (
    echo Error: Django migrations failed.
    exit /b 1
)
exit /b 0

:start_redis
echo.
echo [5/8] Checking Redis...
set "REDIS_EXE=%REDIS_PATH%\redis-server.exe"
set "REDIS_CLI=%REDIS_PATH%\redis-cli.exe"
set "REDIS_CONF=%REDIS_PATH%\redis-6379.conf"

if exist "%REDIS_CLI%" (
    "%REDIS_CLI%" -h 127.0.0.1 -p %REDIS_PORT% ping >nul 2>nul
    if not errorlevel 1 (
        echo Redis is already running on 127.0.0.1:%REDIS_PORT%.
        exit /b 0
    )
)

if not exist "%REDIS_EXE%" (
    echo Warning: Redis executable was not found: %REDIS_EXE%
    echo Continuing without starting Redis. Celery, captcha, or WebSocket features may be unavailable.
    exit /b 0
)

set "REDIS_OUT=%LOG_DIR%\redis_%START_TS%.out.log"
set "REDIS_ERR=%LOG_DIR%\redis_%START_TS%.err.log"
if exist "%REDIS_CONF%" (
    start "TestHub Redis" /D "%REDIS_PATH%" "%COMSPEC%" /k echo TestHub Redis is running. Close this window to stop Redis. ^&^& call "%REDIS_EXE%" "%REDIS_CONF%"
) else (
    start "TestHub Redis" /D "%REDIS_PATH%" "%COMSPEC%" /k echo TestHub Redis is running. Close this window to stop Redis. ^&^& call "%REDIS_EXE%" --bind 127.0.0.1 --port %REDIS_PORT%
)

call :sleep 2
if exist "%REDIS_CLI%" (
    "%REDIS_CLI%" -h 127.0.0.1 -p %REDIS_PORT% ping >nul 2>nul
    if errorlevel 1 (
        echo Warning: Redis did not return PONG after startup.
        call :show_recent_logs "%REDIS_OUT%" "%REDIS_ERR%"
    ) else (
        echo Redis started.
    )
)
exit /b 0

:start_celery
echo.
echo [6/8] Starting Celery worker...
call :is_port_listening %REDIS_PORT%
if errorlevel 1 (
    echo Warning: Redis port is not listening. Skipping Celery worker.
    exit /b 0
)
set "CELERY_OUT=%LOG_DIR%\celery_%START_TS%.out.log"
set "CELERY_ERR=%LOG_DIR%\celery_%START_TS%.err.log"
call :is_celery_running
if not errorlevel 1 (
    echo Celery worker is already running. Skipping duplicate startup.
    exit /b 0
)
start "TestHub Celery" /D "%ROOT_DIR%" "%COMSPEC%" /k echo TestHub Celery worker is running. Close this window to stop Celery. ^&^& call "%PYTHON_PATH%" -m celery -A backend worker -l info --pool=solo --concurrency=1
call :sleep 3
call :is_celery_running
if errorlevel 1 (
    echo Warning: Celery worker did not stay running.
    call :show_recent_logs "%CELERY_OUT%" "%CELERY_ERR%"
) else (
    echo Celery worker started.
)
exit /b 0

:start_backend
echo.
echo [7/8] Starting Django backend...
call :is_port_listening %BACKEND_PORT%
if not errorlevel 1 (
    echo Backend port %BACKEND_PORT% is already in use.
    call :show_port_owner %BACKEND_PORT%
    exit /b 0
)
set "BACKEND_OUT=%LOG_DIR%\backend_%START_TS%.out.log"
set "BACKEND_ERR=%LOG_DIR%\backend_%START_TS%.err.log"
start "TestHub Backend" /D "%ROOT_DIR%" "%COMSPEC%" /k echo TestHub Django backend is running. Close this window to stop the backend. ^&^& call "%PYTHON_PATH%" manage.py runserver --noreload 0.0.0.0:%BACKEND_PORT%
call :wait_for_port %BACKEND_PORT% 30
if errorlevel 1 (
    echo Error: Backend did not listen on %BACKEND_PORT%.
    call :show_recent_logs "%BACKEND_OUT%" "%BACKEND_ERR%"
    exit /b 1
)
echo Django backend started.
exit /b 0

:start_frontend
echo.
echo [8/8] Starting Vue frontend...
call :is_port_listening %FRONTEND_PORT%
if not errorlevel 1 (
    echo Frontend port %FRONTEND_PORT% is already in use.
    call :show_port_owner %FRONTEND_PORT%
    exit /b 0
)
set "FRONTEND_OUT=%LOG_DIR%\frontend_%START_TS%.out.log"
set "FRONTEND_ERR=%LOG_DIR%\frontend_%START_TS%.err.log"
start "TestHub Frontend" /D "%ROOT_DIR%\frontend" "%COMSPEC%" /k echo TestHub Vue frontend is running. Close this window to stop the frontend. ^&^& call "%NPM_CMD%" run dev -- --host %FRONTEND_HOST% --port %FRONTEND_PORT% --strictPort
call :wait_for_port %FRONTEND_PORT% 30
if errorlevel 1 (
    echo Error: Frontend did not listen on %FRONTEND_PORT%.
    call :show_recent_logs "%FRONTEND_OUT%" "%FRONTEND_ERR%"
    exit /b 1
)
echo Vue frontend started.
exit /b 0

:is_port_listening
netstat -ano | findstr ":%1" | findstr "LISTENING" >nul 2>nul
if errorlevel 1 exit /b 1
exit /b 0

:show_port_owner
netstat -ano | findstr ":%1" | findstr "LISTENING"
exit /b 0

:wait_for_port
set "WAIT_PORT=%~1"
set "WAIT_SECONDS=%~2"
for /l %%s in (1,1,%WAIT_SECONDS%) do (
    call :is_port_listening %WAIT_PORT%
    if not errorlevel 1 exit /b 0
    call :sleep 1
)
exit /b 1

:is_celery_running
"%POWERSHELL_EXE%" -NoProfile -Command "$root=$env:ROOT_DIR; $p=Get-CimInstance Win32_Process -ErrorAction SilentlyContinue | Where-Object { $_.CommandLine -like ('*' + $root + '*') -and $_.CommandLine -like '*celery*' -and $_.CommandLine -like '*-A backend*' }; if ($p) { exit 0 } else { exit 1 }" >nul 2>nul
exit /b %errorlevel%

:show_recent_logs
set "OUT_LOG=%~1"
set "ERR_LOG=%~2"
echo Recent log output:
"%POWERSHELL_EXE%" -NoProfile -Command "$files=@($env:OUT_LOG,$env:ERR_LOG) | Where-Object { $_ -and (Test-Path -LiteralPath $_) }; foreach ($f in $files) { Write-Host ('--- ' + $f); Get-Content -LiteralPath $f -Tail 40 -ErrorAction SilentlyContinue }"
exit /b 0

:sleep
"%POWERSHELL_EXE%" -NoProfile -Command "Start-Sleep -Seconds %1" >nul 2>nul
exit /b 0

:wait_if_interactive
if /i "%TESTHUB_NO_PAUSE%"=="1" exit /b 0
pause
exit /b 0

:failed
echo.
echo ============================================
echo             Startup failed
echo ============================================
echo Check the output above and logs in:
echo %LOG_DIR%
echo ============================================
echo.
call :wait_if_interactive
exit /b 1
