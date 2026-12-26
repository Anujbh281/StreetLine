extends Node3D
class_name BaseTrack

## Base procedural track providing seam-free y=0.0 collision, surface detection,
## real path spline data (for Minimap, Checkpoints & AI), MultiMesh guardrails,
## rumble curbs, streetlights with ground pools, detailed layered buildings,
## start/finish gantries, ACES lighting/fog, and a 4-car spawn grid.

var track_id: String = "circuit"
var is_closed_loop: bool = true
var road_half_width: float = 9.0
var shoulder_half_width: float = 12.5
var path_points: PackedVector3Array = PackedVector3Array()
var checkpoint_indices: Array[int] = []
var spawn_slots: Array[Transform3D] = []
var total_track_length: float = 0.0
var finish_position: Vector3 = Vector3.ZERO
var finish_forward: Vector3 = Vector3.FORWARD
var ground_aabb: AABB = AABB()
var _open_path_start_index: int = 1
var _open_path_finish_index: int = -1
var _gantry_keepout_positions: Array[Vector3] = []
var _alt_paths: Array[Dictionary] = []
var _building_footprints: Array[Rect2] = []

const REACTIVE_PROP_SCRIPT := preload("res://scripts/world/ReactiveProp.gd")

# Track mood tuning (override in subclasses before spawning buildings/lights)
var building_emission_energy: float = 1.0
var building_accent_palette: Array[Color] = [
	Color("#38BDF8"),
	Color("#A855F7"),
	Color("#FACC15"),
	Color("#FB7185"),
]

var _asphalt_mat: StandardMaterial3D
var _shoulder_mat: StandardMaterial3D
var _ground_mat: StandardMaterial3D
var _curb_red_mat: StandardMaterial3D
var _curb_white_mat: StandardMaterial3D
var _barrier_mat: StandardMaterial3D
var _barrier_cap_mat: StandardMaterial3D
var _accent_glow_mat: StandardMaterial3D
var _line_mat: StandardMaterial3D
var _dash_line_mat: StandardMaterial3D
var _double_yellow_mat: StandardMaterial3D
var _checkered_mat: StandardMaterial3D
var _window_mats_cache: Dictionary = {}
var _race_controller: Node


func _ready() -> void:
	_build_common_materials()
	_build_track_geometry()
	_compute_total_length()
	_attach_race_controller()


func _build_common_materials() -> void:
	# 256x256 procedural weathered asphalt with aggregate grain, tire wear & normal detail.
	var res := 256
	var albedo_img := Image.create(res, res, false, Image.FORMAT_RGBA8)
	var rough_img := Image.create(res, res, false, Image.FORMAT_RGBA8)
	var height_img := Image.create(res, res, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242

	for y in res:
		for x in res:
			var u := float(x) / float(res)
			var v_t := float(y) / float(res)
			var fine := rng.randf_range(-0.042, 0.042)
			var patch := sin(v_t * TAU * 2.0 + sin(u * TAU * 3.0) * 0.8) * 0.012
			# Subtle dual tire-track sheen bands
			var wear := exp(-pow((u - 0.28) / 0.10, 2.0)) + exp(-pow((u - 0.72) / 0.10, 2.0))
			# Subtle edge darkening near curbs/shoulders
			var edge_dark := pow(absf(u - 0.5) * 2.0, 4.0) * 0.045
			var base := clampf(0.16 + fine + patch - wear * 0.026 - edge_dark, 0.08, 0.24)
			albedo_img.set_pixel(x, y, Color(base, base * 1.03, base * 1.10, 1.0))

			# Tire tracks are slightly smoother so lamps & sunset gleam naturally!
			var r_val := clampf(0.84 + fine * 0.7 - wear * 0.26 + edge_dark * 0.8, 0.42, 0.96)
			rough_img.set_pixel(x, y, Color(r_val, r_val, r_val, 1.0))

			var h_val := clampf(0.5 + fine * 4.5 + patch * 2.0, 0.0, 1.0)
			height_img.set_pixel(x, y, Color(h_val, h_val, h_val, 1.0))

	height_img.bump_map_to_normal_map(2.2)

	_asphalt_mat = StandardMaterial3D.new()
	_asphalt_mat.albedo_texture = ImageTexture.create_from_image(albedo_img)
	_asphalt_mat.roughness_texture = ImageTexture.create_from_image(rough_img)
	_asphalt_mat.normal_enabled = true
	_asphalt_mat.normal_texture = ImageTexture.create_from_image(height_img)
	_asphalt_mat.normal_scale = 0.55
	_asphalt_mat.roughness = 1.0
	_asphalt_mat.metallic = 0.04

	# Textured concrete shoulder / apron
	var s_img := Image.create(128, 128, false, Image.FORMAT_RGBA8)
	var srng := RandomNumberGenerator.new()
	srng.seed = 5151
	for y in 128:
		for x in 128:
			var g := srng.randf_range(-0.025, 0.025)
			var seam := -0.04 if (y % 64 < 2) else 0.0
			var sv := clampf(0.30 + g + seam, 0.16, 0.42)
			s_img.set_pixel(x, y, Color(sv, sv * 0.99, sv * 1.03, 1.0))
	_shoulder_mat = StandardMaterial3D.new()
	_shoulder_mat.albedo_texture = ImageTexture.create_from_image(s_img)
	_shoulder_mat.roughness = 0.90

	_ground_mat = StandardMaterial3D.new()
	_ground_mat.albedo_color = Color(0.14, 0.19, 0.18)
	_ground_mat.roughness = 0.97

	_curb_red_mat = StandardMaterial3D.new()
	_curb_red_mat.albedo_color = Color("#E11D48")
	_curb_red_mat.roughness = 0.62

	_curb_white_mat = StandardMaterial3D.new()
	_curb_white_mat.albedo_color = Color("#E2E8F0")
	_curb_white_mat.roughness = 0.68

	_barrier_mat = StandardMaterial3D.new()
	_barrier_mat.albedo_color = Color("#334155")
	_barrier_mat.metallic = 0.48
	_barrier_mat.roughness = 0.42

	_barrier_cap_mat = StandardMaterial3D.new()
	_barrier_cap_mat.albedo_color = Color("#64748B")
	_barrier_cap_mat.metallic = 0.55
	_barrier_cap_mat.roughness = 0.34

	_accent_glow_mat = StandardMaterial3D.new()
	_accent_glow_mat.albedo_color = Color("#38BDF8")
	_accent_glow_mat.emission_enabled = true
	_accent_glow_mat.emission = Color("#38BDF8")
	_accent_glow_mat.emission_energy_multiplier = 2.0

	_line_mat = StandardMaterial3D.new()
	_line_mat.albedo_color = Color(0.95, 0.96, 0.98, 0.92)
	_line_mat.roughness = 0.68

	# Crisp dashed lane divider alpha texture
	var d_img := Image.create(32, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		var a := 0.92 if y < 34 else 0.0
		for x in 32:
			d_img.set_pixel(x, y, Color(0.95, 0.97, 1.0, a))
	_dash_line_mat = StandardMaterial3D.new()
	_dash_line_mat.albedo_texture = ImageTexture.create_from_image(d_img)
	_dash_line_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_dash_line_mat.roughness = 0.65

	# Crisp double yellow centerline texture
	var dy_img := Image.create(64, 16, false, Image.FORMAT_RGBA8)
	for y in 16:
		for x in 64:
			var is_line := (x >= 6 and x <= 24) or (x >= 40 and x <= 58)
			dy_img.set_pixel(x, y, Color("#FACC15") if is_line else Color(0, 0, 0, 0))
	_double_yellow_mat = StandardMaterial3D.new()
	_double_yellow_mat.albedo_texture = ImageTexture.create_from_image(dy_img)
	_double_yellow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_double_yellow_mat.roughness = 0.62

	# Checkered start/finish line texture
	var ch_img := Image.create(256, 32, false, Image.FORMAT_RGBA8)
	for y in 32:
		for x in 256:
			var is_w := (((x / 16) + (y / 16)) % 2) == 0
			ch_img.set_pixel(x, y, Color("#F8FAFC") if is_w else Color("#0F172A"))
	_checkered_mat = StandardMaterial3D.new()
	_checkered_mat.albedo_texture = ImageTexture.create_from_image(ch_img)
	_checkered_mat.roughness = 0.66


## Override in subclasses to construct unique geometry, lighting, path_points & spawn_slots.
func _build_track_geometry() -> void:
	pass


## Optional override for dynamic drag tree lights & length adjustments.
func set_drag_tree_stage(_stage: int) -> void:
	pass


func get_surface_info(world_pos: Vector3) -> Dictionary:
	if path_points.size() < 2:
		return {"name": "ASPHALT", "grip": 1.0, "drag": 1.0}
	var p2 := Vector2(world_pos.x, world_pos.z)
	var min_d := _distance_to_path_2d(p2)
	if min_d <= road_half_width:
		return {"name": "ASPHALT", "grip": 1.0, "drag": 1.0}
	for alt in _alt_paths:
		var alt_pts: PackedVector3Array = alt["points"]
		var alt_hw := float(alt["half_width"])
		if _distance_to_polyline_2d(p2, alt_pts, false) <= alt_hw:
			return {"name": "ASPHALT", "grip": 1.0, "drag": 1.0}
	if min_d <= shoulder_half_width:
		return {"name": "SHOULDER", "grip": 0.90, "drag": 1.18}
	return {"name": "OFF-ROAD", "grip": 0.78, "drag": 1.65}


func _distance_to_path_2d(p: Vector2) -> float:
	return _distance_to_polyline_2d(p, path_points, is_closed_loop)


func _distance_to_polyline_2d(p: Vector2, pts: PackedVector3Array, closed: bool) -> float:
	var n := pts.size()
	if n < 2:
		return 99999.0
	var seg_count := n if closed else (n - 1)
	var best := 99999.0
	for i in seg_count:
		var a3 := pts[i]
		var b3 := pts[(i + 1) % n]
		var a := Vector2(a3.x, a3.z)
		var b := Vector2(b3.x, b3.z)
		var ab := b - a
		var len_sq := ab.length_squared()
		var t := 0.0 if len_sq < 0.0001 else clampf((p - a).dot(ab) / len_sq, 0.0, 1.0)
		var closest := a + ab * t
		best = minf(best, p.distance_to(closest))
	return best


func _extend_open_path_runoffs(pts: PackedVector3Array, behind_m: float = 100.0, beyond_m: float = 280.0) -> PackedVector3Array:
	if pts.size() < 2:
		return pts
	var step := 10.0
	var behind_steps := ceili(behind_m / step)
	var end_steps := ceili(beyond_m / step)
	var first := pts[0]
	var first_fwd := (pts[1] - first).normalized()
	var last := pts[pts.size() - 1]
	var last_fwd := (last - pts[pts.size() - 2]).normalized()
	var result := PackedVector3Array()
	for i in range(behind_steps, 0, -1):
		result.append(first - first_fwd * (step * float(i)))
	_open_path_start_index = result.size() + 1
	for p in pts:
		result.append(p)
	_open_path_finish_index = behind_steps + maxi(pts.size() - 2, 0)
	for i in range(1, end_steps + 1):
		result.append(last + last_fwd * (step * float(i)))
	return result


func _is_scenery_clear(world_pos: Vector3, bounds_radius: float = 0.0) -> bool:
	if path_points.size() < 2:
		return true
	var road_clearance := shoulder_half_width + 1.0 + 14.0
	var pos_2d := Vector2(world_pos.x, world_pos.z)
	if _distance_to_path_2d(pos_2d) <= road_clearance + bounds_radius:
		return false
	var gantry_clearance := 32.0 + bounds_radius
	if pos_2d.distance_to(Vector2(path_points[0].x, path_points[0].z)) <= gantry_clearance:
		return false
	for gantry_pos in _gantry_keepout_positions:
		if pos_2d.distance_to(Vector2(gantry_pos.x, gantry_pos.z)) <= gantry_clearance:
			return false
	if finish_position != Vector3.ZERO and pos_2d.distance_to(Vector2(finish_position.x, finish_position.z)) <= gantry_clearance:
		return false
	for idx in checkpoint_indices:
		if idx >= 0 and idx < path_points.size():
			var gate := path_points[idx]
			if pos_2d.distance_to(Vector2(gate.x, gate.z)) <= gantry_clearance:
				return false
	return true


func get_checkpoint_positions() -> PackedVector3Array:
	var out := PackedVector3Array()
	for idx in checkpoint_indices:
		if idx >= 0 and idx < path_points.size():
			out.append(path_points[idx])
	return out


func _compute_total_length() -> void:
	total_track_length = 0.0
	var n := path_points.size()
	if n < 2:
		return
	var seg_count := n if is_closed_loop else (n - 1)
	for i in seg_count:
		total_track_length += path_points[i].distance_to(path_points[(i + 1) % n])


func _attach_race_controller() -> void:
	var rc_script := load("res://scripts/racing/RaceController.gd")
	if rc_script == null:
		return
	_race_controller = Node.new()
	_race_controller.name = "RaceController"
	_race_controller.set_script(rc_script)
	add_child(_race_controller)
	_race_controller.call("setup", self)


# ==============================================================================
# SHARED PROCEDURAL GEOMETRY HELPERS
# ==============================================================================

func _build_flat_ground(half_extent: float, ground_color: Color) -> void:
	_build_ground_box(Vector3.ZERO, Vector2(half_extent * 2.0, half_extent * 2.0), ground_color)


func _build_dynamic_ground_for_path(pts: PackedVector3Array, ground_color: Color, padding: float = 260.0) -> void:
	if pts.is_empty():
		_build_flat_ground(600.0, ground_color)
		return
	var min_x := pts[0].x
	var max_x := pts[0].x
	var min_z := pts[0].z
	var max_z := pts[0].z
	for p in pts:
		min_x = minf(min_x, p.x)
		max_x = maxf(max_x, p.x)
		min_z = minf(min_z, p.z)
		max_z = maxf(max_z, p.z)
	var center := Vector3((min_x + max_x) * 0.5, 0.0, (min_z + max_z) * 0.5)
	var size_xz := Vector2((max_x - min_x) + padding * 2.0, (max_z - min_z) + padding * 2.0)
	_build_ground_box(center, size_xz, ground_color)


func _build_ground_box(center_xz: Vector3, size_xz: Vector2, ground_color: Color) -> void:
	_ground_mat.albedo_color = ground_color
	var body := StaticBody3D.new()
	body.name = "ContinuousGround"
	body.collision_layer = 1
	body.collision_mask = 1
	add_child(body)

	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(size_xz.x, 1.0, size_xz.y)
	shape.shape = box
	shape.position = Vector3(center_xz.x, -0.5, center_xz.z)
	body.add_child(shape)

	ground_aabb = AABB(
		Vector3(center_xz.x - size_xz.x * 0.5, -1.0, center_xz.z - size_xz.y * 0.5),
		Vector3(size_xz.x, 1.0, size_xz.y)
	)

	var mesh_inst := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = size_xz
	mesh_inst.mesh = plane
	mesh_inst.material_override = _ground_mat
	mesh_inst.position = Vector3(center_xz.x, -0.06, center_xz.z)
	body.add_child(mesh_inst)


func get_nearest_respawn_transform(world_pos: Vector3) -> Transform3D:
	if path_points.size() < 2:
		return Transform3D(Basis.IDENTITY, Vector3(0.0, 0.25, 0.0))
	var n := path_points.size()
	var best_i := 0
	var best_d := INF
	var p2 := Vector2(world_pos.x, world_pos.z)
	for i in n:
		var pt := path_points[i]
		var d := p2.distance_squared_to(Vector2(pt.x, pt.z))
		if d < best_d:
			best_d = d
			best_i = i
	var next_i := (best_i + 1) % n if is_closed_loop else mini(best_i + 1, n - 1)
	var prev_i := (best_i - 1 + n) % n if is_closed_loop else maxi(best_i - 1, 0)
	var fwd := path_points[next_i] - path_points[prev_i]
	fwd.y = 0.0
	if fwd.length_squared() < 0.001:
		fwd = Vector3.FORWARD
	fwd = fwd.normalized()
	var yaw := atan2(-fwd.x, -fwd.z)
	var spawn_p := Vector3(path_points[best_i].x, 0.25, path_points[best_i].z)
	return Transform3D(Basis(Vector3.UP, yaw), spawn_p)


func _build_ribbon_mesh(
	pts: PackedVector3Array,
	half_w: float,
	y_height: float,
	mat: Material,
	closed: bool,
	uv_tile: float = 0.06,
	lateral_offset: float = 0.0
) -> MeshInstance3D:
	var n := pts.size()
	var seg_count := n if closed else (n - 1)
	if seg_count < 1:
		return null

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var dist := 0.0
	for i in seg_count + 1:
		var idx := i % n
		var prev_idx := (i - 1 + n) % n if (closed or i > 0) else 0
		var next_idx := (i + 1) % n if (closed or i < n - 1) else n - 1
		var tangent := (pts[next_idx] - pts[prev_idx])
		tangent.y = 0.0
		if tangent.length_squared() < 0.0001:
			tangent = Vector3.FORWARD
		tangent = tangent.normalized()
		var right := tangent.cross(Vector3.UP).normalized()

		if i > 0:
			dist += pts[idx].distance_to(pts[(i - 1) % n])

		var center_p := Vector3(pts[idx].x, y_height, pts[idx].z) + right * lateral_offset
		var p_left := center_p - right * half_w
		var p_right := center_p + right * half_w
		var v_coord := dist * uv_tile
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(0.0, v_coord))
		st.add_vertex(p_left)
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(1.0, v_coord))
		st.add_vertex(p_right)

	for i in seg_count:
		var base := i * 2
		st.add_index(base)
		st.add_index(base + 2)
		st.add_index(base + 1)
		st.add_index(base + 1)
		st.add_index(base + 2)
		st.add_index(base + 3)

	st.generate_tangents()
	var mesh := st.commit()
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	inst.material_override = mat
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(inst)
	return inst


