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

$outputFname = "outputs.json"
$outputDir = Join-Path $PSScriptRoot "output" $workspace
if (-not (Test-Path -LiteralPath $outputDir)) {
    New-Item -ItemType Directory -Path $outputDir -Force | Out-Null
}
$outputLineStart = "-- "
$outputLineEnd = " --"
$outputFile = Join-Path $outputDir $outputFname
$outputRelative = "   " + (Join-Path "output" $workspace $outputFname)
$lines -join "`r`n" | Set-Content -LiteralPath $outputFile -Encoding utf8

$relNameLen = $outputRelative.Length

function Get-OutputLine {
    param (
        [string]$thisText
    )
    $numSpaces = $outputLineLen - ($outputLineStart.Length + $thisText.Length + $outputLineEnd.Length)
    if ($numSpaces -lt 0) {
        $numSpaces = 0
    }
    $theSpaces = " " * $numSpaces
    $rtn = $outputLineStart + $thisText + $theSpaces + $outputLineEnd
    # write-host "This text: '$thisText'" -ForegroundColor Cyan
    # write-host "Num spaces: $numSpaces" -ForegroundColor Cyan
    # write-host "The spaces: '$theSpaces'" -ForegroundColor Cyan
    # write-host "Output line start length: $($outputLineStart.Length)" -ForegroundColor Cyan
    # write-host "Output line end length: $($outputLineEnd.Length)" -ForegroundColor Cyan
    # write-host "This text length: $($thisText.Length)" -ForegroundColor Cyan
    # write-host "Output line length: $outputLineLen" -ForegroundColor green
    # write-host "rtn: '$rtn'" -ForegroundColor Cyan
    return $rtn
}


$outputLineLen = $outputLineStart.Length + $relNameLen + $outputLineEnd.Length
$allDashes = "-" * $outputLineLen
$dashSpaces = "--" + " " * ($outputLineLen - 4) + "--"

# write-host "$outputRelative"
# write-host "$relNameLen"

write-host $allDashes -ForegroundColor Green
write-host $dashSpaces -ForegroundColor Green

write-host (Get-OutputLine -thisText "Output :") -ForegroundColor Green
write-host $dashSpaces -ForegroundColor Green

write-host $outputLineStart -ForegroundColor Green -NoNewline
write-host $outputRelative -ForegroundColor Yellow -NoNewline
write-host $outputLineEnd -ForegroundColor Green 

write-host $dashSpaces -ForegroundColor Green
write-host $allDashes -ForegroundColor Green

