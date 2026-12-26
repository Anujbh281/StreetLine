extends CharacterBody3D
class_name StreetlineVehicle

## Crisp, energy-conserving arcade-sim vehicle controller with an explicit
## GRIP -> DRIFTING -> RECOVERING state machine and hard horizontal speed cap.

signal wall_hit(impact_speed: float)
signal restart_triggered
signal slingshot_overtake(target_name: String)
signal clean_air_landed(airtime_sec: float)
signal sloppy_air_landed(airtime_sec: float)
signal near_miss_triggered(target_name: String)

enum DriftState {
	GRIP,
	DRIFTING,
	RECOVERING,
}

@export_file("*.gltf") var model_path := "res://CarsModel/corvette_stingray__low_poly_stylized/scene.gltf"
@export var model_scale := 1.0

@export_group("Engine & Speed")
@export var max_speed_kmh := 210.0
@export var acceleration := 15.5
@export var brake_force := 26.0
@export var reverse_speed_kmh := 45.0
@export var rolling_resistance := 2.4
@export var aero_drag := 0.0016
@export var vehicle_mass_kg := 1600.0
@export var downforce_coeff := 0.012

@export_group("Steering & Grip")
@export var max_steer_angle_deg := 34.0
@export var min_steer_angle_deg := 15.0
@export var steer_speed := 8.5
@export var steer_return_speed := 12.0
@export var max_low_speed_yaw_rate := 2.35
@export var max_high_speed_yaw_rate := 1.15
@export var yaw_response := 11.0
@export var wheelbase := 2.65
@export var grip_lateral := 11.2
@export var wheel_radius := 0.36

@export_group("Drift & Exit Boost")
@export var drift_min_speed_kmh := 25.0
@export var drift_grip_lateral := 2.45
@export var drift_turn_rate := 1.65
@export var drift_counter_steer_authority := 1.35
@export var max_drift_angle_deg := 48.0
@export var drift_scrub_drag := 7.2
@export var drift_straighten_grace_time := 0.18
@export var drift_recovery_rate := 4.2
@export var enable_drift_boost := true
@export var drift_boost_min_charge := 0.45
@export var drift_boost_multiplier := 0.14
@export var drift_boost_duration := 0.72

const MAX_NITRO_FUEL := 100.0
const NITRO_DRAIN_PER_SEC := 30.0
const NITRO_MIN_START_FUEL := 5.0

var drift_state: DriftState = DriftState.GRIP
var drift_dir: float = 0.0
var drift_charge_time: float = 0.0
var drift_straight_timer: float = 0.0
var grip_blend: float = 1.0          # 1.0 = full grip, 0.0 = drift grip
var boost_timer: float = 0.0
var boost_amount: float = 0.0
var nitro_fuel: float = MAX_NITRO_FUEL
var nitro_active: bool = false
var draft_charge: float = 0.0
var _slingshot_armed: bool = false
var _slingshot_target: Node3D = null
var _airtime: float = 0.0
var _was_on_floor: bool = true
var _near_miss_cooldowns: Dictionary = {}
var _nitro_sfx_cooldown: float = 0.0
var _clean_air_cooldown: float = 0.0
var _drift_refill_cooldown: float = 0.0

var speed_ms := 0.0
var steer_input := 0.0
var camera_mode := 0
var spawn_transform: Transform3D
var wheel_nodes: Array[Node3D] = []
var wheel_rest_rotations: Array[Vector3] = []
var wheel_spin := 0.0
var previous_forward_speed := 0.0
var current_gear := 1
var current_steer_angle := 0.0
var current_speed_ratio := 0.0
var current_yaw_rate := 0.0
var current_lateral_acceleration := 0.0
var current_lateral_speed := 0.0
var current_longitudinal_acceleration := 0.0
var current_slip_angle := 0.0
var surface_grip_mult := 1.0
var surface_drag_mult := 1.0
var race_locked := false:
	set(value):
		race_locked = value
		if value:
			_locked_transform = global_transform
			velocity = Vector3.ZERO
			speed_ms = 0.0
			previous_forward_speed = 0.0
			current_yaw_rate = 0.0
			current_lateral_acceleration = 0.0
			current_lateral_speed = 0.0
			current_longitudinal_acceleration = 0.0
			current_slip_angle = 0.0
			drift_state = DriftState.GRIP
			drift_dir = 0.0
			drift_charge_time = 0.0
			drift_straight_timer = 0.0
			grip_blend = 1.0
			boost_timer = 0.0
			boost_amount = 0.0
			nitro_active = false
			draft_charge = 0.0
			_slingshot_armed = false
			_slingshot_target = null
			if _vehicle_drift != null:
				_vehicle_drift.call("reset")
var pin_to_spawn := false
var _locked_transform: Transform3D
var _last_hud_gear := 1
var _last_rpm_value := 0.16
var _rev_rpm := 0.16

var suspension_offset := 0.0
var suspension_velocity := 0.0
var camera_heading := 0.0
var camera_orbit_yaw := 0.0
var camera_orbit_pitch := 0.0
var camera_distance_scale := 1.0

var _vfx: VehicleVFX
const SPEEDOMETER_HUD_SCENE := preload("res://scenes/ui/SpeedometerHUD.tscn")
const SPEEDOMETER_HUD_SCRIPT := preload("res://scripts/ui/SpeedometerHUD.gd")
const PAUSE_MENU_SCENE := preload("res://scenes/ui/PauseMenu.tscn")
const PAUSE_MENU_SCRIPT := preload("res://scripts/ui/PauseMenu.gd")
const VEHICLE_INPUT_SCRIPT := preload("res://scripts/vehicles/VehicleInput.gd")
const VEHICLE_TRANSMISSION_SCRIPT := preload("res://scripts/vehicles/VehicleTransmission.gd")
const VEHICLE_CONFIGURATION_SCRIPT := preload("res://scripts/vehicles/VehicleConfiguration.gd")
const VEHICLE_DRIFT_SCRIPT := preload("res://scripts/vehicles/VehicleDriftController.gd")
const VEHICLE_CAMERA_SCRIPT := preload("res://scripts/vehicles/VehicleCamera.gd")
const VehicleCustomizer := preload("res://scripts/vehicles/VehicleCustomizer.gd")

