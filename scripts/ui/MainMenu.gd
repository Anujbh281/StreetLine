extends Control

## 3D Garage Showroom Hub main menu controller.

const RACE_SCENE_PATH := "res://scenes/main/Main.tscn"
const MODE_SELECTOR_SCENE := preload("res://scenes/ui/ModeSelectorOverlay.tscn")
const LAN_LOBBY_SCENE := preload("res://scenes/ui/LanLobbyOverlay.tscn")
const ACHIEVEMENTS_SCENE := preload("res://scenes/ui/AchievementsOverlay.tscn")
const ICON_NETWORK := preload("res://assets/ui/icons/icon_network.svg")
const PEDESTAL_TOP_Y := 0.34
const PEDESTAL_RADIUS := 3.55
const CAR_INITIAL_YAW := -0.58       # Heroic 3/4 front-left angle facing the camera
const IDLE_SPIN_SPEED := 0.16        # Gentle turntable spin (rad/s)
const DRAG_SENSITIVITY := 0.0085
const SPIN_DAMPING := 3.4
const ENTRANCE_DURATION := 0.36
const HOVER_DURATION := 0.14

@export_group("Default Player Profile")
@export var default_player_name: String = "STREET RACER"
@export var default_level: int = 12
@export_range(0.0, 1.0) var default_xp_progress: float = 0.68
@export var default_trophies: int = 1250
@export var default_gems: int = 420
@export var default_coins: int = 28500
@export var default_tokens: int = 18

@onready var viewport_container: SubViewportContainer = %ShowroomViewportContainer
@onready var showroom_viewport: SubViewport = %ShowroomViewport
@onready var stage_root: Node3D = %StageRoot

@onready var hud_layer: Control = %HudLayer
@onready var top_bar: Control = %TopBar
@onready var left_rail: Control = %LeftRail
@onready var right_rail: Control = %RightRail
@onready var bottom_dock: Control = %BottomDock
@onready var bottom_dock_chrome: ShowroomChrome = %BottomDockChrome

@onready var trophies_value_label: Label = %TrophiesValueLabel
@onready var level_value_label: Label = %LevelValueLabel
@onready var gems_value_label: Label = %GemsValueLabel
@onready var coins_value_label: Label = %CoinsValueLabel
@onready var tokens_value_label: Label = %TokensValueLabel

@onready var player_name_label: Label = %PlayerNameLabel
@onready var xp_fill: ColorRect = %XpFill
@onready var xp_meta_label: Label = %XpMetaLabel

@onready var vehicle_badge: PanelContainer = %VehicleBadge
@onready var vehicle_name_label: Label = %VehicleNameLabel
@onready var vehicle_class_label: Label = %VehicleClassLabel
@onready var vehicle_index_label: Label = %VehicleIndexLabel

@onready var level_button: Button = %LevelButton
@onready var shop_button: Button = %ShopButton
@onready var profile_button: Button = %ProfileButton
@onready var reward_badge_button: Button = %RewardBadgeButton
@onready var event_badge_button: Button = %EventBadgeButton
@onready var leaderboard_button: Button = %LeaderboardButton
@onready var notifications_button: Button = %NotificationsButton
@onready var settings_button: Button = %SettingsButton
@onready var race_button: Button = %RaceButton
@onready var garage_button: Button = %GarageButton
@onready var challenges_button: Button = %ChallengesButton
@onready var career_button: Button = %CareerButton

@onready var toast_panel: PanelContainer = %ToastPanel
@onready var toast_label: Label = %ToastLabel
@onready var settings_overlay: SettingsOverlay = %SettingsOverlay

var _turntable: Node3D
var _car_slot: Node3D
var _current_car: Node3D
var _showroom_camera: Camera3D
var _is_dragging: bool = false
var _last_drag_x: float = 0.0
var _spin_velocity: float = IDLE_SPIN_SPEED
var _camera_time: float = 0.0
var _active_tab: Button

var _all_buttons: Array[Button] = []
var _button_tweens: Dictionary = {}
var _toast_tween: Tween
var _car_swap_tween: Tween

var _font_hero: FontVariation
var _font_bold: FontVariation
var _font_meta: FontVariation
var _multiplayer_button: Button
var _mode_selector_overlay: Control
var _lan_lobby_overlay: Control
var _achievements_overlay: Control
var _trophy_button: Button


func _ready() -> void:
	GameManager.set_state(GameManager.GameState.MAIN_MENU)

	_all_buttons = [
		level_button,
		shop_button,
		profile_button,
		reward_badge_button,
		event_badge_button,
		leaderboard_button,
		notifications_button,
		settings_button,
		race_button,
		garage_button,
		challenges_button,
		career_button,
	]

	_setup_typography_and_theme()
	_populate_profile_and_currencies()
	_setup_showroom_3d()
	_load_selected_vehicle(false)
	_setup_feature_overlays()
	_setup_buttons()
	_setup_focus_navigation()
	_connect_signals()
	_play_entrance_animation()
	if has_node("/root/AudioManager"):
		AudioManager.play_menu_music()

	race_button.call_deferred("grab_focus")


