extends Node

const ASSET := "res://assets/Downtown_City_MegaKit_Standard_/Exports/glTF (Godot)/"

var street: PackedScene
var cross: PackedScene
var large_building: PackedScene
var medium_building: PackedScene
var small_building: PackedScene
var city := Node3D.new()
var rng := RandomNumberGenerator.new()
var player_vehicle: CharacterBody3D
var fixed_materials: Dictionary = {}
var prepared_road_meshes: Dictionary = {}
var sidewalk_material: StandardMaterial3D
var sidewalk_transforms: Array[Transform3D] = []
var curb_transforms: Array[Transform3D] = []
var lane_marking_transforms: Array[Transform3D] = []

func _ready() -> void:
	street = load(ASSET + "Street_2Lane_noSidewalk.gltf") as PackedScene
	cross = load(ASSET + "Street_4WayIntersection.gltf") as PackedScene
	large_building = load(ASSET + "Building_Large_2.gltf") as PackedScene
	medium_building = load(ASSET + "Building_Medium_2_001.gltf") as PackedScene
	small_building = load(ASSET + "Building_Small_1.gltf") as PackedScene
	if street == null or cross == null or large_building == null or medium_building == null or small_building == null:
		push_error("Downtown City MegaKit glTF import failed.")
		return
	rng.seed = 2411
	city.name = "Downtown"
	add_child(city)
	_build_environment()
	_build_roads()
	_build_sidewalk_surfaces()
	_build_lane_markings()
	_build_blocks()
	_build_vegetation()
	_build_spawn_camera()

func _instance(pack: PackedScene, parent: Node, pos: Vector3, yaw: float = 0.0) -> Node3D:
	var item := pack.instantiate() as Node3D
	parent.add_child(item)
	item.position = pos
	item.rotation.y = yaw
	_prepare_instance_meshes(item, pack == street or pack == cross)
	return item

func _prepare_instance_meshes(node: Node, is_road: bool) -> void:
	if node is MeshInstance3D:
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh != null:
			if is_road:
				var source_mesh := mesh_instance.mesh as ArrayMesh
				if source_mesh != null:
					var mesh_key := source_mesh.get_instance_id()
					var road_mesh := prepared_road_meshes.get(mesh_key) as ArrayMesh
					if road_mesh == null:
						road_mesh = _make_road_mesh(source_mesh)
						prepared_road_meshes[mesh_key] = road_mesh
					mesh_instance.mesh = road_mesh
			else:
				_fix_building_materials(mesh_instance)
	for child in node.get_children():
		_prepare_instance_meshes(child, is_road)

func _make_road_mesh(source: ArrayMesh) -> ArrayMesh:
	var result := ArrayMesh.new()
	var surfaces_to_keep := mini(source.get_surface_count(), 2)
	for surface in surfaces_to_keep:
		var material := source.surface_get_material(surface) as StandardMaterial3D
		if material == null:
			continue
		var fixed := _fixed_material(material)
		var arrays := source.surface_get_arrays(surface)
		result.add_surface_from_arrays(source.surface_get_primitive_type(surface), arrays)
		result.surface_set_material(result.get_surface_count() - 1, fixed)
	return result

func _fixed_material(source: StandardMaterial3D) -> StandardMaterial3D:
	var texture_path := source.albedo_texture.resource_path if source.albedo_texture else ""
	var key := source.resource_name + "|" + texture_path
	var fixed := fixed_materials.get(key) as StandardMaterial3D
	if fixed == null:
		fixed = source.duplicate() as StandardMaterial3D
		# The pack's imported vertex colors contain red masks. Authored textures
		# already provide the intended asphalt, markings, and facade colors.
		fixed.vertex_color_use_as_albedo = false
		if source.resource_name.to_lower().contains("asphalt"):
			fixed.albedo_color = Color(0.48, 0.50, 0.51)
			fixed.metallic = 0.0
			fixed.roughness = 0.96
		if source.resource_name.to_lower().contains("redbrick"):
			fixed.albedo_color = Color.WHITE
			fixed.roughness = 0.92
		fixed_materials[key] = fixed
	return fixed

func _fix_building_materials(mesh_instance: MeshInstance3D) -> void:
	var source_mesh := mesh_instance.mesh
	if source_mesh == null:
		return
	for surface in source_mesh.get_surface_count():
		var source := source_mesh.surface_get_material(surface) as StandardMaterial3D
		if source != null:
			mesh_instance.set_surface_override_material(surface, _fixed_material(source))

