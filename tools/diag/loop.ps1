param([int]$Times = 25)
$tests = "integration/vehicle_ground_smoke", "integration/contracts_smoke", "presentation/weather_visual_smoke", "gameplay/gameplay_lab_smoke"
& $env:GODOT_BIN --headless --path . --editor --import --quit *> $null
$shown = 0
$table = @()
foreach ($t in $tests) {
    $crash = 0
    foreach ($i in 1..$Times) {
        $out = & $env:GODOT_BIN --verbose --headless --path . --script "tests/$t.gd" 2>&1
        if ($LASTEXITCODE -ne 0) {
            $crash++
            if ($shown -lt 3) {
                $shown++
                Write-Host "----- $t intento $i codigo $LASTEXITCODE. Ultimas lineas:"
                $out | Select-Object -Last 40 | ForEach-Object { Write-Host "    $_" }
            }
        }
    }
    $table += "RESUMEN $t caidas=$crash de $Times"
}
$table | ForEach-Object { Write-Host $_ }
Write-Host "----- Modulo que falla (registro de Windows)"
Get-WinEvent -FilterHashtable @{ LogName = "Application"; Id = 1000 } -MaxEvents 8 -ErrorAction SilentlyContinue |
    ForEach-Object { Write-Host (($_.Message -split "`n" | Select-Object -First 8) -join " | ") }
exit 0