var speedometer_hud: SPEEDOMETER_HUD_SCRIPT
var pause_menu: PAUSE_MENU_SCRIPT
var current_surface_name := "ASPHALT"
var hud_camera: Label
var chase_camera: Camera3D
var camera_pivot: Node3D
var visual_root: Node3D
var body_mesh: Node3D
var _world_surface_node: Node
var vehicle_configuration: Resource
var _vehicle_input: RefCounted
var _vehicle_transmission: RefCounted
var _vehicle_drift: RefCounted
var _vehicle_camera: Node


func _ready() -> void:
	floor_snap_length = 0.45
	floor_max_angle = deg_to_rad(42.0)
	safe_margin = 0.025
	motion_mode = CharacterBody3D.MOTION_MODE_GROUNDED
	spawn_transform = global_transform
	_locked_transform = spawn_transform
	_apply_vehicle_profile()
	_vehicle_input = VEHICLE_INPUT_SCRIPT.new()
	_vehicle_transmission = VEHICLE_TRANSMISSION_SCRIPT.new()
	_vehicle_transmission.call("configure", vehicle_configuration)
	var transmission_object := _vehicle_transmission as Object
	transmission_object.connect("shift_sound_requested", _on_vehicle_shift)
	_vehicle_drift = VEHICLE_DRIFT_SCRIPT.new()
	_vehicle_drift.call("configure", vehicle_configuration)
	_build_collision()
	_build_vehicle_model()
	_build_camera_rig()
	_vfx = VehicleVFX.new()
	_vfx.name = "VehicleVFX"
	add_child(_vfx)
	_vfx.setup_tire_smoke(self)
	_vfx.setup_skid_pool(self)
	_vfx.setup_nitro_flames(self)
	_build_hud()
	_update_camera_label()
	camera_heading = global_rotation.y
	_update_camera(1.0 / 60.0, 0.0)


func set_spawn_transform() -> void:
	spawn_transform = global_transform
	_locked_transform = spawn_transform
	camera_heading = global_rotation.y


func _apply_vehicle_profile() -> void:
	for profile in GameManager.VEHICLE_CATALOG:
		if model_path != String(profile["path"]):
			continue
		var config_path := String(profile.get("config", ""))
		if not config_path.is_empty():
			vehicle_configuration = load(config_path) as Resource
		if vehicle_configuration != null:
			if has_node("/root/AudioManager"):
				AudioManager.set_engine_profile(vehicle_configuration.engine_base_hz, vehicle_configuration.engine_top_pitch, vehicle_configuration.engine_cadence_hz, vehicle_configuration.engine_grit)
			max_speed_kmh = vehicle_configuration.max_speed_kmh
			acceleration = vehicle_configuration.acceleration
			brake_force = vehicle_configuration.brake_force
			reverse_speed_kmh = vehicle_configuration.reverse_speed_kmh
			vehicle_mass_kg = vehicle_configuration.vehicle_mass_kg
			max_steer_angle_deg = vehicle_configuration.max_steer_angle_deg
			grip_lateral = vehicle_configuration.grip_lateral
			drift_min_speed_kmh = vehicle_configuration.drift_min_speed_kmh
			drift_grip_lateral = vehicle_configuration.drift_grip_lateral
			drift_turn_rate = vehicle_configuration.drift_turn_rate
			drift_counter_steer_authority = vehicle_configuration.drift_counter_steer_authority
			max_drift_angle_deg = vehicle_configuration.max_drift_angle_deg
			drift_scrub_drag = vehicle_configuration.drift_scrub_drag
			drift_straighten_grace_time = vehicle_configuration.drift_straighten_grace_time
			drift_recovery_rate = vehicle_configuration.drift_recovery_rate
			enable_drift_boost = vehicle_configuration.enable_drift_boost
			drift_boost_min_charge = vehicle_configuration.drift_boost_min_charge
			drift_boost_multiplier = vehicle_configuration.drift_boost_multiplier
			drift_boost_duration = vehicle_configuration.drift_boost_duration
			rolling_resistance = vehicle_configuration.rolling_resistance
			aero_drag = vehicle_configuration.aero_drag
			downforce_coeff = vehicle_configuration.downforce_coeff
		else:
			max_speed_kmh = float(profile["top_speed"])
			acceleration = float(profile["acceleration"]) * 1.95
			brake_force = float(profile["braking"]) * 2.15
			reverse_speed_kmh = float(profile["reverse"]) * 3.8
			max_steer_angle_deg = clampf(float(profile["steering"]) + 5.0, 30.0, 38.0)
			grip_lateral = clampf(float(profile["grip"]) * 0.96, 10.0, 13.0)
			vehicle_mass_kg = float(profile["mass"])
		if has_node("/root/ProfileManager"):
			var upgrades: Dictionary = ProfileManager.profile.get("upgrades", {})
			var tune_level := int(upgrades.get("street_tune", 0))
			var tire_level := int(upgrades.get("tire_compound", 0))
			max_speed_kmh += 2.0 * tune_level
			acceleration *= 1.0 + 0.03 * tune_level
			grip_lateral += 0.3 * tire_level
		return


func _build_collision() -> void:
	var collision := CollisionShape3D.new()
	collision.name = "VehicleCollision"
	# Capsule aligned along Z glides smoothly along guardrails instead of snagging corners.
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.86
	capsule.height = 3.55
	collision.shape = capsule
	collision.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	collision.position = Vector3(0.0, 0.86, 0.0)
	add_child(collision)