func _process(delta: float) -> void:
	if _turntable == null:
		return

	_camera_time += delta
	# Gentle breathing drift on camera for showroom polish.
	if _showroom_camera != null:
		var sway_x := sin(_camera_time * 0.42) * 0.14
		var sway_y := cos(_camera_time * 0.31) * 0.05
		_showroom_camera.position = Vector3(sway_x, 1.56 + sway_y, 7.65)
		_showroom_camera.look_at(Vector3(0.0, 0.72, 0.0), Vector3.UP)

	if not _is_dragging:
		_turntable.rotation.y += _spin_velocity * delta
		_spin_velocity = lerpf(_spin_velocity, IDLE_SPIN_SPEED, minf(delta * SPIN_DAMPING, 1.0))


func _setup_typography_and_theme() -> void:
	_font_hero = ShowroomStyle.make_font(0.82, ShowroomStyle.ITALIC_SKEW_HERO, 2)
	_font_bold = ShowroomStyle.make_font(0.65, ShowroomStyle.ITALIC_SKEW_SUB, 1)
	_font_meta = ShowroomStyle.make_font(0.45, -0.10, 1)

	for val_lbl in [trophies_value_label, gems_value_label, coins_value_label, tokens_value_label]:
		val_lbl.add_theme_font_override("font", _font_bold)
		val_lbl.add_theme_color_override("font_color", ShowroomStyle.TEXT_PRIMARY)
		ShowroomStyle.style_label_shadow(val_lbl, Vector2i(0, 1), 2)

	level_value_label.add_theme_font_override("font", _font_bold)
	level_value_label.add_theme_color_override("font_color", ShowroomStyle.TEXT_PRIMARY)
	ShowroomStyle.style_label_shadow(level_value_label, Vector2i(0, 1), 2)

	var shop_lbl := shop_button.get_node("Row/Label") as Label
	shop_lbl.add_theme_font_override("font", _font_meta)
	shop_lbl.add_theme_color_override("font_color", ShowroomStyle.TEXT_PRIMARY)

	player_name_label.add_theme_font_override("font", _font_bold)
	player_name_label.add_theme_color_override("font_color", ShowroomStyle.TEXT_PRIMARY)
	ShowroomStyle.style_label_shadow(player_name_label, Vector2i(0, 1), 2)

	xp_meta_label.add_theme_font_override("font", _font_meta)
	xp_meta_label.add_theme_color_override("font_color", ShowroomStyle.TEXT_SECONDARY)

	for badge_btn in [reward_badge_button, event_badge_button]:
		var lbl := badge_btn.get_node("Row/Label") as Label
		lbl.add_theme_font_override("font", _font_bold)
		lbl.add_theme_color_override("font_color", ShowroomStyle.TEXT_PRIMARY)
		ShowroomStyle.style_label_shadow(lbl, Vector2i(0, 1), 2)

	var race_lbl := race_button.get_node("Row/Label") as Label
	race_lbl.add_theme_font_override("font", _font_hero)
	race_lbl.add_theme_color_override("font_color", ShowroomStyle.TEXT_PRIMARY)
	ShowroomStyle.style_label_shadow(race_lbl, Vector2i(0, 2), 6)

	for tab_btn in [garage_button, challenges_button, career_button]:
		var lbl := tab_btn.get_node("Row/Label") as Label
		lbl.add_theme_font_override("font", _font_bold)
		lbl.add_theme_color_override("font_color", ShowroomStyle.TEXT_PRIMARY)
		ShowroomStyle.style_label_shadow(lbl, Vector2i(0, 2), 4)

	vehicle_badge.add_theme_stylebox_override(
		"panel",
		ShowroomStyle.make_glass_panel_style(
			Color(0.055, 0.043, 0.118, 0.72),
			Color(0.357, 0.682, 0.910, 0.36),
			1,
			17,
			18.0,
			5.0
		)
	)
	vehicle_name_label.add_theme_font_override("font", _font_bold)
	vehicle_name_label.add_theme_color_override("font_color", ShowroomStyle.TEXT_PRIMARY)
	vehicle_class_label.add_theme_font_override("font", _font_meta)
	vehicle_class_label.add_theme_color_override("font_color", ShowroomStyle.SKY_CYAN)
	vehicle_index_label.add_theme_font_override("font", _font_meta)
	vehicle_index_label.add_theme_color_override("font_color", ShowroomStyle.TEXT_SECONDARY)

	toast_panel.add_theme_stylebox_override("panel", ShowroomStyle.make_toast_style())
	toast_label.add_theme_font_override("font", _font_bold)
	toast_label.add_theme_color_override("font_color", ShowroomStyle.TEXT_PRIMARY)
	toast_panel.modulate.a = 0.0


func _populate_profile_and_currencies() -> void:
	trophies_value_label.text = _format_int(default_trophies)
	level_value_label.text = "LVL %d" % default_level
	gems_value_label.text = _format_int(default_gems)
	coins_value_label.text = _format_int(default_coins)
	tokens_value_label.text = _format_int(default_tokens)
	player_name_label.text = default_player_name.to_upper()
	xp_fill.anchor_right = clampf(default_xp_progress, 0.05, 1.0)
	xp_meta_label.text = "LEVEL %d  •  %d%% XP" % [default_level, roundi(default_xp_progress * 100.0)]


func _format_int(value: int) -> String:
	var s := str(value)
	var out := ""
	var count := 0
	for i in range(s.length() - 1, -1, -1):
		if count > 0 and count % 3 == 0:
			out = "," + out
		out = s[i] + out
		count += 1
	return out


# ==============================================================================
# 3D SHOWROOM TURNTABLE & VEHICLE AABB GROUNDING
# ==============================================================================

