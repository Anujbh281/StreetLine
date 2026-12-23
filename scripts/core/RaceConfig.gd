extends Node

## Data-driven registry for StreetLine's 5 game modes, tracks, drag lengths,
## car colors, and active session configuration shared between menus & races.

enum Mode {
	CIRCUIT,
	SPRINT,
	DRIFT,
	DRAG,
	VS,
}

enum DragLength {
	SHORT,   # 300 m
	MEDIUM,  # 500 m
	LONG,    # 900 m
}

const MODE_ORDER: Array[Mode] = [
	Mode.CIRCUIT,
	Mode.SPRINT,
	Mode.DRIFT,
	Mode.DRAG,
	Mode.VS,
]

const MODES: Dictionary = {
	Mode.CIRCUIT: {
		"id": "CIRCUIT",
		"title": "CIRCUIT RACE",
		"subtitle": "Closed street loop • Laps & position",
		"default_track": "circuit",
		"allowed_tracks": ["circuit", "harbor"],
		"accent": Color("#38BDF8"),
	},
	Mode.SPRINT: {
		"id": "SPRINT",
		"title": "SPRINT RACE",
		"subtitle": "Point-to-point A → B highway run",
		"default_track": "sprint",
		"allowed_tracks": ["sprint", "canyon"],
		"accent": Color("#A855F7"),
	},
	Mode.DRIFT: {
		"id": "DRIFT",
		"title": "DRIFTING",
		"subtitle": "90s arena • Chain combos up to x5",
		"default_track": "drift",
		"allowed_tracks": ["drift", "skyline_drift"],
		"accent": Color("#FACC15"),
	},
	Mode.DRAG: {
		"id": "DRAG",
		"title": "DRAG RACE",
		"subtitle": "4-lane strip • Christmas tree launch",
		"default_track": "drag",
		"allowed_tracks": ["drag"],
		"accent": Color("#FB7185"),
	},
	Mode.VS: {
		"id": "VS",
		"title": "VS RACE",
		"subtitle": "Head-to-head • Solo AI or LAN squad",
		"default_track": "circuit",
		"allowed_tracks": ["circuit", "harbor", "sprint", "canyon", "drag"],
		"accent": Color("#2DD4BF"),
	},
}

const TRACKS: Dictionary = {
	"circuit": {
		"id": "circuit",
		"name": "METRO LOOP",
		"scene": "res://scenes/world/TrackCircuit.tscn",
		"length_label": "1.1 KM / LAP",
		"theme": "GOLDEN HOUR CITY",
	},
	"harbor": {
		"id": "harbor",
		"name": "HARBOR NIGHT CIRCUIT",
		"scene": "res://scenes/world/TrackHarbor.tscn",
		"length_label": "1.3 KM / LAP",
		"theme": "NIGHT NEON DOCKS",
	},
	"sprint": {
		"id": "sprint",
		"name": "SUNSET HIGHWAY",
		"scene": "res://scenes/world/TrackSprint.tscn",
		"length_label": "5.4 KM A → B",
		"theme": "DUSK EXPRESSWAY",
	},
	"canyon": {
		"id": "canyon",
		"name": "CANYON RIDGE SPRINT",
		"scene": "res://scenes/world/TrackCanyon.tscn",
		"length_label": "1.6 KM A → B",
		"theme": "GOLDEN HOUR RIDGE",
	},
	"drift": {
		"id": "drift",
		"name": "NEON TOUGE PARK",
		"scene": "res://scenes/world/TrackDrift.tscn",
		"length_label": "WIDE ARENA",
		"theme": "FLOODLIT NIGHT",
	},
	"skyline_drift": {
		"id": "skyline_drift",
		"name": "SKYLINE DRIFT PLAZA",
		"scene": "res://scenes/world/TrackSkylineDrift.tscn",
		"length_label": "ROUNDABOUT PLAZA",
		"theme": "MIDNIGHT CYBER",
	},
	"drag": {
		"id": "drag",
		"name": "VELOCITY STRIP",
		"scene": "res://scenes/world/TrackDrag.tscn",
		"length_label": "300 / 500 / 900 M",
		"theme": "STADIUM TWILIGHT",
	},
}

