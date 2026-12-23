extends Node

## Upgraded wide-boulevard downtown racing circuit with seamless flat collision,
## procedural PBR asphalt, rumble curbs, chevron turn signs, chamfered perimeter
## guardrails, surface detection, and balanced late-afternoon lighting.

const ASSET := "res://assets/Downtown_City_MegaKit_Standard_/Exports/glTF (Godot)/"

const INTERSECTIONS: Array[float] = [-136.0, -68.0, 0.0, 68.0, 136.0]
const ROAD_WIDTH := 15.0             # 7.5m per lane — spacious for drifting & passing
const ROAD_HALF := 7.5
const SHOULDER_WIDTH := 3.0          # Total clear corridor = 21m
const CORRIDOR_HALF := 10.5
const PERIMETER_HALF := 151.0        # Outer guardrail boundary

var large_building: PackedScene
var medium_building: PackedScene
var small_building: PackedScene
var city := Node3D.new()
var rng := RandomNumberGenerator.new()
var player_vehicle: CharacterBody3D
var fixed_materials: Dictionary = {}

var _asphalt_mat: StandardMaterial3D
var _shoulder_mat: StandardMaterial3D
var _ground_mat: StandardMaterial3D
var _rumble_mat: StandardMaterial3D
var _chevron_mat: StandardMaterial3D
var _barrier_mat: StandardMaterial3D
var _lamp_glow_mat: StandardMaterial3D


func _ready() -> void:
	large_building = load(ASSET + "Building_Large_2.gltf") as PackedScene
	medium_building = load(ASSET + "Building_Medium_2_001.gltf") as PackedScene
	small_building = load(ASSET + "Building_Small_1.gltf") as PackedScene
	if large_building == null or medium_building == null or small_building == null:
		push_error("Downtown City MegaKit glTF import failed.")
		return

	rng.seed = 2411
	city.name = "Downtown"
	add_child(city)

	_build_procedural_materials()
	_build_environment()
	_build_roads_and_markings()
	_build_rumble_curbs_and_chevrons()
	_build_perimeter_guardrails()
	_build_start_gantry()
	_build_streetlights()
	_build_blocks()
	_build_vegetation()
	_build_spawn_camera()


## Public API queried by StreetlineVehicle for real surface grip & drag feedback.
func get_surface_info(world_pos: Vector3) -> Dictionary:
	var min_dist := 9999.0
	for coord in INTERSECTIONS:
		min_dist = minf(min_dist, absf(world_pos.x - coord))
		min_dist = minf(min_dist, absf(world_pos.z - coord))
	if min_dist <= ROAD_HALF:
		return {"name": "ASPHALT", "grip": 1.0, "drag": 1.0}
	elif min_dist <= CORRIDOR_HALF:
		return {"name": "SHOULDER", "grip": 0.90, "drag": 1.18}
	return {"name": "OFF-ROAD", "grip": 0.78, "drag": 1.65}


# ==============================================================================
# PROCEDURAL PBR TEXTURES & MATERIALS
# ==============================================================================