func _build_vehicle_model() -> void:
	visual_root = Node3D.new()
	visual_root.name = "VehicleVisual"
	# Raw glTF models face +Z; rotate PI so front points along Godot's -Z forward axis.
	visual_root.rotation.y = PI
	add_child(visual_root)

	var packed := load(model_path) as PackedScene
	if packed == null:
		push_error("Vehicle model could not be loaded: " + model_path)
		return
	body_mesh = packed.instantiate() as Node3D
	body_mesh.name = "CarModel"
	body_mesh.scale = Vector3.ONE * model_scale
	visual_root.add_child(body_mesh)
	_apply_profile_paint()
	_find_wheels(body_mesh)


func _apply_profile_paint() -> void:
	if not has_node("/root/ProfileManager") or body_mesh == null:
		return
	VehicleCustomizer.apply_from_profile(body_mesh, ProfileManager.profile)


func _find_wheels(node: Node) -> void:
	if node is Node3D and String(node.name).begins_with("Wheel_"):
		var wheel := node as Node3D
		wheel_nodes.append(wheel)
		wheel_rest_rotations.append(wheel.rotation)
	for child in node.get_children():
		_find_wheels(child)


func _build_camera_rig() -> void:
	_vehicle_camera = VEHICLE_CAMERA_SCRIPT.new()
	_vehicle_camera.name = "VehicleCamera"
	add_child(_vehicle_camera)
	_vehicle_camera.call("setup", self)
	camera_pivot = _vehicle_camera.get("camera_pivot")
	chase_camera = _vehicle_camera.get("chase_camera")


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	layer.name = "RacingHUD"
	add_child(layer)

	speedometer_hud = SPEEDOMETER_HUD_SCENE.instantiate() as SPEEDOMETER_HUD_SCRIPT
	layer.add_child(speedometer_hud)

	hud_camera = Label.new()
	hud_camera.name = "CameraModeLabel"
	hud_camera.text = "CAM  NORMAL"
	hud_camera.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	hud_camera.add_theme_font_size_override("font_size", 11)
	hud_camera.add_theme_color_override("font_color", Color(0.62, 0.80, 0.94, 0.78))
	hud_camera.add_theme_color_override("font_shadow_color", Color(0.02, 0.02, 0.08, 0.70))
	hud_camera.add_theme_constant_override("shadow_offset_x", 0)
	hud_camera.add_theme_constant_override("shadow_offset_y", 1)
	hud_camera.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	hud_camera.offset_left = 32.0
	hud_camera.offset_top = -40.0
	hud_camera.offset_right = 220.0
	hud_camera.offset_bottom = -18.0
	layer.add_child(hud_camera)

	pause_menu = PAUSE_MENU_SCENE.instantiate() as PAUSE_MENU_SCRIPT
	pause_menu.restart_requested.connect(_on_pause_restart)
	pause_menu.main_menu_requested.connect(_return_to_menu)
	layer.add_child(pause_menu)


func _input(event: InputEvent) -> void:
	if camera_mode == 2:
		pass
	if _vehicle_camera != null:
		_vehicle_camera.call("handle_input", event)


func _process(delta: float) -> void:
	_update_camera(delta, current_speed_ratio)


