extends "res://scripts/world/BaseTrack.gd"
class_name TrackSkylineDrift

## Midnight Cyber wide multi-zone Drift Plaza with linked circular roundabouts,
## glowing purple/cyan floodlights, reflective dark asphalt & towering skyline ring.

const PLAZA_RADIUS := 148.0

func _build_track_geometry() -> void:
	track_id = "skyline_drift"
	is_closed_loop = true
	road_half_width = 20.0
	shoulder_half_width = 26.0
	building_emission_energy = 1.85
	building_accent_palette = [Color("#38BDF8"), Color("#A855F7"), Color("#EC4899"), Color("#2DD4BF")]

	_setup_sky_environment(
		Color("#050412"),
		Color("#2E1065"),
		Color("#070516"),
		Color("#A5F3FC"),
		0.78,
		Vector3(-36.0, 22.0, 0.0),
		0.84,
		true,
		Color("#1C1044"),
		0.0018
	)
	_build_flat_ground(360.0, Color("#0F0D22"))

	# Wide sweeping multi-apex cloverleaf spline for minimap & clipping guidance
	var raw_pts: Array[Vector3] = []
	for i in 64:
		var a := TAU * float(i) / 64.0
		var r := 86.0 + cos(a * 3.0) * 26.0
		raw_pts.append(Vector3(cos(a) * r, 0.0, sin(a) * r))
	path_points = raw_pts
	var n := path_points.size()
	checkpoint_indices = [0, int(n * 0.25), int(n * 0.50), int(n * 0.75)]

	# Sleek slightly glossy circular midnight plaza deck
	var plaza_mat := _asphalt_mat.duplicate() as StandardMaterial3D
	plaza_mat.uv1_scale = Vector3(18.0, 18.0, 1.0)
	plaza_mat.metallic = 0.14
	plaza_mat.roughness = 0.72
	var plaza := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = PLAZA_RADIUS
	cyl.bottom_radius = PLAZA_RADIUS
	cyl.height = 0.05
	cyl.radial_segments = 64
	plaza.mesh = cyl
	plaza.material_override = plaza_mat
	plaza.position = Vector3(0.0, -0.025, 0.0)
	add_child(plaza)

	# Glowing drift guide line tracing the cloverleaf clipping route
	var guide_mat := StandardMaterial3D.new()
	guide_mat.albedo_color = Color("#22D3EE")
	guide_mat.emission_enabled = true
	guide_mat.emission = Color("#38BDF8")
	guide_mat.emission_energy_multiplier = 1.6
	_build_ribbon_mesh(path_points, 0.30, 0.015, guide_mat, true, 0.05)

	# Circular outer perimeter barrier with electric violet glow cap
	var barriers := StaticBody3D.new()
	barriers.name = "PlazaPerimeter"
	barriers.collision_layer = 1
	barriers.collision_mask = 1
	add_child(barriers)
	var wall_xforms: Array[Transform3D] = []
	var neon_xforms: Array[Transform3D] = []
	var segs := 36
	var seg_len := (TAU * PLAZA_RADIUS) / float(segs) + 0.6
	for i in segs:
		var ang := TAU * float(i) / float(segs)
		var pos := Vector3(cos(ang) * PLAZA_RADIUS, 0.95, sin(ang) * PLAZA_RADIUS)
		var yaw := -ang
		var rot := Basis(Vector3.UP, yaw)

		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(1.4, 2.2, seg_len)
		col.shape = box
		col.transform = Transform3D(rot, pos)
		barriers.add_child(col)

		wall_xforms.append(Transform3D(rot.scaled_local(Vector3(1.3, 1.9, seg_len)), pos))
		neon_xforms.append(Transform3D(rot.scaled_local(Vector3(1.45, 0.22, seg_len)), pos + Vector3.UP * 1.0))

	var box_mesh := BoxMesh.new()
	box_mesh.size = Vector3.ONE
	var rim_mat := StandardMaterial3D.new()
	rim_mat.albedo_color = Color("#C084FC")
	rim_mat.emission_enabled = true
	rim_mat.emission = Color("#A855F7")
	rim_mat.emission_energy_multiplier = 2.4
	_add_multimesh("PlazaWalls", box_mesh, _barrier_mat, wall_xforms, false)
	_add_multimesh("PlazaNeonRim", box_mesh, rim_mat, neon_xforms, false)

	# Three glowing neon roundabout islands forming the linked clipping zones
	_spawn_drift_island(Vector3(0.0, 0.0, -48.0), 14.0, Color("#38BDF8"))
	_spawn_drift_island(Vector3(-46.0, 0.0, 34.0), 14.0, Color("#A855F7"))
	_spawn_drift_island(Vector3(46.0, 0.0, 34.0), 14.0, Color("#EC4899"))

	# Tall cyber floodlight towers around perimeter
	var pole_xforms: Array[Transform3D] = []
	var head_xforms: Array[Transform3D] = []
	for i in 8:
		var ang := TAU * float(i) / 8.0
		var bp := Vector3(cos(ang) * (PLAZA_RADIUS - 6.0), 0.0, sin(ang) * (PLAZA_RADIUS - 6.0))
		pole_xforms.append(Transform3D(Basis.IDENTITY.scaled(Vector3(0.55, 22.0, 0.55)), bp + Vector3.UP * 11.0))
		head_xforms.append(Transform3D(Basis(Vector3.UP, -ang).scaled_local(Vector3(1.4, 1.5, 6.2)), bp + Vector3.UP * 22.2))
	var glow_mat := StandardMaterial3D.new()
	glow_mat.albedo_color = Color("#E0F2FE")
	glow_mat.emission_enabled = true
	glow_mat.emission = Color("#38BDF8")
	glow_mat.emission_energy_multiplier = 3.2
	_add_multimesh("FloodPoles", box_mesh, _barrier_mat, pole_xforms, false)
	_add_multimesh("FloodHeads", box_mesh, glow_mat, head_xforms, false)

	# Dense glowing skyscraper ring framing the midnight drift plaza
	var towers: Array[Vector3] = []
	for i in 20:
		var ang := TAU * float(i) / 20.0
		towers.append(Vector3(cos(ang) * 195.0, 0.0, sin(ang) * 195.0))
	_spawn_city_blocks(
		towers,
		[Color("#14122B"), Color("#1E1538"), Color("#12203B"), Color("#27163E")],
		38.0,
		112.0,
		808
	)

	var start_pos := Vector3(0.0, 0.0, 96.0)
	var start_fwd := Vector3(1.0, 0.0, 0.0).normalized()
	finish_position = start_pos
	finish_forward = start_fwd
	_build_gantry_arch(start_pos, start_fwd, 24.0, Color("#38BDF8"), false, "DriftGate")
	_build_spawn_grid(start_pos, start_fwd, 3.8, 5.5, true)


func get_surface_info(world_pos: Vector3) -> Dictionary:
	if Vector2(world_pos.x, world_pos.z).length() <= PLAZA_RADIUS - 4.0:
		return {"name": "ASPHALT", "grip": 1.0, "drag": 1.0}
	return {"name": "SHOULDER", "grip": 0.90, "drag": 1.15}


func _spawn_drift_island(pos: Vector3, radius: float, color: Color) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 2.8

	var ring := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius + 0.6
	cyl.height = 0.28
	cyl.radial_segments = 32
	ring.mesh = cyl
	ring.material_override = mat
	ring.position = pos + Vector3.UP * 0.14
	add_child(ring)

	var inner := MeshInstance3D.new()
	var in_c := CylinderMesh.new()
	in_c.top_radius = radius - 0.9
	in_c.bottom_radius = radius - 0.9
	in_c.height = 0.36
	in_c.radial_segments = 32
	inner.mesh = in_c
	inner.material_override = _barrier_mat
	inner.position = pos + Vector3.UP * 0.18
	add_child(inner)