func _setup_showroom_3d() -> void:
	# Enable MSAA safely when not running headless/dummy rendering.
	if DisplayServer.get_name() != "headless":
		showroom_viewport.msaa_3d = Viewport.MSAA_4X
	else:
		showroom_viewport.msaa_3d = Viewport.MSAA_DISABLED

	# Transparent environment with restrained bloom so emissive rings glow subtly.
	var world_env := WorldEnvironment.new()
	world_env.name = "ShowroomEnvironment"
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#3A2464")
	env.ambient_light_energy = 0.78
	env.glow_enabled = true
	env.glow_intensity = 0.42
	env.glow_bloom = 0.08
	env.glow_hdr_threshold = 1.15
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	world_env.environment = env
	stage_root.add_child(world_env)

	# 3-point + icy rim studio lighting.
	var key_light := DirectionalLight3D.new()
	key_light.name = "KeyLight"
	key_light.rotation_degrees = Vector3(-34.0, -34.0, 0.0)
	key_light.light_color = Color("#FFF4E8")
	key_light.light_energy = 1.45
	key_light.shadow_enabled = true
	key_light.shadow_opacity = 0.48
	key_light.shadow_blur = 1.6
	stage_root.add_child(key_light)

	var fill_light := DirectionalLight3D.new()
	fill_light.name = "VioletFillLight"
	fill_light.rotation_degrees = Vector3(-22.0, 145.0, 0.0)
	fill_light.light_color = Color("#C084FC")
	fill_light.light_energy = 0.85
	fill_light.shadow_enabled = false
	stage_root.add_child(fill_light)

	var rim_light := DirectionalLight3D.new()
	rim_light.name = "CyanRimLight"
	rim_light.rotation_degrees = Vector3(14.0, 195.0, 0.0)
	rim_light.light_color = Color("#6CC4FF")
	rim_light.light_energy = 0.95
	rim_light.shadow_enabled = false
	stage_root.add_child(rim_light)

	var bounce_light := OmniLight3D.new()
	bounce_light.name = "PedestalBounceLight"
	bounce_light.position = Vector3(0.0, 0.55, 1.8)
	bounce_light.light_color = Color("#4FC3F7")
	bounce_light.light_energy = 1.45
	bounce_light.omni_range = 8.5
	bounce_light.omni_attenuation = 1.4
	stage_root.add_child(bounce_light)

	var top_spot := SpotLight3D.new()
	top_spot.name = "OverheadSpot"
	top_spot.position = Vector3(-0.8, 6.4, 2.2)
	top_spot.look_at_from_position(top_spot.position, Vector3(0.0, 0.6, 0.0), Vector3.UP)
	top_spot.light_color = Color("#E8F4FF")
	top_spot.light_energy = 2.6
	top_spot.spot_range = 14.0
	top_spot.spot_angle = 44.0
	top_spot.spot_attenuation = 1.2
	stage_root.add_child(top_spot)

	_showroom_camera = Camera3D.new()
	_showroom_camera.name = "ShowroomCamera"
	_showroom_camera.current = true
	_showroom_camera.fov = 38.0
	_showroom_camera.near = 0.1
	_showroom_camera.far = 80.0
	_showroom_camera.position = Vector3(0.0, 1.56, 7.65)
	stage_root.add_child(_showroom_camera)
	_showroom_camera.look_at(Vector3(0.0, 0.72, 0.0), Vector3.UP)

	# Rotating turntable assembly.
	_turntable = Node3D.new()
	_turntable.name = "Turntable"
	_turntable.rotation.y = CAR_INITIAL_YAW
	stage_root.add_child(_turntable)

	_build_pedestal(_turntable)

	_car_slot = Node3D.new()
	_car_slot.name = "HeroCarSlot"
	_turntable.add_child(_car_slot)


