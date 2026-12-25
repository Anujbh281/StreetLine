class_name VehicleInput
extends RefCounted

var steering: float = 0.0
var throttle: float = 0.0
var brake: float = 0.0
var handbrake: bool = false
var reset_requested: bool = false
var camera_requested: bool = false
var shift_up_requested: bool = false
var shift_down_requested: bool = false
var camera_orbit_yaw_delta: float = 0.0
var camera_orbit_pitch_delta: float = 0.0
var camera_zoom_delta: float = 0.0


func update(delta: float) -> void:
	steering = Input.get_axis("steer_left", "steer_right")
	throttle = Input.get_action_strength("accelerate")
	brake = Input.get_action_strength("brake")
	handbrake = Input.is_action_pressed("handbrake")
	reset_requested = Input.is_action_just_pressed("reset_vehicle")
	camera_requested = Input.is_action_just_pressed("change_camera")
	shift_up_requested = Input.is_action_just_pressed("shift_up")
	shift_down_requested = Input.is_action_just_pressed("shift_down")


func consume_reset_request() -> bool:
	var result := reset_requested
	reset_requested = false
	return result


func consume_camera_request() -> bool:
	var result := camera_requested
	camera_requested = false
	return result