func _physics_process(delta: float) -> void:
	if _vehicle_input != null:
		_vehicle_input.call("update", delta)
	if _vehicle_input != null and bool(_vehicle_input.get("shift_up_requested")):
		_vehicle_transmission.call("request_shift_up")
	if _vehicle_input != null and bool(_vehicle_input.get("shift_down_requested")):
		_vehicle_transmission.call("request_shift_down")
	if _vehicle_input != null and bool(_vehicle_input.call("consume_reset_request")):
		if not race_locked:
			_reset_vehicle()
		return
	if _vehicle_input != null and bool(_vehicle_input.call("consume_camera_request")):
		camera_mode = (camera_mode + 1) % 3
		if _vehicle_camera != null:
			_vehicle_camera.call("set_mode", camera_mode)
		_update_camera_label()

	_update_surface_properties()

	if global_position.y < -15.0 and not race_locked:
		_respawn_on_track()
		return

	if race_locked:
		# Hard-pin vehicle during countdown (or hold exact position during pause/finish).
		global_transform = spawn_transform if pin_to_spawn else _locked_transform
		velocity = Vector3.ZERO
		speed_ms = 0.0
		previous_forward_speed = 0.0
		current_speed_ratio = 0.0
		steer_input = 0.0
		current_steer_angle = 0.0
		current_yaw_rate = 0.0
		current_lateral_acceleration = 0.0
		current_lateral_speed = 0.0
		current_longitudinal_acceleration = 0.0
		current_slip_angle = 0.0
		drift_state = DriftState.GRIP
		drift_dir = 0.0
		drift_charge_time = 0.0
		drift_straight_timer = 0.0
		grip_blend = 1.0
		boost_timer = 0.0
		boost_amount = 0.0
		wheel_spin = 0.0
		suspension_offset = 0.0
		suspension_velocity = 0.0
		visual_root.position.y = 0.0
		visual_root.rotation = Vector3(0.0, PI, 0.0)
		for i in wheel_nodes.size():
			wheel_nodes[i].rotation = wheel_rest_rotations[i]
		if _vfx != null:
			_vfx.update_smoke(false)
			_vfx.update_nitro(false)
			_vfx.stamp_skid_marks(delta, false, false, global_position, global_basis, global_rotation.y)
		nitro_active = false
		draft_charge = 0.0
		_slingshot_armed = false
		_airtime = 0.0
		_was_on_floor = true
		# Subtle engine rev while stationary in 1st/Neutral — zero car movement!
		var rev_throttle: float = _vehicle_input.get("throttle") if _vehicle_input != null else 0.0
		var target_rev := clampf(0.16 + rev_throttle * 0.68, 0.16, 0.88)
		_rev_rpm = lerpf(_rev_rpm, target_rev, 1.0 - exp(-(12.0 if rev_throttle > 0.1 else 6.0) * delta))
		_last_hud_gear = 1
		current_gear = 1
		if _vehicle_transmission != null:
			_vehicle_transmission.call("update", delta, 0.0, 0.0, rev_throttle, 0.0, true)
		_last_rpm_value = _rev_rpm
		if speedometer_hud != null:
			speedometer_hud.update_telemetry(0.0, "1", _rev_rpm, "GRIP", false, 0.0, current_surface_name)
			if speedometer_hud.has_method("update_nitro_draft"):
				speedometer_hud.call("update_nitro_draft", nitro_fuel / MAX_NITRO_FUEL, 0.0, false)
		if has_node("/root/AudioManager"):
			AudioManager.update_vehicle_audio(_rev_rpm, rev_throttle, 0.0, false, false, 0.0, current_surface_name)
		return

	_rev_rpm = 0.16
	var max_speed_ms := maxf(max_speed_kmh / 3.6, 5.0)
	var reverse_speed_ms := maxf(reverse_speed_kmh / 3.6, 4.0)
	var drift_min_speed_ms := drift_min_speed_kmh / 3.6

	var requested_steering: float = float(_vehicle_input.get("steering")) if _vehicle_input != null else 0.0
	var throttle: float = float(_vehicle_input.get("throttle")) if _vehicle_input != null else 0.0
	var brake_input: float = float(_vehicle_input.get("brake")) if _vehicle_input != null else 0.0
	var handbrake: bool = bool(_vehicle_input.get("handbrake")) if _vehicle_input != null else false

	# Asymmetric steering rate: quick turn-in, even faster snap back to center.
	var steering_rate := steer_return_speed if (absf(requested_steering) < absf(steer_input) or requested_steering * steer_input < 0.0) else steer_speed
	steer_input = move_toward(steer_input, requested_steering, steering_rate * delta)

	# Decompose CURRENT true horizontal velocity before rotating or accelerating.
	var horiz_vel := Vector3(velocity.x, 0.0, velocity.z)
	var horiz_speed := horiz_vel.length()
	var forward := -global_basis.z
	var right := global_basis.x
	var forward_speed := horiz_vel.dot(forward)
	var lateral_speed := horiz_vel.dot(right)
	var slip_angle := atan2(lateral_speed, maxf(absf(forward_speed), 1.0)) if horiz_speed > 0.5 else 0.0

	# Speed-sensitive steering curve: crisp low-speed angle, stable high-speed angle.
	var speed_t := clampf(horiz_speed / max_speed_ms, 0.0, 1.0)
	var effective_steer_deg := lerpf(max_steer_angle_deg, min_steer_angle_deg, pow(speed_t, 0.72))
	current_steer_angle = deg_to_rad(effective_steer_deg) * steer_input

	var drift_event: Dictionary = {}
	if _clean_air_cooldown > 0.0:
		_clean_air_cooldown = maxf(0.0, _clean_air_cooldown - delta)
	if _drift_refill_cooldown > 0.0:
		_drift_refill_cooldown = maxf(0.0, _drift_refill_cooldown - delta)
	if _vehicle_drift != null:
		drift_event = _vehicle_drift.call(
			"update",
			delta,
			handbrake,
			forward_speed,
			horiz_speed,
			steer_input,
			slip_angle
		)
		_sync_drift_component()
	if bool(drift_event.get("boost_earned", false)):
		_on_drift_boost_earned()

	# ------------------------------------------------------------------
	# Yaw rotation (left positive, right negative)
	# ------------------------------------------------------------------
	var wheelbase_scale := clampf(2.65 / maxf(wheelbase, 1.5), 0.75, 1.35)
	var max_yaw_rate := lerpf(max_low_speed_yaw_rate, max_high_speed_yaw_rate, pow(speed_t, 0.72)) * wheelbase_scale
	var target_yaw_rate := 0.0

	if horiz_speed > 0.35:
		var moving_forward := forward_speed >= -0.35
		var travel_sign := 1.0 if moving_forward else -1.0
		var steer_yaw_input := -steer_input * travel_sign # positive = turn left

		if drift_state == DriftState.DRIFTING:
			# Positive alignment = steering into drift; negative = counter-steering.
			var alignment := steer_yaw_input * drift_dir
			var turn_factor := 0.82
			if alignment > 0.0:
				turn_factor = lerpf(0.82, 1.38, alignment)
			else:
				turn_factor = lerpf(0.82, -drift_counter_steer_authority * 0.45, -alignment)
			target_yaw_rate = drift_dir * drift_turn_rate * turn_factor
			# Gently ease off drift yaw if speed drops low.
			target_yaw_rate *= clampf(horiz_speed / maxf(drift_min_speed_ms * 1.4, 1.0), 0.35, 1.0)
		else:
			# Smooth speed-sensitive arcade steering curve: ultra-stable near center, fierce bite at full lock.
			var shaped_steer := signf(steer_input) * pow(absf(steer_input), 1.15)
			var speed_gate := clampf(horiz_speed / 4.5, 0.0, 1.0)
			target_yaw_rate = -shaped_steer * travel_sign * max_yaw_rate * speed_gate

			# Effective counter-steer assist helps straighten out cleanly during recovery.
			if drift_state == DriftState.RECOVERING and absf(slip_angle) > 0.05:
				var slip_align := -signf(lateral_speed) * 0.55
				target_yaw_rate += clampf(slip_align * absf(slip_angle), -0.65, 0.65)
	else:
		target_yaw_rate = 0.0

	current_yaw_rate = move_toward(current_yaw_rate, target_yaw_rate, yaw_response * delta)
	rotate_y(current_yaw_rate * delta)

	# Re-project EXISTING velocity vector onto the rotated basis.
	# This strictly conserves horizontal kinetic energy when turning!
	forward = -global_basis.z
	right = global_basis.x
	forward_speed = horiz_vel.dot(forward)
	lateral_speed = horiz_vel.dot(right)

	# ------------------------------------------------------------------
	# Lateral tire grip (exponential damping toward zero lateral slip)
	# ------------------------------------------------------------------
	var effective_lat_grip := lerpf(drift_grip_lateral, grip_lateral, grip_blend) * surface_grip_mult
	if drift_state == DriftState.RECOVERING:
		effective_lat_grip *= 1.18
	var lat_before := lateral_speed
	lateral_speed *= exp(-effective_lat_grip * delta)
	current_lateral_acceleration = clampf((lateral_speed - lat_before) / maxf(delta, 0.001) + current_yaw_rate * forward_speed, -30.0, 30.0)
	current_lateral_speed = lateral_speed

	# Clamp maximum slip angle while moving forward by rotating velocity (magnitude preserved).
	var post_lat_speed := Vector2(forward_speed, lateral_speed).length()
	if post_lat_speed > 2.5 and forward_speed > -0.5:
		var max_slip := deg_to_rad(max_drift_angle_deg)
		var cur_slip := atan2(lateral_speed, maxf(forward_speed, 0.5))
		if absf(cur_slip) > max_slip:
			var clamped_slip := clampf(cur_slip, -max_slip, max_slip)
			forward_speed = post_lat_speed * cos(clamped_slip)
			lateral_speed = post_lat_speed * sin(clamped_slip)
		current_slip_angle = clampf(cur_slip, -max_slip, max_slip)
	else:
		current_slip_angle = atan2(lateral_speed, maxf(absf(forward_speed), 1.0)) if post_lat_speed > 0.5 else 0.0

	# ------------------------------------------------------------------
	# Manual Nitro (Shift) & Slipstream Drafting
	# ------------------------------------------------------------------
	if _nitro_sfx_cooldown > 0.0:
		_nitro_sfx_cooldown = maxf(0.0, _nitro_sfx_cooldown - delta)
	var nitro_pressed := Input.is_key_pressed(KEY_SHIFT) or (InputMap.has_action("nitro") and Input.is_action_pressed("nitro"))
	var was_nitro := nitro_active
	var can_use_nitro := nitro_fuel > 0.0 if was_nitro else nitro_fuel >= NITRO_MIN_START_FUEL
	nitro_active = nitro_pressed and can_use_nitro and not race_locked and forward_speed > 3.0
	if nitro_active:
		nitro_fuel = maxf(0.0, nitro_fuel - NITRO_DRAIN_PER_SEC * delta)
		if nitro_fuel <= 0.0:
			nitro_active = false
		elif not was_nitro and _nitro_sfx_cooldown <= 0.0:
			_nitro_sfx_cooldown = 0.5
			if has_node("/root/AudioManager"):
				AudioManager.play_nitro_rush()

	_update_draft_and_near_miss(delta, forward, right, horiz_speed)

	# ------------------------------------------------------------------
	# Throttle, brake, reverse, aero drag, rolling resistance & drift scrub
	# ------------------------------------------------------------------
	var effective_boost := maxf(boost_amount, 0.18 if nitro_active else 0.0)
	var target_top_ms := max_speed_ms * (1.0 + effective_boost)
	if nitro_active and forward_speed > 0.0:
		forward_speed = move_toward(forward_speed, target_top_ms, (acceleration + 11.5) * delta)
	elif boost_timer > 0.0 and forward_speed > 0.0:
		# Smooth push toward finite boost ceiling when exiting a clean drift.
		forward_speed = move_toward(forward_speed, target_top_ms, acceleration * 0.9 * delta)
	elif brake_input > 0.0:
		if forward_speed > 0.8:
			forward_speed = move_toward(forward_speed, 0.0, brake_force * brake_input * delta)
		else:
			forward_speed = move_toward(forward_speed, -reverse_speed_ms, acceleration * 0.55 * brake_input * delta)
	elif throttle > 0.0:
		if forward_speed < -0.8:
			forward_speed = move_toward(forward_speed, 0.0, brake_force * 0.85 * delta)
		else:
			var accel_curve := lerpf(1.15, 0.58, speed_t)
			forward_speed = move_toward(forward_speed, target_top_ms, acceleration * accel_curve * throttle * delta)
	else:
		var coast_drag := (rolling_resistance * surface_drag_mult) + absf(forward_speed) * 0.03
		forward_speed = move_toward(forward_speed, 0.0, coast_drag * delta)

	# Aerodynamic + off-road rolling drag always acts smoothly.
	var extra_drag := (aero_drag * forward_speed * absf(forward_speed))
	if surface_drag_mult > 1.01:
		extra_drag += signf(forward_speed) * (surface_drag_mult - 1.0) * 6.0
	forward_speed = move_toward(forward_speed, 0.0, absf(extra_drag) * delta)

	# Drift tire scrub: drifting slightly bleeds speed instead of generating infinite speed!
	if drift_state == DriftState.DRIFTING:
		var scrub := drift_scrub_drag * absf(sin(current_slip_angle)) * (0.55 if throttle > 0.1 else 1.0)
		forward_speed = move_toward(forward_speed, 0.0, scrub * delta)

	var long_accel := (forward_speed - previous_forward_speed) / maxf(delta, 0.001)
	current_longitudinal_acceleration = clampf(long_accel, -35.0, 25.0)
	previous_forward_speed = forward_speed

	# Reconstruct horizontal velocity & enforce HARD, UNBREAKABLE speed cap.
	var final_horiz := forward * forward_speed + right * lateral_speed
	var final_speed := final_horiz.length()
	if final_speed > target_top_ms:
		final_horiz *= target_top_ms / final_speed
		final_speed = target_top_ms
	velocity.x = final_horiz.x
	velocity.z = final_horiz.z

	current_speed_ratio = clampf(final_speed / max_speed_ms, 0.0, 1.15)

	# Gravity + subtle speed-scaled downforce to stay planted on slopes/seams.
	if not is_on_floor():
		var downforce := clampf(downforce_coeff * final_speed * final_speed, 0.0, 28.0)
		velocity.y -= (24.0 + downforce) * delta
	else:
		velocity.y = -0.35

	var incoming_velocity := velocity
	move_and_slide()

	# Airtime & landing detection (grounded & tasteful)
	var on_floor_now := is_on_floor()
	if not on_floor_now:
		_airtime += delta
		# Gentle upright stabilizer so ramps never flip the car into orbit
		rotation.x = lerpf(rotation.x, 0.0, 2.5 * delta)
		rotation.z = lerpf(rotation.z, 0.0, 3.0 * delta)
	else:
		if not _was_on_floor and _airtime >= 0.32:
			var slip_deg := rad_to_deg(absf(current_slip_angle))
			if absf(lateral_speed) < 6.5 and slip_deg < 24.0:
				if _clean_air_cooldown <= 0.0:
					nitro_fuel = minf(MAX_NITRO_FUEL, nitro_fuel + 18.0)
					_clean_air_cooldown = 1.5
				suspension_velocity -= 3.2
				if _vehicle_camera != null:
					_vehicle_camera.call("add_shake", 0.08)
				if has_node("/root/AudioManager"):
					AudioManager.play_clean_air()
				clean_air_landed.emit(_airtime)
			else:
				velocity.x *= 0.86
				velocity.z *= 0.86
				suspension_velocity -= 5.2
				if _vehicle_camera != null:
					_vehicle_camera.call("add_shake", 0.14)
				if has_node("/root/AudioManager"):
					AudioManager.play_collision(12.0)
				sloppy_air_landed.emit(_airtime)
		_airtime = 0.0
	_was_on_floor = on_floor_now

	# Smooth, forgiving guardrail deflection (no snagging, tunneling, or orbiting).
	var collision_count := get_slide_collision_count()
	if collision_count > 0:
		for i in collision_count:
			var col := get_slide_collision(i)
			var normal := col.get_normal()
			if absf(normal.y) > 0.65:
				continue
			var impact_speed := maxf(0.0, -incoming_velocity.dot(normal))
			var flat_normal := Vector3(normal.x, 0.0, normal.z).normalized()
			var flat_vel := Vector3(velocity.x, 0.0, velocity.z)
			var tangent_vel := flat_vel - flat_normal * flat_vel.dot(flat_normal)
			# Keep most tangential speed so scraping a barrier slides smoothly.
			tangent_vel *= lerpf(0.92, 0.72, clampf(impact_speed / 28.0, 0.0, 1.0))
			var bounce := flat_normal * minf(impact_speed * 0.09, 1.3)
			var deflected := tangent_vel + bounce
			if deflected.length() > target_top_ms:
				deflected = deflected.normalized() * target_top_ms
			velocity.x = deflected.x
			velocity.z = deflected.z
			if impact_speed > 2.5:
				wall_hit.emit(impact_speed)
				if has_node("/root/AudioManager"):
					AudioManager.play_collision(impact_speed)
			if impact_speed > 5.0 and drift_state == DriftState.DRIFTING:
				_exit_drift(false)
			break

	# Visual chassis pitch, roll, suspension bounce, wheels, smoke & skid marks.
	var pitch_target := clampf(-current_longitudinal_acceleration * 0.0020, -0.04, 0.045)
	var roll_target := clampf(current_lateral_acceleration * 0.0042, -0.075, 0.075)
	var susp_target := clampf(-absf(current_lateral_acceleration) * 0.0012, -0.04, 0.02)
	var susp_accel := (susp_target - suspension_offset) * 46.0 - suspension_velocity * 10.0
	suspension_velocity += susp_accel * delta
	suspension_offset += suspension_velocity * delta
	var visual_blend := 1.0 - exp(-9.0 * delta)
	visual_root.position.y = suspension_offset
	visual_root.rotation.x = lerpf(visual_root.rotation.x, pitch_target, visual_blend)
	visual_root.rotation.z = lerpf(visual_root.rotation.z, roll_target, visual_blend)

	var is_drifting_visual := drift_state == DriftState.DRIFTING and final_speed > 6.5
	var is_skidding_visual := is_drifting_visual or (drift_state == DriftState.RECOVERING and absf(current_slip_angle) > deg_to_rad(14.0))
	if _vfx != null:
		_vfx.update_smoke(is_drifting_visual)
		_vfx.update_nitro(nitro_active)
		_vfx.stamp_skid_marks(delta, is_skidding_visual, drift_state == DriftState.DRIFTING, global_position, global_basis, global_rotation.y)
	_animate_wheels(delta)
	_update_hud(delta, forward_speed, final_speed, throttle, brake_input)
	if has_node("/root/AudioManager"):
		var raw_throttle := 0.0 if race_locked else throttle
		AudioManager.update_vehicle_audio(
			_last_rpm_value,
			raw_throttle,
			final_speed,
			drift_state == DriftState.DRIFTING,
			drift_state == DriftState.RECOVERING,
			current_slip_angle,
			current_surface_name
		)