func _build_procedural_materials() -> void:
	# Seamless charcoal asphalt with subtle aggregate grain + roughness variation.
	var res := 256
	var albedo_img := Image.create(res, res, false, Image.FORMAT_RGBA8)
	var rough_img := Image.create(res, res, false, Image.FORMAT_RGBA8)
	var height_img := Image.create(res, res, false, Image.FORMAT_RGBA8)
	var tex_rng := RandomNumberGenerator.new()
	tex_rng.seed = 9001

	for y in res:
		for x in res:
			var grain := tex_rng.randf_range(-0.04, 0.04)
			var u := float(x) / float(res)
			# Subtle dual tire-wear polish bands inside the road texture.
			var wear := exp(-pow((u - 0.25) / 0.11, 2.0)) + exp(-pow((u - 0.75) / 0.11, 2.0))
			var base_val := clampf(0.18 + grain - wear * 0.028, 0.09, 0.28)
			albedo_img.set_pixel(x, y, Color(base_val, base_val * 1.02, base_val * 1.08, 1.0))
			var rough_val := clampf(0.84 + grain * 0.8 - wear * 0.24, 0.44, 0.96)
			rough_img.set_pixel(x, y, Color(rough_val, rough_val, rough_val, 1.0))
			var h_val := clampf(0.5 + grain * 4.2, 0.0, 1.0)
			height_img.set_pixel(x, y, Color(h_val, h_val, h_val, 1.0))
	height_img.bump_map_to_normal_map(2.0)

	_asphalt_mat = StandardMaterial3D.new()
	_asphalt_mat.albedo_texture = ImageTexture.create_from_image(albedo_img)
	_asphalt_mat.roughness_texture = ImageTexture.create_from_image(rough_img)
	_asphalt_mat.normal_enabled = true
	_asphalt_mat.normal_texture = ImageTexture.create_from_image(height_img)
	_asphalt_mat.normal_scale = 0.50
	_asphalt_mat.roughness = 1.0
	_asphalt_mat.metallic = 0.04
	_asphalt_mat.uv1_scale = Vector3(1.0, 22.0, 1.0)

	# Crisp lighter concrete apron / runoff shoulder.
	_shoulder_mat = StandardMaterial3D.new()
	_shoulder_mat.albedo_color = Color(0.50, 0.52, 0.55)
	_shoulder_mat.roughness = 0.92
	_shoulder_mat.metallic = 0.0

	# Off-road terrain plaza floor (high visual contrast against dark asphalt).
	_ground_mat = StandardMaterial3D.new()
	_ground_mat.albedo_color = Color(0.36, 0.43, 0.34)
	_ground_mat.roughness = 0.98
	var concrete_tex := load(ASSET + "T_Concrete_BaseColor.png") as Texture2D
	if concrete_tex != null:
		_ground_mat.albedo_texture = concrete_tex
		_ground_mat.albedo_color = Color(0.55, 0.62, 0.52)
		_ground_mat.uv1_scale = Vector3(64.0, 64.0, 1.0)

	# Painted red/white rumble curb strips.
	var curb_img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		var is_red := ((y / 16) % 2) == 0
		var col := Color("#D93838") if is_red else Color("#F1F5F9")
		for x in 64:
			curb_img.set_pixel(x, y, col)
	_rumble_mat = StandardMaterial3D.new()
	_rumble_mat.albedo_texture = ImageTexture.create_from_image(curb_img)
	_rumble_mat.roughness = 0.72
	_rumble_mat.uv1_scale = Vector3(1.0, 3.0, 1.0)

	# Bold yellow/black turn chevron sign texture.
	var chev_img := Image.create(128, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		var ny := float(y) / 63.0
		var arrow_tip := absf(ny - 0.5) * 2.0
		for x in 128:
			var nx := float(x) / 127.0
			var chevron_mask := fposmod(nx * 2.0 - arrow_tip * 0.45, 1.0)
			var is_yellow := chevron_mask < 0.48
			chev_img.set_pixel(x, y, Color("#FACC15") if is_yellow else Color("#11131C"))
	_chevron_mat = StandardMaterial3D.new()
	_chevron_mat.albedo_texture = ImageTexture.create_from_image(chev_img)
	_chevron_mat.roughness = 0.42
	_chevron_mat.emission_enabled = true
	_chevron_mat.emission = Color("#FACC15")
	_chevron_mat.emission_energy_multiplier = 0.22

	_barrier_mat = StandardMaterial3D.new()
	_barrier_mat.albedo_color = Color("#CBD5E1")
	_barrier_mat.metallic = 0.45
	_barrier_mat.roughness = 0.36

	_lamp_glow_mat = StandardMaterial3D.new()
	_lamp_glow_mat.albedo_color = Color("#FFF4D4")
	_lamp_glow_mat.emission_enabled = true
	_lamp_glow_mat.emission = Color("#FFE4A3")
	_lamp_glow_mat.emission_energy_multiplier = 2.1


# ==============================================================================
# ATMOSPHERE, LIGHTING & SEAMLESS GROUND
# ==============================================================================

func _build_environment() -> void:
	var env := WorldEnvironment.new()
	var world := Environment.new()
	world.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("#24488A")
	sky_mat.sky_horizon_color = Color("#D8B8A0")
	sky_mat.ground_bottom_color = Color("#1F2632")
	sky_mat.ground_horizon_color = Color("#7A8699")
	sky_mat.sun_angle_max = 18.0
	sky.sky_material = sky_mat
	world.sky = sky

	world.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	world.ambient_light_energy = 0.78
	world.tonemap_mode = Environment.TONE_MAPPER_ACES
	world.tonemap_exposure = 1.04
	world.glow_enabled = true
	world.glow_intensity = 0.40
	world.glow_bloom = 0.08
	world.glow_hdr_threshold = 1.15

	# Soft atmospheric depth fog separates distant skyscrapers cleanly.
	world.fog_enabled = true
	world.fog_light_color = Color("#B8C4D4")
	world.fog_light_energy = 0.85
	world.fog_density = 0.0019
	world.fog_sky_affect = 0.25

	env.environment = world
	add_child(env)

	var sun := DirectionalLight3D.new()
	sun.name = "SunLight"
	sun.rotation_degrees = Vector3(-34.0, -40.0, 0.0)
	sun.light_color = Color("#FFF0DC")
	sun.light_energy = 1.38
	sun.shadow_enabled = true
	sun.shadow_opacity = 0.52
	sun.shadow_blur = 1.35
	sun.directional_shadow_max_distance = 190.0
	add_child(sun)

	# Single continuous flat physics slab — ZERO seams, ZERO invisible bumps!
	var ground := StaticBody3D.new()
	ground.name = "ContinuousCityGround"
	ground.collision_layer = 1
	ground.collision_mask = 1

	var visual := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(460.0, 460.0)
	visual.mesh = plane
	visual.position.y = -0.015
	visual.material_override = _ground_mat
	ground.add_child(visual)

	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(460.0, 0.4, 460.0)
	collider.shape = shape
	collider.position.y = -0.2 # Exact top face at y = 0.0
	ground.add_child(collider)
	add_child(ground)


# ==============================================================================
# WIDE SEAM-FREE ROADS, SHOULDERS & HIGH-CONTRAST MARKINGS
# ==============================================================================

func _build_roads_and_markings() -> void:
	var span := INTERSECTIONS[-1] - INTERSECTIONS[0] + ROAD_WIDTH + SHOULDER_WIDTH * 2.0
	var road_span := INTERSECTIONS[-1] - INTERSECTIONS[0] + ROAD_WIDTH

	var shoulder_transforms: Array[Transform3D] = []
	var road_transforms: Array[Transform3D] = []
	var center_dash_transforms: Array[Transform3D] = []
	var edge_line_transforms: Array[Transform3D] = []
	var crosswalk_transforms: Array[Transform3D] = []

	for coord in INTERSECTIONS:
		# Continuous concrete runoff shoulders (y = 0.002).
		shoulder_transforms.append(Transform3D(
			Basis.IDENTITY.scaled(Vector3(ROAD_WIDTH + SHOULDER_WIDTH * 2.0, 1.0, span)),
			Vector3(coord, 0.002, 0.0)
		))
		shoulder_transforms.append(Transform3D(
			Basis(Vector3.UP, PI * 0.5).scaled(Vector3(ROAD_WIDTH + SHOULDER_WIDTH * 2.0, 1.0, span)),
			Vector3(0.0, 0.002, coord)
		))

		# Continuous dark PBR asphalt avenues (rotated so tire wear tracks align lengthwise on both axes).
		road_transforms.append(Transform3D(
			Basis.IDENTITY.scaled(Vector3(ROAD_WIDTH, 1.0, road_span)),
			Vector3(coord, 0.008, 0.0)
		))
		road_transforms.append(Transform3D(
			Basis(Vector3.UP, PI * 0.5).scaled(Vector3(ROAD_WIDTH, 1.0, road_span)),
			Vector3(0.0, 0.009, coord)
		))

		# High-contrast edge lines along straight segments (outside intersections).
		for i in range(INTERSECTIONS.size() - 1):
			var mid := (INTERSECTIONS[i] + INTERSECTIONS[i + 1]) * 0.5
			var seg_len := (INTERSECTIONS[i + 1] - INTERSECTIONS[i]) - ROAD_WIDTH - 2.0
			for side: float in [-1.0, 1.0]:
				edge_line_transforms.append(Transform3D(
					Basis.IDENTITY.scaled(Vector3(0.24, 1.0, seg_len)),
					Vector3(coord + side * (ROAD_HALF - 0.55), 0.015, mid)
				))
				edge_line_transforms.append(Transform3D(
					Basis.IDENTITY.scaled(Vector3(seg_len, 1.0, 0.24)),
					Vector3(mid, 0.015, coord + side * (ROAD_HALF - 0.55))
				))

			# Dashed yellow centerlines for crisp speed & lane sensation.
			var dash_count := 7
			for d in dash_count:
				var t := (float(d) + 0.5) / float(dash_count)
				var pos_along := lerpf(mid - seg_len * 0.45, mid + seg_len * 0.45, t)
				center_dash_transforms.append(Transform3D(
					Basis.IDENTITY.scaled(Vector3(0.28, 1.0, 3.8)),
					Vector3(coord, 0.016, pos_along)
				))
				center_dash_transforms.append(Transform3D(
					Basis.IDENTITY.scaled(Vector3(3.8, 1.0, 0.28)),
					Vector3(pos_along, 0.016, coord)
				))

	# Clean crosswalk zebra bars & stop bars at every intersection approach.
	for ix in INTERSECTIONS:
		for iz in INTERSECTIONS:
			for side: float in [-1.0, 1.0]:
				# Stop bars
				edge_line_transforms.append(Transform3D(
					Basis.IDENTITY.scaled(Vector3(ROAD_WIDTH - 1.2, 1.0, 0.45)),
					Vector3(ix, 0.016, iz + side * (ROAD_HALF + 2.8))
				))
				edge_line_transforms.append(Transform3D(
					Basis.IDENTITY.scaled(Vector3(0.45, 1.0, ROAD_WIDTH - 1.2)),
					Vector3(ix + side * (ROAD_HALF + 2.8), 0.016, iz)
				))
				# Zebra bars
				for z_idx in range(-5, 6):
					var offset := float(z_idx) * 1.25
					crosswalk_transforms.append(Transform3D(
						Basis.IDENTITY.scaled(Vector3(0.62, 1.0, 2.1)),
						Vector3(ix + offset, 0.016, iz + side * (ROAD_HALF + 1.15))
					))
					crosswalk_transforms.append(Transform3D(
						Basis.IDENTITY.scaled(Vector3(2.1, 1.0, 0.62)),
						Vector3(ix + side * (ROAD_HALF + 1.15), 0.016, iz + offset)
					))

	var quad := PlaneMesh.new()
	quad.size = Vector2.ONE
	_add_styled_multimesh("RoadShoulders", quad, _shoulder_mat, shoulder_transforms)
	_add_styled_multimesh("AsphaltRoads", quad, _asphalt_mat, road_transforms)

	var white_mat := StandardMaterial3D.new()
	white_mat.albedo_color = Color("#EEF2F6")
	white_mat.roughness = 0.78
	_add_styled_multimesh("WhiteEdgeLines", quad, white_mat, edge_line_transforms)
	_add_styled_multimesh("CrosswalkBars", quad, white_mat, crosswalk_transforms)

	var yellow_mat := StandardMaterial3D.new()
	yellow_mat.albedo_color = Color("#FACC15")
	yellow_mat.roughness = 0.72
	_add_styled_multimesh("YellowCenterDashes", quad, yellow_mat, center_dash_transforms)


# ==============================================================================
# RUMBLE CURBS & CORNER CHEVRON SIGNAGE
# ==============================================================================

func _build_rumble_curbs_and_chevrons() -> void:
	var curb_transforms: Array[Transform3D] = []
	var chevron_transforms: Array[Transform3D] = []
	var post_transforms: Array[Transform3D] = []

	for ix in INTERSECTIONS:
		for iz in INTERSECTIONS:
			var is_outer_x := absf(ix) >= 135.0
			var is_outer_z := absf(iz) >= 135.0
			# Low beveled red/white visual rumble curbs at every intersection corner.
			for sx: float in [-1.0, 1.0]:
				for sz: float in [-1.0, 1.0]:
					curb_transforms.append(Transform3D(
						Basis.IDENTITY.scaled(Vector3(0.85, 0.05, 6.2)),
						Vector3(ix + sx * (ROAD_HALF + 0.42), 0.025, iz + sz * (ROAD_HALF + 3.8))
					))
					curb_transforms.append(Transform3D(
						Basis.IDENTITY.scaled(Vector3(6.2, 0.05, 0.85)),
						Vector3(ix + sx * (ROAD_HALF + 3.8), 0.025, iz + sz * (ROAD_HALF + 0.42))
					))

			# Bold chevron turn boards on outer corners so players read bends early!
			if is_outer_x and is_outer_z:
				var corner_x := ix + signf(ix) * (ROAD_HALF + 3.4)
				var corner_z := iz + signf(iz) * (ROAD_HALF + 3.4)
				for idx: float in [-1.0, 0.0, 1.0]:
					var yaw := atan2(-signf(ix), -signf(iz))
					var sign_pos := Vector3(corner_x - signf(ix) * idx * 2.4, 2.0, corner_z + signf(iz) * idx * 2.4)
					chevron_transforms.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(3.2, 1.5, 0.14)), sign_pos))
					post_transforms.append(Transform3D(Basis.IDENTITY.scaled(Vector3(0.18, 2.0, 0.18)), Vector3(sign_pos.x, 1.0, sign_pos.z)))
			elif is_outer_x or is_outer_z:
				var outward := Vector3(signf(ix) if is_outer_x else 0.0, 0.0, signf(iz) if is_outer_z else 0.0)
				var sign_pos := Vector3(ix, 2.05, iz) + outward * (ROAD_HALF + 3.4)
				var yaw := atan2(-outward.x, -outward.z)
				chevron_transforms.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(4.0, 1.5, 0.14)), sign_pos))
				post_transforms.append(Transform3D(Basis.IDENTITY.scaled(Vector3(0.20, 2.05, 0.20)), Vector3(sign_pos.x, 1.025, sign_pos.z)))

	var box := BoxMesh.new()
	box.size = Vector3.ONE
	_add_styled_multimesh("ApexRumbleCurbs", box, _rumble_mat, curb_transforms)
	_add_styled_multimesh("ChevronTurnSigns", box, _chevron_mat, chevron_transforms)

	var post_mat := StandardMaterial3D.new()
	post_mat.albedo_color = Color("#334155")
	post_mat.metallic = 0.65
	post_mat.roughness = 0.45
	_add_styled_multimesh("ChevronPosts", box, post_mat, post_transforms)


