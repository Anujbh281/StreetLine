extends CharacterBody3D
class_name StreetlineVehicle

@export_file("*.gltf") var model_path := "res://CarsModel/corvette_stingray__low_poly_stylized/scene.gltf"
@export var model_scale := 1.0
@export var top_speed_kph := 210.0
@export var acceleration := 8.0
@export var braking := 12.5
@export var reverse_speed := 10.5
@export var steering_lock_degrees := 29.0
@export var grip := 11.8
@export var vehicle_mass_kg := 1600.0
@export var handbrake_grip := 0.48
@export var wheel_radius := 0.36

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
var handbrake_blend := 0.0
var suspension_offset := 0.0
var suspension_velocity := 0.0
var camera_heading := 0.0
var camera_orbit_yaw := 0.0
var camera_orbit_pitch := 0.0
var camera_distance_scale := 1.0
var smoke_emitters: Array[GPUParticles3D] = []
var hud_speed: Label
var hud_gear: Label
var hud_camera: Label
var hud_handbrake: Label
var rpm_bar: ProgressBar
var speed_bar: ProgressBar
var pause_panel: PanelContainer
var chase_camera: Camera3D
var camera_pivot: Node3D
var visual_root: Node3D
var body_mesh: Node3D

func _ready() -> void:
	floor_snap_length = 0.45
	floor_max_angle = deg_to_rad(48.0)
	safe_margin = 0.02
	motion_mode = CharacterBody3D.MOTION_MODE_GROUNDED
	spawn_transform = global_transform
	_apply_vehicle_profile()
	_build_collision()
	_build_vehicle_model()
	_build_camera_rig()
	_build_tire_smoke()
	_build_hud()
	_update_camera_label()
	if has_node("/root/InputManager"):
		var input_manager = get_node("/root/InputManager")
		if input_manager.has_signal("pause_requested"):
			input_manager.pause_requested.connect(_toggle_pause)
	_update_camera(1.0 / 60.0, 0.0)

func set_spawn_transform() -> void:
	spawn_transform = global_transform

func _apply_vehicle_profile() -> void:
	for profile in GameManager.VEHICLE_CATALOG:
		if model_path != String(profile["path"]):
			continue
		top_speed_kph = float(profile["top_speed"])
		acceleration = float(profile["acceleration"])
		braking = float(profile["braking"])
		reverse_speed = float(profile["reverse"])
		steering_lock_degrees = float(profile["steering"])
		grip = float(profile["grip"])
		vehicle_mass_kg = float(profile["mass"])
		return

func _build_collision() -> void:
	var collision := CollisionShape3D.new()
	collision.name = "VehicleCollision"
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.58, 0.92, 3.5)
	collision.shape = shape
	collision.position.y = 0.46
	add_child(collision)

func _build_vehicle_model() -> void:
	visual_root = Node3D.new()
	visual_root.name = "VehicleVisual"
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
	_find_wheels(body_mesh)

func _find_wheels(node: Node) -> void:
	if node is Node3D and String(node.name).begins_with("Wheel_"):
		var wheel := node as Node3D
		wheel_nodes.append(wheel)
		wheel_rest_rotations.append(wheel.rotation)
	for child in node.get_children():
		_find_wheels(child)

func _build_camera_rig() -> void:
	camera_pivot = Node3D.new()
	camera_pivot.name = "CameraPivot"
	camera_pivot.position.y = 1.15
	add_child(camera_pivot)
	chase_camera = Camera3D.new()
	chase_camera.name = "RacingCamera"
	chase_camera.current = true
	chase_camera.fov = 72.0
	camera_pivot.add_child(chase_camera)

