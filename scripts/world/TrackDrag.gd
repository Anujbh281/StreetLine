extends BaseTrack
class_name TrackDrag

## Dedicated 4-lane straight Drag Strip with dynamic SHORT (300m) / MEDIUM (500m) / LONG (900m)
## finish gantry repositioning, stadium lighting, grandstands, distant skyline & Christmas Tree.

var drag_distance_m: float = 500.0
var _tree_lights: Array[MeshInstance3D] = []
var _tree_mats: Array[StandardMaterial3D] = []
var _finish_gantry: Node3D


func _build_track_geometry() -> void:
	track_id = "drag"
	is_closed_loop = false
	road_half_width = 11.5
	shoulder_half_width = 15.0
	building_emission_energy = 1.2
	building_accent_palette = [Color("#FB7185"), Color("#38BDF8"), Color("#FACC15")]

	var preset := RaceConfig.get_drag_preset(RaceConfig.selected_drag_length)
	drag_distance_m = float(preset["distance_m"])

	_setup_sky_environment(
		Color("#141530"),
		Color("#EC4899"),
		Color("#111020"),
		Color("#FED7AA"),
		1.30,
		Vector3(-18.0, -52.0, 0.0),
		0.74,
		true,
		Color("#5B2168"),
		0.0014
	)
	_build_flat_ground(1200.0, Color("#151525"))

	var total_strip := drag_distance_m + 240.0
	var pts: Array[Vector3] = [
		Vector3(0.0, 0.0, 110.0),
		Vector3(0.0, 0.0, -total_strip),
	]
	path_points = _sample_polyline_subdivided(pts, 40.0)

	_build_ribbon_mesh(path_points, shoulder_half_width, -0.02, _shoulder_mat, false, 0.05)
	_build_ribbon_mesh(path_points, road_half_width, 0.00, _asphalt_mat, false, 0.08)

	# 4 parallel lane divider lines + white edges
	for lx: float in [-5.6, 0.0, 5.6]:
		var l_pts := PackedVector3Array([Vector3(lx, 0.015, 110.0), Vector3(lx, 0.015, -total_strip)])
		_build_ribbon_mesh(l_pts, 0.12, 0.015, _dash_line_mat, false, 0.12)
	for ex: float in [-(road_half_width - 0.5), (road_half_width - 0.5)]:
		var e_pts := PackedVector3Array([Vector3(ex, 0.015, 110.0), Vector3(ex, 0.015, -total_strip)])
		_build_ribbon_mesh(e_pts, 0.16, 0.015, _line_mat, false, 0.08)

	_build_ribbon_guardrails(path_points, shoulder_half_width + 0.5, false, false, -1.0, 1.4, Color("#FB7185"))
	_spawn_streetlights(path_points, false, shoulder_half_width + 1.1, 2, Color("#FCE7F3"), 9.2, false)

	finish_position = Vector3(0.0, 0.0, -drag_distance_m)
	finish_forward = Vector3.FORWARD
	_build_gantry_arch(Vector3(0.0, 0.0, 0.0), Vector3.FORWARD, road_half_width * 2.0, Color("#FB7185"), false, "StagingGantry")
	_build_christmas_tree(Vector3(0.0, 0.0, -6.5))

	_finish_gantry = _build_gantry_arch(finish_position, Vector3.FORWARD, road_half_width * 2.0, Color("#2DD4BF"), true, "FinishGantry")

	# Distance marker boards every 100m
	var d := 100
	while d <= int(drag_distance_m):
		var lbl := Label3D.new()
		lbl.text = "%dM" % d
		lbl.font_size = 72
		lbl.pixel_size = 0.018
		lbl.modulate = Color("#FACC15") if d == int(drag_distance_m) else Color("#E2E8F0")
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.position = Vector3(-shoulder_half_width - 2.6, 3.4, -float(d))
		add_child(lbl)
		var lbl_r := lbl.duplicate() as Label3D
		lbl_r.position = Vector3(shoulder_half_width + 2.6, 3.4, -float(d))
		add_child(lbl_r)
		d += 100

	# Layered stadium grandstands with glowing roof fascia
	var stand_mat := StandardMaterial3D.new()
	stand_mat.albedo_color = Color("#1F1B33")
	stand_mat.roughness = 0.78
	var trim_mat := StandardMaterial3D.new()
	trim_mat.albedo_color = Color("#FB7185")
	trim_mat.emission_enabled = true
	trim_mat.emission = Color("#FB7185")
	trim_mat.emission_energy_multiplier = 2.0
	for z_pos: float in [-80.0, -240.0, -400.0, -560.0]:
		if absf(z_pos) > drag_distance_m + 40.0:
			continue
		for side: float in [-1.0, 1.0]:
			var stand := MeshInstance3D.new()
			var sm := BoxMesh.new()
			sm.size = Vector3(13.0, 8.8, 70.0)
			stand.mesh = sm
			stand.material_override = stand_mat
			stand.position = Vector3(side * (shoulder_half_width + 12.0), 4.4, z_pos)
			add_child(stand)

			var roof := MeshInstance3D.new()
			var rm := BoxMesh.new()
			rm.size = Vector3(15.5, 0.55, 72.0)
			roof.mesh = rm
			roof.material_override = _barrier_cap_mat
			roof.position = Vector3(side * (shoulder_half_width + 11.0), 9.0, z_pos)
			add_child(roof)

			var strip := MeshInstance3D.new()
			var strm := BoxMesh.new()
			strm.size = Vector3(0.45, 0.35, 71.0)
			strip.mesh = strm
			strip.material_override = trim_mat
			strip.position = Vector3(side * (shoulder_half_width + 3.4), 9.0, z_pos)
			add_child(strip)

	# Distant skyline flanking the finish horizon
	var sky_towers: Array[Vector3] = []
	for i in 12:
		var ang := lerpf(-PI * 0.85, -PI * 0.15, float(i) / 11.0)
		sky_towers.append(Vector3(cos(ang) * 280.0, 0.0, -drag_distance_m - 120.0 + sin(ang) * 140.0))
	_spawn_city_blocks(
		sky_towers,
		[Color("#1E1B3A"), Color("#2B1C42"), Color("#19253F")],
		35.0,
		98.0,
		505
	)

	checkpoint_indices = [path_points.size() - 1]
	_build_spawn_grid(Vector3(0.0, 0.0, 4.5), Vector3.FORWARD, 5.2, 0.0, true)
	var end_block_w := (shoulder_half_width + 1.1) * 2.0
	_build_open_end_blocker(Vector3(0.0, 0.0, 16.0), Vector3.FORWARD, end_block_w, "StartStagingBlock")
	_build_open_end_blocker(Vector3(0.0, 0.0, -drag_distance_m - 245.0), Vector3.FORWARD, end_block_w, "RunoffEndBlock")
	_spawn_mountain_ranges(path_points, Color("#1D1938"), Color("#4B3F72"), 506, 130.0, false)


