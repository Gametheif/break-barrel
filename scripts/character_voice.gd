## CharacterVoice: put this on a child node of any character that screams.
## Godot 4.x. One voice per character: a new sound cuts the old one off,
## but a light sound can't interrupt a heavier one that is still playing.
##
## Setup:
##  1. Add an AudioStreamPlayer3D (or 2D) DIRECTLY under the character body
##     (not under this node: a plain Node breaks the 3D position chain, and the
##     sound would play at the world origin). Set its Bus to "Voice", keep
##     Max Polyphony at 1, then drag it into this node's `player` slot.
##  2. In the inspector, fill `pools`: key = action name ("hurt_light", "hurt_heavy",
##     "death", "scream"...), value = an AudioStreamRandomizer resource holding the takes.
##  3. From your game code: $CharacterVoice.play_voice("hurt_heavy")
class_name CharacterVoice
extends Node

## Action name -> AudioStreamRandomizer (or any AudioStream).
@export var pools: Dictionary = {}

## Higher number wins. A sound only interrupts a playing one with equal or lower priority.
@export var priorities: Dictionary = {
	"hurt": 1,
	"grunt": 1,
	"hurt_light": 1,
	"hurt_heavy": 2,
	"scared": 2,
	"fire": 3,
	"fire_long": 3,
	"scream": 3,
	"fall": 4,
	"death": 10,
}

## Long sounds that should keep playing (not restart) while the same action is
## triggered again, e.g. burning damage ticking every 0.2 s.
@export var no_restart: Array[String] = ["fire", "fire_long", "fall", "scared"]

## Minimum seconds between hurt sounds, so poison/fire/combo ticks don't spam.
@export var hurt_cooldown := 0.5
## Chance (0 to 1) that a light hit makes any sound at all.
@export var light_hit_chance := 0.6
## Set true on enemies so ScreamLimiter caps how many scream at once.
@export var use_global_limit := true

## The AudioStreamPlayer3D / AudioStreamPlayer2D that plays this character's voice.
@export var player: Node

var _current_priority := -1
var _current_action := ""
var _last_hurt_time := -1000.0


func play_voice(action: String) -> void:
	if not pools.has(action):
		push_warning("CharacterVoice: no pool for '%s'" % action)
		return

	var now := Time.get_ticks_msec() / 1000.0
	var is_hurt := action.begins_with("hurt") or action.begins_with("grunt")

	if is_hurt and now - _last_hurt_time < hurt_cooldown:
		return
	if (action == "hurt_light" or action == "hurt" or action == "grunt") and randf() > light_hit_chance:
		return

	if player.playing and action == _current_action and action in no_restart:
		return  # already screaming this; let it finish

	var prio: int = priorities.get(action, 1)
	if player.playing and prio < _current_priority:
		return  # don't let a small grunt cut off a big scream

	if use_global_limit and not ScreamLimiter.request_slot(self):
		return

	if is_hurt:
		_last_hurt_time = now
	_current_priority = prio
	_current_action = action
	player.stream = pools[action]
	player.play()  # Max Polyphony 1 means this stops the previous sound


func is_playing() -> bool:
	return player.playing


func stop_voice() -> void:
	player.stop()
	_current_priority = -1
	_current_action = ""


func get_listener_distance() -> float:
	var cam := get_viewport().get_camera_3d()
	if cam and player is Node3D:
		return (player as Node3D).global_position.distance_to(cam.global_position)
	var cam2d := get_viewport().get_camera_2d()
	if cam2d and player is Node2D:
		return (player as Node2D).global_position.distance_to(cam2d.global_position)
	return 0.0
