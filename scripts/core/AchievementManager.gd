extends Node

## Persistent local achievements tracker saved to user://achievements.json.
## Emits achievement_unlocked(id, info) for non-blocking toast notifications.

signal achievement_unlocked(ach_id: String, info: Dictionary)
signal achievements_changed

const SAVE_PATH := "user://achievements.json"

const DEFINITIONS: Array[Dictionary] = [
	{"id": "first_ignition", "title": "First Ignition", "desc": "Complete your first race in any mode.", "target": 1},
	{"id": "sideways_rookie", "title": "Sideways Rookie", "desc": "Hold a single drift earning 1,000+ points.", "target": 1000},
	{"id": "drift_king", "title": "Drift King", "desc": "Reach a 5x multiplier or 10,000+ in Drift Mode.", "target": 10000},
	{"id": "quarter_mile_hero", "title": "Quarter-Mile Hero", "desc": "Win a Medium (500m) Drag Race.", "target": 1},
	{"id": "short_burst", "title": "Short Burst", "desc": "Finish a Short (300m) Drag Race under gold time.", "target": 1},
	{"id": "top_end_monster", "title": "Top-End Monster", "desc": "Hit 205+ km/h trap speed in a Long Drag Race.", "target": 205},
	{"id": "circuit_master", "title": "Circuit Master", "desc": "Finish a 3-lap Circuit Race in 1st place.", "target": 1},
	{"id": "highway_runner", "title": "Highway Runner", "desc": "Complete a Sprint Race cleanly.", "target": 1},
	{"id": "boost_junkie", "title": "Boost Junkie", "desc": "Trigger 10 drift-exit mini-turbo boosts.", "target": 10},
	{"id": "clean_driver", "title": "Clean Driver", "desc": "Finish a race with zero heavy wall collisions.", "target": 1},
	{"id": "lan_squad", "title": "LAN Squad", "desc": "Start or join a LAN race with 2+ players.", "target": 1},
	{"id": "rival_slayer", "title": "Rival Slayer", "desc": "Win a VS Race.", "target": 1},
]

var _state: Dictionary = {}   # id -> {unlocked: bool, progress: int, timestamp: int}
var _toast_layer: CanvasLayer
var _toast_node: Control
const TOAST_SCENE := preload("res://scenes/ui/AchievementToast.tscn")


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load_state()
	call_deferred("_mount_toast_overlay")


func _mount_toast_overlay() -> void:
	if _toast_layer != null:
		return
	_toast_layer = CanvasLayer.new()
	_toast_layer.name = "AchievementToastLayer"
	_toast_layer.layer = 100
	_toast_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().root.call_deferred("add_child", _toast_layer)
	if TOAST_SCENE != null:
		_toast_node = TOAST_SCENE.instantiate() as Control
		_toast_layer.add_child(_toast_node)


func _load_state() -> void:
	_state.clear()
	for def in DEFINITIONS:
		var id := String(def["id"])
		_state[id] = {"unlocked": false, "progress": 0, "timestamp": 0}

	if not FileAccess.file_exists(SAVE_PATH):
		return
	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if file == null:
		return
	var text := file.get_as_text()
	file.close()
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var data := parsed as Dictionary
	for id in _state.keys():
		if data.has(id) and typeof(data[id]) == TYPE_DICTIONARY:
			var entry: Dictionary = data[id]
			_state[id] = {
				"unlocked": bool(entry.get("unlocked", false)),
				"progress": int(entry.get("progress", 0)),
				"timestamp": int(entry.get("timestamp", 0)),
			}


func save_state() -> void:
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		push_warning("AchievementManager: could not write %s" % SAVE_PATH)
		return
	file.store_string(JSON.stringify(_state, "\t"))
	file.close()


func get_all_definitions() -> Array[Dictionary]:
	return DEFINITIONS


func get_definition(ach_id: String) -> Dictionary:
	for def in DEFINITIONS:
		if String(def["id"]) == ach_id:
			return def
	return {}