## Adds crisp cinematic highway lane markings (double yellow center, dashed lanes & white edge lines).
func _build_road_markings(pts: PackedVector3Array, half_w: float, closed: bool, double_center: bool = true) -> void:
	if double_center:
		_build_ribbon_mesh(pts, 0.34, 0.015, _double_yellow_mat, closed, 0.08, 0.0)
	else:
		_build_ribbon_mesh(pts, 0.14, 0.015, _dash_line_mat, closed, 0.07, 0.0)

	# Outer solid edge stripes
	_build_ribbon_mesh(pts, 0.14, 0.015, _line_mat, closed, 0.05, -(half_w - 0.55))
	_build_ribbon_mesh(pts, 0.14, 0.015, _line_mat, closed, 0.05, (half_w - 0.55))

	# Dashed sub-lane dividers on wide roads
	if half_w >= 8.5:
		_build_ribbon_mesh(pts, 0.12, 0.015, _dash_line_mat, closed, 0.085, -half_w * 0.5)
		_build_ribbon_mesh(pts, 0.12, 0.015, _dash_line_mat, closed, 0.085, half_w * 0.5)


func _build_ribbon_guardrails(
	pts: PackedVector3Array,
	offset_from_center: float,
	closed: bool,
	with_curbs: bool = true,
	curb_offset: float = -1.0,
	rail_height: float = 1.25,
	reflector_color: Color = Color("#FACC15"),
	skip_ranges_left: Array[Vector2i] = [],
	skip_ranges_right: Array[Vector2i] = []
) -> void:
	var n := pts.size()
	var seg_count := n if closed else (n - 1)
	var barriers := StaticBody3D.new()
	barriers.name = "TrackGuardrails"
	barriers.collision_layer = 1
	barriers.collision_mask = 1
	add_child(barriers)

	var c_off := offset_from_center - 1.2 if curb_offset < 0.0 else curb_offset
	var curb_even_xforms: Array[Transform3D] = []
	var curb_odd_xforms: Array[Transform3D] = []
	var reflector_xforms: Array[Transform3D] = []

	for i in seg_count:
		var a := pts[i]
		var b := pts[(i + 1) % n]
		var delta := b - a
		delta.y = 0.0
		var seg_len := delta.length()
		if seg_len < 0.5:
			continue
		var fwd := delta / seg_len
		var right := fwd.cross(Vector3.UP).normalized()
		var mid := (a + b) * 0.5
		var yaw := atan2(-fwd.x, -fwd.z)
		var rot_b := Basis(Vector3.UP, yaw)

		for side: float in [-1.0, 1.0]:
			var skip_list := skip_ranges_left if side < 0.0 else skip_ranges_right
			if _is_index_in_ranges(i, skip_list):
				continue
			var wall_pos := mid + right * (side * offset_from_center) + Vector3.UP * (rail_height * 0.5)
			var col := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(0.68, rail_height + 0.55, seg_len + 0.40)
			col.shape = box
			col.position = wall_pos
			col.rotation.y = yaw
			barriers.add_child(col)

			# Reflective safety cat-eye tab facing the road
			if i % 2 == 0:
				var ref_pos := mid + right * (side * (offset_from_center - 0.30)) + Vector3.UP * (rail_height * 0.72)
				reflector_xforms.append(Transform3D(rot_b.scaled_local(Vector3(0.08, 0.16, 0.85)), ref_pos))

			if with_curbs:
				var curb_pos := mid + right * (side * c_off) + Vector3.UP * 0.012
				var cx := Transform3D(rot_b.scaled_local(Vector3(1.10, 0.024, seg_len + 0.06)), curb_pos)
				if i % 2 == 0:
					curb_even_xforms.append(cx)
				else:
					curb_odd_xforms.append(cx)

	var box_mesh := BoxMesh.new()
	box_mesh.size = Vector3.ONE
	for side: float in [-1.0, 1.0]:
		var skip_list := skip_ranges_left if side < 0.0 else skip_ranges_right
		_add_swept_barrier_surface(pts, offset_from_center, side, rail_height, closed, [0, 1, 2, 4, 5], _barrier_mat, "BarrierWall", skip_list)
		_add_swept_barrier_surface(pts, offset_from_center, side, rail_height, closed, [3], _barrier_cap_mat, "BarrierCap", skip_list)
	if with_curbs:
		_add_multimesh("CurbsPrimary", box_mesh, _curb_red_mat, curb_even_xforms, false)
		_add_multimesh("CurbsSecondary", box_mesh, _curb_white_mat, curb_odd_xforms, false)
	if not reflector_xforms.is_empty():
		var ref_mat := StandardMaterial3D.new()
		ref_mat.albedo_color = reflector_color
		ref_mat.emission_enabled = true
		ref_mat.emission = reflector_color
		ref_mat.emission_energy_multiplier = 2.0
		_add_multimesh("BarrierReflectors", box_mesh, ref_mat, reflector_xforms, false)


