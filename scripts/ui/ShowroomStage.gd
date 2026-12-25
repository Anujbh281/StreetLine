extends Node
class_name ShowroomStage

## Persistent shared 3D warehouse showroom stage for both MainMenu and Garage.
## Instantiates warehouse_lowpoly_garage_carport and caches all 4 car PackedScenes
## once so switching MainMenu <-> Garage is near-instant with zero disk reload.

const VehicleCustomizer := preload("res://scripts/vehicles/VehicleCustomizer.gd")
const GARAGE_MODEL_PATH := "res://assets/garage/warehouse_lowpoly_garage_carport/scene.gltf"
const GARAGE_SCENE_PATH := "res://scenes/menus/Garage.tscn"
const MAINMENU_SCENE_PATH := "res://scenes/menus/MainMenu.tscn"

const CARS := [
	"res://resources/vehicles/corvette_stingray.tres",
	"res://resources/vehicles/ferrari_f599.tres",
	"res://resources/vehicles/honda_civic_type_r.tres",
	"res://resources/vehicles/porsche_panamera.tres",
]

var viewport: SubViewport
var world_root: Node3D
var garage_root: Node3D
var car_root: Node3D
var camera: Camera3D
var glow: OmniLight3D

var garage_bounds := AABB(Vector3(-28.0, 0.0, -13.0), Vector3(56.0, 12.0, 26.0))
var garage_floor_y := 0.0
var garage_ceiling_y := 12.0

var _car_scene_cache: Dictionary = {}
var _current_car_index := -1
var _initialized := false


static func get_or_create(tree: SceneTree):
	var sm := tree.root.get_node_or_null("SceneManager")
	if sm == null:
		return null
	var existing := sm.get_node_or_null("ShowroomStage")
	if existing != null:
		return existing
	var stage := new()
	stage.name = "ShowroomStage"
	sm.add_child(stage)
	stage.ensure_built()
	return stage