func _exit_drift(allow_boost: bool) -> void:
	if _vehicle_drift == null:
		return
	var event: Dictionary = _vehicle_drift.call("exit_drift", allow_boost)
	_sync_drift_component()
	if bool(event.get("boost_earned", false)):
		_on_drift_boost_earned()


func _on_drift_boost_earned() -> void:
	if _drift_refill_cooldown <= 0.0:
		nitro_fuel = minf(MAX_NITRO_FUEL, nitro_fuel + 15.0)
		_drift_refill_cooldown = 1.0
	if has_node("/root/AudioManager"):
		AudioManager.play_boost()
	if has_node("/root/AchievementManager"):
		AchievementManager.record_boost_triggered()


func _sync_drift_component() -> void:
	var state_index: int = int(_vehicle_drift.get("state"))
	match state_index:
		1:
			drift_state = DriftState.DRIFTING
		2:
			drift_state = DriftState.RECOVERING
		_:
			drift_state = DriftState.GRIP
	drift_dir = float(_vehicle_drift.get("drift_dir"))
	drift_charge_time = float(_vehicle_drift.get("drift_charge_time"))
	drift_straight_timer = float(_vehicle_drift.get("drift_straight_timer"))
	grip_blend = float(_vehicle_drift.get("grip_blend"))
	boost_timer = float(_vehicle_drift.get("boost_timer"))
	boost_amount = float(_vehicle_drift.get("boost_amount"))