func _add_swept_barrier_surface(
	pts: PackedVector3Array,
	offset_from_center: float,
	side: float,
	rail_height: float,
	closed: bool,
	profile_faces: Array[int],
	mat: Material,
	node_name: String,
	skip_ranges: Array[Vector2i] = []
) -> void:
	var n := pts.size()
	var seg_count := n if closed else n - 1
	if seg_count < 1:
		return
	var profile := PackedVector2Array([
		Vector2(-0.26, 0.0),
		Vector2(0.26, 0.0),
		Vector2(0.26, rail_height - 0.20),
		Vector2(0.33, rail_height),
		Vector2(-0.33, rail_height),
		Vector2(-0.26, rail_height - 0.20),
	])
	var ring_points: Array[PackedVector3Array] = []
	var travel_distances := PackedFloat32Array()
	var travel := 0.0
	for i in n:
		if i > 0:
			travel += pts[i - 1].distance_to(pts[i])
		travel_distances.append(travel)
		var prev_i := (i - 1 + n) % n if closed or i > 0 else i
		var next_i := (i + 1) % n if closed or i < n - 1 else i
		var prev_dir := pts[i] - pts[prev_i]
		var next_dir := pts[next_i] - pts[i]
		prev_dir.y = 0.0
		next_dir.y = 0.0
		prev_dir = prev_dir.normalized()
		next_dir = next_dir.normalized()
		var prev_right := prev_dir.cross(Vector3.UP).normalized()
		var next_right := next_dir.cross(Vector3.UP).normalized()
		var miter := (prev_right + next_right).normalized()
		if miter.length_squared() < 0.001:
			miter = next_right
		var denom := maxf(miter.dot(next_right), 0.15)
		var miter_scale := 1.0 / denom
		var ring := PackedVector3Array()
		for p in profile:
			var lateral := side * (offset_from_center + p.x)
			ring.append(Vector3(pts[i].x, 0.0, pts[i].z) + miter * (lateral * miter_scale) + Vector3.UP * p.y)
		ring_points.append(ring)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for face in profile_faces:
		var next_face := (face + 1) % profile.size()
		for i in seg_count:
			if _is_index_in_ranges(i, skip_ranges):
				continue
			var next_i := (i + 1) % n
			var segment_length := pts[i].distance_to(pts[next_i])
			var segment_start := travel_distances[i]
			var a := ring_points[i][face]
			var b := ring_points[next_i][face]
			var c := ring_points[i][next_face]
			var d := ring_points[next_i][next_face]
			if side > 0.0:
				st.set_uv(Vector2(segment_start, float(face)))
				st.add_vertex(a)
				st.set_uv(Vector2(segment_start + segment_length, float(face)))
				st.add_vertex(b)
				st.set_uv(Vector2(segment_start, float(next_face)))
				st.add_vertex(c)
				st.set_uv(Vector2(segment_start + segment_length, float(face)))
				st.add_vertex(b)
				st.set_uv(Vector2(segment_start + segment_length, float(next_face)))
				st.add_vertex(d)
				st.set_uv(Vector2(segment_start, float(next_face)))
				st.add_vertex(c)
			else:
				st.set_uv(Vector2(segment_start, float(face)))
				st.add_vertex(a)
				st.set_uv(Vector2(segment_start, float(next_face)))
				st.add_vertex(c)
				st.set_uv(Vector2(segment_start + segment_length, float(face)))
				st.add_vertex(b)
				st.set_uv(Vector2(segment_start + segment_length, float(face)))
				st.add_vertex(b)
				st.set_uv(Vector2(segment_start, float(next_face)))
				st.add_vertex(c)
				st.set_uv(Vector2(segment_start + segment_length, float(next_face)))
				st.add_vertex(d)
	st.index()
	st.generate_normals()
	var mesh := st.commit()
	var wall := MeshInstance3D.new()
	wall.name = "%s_%s" % [node_name, "Left" if side < 0.0 else "Right"]
	wall.mesh = mesh
	wall.material_override = mat
	wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(wall)


## Single-mesh MultiMesh roadside streetlights (plinth + vertical pole + arm + bulb baked into ONE ArrayMesh)
## + painted asphalt light pools.
func _spawn_streetlights(
	pts: PackedVector3Array,
	closed: bool,
	offset_dist: float,
	every_n_pts: int = 2,
	lamp_color: Color = Color("#FFE3A3"),
	pole_height: float = 8.4,
	alternate_sides: bool = false
) -> void:
	var lamp_xforms: Array[Transform3D] = []
	var pool_xforms: Array[Transform3D] = []
	var n := pts.size()
	var step := maxi(1, every_n_pts)

	for i in range(0, n, step):
		var curr := pts[i]
		var next := pts[(i + 1) % n] if (closed or i < n - 1) else pts[i - 1]
		var fwd := (next - curr)
		if not closed and i == n - 1:
			fwd = -fwd
		fwd.y = 0.0
		if fwd.length_squared() < 0.001:
			continue
		fwd = fwd.normalized()
		var right := fwd.cross(Vector3.UP).normalized()
		var yaw := atan2(-fwd.x, -fwd.z)
		var rot_b := Basis(Vector3.UP, yaw)

		var sides: Array[float] = [-1.0, 1.0]
		if alternate_sides:
			sides.clear()
			sides.append(-1.0 if ((i / step) % 2 == 0) else 1.0)
		for side in sides:
			var base := curr + right * (side * offset_dist)
			base.y = 0.0
			# Local +X of combined lamp mesh points inward toward road (-right * side)
			var lamp_basis := rot_b if side < 0.0 else (rot_b * Basis(Vector3.UP, PI))
			lamp_xforms.append(Transform3D(lamp_basis, base))
			pool_xforms.append(Transform3D(rot_b.scaled_local(Vector3(12.0, 1.0, 14.0)), base - right * (side * 3.8) + Vector3.UP * 0.016))

	if lamp_xforms.is_empty():
		return

	var pole_mat := StandardMaterial3D.new()
	pole_mat.albedo_color = Color("#1E293B")
	pole_mat.metallic = 0.72
	pole_mat.roughness = 0.36

	var bulb_mat := StandardMaterial3D.new()
	bulb_mat.albedo_color = lamp_color.lightened(0.35)
	bulb_mat.emission_enabled = true
	bulb_mat.emission = lamp_color
	bulb_mat.emission_energy_multiplier = 3.2

	var combined_mesh := _build_combined_streetlamp_mesh(pole_height, pole_mat, bulb_mat)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = combined_mesh
	mm.instance_count = lamp_xforms.size()
	var min_p := Vector3(INF, 0.0, INF)
	var max_p := Vector3(-INF, pole_height + 5.0, -INF)
	for i in lamp_xforms.size():
		mm.set_instance_transform(i, lamp_xforms[i])
		var o := lamp_xforms[i].origin
		min_p.x = minf(min_p.x, o.x - 5.0)
		min_p.z = minf(min_p.z, o.z - 5.0)
		max_p.x = maxf(max_p.x, o.x + 5.0)
		max_p.z = maxf(max_p.z, o.z + 5.0)
	mm.custom_aabb = AABB(min_p, max_p - min_p)

	var inst := MultiMeshInstance3D.new()
	inst.name = "Streetlights"
	inst.multimesh = mm
	inst.extra_cull_margin = 10.0
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(inst)

	# Soft radial light pool texture on asphalt under each streetlight (ultra cheap in GL Compat!)
	var p_img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var d := Vector2((x - 31.5) / 31.5, (y - 31.5) / 31.5).length()
			var alpha := pow(clampf(1.0 - d, 0.0, 1.0), 2.2) * 0.22
			p_img.set_pixel(x, y, Color(lamp_color.r, lamp_color.g, lamp_color.b, alpha))
	var pool_mat := StandardMaterial3D.new()
	pool_mat.albedo_texture = ImageTexture.create_from_image(p_img)
	pool_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pool_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	pool_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pool_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	var pool_mesh := PlaneMesh.new()
	pool_mesh.size = Vector2.ONE
	_add_multimesh("StreetlightPools", pool_mesh, pool_mat, pool_xforms, false)


