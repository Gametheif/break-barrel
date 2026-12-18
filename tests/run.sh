#!/usr/bin/env bash
# The Linux/Mac twin of run.ps1: runs Godot silently with a hard timeout (a GDScript error makes Godot hang, not exit).
#   tests/run.sh [-t SECONDS] GODOT_ARGS...      e.g.  tests/run.sh -t 200 --headless --path . -- --autotest
# Finds Godot through $GODOT, then `godot` on PATH, then ~/.local/godot/. To install it there on Linux:
#   mkdir -p ~/.local/godot && cd ~/.local/godot && curl -fLO \
#   https://github.com/godotengine/godot/releases/download/4.8-stable/Godot_v4.8-stable_linux.x86_64.zip && unzip -o Godot_*.zip
cd "$(dirname "$0")/.." || exit 1
limit=60
if [ "$1" = "-t" ]; then limit="$2"; shift 2; fi
g="${GODOT:-$(command -v godot || ls "$HOME"/.local/godot/Godot_v4*_linux* 2>/dev/null | grep -v '\.zip$' | head -1)}"
if [ -z "$g" ]; then echo "run.sh: Godot 4.8 not found; see the top of this file for how to install it"; exit 127; fi
run() { if command -v timeout >/dev/null; then timeout -k 5 "$@"; else shift; "$@"; fi; }
# a fresh checkout has no .godot cache, so class_name scripts would not resolve: import once first
case " $* " in *" --import "*) ;; *)
	if [ ! -f .godot/global_script_class_cache.cfg ]; then
		echo "run.sh: no .godot cache here, importing first..."
		run 300 "$g" --audio-driver Dummy --headless --path . --import >/dev/null 2>&1
	fi ;;
esac
run "$limit" "$g" --audio-driver Dummy "$@" 2>&1
code=$?
if [ $code -eq 124 ] || [ $code -eq 137 ]; then echo "TIMEOUT after $limit s"; fi
exit $code