# ==============================================================================
# FORGIVING PERIMETER GUARDRAILS & CHAMFERED CORNERS
# ==============================================================================

func _build_perimeter_guardrails() -> void:
	var rail_body := StaticBody3D.new()
	rail_body.name = "PerimeterGuardrails"
	rail_body.collision_layer = 1
	rail_body.collision_mask = 1
	city.add_child(rail_body)

	var full_len := PERIMETER_HALF * 2.0 + 4.0
	var walls := [
		{"pos": Vector3(0.0, 0.9, -PERIMETER_HALF), "size": Vector3(full_len, 1.8, 1.2)},
		{"pos": Vector3(0.0, 0.9, PERIMETER_HALF), "size": Vector3(full_len, 1.8, 1.2)},
		{"pos": Vector3(-PERIMETER_HALF, 0.9, 0.0), "size": Vector3(1.2, 1.8, full_len)},
		{"pos": Vector3(PERIMETER_HALF, 0.9, 0.0), "size": Vector3(1.2, 1.8, full_len)},
	]

	var stripe_mat := StandardMaterial3D.new()
	stripe_mat.albedo_color = Color("#38BDF8")
	stripe_mat.emission_enabled = true
	stripe_mat.emission = Color("#38BDF8")
	stripe_mat.emission_energy_multiplier = 0.65

	for w in walls:
		var pos: Vector3 = w["pos"]
		var sz: Vector3 = w["size"]
		var col := CollisionShape3D.new()
		var box_shape := BoxShape3D.new()
		box_shape.size = sz
		col.shape = box_shape
		col.position = pos
		rail_body.add_child(col)

		var mesh_inst := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = sz
		mesh_inst.mesh = bm
		mesh_inst.position = pos
		mesh_inst.material_override = _barrier_mat
		rail_body.add_child(mesh_inst)

		# Crisp top safety strip for instant boundary readability.
		var strip := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3(sz.x, 0.16, sz.z)
		strip.mesh = sm
		strip.position = pos + Vector3(0.0, sz.y * 0.5 + 0.05, 0.0)
		strip.material_override = stripe_mat
		rail_body.add_child(strip)

	# 45-degree chamfered corner walls so players glide around outer corners cleanly.
	var corner_offset := PERIMETER_HALF - 4.0
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var yaw := atan2(-sx, -sz)
			var cpos := Vector3(sx * corner_offset, 0.9, sz * corner_offset)
			var csize := Vector3(14.0, 1.8, 1.2)
			var col := CollisionShape3D.new()
			var bshape := BoxShape3D.new()
			bshape.size = csize
			col.shape = bshape
			col.transform = Transform3D(Basis(Vector3.UP, yaw), cpos)
			rail_body.add_child(col)

			var cmesh := MeshInstance3D.new()
			var cbox := BoxMesh.new()
			cbox.size = csize
			cmesh.mesh = cbox
			cmesh.transform = Transform3D(Basis(Vector3.UP, yaw), cpos)
			cmesh.material_override = _barrier_mat
			rail_body.add_child(cmesh)


