extends BaseTrack
class_name TrackSprint

## Dusk expressway point-to-point (A -> B) highway route (~4.8 km)
## with fast sweeping curves, neon streetlights, layered skyline & overhead arches.

func _build_track_geometry() -> void:
	track_id = "sprint"
	is_closed_loop = false
	road_half_width = 10.0
	shoulder_half_width = 13.5
	building_emission_energy = 1.45
	building_accent_palette = [Color("#A855F7"), Color("#38BDF8"), Color("#FB7185")]

	_setup_sky_environment(
		Color("#160D38"),
		Color("#9333EA"),
		Color("#110D22"),
		Color("#FDE68A"),
		1.15,
		Vector3(-15.0, 38.0, 0.0),
		0.72,
		true,
		Color("#4C1D7A"),
		0.0014
	)

	var waypoints: Array[Vector3] = [
		Vector3(0.0, 0.0, 0.0),
		Vector3(0.0, 0.0, -480.0),
		Vector3(260.0, 0.0, -860.0),
		Vector3(440.0, 0.0, -1260.0),
		Vector3(200.0, 0.0, -1680.0),
		Vector3(-240.0, 0.0, -2060.0),
		Vector3(-380.0, 0.0, -2560.0),
		Vector3(-80.0, 0.0, -2960.0),
		Vector3(280.0, 0.0, -3300.0),
		Vector3(320.0, 0.0, -3780.0),
		Vector3(80.0, 0.0, -4220.0),
		Vector3(80.0, 0.0, -4760.0),
	]
	path_points = _extend_open_path_runoffs(_sample_rounded_open_path(waypoints, 85.0, 12, 22.0))
	_build_dynamic_ground_for_path(path_points, Color("#15162A"), 280.0)

	var n := path_points.size()

	_build_ribbon_mesh(path_points, shoulder_half_width, -0.02, _shoulder_mat, false, 0.04)
	_build_ribbon_mesh(path_points, road_half_width, 0.00, _asphalt_mat, false, 0.06)
	_build_road_markings(path_points, road_half_width, false, false)
	_build_ribbon_guardrails(path_points, shoulder_half_width + 0.6, false, true, road_half_width + 0.35, 1.35, Color("#38BDF8"))

	var crest_i := int(n * 0.48)
	var crest_fwd := (path_points[mini(crest_i + 1, n - 1)] - path_points[crest_i]).normalized()
	_build_track_ramp(path_points[crest_i], crest_fwd, 7.5, 16.0, 1.45, Color("#A855F7"))

	_spawn_streetlights(path_points, false, shoulder_half_width + 1.15, 2, Color("#BAE6FD"), 8.8, true)
	_spawn_reactive_props(path_points, false, road_half_width + 1.8, 9, 311)

	checkpoint_indices = [
		int(n * 0.18),
		int(n * 0.38),
		int(n * 0.58),
		int(n * 0.78),
		_open_path_finish_index,
	]

	var start_pos := path_points[_open_path_start_index]
	var start_fwd := (path_points[_open_path_start_index + 1] - start_pos).normalized()
	_build_gantry_arch(start_pos, start_fwd, road_half_width * 2.0, Color("#A855F7"), false, "StartGantry")

	for i in checkpoint_indices.size() - 1:
		var idx := checkpoint_indices[i]
		var f := (path_points[mini(idx + 1, n - 1)] - path_points[idx]).normalized()
		_build_gantry_arch(path_points[idx], f, road_half_width * 2.0, Color("#38BDF8"), false, "SplitArch_%d" % i)

	var fin_idx := _open_path_finish_index
	_spawn_chevron_signs(path_points, false, shoulder_half_width + 1.6, 8.5, Color("#38BDF8"))
	finish_position = path_points[fin_idx]
	finish_forward = (path_points[n - 1] - path_points[fin_idx]).normalized()
	_build_gantry_arch(finish_position, finish_forward, road_half_width * 2.0, Color("#2DD4BF"), true, "FinishGantry")
	_build_spawn_grid(start_pos, start_fwd, 3.6, 5.8, false)
	var end_block_w := (shoulder_half_width + 1.1) * 2.0
	_build_open_end_blocker(start_pos - start_fwd * 18.0, start_fwd, end_block_w, "StartStagingBlock")
	_build_open_end_blocker(path_points[n - 1] - finish_forward * 4.0, finish_forward, end_block_w, "RunoffEndBlock")

	# Roadside detailed glowing city skyline flanking the expressway (spawned BEFORE mountains so footprints are excluded!)
	var blocks: Array[Vector3] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 303
	for i in range(0, n, 4):
		var p := path_points[i]
		var f := (path_points[mini(i + 1, n - 1)] - p).normalized()
		var r := f.cross(Vector3.UP).normalized()
		blocks.append(p + r * rng.randf_range(40.0, 62.0))
		blocks.append(p - r * rng.randf_range(40.0, 62.0))
	_spawn_city_blocks(
		blocks,
		[Color("#251D44"), Color("#1E2846"), Color("#34204A"), Color("#182136")],
		24.0,
		78.0,
		303
	)
	# Continuous multi-layered natural mountains strictly outside road AND building footprints
	_spawn_mountain_ranges(path_points, Color("#241B40"), Color("#634C8A"), 305, 165.0, true)
	_spawn_horizon_ridge(Vector3(40.0, 0.0, -2380.0), 2600.0, 28, Color("#1D1338"), 95.0, 240.0, 304)