func _update_surface_properties() -> void:
	if _world_surface_node == null or not is_instance_valid(_world_surface_node):
		var parent := get_parent()
		if parent != null and parent.has_method("get_surface_info"):
			_world_surface_node = parent
	if _world_surface_node != null:
		var info: Dictionary = _world_surface_node.call("get_surface_info", global_position)
		surface_grip_mult = float(info.get("grip", 1.0))
		surface_drag_mult = float(info.get("drag", 1.0))
		current_surface_name = String(info.get("name", "ASPHALT"))
	else:
		surface_grip_mult = 1.0
		surface_drag_mult = 1.0
		current_surface_name = "ASPHALT"


func _animate_wheels(delta: float) -> void:
	speed_ms = velocity.dot(-global_basis.z)
	wheel_spin += speed_ms * delta / maxf(wheel_radius, 0.15)
	for i in wheel_nodes.size():
		var wheel := wheel_nodes[i]
		var is_front := String(wheel.name).begins_with("Wheel_F")
		var steer := -current_steer_angle if is_front else 0.0
		# Imported car faces opposite local Z, so reverse spin sign.
		wheel.rotation = wheel_rest_rotations[i] + Vector3(-wheel_spin, steer, 0.0)


func _update_hud(delta: float, forward_speed: float, total_speed: float, throttle: float, brake_input: float) -> void:
	var kph := 0.0 if race_locked else total_speed * 3.6
	if _vehicle_transmission != null:
		_vehicle_transmission.call("update", delta, forward_speed, total_speed, throttle, brake_input, race_locked)
	var gear: String = String(_vehicle_transmission.call("get_gear_text")) if _vehicle_transmission != null else "1"
	var next_gear_int := 0 if gear == "R" else (1 if gear == "N" else int(gear))
	_last_hud_gear = next_gear_int
	current_gear = next_gear_int
	var rpm: float = float(_vehicle_transmission.get("rpm_normalized")) if _vehicle_transmission != null else 0.16
	_last_rpm_value = rpm

	if speedometer_hud == null:
		return

	var drift_name := "GRIP"
	if drift_state == DriftState.DRIFTING:
		drift_name = "DRIFTING"
	elif drift_state == DriftState.RECOVERING:
		drift_name = "RECOVERING"

	var is_boosting := boost_timer > 0.0 or nitro_active
	var boost_ratio := clampf(boost_timer / maxf(drift_boost_duration, 0.01), 0.0, 1.0) if boost_timer > 0.0 else (1.0 if nitro_active else 0.0)
	speedometer_hud.update_telemetry(kph, gear, rpm, drift_name, is_boosting, boost_ratio, current_surface_name)
	if speedometer_hud.has_method("update_nitro_draft"):
		speedometer_hud.call("update_nitro_draft", nitro_fuel / MAX_NITRO_FUEL, draft_charge, nitro_active)