func _build_combined_streetlamp_mesh(pole_height: float, pole_mat: Material, bulb_mat: Material) -> ArrayMesh:
	var st_metal := SurfaceTool.new()
	st_metal.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Base plinth grounded at y = 0.0
	_append_box_to_st(st_metal, Vector3(0.0, 0.22, 0.0), Vector3(0.48, 0.44, 0.48))
	# Vertical pole grounded from y = 0.0 right up to pole_height
	_append_box_to_st(st_metal, Vector3(0.0, pole_height * 0.5, 0.0), Vector3(0.26, pole_height, 0.26))
	# Horizontal arm extending toward +X (inward over road)
	_append_box_to_st(st_metal, Vector3(1.45, pole_height - 0.14, 0.0), Vector3(3.10, 0.20, 0.22))
	# Lamp housing
	_append_box_to_st(st_metal, Vector3(2.62, pole_height - 0.24, 0.0), Vector3(1.30, 0.16, 0.50))
	st_metal.generate_normals()
	var mesh := st_metal.commit() as ArrayMesh
	mesh.surface_set_material(0, pole_mat)

	var st_bulb := SurfaceTool.new()
	st_bulb.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_box_to_st(st_bulb, Vector3(2.62, pole_height - 0.35, 0.0), Vector3(1.18, 0.10, 0.42))
	st_bulb.generate_normals()
	st_bulb.commit(mesh)
	mesh.surface_set_material(1, bulb_mat)
	return mesh


func _append_box_to_st(st: SurfaceTool, center: Vector3, size: Vector3) -> void:
	var hx := size.x * 0.5
	var hy := size.y * 0.5
	var hz := size.z * 0.5
	var v0 := center + Vector3(-hx, -hy, -hz)
	var v1 := center + Vector3( hx, -hy, -hz)
	var v2 := center + Vector3( hx,  hy, -hz)
	var v3 := center + Vector3(-hx,  hy, -hz)
	var v4 := center + Vector3(-hx, -hy,  hz)
	var v5 := center + Vector3( hx, -hy,  hz)
	var v6 := center + Vector3( hx,  hy,  hz)
	var v7 := center + Vector3(-hx,  hy,  hz)
	var faces := [
		[v4, v5, v6, v7], # +Z
		[v1, v0, v3, v2], # -Z
		[v5, v1, v2, v6], # +X
		[v0, v4, v7, v3], # -X
		[v7, v6, v2, v3], # +Y
		[v0, v1, v5, v4], # -Y
	]
	for f in faces:
		st.add_vertex(f[0])
		st.add_vertex(f[1])
		st.add_vertex(f[2])
		st.add_vertex(f[0])
		st.add_vertex(f[2])
		st.add_vertex(f[3])


func _build_gantry_arch(
	world_pos: Vector3,
	fwd: Vector3,
	width: float,
	accent_color: Color,
	checkered: bool = false,
	node_name: String = "Gantry"
) -> Node3D:
	_gantry_keepout_positions.append(world_pos)
	var root := Node3D.new()
	root.name = node_name
	root.position = world_pos
	root.rotation.y = atan2(-fwd.x, -fwd.z)
	add_child(root)

	var pillar_mat := StandardMaterial3D.new()
	pillar_mat.albedo_color = Color("#1E293B")
	pillar_mat.metallic = 0.65
	pillar_mat.roughness = 0.32

	var banner_mat := StandardMaterial3D.new()
	banner_mat.albedo_color = Color("#0F172A")
	banner_mat.metallic = 0.3
	banner_mat.roughness = 0.45

	var glow_mat := StandardMaterial3D.new()
	glow_mat.albedo_color = accent_color
	glow_mat.emission_enabled = true
	glow_mat.emission = accent_color
	glow_mat.emission_energy_multiplier = 2.8

	var half_w := width * 0.5 + 1.4
	for side: float in [-1.0, 1.0]:
		var p := MeshInstance3D.new()
		var p_box := BoxMesh.new()
		p_box.size = Vector3(0.85, 8.2, 0.95)
		p.mesh = p_box
		p.material_override = pillar_mat
		p.position = Vector3(side * half_w, 4.1, 0.0)
		root.add_child(p)

		# Grounded concrete base plinth
		var plinth := MeshInstance3D.new()
		var pl_b := BoxMesh.new()
		pl_b.size = Vector3(1.5, 1.2, 1.6)
		plinth.mesh = pl_b
		plinth.material_override = _barrier_cap_mat
		plinth.position = Vector3(side * half_w, 0.6, 0.0)
		root.add_child(plinth)

		var strip := MeshInstance3D.new()
		var s_box := BoxMesh.new()
		s_box.size = Vector3(0.20, 7.6, 1.02)
		strip.mesh = s_box
		strip.material_override = glow_mat
		strip.position = Vector3(side * (half_w - 0.38 * side), 4.0, 0.0)
		root.add_child(strip)

	var beam := MeshInstance3D.new()
	var b_box := BoxMesh.new()
	b_box.size = Vector3(half_w * 2.0 + 1.0, 1.55, 1.15)
	beam.mesh = b_box
	beam.material_override = banner_mat
	beam.position = Vector3(0.0, 7.85, 0.0)
	root.add_child(beam)

	for bar_y: float in [7.06, 8.64]:
		var light_bar := MeshInstance3D.new()
		var lb := BoxMesh.new()
		lb.size = Vector3(width + 1.8, 0.20, 1.22)
		light_bar.mesh = lb
		light_bar.material_override = glow_mat
		light_bar.position = Vector3(0.0, bar_y, 0.0)
		root.add_child(light_bar)

	# Sleek "STREET LINE" signage on the overhead gantry
	for face_z: float in [0.62, -0.62]:
		var lbl := Label3D.new()
		lbl.text = "FINISH" if checkered else ("START" if node_name == "StartGantry" or node_name == "StartFinishGantry" else "STREET LINE")
		lbl.font_size = 44
		lbl.pixel_size = 0.015
		lbl.modulate = Color.WHITE
		lbl.position = Vector3(0.0, 7.85, face_z)
		if face_z < 0.0:
			lbl.rotation.y = PI
		root.add_child(lbl)

	if checkered:
		var line := MeshInstance3D.new()
		var lm := PlaneMesh.new()
		lm.size = Vector2(width - 0.2, 2.6)
		line.mesh = lm
		line.material_override = _checkered_mat
		line.position = Vector3(0.0, 0.018, 0.0)
		line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(line)

	return root


func _build_open_end_blocker(world_pos: Vector3, fwd: Vector3, width: float, blocker_name: String) -> void:
	var full_width := maxf(width, (shoulder_half_width + 1.1) * 2.0)
	var body := StaticBody3D.new()
	body.name = blocker_name
	body.position = world_pos
	body.rotation.y = atan2(-fwd.x, -fwd.z)
	body.collision_layer = 1
	body.collision_mask = 1

	var shape := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = Vector3(full_width, 3.2, 1.4)
	shape.shape = box_shape
	shape.position.y = 1.6
	body.add_child(shape)

	# Continuous concrete Jersey barrier spanning full width between outer guardrails
	var conc_mat := StandardMaterial3D.new()
	conc_mat.albedo_color = Color("#64748B")
	conc_mat.roughness = 0.85
	var conc := MeshInstance3D.new()
	var conc_box := BoxMesh.new()
	conc_box.size = Vector3(full_width, 1.45, 1.2)
	conc.mesh = conc_box
	conc.position.y = 0.725
	conc.material_override = conc_mat
	body.add_child(conc)

	# Tall striped chevron barricade wall atop concrete barrier
	var chev_img := Image.create(128, 32, false, Image.FORMAT_RGBA8)
	for y in 32:
		for x in 128:
			var stripe := ((x + y) / 16) % 2 == 0
			chev_img.set_pixel(x, y, Color("#FACC15") if stripe else Color("#111827"))
	var chev_tex := ImageTexture.create_from_image(chev_img)
	var chev_mat := StandardMaterial3D.new()
	chev_mat.albedo_texture = chev_tex
	chev_mat.emission_enabled = true
	chev_mat.emission_texture = chev_tex
	chev_mat.emission_energy_multiplier = 0.55
	chev_mat.uv1_scale = Vector3(6.0, 1.0, 1.0)
	chev_mat.roughness = 0.55

	var wall := MeshInstance3D.new()
	var wall_box := BoxMesh.new()
	wall_box.size = Vector3(full_width, 1.25, 0.36)
	wall.mesh = wall_box
	wall.position.y = 2.05
	wall.material_override = chev_mat
	body.add_child(wall)

	# Reflective cap rail
	var cap := MeshInstance3D.new()
	var cap_box := BoxMesh.new()
	cap_box.size = Vector3(full_width + 0.4, 0.16, 0.52)
	cap.mesh = cap_box
	cap.position.y = 2.72
	cap.material_override = _barrier_cap_mat
	body.add_child(cap)

	add_child(body)


func _build_spawn_grid(start_pos: Vector3, fwd: Vector3, lane_spacing: float = 3.2, row_spacing: float = 5.6, side_by_side: bool = false) -> void:
	spawn_slots.clear()
	var f := fwd.normalized()
	var r := f.cross(Vector3.UP).normalized()
	var yaw := atan2(-f.x, -f.z)
	var b := Basis(Vector3.UP, yaw)

	if side_by_side:
		var offsets := [-1.5, -0.5, 0.5, 1.5]
		for off in offsets:
			var pos := start_pos + r * (float(off) * lane_spacing) + Vector3.UP * 0.08
			spawn_slots.append(Transform3D(b, pos))
	else:
		for i in 4:
			var side := -1.0 if (i % 2 == 0) else 1.0
			var row := i / 2
			var pos := start_pos + r * (side * lane_spacing * 0.58) - f * (2.5 + float(row) * row_spacing) + Vector3.UP * 0.08
			spawn_slots.append(Transform3D(b, pos))


