param([string[]]$GodotArgs, [int]$Timeout = 60)
# Runs the Godot console exe with a hard timeout (a GDScript error makes Godot hang instead of exiting).
$g = "$env:LOCALAPPDATA\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.8-stable_win64_console.exe"
# Debug runs are silent (dummy audio driver) and open their window on the second monitor (the
# 1920x1080 one to the right of the main 2560x1440 screen), out of the way of the main one.
# A fresh checkout (e.g. a new git worktree for a parallel agent) has no .godot cache yet, so the
# class_name scripts would not resolve: import once first.
if (-not (Test-Path ".godot\global_script_class_cache.cfg") -and -not ($GodotArgs -contains "--import")) {
    "run.ps1: no .godot cache here, importing first..."
    & $PSCommandPath -GodotArgs @("--headless", "--path", ".", "--import") -Timeout 120 | Out-Null
}
$GodotArgs = @('--audio-driver', 'Dummy', '--position', '2880,544') + $GodotArgs
$out = [IO.Path]::GetTempFileName(); $err = [IO.Path]::GetTempFileName()
$p = Start-Process -FilePath $g -ArgumentList $GodotArgs -PassThru -NoNewWindow -RedirectStandardOutput $out -RedirectStandardError $err
if (-not $p.WaitForExit($Timeout * 1000)) { Stop-Process -Id $p.Id -Force; "TIMEOUT after $Timeout s (killed $($p.Id))" }
Get-Content $out, $err
Remove-Item $out, $err