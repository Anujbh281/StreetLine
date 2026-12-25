extends CharacterBody3D
class_name RivalAI

## Lightweight path-following AI rival for solo VS Race & Drag modes.
## Smooth waypoint steering, speed cap, lateral lane offset, and safe obstacle recovery.

var display_name: String = "RIVAL AI"
var accent_color: Color = Color("#FB7185")
var path_points: PackedVector3Array = PackedVector3Array()
var is_closed_loop: bool = true
var max_speed_ms: float = 48.0
var acceleration_ms: float = 13.5
var lane_offset: float = 0.0
var is_locked: bool = true
var is_drag_mode: bool = false
var drag_finish_z: float = -300.0
var has_finished: bool = false

var _waypoint_index: int = 0
var _speed: float = 0.0
var _visual_root: Node3D
var _wheel_nodes: Array[Node3D] = []
var _wheel_spin: float = 0.0
var _name_label: Label3D
var _reaction_delay: float = 0.25


func _ready() -> void:
	floor_snap_length = 0.45
	motion_mode = CharacterBody3D.MOTION_MODE_GROUNDED
	_build_collision()
	_build_visual()
	# Spawn on the nearest forward route waypoint. Extended open-track runoffs
	# begin behind the start grid, so waypoint zero can otherwise face backward.
	if path_points.size() > 1:
		var best_d := INF
		for i in path_points.size():
			var d := Vector2(global_position.x, global_position.z).distance_squared_to(Vector2(path_points[i].x, path_points[i].z))
			if d < best_d:
				best_d = d
				_waypoint_index = i
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	_reaction_delay = rng.randf_range(0.14, 0.42)


func _build_collision() -> void:
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.82
	cap.height = 3.4
	col.shape = cap
	col.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	col.position = Vector3(0.0, 0.82, 0.0)
	add_child(col)


func _build_visual() -> void:
	_visual_root = Node3D.new()
	_visual_root.rotation.y = PI
	add_child(_visual_root)

	var model_idx := 1 % GameManager.VEHICLE_CATALOG.size()
	var path := String(GameManager.VEHICLE_CATALOG[model_idx]["path"])
	var packed := load(path) as PackedScene
	if packed != null:
		var inst := packed.instantiate() as Node3D
		_visual_root.add_child(inst)
		_collect_wheels(inst)
		_apply_accent_tint(inst)

	_name_label = Label3D.new()
	_name_label.text = display_name
	_name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_name_label.no_depth_test = true
	_name_label.font_size = 44
	_name_label.pixel_size = 0.008
	_name_label.modulate = accent_color
	_name_label.position = Vector3(0.0, 2.25, 0.0)
	add_child(_name_label)


func _collect_wheels(node: Node) -> void:
	if node is Node3D and String(node.name).begins_with("Wheel_"):
		_wheel_nodes.append(node as Node3D)
	for c in node.get_children():
		_collect_wheels(c)


func _apply_accent_tint(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null and not String(mi.name).begins_with("Wheel_"):
			var n_low := String(mi.name).to_lower()
			if n_low.contains("body") or n_low.contains("paint") or n_low.contains("chassis"):
				var mat := StandardMaterial3D.new()
				mat.albedo_color = accent_color
				mat.metallic = 0.55
				mat.roughness = 0.28
				mi.material_override = mat
	for c in node.get_children():
		_apply_accent_tint(c)


func set_display_info(label_text: String, col: Color) -> void:
	display_name = label_text
	accent_color = col
	if _name_label != null:
		_name_label.text = label_text
		_name_label.modulate = col


func _physics_process(delta: float) -> void:
	if is_locked or path_points.size() < 2:
		velocity = Vector3.ZERO
		return

	if _reaction_delay > 0.0:
		_reaction_delay -= delta
		return

	if has_finished:
		_speed = move_toward(_speed, 0.0, 14.0 * delta)
		var fwd_f := -global_basis.z
		velocity.x = fwd_f.x * _speed
		velocity.z = fwd_f.z * _speed
		velocity.y = -0.35 if is_on_floor() else velocity.y - 24.0 * delta
		move_and_slide()
		return

	if is_drag_mode:
		_speed = move_toward(_speed, max_speed_ms, acceleration_ms * delta)
		var fwd_d := -global_basis.z
		velocity.x = fwd_d.x * _speed
		velocity.z = fwd_d.z * _speed
		velocity.y = -0.35 if is_on_floor() else velocity.y - 24.0 * delta
		move_and_slide()
		_spin_wheels(delta)
		return

	var target := path_points[_waypoint_index]
	var next_pt := path_points[(_waypoint_index + 1) % path_points.size()]
	var seg_dir := (next_pt - target)
	seg_dir.y = 0.0
	if seg_dir.length_squared() > 0.01:
		var seg_r := seg_dir.normalized().cross(Vector3.UP).normalized()
		target += seg_r * lane_offset

	var to_target := Vector3(target.x - global_position.x, 0.0, target.z - global_position.z)
	if to_target.length() < 12.0:
		if is_closed_loop:
			_waypoint_index = (_waypoint_index + 1) % path_points.size()
		else:
			_waypoint_index = mini(_waypoint_index + 1, path_points.size() - 1)

	var desired_dir := to_target.normalized() if to_target.length_squared() > 0.01 else -global_basis.z
	var desired_yaw := atan2(-desired_dir.x, -desired_dir.z)
	var yaw_diff := wrapf(desired_yaw - global_rotation.y, -PI, PI)
	rotation.y += clampf(yaw_diff, -2.4 * delta, 2.4 * delta)

	# Slow slightly for sharp turns so the AI drives convincingly.
	var corner_factor := lerpf(1.0, 0.56, clampf(absf(yaw_diff) / 0.85, 0.0, 1.0))
	var target_speed := max_speed_ms * corner_factor
	_speed = move_toward(_speed, target_speed, acceleration_ms * delta)

	var fwd := -global_basis.z
	velocity.x = fwd.x * _speed
	velocity.z = fwd.z * _speed
	velocity.y = -0.35 if is_on_floor() else velocity.y - 24.0 * delta
	move_and_slide()
	_spin_wheels(delta)


func _spin_wheels(delta: float) -> void:
	_wheel_spin += _speed * delta / 0.36
	for w in _wheel_nodes:
		w.rotation.x = -_wheel_spin


func get_speed_ms() -> float:
	return _speed
