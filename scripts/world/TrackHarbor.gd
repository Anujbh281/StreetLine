extends "res://scripts/world/BaseTrack.gd"
class_name TrackHarbor

## Night-neon coastal / dockside circuit (~1.3 km / lap) with high-speed straights,
## sweeping waterfront hairpins, glowing harbor cranes, stacked containers & dark sea bay.

func _build_track_geometry() -> void:
	track_id = "harbor"
	is_closed_loop = true
	road_half_width = 11.0
	shoulder_half_width = 14.5
	building_emission_energy = 1.65
	building_accent_palette = [Color("#38BDF8"), Color("#2DD4BF"), Color("#F59E0B")]

	_setup_sky_environment(
		Color("#061028"),
		Color("#1E3A6E"),
		Color("#060D1D"),
		Color("#93C5FD"),
		0.92,
		Vector3(-26.0, 48.0, 0.0),
		0.72,
		true,
		Color("#12264B"),
		0.0016
	)
	_build_flat_ground(680.0, Color("#131B26"))

	# Neon cyan & dark slate apex curbs for signature harbor night vibe
	_curb_red_mat = StandardMaterial3D.new()
	_curb_red_mat.albedo_color = Color("#06B6D4")
	_curb_red_mat.emission_enabled = true
	_curb_red_mat.emission = Color("#22D3EE")
	_curb_red_mat.emission_energy_multiplier = 0.85

	var corners: Array[Vector3] = [
		Vector3(12.0, 0.0, 150.0),
		Vector3(145.0, 0.0, 150.0),
		Vector3(245.0, 0.0, 55.0),
		Vector3(230.0, 0.0, -105.0),
		Vector3(95.0, 0.0, -165.0),
		Vector3(10.0, 0.0, -65.0),
		Vector3(-115.0, 0.0, -145.0),
		Vector3(-225.0, 0.0, -50.0),
		Vector3(-215.0, 0.0, 95.0),
		Vector3(-120.0, 0.0, 150.0),
	]
	path_points = _sample_rounded_loop(corners, 42.0, 8)

	_build_ribbon_mesh(path_points, shoulder_half_width, -0.02, _shoulder_mat, true, 0.04)
	_build_ribbon_mesh(path_points, road_half_width, 0.00, _asphalt_mat, true, 0.06)
	_build_road_markings(path_points, road_half_width, true, false)
	_build_ribbon_guardrails(path_points, shoulder_half_width + 0.6, true, true, road_half_width + 0.35, 1.35, Color("#22D3EE"))
	_spawn_streetlights(path_points, true, shoulder_half_width + 1.15, 3, Color("#7DD3FC"), 9.0, false)
	_spawn_chevron_signs(path_points, true, shoulder_half_width + 1.6, 10.0, Color("#22D3EE"))

	checkpoint_indices.clear()
	var n := path_points.size()
	for k in [0, int(n * 0.25), int(n * 0.50), int(n * 0.75)]:
		checkpoint_indices.append(k)

	var start_pos := path_points[0]
	var fwd := (path_points[1] - path_points[0]).normalized()
	finish_position = start_pos
	finish_forward = fwd
	_build_gantry_arch(start_pos, fwd, road_half_width * 2.0, Color("#22D3EE"), true, "StartFinishGantry")
	_build_gantry_arch(path_points[checkpoint_indices[2]], (path_points[(checkpoint_indices[2] + 1) % n] - path_points[checkpoint_indices[2]]).normalized(), road_half_width * 2.0, Color("#F59E0B"), false, "HarborArch")
	_build_spawn_grid(start_pos, fwd, 4.0, 6.2, false)

	# Reflective dark harbor water basin along the south/east dockside
	_build_water_bay()
	# Stacked shipping containers & amber harbor gantry cranes
	_build_harbor_props()

	# Cool blue-violet port skyline framing the north & west horizon
	var skyline: Array[Vector3] = [
		Vector3(-90, 0, -230), Vector3(-25, 0, -245), Vector3(45, 0, -235),
		Vector3(120, 0, -250), Vector3(195, 0, -220), Vector3(-185, 0, -205),
		Vector3(-295, 0, -100), Vector3(-305, 0, 15), Vector3(-290, 0, 125),
		Vector3(-45, 0, 55), Vector3(45, 0, 65), Vector3(125, 0, 50),
	]
	_spawn_city_blocks(
		skyline,
		[Color("#17253C"), Color("#1E293B"), Color("#1B243E"), Color("#24304A")],
		30.0,
		88.0,
		601
	)
	_spawn_horizon_ridge(Vector3.ZERO, 620.0, 18, Color("#0C1830"), 52.0, 130.0, 602)


