extends Control

const RACE_SCENE := "res://scenes/main/Main.tscn"

var preview_stage: SubViewport
var preview_root: Node3D
var preview_camera: Camera3D
var preview_car: Node3D
var vehicle_title: Label
var vehicle_class: Label
var vehicle_counter: Label
var vehicle_specs: Label
var _preview_generation := 0


func _ready() -> void:
	GameManager.select_vehicle(GameManager.selected_vehicle_index)
	_build_interface()
	_show_selected_vehicle()


func _build_interface() -> void:
	var background := ColorRect.new()
	background.color = Color("#10191e")
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 42)
	margin.add_theme_constant_override("margin_right", 42)
	margin.add_theme_constant_override("margin_top", 30)
	margin.add_theme_constant_override("margin_bottom", 28)
	add_child(margin)

	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 22)
	margin.add_child(page)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 18)
	page.add_child(header)
	var logo := Label.new()
	logo.text = "STREETLINE"
	logo.add_theme_font_size_override("font_size", 32)
	logo.add_theme_color_override("font_color", Color("#f2f3eb"))
	header.add_child(logo)
	var tagline := Label.new()
	tagline.text = "DOWNTOWN GARAGE     /     SELECT YOUR CAR"
	tagline.add_theme_font_size_override("font_size", 13)
	tagline.add_theme_color_override("font_color", Color("#91a8ad"))
	tagline.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(tagline)

	var content := HBoxContainer.new()
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 28)
	page.add_child(content)

	var preview_container := SubViewportContainer.new()
	preview_container.custom_minimum_size = Vector2(700, 0)
	preview_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	preview_container.stretch = true
	preview_container.add_theme_stylebox_override("panel", _panel_style(Color("#17242a")))
	content.add_child(preview_container)

	preview_stage = SubViewport.new()
	preview_stage.size = Vector2i(1000, 680)
	preview_stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	preview_stage.own_world_3d = true
	preview_container.add_child(preview_stage)

	preview_root = Node3D.new()
	preview_root.name = "GaragePreview"
	preview_stage.add_child(preview_root)

	var world_environment := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#1b2b31")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#b6cbd0")
	environment.ambient_light_energy = 0.72
	world_environment.environment = environment
	preview_root.add_child(world_environment)

	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-38.0, -28.0, 0.0)
	light.light_energy = 1.15
	light.shadow_enabled = false
	preview_root.add_child(light)

	preview_camera = Camera3D.new()
	preview_camera.current = true
	preview_camera.fov = 43.0
	preview_camera.position = Vector3(5.0, 3.2, -8.0)
	preview_root.add_child(preview_camera)
	preview_camera.look_at(Vector3(0.0, 0.85, 0.0), Vector3.UP)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(360, 0)
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", _panel_style(Color("#18252a")))
	content.add_child(panel)

	var panel_margin := MarginContainer.new()
	panel_margin.add_theme_constant_override("margin_left", 24)
	panel_margin.add_theme_constant_override("margin_right", 24)
	panel_margin.add_theme_constant_override("margin_top", 26)
	panel_margin.add_theme_constant_override("margin_bottom", 24)
	panel.add_child(panel_margin)

	var details := VBoxContainer.new()
	details.add_theme_constant_override("separation", 12)
	panel_margin.add_child(details)

	vehicle_counter = _make_label(details, "01  /  04", 13, Color("#86a6ac"))
	vehicle_title = _make_label(details, "CORVETTE STINGRAY", 27, Color("#f3f2e9"))
	vehicle_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vehicle_class = _make_label(details, "SPORTS", 14, Color("#e3a962"))
	vehicle_specs = _make_label(details, "", 15, Color("#c0cdd0"))
	vehicle_specs.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vehicle_specs.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var selector := HBoxContainer.new()
	selector.add_theme_constant_override("separation", 12)
	details.add_child(selector)
	var previous := _make_button(selector, "‹   PREVIOUS", false)
	previous.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	previous.pressed.connect(_select_previous)
	var next := _make_button(selector, "NEXT   ›", false)
	next.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	next.pressed.connect(_select_next)

	var divider := HSeparator.new()
	details.add_child(divider)
	var hint := _make_label(details, "The four cars use their own imported meshes, wheel assemblies and materials.", 12, Color("#91a8ad"))
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var drive := _make_button(details, "START DRIVING", true)
	drive.custom_minimum_size = Vector2(0, 54)
	drive.pressed.connect(_start_driving)
	var controls := _make_label(details, "WASD / ARROWS   •   SPACE HAND BRAKE   •   C CAMERA", 10, Color("#718b91"))
	controls.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _make_label(parent: Container, text_value: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text_value
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label


func _make_button(parent: Container, text_value: String, emphasized: bool) -> Button:
	var button := Button.new()
	button.text = text_value
	button.custom_minimum_size = Vector2(0, 44)
	button.add_theme_font_size_override("font_size", 14)
	button.add_theme_color_override("font_color", Color("#112025") if emphasized else Color("#e5eeed"))
	var normal := _panel_style(Color("#d9a35e") if emphasized else Color("#26363c"))
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", _panel_style(Color("#efba74") if emphasized else Color("#334850")))
	parent.add_child(button)
	return button


func _panel_style(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(10)
	style.content_margin_left = 10
	style.content_margin_right = 10
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	return style


func _select_previous() -> void:
	GameManager.select_vehicle(GameManager.selected_vehicle_index - 1)
	_show_selected_vehicle()


func _select_next() -> void:
	GameManager.select_vehicle(GameManager.selected_vehicle_index + 1)
	_show_selected_vehicle()


func _show_selected_vehicle() -> void:
	var index := GameManager.selected_vehicle_index
	var profile: Dictionary = GameManager.VEHICLE_CATALOG[index]
	vehicle_counter.text = "%02d  /  %02d" % [index + 1, GameManager.VEHICLE_CATALOG.size()]
	vehicle_title.text = String(profile["name"])
	vehicle_class.text = String(profile["class"])
	vehicle_specs.text = "TOP SPEED     %d km/h\n0–100 FEEL     %0.1f m/s²\nKERB MASS      %d kg\n\nRight-drag the view by rotating the display. The preview turns slowly so you can check the body and wheel set." % [
		int(profile["top_speed"]), float(profile["acceleration"]), int(profile["mass"])
	]
	_load_preview(String(profile["path"]))


func _load_preview(model_path: String) -> void:
	_preview_generation += 1
	var generation := _preview_generation
	if is_instance_valid(preview_car):
		preview_car.queue_free()
	preview_car = null
	var packed := load(model_path) as PackedScene
	if packed == null:
		push_error("Garage model failed to load: " + model_path)
		return
	preview_car = packed.instantiate() as Node3D
	if preview_car == null:
		push_error("Garage model root is not Node3D: " + model_path)
		return
	preview_car.name = "SelectedCarPreview"
	preview_car.rotation.y = PI
	preview_root.add_child(preview_car)
	await get_tree().process_frame
	if generation != _preview_generation or not is_instance_valid(preview_car):
		return
	var bounds := AABB()
	var has_bounds := false
	var meshes: Array[Node] = []
	_collect_preview_meshes(preview_car, meshes)
	for node in meshes:
		var mesh_instance := node as MeshInstance3D
		var world_bounds := mesh_instance.global_transform * mesh_instance.get_aabb()
		if not has_bounds:
			bounds = world_bounds
			has_bounds = true
		else:
			bounds = bounds.merge(world_bounds)
	if has_bounds:
		preview_car.position.y -= bounds.position.y
		var focus := Vector3(bounds.get_center().x, bounds.size.y * 0.55, bounds.get_center().z)
		preview_camera.look_at(focus, Vector3.UP)
		var camera_distance := maxf(bounds.size.z * 1.55, 7.5)
		preview_camera.position = Vector3(camera_distance * 0.6, bounds.size.y * 0.68 + 1.6, -camera_distance)
		preview_camera.look_at(focus, Vector3.UP)


func _collect_preview_meshes(node: Node, result: Array[Node]) -> void:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		result.append(node)
	for child in node.get_children():
		_collect_preview_meshes(child, result)


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_RIGHT) != 0 and is_instance_valid(preview_car):
		preview_car.rotate_y(event.relative.x * 0.008)
		preview_camera.position.y = clampf(preview_camera.position.y - event.relative.y * 0.012, 0.7, 6.0)
		preview_camera.look_at(Vector3.ZERO, Vector3.UP)


func _process(delta: float) -> void:
	if is_instance_valid(preview_car):
		preview_car.rotate_y(delta * 0.12)


func _start_driving() -> void:
	GameManager.set_state(GameManager.GameState.RACING)
	SceneManager.change_scene(RACE_SCENE)
