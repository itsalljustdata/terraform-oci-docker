@echo off
setlocal EnableExtensions EnableDelayedExpansion

set "TerraformWorkspaces="
set "ParamWorkspaceName="
for /f "tokens=1,*" %%a in ('terraform workspace list') do (
  if "%%a"=="*" (
    set "ParamWorkspaceName=%%b"
  ) else (
    set "ParamWorkspaceName=%%a"
  )
  set "TerraformWorkspaces=!TerraformWorkspaces! !ParamWorkspaceName!"
)

if "%~1"=="--workspace" (
    set "ParamWorkspaceName=%~2"
    shift
    shift
) else (
    if not "%~1"=="" if not "%~1:~0,2%"=="--" (
        set "ParamWorkspaceName=%~1"
        shift
    )
)

for /f "usebackq delims=" %%w in (`terraform workspace show`) do set "TerraformWorkspace=%%w"

if "%ParamWorkspaceName%"=="" (
  echo Terraform workspace not supplied, using current workspace '%TerraformWorkspace%'
) else (
    set "WorkspaceFound="
    for %%w in (%TerraformWorkspaces%) do (
        if /i "%%w"=="%ParamWorkspaceName%" set "WorkspaceFound=1"
    )

    if not defined WorkspaceFound (
    echo Terraform workspace '%ParamWorkspaceName%' is not in the workspace list: %TerraformWorkspaces%
    exit /b 1
    )
    @REM if "%TerraformWorkspace%" NEQ "%ParamWorkspaceName%" (
    @REM     echo Switching Terraform workspace from '%TerraformWorkspace%' to '%ParamWorkspaceName%'...
    @REM     terraform workspace select "%ParamWorkspaceName%"
    @REM )
)

rem for /f "usebackq delims=" %%w in (`terraform workspace show`) do set "TerraformWorkspace=%%w"

set "TheArgs=--workspace !ParamWorkspaceName!"
:collect_remaining
if not "%~1"=="" (
    set "TheArgs=!TheArgs! %~1"
    shift
    goto collect_remaining
)

echo get_console_history.py !TheArgs!

python get_console_history.py !TheArgs!
exit /b %ERRORLEVEL%