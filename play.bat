@echo off
setlocal
cd /d "%~dp0"

rem newest version first (only on main, only if nothing here would be overwritten)
where git >nul 2>nul && git pull --ff-only

rem find Godot: on PATH, installed by winget, or next to this file
set "GODOT="
for /f "delims=" %%G in ('where godot 2^>nul') do if not defined GODOT set "GODOT=%%G"
if not defined GODOT for /d %%D in ("%LOCALAPPDATA%\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_*") do for %%F in ("%%D\Godot_v4*_win64.exe") do set "GODOT=%%F"
if not defined GODOT for %%F in ("%~dp0Godot_v4*_win64.exe") do set "GODOT=%%F"
if not defined GODOT (
  echo Godot 4.8 was not found. Install it with:  winget install GodotEngine.GodotEngine
  echo or put Godot_v4.8-stable_win64.exe in this folder, then run this again.
  pause
  exit /b 1
)

rem a new or updated copy has files Godot must import before the game can start
echo Preparing files...
"%GODOT%" --headless --path . --import >nul 2>nul
start "" "%GODOT%" --path .