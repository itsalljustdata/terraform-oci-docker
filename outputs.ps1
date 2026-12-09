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

if ($args.Count -gt 0 -and $args[0] -ne $null) {
    $argWorkspace = $args[0]
    if ($argWorkspace -ne $workspace) {
        $workspace = $argWorkspace
    }
}

if ($workspace -eq "default") {
    $stateFile = Join-Path $PSScriptRoot "terraform.tfstate"
} else {
    $stateFile = Join-Path $PSScriptRoot "terraform.tfstate.d/$workspace/terraform.tfstate"
}

if (-not (Test-Path -LiteralPath $stateFile)) {
    Write-Error "Terraform state file not found for workspace '$workspace': $stateFile"
    exit 1
}
$ErrorActionPreference = "Stop"

$state = Get-Content -LiteralPath $stateFile -Raw | ConvertFrom-Json

$lines = @()

Write-Host "{"
$lines += "{"
$properties = @($state.outputs.PSObject.Properties)

for ($i = 0; $i -lt $properties.Count; $i++) {
    $property = $properties[$i]
    $line = "  `"$($property.Name)`": "
    Write-Host $line -ForegroundColor Green
    $lines += $line

    $json = ConvertTo-Json -InputObject $property.Value.value -Depth 10

    $line = ($json -split "`r?`n" | ForEach-Object { "    $_" }) -join "`n"
    if ($i -lt $properties.Count - 1) {
        $line += ","
    }
    Write-Host $line
    $lines += $line

}
$lines += "}"
$outputFname = "outputs.$workspace.json"
$outputFile = Join-Path $PSScriptRoot $outputFname
$lines -join "`r`n" | Set-Content -LiteralPath $outputFile -Encoding utf8

$outputLineEarly = "-- Outputs: "
$outputLineLate = " --"

$outputLineLen = $outputLineEarly.Length + $outputFname.Length + $outputLineLate.Length
$allDashes = "-" * $outputLineLen
$dashSpaces = "--" + " " * ($outputLineLen - 4) + "--"

write-host $allDashes -ForegroundColor Green
write-host $dashSpaces -ForegroundColor Green
write-host $outputLineEarly -ForegroundColor Green -noNewLine
write-host $outputFname -ForegroundColor Yellow -noNewLine
write-host $outputLineLate -ForegroundColor Green
write-host $dashSpaces -ForegroundColor Green
write-host $allDashes -ForegroundColor Green

