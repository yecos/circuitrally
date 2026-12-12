param([string]$Godot = "godot")
$ErrorActionPreference = "Stop"
Set-Location (Join-Path $PSScriptRoot "../..")
function Run-Godot {
    $log = New-TemporaryFile
    try {
        $p = Start-Process -FilePath $Godot -ArgumentList $args -NoNewWindow -PassThru -RedirectStandardOutput "$log" -RedirectStandardError "$log.err"
        if (-not $p.WaitForExit(180000)) { $p.Kill(); throw "Godot timeout" }
        $lines = Get-Content "$log","$log.err"
        $lines | Write-Host
        if ($p.ExitCode -ne 0 -or ($lines -match 'SCRIPT ERROR|^ERROR:')) { throw "Godot failed" }
    } finally { Remove-Item "$log","$log.err" -ErrorAction SilentlyContinue }
}
Run-Godot --headless --path . --editor --import --quit
Get-ChildItem tests/*_smoke.gd | ForEach-Object { Run-Godot --headless --path . --script ("tests/" + $_.Name) }