func _build_environment() -> void:
	var env := WorldEnvironment.new()
	var world := Environment.new()
	world.background_mode = Environment.BG_SKY
	world.sky = Sky.new()
	world.sky.sky_material = ProceduralSkyMaterial.new()
	world.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	world.ambient_light_energy = 0.85
	world.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = world
	add_child(env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48.0, -32.0, 0.0)
	sun.light_energy = 1.0
	sun.shadow_enabled = false
	add_child(sun)

	# Keep a broad fallback ground below the rendered road/sidewalk surfaces.
	var ground := StaticBody3D.new()
	ground.name = "ContinuousCityGround"
	var mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(400.0, 400.0)
	mesh.mesh = plane
	mesh.position.y = -0.24
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.64, 0.64, 0.61)
		
	
	
		
	
	
	
	mat.albedo_texture = load(ASSET + "T_Concrete_BaseColor.png") as Texture2D
	mat.uv1_scale = Vector3(72.0, 72.0, 1.0)
	mat.roughness = 0.98
	mesh.material_override = mat
	ground.add_child(mesh)
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(400.0, 0.2, 400.0)
	collider.shape = shape
	collider.position.y = -0.1
	ground.add_child(collider)
	add_child(ground)

func _build_roads() -> void:
	# Regular five-by-five street grid; each block and lane is placed once.
	var intersections: Array[float] = [-84.0, -42.0, 0.0, 42.0, 84.0]
	var road_transforms: Array[Transform3D] = []
	var intersection_transforms: Array[Transform3D] = []
	for x in intersections:
		for z in intersections:
			intersection_transforms.append(Transform3D(Basis.IDENTITY, Vector3(x, 0.15, z)))
			_add_intersection_sidewalks(Vector3(x, 0.0, z))

	for x in intersections:
		for i in range(intersections.size() - 1):
			var midpoint_z := (intersections[i] + intersections[i + 1]) * 0.5
			for offset in [-9.0, -3.0, 3.0, 9.0]:
				var z: float = midpoint_z + offset
				road_transforms.append(Transform3D(Basis.IDENTITY, Vector3(x, 0.15, z)))
			_add_straight_sidewalks(Vector3(x, 0.0, midpoint_z), false)

	for z in intersections:
		for i in range(intersections.size() - 1):
			var midpoint_x := (intersections[i] + intersections[i + 1]) * 0.5
			for offset in [-9.0, -3.0, 3.0, 9.0]:
				var x: float = midpoint_x + offset
				road_transforms.append(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(x, 0.15, z)))
			_add_straight_sidewalks(Vector3(midpoint_x, 0.0, z), true)

	_build_road_batch(street, road_transforms, "StreetNetwork")
	_build_road_batch(cross, intersection_transforms, "IntersectionNetwork")

func _build_lane_markings() -> void:
	var intersections: Array[float] = [-84.0, -42.0, 0.0, 42.0, 84.0]
	var white := StandardMaterial3D.new()
	white.albedo_color = Color(0.88, 0.89, 0.86)
	white.roughness = 1.0
	var stripe_mesh := BoxMesh.new()
	stripe_mesh.size = Vector3.ONE
	stripe_mesh.material = white
	for x in intersections:
		for z in intersections:
			# The kit intersection already includes zebra decals.
			# These stop bars are the only extra junction markings.
			for side in [-1.0, 1.0]:
				# Stop bars sit behind each crosswalk on the approach.
				lane_marking_transforms.append(Transform3D(Basis.IDENTITY.scaled(Vector3(5.7, 0.025, 0.18)), Vector3(x, 0.02, z + side * 7.35)))
				lane_marking_transforms.append(Transform3D(Basis.IDENTITY.scaled(Vector3(0.18, 0.025, 5.7)), Vector3(x + side * 7.35, 0.02, z)))
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = stripe_mesh
	multimesh.instance_count = lane_marking_transforms.size()
	for i in lane_marking_transforms.size():
		multimesh.set_instance_transform(i, lane_marking_transforms[i])
	multimesh.custom_aabb = AABB(Vector3(-110.0, -0.1, -110.0), Vector3(220.0, 1.0, 220.0))
	var markings := MultiMeshInstance3D.new()
	markings.name = "CrosswalksAndStopLines"
	markings.multimesh = multimesh
	markings.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	city.add_child(markings)