func _build_tire_smoke() -> void:
	var smoke_image := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var radial_distance := Vector2(x - 31.5, y - 31.5).length() / 31.5
			var alpha := pow(clampf(1.0 - radial_distance, 0.0, 1.0), 1.7) * 0.72
			smoke_image.set_pixel(x, y, Color(1.0, 1.0, 1.0, alpha))
	var smoke_texture := ImageTexture.create_from_image(smoke_image)
	var draw_mesh := QuadMesh.new()
	draw_mesh.size = Vector2(1.0, 1.0)
	var smoke_material := StandardMaterial3D.new()
	smoke_material.albedo_color = Color(0.78, 0.81, 0.83, 0.55)
	smoke_material.albedo_texture = smoke_texture
	smoke_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smoke_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smoke_material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	smoke_material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	draw_mesh.material = smoke_material
	for side in [-0.58, 0.58]:
		var smoke := GPUParticles3D.new()
		smoke.name = "RearTireSmoke"
		smoke.position = Vector3(side, 0.18, 1.0)
		smoke.amount = 28
		smoke.lifetime = 1.1
		smoke.explosiveness = 0.0
		smoke.emitting = false
		smoke.draw_pass_1 = draw_mesh
		var particles := ParticleProcessMaterial.new()
		particles.direction = Vector3(0.0, 1.0, 0.0)
		particles.spread = 30.0
		particles.initial_velocity_min = 0.45
		particles.initial_velocity_max = 1.5
		particles.gravity = Vector3(0.0, 0.8, 0.0)
		particles.scale_min = 0.42
		particles.scale_max = 0.78
		particles.damping_min = 0.2
		particles.damping_max = 0.65
		smoke.process_material = particles
		add_child(smoke)
		smoke_emitters.append(smoke)

func _update_tire_smoke(slip_angle: float, handbrake: bool, forward_speed: float) -> void:
	var intensity := clampf((absf(slip_angle) - 0.12) / 0.20, 0.0, 1.0)
	if handbrake and absf(forward_speed) > 4.0:
		intensity = maxf(intensity, 0.72)
	for emitter in smoke_emitters:
		emitter.emitting = intensity > 0.03 and absf(forward_speed) > 3.0

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	layer.name = "RacingHUD"
	add_child(layer)
	var card := PanelContainer.new()
	card.position = Vector2(24, 22)
	card.custom_minimum_size = Vector2(235, 142)
	card.add_theme_stylebox_override("panel", _panel_style())
	layer.add_child(card)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 4)
	card.add_child(stack)
	var speed_row := HBoxContainer.new()
	stack.add_child(speed_row)
	var speed_value := Label.new()
	speed_value.name = "SpeedValue"
	speed_value.text = "0"
	speed_value.add_theme_font_size_override("font_size", 32)
	speed_value.add_theme_color_override("font_color", Color(0.95, 0.98, 1.0))
	speed_row.add_child(speed_value)
	hud_speed = speed_value
	var units := Label.new()
	units.text = "  KM/H"
	units.add_theme_font_size_override("font_size", 13)
	units.add_theme_color_override("font_color", Color(0.55, 0.72, 0.82))
	speed_row.add_child(units)
	speed_bar = ProgressBar.new()
	speed_bar.show_percentage = false
	speed_bar.custom_minimum_size = Vector2(185, 8)
	speed_bar.max_value = top_speed_kph
	stack.add_child(speed_bar)
	var gear_row := HBoxContainer.new()
	stack.add_child(gear_row)
	var gear_label := Label.new()
	gear_label.text = "GEAR"
	gear_label.add_theme_font_size_override("font_size", 12)
	gear_label.add_theme_color_override("font_color", Color(0.55, 0.72, 0.82))
	gear_row.add_child(gear_label)
	hud_gear = Label.new()
	hud_gear.text = "1"
	hud_gear.add_theme_font_size_override("font_size", 18)
	gear_row.add_child(hud_gear)
	var rpm_label := Label.new()
	rpm_label.text = "ENGINE RPM"
	rpm_label.add_theme_font_size_override("font_size", 10)
	rpm_label.add_theme_color_override("font_color", Color(0.55, 0.72, 0.82))
	stack.add_child(rpm_label)
	rpm_bar = ProgressBar.new()
	rpm_bar.show_percentage = false
	rpm_bar.custom_minimum_size = Vector2(185, 10)
	rpm_bar.max_value = 1.0
	rpm_bar.value = 0.12
	stack.add_child(rpm_bar)
	var bottom := HBoxContainer.new()
	bottom.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	bottom.position = Vector2(24, -46)
	layer.add_child(bottom)
	hud_handbrake = Label.new()
	hud_handbrake.text = "HANDBRAKE  OFF"
	hud_handbrake.add_theme_font_size_override("font_size", 12)
	hud_handbrake.add_theme_color_override("font_color", Color(0.72, 0.79, 0.82))
	bottom.add_child(hud_handbrake)
	hud_camera = Label.new()
	hud_camera.text = "CAM  CHASE"
	hud_camera.add_theme_font_size_override("font_size", 12)
	hud_camera.add_theme_color_override("font_color", Color(0.55, 0.72, 0.82))
	hud_camera.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	hud_camera.position = Vector2(-155, -46)
	layer.add_child(hud_camera)
	_build_pause_menu(layer)

