extends CharacterBody3D
class_name TrafficCar

## Lightweight NPC traffic vehicle that imports real GLTF models from npcCars/,
## auto-normalizes scale and ground contact (y = 0.0), cruises smoothly along
## highway/canyon lanes, and prevents lane pileups while always leaving a passable gap.

const NPC_MODELS := [
	{
		"id": "fiat_fremont",
		"path": "res://npcCars/2015_fiat_fremont/scene.gltf",
		"target_length": 4.75,
		"cruise_kmh": 92.0,
		"yaw_offset_deg": 0.0,
	},
	{
		"id": "rv_cruiser",
		"path": "res://npcCars/rv_prop_fbx/scene.gltf",
		"target_length": 6.1,
		"cruise_kmh": 76.0,
		"yaw_offset_deg": 0.0,
	},
	{
		"id": "fire_truck",
		"path": "res://npcCars/fire_truck_fbx/scene.gltf",
		"target_length": 6.8,
		"cruise_kmh": 80.0,
		"yaw_offset_deg": 180.0,
	},
]

@export var model_index: int = 0
@export var cruise_speed_kmh: float = 86.0
@export var lane_offset: float = 4.6

var path_points: PackedVector3Array = PackedVector3Array()
var is_closed_loop: bool = false
var is_locked: bool = false

var _waypoint_index: int = 0
var _current_speed: float = 0.0
var _visual_root: Node3D
var _car_dimensions: Vector3 = Vector3(2.1, 1.8, 4.8)
var _bump_cooldown: float = 0.0


func _ready() -> void:
	add_to_group("traffic_cars")
	floor_snap_length = 0.45
	motion_mode = CharacterBody3D.MOTION_MODE_GROUNDED
	_build_visual_and_bounds()
	_build_collision()

	if path_points.size() > 1:
		var best_d := INF
		for i in path_points.size():
			var d := Vector2(global_position.x, global_position.z).distance_squared_to(
				Vector2(path_points[i].x, path_points[i].z)
			)
			if d < best_d:
				best_d = d
				_waypoint_index = i
	_current_speed = cruise_speed_kmh / 3.6


func configure(
	p_model_index: int,
	p_path_points: PackedVector3Array,
	p_is_closed_loop: bool,
	p_lane_offset: float,
	p_start_wp: int,
	p_cruise_kmh: float = -1.0
) -> void:
	model_index = posmod(p_model_index, NPC_MODELS.size())
	path_points = p_path_points
	is_closed_loop = p_is_closed_loop
	lane_offset = p_lane_offset
	_waypoint_index = clampi(p_start_wp, 0, maxi(0, p_path_points.size() - 1))
	var spec: Dictionary = NPC_MODELS[model_index]
	cruise_speed_kmh = p_cruise_kmh if p_cruise_kmh > 0.0 else float(spec["cruise_kmh"])


func _build_visual_and_bounds() -> void:
	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	var spec: Dictionary = NPC_MODELS[posmod(model_index, NPC_MODELS.size())]
	var model_path := String(spec["path"])
	var target_len := float(spec["target_length"])
	var packed := load(model_path) as PackedScene
	if packed == null:
		_build_fallback_box()
		return

	var model_inst := packed.instantiate() as Node3D
	if model_inst == null:
		_build_fallback_box()
		return

	var holder := Node3D.new()
	holder.name = "NormalizedModel"
	_visual_root.add_child(holder)
	holder.add_child(model_inst)

	_sanitize_materials(model_inst)

	var raw_aabb := _compute_hierarchy_aabb(holder, model_inst)
	if raw_aabb.size.x > raw_aabb.size.z * 1.15:
		model_inst.rotation.y = PI * 0.5
	var yaw_off := deg_to_rad(float(spec.get("yaw_offset_deg", 0.0)))
	if absf(yaw_off) > 0.001:
		model_inst.rotation.y += yaw_off
	raw_aabb = _compute_hierarchy_aabb(holder, model_inst)

	var length_z := maxf(raw_aabb.size.z, 0.001)
	var norm_scale := target_len / length_z
	model_inst.scale = Vector3.ONE * norm_scale

	# Recompute after rotation + scale so bottom sits flush on y = 0.0
	var scaled_aabb := _compute_hierarchy_aabb(holder, model_inst)
	var center_x := scaled_aabb.position.x + scaled_aabb.size.x * 0.5
	var center_z := scaled_aabb.position.z + scaled_aabb.size.z * 0.5
	model_inst.position = Vector3(-center_x, -scaled_aabb.position.y, -center_z)

	_car_dimensions = Vector3(
		clampf(scaled_aabb.size.x, 1.8, 2.9),
		clampf(scaled_aabb.size.y, 1.4, 3.4),
		clampf(scaled_aabb.size.z, 3.8, 7.2)
	)


