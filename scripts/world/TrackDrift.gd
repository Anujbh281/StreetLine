extends BaseTrack
class_name TrackDrift

## Floodlit night Drift Arena / Touge Park with broad linked asphalt loops,
## glowing skyline backdrop, wide forgiving runoffs & neon clipping-zone cones.

const ARENA_HALF := 132.0

func _build_track_geometry() -> void:
	track_id = "drift"
	is_closed_loop = true
	road_half_width = 18.0
	shoulder_half_width = 24.0
	building_emission_energy = 1.65
	building_accent_palette = [Color("#FACC15"), Color("#A855F7"), Color("#38BDF8"), Color("#FB7185")]

	_setup_sky_environment(
		Color("#0A081A"),
		Color("#4C1D95"),
		Color("#0B0A18"),
		Color("#C4B5FD"),
		0.82,
		Vector3(-42.0, -25.0, 0.0),
		0.82,
		true,
		Color("#25124B"),
		0.0018
	)
	_build_flat_ground(340.0, Color("#131224"))

	var raw_pts: Array[Vector3] = []
	for i in 48:
		var a := TAU * float(i) / 48.0
		var x := sin(a) * 92.0
		var z := sin(a * 2.0) * 52.0
		raw_pts.append(Vector3(x, 0.0, z))
	path_points = raw_pts
	var n := path_points.size()
	checkpoint_indices = [0, int(n * 0.25), int(n * 0.50), int(n * 0.75)]

	# Broad open asphalt arena pad tiled nicely for micro-grain detail
	var arena_mat := _asphalt_mat.duplicate() as StandardMaterial3D
	arena_mat.uv1_scale = Vector3(16.0, 16.0, 1.0)
	var pad := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(ARENA_HALF * 2.0, 0.04, ARENA_HALF * 2.0)
	pad.mesh = pm
	pad.material_override = arena_mat
	pad.position = Vector3(0.0, -0.02, 0.0)
	add_child(pad)

	var guide_mat := StandardMaterial3D.new()
	guide_mat.albedo_color = Color(0.98, 0.80, 0.08, 0.65)
	guide_mat.emission_enabled = true
	guide_mat.emission = Color("#FACC15")
	guide_mat.emission_energy_multiplier = 1.4
	_build_ribbon_mesh(path_points, 0.28, 0.015, guide_mat, true, 0.05)

	# Outer stadium barrier ring with neon top accent trim
	var barriers := StaticBody3D.new()
	barriers.name = "ArenaPerimeter"
	barriers.collision_layer = 1
	barriers.collision_mask = 1
	add_child(barriers)
	var rim_mat := StandardMaterial3D.new()
	rim_mat.albedo_color = Color("#A855F7")
	rim_mat.emission_enabled = true
	rim_mat.emission = Color("#A855F7")
	rim_mat.emission_energy_multiplier = 2.0

	var wall_defs := [
		[Vector3(0.0, 0.9, -ARENA_HALF), Vector3(ARENA_HALF * 2.0, 1.8, 1.4)],
		[Vector3(0.0, 0.9, ARENA_HALF), Vector3(ARENA_HALF * 2.0, 1.8, 1.4)],
		[Vector3(-ARENA_HALF, 0.9, 0.0), Vector3(1.4, 1.8, ARENA_HALF * 2.0)],
		[Vector3(ARENA_HALF, 0.9, 0.0), Vector3(1.4, 1.8, ARENA_HALF * 2.0)],
	]
	for wd in wall_defs:
		var col := CollisionShape3D.new()
		var bx := BoxShape3D.new()
		bx.size = wd[1]
		col.shape = bx
		col.position = wd[0]
		barriers.add_child(col)

		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = wd[1]
		mi.mesh = bm
		mi.material_override = _barrier_mat
		mi.position = wd[0]
		add_child(mi)

		var trim := MeshInstance3D.new()
		var tm := BoxMesh.new()
		var sz: Vector3 = wd[1]
		tm.size = Vector3(sz.x, 0.16, sz.z)
		trim.mesh = tm
		trim.material_override = rim_mat
		trim.position = wd[0] + Vector3.UP * 0.98
		add_child(trim)

	_spawn_neon_island(Vector3(-56.0, 0.0, 0.0), 12.0, Color("#38BDF8"))
	_spawn_neon_island(Vector3(56.0, 0.0, 0.0), 12.0, Color("#FB7185"))
	_spawn_floodlights()
	_spawn_clipping_cones()

	# Surrounding night skyline ring framing the Touge Park arena
	var city_ring: Array[Vector3] = []
	for i in 16:
		var ang := TAU * float(i) / 16.0
		city_ring.append(Vector3(cos(ang) * 185.0, 0.0, sin(ang) * 185.0))
	_spawn_city_blocks(
		city_ring,
		[Color("#1B1633"), Color("#24193D"), Color("#16213A"), Color("#2C1A3C")],
		30.0,
		88.0,
		404
	)

	var start_pos := Vector3(0.0, 0.0, 74.0)
	var start_fwd := Vector3(1.0, 0.0, -0.3).normalized()
	finish_position = start_pos
	finish_forward = start_fwd
	_build_gantry_arch(start_pos, start_fwd, 22.0, Color("#FACC15"), false, "DriftGate")
	_build_spawn_grid(start_pos, start_fwd, 3.8, 5.5, true)