# ==============================================================================
# START / FINISH GANTRY ARCH & STREETLIGHTS
# ==============================================================================

func _build_start_gantry() -> void:
	var gantry := Node3D.new()
	gantry.name = "StartFinishGantry"
	gantry.position = Vector3(0.0, 0.0, 18.0)
	city.add_child(gantry)

	var pillar_mat := StandardMaterial3D.new()
	pillar_mat.albedo_color = Color("#1E293B")
	pillar_mat.metallic = 0.6
	pillar_mat.roughness = 0.35

	for side: float in [-1.0, 1.0]:
		var pillar := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(0.85, 7.2, 0.85)
		pillar.mesh = pm
		pillar.position = Vector3(side * (ROAD_HALF + 2.2), 3.6, 0.0)
		pillar.material_override = pillar_mat
		gantry.add_child(pillar)

	var beam := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(ROAD_WIDTH + 5.4, 1.15, 0.9)
	beam.mesh = bm
	beam.position = Vector3(0.0, 7.0, 0.0)
	beam.material_override = _chevron_mat
	gantry.add_child(beam)

	var check_img := Image.create(128, 32, false, Image.FORMAT_RGBA8)
	for y in 32:
		for x in 128:
			var is_white := (((x / 16) + (y / 16)) % 2) == 0
			check_img.set_pixel(x, y, Color("#F8FAFC") if is_white else Color("#0F172A"))
	var check_mat := StandardMaterial3D.new()
	check_mat.albedo_texture = ImageTexture.create_from_image(check_img)
	check_mat.roughness = 0.72
	var start_line := MeshInstance3D.new()
	var slm := PlaneMesh.new()
	slm.size = Vector2(ROAD_WIDTH - 0.6, 2.2)
	start_line.mesh = slm
	start_line.position = Vector3(0.0, 0.017, 0.0)
	start_line.material_override = check_mat
	gantry.add_child(start_line)


