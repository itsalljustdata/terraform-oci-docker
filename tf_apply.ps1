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
        $extraLogName+='.' + $Action
    }
    'destroy' {
        $terraformArguments = $terraformArgumentsDestroy
        $extraLogName+='.' + $Action
    }
    'output' {
        $terraformArguments = $terraformArgumentsOutput
        $extraLogName+='.' + $Action
    }
    # 'console' {
    #     $terraformArguments = $terraformArgsConsole
    #     $extraLogName+='.' + $Action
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



$stdoutFile = "terraform.$workspace.$extraLogName.stdout.log"
$stderrFile = "terraform.$workspace.$extraLogName.stderr.log"

if ( Test-Path $stdoutFile) {
    Remove-Item $stdoutFile -Force
}
if ( Test-Path $stderrFile) {
    Remove-Item $stderrFile -Force
}

& terraform apply @terraformArguments 2>&1 |
    ForEach-Object {
        if ($_ -is [System.Management.Automation.ErrorRecord]) {
            $theFile = $stderrFile
        } else {
            $theFile = $stdoutFile
        }
        $_ | Tee-Object -FilePath $theFile -Append
    }
$terraformExit = $LASTEXITCODE

if ($terraformExit -eq 0 -and $Action -in @('apply', 'preserve', 'output')) {
    & (Join-Path $PSScriptRoot 'outputs.ps1') $workspace
    # & pwsh -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'outputs.ps1')
}

if ($terraformExit -eq 0 -and $Action -eq 'destroy') {
    & $hostExecutable -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'tf_apply.ps1') apply
    $terraformExit = $LASTEXITCODE
}
exit $terraformExit