func _sample_rounded_loop(corners: Array[Vector3], corner_radius: float, steps_per_corner: int = 8) -> PackedVector3Array:
	var out := PackedVector3Array()
	var count := corners.size()
	for i in count:
		var p_prev := corners[(i - 1 + count) % count]
		var p_curr := corners[i]
		var p_next := corners[(i + 1) % count]
		var d_in := (p_curr - p_prev)
		var d_out := (p_next - p_curr)
		var r := minf(corner_radius, minf(d_in.length() * 0.42, d_out.length() * 0.42))
		var p_a := p_curr - d_in.normalized() * r
		var p_b := p_curr + d_out.normalized() * r
		for s in steps_per_corner + 1:
			var t := float(s) / float(steps_per_corner)
			var q0 := p_a.lerp(p_curr, t)
			var q1 := p_curr.lerp(p_b, t)
			out.append(q0.lerp(q1, t))
	return out


func _sample_polyline_subdivided(pts: Array[Vector3], max_seg: float = 16.0) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in pts.size() - 1:
		var a := pts[i]
		var b := pts[i + 1]
		var dist := a.distance_to(b)
		var steps := maxi(1, int(ceil(dist / max_seg)))
		for s in steps:
			out.append(a.lerp(b, float(s) / float(steps)))
	out.append(pts[pts.size() - 1])
	return out


func _sample_rounded_open_path(
	corners: Array[Vector3],
	corner_radius: float,
	steps_per_corner: int = 10,
	max_seg: float = 20.0
) -> PackedVector3Array:
	var out := PackedVector3Array()
	var count := corners.size()
	if count < 2:
		for c in corners:
			out.append(c)
		return out
	var prev_pt := corners[0]
	out.append(prev_pt)
	for i in range(1, count - 1):
		var p_prev := corners[i - 1]
		var p_curr := corners[i]
		var p_next := corners[i + 1]
		var d_in := p_curr - p_prev
		var d_out := p_next - p_curr
		var r := minf(corner_radius, minf(d_in.length() * 0.42, d_out.length() * 0.42))
		var p_a := p_curr - d_in.normalized() * r
		var p_b := p_curr + d_out.normalized() * r

		var straight_dist := prev_pt.distance_to(p_a)
		var straight_steps := maxi(1, int(ceil(straight_dist / max_seg)))
		for s in range(1, straight_steps + 1):
			out.append(prev_pt.lerp(p_a, float(s) / float(straight_steps)))

		for s in range(1, steps_per_corner + 1):
			var t := float(s) / float(steps_per_corner)
			var q0 := p_a.lerp(p_curr, t)
			var q1 := p_curr.lerp(p_b, t)
			out.append(q0.lerp(q1, t))
		prev_pt = p_b

	var last_pt := corners[count - 1]
	var end_dist := prev_pt.distance_to(last_pt)
	var end_steps := maxi(1, int(ceil(end_dist / max_seg)))
	for s in range(1, end_steps + 1):
		out.append(prev_pt.lerp(last_pt, float(s) / float(end_steps)))
	return out


func _setup_sky_environment(
	top_color: Color,
	horizon_color: Color,
	ground_color: Color,
	sun_color: Color,
	sun_energy: float,
	sun_rot_deg: Vector3,
	ambient_energy: float = 0.65,
	glow_enabled: bool = true,
	fog_color: Color = Color(0, 0, 0, 0),
	fog_density: float = 0.0018
) -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = top_color
	sm.sky_horizon_color = horizon_color
	sm.ground_horizon_color = horizon_color.darkened(0.28)
	sm.ground_bottom_color = ground_color
	sm.sun_angle_max = 18.0
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = clampf(ambient_energy * 0.78, 0.35, 0.65)
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.90
	env.glow_enabled = glow_enabled
	env.glow_intensity = 0.42
	env.glow_bloom = 0.08
	env.glow_hdr_threshold = 1.12

	env.fog_enabled = true
	env.fog_light_color = horizon_color.lerp(top_color, 0.25) if fog_color.a < 0.01 else fog_color
	env.fog_light_energy = 0.85
	env.fog_density = fog_density
	env.fog_sky_affect = 0.24

	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = sun_rot_deg
	sun.light_color = sun_color
	sun.light_energy = sun_energy * 0.82
	sun.shadow_enabled = DisplayServer.get_name() != "headless"
	sun.shadow_opacity = 0.54
	sun.shadow_blur = 1.25
	sun.directional_shadow_max_distance = 220.0
	add_child(sun)


func _get_building_facade_material(base_color: Color, variant_seed: int, emission_energy: float) -> StandardMaterial3D:
	var key := "%s|%d|%.2f" % [base_color.to_html(false), variant_seed, emission_energy]
	if _window_mats_cache.has(key):
		return _window_mats_cache[key]

	var w := 128
	var h := 256
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var em := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7700 + variant_seed * 97

	var warm_col := Color("#FFD89A")
	var cool_col := Color("#BAE6FD")
	var tint_col := Color("#C4B5FD")

	for y in h:
		for x in w:
			# Horizontal floor slab bands + vertical mullions
			var fy := y % 16
			var fx := x % 16
			var is_glass := (fy >= 4 and fy <= 12 and fx >= 3 and fx <= 12)
			if y > h - 22:
				# Ground floor dark cladding
				is_glass = false
			if is_glass:
				var cell_y := y / 16
				var cell_x := x / 16
				var hash_val := fposmod(sin(float(cell_x * 37 + cell_y * 91 + variant_seed * 13)) * 43758.5453, 1.0)
				if hash_val > 0.62:
					var w_col := warm_col if hash_val > 0.80 else (cool_col if hash_val > 0.69 else tint_col)
					var bright := lerpf(0.55, 1.0, (hash_val - 0.62) / 0.38)
					img.set_pixel(x, y, base_color.lerp(w_col, 0.55))
					em.set_pixel(x, y, w_col * bright)
				else:
					var glass_dark := base_color.darkened(0.45).lerp(Color("#1E3A5F"), 0.35)
					img.set_pixel(x, y, glass_dark)
					em.set_pixel(x, y, Color(0, 0, 0, 1))
			else:
				var band_shade := -0.04 if fy < 2 else (0.04 if fy == 13 else 0.0)
				var wall := base_color.lightened(band_shade) if band_shade >= 0.0 else base_color.darkened(-band_shade)
				img.set_pixel(x, y, wall)
				em.set_pixel(x, y, Color(0, 0, 0, 1))

	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.emission_enabled = emission_energy > 0.02
	mat.emission_texture = ImageTexture.create_from_image(em)
	mat.emission_energy_multiplier = emission_energy
	mat.roughness = 0.52
	mat.metallic = 0.24
	mat.uv1_scale = Vector3(2.0, 2.0, 1.0)
	_window_mats_cache[key] = mat
	return mat


