## ScreamLimiter: caps how many enemies can scream at the same time.
## Godot 4.x. Add as an Autoload (Project > Project Settings > Globals > Autoload)
## with the name "ScreamLimiter".
##
## When the cap is full and a new enemy wants to scream:
##   - if the new one is closer than the furthest one screaming, the furthest is cut off
##     ("steal furthest"), so nearby action always wins;
##   - otherwise the new scream is skipped.
extends Node

@export var max_screams := 3

var _active: Array = []


func request_slot(voice: CharacterVoice) -> bool:
	_active = _active.filter(func(v): return is_instance_valid(v) and v.is_playing())

	if voice in _active:
		return true  # same character re-triggering uses its own slot
	if _active.size() < max_screams:
		_active.append(voice)
		return true

	var furthest: CharacterVoice = _active[0]
	for v in _active:
		if v.get_listener_distance() > furthest.get_listener_distance():
			furthest = v

	if voice.get_listener_distance() < furthest.get_listener_distance():
		furthest.stop_voice()
		_active.erase(furthest)
		_active.append(voice)
		return true
	return false
