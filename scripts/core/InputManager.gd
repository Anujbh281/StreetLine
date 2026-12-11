extends Node

signal pause_requested

const ACTIONS: Array[StringName] = [
	&"accelerate",
	&"brake",
	&"steer_left",
	&"steer_right",
	&"handbrake",
	&"shift_up",
	&"shift_down",
	&"pause",
	&"reset_vehicle",
	&"change_camera",
]


func _ready() -> void:
	# This singleton must still receive the pause action while the scene tree is paused.
	process_mode = Node.PROCESS_MODE_ALWAYS


func is_action_pressed(action: StringName) -> bool:
	return InputMap.has_action(action) and Input.is_action_pressed(action)


func is_action_just_pressed(action: StringName) -> bool:
	return InputMap.has_action(action) and Input.is_action_just_pressed(action)


func get_action_strength(action: StringName) -> float:
	if not InputMap.has_action(action):
		return 0.0
	return Input.get_action_strength(action)


func _input(event: InputEvent) -> void:
	if not InputMap.has_action(&"pause") or not event.is_action_pressed(&"pause"):
		return
	if event is InputEventKey and event.is_echo():
		return
	pause_requested.emit()
	get_viewport().set_input_as_handled()