func _build_pedestal(parent: Node3D) -> void:
	# Lower beveled steel-blue skirt.
	var base_mesh := CylinderMesh.new()
	base_mesh.top_radius = PEDESTAL_RADIUS + 0.14
	base_mesh.bottom_radius = PEDESTAL_RADIUS + 0.36
	base_mesh.height = 0.14
	base_mesh.radial_segments = 64

	var base_mat := StandardMaterial3D.new()
	base_mat.albedo_color = Color("#1F4F7C")
	base_mat.metallic = 0.65
	base_mat.roughness = 0.32
	base_mat.emission_enabled = true
	base_mat.emission = Color("#2D6DA3")
	base_mat.emission_energy_multiplier = 0.35

	var base_inst := MeshInstance3D.new()
	base_inst.name = "PedestalBase"
	base_inst.mesh = base_mesh
	base_inst.material_override = base_mat
	base_inst.position.y = 0.07
	parent.add_child(base_inst)

	# Main glossy icy-blue turntable cylinder.
	var main_mesh := CylinderMesh.new()
	main_mesh.top_radius = PEDESTAL_RADIUS
	main_mesh.bottom_radius = PEDESTAL_RADIUS + 0.06
	main_mesh.height = 0.22
	main_mesh.radial_segments = 64

	var main_mat := StandardMaterial3D.new()
	main_mat.albedo_color = Color("#6CC4FF")
	main_mat.metallic = 0.28
	main_mat.roughness = 0.18
	main_mat.clearcoat_enabled = true
	main_mat.clearcoat = 0.65
	main_mat.clearcoat_roughness = 0.14
	main_mat.emission_enabled = true
	main_mat.emission = Color("#3E8EC7")
	main_mat.emission_energy_multiplier = 0.28

	var main_inst := MeshInstance3D.new()
	main_inst.name = "PedestalDeck"
	main_inst.mesh = main_mesh
	main_inst.material_override = main_mat
	main_inst.position.y = PEDESTAL_TOP_Y - 0.11
	parent.add_child(main_inst)

	# Glowing electric-cyan perimeter rim ring.
	var rim_mesh := TorusMesh.new()
	rim_mesh.inner_radius = PEDESTAL_RADIUS - 0.06
	rim_mesh.outer_radius = PEDESTAL_RADIUS + 0.05
	rim_mesh.rings = 64
	rim_mesh.ring_segments = 16

	var rim_mat := StandardMaterial3D.new()
	rim_mat.albedo_color = Color("#A8E6FF")
	rim_mat.roughness = 0.15
	rim_mat.emission_enabled = true
	rim_mat.emission = Color("#5CC8FF")
	rim_mat.emission_energy_multiplier = 1.65

	var rim_inst := MeshInstance3D.new()
	rim_inst.name = "PedestalGlowRim"
	rim_inst.mesh = rim_mesh
	rim_inst.material_override = rim_mat
	rim_inst.position.y = PEDESTAL_TOP_Y - 0.005
	parent.add_child(rim_inst)

	# Soft inner concentric accent ring on the top surface.
	var inner_ring_mesh := TorusMesh.new()
	inner_ring_mesh.inner_radius = 2.66
	inner_ring_mesh.outer_radius = 2.71
	inner_ring_mesh.rings = 64
	inner_ring_mesh.ring_segments = 12

	var inner_mat := StandardMaterial3D.new()
	inner_mat.albedo_color = Color("#CBEBFF")
	inner_mat.emission_enabled = true
	inner_mat.emission = Color("#4FC3F7")
	inner_mat.emission_energy_multiplier = 0.85

	var inner_inst := MeshInstance3D.new()
	inner_inst.name = "PedestalInnerRing"
	inner_inst.mesh = inner_ring_mesh
	inner_inst.material_override = inner_mat
	inner_inst.position.y = PEDESTAL_TOP_Y + 0.003
	parent.add_child(inner_inst)

	# Soft grounded contact-shadow quad under the hero car.
	var shadow_quad := QuadMesh.new()
	shadow_quad.size = Vector2(3.1, 5.4)
	var shadow_mat := StandardMaterial3D.new()
	shadow_mat.albedo_texture = _make_contact_shadow_texture()
	shadow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shadow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shadow_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	var shadow_inst := MeshInstance3D.new()
	shadow_inst.name = "ContactShadow"
	shadow_inst.mesh = shadow_quad
	shadow_inst.material_override = shadow_mat
	shadow_inst.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	shadow_inst.position.y = PEDESTAL_TOP_Y + 0.006
	parent.add_child(shadow_inst)


func _make_contact_shadow_texture() -> ImageTexture:
	var w := 64
	var h := 64
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var center := Vector2(31.5, 31.5)
	for y in h:
		for x in w:
			var d := Vector2((x - center.x) / 30.0, (y - center.y) / 30.0).length()
			var alpha := pow(clampf(1.0 - d, 0.0, 1.0), 1.9) * 0.52
			img.set_pixel(x, y, Color(0.02, 0.04, 0.10, alpha))
	return ImageTexture.create_from_image(img)


func _load_selected_vehicle(animate: bool) -> void:
	if _car_slot == null:
		return

	var catalog := GameManager.VEHICLE_CATALOG
	var index := posmod(GameManager.selected_vehicle_index, maxi(catalog.size(), 1))
	var profile: Dictionary = catalog[index] if not catalog.is_empty() else {
		"name": "SHOWROOM CAR",
		"class": "CONCEPT",
		"path": "",
	}

	vehicle_name_label.text = String(profile.get("name", "VEHICLE"))
	vehicle_class_label.text = String(profile.get("class", "SPORTS"))
	vehicle_index_label.text = "%02d / %02d" % [index + 1, maxi(catalog.size(), 1)]

	if is_instance_valid(_current_car):
		_car_slot.remove_child(_current_car)
		_current_car.queue_free()
		_current_car = null

	var model_path := String(profile.get("path", ""))
	var car_instance: Node3D = null
	if not model_path.is_empty() and ResourceLoader.exists(model_path):
		var packed := load(model_path) as PackedScene
		if packed != null:
			car_instance = packed.instantiate() as Node3D

	if car_instance == null:
		push_warning("MainMenu: Falling back to placeholder showroom vehicle (%s)." % model_path)
		car_instance = _create_fallback_vehicle()

	car_instance.name = "HeroVehicle"
	_car_slot.add_child(car_instance)
	_current_car = car_instance

	# Compute exact mesh bounds relative to _car_slot and seat tires flush on PEDESTAL_TOP_Y.
	var bounds := _compute_hierarchy_aabb(car_instance, Transform3D.IDENTITY)
	if bounds.size.length_squared() > 0.0001:
		var center := bounds.get_center()
		var max_horiz := maxf(bounds.size.x, bounds.size.z)
		var fit_scale := 1.0
		if max_horiz > 4.95:
			fit_scale = 4.95 / max_horiz
		car_instance.scale = Vector3.ONE * fit_scale
		car_instance.position = Vector3(
			-center.x * fit_scale,
			PEDESTAL_TOP_Y - bounds.position.y * fit_scale,
			-center.z * fit_scale
		)
	else:
		car_instance.position = Vector3(0.0, PEDESTAL_TOP_Y, 0.0)

	if animate:
		if _car_swap_tween != null and _car_swap_tween.is_valid():
			_car_swap_tween.kill()
		var target_scale := car_instance.scale
		car_instance.scale = target_scale * 0.90
		_car_swap_tween = create_tween()
		_car_swap_tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_car_swap_tween.tween_property(car_instance, "scale", target_scale, 0.28)
		_spin_velocity = 1.45