func _panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.035, 0.055, 0.07, 0.9)
	style.border_color = Color(0.12, 0.28, 0.34, 0.9)
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 10
	style.content_margin_bottom = 10
	return style

func _build_pause_menu(layer: CanvasLayer) -> void:
	var center := CenterContainer.new()
	center.name = "PauseOverlay"
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(center)
	pause_panel = PanelContainer.new()
	pause_panel.custom_minimum_size = Vector2(290, 230)
	pause_panel.process_mode = Node.PROCESS_MODE_ALWAYS
	pause_panel.add_theme_stylebox_override("panel", _panel_style())
	center.add_child(pause_panel)
	var stack := VBoxContainer.new()
	stack.process_mode = Node.PROCESS_MODE_ALWAYS
	stack.add_theme_constant_override("separation", 10)
	pause_panel.add_child(stack)
	var title := Label.new()
	title.text = "PAUSED"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 24)
	stack.add_child(title)
	_add_menu_button(stack, "Resume", _resume)
	_add_menu_button(stack, "Restart", _reset_vehicle)
	_add_menu_button(stack, "Quit", _quit_game)
	pause_panel.visible = false
	center.process_mode = Node.PROCESS_MODE_ALWAYS

func _add_menu_button(parent: VBoxContainer, text_value: String, callback: Callable) -> void:
	var button := Button.new()
	button.text = text_value
	button.process_mode = Node.PROCESS_MODE_ALWAYS
	button.custom_minimum_size = Vector2(250, 38)
	button.pressed.connect(callback)
	parent.add_child(button)

func _input(event: InputEvent) -> void:
	if camera_mode == 2:
		return
	if event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_RIGHT) != 0:
		camera_orbit_yaw = wrapf(camera_orbit_yaw - event.relative.x * 0.004, -PI, PI)
		camera_orbit_pitch = clampf(camera_orbit_pitch + event.relative.y * 0.003, -0.28, 0.5)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			camera_distance_scale = clampf(camera_distance_scale - 0.08, 0.72, 1.55)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			camera_distance_scale = clampf(camera_distance_scale + 0.08, 0.72, 1.55)

func _process(delta: float) -> void:
	_update_camera(delta, current_speed_ratio)