func _update_camera_label() -> void:
	var names := ["CAM  NORMAL", "CAM  DISTANT", "CAM  HOOD"]
	hud_camera.text = names[camera_mode]


func _on_vehicle_shift(upshift: bool) -> void:
	if has_node("/root/AudioManager"):
		AudioManager.play_shift(upshift)


func _update_camera(delta: float, speed_ratio: float) -> void:
	if _vehicle_camera != null:
		_vehicle_camera.call(
			"update",
			delta,
			speed_ratio,
			int(drift_state),
			current_slip_angle,
			current_lateral_speed,
			boost_timer > 0.0 or nitro_active
		)
		camera_heading = float(_vehicle_camera.get("camera_heading"))
		camera_orbit_yaw = float(_vehicle_camera.get("camera_orbit_yaw"))
		camera_orbit_pitch = float(_vehicle_camera.get("camera_orbit_pitch"))
		camera_distance_scale = float(_vehicle_camera.get("camera_distance_scale"))


func _respawn_on_track() -> void:
	var target_xf := spawn_transform
	if _world_surface_node != null and is_instance_valid(_world_surface_node) and _world_surface_node.has_method("get_nearest_respawn_transform"):
		target_xf = _world_surface_node.call("get_nearest_respawn_transform", global_position)
	global_transform = target_xf
	_locked_transform = target_xf
	velocity = Vector3.ZERO
	speed_ms = 0.0
	previous_forward_speed = 0.0
	current_yaw_rate = 0.0
	current_lateral_speed = 0.0
	current_slip_angle = 0.0
	drift_state = DriftState.GRIP
	grip_blend = 1.0
	camera_heading = global_rotation.y
	nitro_fuel = 100.0
	nitro_active = false
	draft_charge = 0.0
	_slingshot_armed = false
	_slingshot_target = null
	_airtime = 0.0
	_was_on_floor = true
	_near_miss_cooldowns.clear()
	if _vehicle_drift != null:
		_vehicle_drift.call("reset")
		_sync_drift_component()
	if _vehicle_camera != null:
		_vehicle_camera.call("reset")


