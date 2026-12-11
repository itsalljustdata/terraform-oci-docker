@echo off
setlocal EnableDelayedExpansion
cd /d "%~dp0"

set "PowerShellHost=pwsh.exe"
where !PowerShellHost! >nul 2>&1
if errorlevel 1 set "PowerShellHost=powershell.exe"

set "DefaultVarFile=terraform.tfvars"
set "DefaultVM=delboy"
set "Action=apply"
set "ExtraArgs=-var-file="%DefaultVarFile%""
set "VM="
set "VarFileAdded="
set "DryRun=0"

REM Default to no console reading
set "console=0"
REM Default to waiting for console output (*IF* console is enabled)
set "wait=--wait"

:parse_arguments
if "%~1"=="" goto arguments_done
set "Arg=%~1"

if /i "!Arg!"=="--wait" (
  set "wait=--wait"
  shift
  goto parse_arguments
)
if /i "!Arg!"=="--no-wait" (
  set "wait="
  shift
  goto parse_arguments
)
if /i "!Arg!"=="--console" (
  set "console=1"
  shift
  goto parse_arguments
)
if /i "!Arg!"=="--no-console" (
  set "console=0"
  shift
  goto parse_arguments
)
if /i "!Arg!"=="apply" (
  set "Action=apply"
  shift
  goto parse_arguments
)
if /i "!Arg!"=="preserve" (
  set "Action=preserve"
  shift
  goto parse_arguments
)
if /i "!Arg!"=="destroy" (
  set "Action=destroy"
  shift
  goto parse_arguments
)
if /i "!Arg!"=="output" (
  set "Action=output"
  shift
  goto parse_arguments
)
if /i "!Arg!"=="console" (
  set "Action=console"  
  shift
  goto parse_arguments
)
if /i "!Arg!"=="--dry-run" (
  set "DryRun=1"
  shift
  goto parse_arguments
)

if not defined VM (
  set "TfVarsPath=!Arg!.tfvars"
  if exist "!TfVarsPath!" (
    set "VM=!Arg!"
    set "VarFileAdded=!TfVarsPath!"
    shift
    goto parse_arguments
  )
)

set "ExtraArgs=!ExtraArgs! %~1"
shift
goto parse_arguments

:arguments_done
if not defined VarFileAdded (
  echo No VM specified, using default: %DefaultVM%
  set "VM=%DefaultVM%"
  set "TfVarsPath=%DefaultVM%.tfvars"
  if exist "!TfVarsPath!" (
    set "VarFileAdded=!TfVarsPath!"
  )
)
set "ExtraArgs=!ExtraArgs! -var-file="!VarFileAdded!""

if "%DryRun%"=="1" (
  set "ExtraArgs=!ExtraArgs! --dry-run"
)

terraform workspace new !VM! 1>nul 2>&1
terraform workspace select !VM! 1>nul

echo .\tf_apply.ps1 %Action% %ExtraArgs%
"%PowerShellHost%" -NoProfile -ExecutionPolicy Bypass -File ".\tf_apply.ps1" %Action% %ExtraArgs%

set "ERRLVL=!ERRORLEVEL!"
if not "!ERRLVL!"=="0" exit /b !ERRLVL!

if "!DryRun!"=="1" goto afterConsole
if "!Action!"=="output" goto afterConsole
if "!console!"=="0" goto afterConsole

echo Getting Console Output
echo .\console.bat --workspace !VM! !wait!
.\console.bat --workspace !VM! !wait!
set "ERRLVL=!ERRORLEVEL!"

:afterConsole


exit /b !ERRLVL!