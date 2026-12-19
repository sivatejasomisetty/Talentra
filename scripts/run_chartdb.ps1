$ErrorActionPreference = 'Stop'

$chartDbPath = Join-Path (Split-Path -Parent $PSScriptRoot) 'tools\chartdb'
$packageJsonPath = Join-Path $chartDbPath 'package.json'
$nodeModulesPath = Join-Path $chartDbPath 'node_modules'

if (-not (Test-Path $packageJsonPath)) {
    throw "ChartDB was not found at '$chartDbPath'."
}

if (-not (Test-Path $nodeModulesPath)) {
    throw "ChartDB dependencies are missing. Run 'npm install' in '$chartDbPath' first."
}

Push-Location $chartDbPath
try {
    npm run dev -- --host 127.0.0.1 --port 5173 --strictPort --open
    if ($LASTEXITCODE -ne 0) {
        throw "ChartDB exited with code $LASTEXITCODE."
    }
}
finally {
    Pop-Location
}