func _reset_vehicle() -> void:
	get_tree().paused = false
	if pause_menu != null and pause_menu.is_paused_open():
		pause_menu.close_pause(false)
	global_transform = spawn_transform
	_locked_transform = spawn_transform
	velocity = Vector3.ZERO
	speed_ms = 0.0
	previous_forward_speed = 0.0
	steer_input = 0.0
	current_steer_angle = 0.0
	current_gear = 1
	_last_hud_gear = 1
	if _vehicle_transmission != null:
		_vehicle_transmission.call("reset")
	_last_rpm_value = 0.16
	_rev_rpm = 0.16
	current_yaw_rate = 0.0
	current_lateral_acceleration = 0.0
	current_lateral_speed = 0.0
	current_longitudinal_acceleration = 0.0
	current_slip_angle = 0.0
	drift_state = DriftState.GRIP
	drift_dir = 0.0
	drift_charge_time = 0.0
	drift_straight_timer = 0.0
	grip_blend = 1.0
	boost_timer = 0.0
	boost_amount = 0.0
	nitro_fuel = 100.0
	nitro_active = false
	draft_charge = 0.0
	_slingshot_armed = false
	_slingshot_target = null
	_airtime = 0.0
	_was_on_floor = true
	_near_miss_cooldowns.clear()
	if _vehicle_drift != null:
		_vehicle_drift.call("reset")
		_sync_drift_component()
	current_surface_name = "ASPHALT"
	wheel_spin = 0.0
	suspension_offset = 0.0
	suspension_velocity = 0.0
	camera_orbit_yaw = 0.0
	camera_orbit_pitch = 0.0
	camera_distance_scale = 1.0
	camera_heading = global_rotation.y
	if _vehicle_camera != null:
		_vehicle_camera.call("reset")
	visual_root.position.y = 0.0
	visual_root.rotation = Vector3(0.0, PI, 0.0)
	for i in wheel_nodes.size():
		wheel_nodes[i].rotation = wheel_rest_rotations[i]
	if _vfx != null:
		_vfx.clear_skid_marks()
	if speedometer_hud != null:
		speedometer_hud.reset_display()


func _update_draft_and_near_miss(delta: float, forward: Vector3, right: Vector3, horiz_speed: float) -> void:
	if not is_inside_tree():
		return
	var kph := horiz_speed * 3.6
	for key in _near_miss_cooldowns.keys():
		_near_miss_cooldowns[key] = float(_near_miss_cooldowns[key]) - delta
		if float(_near_miss_cooldowns[key]) <= 0.0:
			_near_miss_cooldowns.erase(key)

	var candidates: Array[Node] = []
	candidates.append_array(get_tree().get_nodes_in_group("traffic_cars"))
	candidates.append_array(get_tree().get_nodes_in_group("race_opponents"))

	var drafting_now := false
	for node in candidates:
		if node == self or not (node is Node3D) or not is_instance_valid(node):
			continue
		var target := node as Node3D
		var delta_pos := target.global_position - global_position
		delta_pos.y = 0.0
		var fwd_dist := forward.dot(delta_pos)
		var lat_dist := absf(right.dot(delta_pos))
		var target_fwd := -target.global_basis.z
		target_fwd.y = 0.0
		var same_dir := target_fwd.length_squared() > 0.01 and forward.dot(target_fwd.normalized()) > 0.65

		# Slipstream cone: 5-28m ahead, < 2.8m lateral, > 80 km/h
		if kph > 80.0 and same_dir and fwd_dist >= 5.0 and fwd_dist <= 28.0 and lat_dist < 2.8:
			drafting_now = true
			draft_charge = minf(1.0, draft_charge + delta * 0.62)
			_slingshot_target = target
			if draft_charge >= 0.45:
				_slingshot_armed = true

		# Near miss: close pass at > 90 km/h
		var tid := target.get_instance_id()
		if kph > 90.0 and absf(fwd_dist) < 4.2 and lat_dist > 1.4 and lat_dist < 3.4 and not _near_miss_cooldowns.has(tid):
			_near_miss_cooldowns[tid] = 2.6
			nitro_fuel = minf(100.0, nitro_fuel + 14.0)
			near_miss_triggered.emit(String(target.name))

	if not drafting_now:
		if _slingshot_armed and _slingshot_target != null and is_instance_valid(_slingshot_target):
			var overtake_delta := _slingshot_target.global_position - global_position
			overtake_delta.y = 0.0
			var fwd_after := forward.dot(overtake_delta)
			if fwd_after < -1.5 and overtake_delta.length() < 22.0:
				nitro_fuel = minf(100.0, nitro_fuel + 45.0)
				boost_timer = maxf(boost_timer, 0.55)
				boost_amount = maxf(boost_amount, 0.14)
				if has_node("/root/AudioManager"):
					AudioManager.play_slingshot_chime()
				slingshot_overtake.emit(String(_slingshot_target.name))
				_slingshot_armed = false
				_slingshot_target = null
				draft_charge = 0.0
				return
		draft_charge = move_toward(draft_charge, 0.0, delta * 0.35)
		if draft_charge < 0.1:
			_slingshot_armed = false
			_slingshot_target = null


func _on_pause_restart() -> void:
	if restart_triggered.get_connections().size() > 0:
		restart_triggered.emit()
	else:
		_reset_vehicle()


func _return_to_menu() -> void:
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if has_node("/root/AudioManager"):
		AudioManager.stop_vehicle_loops()
	if has_node("/root/LanManager") and LanManager.is_connected_session:
		LanManager.leave_session()
	GameManager.set_state(GameManager.GameState.MAIN_MENU)
	SceneManager.change_scene("res://scenes/menus/MainMenu.tscn")
