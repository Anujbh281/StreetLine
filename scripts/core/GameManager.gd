extends Node

## Broad lifecycle state for the application. Detailed race state belongs to racing systems.
enum GameState {
	INITIALIZING,
	MAIN_MENU,
	RACING,
	PAUSED,
}

signal game_state_changed(previous_state: GameState, current_state: GameState)

const VEHICLE_CATALOG: Array[Dictionary] = [
	{"name": "CORVETTE STINGRAY", "class": "SPORTS", "path": "res://CarsModel/corvette_stingray__low_poly_stylized/scene.gltf", "top_speed": 210.0, "acceleration": 8.0, "braking": 13.0, "reverse": 10.5, "steering": 28.0, "grip": 11.8, "mass": 1600.0, "config": "res://resources/vehicles/corvette_stingray.tres"},
	{"name": "FERRARI F599", "class": "PERFORMANCE", "path": "res://CarsModel/ferrari_f599__low_poly_stylized/scene.gltf", "top_speed": 238.0, "acceleration": 9.6, "braking": 13.8, "reverse": 11.0, "steering": 27.0, "grip": 11.5, "mass": 1690.0, "config": "res://resources/vehicles/ferrari_f599.tres"},
	{"name": "HONDA CIVIC TYPE R", "class": "SPORT SEDAN", "path": "res://CarsModel/honda_civic_type_r__low_poly_stylized/scene.gltf", "top_speed": 196.0, "acceleration": 7.3, "braking": 13.5, "reverse": 9.5, "steering": 30.0, "grip": 12.5, "mass": 1430.0, "config": "res://resources/vehicles/honda_civic_type_r.tres"},
	{"name": "PORSCHE PANAMERA", "class": "GRAND TOURER", "path": "res://CarsModel/porsche_panamera__low_poly_stylized/scene.gltf", "top_speed": 218.0, "acceleration": 7.8, "braking": 13.2, "reverse": 9.0, "steering": 27.0, "grip": 12.0, "mass": 1950.0, "config": "res://resources/vehicles/porsche_panamera.tres"}
]

var selected_vehicle_index: int = 0
var selected_vehicle_path: String = VEHICLE_CATALOG[0]["path"]
var current_state: GameState = GameState.INITIALIZING
var is_initialized: bool = false


func _ready() -> void:
	initialize()


func initialize() -> void:
	if is_initialized:
		return
	is_initialized = true
	set_state(GameState.MAIN_MENU)


func select_vehicle(index: int) -> void:
	selected_vehicle_index = posmod(index, VEHICLE_CATALOG.size())
	selected_vehicle_path = String(VEHICLE_CATALOG[selected_vehicle_index]["path"])


func set_state(next_state: GameState) -> void:
	if current_state == next_state:
		return
	var previous_state: GameState = current_state
	current_state = next_state
	game_state_changed.emit(previous_state, current_state)
