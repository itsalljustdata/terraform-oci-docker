[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [ValidateSet('apply', 'force', 'destroy', 'output','console')]
    [string]$Action = 'apply',

    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]]$RemainingTerraformArguments,

    [switch]$Help
)

if ($Help) {
    @'
Usage:
  .\tf_apply.ps1 [action] [terraform arguments]

Actions:
  apply    Run terraform apply -auto-approve -compact-warnings -replace=oci_core_instance.compute_instance
  preserve Run terraform apply -auto-approve -compact-warnings without replacing oci_core_instance.compute_instance
  destroy  Run terraform apply -destroy -auto-approve
  output   Run terraform output for local_file.vm_output_files

Examples:
  .\tf_apply.ps1
  .\tf_apply.ps1 apply
  .\tf_apply.ps1 destroy
  .\tf_apply.ps1 output
  .\tf_apply.ps1 -Help
'@ | Write-Host
    exit 0
}

$hostExecutable = if (Get-Command pwsh -ErrorAction SilentlyContinue) {
    'pwsh'
} else {
    'powershell'
}

Push-Location $PSScriptRoot
try {
    $workspace = (terraform workspace show 2>$null).Trim()
    if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($workspace)) {
        $workspace = "default"
    }
}
finally {
    Pop-Location
}

Set-Location $PSScriptRoot

$terraformArgsDefault = @('-auto-approve', '-compact-warnings', '-no-color', '-input=false')
$terraformArgumentsDestroy = @('-destroy') + $terraformArgsDefault
$terraformArgumentsOutput = @('-refresh=false','-target=local_file.vm_output_files') + $terraformArgsDefault
# $terraformArgsConsole = @('-target=local_file.console_history') + $terraformArgsDefault
$terraformArguments = @('-replace=oci_core_instance.compute_instance') + $terraformArgsDefault
$extraLogName=''

switch ($Action) {
    'preserve' {
        $terraformArguments = $terraformArgsDefault
        $extraLogName+=$Action
    }
    'destroy' {
        $terraformArguments = $terraformArgumentsDestroy
        $extraLogName+=$Action
    }
    'output' {
        $terraformArguments = $terraformArgumentsOutput
        $extraLogName+=$Action
    }
    # 'console' {
    #     $terraformArguments = $terraformArgsConsole
    #     $extraLogName+=$Action
    # }
}

if ($RemainingTerraformArguments.Count -gt 0) {
    $terraformArguments += $RemainingTerraformArguments
}

$dryRun = $false
$terraformArguments = @($terraformArguments | Where-Object {
    if ($_ -eq '--dry-run') {
        $dryRun = $true
        return $false
    }
    return $true
})

$terraformArguments = @($terraformArguments | Select-Object -Unique)

Write-Host "terraform " -ForegroundColor DarkYellow -NoNewline
Write-Host "apply " -ForegroundColor Cyan -NoNewline
Write-Host "$($terraformArguments -join ' ')" -ForegroundColor DarkRed

if ($dryRun) {
    Write-Host "Dry run mode enabled. Terraform command not executed." -ForegroundColor Yellow
    exit 0
}
# else
# {
#     Write-Host "Executing terraform apply with arguments: $($terraformArguments -join ' ')" -ForegroundColor DarkYellow
#     exit 1 # Just temporary for dry-run testing
# }


$thisPath = $PSScriptRoot
$logDir = Join-Path $thisPath 'output' $workspace
if (-not (Test-Path $logDir)) {
    New-Item -ItemType Directory -Path $logDir -Force | Out-Null
}
$logFilePrefix = [System.IO.Path]::GetFileNameWithoutExtension($MyInvocation.MyCommand.Name)

function Get-LogFileName {
    param (
        [string]$type
    )
    return Join-Path $logDir ("$logFilePrefix.$extraLogName.$type.log" -replace '\.{2,}', '.')
}

$file_stdout = Get-LogFileName 'stdout'
$file_stderr = Get-LogFileName 'stderr'

if ( Test-Path $file_stdout) {
    Remove-Item $file_stdout -Force
}
if ( Test-Path $file_stderr) {
    Remove-Item $file_stderr -Force
}

& terraform apply @terraformArguments 2>&1 |
    ForEach-Object {
        if ($_ -is [System.Management.Automation.ErrorRecord]) {
            $theFile = $file_stderr
        } else {
            $theFile = $file_stdout
        }
        $_ | Tee-Object -FilePath $theFile -Append
    }
$terraformExit = $LASTEXITCODE

$outputsScript = Join-Path $thisPath 'outputs.ps1'

if ($terraformExit -eq 0 -and $Action -in @('apply', 'preserve', 'output')) {
    if (Test-Path $outputsScript) {
        & $outputsScript $workspace
    }
    else {
        Write-Host "[WARNING]" -ForegroundColor Yellow -NoNewline
        Write-Host " Outputs script not found: $outputsScript"
    }
    # & pwsh -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'outputs.ps1')
}

if ($terraformExit -eq 0 -and $Action -eq 'destroy') {
    & $hostExecutable -NoProfile -ExecutionPolicy Bypass -File "$PSCommandPath" apply
    $terraformExit = $LASTEXITCODE
}
exit $terraformExit