func _compute_hierarchy_aabb(node: Node, parent_xform: Transform3D) -> AABB:
	var local_xform := parent_xform
	if node is Node3D:
		local_xform = parent_xform * (node as Node3D).transform

	var combined := AABB()
	var has_aabb := false

	if node is MeshInstance3D:
		var mesh_inst := node as MeshInstance3D
		if mesh_inst.mesh != null:
			var mesh_bounds := _transform_aabb(mesh_inst.get_aabb(), local_xform)
			combined = mesh_bounds
			has_aabb = true

	for child in node.get_children():
		var child_bounds := _compute_hierarchy_aabb(child, local_xform)
		if child_bounds.size.length_squared() > 0.0001:
			if not has_aabb:
				combined = child_bounds
				has_aabb = true
			else:
				combined = combined.merge(child_bounds)

	return combined if has_aabb else AABB()


func _transform_aabb(aabb: AABB, xform: Transform3D) -> AABB:
	var corners: Array[Vector3] = [
		aabb.position,
		aabb.position + Vector3(aabb.size.x, 0.0, 0.0),
		aabb.position + Vector3(0.0, aabb.size.y, 0.0),
		aabb.position + Vector3(0.0, 0.0, aabb.size.z),
		aabb.position + Vector3(aabb.size.x, aabb.size.y, 0.0),
		aabb.position + Vector3(aabb.size.x, 0.0, aabb.size.z),
		aabb.position + Vector3(0.0, aabb.size.y, aabb.size.z),
		aabb.position + aabb.size,
	]
	var min_v := xform * corners[0]
	var max_v := min_v
	for i in range(1, corners.size()):
		var p := xform * corners[i]
		min_v = min_v.min(p)
		max_v = max_v.max(p)
	return AABB(min_v, max_v - min_v)


func _create_fallback_vehicle() -> Node3D:
	var root := Node3D.new()
	var body := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(1.85, 0.72, 4.2)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#38BDF8")
	mat.metallic = 0.6
	mat.roughness = 0.25
	body.mesh = box
	body.material_override = mat
	body.position.y = 0.56
	root.add_child(body)
	return root


func _input(event: InputEvent) -> void:
	if _is_dragging and event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed:
			_is_dragging = false
	elif _is_dragging and event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if not st.pressed:
			_is_dragging = false


func _on_viewport_gui_input(event: InputEvent) -> void:
	if _any_overlay_visible():
		return

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_is_dragging = mb.pressed
			if _is_dragging:
				_last_drag_x = mb.position.x
				_spin_velocity = 0.0
	elif event is InputEventMouseMotion and _is_dragging and _turntable != null:
		var mm := event as InputEventMouseMotion
		var dx := mm.relative.x
		_turntable.rotation.y += dx * DRAG_SENSITIVITY
		_spin_velocity = clampf(dx * 0.42, -5.5, 5.5)
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		_is_dragging = st.pressed
		_last_drag_x = st.position.x
		if _is_dragging:
			_spin_velocity = 0.0
	elif event is InputEventScreenDrag and _turntable != null:
		var sd := event as InputEventScreenDrag
		_turntable.rotation.y += sd.relative.x * DRAG_SENSITIVITY
		_spin_velocity = clampf(sd.relative.x * 0.42, -5.5, 5.5)


# ==============================================================================
# CONTROLS, ANIMATIONS, & NAVIGATION
# ==============================================================================

func _setup_buttons() -> void:
	for btn in _all_buttons:
		ShowroomStyle.apply_empty_button_styles(btn)
		btn.resized.connect(_center_button_pivot.bind(btn))
		_center_button_pivot(btn)
		btn.mouse_entered.connect(_on_button_mouse_entered.bind(btn))
		btn.mouse_exited.connect(_on_button_mouse_exited.bind(btn))
		btn.focus_entered.connect(_on_button_state_changed.bind(btn, true))
		btn.focus_exited.connect(_on_button_state_changed.bind(btn, false))


func _center_button_pivot(btn: Button) -> void:
	btn.pivot_offset = btn.size * 0.5


