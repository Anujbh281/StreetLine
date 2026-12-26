extends "res://scripts/world/BaseTrack.gd"
class_name TrackCanyon

## Dramatic Golden-Hour A -> B canyon ridge sprint (~1.6 km) with sweeping S-curves,
## long overtaking straights, ochre cliff mesas, pine trees & warm amber reflectors.

func _build_track_geometry() -> void:
	track_id = "canyon"
	is_closed_loop = false
	road_half_width = 10.0
	shoulder_half_width = 13.8
	building_emission_energy = 0.55
	building_accent_palette = [Color("#F59E0B"), Color("#FB923C")]

	_setup_sky_environment(
		Color("#2A4B8D"),
		Color("#F59E0B"),
		Color("#42281D"),
		Color("#FFD699"),
		1.72,
		Vector3(-19.0, -56.0, 0.0),
		0.78,
		true,
		Color("#D98245"),
		0.0013
	)

	# Warm orange-gold rumble curbs matching sunset desert cliffs
	_curb_red_mat = StandardMaterial3D.new()
	_curb_red_mat.albedo_color = Color("#EA580C")
	_curb_red_mat.roughness = 0.72

	var waypoints: Array[Vector3] = [
		Vector3(0.0, 0.0, 0.0),
		Vector3(0.0, 0.0, -240.0),
		Vector3(-90.0, 0.0, -420.0),
		Vector3(-175.0, 0.0, -610.0),
		Vector3(-60.0, 0.0, -790.0),
		Vector3(110.0, 0.0, -950.0),
		Vector3(165.0, 0.0, -1150.0),
		Vector3(50.0, 0.0, -1350.0),
		Vector3(-45.0, 0.0, -1550.0),
		Vector3(-45.0, 0.0, -1780.0),
	]
	path_points = _extend_open_path_runoffs(_sample_rounded_open_path(waypoints, 68.0, 10, 22.0))
	_build_dynamic_ground_for_path(path_points, Color("#5C3D2E"), 260.0)

	_build_ribbon_mesh(path_points, shoulder_half_width, -0.02, _shoulder_mat, false, 0.04)
	_build_ribbon_mesh(path_points, road_half_width, 0.00, _asphalt_mat, false, 0.06)
	_build_road_markings(path_points, road_half_width, false, true)
	_build_ribbon_guardrails(path_points, shoulder_half_width + 0.6, false, true, road_half_width + 0.35, 1.32, Color("#F59E0B"))
	_spawn_streetlights(path_points, false, shoulder_half_width + 1.15, 4, Color("#FDBA74"), 8.2, true)
	_spawn_chevron_signs(path_points, false, shoulder_half_width + 1.6, 8.0, Color("#FACC15"))

	var n := path_points.size()
	for frac: float in [0.30, 0.72]:
		var ri := int(n * frac)
		var rf := (path_points[mini(ri + 1, n - 1)] - path_points[ri]).normalized()
		_build_track_ramp(path_points[ri], rf, 7.2, 15.0, 1.4, Color("#F59E0B"))
	_spawn_reactive_props(path_points, false, road_half_width + 1.8, 8, 717)

	checkpoint_indices = [
		int(n * 0.20),
		int(n * 0.42),
		int(n * 0.65),
		int(n * 0.84),
		_open_path_finish_index,
	]

	var start_pos := path_points[_open_path_start_index]
	var start_fwd := (path_points[_open_path_start_index + 1] - start_pos).normalized()
	_build_gantry_arch(start_pos, start_fwd, road_half_width * 2.0, Color("#F59E0B"), false, "StartGantry")
	for i in checkpoint_indices.size() - 1:
		var idx := checkpoint_indices[i]
		var f := (path_points[mini(idx + 1, n - 1)] - path_points[idx]).normalized()
		_build_gantry_arch(path_points[idx], f, road_half_width * 2.0, Color("#FB923C"), false, "SplitArch_%d" % i)

	var fin_idx := _open_path_finish_index
	finish_position = path_points[fin_idx]
	finish_forward = (path_points[n - 1] - path_points[fin_idx]).normalized()
	_build_gantry_arch(finish_position, finish_forward, road_half_width * 2.0, Color("#FACC15"), true, "FinishGantry")
	_build_spawn_grid(start_pos, start_fwd, 3.8, 6.0, false)
	var end_block_w := (shoulder_half_width + 1.1) * 2.0
	_build_open_end_blocker(start_pos - start_fwd * 18.0, start_fwd, end_block_w, "StartStagingBlock")
	_build_open_end_blocker(path_points[n - 1] - finish_forward * 4.0, finish_forward, end_block_w, "RunoffEndBlock")

	# Continuous fBM-sculpted ochre mountain ranges framing both sides & wrapping behind Start/Finish
	_spawn_mountain_ranges(path_points, Color("#73422E"), Color("#D99B66"), 710, 155.0, true)

	# Ochre rock spires, mesas & pines framing the ridge road
	var rock_xforms: Array[Transform3D] = []
	var trees: Array[Vector3] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 707
	for i in range(0, n, 3):
		var p := path_points[i]
		var f := (path_points[mini(i + 1, n - 1)] - p).normalized()
		var r := f.cross(Vector3.UP).normalized()
		for side: float in [-1.0, 1.0]:
			var rock_pos := p + r * (side * rng.randf_range(42.0, 95.0))
			var rh := rng.randf_range(24.0, 72.0)
			var rw := rng.randf_range(26.0, 58.0)
			if not _is_scenery_clear(rock_pos, maxf(rw, rh) * 1.2):
				continue
			rock_xforms.append(Transform3D(
				Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled_local(Vector3(rw, rh, rw * 0.78)),
				rock_pos
			))
			var t_pos := p + r * (side * rng.randf_range(22.0, 36.0))
			if _is_scenery_clear(t_pos, 5.0):
				trees.append(t_pos)

	var rock_mesh := _make_jagged_ridge_mesh(707)
	var rock_mat := StandardMaterial3D.new()
	rock_mat.albedo_color = Color.WHITE
	rock_mat.vertex_color_use_as_albedo = true
	rock_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	rock_mat.roughness = 0.96
	_add_multimesh("CanyonMesas", rock_mesh, rock_mat, rock_xforms, false)
	_spawn_stylized_trees(trees, Color("#3A5236"), 708)

	# Warm golden-hour horizon mesa silhouettes
	_spawn_horizon_ridge(Vector3(0.0, 0.0, -780.0), 960.0, 22, Color("#6E3C2B"), 85.0, 210.0, 709)