func _build_water_bay() -> void:
	var water := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(560.0, 520.0)
	water.mesh = pm
	var wm := StandardMaterial3D.new()
	wm.albedo_color = Color("#07192E")
	wm.metallic = 0.72
	wm.roughness = 0.14
	water.material_override = wm
	water.position = Vector3(430.0, -0.01, 20.0)
	add_child(water)


func _build_harbor_props() -> void:
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	var orange_mat := StandardMaterial3D.new()
	orange_mat.albedo_color = Color("#EA580C")
	orange_mat.roughness = 0.58
	var blue_mat := StandardMaterial3D.new()
	blue_mat.albedo_color = Color("#0369A1")
	blue_mat.roughness = 0.58
	var teal_mat := StandardMaterial3D.new()
	teal_mat.albedo_color = Color("#0F766E")
	teal_mat.roughness = 0.58
	var crane_mat := StandardMaterial3D.new()
	crane_mat.albedo_color = Color("#D97706")
	crane_mat.metallic = 0.45
	crane_mat.roughness = 0.42
	var beacon_mat := StandardMaterial3D.new()
	beacon_mat.albedo_color = Color("#FBBF24")
	beacon_mat.emission_enabled = true
	beacon_mat.emission = Color("#F59E0B")
	beacon_mat.emission_energy_multiplier = 3.4

	var o_xforms: Array[Transform3D] = []
	var b_xforms: Array[Transform3D] = []
	var t_xforms: Array[Transform3D] = []
	var crane_xforms: Array[Transform3D] = []
	var beacon_xforms: Array[Transform3D] = []

	var rng := RandomNumberGenerator.new()
	rng.seed = 612
	var container_spots: Array[Vector3] = [
		Vector3(-90, 0, 50), Vector3(-68, 0, 12), Vector3(-135, 0, 15),
		Vector3(60, 0, 20), Vector3(135, 0, 5), Vector3(145, 0, -45),
		Vector3(28, 0, 195), Vector3(95, 0, 195), Vector3(-55, 0, 195),
		Vector3(-165, 0, 195), Vector3(285, 0, -10), Vector3(285, 0, -75),
	]
	for sp in container_spots:
		var stacks := rng.randi_range(2, 3)
		for st_i in stacks:
			var rot := Basis(Vector3.UP, 0.0 if (st_i % 2 == 0) else 0.04)
			var pos := sp + Vector3(0.0, 1.5 + float(st_i) * 3.05, 0.0)
			var xf := Transform3D(rot.scaled_local(Vector3(12.2, 3.0, 3.4)), pos)
			var pick := rng.randi_range(0, 2)
			if pick == 0:
				o_xforms.append(xf)
			elif pick == 1:
				b_xforms.append(xf)
			else:
				t_xforms.append(xf)

	# Towering amber dockside gantry cranes along the waterfront
	for cz: float in [-85.0, 5.0, 95.0, 165.0]:
		var base := Vector3(295.0, 0.0, cz)
		for lz: float in [-6.5, 6.5]:
			crane_xforms.append(Transform3D(Basis.IDENTITY.scaled(Vector3(1.8, 38.0, 1.8)), base + Vector3(0.0, 19.0, lz)))
			crane_xforms.append(Transform3D(Basis.IDENTITY.scaled(Vector3(1.8, 38.0, 1.8)), base + Vector3(12.0, 19.0, lz)))
		crane_xforms.append(Transform3D(Basis.IDENTITY.scaled(Vector3(64.0, 2.6, 16.0)), base + Vector3(16.0, 36.0, 0.0)))
		crane_xforms.append(Transform3D(Basis.IDENTITY.scaled(Vector3(2.2, 14.0, 15.0)), base + Vector3(6.0, 44.0, 0.0)))
		beacon_xforms.append(Transform3D(Basis.IDENTITY.scaled(Vector3(1.6, 1.6, 1.6)), base + Vector3(6.0, 52.0, 0.0)))
		beacon_xforms.append(Transform3D(Basis.IDENTITY.scaled(Vector3(1.4, 1.4, 1.4)), base + Vector3(47.0, 38.0, 0.0)))

	_add_multimesh("ContainersOrange", box, orange_mat, o_xforms, false)
	_add_multimesh("ContainersBlue", box, blue_mat, b_xforms, false)
	_add_multimesh("ContainersTeal", box, teal_mat, t_xforms, false)
	_add_multimesh("HarborCranes", box, crane_mat, crane_xforms, false)
	_add_multimesh("HarborBeacons", box, beacon_mat, beacon_xforms, false)