func _build_streetlights() -> void:
	var pole_transforms: Array[Transform3D] = []
	var arm_transforms: Array[Transform3D] = []
	var bulb_transforms: Array[Transform3D] = []
	var pool_transforms: Array[Transform3D] = []

	for coord in INTERSECTIONS:
		for seg_i in range(INTERSECTIONS.size() - 1):
			var mid := (INTERSECTIONS[seg_i] + INTERSECTIONS[seg_i + 1]) * 0.5
			for offset: float in [-18.0, 18.0]:
				var z_pos: float = mid + offset
				var side := 1.0 if offset > 0.0 else -1.0
				var base := Vector3(coord + side * (CORRIDOR_HALF + 1.0), 0.0, z_pos)
				pole_transforms.append(Transform3D(Basis.IDENTITY.scaled(Vector3(0.24, 6.2, 0.24)), base + Vector3(0.0, 3.1, 0.0)))
				arm_transforms.append(Transform3D(Basis.IDENTITY.scaled(Vector3(2.2, 0.18, 0.18)), base + Vector3(-side * 1.0, 6.1, 0.0)))
				bulb_transforms.append(Transform3D(Basis.IDENTITY.scaled(Vector3(0.85, 0.14, 0.36)), base + Vector3(-side * 1.9, 5.95, 0.0)))
				pool_transforms.append(Transform3D(Basis.IDENTITY.scaled(Vector3(10.0, 1.0, 11.0)), base + Vector3(-side * 3.6, 0.021, 0.0)))

	var box := BoxMesh.new()
	box.size = Vector3.ONE
	var pole_mat := StandardMaterial3D.new()
	pole_mat.albedo_color = Color("#334155")
	pole_mat.metallic = 0.65
	pole_mat.roughness = 0.42
	_add_styled_multimesh("StreetlightPoles", box, pole_mat, pole_transforms)
	_add_styled_multimesh("StreetlightArms", box, pole_mat, arm_transforms)
	_add_styled_multimesh("StreetlightBulbs", box, _lamp_glow_mat, bulb_transforms)

	var p_img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var d := Vector2((x - 31.5) / 31.5, (y - 31.5) / 31.5).length()
			var alpha := pow(clampf(1.0 - d, 0.0, 1.0), 2.2) * 0.18
			p_img.set_pixel(x, y, Color(1.0, 0.89, 0.64, alpha))
	var pool_mat := StandardMaterial3D.new()
	pool_mat.albedo_texture = ImageTexture.create_from_image(p_img)
	pool_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pool_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	pool_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pool_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	var pool_mesh := PlaneMesh.new()
	pool_mesh.size = Vector2.ONE
	_add_styled_multimesh("StreetlightPools", pool_mesh, pool_mat, pool_transforms)


