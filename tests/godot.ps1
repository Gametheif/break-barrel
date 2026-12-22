# Where Godot is on this computer: $env:GODOT, winget, the project folder, the Desktop or Downloads.
function Find-Godot {
    $dirs = @("$env:LOCALAPPDATA\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe", (Split-Path $PSScriptRoot))
    $dirs += foreach ($d in "$env:USERPROFILE\Desktop", "$env:USERPROFILE\Downloads") { $d; Get-ChildItem $d -Directory -Filter 'Godot_v4*' -ErrorAction SilentlyContinue | ForEach-Object FullName }
    if ($env:GODOT -and (Test-Path $env:GODOT)) { return $env:GODOT }
    foreach ($d in $dirs) {
        $f = Get-ChildItem $d -File -Filter 'Godot_v4*_console.exe' -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($f) { return $f.FullName }
    }
    throw 'Godot 4 (the _console.exe) was not found: set $env:GODOT to its path.'
}