const DRAG_PRESETS: Dictionary = {
	DragLength.SHORT: {
		"id": "SHORT",
		"label": "SHORT  300M",
		"distance_m": 300.0,
		"gold_time": 7.5,
		"silver_time": 8.8,
		"bronze_time": 10.5,
		"target_trap_kmh": 170.0,
	},
	DragLength.MEDIUM: {
		"id": "MEDIUM",
		"label": "MEDIUM  500M",
		"distance_m": 500.0,
		"gold_time": 11.0,
		"silver_time": 12.8,
		"bronze_time": 15.2,
		"target_trap_kmh": 200.0,
	},
	DragLength.LONG: {
		"id": "LONG",
		"label": "LONG  900M",
		"distance_m": 900.0,
		"gold_time": 17.8,
		"silver_time": 20.5,
		"bronze_time": 24.0,
		"target_trap_kmh": 208.0,
	},
}

const DRIFT_MEDALS := {
	"bronze": 2500,
	"silver": 6000,
	"gold": 10000,
}

const DRIFT_DURATION_SEC := 90.0

const PLAYER_COLORS: Array[Dictionary] = [
	{"name": "ICY CYAN", "color": Color("#38BDF8")},
	{"name": "ELECTRIC VIOLET", "color": Color("#A855F7")},
	{"name": "SOLAR GOLD", "color": Color("#FACC15")},
	{"name": "HOT CORAL", "color": Color("#FB7185")},
	{"name": "MINT TEAL", "color": Color("#2DD4BF")},
	{"name": "PEARL WHITE", "color": Color("#E2E8F0")},
]

var selected_mode: Mode = Mode.CIRCUIT
var selected_track_id: String = "circuit"
var selected_laps: int = 3
var selected_drag_length: DragLength = DragLength.MEDIUM
var is_multiplayer: bool = false
var local_player_name: String = ""
var local_color_index: int = 0


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	local_player_name = "RACER %03d" % rng.randi_range(100, 999)


func get_mode_info(mode: Mode = selected_mode) -> Dictionary:
	return MODES.get(mode, MODES[Mode.CIRCUIT])


func get_mode_id(mode: Mode = selected_mode) -> String:
	return String(get_mode_info(mode).get("id", "CIRCUIT"))


func mode_from_id(id_text: String) -> Mode:
	var up := id_text.to_upper()
	for m in MODE_ORDER:
		if String(MODES[m]["id"]) == up:
			return m
	return Mode.CIRCUIT


func get_track_info(track_id: String = selected_track_id) -> Dictionary:
	return TRACKS.get(track_id, TRACKS["circuit"])


func get_track_scene_path(track_id: String = selected_track_id) -> String:
	return String(get_track_info(track_id).get("scene", "res://scenes/world/TrackCircuit.tscn"))


func get_drag_preset(length_mode: DragLength = selected_drag_length) -> Dictionary:
	return DRAG_PRESETS.get(length_mode, DRAG_PRESETS[DragLength.MEDIUM])


func drag_length_from_id(id_text: String) -> DragLength:
	match id_text.to_upper():
		"SHORT":
			return DragLength.SHORT
		"LONG":
			return DragLength.LONG
		_:
			return DragLength.MEDIUM


func get_local_color() -> Color:
	return PLAYER_COLORS[posmod(local_color_index, PLAYER_COLORS.size())]["color"]


func set_mode(mode: Mode) -> void:
	selected_mode = mode
	var info := get_mode_info(mode)
	var allowed: Array = info.get("allowed_tracks", ["circuit"])
	if not (selected_track_id in allowed):
		selected_track_id = String(info.get("default_track", "circuit"))


func start_race(multiplayer_flag: bool = false) -> Error:
	is_multiplayer = multiplayer_flag
	var info := get_mode_info(selected_mode)
	var allowed: Array = info.get("allowed_tracks", ["circuit"])
	if not (selected_track_id in allowed):
		selected_track_id = String(info.get("default_track", "circuit"))
	var path := get_track_scene_path(selected_track_id)
	GameManager.set_state(GameManager.GameState.RACING)
	return SceneManager.change_scene(path)


func get_summary_dict() -> Dictionary:
	return {
		"mode": get_mode_id(selected_mode),
		"track": selected_track_id,
		"laps": selected_laps,
		"drag_length": String(get_drag_preset(selected_drag_length)["id"]),
	}


func apply_summary_dict(data: Dictionary) -> void:
	if data.has("mode"):
		set_mode(mode_from_id(String(data["mode"])))
	if data.has("track"):
		var t := String(data["track"])
		if TRACKS.has(t):
			selected_track_id = t
	if data.has("laps"):
		selected_laps = clampi(int(data["laps"]), 1, 9)
	if data.has("drag_length"):
		selected_drag_length = drag_length_from_id(String(data["drag_length"]))