func _setup_focus_navigation() -> void:
	# Bottom dock horizontal flow.
	race_button.focus_neighbor_right = race_button.get_path_to(garage_button)
	race_button.focus_neighbor_left = race_button.get_path_to(career_button)
	if _multiplayer_button != null:
		garage_button.focus_neighbor_left = garage_button.get_path_to(race_button)
		garage_button.focus_neighbor_right = garage_button.get_path_to(_multiplayer_button)
		_multiplayer_button.focus_neighbor_left = _multiplayer_button.get_path_to(garage_button)
		_multiplayer_button.focus_neighbor_right = _multiplayer_button.get_path_to(challenges_button)
		_multiplayer_button.focus_neighbor_top = _multiplayer_button.get_path_to(leaderboard_button)
		challenges_button.focus_neighbor_left = challenges_button.get_path_to(_multiplayer_button)
	else:
		garage_button.focus_neighbor_left = garage_button.get_path_to(race_button)
		garage_button.focus_neighbor_right = garage_button.get_path_to(challenges_button)
		challenges_button.focus_neighbor_left = challenges_button.get_path_to(garage_button)
	challenges_button.focus_neighbor_right = challenges_button.get_path_to(career_button)
	career_button.focus_neighbor_left = career_button.get_path_to(challenges_button)
	career_button.focus_neighbor_right = career_button.get_path_to(race_button)

	# Up from bottom dock reaches rails.
	race_button.focus_neighbor_top = race_button.get_path_to(event_badge_button)
	garage_button.focus_neighbor_top = garage_button.get_path_to(profile_button)
	challenges_button.focus_neighbor_top = challenges_button.get_path_to(leaderboard_button)
	career_button.focus_neighbor_top = career_button.get_path_to(settings_button)

	# Left rail vertical flow.
	level_button.focus_neighbor_bottom = level_button.get_path_to(profile_button)
	level_button.focus_neighbor_right = level_button.get_path_to(shop_button)
	shop_button.focus_neighbor_left = shop_button.get_path_to(level_button)
	shop_button.focus_neighbor_bottom = shop_button.get_path_to(leaderboard_button)

	profile_button.focus_neighbor_top = profile_button.get_path_to(level_button)
	profile_button.focus_neighbor_bottom = profile_button.get_path_to(reward_badge_button)
	profile_button.focus_neighbor_right = profile_button.get_path_to(leaderboard_button)
	reward_badge_button.focus_neighbor_top = reward_badge_button.get_path_to(profile_button)
	reward_badge_button.focus_neighbor_bottom = reward_badge_button.get_path_to(event_badge_button)
	reward_badge_button.focus_neighbor_right = reward_badge_button.get_path_to(notifications_button)
	event_badge_button.focus_neighbor_top = event_badge_button.get_path_to(reward_badge_button)
	event_badge_button.focus_neighbor_bottom = event_badge_button.get_path_to(race_button)
	event_badge_button.focus_neighbor_right = event_badge_button.get_path_to(settings_button)

	# Right rail vertical flow.
	leaderboard_button.focus_neighbor_top = leaderboard_button.get_path_to(shop_button)
	leaderboard_button.focus_neighbor_bottom = leaderboard_button.get_path_to(notifications_button)
	leaderboard_button.focus_neighbor_left = leaderboard_button.get_path_to(profile_button)
	notifications_button.focus_neighbor_top = notifications_button.get_path_to(leaderboard_button)
	notifications_button.focus_neighbor_bottom = notifications_button.get_path_to(settings_button)
	notifications_button.focus_neighbor_left = notifications_button.get_path_to(reward_badge_button)
	settings_button.focus_neighbor_top = settings_button.get_path_to(notifications_button)
	settings_button.focus_neighbor_bottom = settings_button.get_path_to(career_button)
	settings_button.focus_neighbor_left = settings_button.get_path_to(event_badge_button)


func _connect_signals() -> void:
	viewport_container.gui_input.connect(_on_viewport_gui_input)
	race_button.pressed.connect(_on_race_pressed)
	garage_button.pressed.connect(_on_garage_pressed)
	challenges_button.pressed.connect(_on_achievements_pressed)
	career_button.pressed.connect(_on_race_pressed)
	if _multiplayer_button != null:
		_multiplayer_button.pressed.connect(_on_multiplayer_pressed)

	level_button.pressed.connect(_on_achievements_pressed)
	profile_button.pressed.connect(_on_profile_pressed)
	shop_button.pressed.connect(_on_coming_soon_pressed.bind("SHOP"))
	reward_badge_button.pressed.connect(_on_coming_soon_pressed.bind("DAILY GIFT"))
	event_badge_button.pressed.connect(_on_multiplayer_pressed)
	leaderboard_button.pressed.connect(_on_achievements_pressed)
	notifications_button.pressed.connect(_on_coming_soon_pressed.bind("MAIL & NEWS"))
	settings_button.pressed.connect(_on_settings_pressed)
	settings_overlay.closed.connect(_on_settings_closed)


func _play_entrance_animation() -> void:
	var top_end := top_bar.position
	var left_end := left_rail.position
	var right_end := right_rail.position
	var bottom_end := bottom_dock.position

	top_bar.modulate.a = 0.0
	left_rail.modulate.a = 0.0
	right_rail.modulate.a = 0.0
	bottom_dock.modulate.a = 0.0
	vehicle_badge.modulate.a = 0.0

	top_bar.position.y -= 22.0
	left_rail.position.x -= 28.0
	right_rail.position.x += 28.0
	bottom_dock.position.y += 28.0

	var tw := create_tween()
	tw.set_parallel(true)
	tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(top_bar, "modulate:a", 1.0, ENTRANCE_DURATION)
	tw.tween_property(top_bar, "position", top_end, ENTRANCE_DURATION)
	tw.tween_property(left_rail, "modulate:a", 1.0, ENTRANCE_DURATION).set_delay(0.05)
	tw.tween_property(left_rail, "position", left_end, ENTRANCE_DURATION).set_delay(0.05)
	tw.tween_property(right_rail, "modulate:a", 1.0, ENTRANCE_DURATION).set_delay(0.08)
	tw.tween_property(right_rail, "position", right_end, ENTRANCE_DURATION).set_delay(0.08)
	tw.tween_property(bottom_dock, "modulate:a", 1.0, ENTRANCE_DURATION).set_delay(0.04)
	tw.tween_property(bottom_dock, "position", bottom_end, ENTRANCE_DURATION).set_delay(0.04)
	tw.tween_property(vehicle_badge, "modulate:a", 1.0, ENTRANCE_DURATION).set_delay(0.14)