func ensure_built() -> void:
	if _initialized:
		return
	_initialized = true

	# Preload Garage & MainMenu scenes + car models into cache once
	ResourceLoader.load(GARAGE_SCENE_PATH)
	ResourceLoader.load(MAINMENU_SCENE_PATH)
	for cpath in CARS:
		var cfg := load(cpath) as VehicleConfiguration
		if cfg != null and ResourceLoader.exists(cfg.model_path):
			_car_scene_cache[cpath] = load(cfg.model_path)

	viewport = SubViewport.new()
	viewport.name = "SharedShowroomViewport"
	viewport.size = Vector2i(1600, 900)
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	if DisplayServer.get_name() != "headless":
		viewport.msaa_3d = Viewport.MSAA_4X

	world_root = Node3D.new()
	viewport.add_child(world_root)

	var env_node := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#0F0D1E")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#94A3C8")
	env.ambient_light_energy = 0.62
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env_node.environment = env
	world_root.add_child(env_node)

	var packed_garage := load(GARAGE_MODEL_PATH) as PackedScene
	if packed_garage != null:
		garage_root = packed_garage.instantiate() as Node3D
		garage_root.name = "ImportedGarage"
		world_root.add_child(garage_root)
		_soften_floor_materials()
		_auto_frame_garage()
	else:
		push_error("ShowroomStage: Failed to load garage model: " + GARAGE_MODEL_PATH)

	# Balanced, non-glare lighting: soft overhead spot + warm 3/4 front key + cool cyan/violet rim
	var bay_spot := SpotLight3D.new()
	bay_spot.name = "BaySpotlight"
	bay_spot.position = Vector3(-0.8, 8.2, 1.4)
	bay_spot.light_color = Color("#FFF4E4")
	bay_spot.light_energy = 2.4
	bay_spot.spot_range = 18.0
	bay_spot.spot_angle = 52.0
	bay_spot.spot_attenuation = 1.65
	bay_spot.shadow_enabled = DisplayServer.get_name() != "headless"
	bay_spot.shadow_bias = 0.08
	bay_spot.shadow_normal_bias = 2.2
	bay_spot.shadow_blur = 1.6
	world_root.add_child(bay_spot)
	bay_spot.basis = Basis.looking_at(Vector3(0.0, 0.4, 0.0) - bay_spot.position, Vector3.UP)

	var key_front := SpotLight3D.new()
	key_front.name = "KeyFront34"
	key_front.position = Vector3(3.8, 3.2, 5.2)
	key_front.light_color = Color("#FFF1DC")
	key_front.light_energy = 2.8
	key_front.spot_range = 16.0
	key_front.spot_angle = 54.0
	key_front.spot_attenuation = 1.35
	world_root.add_child(key_front)
	key_front.basis = Basis.looking_at(Vector3(0.0, 0.6, 0.0) - key_front.position, Vector3.UP)

	var rim_back := SpotLight3D.new()
	rim_back.name = "RimCyanBack"
	rim_back.position = Vector3(-4.2, 3.4, -4.8)
	rim_back.light_color = Color("#7DD3FC")
	rim_back.light_energy = 2.3
	rim_back.spot_range = 16.0
	rim_back.spot_angle = 56.0
	world_root.add_child(rim_back)
	rim_back.basis = Basis.looking_at(Vector3(0.0, 0.7, 0.0) - rim_back.position, Vector3.UP)

	_add_omni("CoolFillLeft", Vector3(-9.0, 5.2, 6.5), Color("#60A5FA"), 1.35, 28.0)
	_add_omni("LavenderFillRight", Vector3(9.0, 5.0, -6.5), Color("#A855F7"), 1.45, 28.0)
	_add_omni("RearBayFill", Vector3(0.0, 6.4, -11.5), Color("#818CF8"), 1.35, 30.0)

	glow = OmniLight3D.new()
	glow.name = "CarUnderglow"
	glow.position = Vector3(0.0, 0.25, 0.0)
	glow.omni_range = 3.4
	glow.light_energy = 1.4
	world_root.add_child(glow)

	camera = Camera3D.new()
	camera.name = "HeroCamera"
	camera.position = Vector3(2.8, 1.45, 4.8)
	camera.fov = 44.0
	camera.near = 0.08
	camera.far = 120.0
	world_root.add_child(camera)
	camera.make_current()

	car_root = Node3D.new()
	car_root.name = "ShowroomCar"
	world_root.add_child(car_root)


func attach_to(container: SubViewportContainer) -> void:
	ensure_built()
	if viewport.get_parent() != null:
		viewport.get_parent().remove_child(viewport)
	container.add_child(viewport)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	camera.make_current()
	_auto_frame_garage()


func detach() -> void:
	if viewport != null and viewport.get_parent() != null:
		viewport.get_parent().remove_child(viewport)
		viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED


func show_car(index: int, profile: Dictionary) -> VehicleConfiguration:
	ensure_built()
	var idx := posmod(index, CARS.size())
	var cpath: String = CARS[idx]
	var cfg := load(cpath) as VehicleConfiguration
	if idx != _current_car_index or car_root.get_child_count() == 0:
		for node in car_root.get_children():
			car_root.remove_child(node)
			node.queue_free()
		var model_scene := _car_scene_cache.get(cpath, null) as PackedScene
		if model_scene == null:
			model_scene = load(cfg.model_path) as PackedScene
		if model_scene != null:
			var model := model_scene.instantiate() as Node3D
			car_root.add_child(model)
			_current_car_index = idx
			var bottom := _compute_car_bottom(model)
			car_root.position = Vector3(0.0, garage_floor_y - bottom, 0.0)
	VehicleCustomizer.apply_from_profile(car_root, profile)
	if glow:
		var glow_on := bool(profile.get("garage_underglow", true))
		var glow_idx := posmod(int(profile.get("garage_underglow_color", 2)), VehicleCustomizer.PAINTS.size())
		glow.visible = glow_on
		glow.light_color = VehicleCustomizer.PAINTS[glow_idx]
		glow.light_energy = 1.4 if glow_on else 0.0
	return cfg