func _build_fallback_box() -> void:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(2.0, 1.5, 4.5)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#64748B")
	mat.roughness = 0.5
	box.material = mat
	mi.mesh = box
	mi.position.y = 0.75
	_visual_root.add_child(mi)
	_car_dimensions = box.size


func _build_collision() -> void:
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(_car_dimensions.x * 0.92, _car_dimensions.y * 0.85, _car_dimensions.z * 0.94)
	col.shape = box
	col.position = Vector3(0.0, box.size.y * 0.5 + 0.05, 0.0)
	add_child(col)


func _sanitize_materials(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for s in mi.mesh.get_surface_count():
				if mi.get_active_material(s) == null:
					var fallback := StandardMaterial3D.new()
					fallback.albedo_color = Color("#94A3B8")
					fallback.roughness = 0.55
					mi.set_surface_override_material(s, fallback)
	for c in node.get_children():
		_sanitize_materials(c)


func _compute_hierarchy_aabb(root_space: Node3D, node: Node3D) -> AABB:
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(node, meshes)
	var combined := AABB()
	var has_any := false
	for mi in meshes:
		if mi.mesh == null:
			continue
		var rel_xform := _get_relative_transform(root_space, mi)
		var world_aabb := _transform_aabb(rel_xform, mi.mesh.get_aabb())
		if not has_any:
			combined = world_aabb
			has_any = true
		else:
			combined = combined.merge(world_aabb)
	return combined if has_any else AABB(Vector3(-1.0, 0.0, -2.2), Vector3(2.0, 1.6, 4.4))


func _get_relative_transform(ancestor: Node3D, desc: Node3D) -> Transform3D:
	var xform := Transform3D.IDENTITY
	var curr: Node = desc
	while curr != null and curr != ancestor:
		if curr is Node3D:
			xform = (curr as Node3D).transform * xform
		curr = curr.get_parent()
	return xform


func _collect_meshes(n: Node, out: Array[MeshInstance3D]) -> void:
	if n is MeshInstance3D:
		out.append(n as MeshInstance3D)
	for c in n.get_children():
		_collect_meshes(c, out)


func _transform_aabb(xform: Transform3D, aabb: AABB) -> AABB:
	var corners := [
		Vector3(aabb.position.x, aabb.position.y, aabb.position.z),
		Vector3(aabb.end.x, aabb.position.y, aabb.position.z),
		Vector3(aabb.position.x, aabb.end.y, aabb.position.z),
		Vector3(aabb.position.x, aabb.position.y, aabb.end.z),
		Vector3(aabb.end.x, aabb.end.y, aabb.position.z),
		Vector3(aabb.end.x, aabb.position.y, aabb.end.z),
		Vector3(aabb.position.x, aabb.end.y, aabb.end.z),
		Vector3(aabb.end.x, aabb.end.y, aabb.end.z),
	]
	var res := AABB(xform * corners[0], Vector3.ZERO)
	for i in range(1, 8):
		res = res.expand(xform * corners[i])
	return res


func _physics_process(delta: float) -> void:
	if is_locked or path_points.size() < 2:
		velocity = Vector3.ZERO
		return

	if _bump_cooldown > 0.0:
		_bump_cooldown = maxf(0.0, _bump_cooldown - delta)

	var wp_pos := path_points[_waypoint_index]
	var next_idx := (_waypoint_index + 1) % path_points.size() if is_closed_loop else mini(_waypoint_index + 1, path_points.size() - 1)
	var seg_dir := path_points[next_idx] - wp_pos
	seg_dir.y = 0.0
	if seg_dir.length_squared() < 0.01:
		seg_dir = -global_basis.z
	seg_dir = seg_dir.normalized()
	var right_vec := seg_dir.cross(Vector3.UP).normalized()
	var target_pos := wp_pos + right_vec * lane_offset

	var to_target := target_pos - global_position
	to_target.y = 0.0
	if to_target.length() < 9.5:
		if is_closed_loop:
			_waypoint_index = (_waypoint_index + 1) % path_points.size()
		elif _waypoint_index < path_points.size() - 2:
			_waypoint_index += 1
		else:
			# Loop open highway traffic smoothly back to early highway section so traffic never stalls at finish
			_waypoint_index = mini(4, path_points.size() - 1)
			var reset_pt := path_points[_waypoint_index]
			var reset_next := path_points[mini(_waypoint_index + 1, path_points.size() - 1)]
			var reset_fwd := (reset_next - reset_pt).normalized()
			var reset_right := reset_fwd.cross(Vector3.UP).normalized()
			global_position = reset_pt + reset_right * lane_offset + Vector3(0.0, 0.1, 0.0)
			rotation.y = atan2(-reset_fwd.x, -reset_fwd.z)
			return

	var desired_dir := to_target.normalized()
	var desired_yaw := atan2(-desired_dir.x, -desired_dir.z)
	rotation.y = lerp_angle(rotation.y, desired_yaw, clampf(4.8 * delta, 0.0, 1.0))

	# Anti-pileup spacing: gently match speed if another NPC car is ahead in same lane
	var target_speed := cruise_speed_kmh / 3.6
	var my_fwd := -global_basis.z
	my_fwd.y = 0.0
	my_fwd = my_fwd.normalized()

	for other_node in get_tree().get_nodes_in_group("traffic_cars"):
		if other_node == self or not (other_node is Node3D):
			continue
		var other := other_node as Node3D
		var delta_pos := other.global_position - global_position
		delta_pos.y = 0.0
		var dist := delta_pos.length()
		if dist > 0.1 and dist < 30.0:
			var fwd_dot := my_fwd.dot(delta_pos / dist)
			var lat_sep := absf(my_fwd.cross(Vector3.UP).dot(delta_pos))
			if fwd_dot > 0.65 and lat_sep < 2.6:
				var other_spd := target_speed
				if other.has_method("get_cruise_speed_ms"):
					other_spd = float(other.call("get_cruise_speed_ms"))
				var factor := clampf((dist - 9.0) / 21.0, 0.25, 1.0)
				target_speed = minf(target_speed, other_spd * factor)

	_current_speed = move_toward(_current_speed, target_speed, 9.0 * delta)
	var horiz_vel := my_fwd * _current_speed
	velocity.x = horiz_vel.x
	velocity.z = horiz_vel.z
	if is_on_floor():
		velocity.y = -0.5
	else:
		velocity.y -= 24.0 * delta

	move_and_slide()

	if get_slide_collision_count() > 0 and _bump_cooldown <= 0.0:
		for i in get_slide_collision_count():
			var col := get_slide_collision(i)
			var collider := col.get_collider()
			if collider is CharacterBody3D and not collider.is_in_group("traffic_cars"):
				_current_speed *= 0.65
				_bump_cooldown = 0.6
				break


func get_cruise_speed_ms() -> float:
	return _current_speed


func get_model_id() -> String:
	return String(NPC_MODELS[posmod(model_index, NPC_MODELS.size())]["id"])