# ==============================================================================
# BUILDINGS & LANDMARKS (CLEAR OF DRIVING LINE & SHOULDERS)
# ==============================================================================

func _build_blocks() -> void:
	var palette: Array[PackedScene] = [large_building, medium_building, small_building]
	for x_index in range(INTERSECTIONS.size() - 1):
		for z_index in range(INTERSECTIONS.size() - 1):
			var center := Vector3(
				(INTERSECTIONS[x_index] + INTERSECTIONS[x_index + 1]) * 0.5,
				0.0,
				(INTERSECTIONS[z_index] + INTERSECTIONS[z_index + 1]) * 0.5
			)
			# Concrete block plaza pad cleanly raised slightly off the grass.
			var plaza := MeshInstance3D.new()
			var pm := BoxMesh.new()
			pm.size = Vector3(44.0, 0.08, 44.0)
			plaza.mesh = pm
			plaza.position = center + Vector3(0.0, 0.04, 0.0)
			plaza.material_override = _shoulder_mat
			city.add_child(plaza)

			var choice := rng.randi_range(0, 2)
			var pack: PackedScene = palette[choice]
			var yaw: float = [0.0, PI * 0.5, PI, PI * 1.5][rng.randi_range(0, 3)]
			var local_center := Vector3(1.0, 0.0, -8.0)
			var collision_size := Vector3(20.0, 28.0, 16.0)
			if choice == 1:
				local_center = Vector3(0.0, 0.0, -6.0)
				collision_size = Vector3(14.0, 25.0, 12.0)
			elif choice == 2:
				local_center = Vector3(-1.0, 0.0, -6.0)
				collision_size = Vector3(12.0, 18.0, 12.0)

			var model_origin := center + Vector3(0.0, 0.08, 0.0) - local_center.rotated(Vector3.UP, yaw)
			var building := pack.instantiate() as Node3D
			city.add_child(building)
			building.name = "CityBuilding"
			building.position = model_origin
			building.rotation.y = yaw
			_fix_building_materials_recursive(building)
			_add_building_collision(building, local_center, collision_size)