func _physics_process(delta: float) -> void:
	if Input.is_action_just_pressed("reset_vehicle"):
		_reset_vehicle()
	if Input.is_action_just_pressed("change_camera"):
		camera_mode = (camera_mode + 1) % 3
		_update_camera_label()

	var requested_steering := Input.get_axis("steer_left", "steer_right")
	steer_input = move_toward(steer_input, requested_steering, 4.5 * delta)
	var forward := -global_basis.z
	var right := global_basis.x
	var forward_speed := velocity.dot(forward)
	var lateral_speed := velocity.dot(right)
	var throttle := Input.get_action_strength("accelerate")
	var brake_input := Input.get_action_strength("brake")
	var handbrake := Input.is_action_pressed("handbrake")

	if brake_input > 0.0:
		if forward_speed > 0.7:
			forward_speed = move_toward(forward_speed, 0.0, braking * brake_input * delta)
		else:
			forward_speed = move_toward(forward_speed, -reverse_speed, acceleration * 0.62 * brake_input * delta)
	elif throttle > 0.0:
		if forward_speed < -0.7:
			forward_speed = move_toward(forward_speed, 0.0, braking * 0.7 * delta)
		else:
			forward_speed = move_toward(forward_speed, top_speed_kph / 3.6, acceleration * throttle * delta)
	else:
		var rolling_drag := 1.4 + absf(forward_speed) * 0.035
		forward_speed = move_toward(forward_speed, 0.0, rolling_drag * delta)

	var speed_ratio := clampf(absf(forward_speed) / maxf(top_speed_kph / 3.6, 1.0), 0.0, 1.0)
	current_speed_ratio = speed_ratio
	var longitudinal_acceleration := (forward_speed - previous_forward_speed) / maxf(delta, 0.001)
	current_longitudinal_acceleration = longitudinal_acceleration
	previous_forward_speed = forward_speed
	var steering_speed_factor := 1.0 / (1.0 + pow(absf(forward_speed) / 14.0, 2.0))
	current_steer_angle = deg_to_rad(steering_lock_degrees) * steer_input * steering_speed_factor

	# Bicycle model: wheel angle, wheelbase and signed road speed determine yaw.
	# Steering is speed-sensitive to keep high-speed corrections controllable.
	handbrake_blend = move_toward(handbrake_blend, 1.0 if handbrake else 0.0, 4.0 * delta)
	var mass_kg := vehicle_mass_kg
	var front_axle := 1.2
	var rear_axle := 1.5
	var speed_for_tires := maxf(absf(forward_speed), 2.5)
	var steer_for_motion := current_steer_angle * (1.0 if forward_speed >= 0.0 else -1.0)
	var front_slip_angle := steer_for_motion - atan2(lateral_speed - current_yaw_rate * front_axle, speed_for_tires)
	var rear_slip_angle := -atan2(lateral_speed + current_yaw_rate * rear_axle, speed_for_tires)
	var front_load_fraction := clampf(0.54 - longitudinal_acceleration * 0.012, 0.42, 0.64)
	var front_mu := clampf(grip / 9.81, 0.92, 1.20)
	var rear_mu := clampf(grip * 1.02 / 9.81, 0.90, 1.25)
	rear_mu = lerpf(rear_mu, handbrake_grip, handbrake_blend)
	var front_limit := front_mu * mass_kg * 9.81 * front_load_fraction
	var rear_limit := rear_mu * mass_kg * 9.81 * (1.0 - front_load_fraction)
	var front_force := front_limit * tanh(front_slip_angle * 82000.0 / front_limit)
	var rear_force := rear_limit * tanh(rear_slip_angle * 92000.0 / rear_limit)
	current_lateral_acceleration = (front_force + rear_force) / mass_kg
	lateral_speed += (current_lateral_acceleration + current_yaw_rate * forward_speed) * delta
	current_lateral_speed = lateral_speed
	var yaw_inertia := mass_kg * 1.72
	var yaw_acceleration := (-front_force * front_axle + rear_force * rear_axle) / yaw_inertia
	current_yaw_rate += yaw_acceleration * delta
	# Limit sustainable yaw to the lateral acceleration available from both axles.
	var yaw_grip_limit := (front_limit + rear_limit) / (mass_kg * speed_for_tires)
	current_yaw_rate = clampf(current_yaw_rate, -yaw_grip_limit, yaw_grip_limit)
	if absf(forward_speed) < 0.7:
		current_yaw_rate = move_toward(current_yaw_rate, 0.0, 2.5 * delta)
	rotate_y(current_yaw_rate * delta)
	if handbrake:
		forward_speed = move_toward(forward_speed, 0.0, 2.2 * delta)
	_update_tire_smoke(atan2(lateral_speed, maxf(absf(forward_speed), 1.0)), handbrake, forward_speed)

	var pitch_target := clampf(-longitudinal_acceleration * 0.0022, -0.035, 0.045)
	var roll_target := clampf(current_lateral_acceleration * 0.006, -0.065, 0.065)
	var suspension_target := clampf(-absf(current_lateral_acceleration) * 0.0015 - maxf(longitudinal_acceleration, 0.0) * 0.001 + maxf(-longitudinal_acceleration, 0.0) * 0.001, -0.045, 0.025)
	var suspension_acceleration := (suspension_target - suspension_offset) * 42.0 - suspension_velocity * 9.0
	suspension_velocity += suspension_acceleration * delta
	suspension_offset += suspension_velocity * delta
	var visual_blend := 1.0 - exp(-6.0 * delta)
	visual_root.position.y = suspension_offset
	visual_root.rotation.x = lerpf(visual_root.rotation.x, pitch_target, visual_blend)
	visual_root.rotation.z = lerpf(visual_root.rotation.z, roll_target, visual_blend)

	forward = -global_basis.z
	right = global_basis.x
	velocity.x = forward.x * forward_speed + right.x * lateral_speed
	velocity.z = forward.z * forward_speed + right.z * lateral_speed
	if not is_on_floor():
		velocity.y -= 24.0 * delta
	else:
		velocity.y = 0.0
	var incoming_velocity := velocity
	move_and_slide()
	if get_slide_collision_count() > 0:
		for collision_index in get_slide_collision_count():
			var collision := get_slide_collision(collision_index)
			var impact_speed := maxf(0.0, -incoming_velocity.dot(collision.get_normal()))
			if impact_speed > 3.0:
				# Small controlled rebound avoids the harsh full stop at a wall.
				velocity += collision.get_normal() * minf(impact_speed * 0.12, 2.0)
				break
	_animate_wheels(delta)
	_update_hud(forward_speed, handbrake)