func _find_mesh_instance(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		return node as MeshInstance3D
	for child in node.get_children():
		var found := _find_mesh_instance(child)
		if found != null:
			return found
	return null

func _build_road_batch(pack: PackedScene, transforms: Array[Transform3D], batch_name: String) -> void:
	var sample := pack.instantiate()
	var source_instance := _find_mesh_instance(sample)
	if source_instance == null or not source_instance.mesh is ArrayMesh:
		push_error("Road kit mesh could not be prepared: " + batch_name)
		sample.free()
		return
	var source_mesh := source_instance.mesh as ArrayMesh
	var mesh_key := source_mesh.get_instance_id()
	var batch_mesh := prepared_road_meshes.get(mesh_key) as ArrayMesh
	if batch_mesh == null:
		batch_mesh = _make_road_mesh(source_mesh)
		prepared_road_meshes[mesh_key] = batch_mesh
	sample.free()

	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = batch_mesh
	multimesh.instance_count = transforms.size()
	for i in transforms.size():
		multimesh.set_instance_transform(i, transforms[i])
	multimesh.custom_aabb = AABB(Vector3(-110.0, -1.0, -110.0), Vector3(220.0, 5.0, 220.0))
	var batch := MultiMeshInstance3D.new()
	batch.name = batch_name
	batch.multimesh = multimesh
	city.add_child(batch)

func _add_straight_sidewalks(center: Vector3, horizontal: bool) -> void:
	for side in [-1.0, 1.0]:
		var sidewalk_center := center + (Vector3(0.0, 0.02, side * 4.5) if horizontal else Vector3(side * 4.5, 0.02, 0.0))
		var sidewalk_scale := Vector3(24.0, 1.0, 3.0) if horizontal else Vector3(3.0, 1.0, 24.0)
		sidewalk_transforms.append(Transform3D(Basis.IDENTITY.scaled(sidewalk_scale), sidewalk_center))
		var curb_center := center + (Vector3(0.0, 0.075, side * 3.08) if horizontal else Vector3(side * 3.08, 0.075, 0.0))
		var curb_scale := Vector3(24.0, 0.15, 0.16) if horizontal else Vector3(0.16, 0.15, 24.0)
		curb_transforms.append(Transform3D(Basis.IDENTITY.scaled(curb_scale), curb_center))

func _add_intersection_sidewalks(center: Vector3) -> void:
	for x_side in [-1.0, 1.0]:
		for z_side in [-1.0, 1.0]:
			var corner := center + Vector3(x_side * 6.0, 0.02, z_side * 6.0)
			sidewalk_transforms.append(Transform3D(Basis.IDENTITY.scaled(Vector3(6.0, 1.0, 6.0)), corner))
			var curb_x := center + Vector3(x_side * 3.08, 0.075, z_side * 6.0)
			var curb_z := center + Vector3(x_side * 6.0, 0.075, z_side * 3.08)
			curb_transforms.append(Transform3D(Basis.IDENTITY.scaled(Vector3(0.16, 0.15, 6.0)), curb_x))
			curb_transforms.append(Transform3D(Basis.IDENTITY.scaled(Vector3(6.0, 0.15, 0.16)), curb_z))

func _build_sidewalk_surfaces() -> void:
	if sidewalk_material == null:
		sidewalk_material = StandardMaterial3D.new()
		sidewalk_material.albedo_color = Color(0.57, 0.59, 0.58)
		sidewalk_material.roughness = 0.96
	var sidewalk_multi := MultiMesh.new()
	sidewalk_multi.transform_format = MultiMesh.TRANSFORM_3D
	var sidewalk_plane := PlaneMesh.new()
	sidewalk_plane.size = Vector2.ONE
	sidewalk_plane.material = sidewalk_material
	sidewalk_multi.mesh = sidewalk_plane
	sidewalk_multi.instance_count = sidewalk_transforms.size()
	for i in sidewalk_transforms.size():
		sidewalk_multi.set_instance_transform(i, sidewalk_transforms[i])
	var sidewalk_instance := MultiMeshInstance3D.new()
	sidewalk_instance.name = "BlockSidewalks"
	sidewalk_instance.multimesh = sidewalk_multi
	city.add_child(sidewalk_instance)

	var curb_multi := MultiMesh.new()
	curb_multi.transform_format = MultiMesh.TRANSFORM_3D
	var curb_box := BoxMesh.new()
	curb_box.size = Vector3.ONE
	curb_box.material = sidewalk_material
	curb_multi.mesh = curb_box
	curb_multi.instance_count = curb_transforms.size()
	for i in curb_transforms.size():
		curb_multi.set_instance_transform(i, curb_transforms[i])
	var curb_instance := MultiMeshInstance3D.new()
	curb_instance.name = "RoadCurbs"
	curb_instance.multimesh = curb_multi
	city.add_child(curb_instance)

func _build_vegetation() -> void:
	var nature_scene := load("res://low_poly_nature_free/scene.gltf") as PackedScene
	if nature_scene == null:
		push_warning("Nature pack could not be loaded; street planting was skipped.")
		return
	var tree_species: Array[String] = [
		"Tree_Mat_tree_0", "Tree_001_Mat_tree_0", "Tree_007_Mat_tree_0",
		"Tree_010_Mat_tree_0", "Tree_018_Mat_tree_0"
	]
	var flower_species: Array[String] = ["Flowers_001_Mat_tree_0", "Flowers_005_Mat_tree_0", "Flowers_014_Mat_tree_0"]
	var ground_species: Array[String] = ["Grass_Mat_tree_0", "Grass_004_Mat_tree_0", "Grass_008_Mat_tree_0"]
	var rock_species: Array[String] = ["Stone_Mat_tree_0", "Stone_003_Mat_tree_0"]
	var nature_species: Array[String] = tree_species + flower_species + ground_species + rock_species
	var source_root := nature_scene.instantiate() as Node3D
	if source_root == null:
		return
	source_root.visible = false
	city.add_child(source_root)
	var nature_meshes: Dictionary = {}
	var nature_bases: Dictionary = {}
	_collect_nature_meshes(source_root, nature_species, nature_meshes, nature_bases)
	source_root.free()
	for species in nature_species:
		if not nature_meshes.has(species):
			push_warning("Nature species missing from imported pack: " + species)
	var transform_batches: Array[Array] = []
	var batch_lookup: Dictionary = {}
	for species in nature_species:
		var batch: Array[Transform3D] = []
		batch_lookup[species] = transform_batches.size()
		transform_batches.append(batch)
	var intersections: Array[float] = [-84.0, -42.0, 0.0, 42.0, 84.0]
	var tree_index := 0
	for road_x in intersections:
		for z in range(-78, 79, 18):
			if _near_intersection(float(z), intersections, 11.0):
				continue
			for side in [-1.0, 1.0]:
				var species: String = tree_species[tree_index % tree_species.size()]
				var position := Vector3(road_x + side * 5.05, 0.0, float(z))
				_append_nature_transform(transform_batches, batch_lookup, nature_bases, species, position, rng.randf_range(0.55, 0.72), rng.randf_range(0.0, TAU))
				tree_index += 1
	for road_z in intersections:
		for x in range(-78, 79, 18):
			if _near_intersection(float(x), intersections, 11.0):
				continue
			for side in [-1.0, 1.0]:
				var species: String = tree_species[tree_index % tree_species.size()]
				var position := Vector3(float(x), 0.0, road_z + side * 5.05)
				_append_nature_transform(transform_batches, batch_lookup, nature_bases, species, position, rng.randf_range(0.55, 0.72), rng.randf_range(0.0, TAU))
				tree_index += 1
	var detail_index := 0
	for block_x in range(4):
		for block_z in range(4):
			var center_x := float(block_x) * 42.0 - 63.0
			var center_z := float(block_z) * 42.0 - 63.0
			for corner in [Vector2(-12.0, -12.0), Vector2(12.0, -12.0), Vector2(-12.0, 12.0), Vector2(12.0, 12.0)]:
				var corner_offset: Vector2 = corner
				var plant_x: float = center_x + corner_offset.x + rng.randf_range(-0.8, 0.8)
				var plant_z: float = center_z + corner_offset.y + rng.randf_range(-0.8, 0.8)
				var position := Vector3(plant_x, 0.0, plant_z)
				var grass: String = ground_species[detail_index % ground_species.size()]
				_append_nature_transform(transform_batches, batch_lookup, nature_bases, grass, position, rng.randf_range(0.48, 0.72), rng.randf_range(0.0, TAU))
				if detail_index % 2 == 0:
					var flower: String = flower_species[detail_index % flower_species.size()]
					_append_nature_transform(transform_batches, batch_lookup, nature_bases, flower, position + Vector3(1.1, 0.0, 0.7), rng.randf_range(0.36, 0.52), rng.randf_range(0.0, TAU))
				if detail_index % 4 == 0:
					var rock: String = rock_species[floori(float(detail_index) / 4.0) % rock_species.size()]
					_append_nature_transform(transform_batches, batch_lookup, nature_bases, rock, position + Vector3(-0.8, 0.0, 0.6), rng.randf_range(0.38, 0.55), rng.randf_range(0.0, TAU))
				detail_index += 1
	for species_index in nature_species.size():
		var species := nature_species[species_index]
		var transforms: Array[Transform3D] = transform_batches[species_index]
		if not transforms.is_empty():
			_add_multimesh("Nature_" + species.replace(".", "_"), nature_meshes[species], transforms)

func _collect_nature_meshes(node: Node, wanted: Array[String], meshes: Dictionary, bases: Dictionary) -> void:
	if node is MeshInstance3D:
		var mesh_node := node as MeshInstance3D
		if mesh_node.mesh != null:
			var species := String(mesh_node.name)
			if wanted.has(species):
				meshes[species] = mesh_node.mesh
				bases[species] = mesh_node.global_basis.orthonormalized()
	for child in node.get_children():
		_collect_nature_meshes(child, wanted, meshes, bases)

func _append_nature_transform(batches: Array[Array], lookup: Dictionary, bases: Dictionary, species: String, position: Vector3, scale: float, yaw: float) -> void:
	if not bases.has(species):
		return
	var transforms: Array[Transform3D] = batches[lookup[species]]
	var orientation: Basis = Basis(Vector3.UP, yaw) * bases[species]
	transforms.append(Transform3D(orientation.scaled(Vector3.ONE * scale), position))

func _near_intersection(value: float, coordinates: Array[float], distance: float) -> bool:
	for coordinate in coordinates:
		if absf(value - coordinate) < distance:
			return true
	return false

func _add_multimesh(batch_name: String, mesh: Mesh, transforms: Array[Transform3D]) -> void:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = transforms.size()
	for i in transforms.size():
		multimesh.set_instance_transform(i, transforms[i])
	multimesh.custom_aabb = AABB(Vector3(-110.0, -1.0, -110.0), Vector3(220.0, 35.0, 220.0))
	var instance := MultiMeshInstance3D.new()
	instance.name = batch_name
	instance.multimesh = multimesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	city.add_child(instance)

func _build_blocks() -> void:
	var intersections: Array[float] = [-84.0, -42.0, 0.0, 42.0, 84.0]
	var palette: Array[PackedScene] = [large_building, medium_building, small_building]
	for x_index in range(intersections.size() - 1):
		for z_index in range(intersections.size() - 1):
			var center := Vector3(
				(intersections[x_index] + intersections[x_index + 1]) * 0.5 + rng.randf_range(-1.0, 1.0),
				0.15,
				(intersections[z_index] + intersections[z_index + 1]) * 0.5 + rng.randf_range(-1.0, 1.0)
			)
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
			var model_origin := center - local_center.rotated(Vector3.UP, yaw)
			var building := _instance(pack, city, model_origin, yaw)
			building.name = "CityBuilding"
			_add_building_collisions(building)
			_add_building_lod(building, local_center, collision_size)

func _add_building_collisions(building: Node3D) -> void:
	var meshes: Array[Node] = []
	_collect_mesh_instances(building, meshes)
	var body := StaticBody3D.new()
	body.name = "BuildingCollision"
	body.collision_layer = 1
	body.collision_mask = 1
	building.add_child(body)
	var inverse_building := building.global_transform.affine_inverse()
	for index in meshes.size():
		var mesh_instance := meshes[index] as MeshInstance3D
		if mesh_instance.mesh == null:
			continue
		var shape := mesh_instance.mesh.create_trimesh_shape()
		if shape == null:
			continue
		var shape_node := CollisionShape3D.new()
		shape_node.name = "StaticSurface_%02d" % index
		shape_node.shape = shape
		shape_node.transform = inverse_building * mesh_instance.global_transform
		body.add_child(shape_node)

func _add_building_lod(building: Node3D, local_center: Vector3, size: Vector3) -> void:
	var visual_nodes: Array[Node] = []
	_collect_mesh_instances(building, visual_nodes)
	for node in visual_nodes:
		var mesh_instance := node as MeshInstance3D
		mesh_instance.visibility_range_end = 150.0

	var proxy := MeshInstance3D.new()
	proxy.name = "DistantBuildingProxy"
	var box := BoxMesh.new()
	box.size = Vector3(size.x, size.y, size.z)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.38, 0.42, 0.44)
	material.roughness = 0.96
	box.material = material
	proxy.mesh = box
	proxy.position = local_center + Vector3(0.0, size.y * 0.5, 0.0)
	proxy.visibility_range_begin = 150.0
	proxy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	building.add_child(proxy)

func _collect_mesh_instances(node: Node, result: Array[Node]) -> void:
	for child in node.get_children():
		if child is MeshInstance3D:
			result.append(child)
		_collect_mesh_instances(child, result)

func _build_spawn_camera() -> void:
	var marker := Marker3D.new()
	marker.name = "PlayerSpawn"
	marker.position = Vector3(0.0, 0.65, 24.0)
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
	player_vehicle.set_spawn_transform()