## Builds detailed, layered architectural skyscrapers/mid-rises with lit windows,
## storefronts, stepped setbacks, parapets, AC units, rooftop beacons & neon trim!
func _spawn_city_blocks(centers: Array[Vector3], color_palette: Array[Color], min_h: float, max_h: float, seed_val: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val

	var box_mesh := BoxMesh.new()
	box_mesh.size = Vector3.ONE

	var podium_mat := StandardMaterial3D.new()
	podium_mat.albedo_color = Color("#181A28")
	podium_mat.roughness = 0.72
	podium_mat.metallic = 0.25

	var roof_mat := StandardMaterial3D.new()
	roof_mat.albedo_color = Color("#272B3F")
	roof_mat.roughness = 0.78

	var accent_mats: Array[StandardMaterial3D] = []
	for ac in building_accent_palette:
		var am := StandardMaterial3D.new()
		am.albedo_color = ac
		am.emission_enabled = true
		am.emission = ac
		am.emission_energy_multiplier = 2.4
		accent_mats.append(am)

	var podium_xforms: Array[Transform3D] = []
	var ledge_xforms: Array[Transform3D] = []
	var ac_xforms: Array[Transform3D] = []
	var spire_xforms: Array[Transform3D] = []
	var accent_batches: Array[Array] = []
	for _i in accent_mats.size():
		accent_batches.append([])

	var facade_batches: Dictionary = {}

	for i in centers.size():
		var c := centers[i]
		var w := rng.randf_range(16.0, 29.0)
		var d := rng.randf_range(16.0, 29.0)
		var h := rng.randf_range(min_h, max_h)
		var yaw := float(rng.randi_range(0, 3)) * (PI * 0.5)
		var half_ext := maxf(w, d) * 0.5 + 2.0
		_building_footprints.append(Rect2(c.x - half_ext, c.z - half_ext, half_ext * 2.0, half_ext * 2.0))
		var rot := Basis(Vector3.UP, yaw)
		var col := color_palette[rng.randi_range(0, color_palette.size() - 1)]
		var variant := rng.randi_range(0, 3)
		var mat := _get_building_facade_material(col, variant, building_emission_energy)

		# 1. Ground-floor storefront podium & awning lip
		var pod_h := 5.2
		podium_xforms.append(Transform3D(rot.scaled_local(Vector3(w + 1.8, pod_h, d + 1.8)), Vector3(c.x, pod_h * 0.5, c.z)))
		ledge_xforms.append(Transform3D(rot.scaled_local(Vector3(w + 2.8, 0.55, d + 2.8)), Vector3(c.x, pod_h + 0.15, c.z)))

		# 2. Main lit-window tower shaft
		if not facade_batches.has(mat):
			facade_batches[mat] = []
		var shaft_h := h - pod_h
		facade_batches[mat].append(Transform3D(rot.scaled_local(Vector3(w, shaft_h, d)), Vector3(c.x, pod_h + shaft_h * 0.5, c.z)))

		# 3. Parapet cornice rim
		ledge_xforms.append(Transform3D(rot.scaled_local(Vector3(w + 0.9, 1.1, d + 0.9)), Vector3(c.x, h + 0.35, c.z)))

		# 4. Stepped upper setback tier on tall/hero buildings
		var top_y := h
		if h > (min_h + max_h) * 0.45:
			var tw := w * rng.randf_range(0.58, 0.72)
			var td := d * rng.randf_range(0.58, 0.72)
			var th := rng.randf_range(8.0, 18.0)
			facade_batches[mat].append(Transform3D(rot.scaled_local(Vector3(tw, th, td)), Vector3(c.x, h + th * 0.5, c.z)))
			ledge_xforms.append(Transform3D(rot.scaled_local(Vector3(tw + 0.7, 0.9, td + 0.7)), Vector3(c.x, h + th + 0.3, c.z)))
			top_y = h + th

		# 5. Rooftop AC units / penthouse box
		ac_xforms.append(Transform3D(
			rot.scaled_local(Vector3(rng.randf_range(3.2, 5.8), rng.randf_range(2.2, 3.6), rng.randf_range(3.2, 5.8))),
			Vector3(c.x, top_y + 1.4, c.z) + rot * Vector3(rng.randf_range(-2.2, 2.2), 0.0, rng.randf_range(-2.2, 2.2))
		))

		# 6. Neon rooftop crown strip / vertical signage on hero towers
		if i % 2 == 0 and not accent_mats.is_empty():
			var a_idx := rng.randi_range(0, accent_mats.size() - 1)
			accent_batches[a_idx].append(Transform3D(rot.scaled_local(Vector3(w + 0.35, 0.65, d + 0.35)), Vector3(c.x, h - 1.1, c.z)))
			# Warm/neon ground-floor storefront trim facing outward
			accent_batches[a_idx].append(Transform3D(rot.scaled_local(Vector3(w + 2.05, 0.38, d + 2.05)), Vector3(c.x, pod_h - 0.35, c.z)))
			if h > max_h * 0.72:
				var sp_h := rng.randf_range(10.0, 22.0)
				spire_xforms.append(Transform3D(rot.scaled_local(Vector3(0.45, sp_h, 0.45)), Vector3(c.x, top_y + sp_h * 0.5, c.z)))
				accent_batches[a_idx].append(Transform3D(rot.scaled_local(Vector3(0.95, 0.95, 0.95)), Vector3(c.x, top_y + sp_h + 0.3, c.z)))

	_add_multimesh("BuildingPodiums", box_mesh, podium_mat, podium_xforms, false)
	_add_multimesh("BuildingLedges", box_mesh, roof_mat, ledge_xforms, false)
	_add_multimesh("BuildingACUnits", box_mesh, roof_mat, ac_xforms, false)
	_add_multimesh("BuildingSpires", box_mesh, roof_mat, spire_xforms, false)

	var m_idx := 0
	for mat in facade_batches.keys():
		var batch: Array = facade_batches[mat]
		var typed: Array[Transform3D] = []
		for t in batch:
			typed.append(t)
		_add_multimesh("BuildingTowers_%d" % m_idx, box_mesh, mat, typed, true)
		m_idx += 1

	for a_idx in accent_batches.size():
		var arr: Array = accent_batches[a_idx]
		if arr.is_empty():
			continue
		var typed_a: Array[Transform3D] = []
		for t in arr:
			typed_a.append(t)
		_add_multimesh("BuildingNeon_%d" % a_idx, box_mesh, accent_mats[a_idx], typed_a, false)


## Layered stylized trees placed cheaply via MultiMeshInstance3D.
func _spawn_stylized_trees(positions: Array[Vector3], foliage_color: Color, seed_val: int = 808) -> void:
	if positions.is_empty():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var trunk_xforms: Array[Transform3D] = []
	var canopy_low_xforms: Array[Transform3D] = []
	var canopy_top_xforms: Array[Transform3D] = []

	for p in positions:
		var s := rng.randf_range(0.85, 1.45)
		trunk_xforms.append(Transform3D(Basis.IDENTITY.scaled(Vector3(0.45 * s, 3.2 * s, 0.45 * s)), p + Vector3.UP * (1.6 * s)))
		canopy_low_xforms.append(Transform3D(Basis.IDENTITY.scaled(Vector3(2.4 * s, 4.2 * s, 2.4 * s)), p + Vector3.UP * (4.4 * s)))
		canopy_top_xforms.append(Transform3D(Basis.IDENTITY.scaled(Vector3(1.6 * s, 3.6 * s, 1.6 * s)), p + Vector3.UP * (6.8 * s)))

	var trunk_mat := StandardMaterial3D.new()
	trunk_mat.albedo_color = Color("#4A3728")
	trunk_mat.roughness = 0.92
	var foliage_mat := StandardMaterial3D.new()
	foliage_mat.albedo_color = foliage_color
	foliage_mat.roughness = 0.88

	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.4
	cyl.bottom_radius = 0.5
	cyl.height = 1.0
	cyl.radial_segments = 6

	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 1.0
	cone.height = 1.0
	cone.radial_segments = 7

	_add_multimesh("TreeTrunks", cyl, trunk_mat, trunk_xforms, false)
	_add_multimesh("TreeCanopyLow", cone, foliage_mat, canopy_low_xforms, false)
	_add_multimesh("TreeCanopyTop", cone, foliage_mat, canopy_top_xforms, false)


## Distant mountain/mesa silhouette ring to ground every horizon cinematically.
func _spawn_horizon_ridge(center: Vector3, radius: float, count: int, ridge_color: Color, min_h: float, max_h: float, seed_val: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var xforms: Array[Transform3D] = []
	for i in count:
		var ang := TAU * float(i) / float(count) + rng.randf_range(-0.06, 0.06)
		var r := radius * rng.randf_range(0.92, 1.12)
		var pos := center + Vector3(cos(ang) * r, -1.0, sin(ang) * r)
		var h := rng.randf_range(min_h, max_h)
		var w := rng.randf_range(radius * 0.22, radius * 0.40)
		var d := rng.randf_range(radius * 0.14, radius * 0.26)
		if not _is_scenery_clear(pos, maxf(w, d) * 1.2):
			continue
		xforms.append(Transform3D(Basis(Vector3.UP, -ang).scaled_local(Vector3(w, h, d)), Vector3(pos.x, 0.0, pos.z)))

	var ridge_mesh := _make_jagged_ridge_mesh(seed_val)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = ridge_color.lerp(Color.WHITE, 0.55)
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.96
	_add_multimesh("HorizonRidge", ridge_mesh, mat, xforms, false)


func _make_jagged_ridge_mesh(seed_value: int) -> ArrayMesh:
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = 0.85
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 4
	noise.fractal_gain = 0.48
	noise.fractal_lacunarity = 2.1
	var ring_radii := PackedFloat32Array([1.0, 0.78, 0.54, 0.30, 0.10])
	var ring_heights := PackedFloat32Array([0.0, 0.22, 0.47, 0.73, 0.91])
	var ring_points: Array[PackedVector3Array] = []
	var radial_count := 12
	for ring_i in ring_radii.size():
		var ring := PackedVector3Array()
		for i in radial_count:
			var angle := TAU * float(i) / float(radial_count) + float(ring_i % 2) * 0.09
			var base_x := cos(angle) * ring_radii[ring_i]
			var base_z := sin(angle) * ring_radii[ring_i]
			var broad := noise.get_noise_2d(base_x * 2.8 + float(seed_value), base_z * 2.8)
			var detail := noise.get_noise_2d(base_x * 8.0, base_z * 8.0 + float(seed_value))
			var radius_scale := 1.0 + broad * 0.12 + detail * 0.035
			var y := ring_heights[ring_i]
			if ring_i > 0:
				y += broad * 0.075 + detail * 0.025
			ring.append(Vector3(base_x * radius_scale, y, base_z * radius_scale))
		ring_points.append(ring)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ring_i in ring_points.size() - 1:
		for i in radial_count:
			var next_i := (i + 1) % radial_count
			var a := ring_points[ring_i][i]
			var b := ring_points[ring_i][next_i]
			var c := ring_points[ring_i + 1][i]
			var d := ring_points[ring_i + 1][next_i]
			_append_ridge_triangle(st, a, c, b, noise, seed_value)
			_append_ridge_triangle(st, b, c, d, noise, seed_value)
	var peak := Vector3(noise.get_noise_2d(float(seed_value), 2.0) * 0.06, 1.0, noise.get_noise_2d(2.0, float(seed_value)) * 0.06)
	for i in radial_count:
		_append_ridge_triangle(st, ring_points[ring_points.size() - 1][i], peak, ring_points[ring_points.size() - 1][(i + 1) % radial_count], noise, seed_value)
	st.generate_normals()
	return st.commit() as ArrayMesh


func _append_ridge_triangle(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, noise: FastNoiseLite, seed_value: int) -> void:
	for vertex: Vector3 in [a, b, c]:
		var variation := noise.get_noise_2d(vertex.x * 9.0 + float(seed_value), vertex.z * 9.0)
		var band := fposmod(vertex.y * 6.5 + variation * 0.28, 1.0)
		var rock_color := Color("#6B5942")
		if vertex.y < 0.20:
			rock_color = Color("#675440") if variation > 0.0 else Color("#4C4937")
		elif band < 0.18:
			rock_color = Color("#4A4238")
		elif vertex.y > 0.82:
			rock_color = Color("#9C886A")
		st.set_color(rock_color)
		st.add_vertex(vertex)


func _spawn_chevron_signs(pts: PackedVector3Array, closed: bool, offset_dist: float, min_turn_deg: float, accent_color: Color) -> void:
	var n := pts.size()
	var seg_count := n if closed else (n - 2)
	if n < 3:
		return
	var board_mat := StandardMaterial3D.new()
	board_mat.albedo_color = Color("#111827")
	board_mat.roughness = 0.55
	var glow_mat := StandardMaterial3D.new()
	glow_mat.albedo_color = accent_color
	glow_mat.emission_enabled = true
	glow_mat.emission = accent_color
	glow_mat.emission_energy_multiplier = 2.6

	var post_xforms: Array[Transform3D] = []
	var board_xforms: Array[Transform3D] = []
	var stripe_xforms: Array[Transform3D] = []

	var threshold := deg_to_rad(min_turn_deg)
	var start_i := 0 if closed else 1
	for i in range(start_i, seg_count):
		var prev_p := pts[(i - 1 + n) % n]
		var curr_p := pts[i]
		var next_p := pts[(i + 1) % n]
		var d_in := Vector3(curr_p.x - prev_p.x, 0.0, curr_p.z - prev_p.z)
		var d_out := Vector3(next_p.x - curr_p.x, 0.0, next_p.z - curr_p.z)
		if d_in.length_squared() < 0.01 or d_out.length_squared() < 0.01:
			continue
		d_in = d_in.normalized()
		d_out = d_out.normalized()
		var cross_y := d_in.cross(d_out).y
		var angle := acos(clampf(d_in.dot(d_out), -1.0, 1.0))
		if angle < threshold:
			continue
		var right := d_in.cross(Vector3.UP).normalized()
		var outer_side := -1.0 if cross_y > 0.0 else 1.0
		var sign_pos := curr_p + right * (outer_side * offset_dist)
		var rot := Basis(Vector3.UP, atan2(-d_in.x, -d_in.z))

		post_xforms.append(Transform3D(rot.scaled_local(Vector3(0.16, 1.7, 0.16)), sign_pos + Vector3.UP * 0.85))
		board_xforms.append(Transform3D(rot.scaled_local(Vector3(2.4, 1.35, 0.22)), sign_pos + Vector3.UP * 2.1))
		var tilt := deg_to_rad(28.0 if cross_y > 0.0 else -28.0)
		for k: float in [-0.65, 0.65]:
			var s_rot := rot * Basis(Vector3.FORWARD, tilt)
			var s_pos := sign_pos + rot * Vector3(k, 2.1, 0.08)
			stripe_xforms.append(Transform3D(s_rot.scaled_local(Vector3(0.42, 0.96, 0.24)), s_pos))

	var box_mesh := BoxMesh.new()
	box_mesh.size = Vector3.ONE
	_add_multimesh("ChevronPosts", box_mesh, _barrier_mat, post_xforms, false)
	_add_multimesh("ChevronBoards", box_mesh, board_mat, board_xforms, false)
	_add_multimesh("ChevronArrows", box_mesh, glow_mat, stripe_xforms, false)


func _add_multimesh(batch_name: String, mesh: Mesh, material: Material, transforms: Array[Transform3D], cast_shadows: bool = false) -> MultiMeshInstance3D:
	if transforms.is_empty():
		return null
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
	var exact_aabb: AABB = _transform_aabb(transforms[0], mesh.get_aabb())
	for i in range(1, transforms.size()):
		exact_aabb = exact_aabb.merge(_transform_aabb(transforms[i], mesh.get_aabb()))
	mm.custom_aabb = exact_aabb.grow(25.0)
	var inst := MultiMeshInstance3D.new()
	inst.name = batch_name
	inst.multimesh = mm
	inst.extra_cull_margin = 10.0
	if material != null:
		inst.material_override = material
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if (cast_shadows and DisplayServer.get_name() != "headless") else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(inst)
	return inst


func _transform_aabb(xf: Transform3D, local_aabb: AABB) -> AABB:
	var out := AABB()
	var first := true
	for xx in [local_aabb.position.x, local_aabb.end.x]:
		for yy in [local_aabb.position.y, local_aabb.end.y]:
			for zz in [local_aabb.position.z, local_aabb.end.z]:
				var p := xf * Vector3(xx, yy, zz)
				if first:
					out = AABB(p, Vector3.ZERO)
					first = false
				else:
					out = out.expand(p)
	return out


func _distance_to_building_footprints(wx: float, wz: float) -> float:
	if _building_footprints.is_empty():
		return 99999.0
	var best := 99999.0
	for rect in _building_footprints:
		var cx := clampf(wx, rect.position.x, rect.end.x)
		var cz := clampf(wz, rect.position.y, rect.end.y)
		var d := Vector2(wx - cx, wz - cz).length()
		if d < best:
			best = d
	return best


## Continuous multi-layered fBM-sculpted natural mountain ranges framing both sides
## and wrapping behind both Start and Finish ends, strictly masked outside the road corridor.
func _spawn_mountain_ranges(
	pts: PackedVector3Array,
	base_color: Color,
	peak_color: Color,
	seed_val: int,
	max_height: float = 145.0,
	with_pines: bool = true
) -> void:
	if pts.size() < 2:
		return

	var min_x := INF
	var max_x := -INF
	var min_z := INF
	var max_z := -INF
	for p in pts:
		min_x = minf(min_x, p.x)
		max_x = maxf(max_x, p.x)
		min_z = minf(min_z, p.z)
		max_z = maxf(max_z, p.z)

	var pad := 340.0
	min_x -= pad
	max_x += pad
	min_z -= pad
	max_z += pad

	var step_x := maxf(24.0, (max_x - min_x) / 52.0)
	var step_z := maxf(24.0, (max_z - min_z) / 140.0)
	var nx := clampi(int(ceil((max_x - min_x) / step_x)), 16, 64)
	var nz := clampi(int(ceil((max_z - min_z) / step_z)), 16, 160)
	var dx := (max_x - min_x) / float(nx)
	var dz := (max_z - min_z) / float(nz)

	var noise_broad := FastNoiseLite.new()
	noise_broad.seed = seed_val
	noise_broad.frequency = 0.0042
	noise_broad.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise_broad.fractal_octaves = 5
	noise_broad.fractal_gain = 0.52

	var noise_ridge := FastNoiseLite.new()
	noise_ridge.seed = seed_val + 17
	noise_ridge.frequency = 0.0058
	noise_ridge.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	noise_ridge.fractal_octaves = 4

	var noise_detail := FastNoiseLite.new()
	noise_detail.seed = seed_val + 53
	noise_detail.frequency = 0.025

	# Strictly outside road + shoulder + barrier + 24m corridor, AND outside all building footprints
	var corridor_safe := shoulder_half_width + 24.0
	var heights := PackedFloat32Array()
	heights.resize((nx + 1) * (nz + 1))

	for iz in nz + 1:
		var wz := min_z + float(iz) * dz
		for ix in nx + 1:
			var wx := min_x + float(ix) * dx
			var d := _distance_to_path_2d(Vector2(wx, wz))
			var d_bldg := _distance_to_building_footprints(wx, wz)
			var y := -0.45
			if d > corridor_safe and d_bldg > 14.0:
				var t_road := clampf((d - corridor_safe) / 72.0, 0.0, 1.0)
				var t_bldg := clampf((d_bldg - 14.0) / 24.0, 0.0, 1.0)
				var t := minf(t_road, t_bldg)
				var mask := t * t * (3.0 - 2.0 * t)
				var fbm := noise_broad.get_noise_2d(wx, wz) * 0.5 + 0.5
				var ridge := clampf(noise_ridge.get_noise_2d(wx, wz), 0.0, 1.0)
				var det := noise_detail.get_noise_2d(wx, wz) * 4.0
				y = (fbm * 0.45 + ridge * 0.55) * max_height * mask + det * mask
				y = maxf(y, -0.25)
			heights[iz * (nx + 1) + ix] = y

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for iz in nz:
		for ix in nx:
			var i00 := iz * (nx + 1) + ix
			var i10 := i00 + 1
			var i01 := (iz + 1) * (nx + 1) + ix
			var i11 := i01 + 1
			var h00 := heights[i00]
			var h10 := heights[i10]
			var h01 := heights[i01]
			var h11 := heights[i11]
			# Skip flat interior road cells to save triangles
			if h00 <= -0.35 and h10 <= -0.35 and h01 <= -0.35 and h11 <= -0.35:
				continue
			var x0 := min_x + float(ix) * dx
			var x1 := x0 + dx
			var z0 := min_z + float(iz) * dz
			var z1 := z0 + dz
			var p00 := Vector3(x0, h00, z0)
			var p10 := Vector3(x1, h10, z0)
			var p01 := Vector3(x0, h01, z1)
			var p11 := Vector3(x1, h11, z1)
			_emit_mountain_tri(st, p00, p10, p11, base_color, peak_color, noise_detail)
			_emit_mountain_tri(st, p00, p11, p01, base_color, peak_color, noise_detail)

	st.generate_normals()
	var m_inst := MeshInstance3D.new()
	m_inst.name = "MountainRanges"
	m_inst.mesh = st.commit()
	var m_mat := StandardMaterial3D.new()
	m_mat.albedo_color = Color.WHITE
	m_mat.vertex_color_use_as_albedo = true
	m_mat.roughness = 0.94
	m_mat.metallic = 0.02
	m_inst.material_override = m_mat
	m_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m_inst)

	# Grounded boulders & pine/shrub clusters outside the barriers
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val + 99
	var boulder_xforms: Array[Transform3D] = []
	var tree_positions: Array[Vector3] = []
	for iz in range(1, nz, 2):
		var wz := min_z + float(iz) * dz + rng.randf_range(-dz * 0.4, dz * 0.4)
		for ix in range(1, nx, 2):
			var wx := min_x + float(ix) * dx + rng.randf_range(-dx * 0.4, dx * 0.4)
			var d := _distance_to_path_2d(Vector2(wx, wz))
			if d < shoulder_half_width + 6.0 or d > 220.0:
				continue
			var h_idx := iz * (nx + 1) + ix
			var hy := maxf(0.0, heights[h_idx])
			if hy > 45.0:
				continue
			var roll := rng.randf()
			if roll < 0.35:
				var bs := rng.randf_range(1.2, 3.8)
				boulder_xforms.append(Transform3D(
					Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled_local(Vector3(bs * 1.2, bs * 0.75, bs)),
					Vector3(wx, hy + bs * 0.25, wz)
				))
			elif with_pines and roll < 0.72 and d >= shoulder_half_width + 12.0:
				tree_positions.append(Vector3(wx, hy, wz))

	if not boulder_xforms.is_empty():
		var b_mesh := SphereMesh.new()
		b_mesh.radial_segments = 7
		b_mesh.rings = 4
		var b_mat := StandardMaterial3D.new()
		b_mat.albedo_color = base_color.lerp(Color("#475569"), 0.45)
		b_mat.roughness = 0.92
		_add_multimesh("TerrainBoulders", b_mesh, b_mat, boulder_xforms, false)

	if with_pines and not tree_positions.is_empty():
		_spawn_stylized_trees(tree_positions, base_color.lerp(Color("#1E3A2F"), 0.65), seed_val + 101)


func _emit_mountain_tri(
	st: SurfaceTool,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	base_color: Color,
	peak_color: Color,
	detail: FastNoiseLite
) -> void:
	for v: Vector3 in [a, b, c]:
		var n := detail.get_noise_2d(v.x, v.z)
		var elev := clampf(v.y / 115.0, 0.0, 1.0)
		var strata := fposmod(v.y * 0.14 + n * 0.45, 1.0)
		var col := base_color.lerp(peak_color, elev)
		if strata < 0.22 and v.y > 4.0:
			col = col.darkened(0.24)
		elif strata > 0.82 and v.y > 12.0:
			col = col.lightened(0.14)
		st.set_color(col)
		st.add_vertex(v)


func _is_index_in_ranges(idx: int, ranges: Array[Vector2i]) -> bool:
	for r in ranges:
		if idx >= r.x and idx <= r.y:
			return true
	return false


## Builds a smooth, grounded wedged jump ramp with glowing side guide strips.
func _build_track_ramp(
	pos: Vector3,
	fwd: Vector3,
	width: float = 7.5,
	length: float = 16.0,
	height: float = 1.65,
	accent_color: Color = Color("#38BDF8")
) -> void:
	var f := Vector3(fwd.x, 0.0, fwd.z).normalized()
	var right := f.cross(Vector3.UP).normalized()
	var yaw := atan2(-f.x, -f.z)

	var ramp_root := StaticBody3D.new()
	ramp_root.name = "TrackRamp"
	ramp_root.position = pos
	ramp_root.rotation.y = yaw
	ramp_root.collision_layer = 1
	ramp_root.collision_mask = 1
	add_child(ramp_root)

	var hw := width * 0.5
	var hl := length * 0.5
	# Wedge vertices in local space: -Z is forward (high end), +Z is entry (y=0)
	var v_fl := Vector3(-hw, height, -hl)
	var v_fr := Vector3(hw, height, -hl)
	var v_bl := Vector3(-hw, 0.0, hl)
	var v_br := Vector3(hw, 0.0, hl)
	var v_bfl := Vector3(-hw, 0.0, -hl)
	var v_bfr := Vector3(hw, 0.0, -hl)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Top slope
	st.add_vertex(v_bl); st.add_vertex(v_br); st.add_vertex(v_fr)
	st.add_vertex(v_bl); st.add_vertex(v_fr); st.add_vertex(v_fl)
	# Back vertical face
	st.add_vertex(v_bfl); st.add_vertex(v_fl); st.add_vertex(v_fr)
	st.add_vertex(v_bfl); st.add_vertex(v_fr); st.add_vertex(v_bfr)
	# Left side
	st.add_vertex(v_bl); st.add_vertex(v_fl); st.add_vertex(v_bfl)
	# Right side
	st.add_vertex(v_br); st.add_vertex(v_bfr); st.add_vertex(v_fr)
	st.index()
	st.generate_normals()
	var mesh := st.commit()

	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _asphalt_mat
	ramp_root.add_child(mi)

	var col := CollisionShape3D.new()
	col.shape = mesh.create_convex_shape()
	ramp_root.add_child(col)

	# Glowing chevron guide strips on left/right edges of the ramp
	var strip_mat := StandardMaterial3D.new()
	strip_mat.albedo_color = accent_color
	strip_mat.emission_enabled = true
	strip_mat.emission = accent_color
	strip_mat.emission_energy_multiplier = 2.4
	var slope_len := sqrt(length * length + height * height)
	var pitch_ang := atan2(height, length)
	for side: float in [-1.0, 1.0]:
		var strip := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.24, 0.08, slope_len)
		bm.material = strip_mat
		strip.mesh = bm
		strip.position = Vector3(side * (hw - 0.22), height * 0.5 + 0.04, 0.0)
		strip.rotation.x = pitch_ang
		ramp_root.add_child(strip)