func _build_christmas_tree(pos: Vector3) -> void:
	var tree_root := Node3D.new()
	tree_root.name = "ChristmasTree"
	tree_root.position = pos
	add_child(tree_root)

	var frame_mat := StandardMaterial3D.new()
	frame_mat.albedo_color = Color("#0F172A")
	var frame := MeshInstance3D.new()
	var fm := BoxMesh.new()
	fm.size = Vector3(2.8, 1.05, 0.65)
	frame.mesh = fm
	frame.material_override = frame_mat
	frame.position = Vector3(0.0, 5.9, 0.0)
	tree_root.add_child(frame)

	var base_colors := [Color("#EF4444"), Color("#F59E0B"), Color("#F59E0B"), Color("#22C55E")]
	var sphere := SphereMesh.new()
	sphere.radius = 0.28
	sphere.height = 0.56
	_tree_lights.clear()
	_tree_mats.clear()
	for i in 4:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = base_colors[i].darkened(0.68)
		mat.emission_enabled = true
		mat.emission = base_colors[i]
		mat.emission_energy_multiplier = 0.1
		var bulb := MeshInstance3D.new()
		bulb.mesh = sphere
		bulb.material_override = mat
		bulb.position = Vector3(-0.96 + float(i) * 0.64, 5.9, 0.36)
		tree_root.add_child(bulb)
		_tree_lights.append(bulb)
		_tree_mats.append(mat)


func set_drag_tree_stage(stage: int) -> void:
	if _tree_mats.size() < 4:
		return
	var active_colors := [Color("#EF4444"), Color("#FACC15"), Color("#FACC15"), Color("#22C55E")]
	for i in 4:
		var lit := false
		if stage == 1 and i == 0:
			lit = true
		elif stage == 2 and i == 1:
			lit = true
		elif stage == 3 and (i == 1 or i == 2):
			lit = true
		elif stage >= 4 and i == 3:
			lit = true
		_tree_mats[i].albedo_color = active_colors[i] if lit else active_colors[i].darkened(0.75)
		_tree_mats[i].emission_energy_multiplier = 4.2 if lit else 0.08