func get_surface_info(world_pos: Vector3) -> Dictionary:
	if absf(world_pos.x) <= ARENA_HALF - 4.0 and absf(world_pos.z) <= ARENA_HALF - 4.0:
		return {"name": "ASPHALT", "grip": 1.0, "drag": 1.0}
	return {"name": "SHOULDER", "grip": 0.90, "drag": 1.15}


func _spawn_neon_island(pos: Vector3, radius: float, color: Color) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 2.6

	var ring := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius + 0.5
	cyl.height = 0.28
	ring.mesh = cyl
	ring.material_override = mat
	ring.position = pos + Vector3.UP * 0.14
	add_child(ring)

	var inner := MeshInstance3D.new()
	var in_c := CylinderMesh.new()
	in_c.top_radius = radius - 0.85
	in_c.bottom_radius = radius - 0.85
	in_c.height = 0.34
	inner.mesh = in_c
	inner.material_override = _barrier_mat
	inner.position = pos + Vector3.UP * 0.17
	add_child(inner)


func _spawn_clipping_cones() -> void:
	var cone_mesh := CylinderMesh.new()
	cone_mesh.top_radius = 0.12
	cone_mesh.bottom_radius = 0.42
	cone_mesh.height = 1.15
	var colors := [Color("#38BDF8"), Color("#FACC15"), Color("#FB7185"), Color("#A855F7")]
	var mats: Array[StandardMaterial3D] = []
	for col in colors:
		var m := StandardMaterial3D.new()
		m.albedo_color = col
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = 2.4
		mats.append(m)

	for i in range(0, path_points.size(), 6):
		var p := path_points[i]
		var next_p := path_points[(i + 1) % path_points.size()]
		var r := (next_p - p).normalized().cross(Vector3.UP).normalized()
		for side: float in [-1.0, 1.0]:
			var cone := MeshInstance3D.new()
			cone.mesh = cone_mesh
			cone.material_override = mats[(i / 6) % mats.size()]
			cone.position = p + r * (side * 15.0) + Vector3.UP * 0.57
			add_child(cone)


func _spawn_floodlights() -> void:
	var glow_mat := StandardMaterial3D.new()
	glow_mat.albedo_color = Color("#E0F2FE")
	glow_mat.emission_enabled = true
	glow_mat.emission = Color("#38BDF8")
	glow_mat.emission_energy_multiplier = 3.2

	var corners := [
		Vector3(-ARENA_HALF + 8.0, 0.0, -ARENA_HALF + 8.0),
		Vector3(ARENA_HALF - 8.0, 0.0, -ARENA_HALF + 8.0),
		Vector3(-ARENA_HALF + 8.0, 0.0, ARENA_HALF - 8.0),
		Vector3(ARENA_HALF - 8.0, 0.0, ARENA_HALF - 8.0),
		Vector3(0.0, 0.0, -ARENA_HALF + 8.0),
		Vector3(0.0, 0.0, ARENA_HALF - 8.0),
	]
	for c in corners:
		var pole := MeshInstance3D.new()
		var pm := CylinderMesh.new()
		pm.top_radius = 0.25
		pm.bottom_radius = 0.42
		pm.height = 19.0
		pole.mesh = pm
		pole.material_override = _barrier_mat
		pole.position = c + Vector3.UP * 9.5
		add_child(pole)

		var head := MeshInstance3D.new()
		var hm := BoxMesh.new()
		hm.size = Vector3(5.2, 1.25, 1.25)
		head.mesh = hm
		head.material_override = glow_mat
		head.position = c + Vector3.UP * 19.2
		add_child(head)