func is_unlocked(ach_id: String) -> bool:
	return bool(_state.get(ach_id, {}).get("unlocked", false))


func get_progress(ach_id: String) -> int:
	return int(_state.get(ach_id, {}).get("progress", 0))


func get_unlocked_count() -> int:
	var count := 0
	for id in _state.keys():
		if bool(_state[id].get("unlocked", false)):
			count += 1
	return count


func get_total_count() -> int:
	return DEFINITIONS.size()


func unlock(ach_id: String) -> bool:
	if not _state.has(ach_id):
		return false
	if is_unlocked(ach_id):
		return false
	var def := get_definition(ach_id)
	_state[ach_id]["unlocked"] = true
	_state[ach_id]["progress"] = int(def.get("target", 1))
	_state[ach_id]["timestamp"] = int(Time.get_unix_time_from_system())
	save_state()
	achievement_unlocked.emit(ach_id, def)
	achievements_changed.emit()
	if has_node("/root/AudioManager"):
		AudioManager.play_achievement()
	if _toast_node != null and _toast_node.has_method("show_achievement"):
		_toast_node.call("show_achievement", String(def.get("title", ach_id)), String(def.get("desc", "")))
	return true


func add_progress(ach_id: String, amount: int = 1) -> void:
	if not _state.has(ach_id) or is_unlocked(ach_id):
		return
	var def := get_definition(ach_id)
	var target := int(def.get("target", 1))
	var next_val := clampi(get_progress(ach_id) + amount, 0, target)
	_state[ach_id]["progress"] = next_val
	if next_val >= target:
		unlock(ach_id)
	else:
		save_state()
		achievements_changed.emit()


func set_max_progress(ach_id: String, value: int) -> void:
	if not _state.has(ach_id) or is_unlocked(ach_id):
		return
	var def := get_definition(ach_id)
	var target := int(def.get("target", 1))
	if value > get_progress(ach_id):
		_state[ach_id]["progress"] = clampi(value, 0, target)
		if value >= target:
			unlock(ach_id)
		else:
			save_state()
			achievements_changed.emit()


# Convenience hooks called by RaceController / PlayerVehicle / LanManager
func record_boost_triggered() -> void:
	add_progress("boost_junkie", 1)


func record_single_drift_score(score: int, multiplier: int) -> void:
	set_max_progress("sideways_rookie", score)
	if multiplier >= 5:
		unlock("drift_king")


func record_lan_race_started(player_count: int) -> void:
	if player_count >= 2:
		unlock("lan_squad")


func record_race_finished(result: Dictionary) -> void:
	unlock("first_ignition")
	var mode_id := String(result.get("mode", ""))
	var position := int(result.get("position", 1))
	var heavy_hits := int(result.get("heavy_collisions", 0))
	var elapsed := float(result.get("time", 999.0))
	var score := int(result.get("score", 0))
	var max_mult := int(result.get("max_multiplier", 1))
	var trap_kmh := float(result.get("trap_speed_kmh", 0.0))
	var drag_len := String(result.get("drag_length", "MEDIUM"))
	var laps := int(result.get("laps", 1))

	if heavy_hits == 0:
		unlock("clean_driver")

	match mode_id:
		"CIRCUIT":
			if position == 1 and laps >= 3:
				unlock("circuit_master")
		"SPRINT":
			if heavy_hits <= 1:
				unlock("highway_runner")
		"DRIFT":
			set_max_progress("drift_king", score)
			if max_mult >= 5 or score >= 10000:
				unlock("drift_king")
		"DRAG":
			if drag_len == "MEDIUM" and position == 1:
				unlock("quarter_mile_hero")
			elif drag_len == "SHORT":
				var preset := RaceConfig.get_drag_preset(RaceConfig.DragLength.SHORT)
				if elapsed <= float(preset["gold_time"]):
					unlock("short_burst")
			elif drag_len == "LONG":
				set_max_progress("top_end_monster", roundi(trap_kmh))
		"VS":
			if position == 1:
				unlock("rival_slayer")