func _on_button_mouse_entered(btn: Button) -> void:
	if _any_overlay_visible():
		return
	if has_node("/root/AudioManager"):
		AudioManager.play_ui_hover()
	if btn.has_focus():
		_on_button_state_changed(btn, true)
	else:
		btn.grab_focus()


func _on_button_mouse_exited(btn: Button) -> void:
	if not btn.has_focus():
		_on_button_state_changed(btn, false)


func _on_button_state_changed(btn: Button, active: bool) -> void:
	var prev_tw := _button_tweens.get(btn) as Tween
	if prev_tw != null and prev_tw.is_valid():
		prev_tw.kill()

	var is_right_circle := btn in [leaderboard_button, notifications_button, settings_button]
	var is_tab := btn in [garage_button, _multiplayer_button, challenges_button, career_button]
	var target_scale := Vector2.ONE
	if active:
		target_scale = Vector2.ONE * (1.08 if is_right_circle else (1.06 if btn == race_button else 1.04))

	var tw := create_tween()
	tw.set_parallel(true)
	tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(btn, "scale", target_scale, HOVER_DURATION)

	var chrome := btn.get_node_or_null("Chrome") as ShowroomChrome
	if chrome == null:
		chrome = btn.get_node_or_null("ProfileChrome") as ShowroomChrome
	if chrome != null:
		tw.tween_method(chrome.set_hover_amount, chrome.get_hover_amount(), 1.0 if active else 0.0, HOVER_DURATION)

	if btn == race_button:
		tw.tween_method(
			bottom_dock_chrome.set_hover_amount,
			bottom_dock_chrome.get_hover_amount(),
			1.0 if active else 0.0,
			HOVER_DURATION
		)
		var accent := btn.get_node("AccentUnderline") as ColorRect
		tw.tween_property(
			accent,
			"color",
			ShowroomStyle.GOLD if active else Color(0.357, 0.682, 0.910, 0.85),
			HOVER_DURATION
		)
		var icon := btn.get_node("Row/Icon") as TextureRect
		tw.tween_property(icon, "modulate", ShowroomStyle.GOLD.lightened(0.2) if active else ShowroomStyle.GOLD, HOVER_DURATION)

	if is_tab:
		var underline := btn.get_node("Underline") as ColorRect
		var is_selected_tab := btn == _active_tab
		var underline_alpha := 1.0 if (active or is_selected_tab) else 0.0
		var target_col := ShowroomStyle.SKY_CYAN if (active or is_selected_tab) else Color(0.357, 0.682, 0.910, 0.0)
		target_col.a = underline_alpha
		tw.tween_property(underline, "color", target_col, HOVER_DURATION)
		var lbl := btn.get_node("Row/Label") as Label
		tw.tween_property(lbl, "modulate", Color.WHITE if active else Color(0.92, 0.90, 1.0), HOVER_DURATION)

	_button_tweens[btn] = tw


func _any_overlay_visible() -> bool:
	return (
		settings_overlay.visible
		or (_mode_selector_overlay != null and _mode_selector_overlay.visible)
		or (_lan_lobby_overlay != null and _lan_lobby_overlay.visible)
		or (_achievements_overlay != null and _achievements_overlay.visible)
	)