func set_camera_orbit(yaw: float, pitch: float, zoom_dist: float, fov_deg: float, look_y: float = 0.65) -> void:
	if camera == null:
		return
	camera.fov = fov_deg
	var cam_h := clampf(sin(pitch) * zoom_dist + look_y, garage_floor_y + 0.85, garage_ceiling_y - 1.8)
	var horiz := cos(pitch) * zoom_dist
	var pos := Vector3(sin(yaw) * horiz, cam_h, cos(yaw) * horiz)
	pos.x = clampf(pos.x, garage_bounds.position.x + 2.5, garage_bounds.end.x - 2.5)
	pos.z = clampf(pos.z, garage_bounds.position.z + 2.5, garage_bounds.end.z - 2.5)
	camera.position = pos
	camera.basis = Basis.looking_at(Vector3(0.0, garage_floor_y + look_y, 0.0) - pos, Vector3.UP)


func _soften_floor_materials() -> void:
	if garage_root == null:
		return
	for obj in garage_root.find_children("*", "MeshInstance3D", true, false):
		var mi := obj as MeshInstance3D
		if mi.mesh == null:
			continue
		var n := String(mi.name).to_lower()
		for s in mi.mesh.get_surface_count():
			var base := mi.mesh.surface_get_material(s)
			if base == null and mi.get_surface_override_material(s) == null:
				var fallback := StandardMaterial3D.new()
				fallback.resource_name = "ShowroomFallbackSurface"
				mi.set_surface_override_material(s, fallback)
				base = fallback
			if (n.contains("podloga") or n.contains("floor")) and base is StandardMaterial3D:
				var mat := base.duplicate() as StandardMaterial3D
				mat.roughness = 0.90
				mat.metallic = 0.04
				mat.albedo_color = mat.albedo_color.darkened(0.22)
				mi.set_surface_override_material(s, mat)


func _auto_frame_garage() -> void:
	if garage_root == null or not garage_root.is_inside_tree():
		return
	var total := AABB()
	var first := true
	var floor_y := INF
	for obj in garage_root.find_children("*", "MeshInstance3D", true, false):
		var mi := obj as MeshInstance3D
		if mi.mesh == null:
			continue
		var wa := _transformed_aabb(mi.global_transform, mi.mesh.get_aabb())
		total = wa if first else total.merge(wa)
		first = false
		var n := String(mi.name).to_lower()
		if n.contains("podloga") or n.contains("floor"):
			floor_y = minf(floor_y, wa.end.y)
	if not first:
		garage_bounds = total
		garage_floor_y = 0.0 if is_inf(floor_y) else floor_y
		garage_ceiling_y = total.end.y


func _compute_car_bottom(model: Node3D) -> float:
	var lowest := INF
	for obj in model.find_children("*", "MeshInstance3D", true, false):
		var mi := obj as MeshInstance3D
		if mi.mesh == null:
			continue
		var a := mi.mesh.get_aabb()
		var rel := model.transform * mi.transform
		# Walk up to model if nested
		var cur: Node = mi.get_parent()
		var xf := mi.transform
		while cur != null and cur != car_root and cur is Node3D:
			xf = (cur as Node3D).transform * xf
			cur = cur.get_parent()
		for xx in [a.position.x, a.end.x]:
			for yy in [a.position.y, a.end.y]:
				for zz in [a.position.z, a.end.z]:
					lowest = minf(lowest, (xf * Vector3(xx, yy, zz)).y)
	return 0.0 if is_inf(lowest) else lowest


func _transformed_aabb(xf: Transform3D, local_aabb: AABB) -> AABB:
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


func _add_omni(n: String, p: Vector3, c: Color, energy: float, r: float) -> void:
	var l := OmniLight3D.new()
	l.name = n
	l.position = p
	l.light_color = c
	l.light_energy = energy
	l.omni_range = r
	world_root.add_child(l)
