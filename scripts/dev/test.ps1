# Pruebas de Circuit Rally en Windows.
# Uso: scripts/dev/test.ps1 [-Suites validate,presentation,gameplay,integration] [-Godot ruta]
# Usar el ejecutable "_console.exe" de Godot. GODOT_BIN es el valor por defecto si existe.
param(
    [string[]]$Suites = @("validate", "presentation", "gameplay", "integration"),
    [string]$Godot = $(if ($env:GODOT_BIN) { $env:GODOT_BIN } else { "godot" })
)
$ErrorActionPreference = "Stop"
Set-Location (Join-Path $PSScriptRoot "../..")
$script:failed = @()
$script:passed = 0

function Invoke-Check([string]$Name, [string]$Marker, [string[]]$GodotArgs) {
    $log = [System.IO.Path]::GetTempFileName()
    $errLog = "$log.err"
    $reason = ""
    try {
        $p = Start-Process -FilePath $Godot -ArgumentList $GodotArgs -NoNewWindow -PassThru -RedirectStandardOutput $log -RedirectStandardError $errLog
        $null = $p.Handle  # Sin esto, ExitCode puede quedar vacío en Windows PowerShell 5.1.
        if (-not $p.WaitForExit(180000)) { $p.Kill(); $reason = "tiempo agotado (180 s)" }
        else { $p.WaitForExit() }
        $lines = @(Get-Content $log) + @(Get-Content $errLog)
        if (-not $reason) {
            if ($p.ExitCode -ne 0) { $reason = "código de salida $($p.ExitCode)" }
            elseif ($lines -cmatch 'SCRIPT ERROR|^ERROR:') { $reason = "errores de Godot en el log" }
            elseif ($Marker -and -not ($lines -cmatch $Marker)) { $reason = "la prueba no confirmó su resultado" }
        }
        if ($reason) {
            Write-Host "FALLO  ${Name}: $reason"
            $lines | ForEach-Object { Write-Host "    $_" }
            $script:failed += $Name
        } else {
            Write-Host "OK     $Name"
            $lines -cmatch '^HGE_[A-Z0-9_]+_OK' | ForEach-Object { Write-Host "    $_" }
            $script:passed++
        }
    } finally { Remove-Item $log, $errLog -ErrorAction SilentlyContinue }
}

Invoke-Check "importación" "" @("--headless", "--path", ".", "--editor", "--import", "--quit")
foreach ($suite in $Suites) {
    Write-Host "== $suite"
    if ($suite -eq "validate") {
        Invoke-Check "validación de GDScript y escenas" "HGE_VALIDATE_OK" @("--headless", "--path", ".", "--script", "tools/ci/validate_scripts.gd")
        continue
    }
    $tests = @(Get-ChildItem "tests/$suite/*_smoke.gd" -ErrorAction SilentlyContinue)
    if ($tests.Count -eq 0) {
        Write-Host "FALLO  no existe la suite '$suite'"
        $script:failed += $suite
        continue
    }
    foreach ($test in $tests) {
        Invoke-Check "$suite/$($test.BaseName)" "^HGE_[A-Z0-9_]+_OK" @("--headless", "--path", ".", "--script", "tests/$suite/$($test.Name)")
    }
}

Write-Host "Resultado: $($script:passed) correctas, $($script:failed.Count) fallidas"
if ($script:failed.Count -gt 0) {
    $script:failed | ForEach-Object { Write-Host "  - $_" }
    exit 1
}