func _animate_wheels(delta: float) -> void:
	speed_ms = velocity.dot(-global_basis.z)
	wheel_spin += speed_ms * delta / maxf(wheel_radius, 0.15)
	for i in wheel_nodes.size():
		var wheel := wheel_nodes[i]
		var is_front := String(wheel.name).begins_with("Wheel_F")
		var steer := current_steer_angle if is_front else 0.0
		# The imported car faces the opposite local Z direction, so reverse spin sign.
		wheel.rotation = wheel_rest_rotations[i] + Vector3(-wheel_spin, steer, 0.0)

func _update_hud(forward_speed: float, handbrake: bool) -> void:
	var kph := roundi(absf(forward_speed) * 3.6)
	hud_speed.text = str(kph)
	speed_bar.value = minf(kph, top_speed_kph)
	var gear := "R" if forward_speed < -0.5 else str(clampi(int(ceilf(absf(forward_speed) / 9.5)), 1, 6))
	hud_gear.text = gear
	current_gear = 0 if gear == "R" else int(gear)
	var rpm := 0.0
	if gear == "R":
		rpm = clampf(absf(forward_speed) / maxf(reverse_speed, 1.0), 0.0, 1.0)
	else:
		var gear_speed := fposmod(absf(forward_speed), 9.5) / 9.5
		rpm = clampf(0.12 + gear_speed * 0.82, 0.12, 1.0)
	rpm_bar.value = rpm
	hud_handbrake.text = "HANDBRAKE  ON" if handbrake else "HANDBRAKE  OFF"
	hud_handbrake.add_theme_color_override("font_color", Color(1.0, 0.52, 0.24) if handbrake else Color(0.72, 0.79, 0.82))