## Builds a split-route alternate lane branching off path_points[start_idx..end_idx].
## Must be called after path_points is populated and before/alongside _build_ribbon_guardrails
## (pass Vector2i(start_idx, end_idx) to skip_ranges_left/right so the split mouth is open!).
func _build_split_route_branch(
	start_idx: int,
	end_idx: int,
	side: float,
	lateral_offset: float,
	alt_half_width: float,
	accent_color: Color,
	with_ramp: bool = false,
	branch_label: String = "SHORTCUT"
) -> void:
	var n := path_points.size()
	if start_idx < 2 or end_idx >= n - 2 or end_idx <= start_idx + 3:
		return

	var alt_pts := PackedVector3Array()
	var span := end_idx - start_idx
	for k in range(span + 1):
		var idx := start_idx + k
		var p := path_points[idx]
		var fwd := (path_points[mini(idx + 1, n - 1)] - path_points[maxi(idx - 1, 0)]).normalized()
		var right := fwd.cross(Vector3.UP).normalized()
		var t := float(k) / float(span)
		var blend := sin(t * PI)
		blend = pow(blend, 0.72)
		alt_pts.append(p + right * (side * lateral_offset * blend))

	_alt_paths.append({"points": alt_pts, "half_width": alt_half_width})
	_build_ribbon_mesh(alt_pts, alt_half_width + 2.2, -0.015, _shoulder_mat, false, 0.04)
	_build_ribbon_mesh(alt_pts, alt_half_width, 0.005, _asphalt_mat, false, 0.06)
	_build_road_markings(alt_pts, alt_half_width, false, false)

	# Outer guardrail sealing the outer edge of the alternate lane
	var outer_off := alt_half_width + 2.6
	_add_swept_barrier_surface(alt_pts, outer_off, side, 1.25, false, [0, 1, 2, 4, 5], _barrier_mat, "SplitBarrierWall_%s" % branch_label)
	_add_swept_barrier_surface(alt_pts, outer_off, side, 1.25, false, [3], _barrier_cap_mat, "SplitBarrierCap_%s" % branch_label)

	var barriers := StaticBody3D.new()
	barriers.name = "SplitGuardrail_%s" % branch_label
	barriers.collision_layer = 1
	barriers.collision_mask = 1
	add_child(barriers)
	for i in range(alt_pts.size() - 1):
		var a := alt_pts[i]
		var b := alt_pts[i + 1]
		var delta := b - a
		delta.y = 0.0
		var seg_len := delta.length()
		if seg_len < 0.5:
			continue
		var fwd := delta / seg_len
		var right := fwd.cross(Vector3.UP).normalized()
		var mid := (a + b) * 0.5
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(0.68, 1.8, seg_len + 0.4)
		col.shape = box
		col.position = mid + right * (side * outer_off) + Vector3.UP * 0.65
		col.rotation.y = atan2(-fwd.x, -fwd.z)
		barriers.add_child(col)

	# Optional jump ramp in the middle of the split lane
	if with_ramp:
		var mid_i := alt_pts.size() / 2
		var r_pos := alt_pts[mid_i]
		var r_fwd := (alt_pts[mini(mid_i + 1, alt_pts.size() - 1)] - alt_pts[maxi(mid_i - 1, 0)]).normalized()
		_build_track_ramp(r_pos, r_fwd, alt_half_width * 1.45, 16.0, 1.55, accent_color)

	# Glowing overhead/roadside split chevron sign well ahead of the split entry
	var warn_idx := maxi(1, start_idx - 3)
	var warn_pos := path_points[warn_idx]
	var warn_fwd := (path_points[mini(warn_idx + 1, n - 1)] - warn_pos).normalized()
	_build_split_chevron_sign(warn_pos, warn_fwd, side, accent_color, branch_label)

	# Reactive water barriers at split entry nose (forgiving, non-brick-wall)
	var nose_idx := start_idx + 2
	if nose_idx < alt_pts.size() + start_idx:
		var nose_p := (path_points[nose_idx] + alt_pts[2]) * 0.5
		var nose_fwd := (path_points[mini(nose_idx + 1, n - 1)] - path_points[nose_idx]).normalized()
		var wb := REACTIVE_PROP_SCRIPT.new()
		wb.set("kind", REACTIVE_PROP_SCRIPT.PropKind.WATER_BARRIER)
		wb.position = nose_p
		wb.rotation.y = atan2(-nose_fwd.x, -nose_fwd.z)
		add_child(wb)


