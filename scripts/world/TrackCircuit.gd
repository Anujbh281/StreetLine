extends BaseTrack
class_name TrackCircuit

## Golden-hour closed-loop downtown street circuit (~1.1 km / lap)
## with wide drifting corners, apex curbs, streetlights, layered skyline & distant hills.

func _build_track_geometry() -> void:
	track_id = "circuit"
	is_closed_loop = true
	road_half_width = 10.5
	shoulder_half_width = 14.0
	building_emission_energy = 0.72
	building_accent_palette = [Color("#FACC15"), Color("#38BDF8"), Color("#FB923C")]

	_setup_sky_environment(
		Color("#1E3A78"),
		Color("#E89F6B"),
		Color("#1E242E"),
		Color("#FFE1B0"),
		1.55,
		Vector3(-24.0, -42.0, 0.0),
		0.72,
		true,
		Color("#C99679"),
		0.0014
	)
	_build_flat_ground(560.0, Color("#1E2825"))

	var corners: Array[Vector3] = [
		Vector3(0.0, 0.0, 120.0),
		Vector3(165.0, 0.0, 120.0),
		Vector3(210.0, 0.0, -40.0),
		Vector3(120.0, 0.0, -155.0),
		Vector3(-40.0, 0.0, -105.0),
		Vector3(-175.0, 0.0, -135.0),
		Vector3(-195.0, 0.0, 80.0),
	]
	path_points = _sample_rounded_loop(corners, 46.0, 7)

	var n := path_points.size()

	# Shoulders, normal-mapped asphalt ribbon & crisp highway markings
	_build_ribbon_mesh(path_points, shoulder_half_width, -0.02, _shoulder_mat, true, 0.04)
	_build_ribbon_mesh(path_points, road_half_width, 0.00, _asphalt_mat, true, 0.06)
	_build_road_markings(path_points, road_half_width, true, true)
	_build_ribbon_guardrails(path_points, shoulder_half_width + 0.6, true, true, road_half_width + 0.35, 1.3, Color("#FACC15"))
	_spawn_streetlights(path_points, true, shoulder_half_width + 1.1, 3, Color("#FFD89A"), 8.6, true)
	_spawn_reactive_props(path_points, true, road_half_width + 1.8, 8, 117)

	# Sequential checkpoints around the loop
	checkpoint_indices.clear()
	for k in [0, int(n * 0.25), int(n * 0.50), int(n * 0.75)]:
		checkpoint_indices.append(k)

	# Start / finish checkered gantry & 4-car staggered grid
	_spawn_chevron_signs(path_points, true, shoulder_half_width + 1.5, 11.0, Color("#FACC15"))
	var start_pos := path_points[0]
	var fwd := (path_points[1] - path_points[0]).normalized()
	finish_position = start_pos
	finish_forward = fwd
	_build_gantry_arch(start_pos, fwd, road_half_width * 2.0, Color("#38BDF8"), true, "StartFinishGantry")
	_build_gantry_arch(path_points[checkpoint_indices[2]], (path_points[(checkpoint_indices[2] + 1) % n] - path_points[checkpoint_indices[2]]).normalized(), road_half_width * 2.0, Color("#A855F7"), false, "HalfwayArch")
	_build_spawn_grid(start_pos, fwd, 3.8, 6.0, false)

	# Detailed layered city skyline framing the loop safely outside guardrails
	var buildings: Array[Vector3] = [
		Vector3(60, 0, 50), Vector3(110, 0, 35), Vector3(15, 0, 20),
		Vector3(-55, 0, 25), Vector3(-115, 0, 15), Vector3(-110, 0, -45),
		Vector3(65, 0, -45), Vector3(10, 0, -195), Vector3(185, 0, 175),
		Vector3(-120, 0, 175), Vector3(70, 0, 178), Vector3(-35, 0, 182),
		Vector3(255, 0, 30), Vector3(255, 0, -75), Vector3(-250, 0, -25),
		Vector3(-248, 0, 65), Vector3(170, 0, -205), Vector3(-120, 0, -195),
		Vector3(80, 0, -225), Vector3(-18, 0, -42), Vector3(140, 0, 230),
		Vector3(-60, 0, 240), Vector3(290, 0, 115), Vector3(-290, 0, -90),
	]
	_spawn_city_blocks(
		buildings,
		[Color("#3A3550"), Color("#4E3C4A"), Color("#2E3B4E"), Color("#5C433F"), Color("#2A2E45")],
		28.0,
		78.0,
		101
	)

	# Urban park trees bordering inner & outer plazas
	var trees: Array[Vector3] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 109
	for i in 28:
		var ang := TAU * float(i) / 28.0
		trees.append(Vector3(cos(ang) * 285.0 + rng.randf_range(-18.0, 18.0), 0.0, sin(ang) * 235.0 + rng.randf_range(-18.0, 18.0)))
	_spawn_stylized_trees(trees, Color("#2D4F3E"), 109)
	_spawn_horizon_ridge(Vector3.ZERO, 500.0, 18, Color("#3B344D"), 48.0, 120.0, 102)