func _setup_feature_overlays() -> void:
	_mode_selector_overlay = MODE_SELECTOR_SCENE.instantiate() as Control
	add_child(_mode_selector_overlay)
	_mode_selector_overlay.connect("closed", _on_sub_overlay_closed.bind(race_button))
	_mode_selector_overlay.connect("lan_requested", _on_multiplayer_pressed)

	_lan_lobby_overlay = LAN_LOBBY_SCENE.instantiate() as Control
	add_child(_lan_lobby_overlay)
	_lan_lobby_overlay.connect("closed", _on_sub_overlay_closed.bind(race_button))

	_achievements_overlay = ACHIEVEMENTS_SCENE.instantiate() as Control
	add_child(_achievements_overlay)
	_achievements_overlay.connect("closed", _on_sub_overlay_closed.bind(challenges_button))

	# Make the top-bar Trophy cell clickable to open Achievements directly.
	var trophies_cell := top_bar.get_node_or_null("TopBarRow/TrophiesCell") as Control
	if trophies_cell != null:
		_trophy_button = Button.new()
		_trophy_button.name = "TrophiesButton"
		_trophy_button.custom_minimum_size = Vector2(124, 42)
		_trophy_button.flat = true
		_trophy_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		ShowroomStyle.apply_empty_button_styles(_trophy_button)
		_trophy_button.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_trophy_button.pressed.connect(_on_achievements_pressed)
		trophies_cell.add_child(_trophy_button)
		_all_buttons.append(_trophy_button)
		if has_node("/root/AchievementManager"):
			_update_trophy_tooltip()
			AchievementManager.achievements_changed.connect(_update_trophy_tooltip)

	# Add a sleek LAN / MULTIPLAYER tab directly into BottomDock TabsSlot!
	var tabs_slot := challenges_button.get_parent()
	if tabs_slot != null:
		_multiplayer_button = Button.new()
		_multiplayer_button.name = "MultiplayerButton"
		_multiplayer_button.custom_minimum_size = Vector2(126, 56)
		_multiplayer_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_multiplayer_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_multiplayer_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		_multiplayer_button.flat = true
		var row := HBoxContainer.new()
		row.name = "Row"
		row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		row.offset_bottom = -4.0
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", 10)
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		_multiplayer_button.add_child(row)
		var ic := TextureRect.new()
		ic.custom_minimum_size = Vector2(24, 24)
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ic.texture = ICON_NETWORK
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		row.add_child(ic)
		var lbl := Label.new()
		lbl.name = "Label"
		lbl.text = "LAN"
		lbl.add_theme_font_override("font", _font_bold)
		lbl.add_theme_font_size_override("font_size", 21)
		lbl.add_theme_color_override("font_color", ShowroomStyle.TEXT_PRIMARY)
		ShowroomStyle.style_label_shadow(lbl, Vector2i(0, 2), 4)
		row.add_child(lbl)
		var ul := ColorRect.new()
		ul.name = "Underline"
		ul.layout_mode = 1
		ul.anchor_left = 0.2
		ul.anchor_right = 0.8
		ul.anchor_top = 1.0
		ul.anchor_bottom = 1.0
		ul.offset_top = -5.0
		ul.offset_bottom = -2.0
		ul.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ul.color = Color(0.176, 0.831, 0.749, 0.0)
		_multiplayer_button.add_child(ul)
		tabs_slot.add_child(_multiplayer_button)
		tabs_slot.move_child(_multiplayer_button, 1)
		_all_buttons.append(_multiplayer_button)


func _exit_tree() -> void:
	if has_node("/root/AchievementManager") and AchievementManager.achievements_changed.is_connected(_update_trophy_tooltip):
		AchievementManager.achievements_changed.disconnect(_update_trophy_tooltip)


func _update_trophy_tooltip() -> void:
	if is_instance_valid(_trophy_button) and has_node("/root/AchievementManager"):
		_trophy_button.tooltip_text = "Achievements  (%d / %d)" % [AchievementManager.get_unlocked_count(), AchievementManager.get_total_count()]


func _on_race_pressed() -> void:
	if has_node("/root/AudioManager"):
		AudioManager.play_ui_click()
	hud_layer.visible = false
	vehicle_badge.visible = false
	_mode_selector_overlay.call("open_overlay")


func _on_multiplayer_pressed() -> void:
	if has_node("/root/AudioManager"):
		AudioManager.play_ui_click()
	hud_layer.visible = false
	vehicle_badge.visible = false
	_lan_lobby_overlay.call("open_overlay")


func _on_achievements_pressed() -> void:
	if has_node("/root/AudioManager"):
		AudioManager.play_ui_click()
	hud_layer.visible = false
	vehicle_badge.visible = false
	_achievements_overlay.call("open_overlay")


func _on_sub_overlay_closed(focus_btn: Button) -> void:
	hud_layer.visible = true
	vehicle_badge.visible = true
	if focus_btn != null:
		focus_btn.grab_focus()


func _on_garage_pressed() -> void:
	_active_tab = garage_button
	var catalog_size := GameManager.VEHICLE_CATALOG.size()
	if catalog_size <= 1:
		_show_toast("GARAGE  —  COMING SOON")
		return
	GameManager.select_vehicle(GameManager.selected_vehicle_index + 1)
	_load_selected_vehicle(true)
	var profile: Dictionary = GameManager.VEHICLE_CATALOG[GameManager.selected_vehicle_index]
	_show_toast("SELECTED: %s" % String(profile.get("name", "VEHICLE")))


func _on_profile_pressed() -> void:
	_show_toast("%s  •  LVL %d  •  %s TROPHIES" % [default_player_name, default_level, _format_int(default_trophies)])


func _on_coming_soon_pressed(feature_name: String) -> void:
	_show_toast("%s  —  COMING SOON" % feature_name)


func _on_settings_pressed() -> void:
	hud_layer.visible = false
	vehicle_badge.visible = false
	settings_overlay.open_overlay()


func _on_settings_closed() -> void:
	hud_layer.visible = true
	vehicle_badge.visible = true
	settings_button.grab_focus()


func _show_toast(message: String) -> void:
	toast_label.text = message
	if _toast_tween != null and _toast_tween.is_valid():
		_toast_tween.kill()
	toast_panel.scale = Vector2(0.94, 0.94)
	toast_panel.pivot_offset = toast_panel.size * 0.5
	_toast_tween = create_tween()
	_toast_tween.set_parallel(true)
	_toast_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_toast_tween.tween_property(toast_panel, "modulate:a", 1.0, 0.16)
	_toast_tween.tween_property(toast_panel, "scale", Vector2.ONE, 0.16)
	_toast_tween.set_parallel(false)
	_toast_tween.tween_interval(1.65)
	_toast_tween.tween_property(toast_panel, "modulate:a", 0.0, 0.38)
