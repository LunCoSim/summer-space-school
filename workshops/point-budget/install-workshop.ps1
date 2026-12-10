param(
    [Parameter(Mandatory = $true)]
    [string]$SimulatorDirectory
)

$ErrorActionPreference = "Stop"

$simulatorRoot = (Resolve-Path -LiteralPath $SimulatorDirectory).Path
$simulatorExe = Join-Path $simulatorRoot "sandbox.exe"
$targetAssets = Join-Path $simulatorRoot "assets"
$sourceAssets = Join-Path $PSScriptRoot "assets"

if (-not (Test-Path -LiteralPath $simulatorExe -PathType Leaf)) {
    throw "sandbox.exe was not found in: $simulatorRoot"
}

if (-not (Test-Path -LiteralPath $targetAssets -PathType Container)) {
    throw "The simulator assets directory was not found: $targetAssets"
}

$requiredCoreAssets = @(
    "vessels\rovers\rocker_bogie.usda",
    "vessels\rovers\skid_rover.usda"
)

foreach ($relativePath in $requiredCoreAssets) {
    $requiredPath = Join-Path $targetAssets $relativePath
    if (-not (Test-Path -LiteralPath $requiredPath -PathType Leaf)) {
        throw "Required LunCoSim asset is missing: $requiredPath"
    }
}

Copy-Item -Path (Join-Path $sourceAssets "*") `
    -Destination $targetAssets `
    -Recurse `
    -Force

Push-Location $simulatorRoot
try {
    & $simulatorExe --validate `
        "scenes/workshops/point_budget_ramp_all_rovers_wide_side_shorts_v8.usda"

    if ($LASTEXITCODE -ne 0) {
        throw "The installed all-rover workshop scene failed validation."
    }
}
finally {
    Pop-Location
}

Write-Host "Workshop assets installed and all-rover scene validated."