func _update_camera_label() -> void:
	var names := ["CAM  NORMAL", "CAM  DISTANT", "CAM  HOOD"]
	hud_camera.text = names[camera_mode]

func _update_camera(delta: float, speed_ratio: float) -> void:
	var local_offset: Vector3
	if camera_mode == 1:
		local_offset = Vector3(0.0, 4.6 + speed_ratio * 0.4, 13.5 + speed_ratio * 2.0)
	elif camera_mode == 2:
		local_offset = Vector3(0.0, 1.42, -0.92)
	else:
		local_offset = Vector3(0.0, 2.25 + speed_ratio * 0.35, 6.3 + speed_ratio * 1.4)

	var forward := -global_basis.z
	var right := global_basis.x
	var anchor := global_position + Vector3.UP * 1.35
	var target_position: Vector3
	if camera_mode == 2:
		target_position = global_transform * local_offset
	else:
		var desired_heading := global_rotation.y + camera_orbit_yaw - clampf(current_yaw_rate * 0.10, -0.22, 0.22)
		camera_heading = lerp_angle(camera_heading, desired_heading, 1.0 - exp(-2.1 * maxf(delta, 0.001)))
		var camera_basis := Basis(Vector3.UP, camera_heading)
		local_offset.z *= camera_distance_scale
		local_offset.y += camera_orbit_pitch
		local_offset.x = clampf(-current_lateral_acceleration * 0.025, -0.35, 0.35)
		target_position = global_position + camera_basis * local_offset
		target_position -= forward * clampf(longitudinal_acceleration_for_camera() * 0.018, -0.35, 0.35)
		var query := PhysicsRayQueryParameters3D.create(anchor, target_position)
		query.exclude = [get_rid()]
		query.collision_mask = 1
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty():
			target_position = hit.position + hit.normal * 0.45

	var look_distance := 3.0 + speed_ratio * 5.5
	var look_point := global_position + forward * look_distance + right * clampf(velocity.dot(right) * 0.18, -1.2, 1.2) + Vector3.UP * 0.9
	var desired_basis := Basis.looking_at(look_point - target_position, Vector3.UP)
	var position_blend := 1.0 - exp(-2.0 * maxf(delta, 0.001))
	var orientation_blend := 1.0 - exp(-2.8 * maxf(delta, 0.001))
	var camera_position := chase_camera.global_position.lerp(target_position, position_blend)
	var orientation := chase_camera.global_basis.slerp(desired_basis, orientation_blend)
	chase_camera.global_transform = Transform3D(orientation, camera_position)
	chase_camera.fov = lerpf(chase_camera.fov, 68.0 + speed_ratio * 5.0, 1.0 - exp(-2.0 * maxf(delta, 0.001)))

func longitudinal_acceleration_for_camera() -> float:
	return current_longitudinal_acceleration

func _toggle_pause() -> void:
	get_tree().paused = not get_tree().paused
	pause_panel.visible = get_tree().paused

func _resume() -> void:
	get_tree().paused = false
	pause_panel.visible = false

func _reset_vehicle() -> void:
	get_tree().paused = false
	pause_panel.visible = false
	global_transform = spawn_transform
	velocity = Vector3.ZERO
	speed_ms = 0.0
	previous_forward_speed = 0.0
	wheel_spin = 0.0
	current_gear = 1
	current_yaw_rate = 0.0
	current_lateral_acceleration = 0.0
	current_lateral_speed = 0.0
	current_longitudinal_acceleration = 0.0
	handbrake_blend = 0.0
	suspension_offset = 0.0
	suspension_velocity = 0.0
	camera_orbit_yaw = 0.0
	camera_orbit_pitch = 0.0
	camera_distance_scale = 1.0
	visual_root.position.y = 0.0
	visual_root.rotation = Vector3(0.0, PI, 0.0)
	for i in wheel_nodes.size():
		wheel_nodes[i].rotation = wheel_rest_rotations[i]

func _quit_game() -> void:
	get_tree().quit()