func _build_split_chevron_sign(pos: Vector3, fwd: Vector3, side: float, accent_color: Color, label_text: String) -> void:
	var f := Vector3(fwd.x, 0.0, fwd.z).normalized()
	var right := f.cross(Vector3.UP).normalized()
	var yaw := atan2(-f.x, -f.z)

	var sign_root := Node3D.new()
	sign_root.name = "SplitSign_%s" % label_text
	sign_root.position = pos + right * (side * (road_half_width + 1.2))
	sign_root.rotation.y = yaw
	add_child(sign_root)

	var pole_mat := StandardMaterial3D.new()
	pole_mat.albedo_color = Color("#334155")
	pole_mat.metallic = 0.6

	var pole := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(0.24, 5.2, 0.24)
	pm.material = pole_mat
	pole.mesh = pm
	pole.position.y = 2.6
	sign_root.add_child(pole)

	var glow_mat := StandardMaterial3D.new()
	glow_mat.albedo_color = accent_color
	glow_mat.emission_enabled = true
	glow_mat.emission = accent_color
	glow_mat.emission_energy_multiplier = 2.8

	var board := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(4.2, 1.35, 0.22)
	bm.material = glow_mat
	board.mesh = bm
	board.position = Vector3(-side * 1.4, 4.7, 0.0)
	sign_root.add_child(board)

	var lbl := Label3D.new()
	lbl.text = ">> %s >>" % label_text if side > 0.0 else "<< %s <<" % label_text
	lbl.font_size = 56
	lbl.pixel_size = 0.012
	lbl.modulate = Color("#0F172A")
	lbl.position = Vector3(-side * 1.4, 4.7, 0.14)
	sign_root.add_child(lbl)


## Spawns lightweight sleeping RigidBody3D props along the roadside shoulders.
func _spawn_reactive_props(
	pts: PackedVector3Array,
	closed: bool,
	lateral_offset: float,
	stride: int = 7,
	seed_val: int = 909
) -> void:
	var n := pts.size()
	if n < 6:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var start_i := 4 if not closed else 3
	var end_i := (n - 5) if not closed else (n - 2)
	for i in range(start_i, end_i, stride):
		var p := pts[i]
		var fwd := (pts[(i + 1) % n] - p).normalized()
		var right := fwd.cross(Vector3.UP).normalized()
		var side := -1.0 if (i / stride) % 2 == 0 else 1.0
		var prop_pos := p + right * (side * lateral_offset)
		if _distance_to_path_2d(Vector2(prop_pos.x, prop_pos.z)) < road_half_width + 1.35:
			continue
		if not _is_scenery_clear(prop_pos, 1.5):
			continue
		var prop := REACTIVE_PROP_SCRIPT.new()
		var roll := rng.randi_range(0, 3)
		prop.set("kind", roll)
		prop.position = prop_pos
		prop.rotation.y = atan2(-fwd.x, -fwd.z)
		add_child(prop)
