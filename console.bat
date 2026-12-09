@echo off
rem python -m py_compile get_console_history.py
if "%1" == "" (
    echo Usage: console.bat [arguments]
    exit /b 1
)
python get_console_history.py %*