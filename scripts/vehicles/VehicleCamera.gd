class_name VehicleCamera
extends Node3D

var chase_camera: Camera3D
var camera_pivot: Node3D
var camera_mode: int = 0
var camera_heading: float = 0.0
var camera_orbit_yaw: float = 0.0
var camera_orbit_pitch: float = 0.0
var camera_distance_scale: float = 1.0
var _shake_strength: float = 0.0

var _vehicle: CharacterBody3D


func setup(vehicle: CharacterBody3D) -> void:
	_vehicle = vehicle
	camera_pivot = Node3D.new()
	camera_pivot.name = "CameraPivot"
	camera_pivot.position.y = 1.25
	vehicle.add_child(camera_pivot)
	chase_camera = Camera3D.new()
	chase_camera.name = "RacingCamera"
	chase_camera.current = true
	chase_camera.fov = 68.0
	chase_camera.far = 600.0
	camera_pivot.add_child(chase_camera)
	camera_heading = vehicle.global_rotation.y


func set_mode(next_mode: int) -> void:
	camera_mode = posmod(next_mode, 3)


func cycle_mode() -> int:
	camera_mode = (camera_mode + 1) % 3
	return camera_mode


func handle_input(event: InputEvent) -> void:
	if camera_mode == 2:
		return
	if event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_RIGHT) != 0:
		camera_orbit_yaw = wrapf(camera_orbit_yaw - event.relative.x * 0.004, -PI, PI)
		camera_orbit_pitch = clampf(camera_orbit_pitch + event.relative.y * 0.003, -0.22, 0.50)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			camera_distance_scale = clampf(camera_distance_scale - 0.08, 0.75, 1.50)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			camera_distance_scale = clampf(camera_distance_scale + 0.08, 0.75, 1.50)


func reset() -> void:
	camera_orbit_yaw = 0.0
	camera_orbit_pitch = 0.0
	camera_distance_scale = 1.0
	if _vehicle != null:
		camera_heading = _vehicle.global_rotation.y


func update(delta: float, speed_ratio: float, drift_state_index: int, slip_angle: float, lateral_speed: float, boost_active: bool) -> void:
	if _vehicle == null or chase_camera == null:
		return

	var local_offset: Vector3
	if camera_mode == 1:
		local_offset = Vector3(0.0, 4.4 + speed_ratio * 0.35, 11.8 + speed_ratio * 1.4)
	elif camera_mode == 2:
		local_offset = Vector3(0.0, 1.42, -0.92)
	else:
		local_offset = Vector3(0.0, 2.35 + speed_ratio * 0.28, 6.2 + speed_ratio * 1.0)

	var forward := -_vehicle.global_basis.z
	var right := _vehicle.global_basis.x
	var anchor := _vehicle.global_position + Vector3.UP * 1.35
	var target_position: Vector3

	if camera_mode == 2:
		target_position = _vehicle.global_transform * local_offset
	else:
		var drift_yaw_lag := clampf(slip_angle * 0.42, -0.32, 0.32)
		var desired_heading := _vehicle.global_rotation.y + camera_orbit_yaw - drift_yaw_lag
		var heading_rate := 5.8 if drift_state_index == 1 else 8.2
		camera_heading = lerp_angle(camera_heading, desired_heading, 1.0 - exp(-heading_rate * maxf(delta, 0.001)))
		var camera_basis := Basis(Vector3.UP, camera_heading)
		local_offset.z *= camera_distance_scale
		local_offset.y += camera_orbit_pitch
		target_position = _vehicle.global_position + camera_basis * local_offset
		var query := PhysicsRayQueryParameters3D.create(anchor, target_position)
		query.exclude = [_vehicle.get_rid()]
		query.collision_mask = 1
		var hit := _vehicle.get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty():
			target_position = hit.position + hit.normal * 0.45

	var look_distance := 4.0 + speed_ratio * 6.5
	var look_point := _vehicle.global_position + forward * look_distance + right * clampf(lateral_speed * 0.14, -1.5, 1.5) + Vector3.UP * 0.95
	var desired_basis := Basis.looking_at(look_point - target_position, Vector3.UP)
	var pos_rate := 10.5 if camera_mode != 2 else 28.0
	var rot_rate := 11.0 if camera_mode != 2 else 28.0
	var camera_position := chase_camera.global_position.lerp(target_position, 1.0 - exp(-pos_rate * maxf(delta, 0.001)))
	var orientation := chase_camera.global_basis.slerp(desired_basis, 1.0 - exp(-rot_rate * maxf(delta, 0.001)))
	var target_shake := 0.032 if boost_active else 0.0
	_shake_strength = maxf(target_shake, lerpf(_shake_strength, 0.0, 1.0 - exp(-10.0 * maxf(delta, 0.001))))
	if _shake_strength > 0.001:
		var t_ms := float(Time.get_ticks_msec()) * 0.045
		camera_position += right * (sin(t_ms * 1.7) * _shake_strength) + Vector3.UP * (cos(t_ms * 2.3) * _shake_strength * 0.7)
	chase_camera.global_transform = Transform3D(orientation, camera_position)

	var target_fov := 68.0 + clampf(speed_ratio, 0.0, 1.0) * 10.0 + (4.5 if boost_active else 0.0)
	chase_camera.fov = lerpf(chase_camera.fov, clampf(target_fov, 66.0, 84.0), 1.0 - exp(-6.0 * maxf(delta, 0.001)))


func add_shake(amount: float) -> void:
	_shake_strength = maxf(_shake_strength, clampf(amount, 0.0, 0.25))