func _fix_building_materials_recursive(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for surface in mi.mesh.get_surface_count():
				var source := mi.mesh.surface_get_material(surface) as StandardMaterial3D
				if source != null:
					mi.set_surface_override_material(surface, _fixed_material(source))
	for child in node.get_children():
		_fix_building_materials_recursive(child)


func _fixed_material(source: StandardMaterial3D) -> StandardMaterial3D:
	var texture_path := source.albedo_texture.resource_path if source.albedo_texture else ""
	var key := source.resource_name + "|" + texture_path
	var fixed := fixed_materials.get(key) as StandardMaterial3D
	if fixed == null:
		fixed = source.duplicate() as StandardMaterial3D
		fixed.vertex_color_use_as_albedo = false
		if source.resource_name.to_lower().contains("redbrick"):
			fixed.albedo_color = Color.WHITE
			fixed.roughness = 0.92
		fixed_materials[key] = fixed
	return fixed


func _add_building_collision(building: Node3D, local_center: Vector3, size: Vector3) -> void:
	# Clean box collider guarantees zero jagged mesh edges to snag cars.
	var body := StaticBody3D.new()
	body.name = "BuildingCollision"
	body.collision_layer = 1
	body.collision_mask = 1
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	col.position = local_center + Vector3(0.0, size.y * 0.5, 0.0)
	body.add_child(col)
	building.add_child(body)


# ==============================================================================
# VEGETATION (SET WELL BACK FROM ROAD & SHOULDERS)
# ==============================================================================

func _build_vegetation() -> void:
	var nature_scene := load("res://low_poly_nature_free/scene.gltf") as PackedScene
	if nature_scene == null:
		return

	var tree_species: Array[String] = [
		"Tree_Mat_tree_0", "Tree_001_Mat_tree_0", "Tree_007_Mat_tree_0",
		"Tree_010_Mat_tree_0", "Tree_018_Mat_tree_0",
	]
	var flower_species: Array[String] = ["Flowers_001_Mat_tree_0", "Flowers_005_Mat_tree_0", "Flowers_014_Mat_tree_0"]
	var ground_species: Array[String] = ["Grass_Mat_tree_0", "Grass_004_Mat_tree_0", "Grass_008_Mat_tree_0"]
	var nature_species: Array[String] = tree_species + flower_species + ground_species

	var source_root := nature_scene.instantiate() as Node3D
	if source_root == null:
		return
	source_root.visible = false
	city.add_child(source_root)
	var nature_meshes: Dictionary = {}
	var nature_bases: Dictionary = {}
	_collect_nature_meshes(source_root, nature_species, nature_meshes, nature_bases)
	source_root.free()

	var transform_batches: Array[Array] = []
	var batch_lookup: Dictionary = {}
	for species in nature_species:
		var batch: Array[Transform3D] = []
		batch_lookup[species] = transform_batches.size()
		transform_batches.append(batch)

	var detail_index := 0
	for bx in range(INTERSECTIONS.size() - 1):
		for bz in range(INTERSECTIONS.size() - 1):
			var cx := (INTERSECTIONS[bx] + INTERSECTIONS[bx + 1]) * 0.5
			var cz := (INTERSECTIONS[bz] + INTERSECTIONS[bz + 1]) * 0.5
			# Place trees cleanly on the four corners of each block plaza — far from traffic!
			for corner: Vector2 in [Vector2(-19.0, -19.0), Vector2(19.0, -19.0), Vector2(-19.0, 19.0), Vector2(19.0, 19.0)]:
				var pos := Vector3(cx + corner.x, 0.08, cz + corner.y)
				var species: String = tree_species[detail_index % tree_species.size()]
				_append_nature_transform(transform_batches, batch_lookup, nature_bases, species, pos, rng.randf_range(0.68, 0.92), rng.randf_range(0.0, TAU))
				var grass: String = ground_species[detail_index % ground_species.size()]
				_append_nature_transform(transform_batches, batch_lookup, nature_bases, grass, pos + Vector3(1.6, 0.0, 1.1), rng.randf_range(0.55, 0.78), rng.randf_range(0.0, TAU))
				if detail_index % 2 == 0:
					var flower: String = flower_species[detail_index % flower_species.size()]
					_append_nature_transform(transform_batches, batch_lookup, nature_bases, flower, pos + Vector3(-1.4, 0.0, 1.2), rng.randf_range(0.45, 0.62), rng.randf_range(0.0, TAU))
				detail_index += 1

	for i in nature_species.size():
		var species := nature_species[i]
		var transforms: Array[Transform3D] = transform_batches[i]
		if not transforms.is_empty() and nature_meshes.has(species):
			_add_styled_multimesh("Nature_" + species.replace(".", "_"), nature_meshes[species], null, transforms)


func _collect_nature_meshes(node: Node, wanted: Array[String], meshes: Dictionary, bases: Dictionary) -> void:
	if node is MeshInstance3D:
		var mesh_node := node as MeshInstance3D
		if mesh_node.mesh != null and wanted.has(String(mesh_node.name)):
			var species := String(mesh_node.name)
			meshes[species] = mesh_node.mesh
			bases[species] = mesh_node.global_basis.orthonormalized()
	for child in node.get_children():
		_collect_nature_meshes(child, wanted, meshes, bases)


func _append_nature_transform(batches: Array[Array], lookup: Dictionary, bases: Dictionary, species: String, pos: Vector3, scale_val: float, yaw: float) -> void:
	if not bases.has(species):
		return
	var transforms: Array[Transform3D] = batches[lookup[species]]
	var orientation: Basis = Basis(Vector3.UP, yaw) * bases[species]
	transforms.append(Transform3D(orientation.scaled(Vector3.ONE * scale_val), pos))


func _add_styled_multimesh(batch_name: String, mesh: Mesh, material: Material, transforms: Array[Transform3D]) -> void:
	if transforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
	mm.custom_aabb = AABB(Vector3(-220.0, -2.0, -220.0), Vector3(440.0, 40.0, 440.0))
	var inst := MultiMeshInstance3D.new()
	inst.name = batch_name
	inst.multimesh = mm
	if material != null:
		inst.material_override = material
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	city.add_child(inst)


# ==============================================================================
# SPAWN PLAYER VEHICLE
# ==============================================================================

func _build_spawn_camera() -> void:
	var marker := Marker3D.new()
	marker.name = "PlayerSpawn"
	marker.position = Vector3(0.0, 0.25, 34.0)
	add_child(marker)

	var vehicle_pack := load("res://scenes/vehicles/PlayerVehicle.tscn") as PackedScene
	if vehicle_pack == null:
		push_error("Player vehicle scene could not be loaded.")
		return
	player_vehicle = vehicle_pack.instantiate() as CharacterBody3D
	player_vehicle.name = "PlayerVehicle"
	var vehicle_controller := player_vehicle as StreetlineVehicle
	if vehicle_controller != null:
		vehicle_controller.model_path = GameManager.selected_vehicle_path
	add_child(player_vehicle)
	player_vehicle.global_position = marker.global_position
	if vehicle_controller != null:
		vehicle_controller.set_spawn_transform()
